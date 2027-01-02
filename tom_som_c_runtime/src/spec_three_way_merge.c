/* spec_three_way_merge — the three-way merge of two versions of a
 * specification document against their common base, and the cut of a merged
 * document back into its fragments. A port of the Dart reference
 * `release/spec_three_way_merge.dart`; see the header for the contract.
 *
 * Temporary strings of a merge are kept in its pool (`keep`) and released
 * with it; the report and the merged document are the caller's. */
#include "spec_three_way_merge.h"

#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "spec_embedded.h"
#include "spec_embedded_api.h"
#include "spec_paths.h"
#include "spec_reflection.h"
#include "spec_review_annotations.h"
#include "spec_review_merge_internal.h"
#include "spec_serialization_order.h"

#define PUSH(arr, len, cap, val)                                               \
  do {                                                                         \
    if ((len) == (cap)) {                                                      \
      (cap) = (cap) ? (cap) * 2 : 4;                                           \
      (arr) = realloc((arr), (cap) * sizeof(*(arr)));                          \
    }                                                                          \
    (arr)[(len)++] = (val);                                                    \
  } while (0)

/* Separates the parts of a value key; sorts before every path character. */
#define KEY_SEP '\x01'

static char *fmt(const char *f, ...) {
  va_list ap;
  va_start(ap, f);
  int n = vsnprintf(NULL, 0, f, ap);
  va_end(ap);
  char *out = malloc((size_t)(n < 0 ? 0 : n) + 1);
  va_start(ap, f);
  vsnprintf(out, (size_t)(n < 0 ? 0 : n) + 1, f, ap);
  va_end(ap);
  return out;
}

static char *dup_or_null(const char *s) { return s ? som_strdup(s) : NULL; }

static int str_eq(const char *a, const char *b) {
  return a == NULL ? b == NULL : b != NULL && strcmp(a, b) == 0;
}

static long long index_of(const SomStrList *l, const char *s) {
  for (size_t i = 0; l != NULL && i < l->len; i++) {
    if (strcmp(l->items[i], s) == 0)
      return (long long)i;
  }
  return -1;
}

static int under_any(const char *path, const SomStrList *items) {
  for (size_t i = 0; i < items->len; i++) {
    if (spec_rm_under(path, items->items[i]))
      return 1;
  }
  return 0;
}

/* The section id of a canonical item path (`<list>#<id>`). */
static const char *id_of_canonical(const char *item) {
  const char *h = strrchr(item, '#');
  return h ? h + 1 : item;
}

/* The canonical list of a canonical item path. Owned. */
static char *list_of_canonical(const char *item) {
  const char *h = strrchr(item, '#');
  return h ? som_strdup_n(item, (size_t)(h - item)) : som_strdup(item);
}

static size_t hash_parts(const char *s) {
  size_t n = 1;
  for (; *s; s++)
    n += *s == '#';
  return n;
}

/* Sorts `l` stably by the number of `#`-separated parts of each entry. */
static void sort_by_depth(SomStrList *l) {
  for (size_t i = 1; i < l->len; i++) {
    char *x = l->items[i];
    size_t j = i;
    while (j > 0 && hash_parts(l->items[j - 1]) > hash_parts(x)) {
      l->items[j] = l->items[j - 1];
      j--;
    }
    l->items[j] = x;
  }
}

/* The list paths of `doc` in document order. */
static void list_paths_ordered(const SpecDocument *doc, const SpecModel *model,
                               SomStrList *out) {
  SomStrList raw;
  spec_document_list_paths(doc, &raw);
  SpecSerializationOrder order = spec_serialization_order_make(model);
  spec_serialization_order_paths(&order, &raw, out);
  som_strlist_free(&raw);
}

/* The items of the list at `list` (a copy; empty for none). */
static void list_items_of(const SpecDocument *doc, const char *list,
                          SomStrList *out) {
  som_strlist_init(out);
  const SomStrList *items = spec_document_list_items(doc, list);
  if (items != NULL)
    som_strlist_copy(out, items);
}

/* ---- the report ---------------------------------------------------------- */

void spec_three_way_options_init(SpecThreeWayOptions *o,
                                 const SpecModel *model) {
  memset(o, 0, sizeof *o);
  o->model = model;
  o->ours_label = "ours";
  o->theirs_label = "theirs";
  o->merge_change_ids = 1;
}

void spec_three_way_report_init(SpecThreeWayReport *r) {
  memset(r, 0, sizeof *r);
}

static void change_free(SpecThreeWayChange *c) {
  free(c->path);
  free(c->field);
  free(c->from);
  free(c->kind);
}

static void changes_free(SpecThreeWayChange *items, size_t len) {
  for (size_t i = 0; i < len; i++)
    change_free(&items[i]);
  free(items);
}

void spec_three_way_report_free(SpecThreeWayReport *r) {
  changes_free(r->merged, r->merged_len);
  changes_free(r->added, r->added_len);
  changes_free(r->removed, r->removed_len);
  changes_free(r->moved, r->moved_len);
  for (size_t i = 0; i < r->conflicts_len; i++) {
    SpecThreeWayConflict *c = &r->conflicts[i];
    free(c->id);
    free(c->topic);
    free(c->path);
    free(c->field);
    free(c->base);
    free(c->ours);
    free(c->theirs);
  }
  free(r->conflicts);
  for (size_t i = 0; i < r->renamed_len; i++) {
    free(r->renamed[i].from);
    free(r->renamed[i].to);
    free(r->renamed[i].path);
  }
  free(r->renamed);
  spec_three_way_report_init(r);
}

static void put_opt_str(SomBuf *b, const char *s) {
  if (s == NULL) {
    som_buf_puts(b, "null");
  } else {
    char *e = som_json_encode_str(s);
    som_buf_puts(b, e);
    free(e);
  }
}

static void put_key(SomBuf *b, const char *key, int first) {
  if (!first)
    som_buf_putc(b, ',');
  put_opt_str(b, key);
  som_buf_putc(b, ':');
}

char *spec_three_way_change_to_json(const SpecThreeWayChange *c) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_putc(&b, '{');
  put_key(&b, "path", 1);
  put_opt_str(&b, c->path);
  put_key(&b, "field", 0);
  put_opt_str(&b, c->field);
  put_key(&b, "from", 0);
  put_opt_str(&b, c->from);
  put_key(&b, "kind", 0);
  put_opt_str(&b, c->kind);
  som_buf_putc(&b, '}');
  return som_buf_take(&b);
}

static void put_changes(SomBuf *b, const char *key,
                        const SpecThreeWayChange *items, size_t len,
                        int first) {
  put_key(b, key, first);
  som_buf_putc(b, '[');
  for (size_t i = 0; i < len; i++) {
    if (i > 0)
      som_buf_putc(b, ',');
    char *j = spec_three_way_change_to_json(&items[i]);
    som_buf_puts(b, j);
    free(j);
  }
  som_buf_putc(b, ']');
}

char *spec_three_way_report_to_json(const SpecThreeWayReport *r) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_putc(&b, '{');
  put_changes(&b, "merged", r->merged, r->merged_len, 1);
  put_key(&b, "conflicts", 0);
  som_buf_putc(&b, '[');
  for (size_t i = 0; i < r->conflicts_len; i++) {
    const SpecThreeWayConflict *c = &r->conflicts[i];
    if (i > 0)
      som_buf_putc(&b, ',');
    som_buf_putc(&b, '{');
    put_key(&b, "id", 1);
    put_opt_str(&b, c->id);
    put_key(&b, "topic", 0);
    put_opt_str(&b, c->topic);
    put_key(&b, "path", 0);
    put_opt_str(&b, c->path);
    put_key(&b, "field", 0);
    put_opt_str(&b, c->field);
    put_key(&b, "paragraph", 0);
    if (c->paragraph < 0)
      som_buf_puts(&b, "null");
    else
      som_buf_puti(&b, c->paragraph);
    put_key(&b, "base", 0);
    put_opt_str(&b, c->base);
    put_key(&b, "ours", 0);
    put_opt_str(&b, c->ours);
    put_key(&b, "theirs", 0);
    put_opt_str(&b, c->theirs);
    som_buf_putc(&b, '}');
  }
  som_buf_putc(&b, ']');
  put_changes(&b, "added", r->added, r->added_len, 0);
  put_changes(&b, "removed", r->removed, r->removed_len, 0);
  put_changes(&b, "moved", r->moved, r->moved_len, 0);
  if (r->renamed_len > 0) {
    put_key(&b, "renamed", 0);
    som_buf_putc(&b, '[');
    for (size_t i = 0; i < r->renamed_len; i++) {
      if (i > 0)
        som_buf_putc(&b, ',');
      som_buf_putc(&b, '{');
      put_key(&b, "from", 1);
      put_opt_str(&b, r->renamed[i].from);
      put_key(&b, "to", 0);
      put_opt_str(&b, r->renamed[i].to);
      put_key(&b, "path", 0);
      put_opt_str(&b, r->renamed[i].path);
      som_buf_putc(&b, '}');
    }
    som_buf_putc(&b, ']');
  }
  som_buf_putc(&b, '}');
  return som_buf_take(&b);
}

int spec_three_way_result_clean(const SpecThreeWayResult *r) {
  return r->report.conflicts_len == 0;
}

void spec_three_way_result_free(SpecThreeWayResult *r) {
  if (r->merged != NULL) {
    spec_document_free(r->merged);
    free(r->merged);
    r->merged = NULL;
  }
  spec_three_way_report_free(&r->report);
}

static SpecThreeWayChange make_change(const char *path, const char *field,
                                      const char *from, const char *kind) {
  SpecThreeWayChange c = {som_strdup(path), dup_or_null(field),
                          som_strdup(from), som_strdup(kind)};
  return c;
}

#define ADD_CHANGE(r, list, path, field, from, kind)                           \
  do {                                                                         \
    SpecThreeWayChange c_ = make_change((path), (field), (from), (kind));      \
    PUSH((r)->list, (r)->list##_len, (r)->list##_cap, c_);                     \
  } while (0)

/* A copy of `doc` through its plain data (unbound, like Dart's loadJson).
 * Heap. */
static SpecDocument *copy_document(const SpecDocument *doc) {
  DocumentJson json;
  spec_document_to_json(doc, &json);
  SpecDocument *out = malloc(sizeof *out);
  spec_document_init(out);
  spec_document_load_json(out, &json);
  document_json_free(&json);
  return out;
}

static void free_document(SpecDocument *d) {
  if (d != NULL) {
    spec_document_free(d);
    free(d);
  }
}

/* ---- one side -------------------------------------------------------------
 */

/* One document of a merge, with its paths canonical and an item's identity:
 * its section id when the document holds it once. */
typedef struct {
  const SpecDocument *doc;
  CanonicalPaths canon;
  SomMap by_id; /* section id → canonical item path, ids held once */
} Side;

static void side_init(Side *s, const SpecDocument *doc,
                      const SpecReflection *refl) {
  s->doc = doc;
  spec_rm_canonical_init(&s->canon, doc, refl);
  som_map_init(&s->by_id);
  SomMap seen;
  som_map_init(&seen);
  SomStrList lists;
  spec_document_list_paths(doc, &lists);
  for (size_t l = 0; l < lists.len; l++) {
    const SomStrList *items = spec_document_list_items(doc, lists.items[l]);
    for (size_t k = 0; items != NULL && k < items->len; k++) {
      const char *id = spec_rm_canonical_id(&s->canon, items->items[k]);
      som_map_set(&seen, id, som_map_get(&seen, id) != NULL ? "2" : "1");
      char *c = spec_rm_canonical_of(&s->canon, items->items[k]);
      som_map_set(&s->by_id, id, c);
      free(c);
    }
  }
  som_strlist_free(&lists);
  for (size_t i = 0; i < seen.len; i++) {
    if (strcmp(seen.entries[i].val, "1") != 0)
      som_map_remove(&s->by_id, seen.entries[i].key);
  }
  som_map_free(&seen);
}

static void side_free(Side *s) {
  spec_rm_canonical_free(&s->canon);
  som_map_free(&s->by_id);
}

/* The canonical item paths of the list at canonical `list`, in order; 0 when
 * the document lacks the list's parent (`*out` initialised either way). */
static int side_items(Side *s, const char *list, SomStrList *out) {
  som_strlist_init(out);
  char *p = spec_rm_canonical_path_of(&s->canon, list);
  if (p == NULL)
    return 0;
  const SomStrList *items = spec_document_list_items(s->doc, p);
  for (size_t k = 0; items != NULL && k < items->len; k++)
    som_strlist_push(out, spec_rm_canonical_of(&s->canon, items->items[k]));
  free(p);
  return 1;
}

/* ---- the merge ----------------------------------------------------------- */

typedef struct {
  const SpecThreeWayOptions *o;
  SpecReflection refl;
  SpecDocument *merged;
  SpecThreeWayReport *report;
  Side b, us, th;
  long long next_conflict;
  /* Blocks to append to a content value: keys in first-appended order, each
   * with its blocks. */
  SomStrList append_keys;
  SomStrList *append_blocks;
  size_t append_cap;
  SomStrList colliding;
  SomMap renames;         /* their id → its new id */
  SomStrList renamed_ids; /* the keys of `renames`, in order */
  SomStrList from_theirs;
  SomStrList kept_removed_by_us, kept_removed_by_them;
  char *scope; /* the identity of the `path` option, or NULL */
  SomStrList pool;
} Tw;

static char *keep(Tw *t, char *owned) {
  if (owned != NULL)
    som_strlist_push(&t->pool, owned);
  return owned;
}

static const char *label_ours(const Tw *t) {
  return t->o->ours_label ? t->o->ours_label : "ours";
}

static const char *label_theirs(const Tw *t) {
  return t->o->theirs_label ? t->o->theirs_label : "theirs";
}

/* The identity of `path` in `side`: an item the base holds once is named by
 * the base's canonical path wherever the side holds it. Pooled. */
static char *identity(Tw *t, Side *side, const char *path) {
  char *c = keep(t, spec_rm_canonical_of(&side->canon, path));
  /* The matches of `#([^/]+)`, from the last. */
  size_t starts[256], ends[256], n = 0;
  for (size_t i = 0; c[i] != '\0' && n < 256;) {
    if (c[i] == '#' && c[i + 1] != '\0' && c[i + 1] != '/') {
      size_t e = i + 1;
      while (c[e] != '\0' && c[e] != '/')
        e++;
      starts[n] = i;
      ends[n] = e;
      n++;
      i = e;
    } else {
      i++;
    }
  }
  for (size_t m = n; m-- > 0;) {
    char *id = som_strdup_n(c + starts[m] + 1, ends[m] - starts[m] - 1);
    const char *there = som_map_get(&t->b.by_id, id);
    const char *own = som_map_get(&side->by_id, id);
    free(id);
    if (there == NULL || own == NULL)
      continue;
    if (strlen(own) != ends[m] || strncmp(c, own, ends[m]) != 0)
      continue;
    return keep(t, fmt("%s%s", there, c + ends[m]));
  }
  return c;
}

/* Whether their change at canonical `node` is taken (`path` option). */
static int in_scope(const Tw *t, const char *node) {
  return t->scope == NULL || spec_rm_under(node, t->scope) ||
         spec_rm_under(t->scope, node);
}

/* The merged document's path for an identity (pooled), or NULL when the
 * merged document lacks one of its items. */
static char *merged_path(Tw *t, const char *node) {
  Side m;
  side_init(&m, t->merged, &t->refl);
  SomStrList segs;
  som_strlist_init(&segs);
  {
    const char *s = node;
    for (;;) {
      const char *slash = strchr(s, '/');
      if (slash == NULL) {
        som_strlist_push_copy(&segs, s);
        break;
      }
      som_strlist_push(&segs, som_strdup_n(s, (size_t)(slash - s)));
      s = slash + 1;
    }
  }
  char *out = NULL;
  int done = 0;
  for (size_t k = segs.len; k > 0 && !done; k--) {
    const char *seg = segs.items[k - 1];
    const char *h = strrchr(seg, '#');
    if (h == NULL || h[1] == '\0')
      continue;
    SomBuf pb;
    som_buf_init(&pb);
    for (size_t i = 0; i < k; i++) {
      if (i > 0)
        som_buf_putc(&pb, '/');
      som_buf_puts(&pb, segs.items[i]);
    }
    char *prefix = som_buf_take(&pb);
    const char *here = som_map_get(&m.by_id, h + 1);
    char *item = spec_rm_canonical_path_of(&m.canon, here ? here : prefix);
    free(prefix);
    if (item == NULL)
      continue;
    SomBuf rb;
    som_buf_init(&rb);
    for (size_t i = k; i < segs.len; i++) {
      if (i > k)
        som_buf_putc(&rb, '/');
      som_buf_puts(&rb, segs.items[i]);
    }
    char *rest = som_buf_take(&rb);
    done = 1;
    if (strchr(rest, '#') == NULL)
      out = rest[0] == '\0' ? som_strdup(item) : fmt("%s/%s", item, rest);
    free(rest);
    free(item);
  }
  if (!done && strchr(node, '#') == NULL)
    out = som_strdup(node);
  som_strlist_free(&segs);
  side_free(&m);
  return keep(t, out);
}

/* A conflict recorded in the report, its block's text answered (pooled). */
static char *conflict(Tw *t, const char *topic, const char *text,
                      const char *base, const char *ours, const char *theirs,
                      const char *path, const char *field,
                      long long paragraph) {
  char *id = fmt("X-%lld", ++t->next_conflict);
  SpecThreeWayConflict c = {
      som_strdup(id), som_strdup(topic), som_strdup(path), dup_or_null(field),
      paragraph,      som_strdup(base),  som_strdup(ours), som_strdup(theirs)};
  PUSH(t->report->conflicts, t->report->conflicts_len, t->report->conflicts_cap,
       c);
  SpecConflictAlternative alts[2];
  alts[0].letter = "a";
  som_strlist_init(&alts[0].members);
  som_strlist_push_copy(&alts[0].members, label_ours(t));
  alts[0].text = (char *)ours;
  alts[1].letter = "b";
  som_strlist_init(&alts[1].members);
  som_strlist_push_copy(&alts[1].members, label_theirs(t));
  alts[1].text = (char *)theirs;
  SomStrList lines;
  spec_review_format_conflict_block(id, topic, text, base, alts, 2, &lines);
  som_strlist_free(&alts[0].members);
  som_strlist_free(&alts[1].members);
  char *out = som_strlist_join(&lines, "\n");
  som_strlist_free(&lines);
  free(id);
  return keep(t, out);
}

static void append(Tw *t, const char *home, const char *block) {
  long long k = index_of(&t->append_keys, home);
  if (k < 0) {
    if (t->append_keys.len == t->append_cap) {
      t->append_cap = t->append_cap ? t->append_cap * 2 : 8;
      t->append_blocks =
          realloc(t->append_blocks, t->append_cap * sizeof(SomStrList));
    }
    k = (long long)t->append_keys.len;
    som_strlist_push_copy(&t->append_keys, home);
    som_strlist_init(&t->append_blocks[k]);
  }
  som_strlist_push_copy(&t->append_blocks[k], block);
}

static char *root_content(Tw *t) {
  char *root = spec_rm_root_of(t->merged, t->o->model);
  const SpecRoot *r = spec_reflection_root_for_segment(&t->refl, root);
  const SpecClass *cls =
      r == NULL ? NULL : spec_model_class_named(t->o->model, r->type);
  const SpecField *content =
      spec_rm_class_field(cls, "content", SPEC_FIELD_KIND_CONTENT);
  char *out =
      fmt("%s/%s", root,
          content == NULL ? "content" : spec_reflection_field_segment(content));
  free(root);
  return keep(t, out);
}

/* Where a block about the node at merged `path` goes. Pooled. */
static char *home_of(Tw *t, const char *path) {
  char *h = spec_rm_block_home(t->merged, &t->refl, path, 1);
  return h != NULL ? keep(t, h) : root_content(t);
}

/* Where a block about a value that cannot hold it goes. Pooled. */
static char *outside_of(Tw *t, const char *path) {
  char *parent = spec_parent_path(path);
  char *h = spec_rm_block_home(t->merged, &t->refl, parent, 0);
  free(parent);
  return h != NULL ? keep(t, h) : root_content(t);
}

/* Where `side` holds base item `item` (a base canonical path): its canonical
 * item path there (pooled or borrowed), or NULL when it removed it. */
static const char *where_in(Tw *t, Side *side, const char *item) {
  const char *id = id_of_canonical(item);
  const char *there = som_map_get(&t->b.by_id, id);
  if (there != NULL && strcmp(there, item) == 0)
    return som_map_get(&side->by_id, id);
  char *p = spec_rm_canonical_path_of(&side->canon, item);
  int has = p != NULL;
  free(p);
  return has ? item : NULL;
}

/* The document path of canonical `c` in `side` (pooled; NULL when none). */
static char *path_in(Tw *t, Side *side, const char *c) {
  return keep(t, spec_rm_canonical_path_of(&side->canon, c));
}

/* The identity of the list `side` holds its item `at` (canonical) in. */
static char *list_identity(Tw *t, Side *side, const char *at) {
  char *list = keep(t, list_of_canonical(at));
  return identity(t, side, path_in(t, side, list));
}

static char *signature(Side *side, const char *canonical_item) {
  char *p = spec_rm_canonical_path_of(&side->canon, canonical_item);
  char *sig = spec_rm_item_signature(side->doc, p);
  free(p);
  return sig;
}

/* Adds item `item` (canonical in theirs) of `src` to its merged list, after
 * the item that precedes it in theirs, with everything under it as `src`
 * holds it at `src_path` (NULL: `item` in theirs), under `section_id` (NULL:
 * its own). Its merged path (pooled), or NULL when the merged document lacks
 * the list's parent. */
static char *insert_from_theirs(Tw *t, const char *item,
                                const SpecDocument *src, const char *src_path,
                                const char *section_id) {
  char *list = keep(t, list_of_canonical(item));
  char *list_path =
      merged_path(t, identity(t, &t->th, path_in(t, &t->th, list)));
  if (list_path == NULL)
    return NULL;
  SomStrList theirs_items;
  side_items(&t->th, list, &theirs_items);
  long long k = index_of(&theirs_items, item);
  SomStrList ids;
  list_items_of(t->merged, list_path, &ids);
  const char *anchor = NULL;
  for (long long i = k - 1; i >= 0; i--) {
    char *at = merged_path(
        t, identity(t, &t->th, path_in(t, &t->th, theirs_items.items[i])));
    if (at != NULL && index_of(&ids, at) >= 0) {
      anchor = at;
      break;
    }
  }
  size_t at = anchor == NULL ? 0 : (size_t)index_of(&ids, anchor) + 1;
  char *path = spec_document_add_list_item_with_section_id(
      t->merged, list_path, section_id ? section_id : id_of_canonical(item),
      NULL);
  if (path != NULL && at < ids.len) {
    SpecListItemMove mv;
    if (spec_document_move_list_item(t->merged, t->o->model, path,
                                     (long long)at, NULL, &mv, NULL)) {
      free(path);
      path = som_strdup(mv.path);
    }
    spec_list_item_move_free(&mv);
  }
  som_strlist_free(&ids);
  som_strlist_free(&theirs_items);
  if (path == NULL)
    return NULL;
  keep(t, path);
  spec_rm_copy_item(src, src_path ? src_path : path_in(t, &t->th, item),
                    t->merged, path, NULL, &t->refl);
  som_strlist_push_copy(&t->from_theirs, path);
  return path;
}

/* Moves the merged item of base item `item` to the list they moved it to, as
 * ours holds it. */
static void move_to_list(Tw *t, const char *item, const char *theirs_item) {
  char *from = merged_path(t, item);
  SpecDocument *snapshot = copy_document(t->merged);
  spec_document_remove_list_item(t->merged, from);
  char *to = insert_from_theirs(t, theirs_item, snapshot, from, NULL);
  if (to == NULL) {
    DocumentJson json;
    spec_document_to_json(snapshot, &json);
    spec_document_load_json(t->merged, &json);
    document_json_free(&json);
  } else {
    ADD_CHANGE(t->report, moved, to, NULL, "theirs", "moved");
  }
  free_document(snapshot);
}

/* A new id for their item that collided with ours on `id`. Pooled. */
static char *fresh_id(Tw *t, const char *id) {
  size_t n = strlen(id);
  while (n > 0 && id[n - 1] >= '0' && id[n - 1] <= '9')
    n--;
  char *stem = keep(t, som_strdup_n(id, n));
  size_t sl = n;
  long long top = 0;
#define CONSIDER(s)                                                            \
  do {                                                                         \
    const char *s_ = (s);                                                      \
    if (strncmp(s_, stem, sl) == 0 && s_[sl] != '\0' &&                        \
        som_is_all_digits(s_ + sl)) {                                          \
      long long v_ = atoll(s_ + sl);                                           \
      if (v_ > top)                                                            \
        top = v_;                                                              \
    }                                                                          \
  } while (0)
  const SpecDocument *docs[3] = {t->merged, t->th.doc, t->b.doc};
  for (int d = 0; d < 3; d++) {
    CanonicalPaths cp;
    spec_rm_canonical_init(&cp, docs[d], &t->refl);
    SomStrList lists;
    spec_document_list_paths(docs[d], &lists);
    for (size_t l = 0; l < lists.len; l++) {
      const SomStrList *items =
          spec_document_list_items(docs[d], lists.items[l]);
      for (size_t k = 0; items != NULL && k < items->len; k++)
        CONSIDER(spec_rm_canonical_id(&cp, items->items[k]));
    }
    som_strlist_free(&lists);
    spec_rm_canonical_free(&cp);
  }
  for (size_t i = 0; i < t->renames.len; i++)
    CONSIDER(t->renames.entries[i].val);
#undef CONSIDER
  return keep(t, fmt("%s%lld", stem, top + 1));
}

/* Takes the items they added to `list` (canonical). */
static void added_items(Tw *t, const char *list) {
  if (!in_scope(t, list))
    return;
  SomStrList theirs, ours;
  int has_theirs = side_items(&t->th, list, &theirs);
  int has_ours = side_items(&t->us, list, &ours);
  for (size_t i = 0; has_theirs && i < theirs.len; i++) {
    const char *item = theirs.items[i];
    const char *id = id_of_canonical(item);
    if (som_map_get(&t->b.by_id, id) != NULL || path_in(t, &t->b, item) != NULL)
      continue;
    char *their_sig = keep(t, signature(&t->th, item));
    if (has_ours && index_of(&ours, item) >= 0) {
      char *our_sig = keep(t, signature(&t->us, item));
      if (strcmp(our_sig, their_sig) == 0)
        continue;
      char *fresh = fresh_id(t, id);
      char *at = insert_from_theirs(t, item, t->th.doc, NULL, fresh);
      if (at != NULL) {
        som_strlist_push_copy(&t->colliding, item);
        if (som_map_get(&t->renames, id) == NULL)
          som_strlist_push_copy(&t->renamed_ids, id);
        som_map_set(&t->renames, id, fresh);
        ADD_CHANGE(t->report, added, at, NULL, "theirs", "added");
        SpecThreeWayRename r = {som_strdup(id), som_strdup(fresh),
                                som_strdup(at)};
        PUSH(t->report->renamed, t->report->renamed_len, t->report->renamed_cap,
             r);
      }
      continue;
    }
    const char *elsewhere = som_map_get(&t->us.by_id, id);
    if (elsewhere != NULL) {
      char *sig = keep(t, signature(&t->us, elsewhere));
      if (strcmp(sig, their_sig) == 0)
        continue;
    }
    char *at = insert_from_theirs(t, item, t->th.doc, NULL, NULL);
    if (at != NULL)
      ADD_CHANGE(t->report, added, at, NULL, "theirs", "added");
  }
  som_strlist_free(&theirs);
  som_strlist_free(&ours);
}

/* The ids of `ids` moved against `order`, as a list in `ids`' order. */
static void moved_ids(const SomStrList *order, const SomStrList *ids,
                      SomStrList *out) {
  som_strlist_init(out);
  unsigned char *flags = spec_rm_moved_flags(order, ids);
  for (size_t j = 0; j < ids->len; j++) {
    if (flags[j] && index_of(out, ids->items[j]) < 0)
      som_strlist_push_copy(out, ids->items[j]);
  }
  free(flags);
}

static void kept_of(Side *s, const char *list, const SomStrList *base_ids,
                    SomStrList *out) {
  SomStrList items;
  side_items(s, list, &items);
  som_strlist_init(out);
  for (size_t i = 0; i < items.len; i++) {
    if (index_of(base_ids, items.items[i]) >= 0)
      som_strlist_push_copy(out, items.items[i]);
  }
  som_strlist_free(&items);
}

static void keep_in(const SomStrList *from, const SomStrList *in,
                    SomStrList *out) {
  som_strlist_init(out);
  for (size_t i = 0; i < from->len; i++) {
    if (index_of(in, from->items[i]) >= 0)
      som_strlist_push_copy(out, from->items[i]);
  }
}

/* Applies their moves within the base list `list` (canonical). */
static void order_list(Tw *t, const char *list) {
  if (!in_scope(t, list))
    return;
  char *list_path = merged_path(t, list);
  SomStrList base_ids;
  int has_base = side_items(&t->b, list, &base_ids);
  if (list_path == NULL || !has_base) {
    som_strlist_free(&base_ids);
    return;
  }
  SomStrList ok, tk, kept_base, ok2, tk2, moved_o, moved_t;
  kept_of(&t->us, list, &base_ids, &ok);
  kept_of(&t->th, list, &base_ids, &tk);
  som_strlist_init(&kept_base);
  for (size_t i = 0; i < base_ids.len; i++) {
    if (index_of(&ok, base_ids.items[i]) >= 0 &&
        index_of(&tk, base_ids.items[i]) >= 0)
      som_strlist_push_copy(&kept_base, base_ids.items[i]);
  }
  keep_in(&ok, &kept_base, &ok2);
  keep_in(&tk, &kept_base, &tk2);
  moved_ids(&kept_base, &ok2, &moved_o);
  moved_ids(&kept_base, &tk2, &moved_t);
  for (size_t i = 0; i < moved_o.len; i++) {
    if (index_of(&moved_t, moved_o.items[i]) < 0)
      ADD_CHANGE(t->report, moved, merged_path(t, moved_o.items[i]), NULL,
                 "ours", "moved");
  }
  for (size_t i = 0; i < tk2.len; i++) {
    const char *id = tk2.items[i];
    if (index_of(&moved_t, id) < 0)
      continue;
    char *at = merged_path(t, id);
    if (index_of(&moved_o, id) >= 0) {
      long long ko = index_of(&ok2, id), kt = (long long)i;
      const char *bo = ko == 0 ? NULL : ok2.items[ko - 1];
      const char *bt = kt == 0 ? NULL : tk2.items[kt - 1];
      if (str_eq(bo, bt)) {
        ADD_CHANGE(t->report, moved, at, NULL, "both", "moved");
        continue;
      }
      char *base = keep(t, fmt("position %lld", index_of(&kept_base, id) + 1));
      char *ours = keep(t, fmt("moved to position %lld", ko + 1));
      char *theirs = keep(t, fmt("moved to position %lld", kt + 1));
      append(t, home_of(t, at),
             conflict(t, "Item moved", at, base, ours, theirs, at, NULL, -1));
      continue;
    }
    SomStrList items;
    list_items_of(t->merged, list_path, &items);
    long long to = 0;
    for (long long p = (long long)i - 1; p >= 0; p--) {
      char *pp = merged_path(t, tk2.items[p]);
      if (pp != NULL && strcmp(pp, at) != 0 && index_of(&items, pp) >= 0) {
        SomStrList without;
        som_strlist_copy(&without, &items);
        long long ai = index_of(&without, at);
        if (ai >= 0)
          som_strlist_remove_at(&without, (size_t)ai);
        to = index_of(&without, pp) + 1;
        som_strlist_free(&without);
        break;
      }
    }
    som_strlist_free(&items);
    SpecListItemMove mv;
    spec_document_move_list_item(t->merged, t->o->model, at, to, NULL, &mv,
                                 NULL);
    spec_list_item_move_free(&mv);
    ADD_CHANGE(t->report, moved, merged_path(t, id), NULL, "theirs", "moved");
  }
  som_strlist_free(&base_ids);
  som_strlist_free(&ok);
  som_strlist_free(&tk);
  som_strlist_free(&kept_base);
  som_strlist_free(&ok2);
  som_strlist_free(&tk2);
  som_strlist_free(&moved_o);
  som_strlist_free(&moved_t);
}

static void structure(Tw *t) {
  SomStrList base_items, lists;
  som_strlist_init(&base_items);
  list_paths_ordered(t->b.doc, t->o->model, &lists);
  for (size_t l = 0; l < lists.len; l++) {
    const SomStrList *items =
        spec_document_list_items(t->b.doc, lists.items[l]);
    for (size_t k = 0; items != NULL && k < items->len; k++)
      som_strlist_push(&base_items,
                       spec_rm_canonical_of(&t->b.canon, items->items[k]));
  }
  sort_by_depth(&base_items);
  SomStrList gone;
  som_strlist_init(&gone);
  for (size_t i = 0; i < base_items.len; i++) {
    const char *item = base_items.items[i];
    if (under_any(item, &gone))
      continue;
    char *base_list = keep(t, list_of_canonical(item));
    const char *in_ours = where_in(t, &t->us, item);
    int scoped = in_scope(t, item);
    const char *in_theirs = scoped ? where_in(t, &t->th, item) : in_ours;
    Side *their_side = scoped ? &t->th : &t->us;
    char *base_sig = keep(t, signature(&t->b, item));
    char *list_o = in_ours == NULL ? NULL : list_identity(t, &t->us, in_ours);
    char *list_t =
        in_theirs == NULL ? NULL : list_identity(t, their_side, in_theirs);
    char *base_path = path_in(t, &t->b, item);
    if (in_ours == NULL && in_theirs == NULL) {
      ADD_CHANGE(t->report, removed, base_path, NULL, "both", "removed");
      som_strlist_push_copy(&gone, item);
    } else if (in_theirs == NULL) {
      char *at = merged_path(t, item);
      char *sig = keep(t, signature(&t->us, in_ours));
      int moved = strcmp(list_o, base_list) != 0;
      if (strcmp(sig, base_sig) != 0 || moved) {
        som_strlist_push_copy(&t->kept_removed_by_them, item);
        append(t, home_of(t, at),
               conflict(t, "Item removed", at, "kept",
                        moved ? "moved" : "changed", "removed", at, NULL, -1));
      } else {
        spec_document_remove_list_item(t->merged, at);
        ADD_CHANGE(t->report, removed, base_path, NULL, "theirs", "removed");
        som_strlist_push_copy(&gone, item);
      }
    } else if (in_ours == NULL) {
      char *sig = keep(t, signature(&t->th, in_theirs));
      int moved = strcmp(list_t, base_list) != 0;
      if (strcmp(sig, base_sig) != 0 || moved) {
        char *added = insert_from_theirs(t, in_theirs, t->th.doc, NULL, NULL);
        if (added != NULL) {
          som_strlist_push_copy(&t->kept_removed_by_us, item);
          append(t, home_of(t, added),
                 conflict(t, "Item removed", added, "kept", "removed",
                          moved ? "moved" : "changed", added, NULL, -1));
        }
      } else {
        ADD_CHANGE(t->report, removed, base_path, NULL, "ours", "removed");
        som_strlist_push_copy(&gone, item);
      }
    } else if (strcmp(list_o, list_t) != 0) {
      if (strcmp(list_o, base_list) == 0) {
        move_to_list(t, item, in_theirs);
      } else if (strcmp(list_t, base_list) != 0) {
        char *at = merged_path(t, item);
        append(t, home_of(t, at),
               conflict(t, "Item moved", at, keep(t, fmt("in %s", base_list)),
                        keep(t, fmt("moved to %s", list_o)),
                        keep(t, fmt("moved to %s", list_t)), at, NULL, -1));
      } else {
        ADD_CHANGE(t->report, moved, merged_path(t, item), NULL, "ours",
                   "moved");
      }
    } else if (strcmp(list_o, base_list) != 0) {
      ADD_CHANGE(t->report, moved, merged_path(t, item), NULL, "both", "moved");
    }
  }
  som_strlist_free(&gone);
  som_strlist_free(&base_items);
  som_strlist_free(&lists);

  /* Items added; order within each base list. */
  SomStrList their_lists, raw;
  som_strlist_init(&their_lists);
  list_paths_ordered(t->th.doc, t->o->model, &raw);
  for (size_t l = 0; l < raw.len; l++) {
    char *c = spec_rm_canonical_of(&t->th.canon, raw.items[l]);
    if (index_of(&their_lists, c) < 0)
      som_strlist_push(&their_lists, c);
    else
      free(c);
  }
  som_strlist_free(&raw);
  sort_by_depth(&their_lists);
  for (size_t l = 0; l < their_lists.len; l++)
    added_items(t, their_lists.items[l]);
  som_strlist_free(&their_lists);
  list_paths_ordered(t->b.doc, t->o->model, &raw);
  for (size_t l = 0; l < raw.len; l++) {
    char *c = keep(t, spec_rm_canonical_of(&t->b.canon, raw.items[l]));
    order_list(t, c);
  }
  som_strlist_free(&raw);

  SomStrList their_ids;
  som_strlist_init(&their_ids);
  list_paths_ordered(t->th.doc, t->o->model, &raw);
  for (size_t l = 0; l < raw.len; l++) {
    const SomStrList *items = spec_document_list_items(t->th.doc, raw.items[l]);
    for (size_t k = 0; items != NULL && k < items->len; k++)
      som_strlist_push_copy(&their_ids, identity(t, &t->th, items->items[k]));
  }
  som_strlist_free(&raw);
  list_paths_ordered(t->us.doc, t->o->model, &raw);
  for (size_t l = 0; l < raw.len; l++) {
    SomStrList items;
    list_items_of(t->us.doc, raw.items[l], &items);
    for (size_t k = 0; k < items.len; k++) {
      const char *i = items.items[k];
      const char *id = spec_rm_canonical_id(&t->us.canon, i);
      char *c = keep(t, spec_rm_canonical_of(&t->us.canon, i));
      if (som_map_get(&t->b.by_id, id) != NULL || path_in(t, &t->b, c) != NULL)
        continue;
      SomStrList added;
      som_strlist_init(&added);
      for (size_t a = 0; a < t->report->added_len; a++)
        som_strlist_push(&added, spec_rm_canonical_of(
                                     &t->us.canon, t->report->added[a].path));
      int skip = under_any(c, &added);
      som_strlist_free(&added);
      if (skip)
        continue;
      char *ident = identity(t, &t->us, i);
      char *at = merged_path(t, ident);
      if (at == NULL)
        continue;
      ADD_CHANGE(t->report, added, at, NULL,
                 index_of(&their_ids, ident) >= 0 ? "both" : "ours", "added");
    }
    som_strlist_free(&items);
  }
  som_strlist_free(&raw);
  som_strlist_free(&their_ids);
}

/* ---- values -------------------------------------------------------------- */

/* The values of a side: key `kind<SEP>identity<SEP>field` → value. */
static void read_values(Tw *t, Side *s, SomMap *out) {
  som_map_init(out);
  const SpecDocument *d = s->doc;
  SomStrList paths;
#define KEY(kind, path, field)                                                 \
  keep(t, fmt("%c%c%s%c%s", (kind), KEY_SEP, identity(t, s, (path)), KEY_SEP,  \
              (field) ? (field) : ""))
  spec_document_content_paths(d, &paths);
  for (size_t i = 0; i < paths.len; i++)
    som_map_set(out, KEY('c', paths.items[i], NULL),
                spec_document_content(d, paths.items[i]));
  som_strlist_free(&paths);
  spec_document_form_paths(d, &paths);
  for (size_t i = 0; i < paths.len; i++) {
    SomStrList fields;
    spec_document_form_field_names(d, paths.items[i], &fields);
    for (size_t f = 0; f < fields.len; f++)
      som_map_set(out, KEY('f', paths.items[i], fields.items[f]),
                  spec_document_form_field(d, paths.items[i], fields.items[f]));
    som_strlist_free(&fields);
  }
  som_strlist_free(&paths);
  spec_document_headline_paths(d, &paths);
  for (size_t i = 0; i < paths.len; i++)
    som_map_set(out, KEY('h', paths.items[i], NULL),
                spec_document_headline(d, paths.items[i]));
  som_strlist_free(&paths);
  spec_document_code_spec_paths(d, &paths);
  for (size_t i = 0; i < paths.len; i++)
    som_map_set(out, KEY('s', paths.items[i], NULL),
                spec_document_code_spec(d, paths.items[i]));
  som_strlist_free(&paths);
  spec_document_units_paths(d, &paths);
  for (size_t i = 0; i < paths.len; i++)
    som_map_set(out, KEY('u', paths.items[i], NULL),
                spec_document_units(d, paths.items[i]));
  som_strlist_free(&paths);
  spec_document_changes_paths(d, &paths);
  for (size_t i = 0; i < paths.len; i++) {
    SomStrList ids;
    spec_document_changes(d, paths.items[i], &ids);
    char *joined = som_strlist_join(&ids, ",");
    som_map_set(out, KEY('x', paths.items[i], NULL), joined);
    free(joined);
    som_strlist_free(&ids);
  }
  som_strlist_free(&paths);
#undef KEY
}

/* `v` as the view reads it (pooled), NULL for NULL. */
static const char *seen_as(Tw *t, const char *v) {
  if (v == NULL || t->o->view == NULL)
    return v;
  return keep(t, t->o->view(v));
}

static void put_value(Tw *t, char kind, const char *path, const char *field,
                      const char *value) {
  const char *v = value ? value : "";
  switch (kind) {
  case 'c':
    spec_document_set_content(t->merged, path, v);
    break;
  case 'f':
    spec_document_set_form_field(t->merged, path, field, v);
    break;
  case 'h':
    spec_document_set_headline(t->merged, path, v);
    break;
  case 's':
    spec_document_set_code_spec(t->merged, path, v);
    break;
  case 'u':
    spec_document_set_units(t->merged, path, v);
    break;
  default:
    break;
  }
}

/* Heading change ids, merged as sets. */
static void merge_changes(Tw *t, const char *path, const char *base,
                          const char *ours, const char *theirs) {
  SomStrList b0, o0, t0, out;
#define SPLIT(v, l)                                                            \
  do {                                                                         \
    som_strlist_init(&(l));                                                    \
    if ((v) != NULL && (v)[0] != '\0') {                                       \
      const char *s_ = (v);                                                    \
      for (;;) {                                                               \
        const char *c_ = strchr(s_, ',');                                      \
        if (c_ == NULL) {                                                      \
          som_strlist_push_copy(&(l), s_);                                     \
          break;                                                               \
        }                                                                      \
        som_strlist_push(&(l), som_strdup_n(s_, (size_t)(c_ - s_)));           \
        s_ = c_ + 1;                                                           \
      }                                                                        \
    }                                                                          \
  } while (0)
  SPLIT(base, b0);
  SPLIT(ours, o0);
  SPLIT(theirs, t0);
#undef SPLIT
  som_strlist_init(&out);
  for (size_t i = 0; i < o0.len; i++) {
    if (index_of(&b0, o0.items[i]) < 0 || index_of(&t0, o0.items[i]) >= 0)
      som_strlist_push_copy(&out, o0.items[i]);
  }
  for (size_t i = 0; i < t0.len; i++) {
    if (index_of(&b0, t0.items[i]) < 0 && index_of(&o0, t0.items[i]) < 0)
      som_strlist_push_copy(&out, t0.items[i]);
  }
  spec_document_set_changes(t->merged, path, &out);
  ADD_CHANGE(t->report, merged, path, "changes", "both", "changed");
  som_strlist_free(&b0);
  som_strlist_free(&o0);
  som_strlist_free(&t0);
  som_strlist_free(&out);
}

/* Whether `field` of the form at `path` is derived. */
static int is_derived(Tw *t, const char *path, const char *field) {
  SpecResolution res;
  if (!spec_reflection_resolve(&t->refl, path, &res))
    return 0;
  const SpecField *f = res.field;
  spec_resolution_free(&res);
  for (size_t i = 0; f != NULL && i < f->form_fields_len; i++) {
    if (strcmp(f->form_fields[i].name, field) == 0)
      return f->form_fields[i].derived_from != NULL;
  }
  return 0;
}

/* ---- embedded values as data ------------------------------------------- */

/* The Dart null of a JSON value: NULL or a JSON null. */
static const SomJson *nn(const SomJson *v) {
  return v == NULL || v->type == SOM_JSON_NULL ? NULL : v;
}

static char *enc(const SomJson *v) {
  return nn(v) == NULL ? som_strdup("null") : spec_json_encode(v);
}

static int same_json(const SomJson *a, const SomJson *b) {
  char *x = enc(a), *y = enc(b);
  int same = strcmp(x, y) == 0;
  free(x);
  free(y);
  return same;
}

static SomJson *clone_or_null(const SomJson *v) {
  return nn(v) == NULL ? NULL : som_json_clone(v);
}

static const SomJson *member_of(const SomJson *obj, const char *key,
                                int *present) {
  for (size_t i = 0; obj != NULL && i < obj->as.object.len; i++) {
    if (strcmp(obj->as.object.members[i].key, key) == 0) {
      if (present)
        *present = 1;
      return obj->as.object.members[i].value;
    }
  }
  if (present)
    *present = 0;
  return NULL;
}

static const SomJson *preferred(const char *prefer, const SomJson *base,
                                const SomJson *ours, const SomJson *theirs) {
  return strcmp(prefer, "ours") == 0     ? ours
         : strcmp(prefer, "theirs") == 0 ? theirs
                                         : base;
}

/* A keyed list as key → entry, the first position of a key kept. */
typedef struct {
  SomStrList keys;
  const SomJson **entries;
} ByKey;

static char *key_of(const SomJson *e, const char *item_key) {
  if (e == NULL || e->type != SOM_JSON_OBJECT)
    return NULL;
  int present;
  const SomJson *v = member_of(e, item_key, &present);
  return present ? spec_embedded_key_string(v) : NULL;
}

static void by_key(const SomJson *list, const char *item_key, ByKey *out) {
  som_strlist_init(&out->keys);
  size_t n = list == NULL ? 0 : list->as.array.len;
  out->entries = calloc(n + 1, sizeof(SomJson *));
  for (size_t i = 0; i < n; i++) {
    const SomJson *e = list->as.array.items[i];
    char *k = key_of(e, item_key);
    if (k == NULL)
      continue;
    long long at = index_of(&out->keys, k);
    if (at >= 0) {
      out->entries[at] = e;
      free(k);
    } else {
      out->entries[out->keys.len] = e;
      som_strlist_push(&out->keys, k);
    }
  }
}

static void by_key_free(ByKey *b) {
  som_strlist_free(&b->keys);
  free(b->entries);
}

static const SomJson *by_key_get(const ByKey *b, const char *key,
                                 int *present) {
  long long at = index_of(&b->keys, key);
  *present = at >= 0;
  return at >= 0 ? b->entries[at] : NULL;
}

static int any_unkeyed(const SomJson *list, const char *item_key) {
  for (size_t i = 0; list != NULL && i < list->as.array.len; i++) {
    char *k = key_of(list->as.array.items[i], item_key);
    if (k == NULL)
      return 1;
    free(k);
  }
  return 0;
}

/* `ours` and `theirs` merged against `base` (the Dart `_mergeData`). Owned,
 * NULL for null. */
static SomJson *merge_data(const SomJson *base, const SomJson *ours,
                           const SomJson *theirs, const char *item_key,
                           const char *at, SomStrList *places,
                           const char *prefer) {
  base = nn(base);
  ours = nn(ours);
  theirs = nn(theirs);
  if (same_json(ours, theirs) || same_json(theirs, base))
    return clone_or_null(ours);
  if (same_json(ours, base))
    return clone_or_null(theirs);
  if (ours != NULL && theirs != NULL && ours->type == SOM_JSON_OBJECT &&
      theirs->type == SOM_JSON_OBJECT &&
      (base == NULL || base->type == SOM_JSON_OBJECT)) {
    SomJson *out = som_json_new_object();
    SomStrList keys;
    som_strlist_init(&keys);
    for (size_t i = 0; i < ours->as.object.len; i++)
      if (index_of(&keys, ours->as.object.members[i].key) < 0)
        som_strlist_push_copy(&keys, ours->as.object.members[i].key);
    for (size_t i = 0; i < theirs->as.object.len; i++)
      if (index_of(&keys, theirs->as.object.members[i].key) < 0)
        som_strlist_push_copy(&keys, theirs->as.object.members[i].key);
    for (size_t i = 0; i < keys.len; i++) {
      const char *k = keys.items[i];
      int in_o, in_t, in_b;
      const SomJson *ov = member_of(ours, k, &in_o);
      const SomJson *tv = member_of(theirs, k, &in_t);
      const SomJson *bv = member_of(base, k, &in_b);
      char *sub = fmt("%s/%s", at, k);
      SomJson *v = merge_data(bv, in_o ? ov : NULL, in_t ? tv : NULL, NULL, sub,
                              places, prefer);
      free(sub);
      int removed = (!in_o && in_b && same_json(tv, bv)) ||
                    (!in_t && in_b && same_json(ov, bv));
      if (!removed && v != NULL)
        som_json_object_put(out, k, v);
      else if (v != NULL)
        som_json_free(v);
    }
    som_strlist_free(&keys);
    return out;
  }
  if (item_key != NULL && ours != NULL && theirs != NULL &&
      ours->type == SOM_JSON_ARRAY && theirs->type == SOM_JSON_ARRAY &&
      (base == NULL || base->type == SOM_JSON_ARRAY)) {
    if (any_unkeyed(ours, item_key) || any_unkeyed(theirs, item_key) ||
        any_unkeyed(base, item_key)) {
      som_strlist_push_copy(places, at);
      return clone_or_null(preferred(prefer, base, ours, theirs));
    }
    ByKey b, o, t;
    by_key(base, item_key, &b);
    by_key(ours, item_key, &o);
    by_key(theirs, item_key, &t);
    SomStrList order;
    som_strlist_copy(&order, &o.keys);
    for (size_t i = 0; i < t.keys.len; i++)
      if (index_of(&o.keys, t.keys.items[i]) < 0)
        som_strlist_push_copy(&order, t.keys.items[i]);
    SomJson *out = som_json_new_array();
    for (size_t i = 0; i < order.len; i++) {
      const char *k = order.items[i];
      int in_o, in_t, in_b;
      const SomJson *ov = by_key_get(&o, k, &in_o);
      const SomJson *tv = by_key_get(&t, k, &in_t);
      const SomJson *bv = by_key_get(&b, k, &in_b);
      if (in_b && !in_o && same_json(tv, bv))
        continue;
      if (in_b && !in_t && same_json(ov, bv))
        continue;
      char *sub = fmt("%s/%s", at, k);
      if (in_b && (!in_o || !in_t)) {
        som_strlist_push(places, sub);
        const SomJson *v = preferred(prefer, bv, ov, tv);
        if (nn(v) != NULL)
          som_json_array_push(out, som_json_clone(v));
        continue;
      }
      SomJson *v = merge_data(bv, ov, tv, NULL, sub, places, prefer);
      free(sub);
      som_json_array_push(out, v != NULL ? v : som_json_new_null());
    }
    som_strlist_free(&order);
    by_key_free(&b);
    by_key_free(&o);
    by_key_free(&t);
    return out;
  }
  som_strlist_push_copy(places, at);
  return clone_or_null(preferred(prefer, base, ours, theirs));
}

/* The data of a raw embedded text: 1 with `*out` (owned, NULL for none), 0
 * when it does not read. */
static int embedded_data(Tw *t, const char *raw, SomJson **out) {
  const char *v = seen_as(t, raw);
  *out = NULL;
  if (v[0] == '\0')
    return 1;
  if (spec_is_embedded_rendition_text(v))
    return 0;
  SpecEmbeddedParse p;
  spec_embedded_parse_yaml(v, &p);
  int ok = p.value != NULL && p.errors_len == 0;
  if (ok) {
    *out = nn(p.value) ? p.value : NULL;
    if (*out == NULL)
      som_json_free(p.value);
    p.value = NULL;
  }
  spec_embedded_parse_free(&p);
  return ok;
}

/* The canonical text of embedded data `v` at `path` (pooled). */
static char *embedded_text(Tw *t, const char *path, const SomJson *v) {
  if (v == NULL)
    return keep(t, som_strdup(""));
  char *yaml = spec_write_embedded_yaml(v, NULL);
  if (yaml == NULL)
    yaml = som_strdup("");
  size_t n = strlen(yaml);
  while (n > 0 && (yaml[n - 1] == ' ' || yaml[n - 1] == '\n' ||
                   yaml[n - 1] == '\t' || yaml[n - 1] == '\r'))
    yaml[--n] = '\0';
  char *canon = spec_embedded_canonical_text(t->o->model, path, yaml, NULL);
  if (canon != NULL) {
    free(yaml);
    return keep(t, canon);
  }
  return keep(t, yaml);
}

/* An embedded value both sides changed, merged as data; 0 when one of the
 * three does not read as YAML. */
static int merge_embedded(Tw *t, const char *path,
                          const SpecEmbeddedContent *def, const char *base,
                          const char *ours, const char *theirs) {
  SomJson *bd = NULL, *od = NULL, *td = NULL;
  int ok = embedded_data(t, base, &bd) && embedded_data(t, ours, &od) &&
           embedded_data(t, theirs, &td);
  if (!ok) {
    som_json_free(bd);
    som_json_free(od);
    som_json_free(td);
    return 0;
  }
  const char *item_key =
      def->item_key != NULL && def->item_key[0] != '\0' ? def->item_key : NULL;
  SomStrList places;
  som_strlist_init(&places);
  SomJson *with_base = merge_data(bd, od, td, item_key, "", &places, "base");
  if (places.len == 0) {
    spec_document_set_content(t->merged, path,
                              embedded_text(t, path, with_base));
    ADD_CHANGE(t->report, merged, path, NULL, "both", "changed");
  } else {
    SomStrList ignored;
    som_strlist_init(&ignored);
    SomJson *with_ours = merge_data(bd, od, td, item_key, "", &ignored, "ours");
    SomJson *with_theirs =
        merge_data(bd, od, td, item_key, "", &ignored, "theirs");
    som_strlist_free(&ignored);
    char *wb = embedded_text(t, path, with_base);
    spec_document_set_content(t->merged, path,
                              t->o->conflict_keeps_ours ? ours : wb);
    append(t, outside_of(t, path),
           conflict(t, "Conflicting changes", path, wb,
                    embedded_text(t, path, with_ours),
                    embedded_text(t, path, with_theirs), path, NULL, -1));
    som_json_free(with_ours);
    som_json_free(with_theirs);
  }
  som_strlist_free(&places);
  som_json_free(with_base);
  som_json_free(bd);
  som_json_free(od);
  som_json_free(td);
  return 1;
}

static void units_of(const char *v, SomStrList *out) {
  SpecReviewPieces ps;
  spec_review_pieces(v, &ps);
  som_strlist_init(out);
  for (size_t i = 0; i < ps.len; i++)
    som_strlist_push_copy(out, ps.items[i].text);
  spec_review_pieces_free(&ps);
}

/* A content value both sides changed. */
static void merge_content(Tw *t, const char *path, const char *base,
                          const char *ours, const char *theirs) {
  SpecEmbeddedContent def;
  if (spec_embedded_content_at(t->o->model, path, &def)) {
    int done = merge_embedded(t, path, &def, base, ours, theirs);
    spec_embedded_content_free(&def);
    if (done)
      return;
  }
  if (!spec_rm_is_text(&t->refl, path, NULL)) {
    append(
        t, outside_of(t, path),
        conflict(t, "Value changed", path, base, ours, theirs, path, NULL, -1));
    return;
  }
  SomStrList bu, ou, tu, rb, ro, rt;
  units_of(seen_as(t, base), &bu);
  units_of(seen_as(t, ours), &ou);
  units_of(seen_as(t, theirs), &tu);
  units_of(base, &rb);
  units_of(ours, &ro);
  units_of(theirs, &rt);
  int aligned = rb.len == bu.len && ro.len == ou.len && rt.len == tu.len;
  if (!aligned || bu.len != ou.len || bu.len != tu.len) {
    const char *kept = t->o->conflict_keeps_ours ? ours : base;
    char *block = conflict(t, "Conflicting changes", path, base, ours, theirs,
                           path, NULL, -1);
    char *v =
        kept[0] != '\0' ? fmt("%s\n\n%s", kept, block) : som_strdup(block);
    spec_document_set_content(t->merged, path, v);
    free(v);
  } else {
    SomStrList out;
    som_strlist_init(&out);
    for (size_t u = 0; u < bu.len; u++) {
      if (strcmp(ou.items[u], tu.items[u]) == 0 ||
          strcmp(tu.items[u], bu.items[u]) == 0) {
        som_strlist_push_copy(&out, ro.items[u]);
      } else if (strcmp(ou.items[u], bu.items[u]) == 0) {
        som_strlist_push_copy(&out, rt.items[u]);
      } else {
        som_strlist_push_copy(&out, t->o->conflict_keeps_ours ? ro.items[u]
                                                              : rb.items[u]);
        char *text = keep(t, fmt("%s, paragraph %zu", path, u));
        som_strlist_push_copy(
            &out, conflict(t, "Conflicting changes", text, rb.items[u],
                           ro.items[u], rt.items[u], path, NULL, (long long)u));
      }
    }
    char *v = som_strlist_join(&out, "\n\n");
    spec_document_set_content(t->merged, path, v);
    free(v);
    som_strlist_free(&out);
    ADD_CHANGE(t->report, merged, path, NULL, "both", "changed");
  }
  som_strlist_free(&bu);
  som_strlist_free(&ou);
  som_strlist_free(&tu);
  som_strlist_free(&rb);
  som_strlist_free(&ro);
  som_strlist_free(&rt);
}

static const char *kind_of(const char *from, const char *to) {
  return from == NULL ? "added" : to == NULL ? "removed" : "changed";
}

static void values(Tw *t) {
  SomMap bv, ov, tv;
  read_values(t, &t->b, &bv);
  read_values(t, &t->us, &ov);
  read_values(t, &t->th, &tv);
  SomMap all;
  som_map_init(&all);
  for (size_t i = 0; i < bv.len; i++)
    som_map_set(&all, bv.entries[i].key, "");
  for (size_t i = 0; i < ov.len; i++)
    som_map_set(&all, ov.entries[i].key, "");
  for (size_t i = 0; i < tv.len; i++)
    som_map_set(&all, tv.entries[i].key, "");
  for (size_t i = 0; i < all.len; i++) {
    const char *k = all.entries[i].key;
    char kind = k[0];
    const char *node_start = k + 2;
    const char *sep = strchr(node_start, KEY_SEP);
    char *node = keep(t, som_strdup_n(node_start, (size_t)(sep - node_start)));
    const char *field = sep[1] == '\0' ? NULL : sep + 1;
    const char *raw_base = som_map_get(&bv, k);
    const char *raw_ours = som_map_get(&ov, k);
    const char *raw_theirs = in_scope(t, node) ? som_map_get(&tv, k) : raw_ours;
    if (under_any(node, &t->kept_removed_by_them))
      raw_theirs = raw_ours;
    if (under_any(node, &t->kept_removed_by_us))
      raw_ours = raw_theirs;
    if (under_any(node, &t->colliding))
      raw_theirs = raw_ours;
    if (kind == 'x' && !t->o->merge_change_ids)
      continue;
    const char *base = kind == 'x' ? raw_base : seen_as(t, raw_base);
    const char *ours = kind == 'x' ? raw_ours : seen_as(t, raw_ours);
    const char *theirs = kind == 'x' ? raw_theirs : seen_as(t, raw_theirs);
    const char *label = kind == 'h'   ? "headline"
                        : kind == 's' ? "codeSpec"
                        : kind == 'u' ? "units"
                        : kind == 'x' ? "changes"
                                      : field;
    char *path = merged_path(t, node);
    if (path == NULL)
      continue;
    if (str_eq(ours, theirs)) {
      if (!str_eq(ours, base)) {
        const char *from = under_any(node, &t->kept_removed_by_them) ||
                                   under_any(node, &t->colliding)
                               ? "ours"
                           : under_any(node, &t->kept_removed_by_us) ? "theirs"
                                                                     : "both";
        ADD_CHANGE(t->report, merged, path, label, from, kind_of(base, ours));
      }
      continue;
    }
    if (str_eq(theirs, base)) {
      ADD_CHANGE(t->report, merged, path, label, "ours", kind_of(base, ours));
      continue;
    }
    if (kind == 'x') {
      merge_changes(t, path, base, ours, theirs);
      continue;
    }
    if (kind == 'f' && !str_eq(ours, base) && is_derived(t, path, field)) {
      ADD_CHANGE(t->report, merged, path, label, "ours", kind_of(base, ours));
      continue;
    }
    if (str_eq(ours, base)) {
      put_value(t, kind, path, field, raw_theirs);
      ADD_CHANGE(t->report, merged, path, label, "theirs",
                 kind_of(base, theirs));
      continue;
    }
    put_value(t, kind, path, field,
              t->o->conflict_keeps_ours ? raw_ours : raw_base);
    const char *b0 = base ? base : "", *o0 = ours ? ours : "",
               *t0 = theirs ? theirs : "";
    switch (kind) {
    case 'c':
      merge_content(t, path, raw_base ? raw_base : "", raw_ours ? raw_ours : "",
                    raw_theirs ? raw_theirs : "");
      break;
    case 'f':
      append(t, path,
             conflict(t,
                      spec_rm_is_text(&t->refl, path, field)
                          ? "Conflicting changes"
                          : "Value changed",
                      keep(t, fmt("%s %s", path, field)), b0, o0, t0, path,
                      field, -1));
      break;
    case 'h':
      append(t, home_of(t, path),
             conflict(t, "Headline changed", path, b0, o0, t0, path, "headline",
                      -1));
      break;
    default:
      append(t, home_of(t, path),
             conflict(t, "Value changed", keep(t, fmt("%s %s", path, label)),
                      b0, o0, t0, path, label, -1));
      break;
    }
  }
  som_map_free(&all);
  som_map_free(&bv);
  som_map_free(&ov);
  som_map_free(&tv);
}

/* ---- renames ------------------------------------------------------------- */

static int word_char(char c) {
  return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') ||
         (c >= '0' && c <= '9') || c == '_' || c == '-';
}

/* `v` with every renamed id (a whole token) named by its new id. Owned. */
static char *rename_ids(const Tw *t, const SomStrList *ids, const char *v) {
  SomBuf b;
  som_buf_init(&b);
  size_t n = strlen(v);
  for (size_t i = 0; i < n;) {
    int done = 0;
    if (i == 0 || !word_char(v[i - 1])) {
      for (size_t k = 0; k < ids->len && !done; k++) {
        size_t l = strlen(ids->items[k]);
        if (strncmp(v + i, ids->items[k], l) == 0 && !word_char(v[i + l])) {
          som_buf_puts(&b, som_map_get(&t->renames, ids->items[k]));
          i += l;
          done = 1;
        }
      }
    }
    if (!done)
      som_buf_putc(&b, v[i++]);
  }
  return som_buf_take(&b);
}

static int taken(const Tw *t, const char *p) {
  for (size_t i = 0; i < t->from_theirs.len; i++) {
    if (spec_rm_under(p, t->from_theirs.items[i]))
      return 1;
  }
  return 0;
}

static void apply_renames(Tw *t) {
  if (t->renamed_ids.len == 0)
    return;
  SomStrList ids;
  som_strlist_copy(&ids, &t->renamed_ids);
  /* By length, the longest first (stably). */
  for (size_t i = 1; i < ids.len; i++) {
    char *x = ids.items[i];
    size_t j = i;
    while (j > 0 && strlen(ids.items[j - 1]) < strlen(x)) {
      ids.items[j] = ids.items[j - 1];
      j--;
    }
    ids.items[j] = x;
  }
  SomStrList paths;
  spec_document_content_paths(t->merged, &paths);
  for (size_t i = 0; i < paths.len; i++) {
    if (!taken(t, paths.items[i]))
      continue;
    const char *v = spec_document_content(t->merged, paths.items[i]);
    char *r = rename_ids(t, &ids, v);
    if (strcmp(r, v) != 0)
      spec_document_set_content(t->merged, paths.items[i], r);
    free(r);
  }
  som_strlist_free(&paths);
  spec_document_form_paths(t->merged, &paths);
  for (size_t i = 0; i < paths.len; i++) {
    if (!taken(t, paths.items[i]))
      continue;
    SomStrList fields;
    spec_document_form_field_names(t->merged, paths.items[i], &fields);
    for (size_t f = 0; f < fields.len; f++) {
      const char *v =
          spec_document_form_field(t->merged, paths.items[i], fields.items[f]);
      char *r = rename_ids(t, &ids, v);
      if (strcmp(r, v) != 0)
        spec_document_set_form_field(t->merged, paths.items[i], fields.items[f],
                                     r);
      free(r);
    }
    som_strlist_free(&fields);
  }
  som_strlist_free(&paths);
  som_strlist_free(&ids);
}

/* The highest `X-<n>` of the conflict blocks `doc` holds already. */
static long long highest_conflict_id(const SpecDocument *doc) {
  long long n = 0;
  SomStrList paths;
  spec_document_content_paths(doc, &paths);
  for (size_t i = 0; i < paths.len; i++) {
    const char *v = spec_document_content(doc, paths.items[i]);
    for (const char *at = strstr(v, "**X-"); at != NULL;
         at = strstr(at + 1, "**X-")) {
      const char *d = at + 4;
      if (*d < '0' || *d > '9')
        continue;
      long long k = 0;
      while (*d >= '0' && *d <= '9')
        k = k * 10 + (*d++ - '0');
      if (k > n)
        n = k;
    }
  }
  som_strlist_free(&paths);
  return n;
}

void spec_merge_three_way(const SpecDocument *base, const SpecDocument *ours,
                          const SpecDocument *theirs,
                          const SpecThreeWayOptions *options,
                          SpecThreeWayResult *out) {
  spec_three_way_report_init(&out->report);
  Tw t;
  memset(&t, 0, sizeof t);
  t.o = options;
  t.refl = spec_reflection_make(options->model);
  t.merged = copy_document(ours);
  t.report = &out->report;
  side_init(&t.b, base, &t.refl);
  side_init(&t.us, ours, &t.refl);
  side_init(&t.th, theirs, &t.refl);
  t.next_conflict = highest_conflict_id(t.merged);
  som_strlist_init(&t.append_keys);
  som_strlist_init(&t.colliding);
  som_map_init(&t.renames);
  som_strlist_init(&t.renamed_ids);
  som_strlist_init(&t.from_theirs);
  som_strlist_init(&t.kept_removed_by_us);
  som_strlist_init(&t.kept_removed_by_them);
  som_strlist_init(&t.pool);
  t.scope = options->path == NULL ? NULL : identity(&t, &t.us, options->path);

  structure(&t);
  values(&t);
  apply_renames(&t);
  for (size_t i = 0; i < t.append_keys.len; i++) {
    const char *path = t.append_keys.items[i];
    const char *value = spec_document_content(t.merged, path);
    SomStrList parts;
    som_strlist_init(&parts);
    if (value != NULL && value[0] != '\0')
      som_strlist_push_copy(&parts, value);
    for (size_t k = 0; k < t.append_blocks[i].len; k++)
      som_strlist_push_copy(&parts, t.append_blocks[i].items[k]);
    char *v = som_strlist_join(&parts, "\n\n");
    spec_document_set_content(t.merged, path, v);
    free(v);
    som_strlist_free(&parts);
  }

  out->merged = t.merged;
  for (size_t i = 0; i < t.append_keys.len; i++)
    som_strlist_free(&t.append_blocks[i]);
  free(t.append_blocks);
  som_strlist_free(&t.append_keys);
  som_strlist_free(&t.colliding);
  som_map_free(&t.renames);
  som_strlist_free(&t.renamed_ids);
  som_strlist_free(&t.from_theirs);
  som_strlist_free(&t.kept_removed_by_us);
  som_strlist_free(&t.kept_removed_by_them);
  side_free(&t.b);
  side_free(&t.us);
  side_free(&t.th);
  som_strlist_free(&t.pool);
}

/* ---- fragments ----------------------------------------------------------- */

static DocFormEntry *json_form(DocumentJson *j, const char *key) {
  for (size_t i = 0; i < j->forms_len; i++) {
    if (strcmp(j->forms[i].key, key) == 0)
      return &j->forms[i];
  }
  DocFormEntry e;
  e.key = som_strdup(key);
  som_map_init(&e.fields);
  PUSH(j->forms, j->forms_len, j->forms_cap, e);
  return &j->forms[j->forms_len - 1];
}

/* The first fragment (index) owning `path` or its nearest ancestor. */
static size_t owner_of(const SomMap *owner, CanonicalPaths *canon,
                       const char *path) {
  char *c = spec_rm_canonical_of(canon, path);
  size_t out = 0;
  for (size_t len = strlen(c);;) {
    char *prefix = som_strdup_n(c, len);
    const char *o = som_map_get(owner, prefix);
    free(prefix);
    if (o != NULL) {
      out = (size_t)atoll(o);
      break;
    }
    while (len > 0 && c[len - 1] != '/')
      len--;
    if (len == 0)
      break;
    len--;
  }
  free(c);
  return out;
}

static void own(SomMap *owner, CanonicalPaths *canon, const char *path,
                size_t fragment) {
  char *c = spec_rm_canonical_of(canon, path);
  if (som_map_get(owner, c) == NULL) {
    char num[32];
    snprintf(num, sizeof num, "%zu", fragment);
    som_map_set(owner, c, num);
  }
  free(c);
}

void spec_split_into_fragments(const SpecModel *model,
                               const SpecDocument *merged,
                               const SpecAssemblyFragment *fragments,
                               size_t fragments_len, SpecDocument **out) {
  SpecReflection refl = spec_reflection_make(model);
  SomMap owner;
  som_map_init(&owner);
  for (size_t f = 0; f < fragments_len; f++) {
    const SpecDocument *doc = fragments[f].document;
    CanonicalPaths canon;
    spec_rm_canonical_init(&canon, doc, &refl);
    SomStrList paths;
#define OWN_ALL(fn)                                                            \
  do {                                                                         \
    fn(doc, &paths);                                                           \
    for (size_t i_ = 0; i_ < paths.len; i_++)                                  \
      own(&owner, &canon, paths.items[i_], f);                                 \
    som_strlist_free(&paths);                                                  \
  } while (0)
    OWN_ALL(spec_document_content_paths);
    OWN_ALL(spec_document_form_paths);
    OWN_ALL(spec_document_headline_paths);
    OWN_ALL(spec_document_code_spec_paths);
    OWN_ALL(spec_document_units_paths);
    OWN_ALL(spec_document_changes_paths);
#undef OWN_ALL
    spec_document_list_paths(doc, &paths);
    for (size_t i = 0; i < paths.len; i++) {
      own(&owner, &canon, paths.items[i], f);
      const SomStrList *items = spec_document_list_items(doc, paths.items[i]);
      for (size_t k = 0; items != NULL && k < items->len; k++)
        own(&owner, &canon, items->items[k], f);
    }
    som_strlist_free(&paths);
    spec_rm_canonical_free(&canon);
  }
  CanonicalPaths canon;
  spec_rm_canonical_init(&canon, merged, &refl);
  DocumentJson json;
  spec_document_to_json(merged, &json);
  DocumentJson *parts = calloc(fragments_len + 1, sizeof(DocumentJson));
  for (size_t f = 0; f < fragments_len; f++)
    document_json_init(&parts[f]);
#define SPLIT_MAP(member)                                                      \
  for (size_t i = 0; i < json.member.len; i++) {                               \
    size_t o_ = owner_of(&owner, &canon, json.member.entries[i].key);          \
    som_map_set(&parts[o_].member, json.member.entries[i].key,                 \
                json.member.entries[i].val);                                   \
  }
  SPLIT_MAP(content)
  SPLIT_MAP(headlines)
  SPLIT_MAP(code_specs)
  SPLIT_MAP(units)
  SPLIT_MAP(changes)
#undef SPLIT_MAP
  for (size_t i = 0; i < json.forms_len; i++) {
    const DocFormEntry *e = &json.forms[i];
    size_t o = owner_of(&owner, &canon, e->key);
    for (size_t k = 0; k < e->fields.len; k++) {
      DocFormEntry *dst = json_form(&parts[o], e->key);
      som_map_set(&dst->fields, e->fields.entries[k].key,
                  e->fields.entries[k].val);
    }
  }
  for (size_t i = 0; i < json.lists_len; i++) {
    const DocListEntry *e = &json.lists[i];
    size_t o = owner_of(&owner, &canon, e->key);
    DocListEntry *dst = document_json_list_entry(&parts[o], e->key);
    dst->seq = e->seq;
    som_strlist_free(&dst->items);
    som_strlist_copy(&dst->items, &e->items);
    for (size_t k = 0; k < e->ids.len; k++)
      som_map_set(&dst->ids, e->ids.entries[k].key, e->ids.entries[k].val);
  }
  for (size_t f = 0; f < fragments_len; f++) {
    out[f] = malloc(sizeof(SpecDocument));
    spec_document_init(out[f]);
    spec_document_load_json(out[f], &parts[f]);
    document_json_free(&parts[f]);
  }
  free(parts);
  document_json_free(&json);
  spec_rm_canonical_free(&canon);
  som_map_free(&owner);
}
