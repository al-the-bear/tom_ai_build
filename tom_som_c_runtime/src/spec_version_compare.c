/* spec_version_compare — two versions of one document compared value by
 * value. A port of the Dart reference `spec_version_compare.dart`; see
 * include/spec_version_compare.h. */
#include "spec_version_compare.h"

#include <stdlib.h>
#include <string.h>

#include "spec_change_marks.h"
#include "spec_embedded_api.h"
#include "spec_meta_bridge.h"
#include "spec_rcy_internal.h"
#include "spec_reflection.h"
#include "spec_review_annotations.h"
#include "spec_section_id.h"
#include "spec_value_markdown.h"

/* ---- names ------------------------------------------------------------- */

const char *spec_compare_view_name(SpecCompareView v) {
  return v == SPEC_COMPARE_VIEW_RAW ? "raw" : "release";
}

int spec_compare_view_from_name(const char *name, SpecCompareView *out) {
  if (name == NULL)
    return 0;
  if (strcmp(name, "release") == 0) {
    *out = SPEC_COMPARE_VIEW_RELEASE;
    return 1;
  }
  if (strcmp(name, "raw") == 0) {
    *out = SPEC_COMPARE_VIEW_RAW;
    return 1;
  }
  return 0;
}

const char *spec_version_change_kind_name(SpecVersionChangeKind k) {
  switch (k) {
  case SPEC_VERSION_CHANGE_ADDED:
    return "added";
  case SPEC_VERSION_CHANGE_REMOVED:
    return "removed";
  default:
    return "changed";
  }
}

const char *spec_version_value_kind_name(SpecVersionValueKind k) {
  static const char *names[] = {"content", "formField", "headline", "codeSpec",
                                "units",   "item",      "itemId",   "order"};
  return names[k];
}

/* ---- embedded changes --------------------------------------------------- */

void spec_embedded_changes_init(SpecEmbeddedChanges *l) {
  l->items = NULL;
  l->len = l->cap = 0;
}

static void ec_free(SpecEmbeddedChange *c) {
  free(c->key);
  free(c->pointer);
  som_json_free(c->old_value);
  som_json_free(c->new_value);
}

void spec_embedded_changes_free(SpecEmbeddedChanges *l) {
  for (size_t i = 0; i < l->len; i++)
    ec_free(&l->items[i]);
  free(l->items);
  spec_embedded_changes_init(l);
}

/* A copy of `v`, NULL for NULL and for a JSON null. */
static SomJson *json_or_null(const SomJson *v) {
  if (v == NULL || v->type == SOM_JSON_NULL)
    return NULL;
  return som_json_clone(v);
}

static void ec_push(SpecEmbeddedChanges *l, SpecVersionChangeKind kind,
                    const char *key, const char *pointer, const SomJson *old,
                    const SomJson *new_value) {
  if (l->len == l->cap) {
    l->cap = l->cap ? l->cap * 2 : 4;
    l->items = realloc(l->items, l->cap * sizeof *l->items);
  }
  SpecEmbeddedChange *c = &l->items[l->len++];
  c->kind = kind;
  c->key = rcy_dup(key);
  c->pointer = som_strdup(pointer);
  c->old_value = json_or_null(old);
  c->new_value = json_or_null(new_value);
}

void spec_embedded_changes_copy(SpecEmbeddedChanges *dst,
                                const SpecEmbeddedChanges *src) {
  spec_embedded_changes_init(dst);
  for (size_t i = 0; i < src->len; i++) {
    const SpecEmbeddedChange *c = &src->items[i];
    ec_push(dst, c->kind, c->key, c->pointer, c->old_value, c->new_value);
  }
}

static char *json_text(const SomJson *v) {
  return v == NULL ? som_strdup("null") : spec_json_encode(v);
}

static void put_key(SomBuf *b, int *first, const char *key) {
  if (!*first)
    som_buf_putc(b, ',');
  *first = 0;
  char *k = som_json_encode_str(key);
  som_buf_puts(b, k);
  free(k);
  som_buf_putc(b, ':');
}

static void put_str(SomBuf *b, int *first, const char *key, const char *v) {
  put_key(b, first, key);
  if (v == NULL) {
    som_buf_puts(b, "null");
    return;
  }
  char *s = som_json_encode_str(v);
  som_buf_puts(b, s);
  free(s);
}

static void put_raw(SomBuf *b, int *first, const char *key, char *owned) {
  put_key(b, first, key);
  som_buf_puts(b, owned);
  free(owned);
}

char *spec_embedded_change_to_json(const SpecEmbeddedChange *c) {
  SomBuf b;
  som_buf_init(&b);
  int first = 1;
  som_buf_putc(&b, '{');
  put_str(&b, &first, "kind", spec_version_change_kind_name(c->kind));
  put_str(&b, &first, "key", c->key);
  put_str(&b, &first, "pointer", c->pointer);
  put_raw(&b, &first, "old", json_text(c->old_value));
  put_raw(&b, &first, "new", json_text(c->new_value));
  som_buf_putc(&b, '}');
  return som_buf_take(&b);
}

/* ---- version changes ---------------------------------------------------- */

void spec_version_change_free(SpecVersionChange *c) {
  free(c->path);
  free(c->from_path);
  free(c->field);
  free(c->section);
  free(c->section_id);
  free(c->old_value);
  free(c->new_value);
  spec_embedded_changes_free(&c->embedded);
  c->has_embedded = 0;
}

void spec_version_change_copy(SpecVersionChange *dst,
                              const SpecVersionChange *src) {
  dst->kind = src->kind;
  dst->what = src->what;
  dst->path = rcy_dup(src->path);
  dst->from_path = rcy_dup(src->from_path);
  dst->field = rcy_dup(src->field);
  dst->section = rcy_dup(src->section);
  dst->section_id = rcy_dup(src->section_id);
  dst->old_value = rcy_dup(src->old_value);
  dst->new_value = rcy_dup(src->new_value);
  dst->has_embedded = src->has_embedded;
  spec_embedded_changes_copy(&dst->embedded, &src->embedded);
}

char *spec_version_change_to_json(const SpecVersionChange *c) {
  SomBuf b;
  som_buf_init(&b);
  int first = 1;
  som_buf_putc(&b, '{');
  put_str(&b, &first, "kind", spec_version_change_kind_name(c->kind));
  put_str(&b, &first, "what", spec_version_value_kind_name(c->what));
  put_str(&b, &first, "path", c->path);
  put_str(&b, &first, "fromPath", c->from_path);
  put_str(&b, &first, "field", c->field);
  put_str(&b, &first, "section", c->section);
  put_str(&b, &first, "sectionId", c->section_id);
  put_str(&b, &first, "old", c->old_value);
  put_str(&b, &first, "new", c->new_value);
  put_key(&b, &first, "embedded");
  if (!c->has_embedded) {
    som_buf_puts(&b, "null");
  } else {
    som_buf_putc(&b, '[');
    for (size_t i = 0; i < c->embedded.len; i++) {
      if (i > 0)
        som_buf_putc(&b, ',');
      char *e = spec_embedded_change_to_json(&c->embedded.items[i]);
      som_buf_puts(&b, e);
      free(e);
    }
    som_buf_putc(&b, ']');
  }
  som_buf_putc(&b, '}');
  return som_buf_take(&b);
}

void spec_version_comparison_init(SpecVersionComparison *c) {
  c->changes = NULL;
  c->len = c->cap = 0;
  som_strlist_init(&c->renamed_from);
  som_strlist_init(&c->renamed_to);
}

void spec_version_comparison_free(SpecVersionComparison *c) {
  for (size_t i = 0; i < c->len; i++)
    spec_version_change_free(&c->changes[i]);
  free(c->changes);
  som_strlist_free(&c->renamed_from);
  som_strlist_free(&c->renamed_to);
  spec_version_comparison_init(c);
}

const char *spec_version_comparison_renamed(const SpecVersionComparison *c,
                                            const char *path) {
  long i = rcy_index_of(&c->renamed_from, path);
  return i < 0 ? NULL : c->renamed_to.items[i];
}

char *spec_version_comparison_to_json(const SpecVersionComparison *c) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "{\"changes\":[");
  for (size_t i = 0; i < c->len; i++) {
    if (i > 0)
      som_buf_putc(&b, ',');
    char *x = spec_version_change_to_json(&c->changes[i]);
    som_buf_puts(&b, x);
    free(x);
  }
  som_buf_puts(&b, "],\"renamed\":{");
  int first = 1;
  for (size_t i = 0; i < c->renamed_from.len; i++)
    put_str(&b, &first, c->renamed_from.items[i], c->renamed_to.items[i]);
  som_buf_puts(&b, "}}");
  return som_buf_take(&b);
}

/* ---- the views ---------------------------------------------------------- */

static int has_markup(const char *v) {
  return strchr(v, '{') != NULL || strchr(v, '>') != NULL;
}

char *spec_compare_view_text(const char *value, SpecCompareView view) {
  if (view == SPEC_COMPARE_VIEW_RAW || !has_markup(value))
    return som_strdup(value);
  char *blocks = spec_remove_annotation_blocks_text(value);
  char *out = spec_release_clean_text(blocks);
  free(blocks);
  return out;
}

char *spec_round_original_text(const char *value) {
  if (!has_markup(value))
    return som_strdup(value);
  char *blocks = spec_remove_annotation_blocks_text(value);
  char *out = spec_apply_inline_marks_text(blocks, 0);
  free(blocks);
  return out;
}

/* ---- the section ids of list items --------------------------------------- */

typedef struct {
  const SpecModel *model;
  SpecReflection refl;
  SomStrList tree_types;
  SomMetaTree **trees;
  SomStrList node_lists;
  const SomMetaNode **nodes;
  size_t nodes_cap;
} ItemIds;

static void ids_init(ItemIds *ids, const SpecModel *model) {
  memset(ids, 0, sizeof *ids);
  ids->model = model;
  if (model != NULL)
    ids->refl = spec_reflection_make(model);
  som_strlist_init(&ids->tree_types);
  som_strlist_init(&ids->node_lists);
}

static void ids_free(ItemIds *ids) {
  for (size_t i = 0; i < ids->tree_types.len; i++)
    som_meta_tree_free(ids->trees[i]);
  free(ids->trees);
  free(ids->nodes);
  som_strlist_free(&ids->tree_types);
  som_strlist_free(&ids->node_lists);
}

static const SomMetaNode *ids_node_lookup(ItemIds *ids, const char *list) {
  if (ids->model == NULL)
    return NULL;
  const char *slash = strchr(list, '/');
  char *first = slash == NULL ? som_strdup(list)
                              : som_strdup_n(list, (size_t)(slash - list));
  const SpecRoot *root = spec_reflection_root_for_segment(&ids->refl, first);
  free(first);
  if (root == NULL)
    return NULL;
  long t = rcy_index_of(&ids->tree_types, root->type);
  if (t < 0) {
    SomMetaTree *tree = som_build_meta_tree(ids->model, root->type, NULL);
    if (tree == NULL)
      return NULL;
    t = (long)ids->tree_types.len;
    ids->trees =
        realloc(ids->trees, (ids->tree_types.len + 1) * sizeof(SomMetaTree *));
    ids->trees[t] = tree;
    som_strlist_push_copy(&ids->tree_types, root->type);
  }
  return som_meta_tree_by_path(ids->trees[t], list);
}

static const SomMetaNode *ids_node(ItemIds *ids, const char *list) {
  long i = rcy_index_of(&ids->node_lists, list);
  if (i >= 0)
    return ids->nodes[i];
  const SomMetaNode *n = ids_node_lookup(ids, list);
  if (ids->node_lists.len == ids->nodes_cap) {
    ids->nodes_cap = ids->nodes_cap ? ids->nodes_cap * 2 : 8;
    ids->nodes = realloc(ids->nodes, ids->nodes_cap * sizeof *ids->nodes);
  }
  ids->nodes[ids->node_lists.len] = n;
  som_strlist_push_copy(&ids->node_lists, list);
  return n;
}

static int nonempty(const char *s) { return s != NULL && s[0] != '\0'; }

/* The item's section id, owned; NULL when none. */
static char *ids_of(ItemIds *ids, const SpecDocument *doc, const char *list,
                    const char *item, long long position) {
  const char *stored = spec_document_item_section_id(doc, item);
  if (stored != NULL)
    return som_strdup(stored);
  const SomMetaNode *node = ids_node(ids, list);
  if (node == NULL)
    return NULL;
  const char *pattern = NULL;
  if (nonempty(node->section_id_pattern))
    pattern = node->section_id_pattern;
  else if (node->element_node != NULL &&
           nonempty(node->element_node->section_id_pattern))
    pattern = node->element_node->section_id_pattern;
  const char *stem = nonempty(node->member_name) ? node->member_name
                                                 : som_meta_node_segment(node);
  return spec_effective_list_item_section_id(NULL, pattern, position, stem);
}

/* `<list>-<n>`: the list and the number; 0 when `item` is no item path. */
static int item_path_parts(const char *item, char **list, long long *n) {
  const char *dash = strrchr(item, '-');
  if (dash == NULL || dash[1] == '\0')
    return 0;
  for (const char *p = dash + 1; *p; p++) {
    if (*p < '0' || *p > '9')
      return 0;
  }
  if (list != NULL)
    *list = som_strdup_n(item, (size_t)(dash - item));
  if (n != NULL)
    *n = atoll(dash + 1);
  return 1;
}

char *spec_list_item_section_id(const SpecModel *model, const SpecDocument *doc,
                                const char *item_path) {
  char *list = NULL;
  long long n = 0;
  if (!item_path_parts(item_path, &list, &n))
    return NULL;
  ItemIds ids;
  ids_init(&ids, model);
  char *out = ids_of(&ids, doc, list, item_path, n);
  ids_free(&ids);
  free(list);
  return out;
}

char *spec_list_of_item(const char *item_path) {
  char *list = NULL;
  return item_path_parts(item_path, &list, NULL) ? list : NULL;
}

/* ---- embedded values ---------------------------------------------------- */

int spec_embedded_values_equal(const SomJson *a, const SomJson *b) {
  static SomJson null_value = {SOM_JSON_NULL, {0}};
  return spec_json_equal(a == NULL ? &null_value : a,
                         b == NULL ? &null_value : b);
}

static char *escape_pointer(const char *key) {
  SomBuf b;
  som_buf_init(&b);
  for (const char *p = key; *p; p++) {
    if (*p == '~')
      som_buf_puts(&b, "~0");
    else if (*p == '/')
      som_buf_puts(&b, "~1");
    else
      som_buf_putc(&b, *p);
  }
  return som_buf_take(&b);
}

static int is_obj(const SomJson *v) {
  return v != NULL && v->type == SOM_JSON_OBJECT;
}

static int is_arr(const SomJson *v) {
  return v != NULL && v->type == SOM_JSON_ARRAY;
}

static void diff_place(const SomJson *from, const SomJson *to,
                       const char *pointer, const char *key,
                       SpecEmbeddedChanges *out) {
  if (is_obj(from) && is_obj(to)) {
    for (size_t i = 0; i < to->as.object.len; i++) {
      const char *k = to->as.object.members[i].key;
      char *esc = escape_pointer(k);
      char *p = rcy_fmt("%s/%s", pointer, esc);
      free(esc);
      const SomJson *old = som_json_get(from, k);
      if (old == NULL) {
        ec_push(out, SPEC_VERSION_CHANGE_ADDED, key, p, NULL,
                to->as.object.members[i].value);
      } else {
        diff_place(old, to->as.object.members[i].value, p, key, out);
      }
      free(p);
    }
    for (size_t i = 0; i < from->as.object.len; i++) {
      const char *k = from->as.object.members[i].key;
      if (som_json_get(to, k) != NULL)
        continue;
      char *esc = escape_pointer(k);
      char *p = rcy_fmt("%s/%s", pointer, esc);
      free(esc);
      ec_push(out, SPEC_VERSION_CHANGE_REMOVED, key, p,
              from->as.object.members[i].value, NULL);
      free(p);
    }
    return;
  }
  if (!spec_embedded_values_equal(from, to))
    ec_push(out, SPEC_VERSION_CHANGE_CHANGED, key, pointer, from, to);
}

/* The item-key text of the entry `e`, owned; NULL without the key. */
static char *key_of(const SomJson *e, const char *item_key) {
  if (!is_obj(e))
    return NULL;
  const SomJson *v = som_json_get(e, item_key);
  if (v == NULL)
    return NULL;
  return spec_embedded_key_string(v);
}

void spec_diff_embedded_values(const SomJson *from, const SomJson *to,
                               const char *item_key, SpecEmbeddedChanges *out) {
  spec_embedded_changes_init(out);
  if (item_key != NULL && is_arr(from) && is_arr(to)) {
    size_t nf = from->as.array.len, nt = to->as.array.len;
    SomStrList old_keys; /* key of each keyed old entry */
    som_strlist_init(&old_keys);
    long *old_index = calloc(nf + 1, sizeof(long));
    long *keyless = calloc(nf + 1, sizeof(long));
    size_t keyless_len = 0;
    for (size_t i = 0; i < nf; i++) {
      char *k = key_of(from->as.array.items[i], item_key);
      if (k == NULL || rcy_index_of(&old_keys, k) >= 0) {
        keyless[keyless_len++] = (long)i;
        free(k);
      } else {
        old_index[old_keys.len] = (long)i;
        som_strlist_push(&old_keys, k);
      }
    }
    char *matched = calloc(nf + 1, 1);
    size_t kl = 0;
    SomStrList seen;
    som_strlist_init(&seen);
    for (size_t j = 0; j < nt; j++) {
      const SomJson *e = to->as.array.items[j];
      char *k = key_of(e, item_key);
      long o = -1;
      if (k != NULL && rcy_add(&seen, k)) {
        long at = rcy_index_of(&old_keys, k);
        o = at < 0 ? -1 : old_index[at];
      } else {
        free(k);
        k = NULL;
        o = kl < keyless_len ? keyless[kl] : -1;
        kl++;
      }
      if (o < 0) {
        ec_push(out, SPEC_VERSION_CHANGE_ADDED, k, "", NULL, e);
        free(k);
        continue;
      }
      matched[o] = 1;
      diff_place(from->as.array.items[o], e, "", k, out);
      free(k);
    }
    for (size_t i = 0; i < nf; i++) {
      if (matched[i])
        continue;
      char *k = key_of(from->as.array.items[i], item_key);
      ec_push(out, SPEC_VERSION_CHANGE_REMOVED, k, "", from->as.array.items[i],
              NULL);
      free(k);
    }
    som_strlist_free(&seen);
    som_strlist_free(&old_keys);
    free(old_index);
    free(keyless);
    free(matched);
    return;
  }
  diff_place(from, to, "", NULL, out);
}

/* The embedded text read, or NULL when it is rendition text or does not
 * read (owned). `*ok` says whether it read (a value may be a JSON null). */
static SomJson *read_embedded(const char *text, int *ok) {
  *ok = 0;
  if (spec_is_embedded_rendition_text(text))
    return NULL;
  SpecEmbeddedParse p;
  spec_embedded_parse_yaml(text, &p);
  SomJson *v = NULL;
  if (p.errors_len == 0 && p.value != NULL) {
    v = p.value;
    p.value = NULL;
    *ok = 1;
  }
  spec_embedded_parse_free(&p);
  return v;
}

/* ---- the comparison ------------------------------------------------------ */

/* `path` carried through `renamed` (old → new) by its longest renamed
 * prefix. Owned. */
static char *renamed_path(const SomMap *renamed, const char *path) {
  const char *best = NULL, *to = NULL;
  for (size_t i = 0; i < renamed->len; i++) {
    const char *old = renamed->entries[i].key;
    if (rcy_under(path, old) && (best == NULL || strlen(old) > strlen(best))) {
      best = old;
      to = renamed->entries[i].val;
    }
  }
  if (best == NULL)
    return som_strdup(path);
  return rcy_fmt("%s%s", to, path + strlen(best));
}

static int slashes(const char *s) {
  int n = 0;
  for (; *s; s++)
    n += *s == '/';
  return n;
}

static int by_depth(const void *a, const void *b, void *ctx) {
  (void)ctx;
  const char *x = *(char *const *)a, *y = *(char *const *)b;
  int d = slashes(x) - slashes(y);
  return d != 0 ? d : strcmp(x, y);
}

static int set_has(const SomMap *m, const char *k) {
  return som_map_get(m, k) != NULL;
}

static void set_add(SomMap *m, const char *k) { som_map_set(m, k, ""); }

typedef struct {
  const SpecDocument *from, *to;
  const SpecModel *model;
  SpecCompareView view;
  SpecReflection refl;
  SomMap inverse, forward; /* later → earlier, earlier → later */
  SomMap kept;             /* earlier item paths matched */
  SomStrList added;        /* later item paths */
  SomMap old_items_all;
  SpecVersionComparison *out;
} Cmp;

static SpecVersionChange *push_change(Cmp *c) {
  SpecVersionComparison *o = c->out;
  if (o->len == o->cap) {
    o->cap = o->cap ? o->cap * 2 : 16;
    o->changes = realloc(o->changes, o->cap * sizeof *o->changes);
  }
  SpecVersionChange *ch = &o->changes[o->len++];
  memset(ch, 0, sizeof *ch);
  spec_embedded_changes_init(&ch->embedded);
  return ch;
}

static int under_added(const Cmp *c, const char *p) {
  for (size_t i = 0; i < c->added.len; i++) {
    if (rcy_under(p, c->added.items[i]))
      return 1;
  }
  return 0;
}

static int live_old(const Cmp *c, const char *old) {
  SomBuf prefix;
  som_buf_init(&prefix);
  const char *s = old;
  int live = 1;
  for (;;) {
    const char *slash = strchr(s, '/');
    size_t n = slash == NULL ? strlen(s) : (size_t)(slash - s);
    if (prefix.len > 0)
      som_buf_putc(&prefix, '/');
    som_buf_putn(&prefix, s, n);
    const char *p = prefix.data;
    if (set_has(&c->old_items_all, p) && !set_has(&c->kept, p)) {
      live = 0;
      break;
    }
    if (slash == NULL)
      break;
    s = slash + 1;
  }
  som_buf_free(&prefix);
  return live;
}

static int textual(SpecVersionValueKind what) {
  return what == SPEC_VERSION_VALUE_CONTENT ||
         what == SPEC_VERSION_VALUE_FORM_FIELD ||
         what == SPEC_VERSION_VALUE_HEADLINE;
}

/* One value compared: `a` the later text, `b` the earlier. */
static void cmp_value(Cmp *c, SpecVersionValueKind what, const char *p,
                      const char *field, const char *a, const char *b,
                      const char *old) {
  const char *na = a == NULL ? "" : a, *nb = b == NULL ? "" : b;
  int text = textual(what);
  char *va = text ? spec_compare_view_text(na, c->view) : som_strdup(na);
  char *vb = text ? spec_compare_view_text(nb, c->view) : som_strdup(nb);
  int has_def = 0;
  SpecEmbeddedContent def;
  if (what == SPEC_VERSION_VALUE_CONTENT && c->model != NULL)
    has_def = spec_embedded_content_at(c->model, p, &def);
  int has_embedded = 0;
  SpecEmbeddedChanges embedded;
  spec_embedded_changes_init(&embedded);
  if (has_def && va[0] != '\0' && vb[0] != '\0') {
    int oka = 0, okb = 0;
    SomJson *pa = read_embedded(va, &oka);
    SomJson *pb = read_embedded(vb, &okb);
    if (oka && okb) {
      spec_diff_embedded_values(
          pb, pa, nonempty(def.item_key) ? def.item_key : NULL, &embedded);
      has_embedded = 1;
    }
    som_json_free(pa);
    som_json_free(pb);
  }
  if (has_def)
    spec_embedded_content_free(&def);
  int skip = 0;
  if (has_embedded && embedded.len == 0)
    skip = 1;
  else if (!has_embedded && strcmp(va, vb) == 0)
    skip = 1;
  else if (!has_embedded && what != SPEC_VERSION_VALUE_HEADLINE && text &&
           c->model != NULL && spec_value_is_markdown(&c->refl, p, field)) {
    char *xa = spec_normalize_value_markdown(va);
    char *xb = spec_normalize_value_markdown(vb);
    skip = strcmp(xa, xb) == 0;
    free(xa);
    free(xb);
  }
  free(va);
  free(vb);
  if (skip) {
    spec_embedded_changes_free(&embedded);
    return;
  }
  SpecVersionChangeKind kind = nb[0] == '\0'   ? SPEC_VERSION_CHANGE_ADDED
                               : na[0] == '\0' ? SPEC_VERSION_CHANGE_REMOVED
                                               : SPEC_VERSION_CHANGE_CHANGED;
  const char *at = kind == SPEC_VERSION_CHANGE_REMOVED ? old : p;
  SpecVersionChange *ch = push_change(c);
  ch->kind = kind;
  ch->what = what;
  ch->path = som_strdup(at);
  ch->from_path = kind == SPEC_VERSION_CHANGE_ADDED ? NULL : som_strdup(old);
  ch->field = rcy_dup(field);
  ch->section = (what == SPEC_VERSION_VALUE_CONTENT ||
                 what == SPEC_VERSION_VALUE_FORM_FIELD)
                    ? spec_change_section_of(at)
                    : som_strdup(at);
  ch->old_value = nb[0] == '\0' ? NULL : som_strdup(nb);
  ch->new_value = na[0] == '\0' ? NULL : som_strdup(na);
  ch->has_embedded = has_embedded;
  ch->embedded = embedded;
}

typedef const char *(*ReadFn)(const SpecDocument *d, const char *p);
typedef void (*PathsFn)(const SpecDocument *d, SomStrList *out);

static void cmp_store(Cmp *c, SpecVersionValueKind what, PathsFn paths,
                      const char *field, ReadFn read) {
  SomStrList np, op;
  paths(c->to, &np);
  paths(c->from, &op);
  rcy_sort_strs(&np);
  rcy_sort_strs(&op);
  SomMap seen;
  som_map_init(&seen);
  for (size_t i = 0; i < np.len; i++) {
    const char *p = np.items[i];
    if (under_added(c, p))
      continue;
    char *o = renamed_path(&c->inverse, p);
    set_add(&seen, o);
    cmp_value(c, what, p, field, read(c->to, p), read(c->from, o), o);
    free(o);
  }
  for (size_t i = 0; i < op.len; i++) {
    const char *o = op.items[i];
    if (set_has(&seen, o) || !live_old(c, o))
      continue;
    char *p = renamed_path(&c->forward, o);
    const char *now = read(c->to, p);
    if (now == NULL || now[0] == '\0')
      cmp_value(c, what, p, field, NULL, read(c->from, o), o);
    free(p);
  }
  som_map_free(&seen);
  som_strlist_free(&np);
  som_strlist_free(&op);
}

static const char *rd_content(const SpecDocument *d, const char *p) {
  return spec_document_content(d, p);
}
static const char *rd_headline(const SpecDocument *d, const char *p) {
  return spec_document_headline(d, p);
}
static const char *rd_code_spec(const SpecDocument *d, const char *p) {
  return spec_document_code_spec(d, p);
}
static const char *rd_units(const SpecDocument *d, const char *p) {
  return spec_document_units(d, p);
}

typedef struct {
  char *path, *field;
} PathField;

static int by_path_field(const void *a, const void *b, void *ctx) {
  (void)ctx;
  const PathField *x = a, *y = b;
  int c = strcmp(x->path, y->path);
  return c != 0 ? c : strcmp(x->field, y->field);
}

static int by_change(const void *a, const void *b, void *ctx) {
  (void)ctx;
  const SpecVersionChange *x = a, *y = b;
  int c = strcmp(x->path, y->path);
  if (c != 0)
    return c;
  if (x->what != y->what)
    return (int)x->what - (int)y->what;
  return strcmp(x->field == NULL ? "" : x->field,
                y->field == NULL ? "" : y->field);
}

static const SomStrList *items_of(const SpecDocument *d, const char *list,
                                  const SomStrList *empty) {
  const SomStrList *l = spec_document_list_items(d, list);
  return l == NULL ? empty : l;
}

static void compare_items(Cmp *c, ItemIds *ids) {
  SomStrList empty;
  som_strlist_init(&empty);
  SomStrList lists;
  spec_document_list_paths(c->to, &lists);
  rcy_sort(lists.items, lists.len, sizeof(char *), by_depth, NULL);
  for (size_t li = 0; li < lists.len; li++) {
    const char *list = lists.items[li];
    if (under_added(c, list))
      continue;
    char *old_list = renamed_path(&c->inverse, list);
    const SomStrList *old_items = items_of(c->from, old_list, &empty);
    const SomStrList *new_items = items_of(c->to, list, &empty);
    SomMap by_id, match, claimed;
    som_map_init(&by_id);
    som_map_init(&match);
    som_map_init(&claimed);
    for (size_t i = 0; i < old_items->len; i++) {
      char *id =
          ids_of(ids, c->from, old_list, old_items->items[i], (long long)i + 1);
      if (id != NULL && som_map_get(&by_id, id) == NULL)
        som_map_set(&by_id, id, old_items->items[i]);
      free(id);
    }
    for (size_t i = 0; i < new_items->len; i++) {
      char *id =
          ids_of(ids, c->to, list, new_items->items[i], (long long)i + 1);
      const char *o = id == NULL ? NULL : som_map_get(&by_id, id);
      if (o != NULL && !set_has(&claimed, o)) {
        set_add(&claimed, o);
        som_map_set(&match, new_items->items[i], o);
      }
      free(id);
    }
    for (size_t i = 0; i < new_items->len; i++) {
      const char *item = new_items->items[i];
      if (som_map_get(&match, item) != NULL)
        continue;
      char *o = renamed_path(&c->inverse, item);
      if (rcy_index_of(old_items, o) >= 0 && !set_has(&claimed, o)) {
        set_add(&claimed, o);
        som_map_set(&match, item, o);
      }
      free(o);
    }
    SomStrList common;
    som_strlist_init(&common);
    for (size_t i = 0; i < new_items->len; i++) {
      const char *item = new_items->items[i];
      const char *o = som_map_get(&match, item);
      if (o == NULL) {
        som_strlist_push_copy(&c->added, item);
        SpecVersionChange *ch = push_change(c);
        ch->kind = SPEC_VERSION_CHANGE_ADDED;
        ch->what = SPEC_VERSION_VALUE_ITEM;
        ch->path = som_strdup(item);
        ch->section = som_strdup(item);
        ch->section_id = ids_of(ids, c->to, list, item, (long long)i + 1);
        continue;
      }
      set_add(&c->kept, o);
      som_strlist_push_copy(&common, item);
      if (strcmp(o, item) != 0) {
        som_map_set(&c->inverse, item, o);
        som_map_set(&c->forward, o, item);
      }
      char *old_id =
          ids_of(ids, c->from, old_list, o, rcy_index_of(old_items, o) + 1);
      char *new_id = ids_of(ids, c->to, list, item, (long long)i + 1);
      if (!rcy_eq(old_id, new_id)) {
        SpecVersionChange *ch = push_change(c);
        ch->kind = SPEC_VERSION_CHANGE_CHANGED;
        ch->what = SPEC_VERSION_VALUE_ITEM_ID;
        ch->path = som_strdup(item);
        ch->from_path = som_strdup(o);
        ch->section = som_strdup(item);
        ch->section_id = rcy_dup(new_id);
        ch->old_value = rcy_dup(old_id);
        ch->new_value = rcy_dup(new_id);
      }
      free(old_id);
      free(new_id);
    }
    /* The order of the items both versions hold. */
    SomStrList old_order, new_order;
    som_strlist_init(&old_order);
    som_strlist_init(&new_order);
    for (size_t i = 0; i < old_items->len; i++) {
      if (set_has(&claimed, old_items->items[i]))
        som_strlist_push_copy(&old_order, old_items->items[i]);
    }
    for (size_t i = 0; i < common.len; i++)
      som_strlist_push_copy(&new_order, som_map_get(&match, common.items[i]));
    int same = old_order.len == new_order.len;
    for (size_t i = 0; same && i < old_order.len; i++)
      same = strcmp(old_order.items[i], new_order.items[i]) == 0;
    if (!same) {
      SomStrList ov, nv;
      som_strlist_init(&ov);
      som_strlist_init(&nv);
      for (size_t i = 0; i < old_order.len; i++) {
        const char *o = old_order.items[i];
        char *id =
            ids_of(ids, c->from, old_list, o, rcy_index_of(old_items, o) + 1);
        som_strlist_push(&ov, id != NULL ? id : som_strdup(o));
      }
      for (size_t i = 0; i < common.len; i++) {
        const char *n = common.items[i];
        char *id = ids_of(ids, c->to, list, n, rcy_index_of(new_items, n) + 1);
        som_strlist_push(&nv, id != NULL ? id : som_strdup(n));
      }
      SpecVersionChange *ch = push_change(c);
      ch->kind = SPEC_VERSION_CHANGE_CHANGED;
      ch->what = SPEC_VERSION_VALUE_ORDER;
      ch->path = som_strdup(list);
      ch->from_path = som_strdup(old_list);
      ch->section = som_strdup(list);
      ch->old_value = som_strlist_join(&ov, ",");
      ch->new_value = som_strlist_join(&nv, ",");
      som_strlist_free(&ov);
      som_strlist_free(&nv);
    }
    som_strlist_free(&old_order);
    som_strlist_free(&new_order);
    som_strlist_free(&common);
    som_map_free(&by_id);
    som_map_free(&match);
    som_map_free(&claimed);
    free(old_list);
  }
  som_strlist_free(&lists);

  /* Every earlier item path. */
  SomStrList from_lists;
  spec_document_list_paths(c->from, &from_lists);
  for (size_t i = 0; i < from_lists.len; i++) {
    const SomStrList *items = items_of(c->from, from_lists.items[i], &empty);
    for (size_t k = 0; k < items->len; k++)
      set_add(&c->old_items_all, items->items[k]);
  }

  /* The removed items: the outermost of each removed subtree. */
  rcy_sort(from_lists.items, from_lists.len, sizeof(char *), by_depth, NULL);
  SomStrList removed;
  som_strlist_init(&removed);
  for (size_t li = 0; li < from_lists.len; li++) {
    const char *list = from_lists.items[li];
    if (!live_old(c, list))
      continue;
    const SomStrList *items = items_of(c->from, list, &empty);
    for (size_t i = 0; i < items->len; i++) {
      const char *item = items->items[i];
      if (set_has(&c->kept, item))
        continue;
      int inside = 0;
      for (size_t r = 0; r < removed.len && !inside; r++)
        inside = rcy_under(item, removed.items[r]);
      if (inside)
        continue;
      som_strlist_push_copy(&removed, item);
      SpecVersionChange *ch = push_change(c);
      ch->kind = SPEC_VERSION_CHANGE_REMOVED;
      ch->what = SPEC_VERSION_VALUE_ITEM;
      ch->path = som_strdup(item);
      ch->from_path = som_strdup(item);
      ch->section = som_strdup(item);
      ch->section_id = ids_of(ids, c->from, list, item, (long long)i + 1);
    }
  }
  som_strlist_free(&removed);
  som_strlist_free(&from_lists);
}

void spec_compare_spec_versions(const SpecDocument *from,
                                const SpecDocument *to, const SpecModel *model,
                                SpecCompareView view,
                                SpecSchemaResolver *schemas,
                                SpecVersionComparison *out) {
  (void)schemas;
  spec_version_comparison_init(out);
  Cmp c;
  memset(&c, 0, sizeof c);
  c.from = from;
  c.to = to;
  c.model = model;
  c.view = view;
  if (model != NULL)
    c.refl = spec_reflection_make(model);
  som_map_init(&c.inverse);
  som_map_init(&c.forward);
  som_map_init(&c.kept);
  som_map_init(&c.old_items_all);
  som_strlist_init(&c.added);
  c.out = out;
  ItemIds ids;
  ids_init(&ids, model);

  compare_items(&c, &ids);

  /* The values. */
  cmp_store(&c, SPEC_VERSION_VALUE_CONTENT, spec_document_content_paths, NULL,
            rd_content);
  SomMap form_paths;
  som_map_init(&form_paths);
  SomStrList fp;
  spec_document_form_paths(to, &fp);
  for (size_t i = 0; i < fp.len; i++)
    set_add(&form_paths, fp.items[i]);
  som_strlist_free(&fp);
  spec_document_form_paths(from, &fp);
  for (size_t i = 0; i < fp.len; i++) {
    if (!live_old(&c, fp.items[i]))
      continue;
    char *n = renamed_path(&c.forward, fp.items[i]);
    set_add(&form_paths, n);
    free(n);
  }
  som_strlist_free(&fp);
  PathField *pairs = NULL;
  size_t pairs_len = 0, pairs_cap = 0;
  for (size_t i = 0; i < form_paths.len; i++) {
    const char *p = form_paths.entries[i].key;
    if (under_added(&c, p))
      continue;
    char *o = renamed_path(&c.inverse, p);
    SomMap names;
    som_map_init(&names);
    SomStrList fn;
    spec_document_form_field_names(to, p, &fn);
    for (size_t k = 0; k < fn.len; k++)
      set_add(&names, fn.items[k]);
    som_strlist_free(&fn);
    spec_document_form_field_names(from, o, &fn);
    for (size_t k = 0; k < fn.len; k++)
      set_add(&names, fn.items[k]);
    som_strlist_free(&fn);
    for (size_t k = 0; k < names.len; k++) {
      if (pairs_len == pairs_cap) {
        pairs_cap = pairs_cap ? pairs_cap * 2 : 16;
        pairs = realloc(pairs, pairs_cap * sizeof *pairs);
      }
      pairs[pairs_len].path = som_strdup(p);
      pairs[pairs_len].field = som_strdup(names.entries[k].key);
      pairs_len++;
    }
    som_map_free(&names);
    free(o);
  }
  som_map_free(&form_paths);
  rcy_sort(pairs, pairs_len, sizeof *pairs, by_path_field, NULL);
  for (size_t i = 0; i < pairs_len; i++) {
    const char *p = pairs[i].path, *f = pairs[i].field;
    char *o = renamed_path(&c.inverse, p);
    cmp_value(&c, SPEC_VERSION_VALUE_FORM_FIELD, p, f,
              spec_document_form_field(to, p, f),
              spec_document_form_field(from, o, f), o);
    free(o);
    free(pairs[i].path);
    free(pairs[i].field);
  }
  free(pairs);
  cmp_store(&c, SPEC_VERSION_VALUE_HEADLINE, spec_document_headline_paths,
            SPEC_HEADLINE_FIELD, rd_headline);
  cmp_store(&c, SPEC_VERSION_VALUE_CODE_SPEC, spec_document_code_spec_paths,
            "@codeSpec", rd_code_spec);
  cmp_store(&c, SPEC_VERSION_VALUE_UNITS, spec_document_units_paths, "@units",
            rd_units);

  rcy_sort(out->changes, out->len, sizeof *out->changes, by_change, NULL);
  for (size_t i = 0; i < c.forward.len; i++) {
    som_strlist_push_copy(&out->renamed_from, c.forward.entries[i].key);
    som_strlist_push_copy(&out->renamed_to, c.forward.entries[i].val);
  }
  ids_free(&ids);
  som_map_free(&c.inverse);
  som_map_free(&c.forward);
  som_map_free(&c.kept);
  som_map_free(&c.old_items_all);
  som_strlist_free(&c.added);
}
