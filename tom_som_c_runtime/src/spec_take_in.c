/* spec_take_in — a take-in: another line's released release merged into a
 * release in work as release change marks. A port of the Dart reference
 * `release/spec_take_in.dart`; see the header for the contract.
 *
 * Temporary strings are kept in the take-in's pool and released with it. */
#include "spec_take_in.h"

#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "spec_change_marks.h"
#include "spec_document_set.h"
#include "spec_paths.h"
#include "spec_release_folder.h"
#include "spec_reflection.h"
#include "spec_review_annotations.h"
#include "spec_review_merge_internal.h"
#include "spec_take_in_internal.h"

#define PUSH(arr, len, cap, val)                                               \
  do {                                                                         \
    if ((len) == (cap)) {                                                      \
      (cap) = (cap) ? (cap) * 2 : 4;                                           \
      (arr) = realloc((arr), (cap) * sizeof(*(arr)));                          \
    }                                                                          \
    (arr)[(len)++] = (val);                                                    \
  } while (0)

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

static long long index_of(const SomStrList *l, const char *s) {
  for (size_t i = 0; i < l->len; i++) {
    if (strcmp(l->items[i], s) == 0)
      return (long long)i;
  }
  return -1;
}

/* ---- refusals and results ------------------------------------------------ */

static const char *const REFUSAL_NAMES[] = {"noBase",       "pastPhase3",
                                            "notReleased",  "wrongDirection",
                                            "baseMismatch", "prmInvalid"};

const char *spec_take_in_refusal_code_name(SpecTakeInRefusalCode code) {
  return REFUSAL_NAMES[code];
}

void spec_take_in_refusal_init(SpecTakeInRefusal *r) {
  r->code = SPEC_TAKE_IN_NO_BASE;
  r->message = NULL;
}

void spec_take_in_refusal_free(SpecTakeInRefusal *r) {
  free(r->message);
  r->message = NULL;
}

char *spec_take_in_refusal_to_json(const SpecTakeInRefusal *r) {
  char *code = som_json_encode_str(REFUSAL_NAMES[r->code]);
  char *msg = som_json_encode_str(r->message ? r->message : "");
  char *out = fmt("{\"code\":%s,\"message\":%s}", code, msg);
  free(code);
  free(msg);
  return out;
}

static void refuse(SpecTakeInRefusal *err, SpecTakeInRefusalCode code,
                   char *owned_message) {
  if (err == NULL) {
    free(owned_message);
    return;
  }
  free(err->message);
  err->code = code;
  err->message = owned_message;
}

void spec_take_in_result_free(SpecTakeInResult *r) {
  free(r->version);
  for (size_t i = 0; i < r->names.len; i++) {
    if (r->documents[i] != NULL) {
      spec_document_free(r->documents[i]);
      free(r->documents[i]);
    }
  }
  free(r->documents);
  som_strlist_free(&r->names);
  if (r->prm != NULL) {
    spec_document_free(r->prm);
    free(r->prm);
  }
  som_strlist_free(&r->changed);
  for (size_t i = 0; i < r->merge_names.len; i++)
    spec_three_way_report_free(&r->merges[i]);
  free(r->merges);
  som_strlist_free(&r->merge_names);
  for (size_t i = 0; i < r->marks_len; i++) {
    free(r->marks[i].document);
    free(r->marks[i].path);
    free(r->marks[i].field);
    free(r->marks[i].kind);
    som_strlist_free(&r->marks[i].items);
  }
  free(r->marks);
  free(r->checks);
  som_strlist_free(&r->changed_documents);
  som_strlist_free(&r->changed_paths);
  for (size_t i = 0; i < r->overlaps_len; i++) {
    free(r->overlaps[i].path);
    free(r->overlaps[i].root);
    free(r->overlaps[i].overlap);
    free(r->overlaps[i].section);
  }
  free(r->overlaps);
  memset(r, 0, sizeof *r);
}

static void result_init(SpecTakeInResult *r, const char *version) {
  memset(r, 0, sizeof *r);
  r->version = som_strdup(version);
  som_strlist_init(&r->names);
  som_strlist_init(&r->changed);
  som_strlist_init(&r->merge_names);
  som_strlist_init(&r->changed_documents);
  som_strlist_init(&r->changed_paths);
}

size_t spec_take_in_result_conflicts(const SpecTakeInResult *r) {
  size_t n = 0;
  for (size_t i = 0; i < r->merge_names.len; i++)
    n += r->merges[i].conflicts_len;
  return n;
}

static void put_str(SomBuf *b, const char *s) {
  if (s == NULL) {
    som_buf_puts(b, "null");
    return;
  }
  char *e = som_json_encode_str(s);
  som_buf_puts(b, e);
  free(e);
}

static void put_strs(SomBuf *b, const SomStrList *l) {
  som_buf_putc(b, '[');
  for (size_t i = 0; i < l->len; i++) {
    if (i > 0)
      som_buf_putc(b, ',');
    put_str(b, l->items[i]);
  }
  som_buf_putc(b, ']');
}

char *spec_take_in_result_to_json(const SpecTakeInResult *r) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "{\"version\":");
  put_str(&b, r->version);
  som_buf_puts(&b, ",\"alreadyTakenIn\":");
  som_buf_puts(&b, r->already_taken_in ? "true" : "false");
  som_buf_puts(&b, ",\"changed\":");
  put_strs(&b, &r->changed);
  som_buf_puts(&b, ",\"merges\":{");
  for (size_t i = 0; i < r->merge_names.len; i++) {
    if (i > 0)
      som_buf_putc(&b, ',');
    put_str(&b, r->merge_names.items[i]);
    som_buf_putc(&b, ':');
    char *j = spec_three_way_report_to_json(&r->merges[i]);
    som_buf_puts(&b, j);
    free(j);
  }
  som_buf_puts(&b, "},\"marks\":[");
  for (size_t i = 0; i < r->marks_len; i++) {
    const SpecTakeInMark *m = &r->marks[i];
    if (i > 0)
      som_buf_putc(&b, ',');
    som_buf_puts(&b, "{\"document\":");
    put_str(&b, m->document);
    som_buf_puts(&b, ",\"path\":");
    put_str(&b, m->path);
    som_buf_puts(&b, ",\"field\":");
    put_str(&b, m->field);
    som_buf_puts(&b, ",\"kind\":");
    put_str(&b, m->kind);
    som_buf_puts(&b, ",\"items\":");
    put_strs(&b, &m->items);
    som_buf_putc(&b, '}');
  }
  som_buf_puts(&b, "],\"conflicts\":");
  som_buf_puti(&b, (long long)spec_take_in_result_conflicts(r));
  som_buf_puts(&b, ",\"checks\":");
  som_buf_puts(&b, r->checks ? r->checks : "null");
  som_buf_puts(&b, ",\"overlap\":{\"impactChecked\":");
  som_buf_puts(&b, r->impact_checked ? "true" : "false");
  som_buf_puts(&b, ",\"changedPaths\":[");
  for (size_t i = 0; i < r->changed_paths.len; i++) {
    if (i > 0)
      som_buf_putc(&b, ',');
    som_buf_puts(&b, "{\"document\":");
    put_str(&b, r->changed_documents.items[i]);
    som_buf_puts(&b, ",\"path\":");
    put_str(&b, r->changed_paths.items[i]);
    som_buf_putc(&b, '}');
  }
  som_buf_puts(&b, "],\"overlaps\":[");
  for (size_t i = 0; i < r->overlaps_len; i++) {
    const SpecTakeInOverlap *o = &r->overlaps[i];
    if (i > 0)
      som_buf_putc(&b, ',');
    som_buf_puts(&b, "{\"path\":");
    put_str(&b, o->path);
    som_buf_puts(&b, ",\"root\":");
    put_str(&b, o->root);
    som_buf_puts(&b, ",\"overlap\":");
    put_str(&b, o->overlap);
    som_buf_puts(&b, ",\"section\":");
    put_str(&b, o->section);
    som_buf_putc(&b, '}');
  }
  som_buf_puts(&b, "]}}");
  return som_buf_take(&b);
}

/* ---- versions and direction ---------------------------------------------- */

static int numeric(const char *s) {
  return s[0] != '\0' && som_is_all_digits(s);
}

int spec_ti_major_minor(const char *version, long long *major,
                        long long *minor) {
  if (version == NULL)
    return 0;
  const char *s = version;
  long long v[2];
  for (int k = 0; k < 2; k++) {
    if (*s < '0' || *s > '9')
      return 0;
    long long n = 0;
    while (*s >= '0' && *s <= '9')
      n = n * 10 + (*s++ - '0');
    if (*s != '.')
      return 0;
    s++;
    v[k] = n;
  }
  *major = v[0];
  *minor = v[1];
  return 1;
}

/* ---- the release part's lists -------------------------------------------- */

char *spec_ti_add_release_entry(const SpecModel *model, SpecDocument *prm,
                                const char *member, const char *headline,
                                const char *const *keys,
                                const char *const *values, size_t len) {
  const SpecRoot *root = NULL;
  for (size_t r = 0; r < model->roots_len && root == NULL; r++) {
    if (model->roots[r].section_id != NULL &&
        strcmp(model->roots[r].section_id, SPEC_RELEASE_PRM_ROOT_SECTION_ID) ==
            0)
      root = &model->roots[r];
  }
  if (root == NULL)
    return NULL;
  const SpecClass *cls = spec_model_class_named(model, root->type);
  const SpecField *release =
      cls == NULL ? NULL : spec_class_field_named(cls, "release");
  const SpecClass *rel =
      release == NULL ? NULL : spec_model_class_named(model, release->type);
  const SpecField *list =
      rel == NULL ? NULL : spec_class_field_named(rel, member);
  char *list_path =
      fmt("%s/%s/%s", spec_reflection_root_segment(root),
          release == NULL ? "release" : spec_reflection_field_segment(release),
          list == NULL ? member : spec_reflection_field_segment(list));
  const SpecClass *entry =
      list == NULL || list->element_type == NULL
          ? NULL
          : spec_model_class_named(model, list->element_type);
  const SpecField *form =
      spec_rm_class_field(entry, "content", SPEC_FIELD_KIND_FORM);
  SpecReflection refl = spec_reflection_make(model);
  SpecResolution res;
  char *pattern = NULL;
  if (spec_reflection_resolve(&refl, list_path, &res)) {
    if (res.field != NULL && res.field->section_id_pattern != NULL)
      pattern = som_strdup(res.field->section_id_pattern);
    spec_resolution_free(&res);
  }
  char *stem;
  if (pattern == NULL) {
    const char *last = strrchr(list_path, '/');
    last = last ? last + 1 : list_path;
    size_t n = strlen(last);
    stem = n >= 4 && strcmp(last + n - 4, "-LST") == 0
               ? som_strdup_n(last, n - 4)
               : som_strdup(last);
  } else {
    size_t n = strlen(pattern), k = n;
    while (k > 0 && pattern[k - 1] == 'x')
      k--;
    if (k < n && k > 0 && pattern[k - 1] == '-')
      k--;
    stem = som_strdup_n(pattern, k < n ? k : n);
    free(pattern);
  }
  size_t sl = strlen(stem);
  long long next = 1;
  const SomStrList *items = spec_document_list_items(prm, list_path);
  size_t count = items == NULL ? 0 : items->len;
  for (size_t i = 0; i < count; i++) {
    const char *id = spec_document_item_section_id(prm, items->items[i]);
    if (id != NULL && strncmp(id, stem, sl) == 0 && id[sl] == '-' &&
        numeric(id + sl + 1)) {
      long long v = atoll(id + sl + 1);
      if (v >= next)
        next = v + 1;
    }
  }
  if ((long long)count + 1 > next)
    next = (long long)count + 1;
  char *id = fmt("%s-%lld", stem, next);
  char *item =
      spec_document_add_list_item_with_section_id(prm, list_path, id, NULL);
  free(id);
  free(stem);
  free(list_path);
  if (item == NULL)
    return NULL;
  spec_document_set_headline(prm, item, headline);
  char *form_path =
      fmt("%s/%s", item,
          form == NULL ? "content" : spec_reflection_field_segment(form));
  for (size_t i = 0; i < len; i++) {
    if (values[i] != NULL)
      spec_document_set_form_field(prm, form_path, keys[i], values[i]);
  }
  free(form_path);
  return item;
}

int spec_take_in_flows_forward(const SpecReleasePart *from,
                               const SpecReleasePart *into) {
  long long fa, fb, ia, ib;
  if (!spec_ti_major_minor(from->version, &fa, &fb) ||
      !spec_ti_major_minor(into->version, &ia, &ib))
    return 0;
  if (spec_compare_release_versions(from->version, into->version) >= 0)
    return 0;
  const char *k = into->kind ? into->kind : "";
  const char *fk = from->kind ? from->kind : "";
  if (strcmp(k, "minor") == 0)
    return fa == ia &&
           (strcmp(fk, "patch") == 0 || strcmp(fk, "emergency") == 0);
  if (strcmp(k, "patch") == 0)
    return fa == ia && fb == ib && strcmp(fk, "emergency") == 0;
  if (strcmp(k, "major") == 0)
    return fa < ia;
  return 0;
}

/* ---- the take-in --------------------------------------------------------- */

typedef struct {
  SomStrList pool;
} Pool;

static char *keep(Pool *p, char *owned) {
  if (owned != NULL)
    som_strlist_push(&p->pool, owned);
  return owned;
}

/* The root type a document holds values under (the model's first root when
 * none). */
static const char *root_type_of(const SpecModel *model, const SpecDocument *d) {
  for (size_t r = 0; r < model->roots_len; r++) {
    if (spec_document_has_values_under(
            d, spec_reflection_root_segment(&model->roots[r])))
      return model->roots[r].type;
  }
  return model->roots_len > 0 ? model->roots[0].type : "";
}

/* One side's documents by root type: the last of a root wins. */
typedef struct {
  SomStrList roots;
  const char **names;
  const SpecDocument **docs;
} ByRoot;

static void by_root(const SpecModel *model, const SpecTakeInSide *s,
                    ByRoot *out) {
  som_strlist_init(&out->roots);
  out->names = calloc(s->len + 1, sizeof(char *));
  out->docs = calloc(s->len + 1, sizeof(SpecDocument *));
  for (size_t i = 0; i < s->len; i++) {
    const char *root = root_type_of(model, s->documents[i]);
    long long at = index_of(&out->roots, root);
    if (at < 0) {
      at = (long long)out->roots.len;
      som_strlist_push_copy(&out->roots, root);
    }
    out->names[at] = s->names[i];
    out->docs[at] = s->documents[i];
  }
}

static void by_root_free(ByRoot *b) {
  som_strlist_free(&b->roots);
  free(b->names);
  free(b->docs);
}

static long long by_root_find(const ByRoot *b, const char *root) {
  return index_of(&b->roots, root);
}

static char *qualify(const char *version, const char *item) {
  return strchr(item, ':') ? som_strdup(item) : fmt("%s:%s", version, item);
}

/* The list path of the item at `item` (`<list>-<n>`). Owned. */
static char *list_of_item(const char *item) {
  size_t n = strlen(item), k = n;
  while (k > 0 && item[k - 1] >= '0' && item[k - 1] <= '9')
    k--;
  if (k < n && k > 0 && item[k - 1] == '-')
    return som_strdup_n(item, k - 1);
  return som_strdup(item);
}

static int ends_with_item_number(const char *s) {
  size_t n = strlen(s), k = n;
  while (k > 0 && s[k - 1] >= '0' && s[k - 1] <= '9')
    k--;
  return k < n && k > 0 && s[k - 1] == '-';
}

/* The ids held once in a document: section id → canonical item path. */
static void ids_once(CanonicalPaths *cp, const SpecDocument *doc, SomMap *out) {
  som_map_init(out);
  SomMap seen;
  som_map_init(&seen);
  SomStrList lists;
  spec_document_list_paths(doc, &lists);
  for (size_t l = 0; l < lists.len; l++) {
    const SomStrList *items = spec_document_list_items(doc, lists.items[l]);
    for (size_t k = 0; items != NULL && k < items->len; k++) {
      const char *id = spec_rm_canonical_id(cp, items->items[k]);
      som_map_set(&seen, id, som_map_get(&seen, id) ? "2" : "1");
      char *c = spec_rm_canonical_of(cp, items->items[k]);
      som_map_set(out, id, c);
      free(c);
    }
  }
  som_strlist_free(&lists);
  for (size_t i = 0; i < seen.len; i++) {
    if (strcmp(seen.entries[i].val, "1") != 0)
      som_map_remove(out, seen.entries[i].key);
  }
  som_map_free(&seen);
}

/* The path in a document (`canon`, `ids`) of the node at merged `path`;
 * pooled, NULL when none. */
static char *path_in(Pool *pool, CanonicalPaths *merged_canon, const char *path,
                     CanonicalPaths *canon, const SomMap *ids) {
  if (path == NULL)
    return NULL;
  char *c = keep(pool, spec_rm_canonical_of(merged_canon, path));
  char *direct = spec_rm_canonical_path_of(canon, c);
  if (direct != NULL)
    return keep(pool, direct);
  /* `#([^/#]+)(/.*)?$`: the first `#` whose id runs to a `/` or the end. */
  for (const char *h = strchr(c, '#'); h != NULL; h = strchr(h + 1, '#')) {
    const char *e = h + 1;
    while (*e != '\0' && *e != '/' && *e != '#')
      e++;
    if (e == h + 1 || *e == '#')
      continue;
    char *id = som_strdup_n(h + 1, (size_t)(e - h - 1));
    const char *at = som_map_get(ids, id);
    free(id);
    if (at == NULL)
      return NULL;
    char *item = spec_rm_canonical_path_of(canon, at);
    if (item == NULL)
      return NULL;
    char *out = fmt("%s%s", item, e);
    free(item);
    return keep(pool, out);
  }
  return NULL;
}

/* The qualified items of the section at their `section` path, or of its
 * nearest ancestor naming any (`*out` initialised here). */
static void items_at(const SpecDocument *theirs, const char *version,
                     const char *section, SomStrList *out) {
  som_strlist_init(out);
  char *s = section == NULL ? NULL : som_strdup(section);
  while (s != NULL && s[0] != '\0') {
    SomStrList ids;
    if (spec_document_changes(theirs, s, &ids) && ids.len > 0) {
      for (size_t i = 0; i < ids.len; i++)
        som_strlist_push(out, qualify(version, ids.items[i]));
      som_strlist_free(&ids);
      break;
    }
    som_strlist_free(&ids);
    char *parent =
        ends_with_item_number(s) ? list_of_item(s) : spec_parent_path(s);
    if (strcmp(parent, s) == 0) {
      free(parent);
      break;
    }
    free(s);
    s = parent;
  }
  free(s);
}

static void add_mark(SpecTakeInResult *r, const char *document,
                     const char *path, const char *field, const char *kind,
                     const SomStrList *items) {
  SpecTakeInMark m;
  m.document = som_strdup(document);
  m.path = som_strdup(path);
  m.field = dup_or_null(field);
  m.kind = som_strdup(kind);
  som_strlist_copy(&m.items, items);
  PUSH(r->marks, r->marks_len, r->marks_cap, m);
  som_strlist_push_copy(&r->changed_documents, document);
  som_strlist_push_copy(&r->changed_paths, path);
}

/* A writer for `items` (NULL when they are none). */
static SpecChangeWriter *writer_for(SpecDocument *merged,
                                    const SomStrList *items,
                                    const SpecModel *model,
                                    const SpecTakeInOptions *o) {
  if (items->len == 0)
    return NULL;
  SpecChangeContext cc = {items, o->author, o->at};
  SpecChangeRefusal err;
  spec_change_refusal_init(&err);
  SpecChangeWriter *w =
      spec_change_writer_new(merged, &cc, model, o->schemas, NULL, NULL, &err);
  spec_change_refusal_free(&err);
  return w;
}

static void record(SpecDocument *merged, const SomStrList *items,
                   const SpecModel *model, const SpecTakeInOptions *o,
                   const char *at) {
  SpecChangeWriter *w = writer_for(merged, items, model, o);
  if (w != NULL) {
    spec_change_writer_record_change(w, at);
    spec_change_writer_free(w);
  }
}

static const char *read_value(const SpecDocument *d, const char *p,
                              const char *field) {
  if (p == NULL)
    return "";
  const char *v = field != NULL && strcmp(field, SPEC_HEADLINE_FIELD) == 0
                      ? spec_document_headline(d, p)
                  : field == NULL ? spec_document_content(d, p)
                                  : spec_document_form_field(d, p, field);
  return v ? v : "";
}

static void put_plain(SpecDocument *d, const char *p, const char *field,
                      const char *text) {
  if (field != NULL && strcmp(field, SPEC_HEADLINE_FIELD) == 0)
    spec_document_set_headline(d, p, text);
  else if (field == NULL)
    spec_document_set_content(d, p, text);
  else
    spec_document_set_form_field(d, p, field, text);
}

static int same_document(const SpecDocument *a, const SpecDocument *b) {
  DocumentJson ja, jb;
  spec_document_to_json(a, &ja);
  spec_document_to_json(b, &jb);
  char *x = document_json_to_canonical_json(&ja);
  char *y = document_json_to_canonical_json(&jb);
  int same = strcmp(x, y) == 0;
  free(x);
  free(y);
  document_json_free(&ja);
  document_json_free(&jb);
  return same;
}

/* Whether `x` is `y`, lies under it, or is an item of it (`y-<n>`). */
static int meets_under(const char *x, const char *y) {
  size_t n = strlen(y);
  if (strncmp(x, y, n) != 0)
    return 0;
  if (x[n] == '\0' || x[n] == '/')
    return 1;
  if (x[n] != '-' || x[n + 1] < '0' || x[n + 1] > '9')
    return 0;
  const char *d = x + n + 1;
  while (*d >= '0' && *d <= '9')
    d++;
  return *d == '\0' || *d == '/';
}

static int meets(const char *a, const char *b) {
  return meets_under(a, b) || meets_under(b, a);
}

static char *clean_view(const char *text) {
  return spec_release_clean_text(text);
}

/* The release of a `PRM`, or a refusal naming `what` (heap; NULL then). */
static SpecRelease *release_of(const SpecModel *model, const SpecDocument *prm,
                               const char *what, SpecTakeInRefusal *err) {
  SpecRelease *r = spec_release_of_prm(model, prm);
  if (r == NULL)
    refuse(err, SPEC_TAKE_IN_PRM_INVALID,
           fmt("%s holds no release (PRM)", what));
  return r;
}

static void release_drop(SpecRelease *r) {
  if (r != NULL) {
    spec_release_free(r);
    free(r);
  }
}

static const char *or_empty(const char *s) { return s ? s : ""; }

int spec_take_in(const SpecModel *model, const SpecTakeInSide *release,
                 const SpecTakeInSide *from, const SpecTakeInSide *base,
                 const SpecTakeInOptions *options, SpecTakeInResult *out,
                 SpecTakeInRefusal *err) {
  memset(out, 0, sizeof *out);
  SpecRelease *rel_r = release_of(model, release->prm, "the release", err);
  if (rel_r == NULL)
    return 0;
  SpecRelease *frm_r =
      release_of(model, from->prm, "the release taken in", err);
  if (frm_r == NULL) {
    release_drop(rel_r);
    return 0;
  }
  SpecRelease *bas_r = release_of(model, base->prm, "the base", err);
  if (bas_r == NULL) {
    release_drop(rel_r);
    release_drop(frm_r);
    return 0;
  }
  const SpecReleasePart *rel = &rel_r->release, *frm = &frm_r->release,
                        *bas = &bas_r->release;
  const char *version = or_empty(frm->version);
  int ok = 1;
  SpecRelease **others = calloc(options->others_len + 1, sizeof *others);
  if (rel->kind != NULL && strcmp(rel->kind, "initial") == 0) {
    refuse(err, SPEC_TAKE_IN_NO_BASE,
           som_strdup("the initial development has no base release to take "
                      "in against"));
    ok = 0;
  } else if (options->phase > 3) {
    refuse(err, SPEC_TAKE_IN_PAST_PHASE3,
           fmt("the release is in Phase %d, past Phase 3: replay %s with "
               "tomspecs :spec-replay instead",
               options->phase, version));
    ok = 0;
  } else if (frm->status == NULL || strcmp(frm->status, "released") != 0) {
    refuse(err, SPEC_TAKE_IN_NOT_RELEASED,
           fmt("%s is %s, not released", version,
               frm->status ? frm->status : "without a status"));
    ok = 0;
  } else if (!spec_take_in_flows_forward(frm, rel)) {
    refuse(err, SPEC_TAKE_IN_WRONG_DIRECTION,
           fmt("results flow forward only: %s %s does not flow into the %s "
               "%s (a patch or emergency into the minor of its major, the "
               "production line into the major)",
               frm->kind ? frm->kind : "null", version,
               rel->kind ? rel->kind : "null",
               rel->version ? rel->version : "null"));
    ok = 0;
  }
  for (size_t i = 0; ok && i < options->others_len; i++) {
    others[i] = release_of(model, options->others[i], "a release", err);
    ok = others[i] != NULL;
  }
  if (ok) {
    /* The base chains, through the product's releases by version. */
    size_t n = options->others_len + 3;
    const SpecReleasePart **parts = calloc(n, sizeof *parts);
    for (size_t i = 0; i < options->others_len; i++)
      parts[i] = &others[i]->release;
    parts[options->others_len] = bas;
    parts[options->others_len + 1] = frm;
    parts[options->others_len + 2] = rel;
    int in_chain[2] = {0, 0};
    const SpecReleasePart *of[2] = {rel, frm};
    for (int w = 0; w < 2; w++) {
      SomStrList seen;
      som_strlist_init(&seen);
      for (const char *b = of[w]->base;
           b != NULL && b[0] != '\0' && index_of(&seen, b) < 0;) {
        som_strlist_push_copy(&seen, b);
        if (bas->version != NULL && strcmp(b, bas->version) == 0) {
          in_chain[w] = 1;
          break;
        }
        const SpecReleasePart *next = NULL;
        for (size_t i = 0; i < n; i++) {
          if (parts[i]->version != NULL && strcmp(parts[i]->version, b) == 0)
            next = parts[i]; /* the last of a version wins */
        }
        b = next == NULL ? NULL : next->base;
      }
      som_strlist_free(&seen);
    }
    free(parts);
    if (!in_chain[0] || !in_chain[1]) {
      char *what = !in_chain[0] ? fmt("the release %s", or_empty(rel->version))
                                : som_strdup(version);
      refuse(err, SPEC_TAKE_IN_BASE_MISMATCH,
             fmt("the base %s is not in the base chain of %s",
                 bas->version ? bas->version : "null", what));
      free(what);
      ok = 0;
    }
  }
  int already = 0;
  for (size_t i = 0; ok && i < rel->taken_in_len; i++) {
    if (rel->taken_in[i].version != NULL &&
        strcmp(rel->taken_in[i].version, version) == 0)
      already = 1;
  }
  if (!ok || already) {
    if (already) {
      result_init(out, version);
      out->already_taken_in = 1;
    }
    for (size_t i = 0; i < options->others_len; i++)
      release_drop(others[i]);
    free(others);
    release_drop(rel_r);
    release_drop(frm_r);
    release_drop(bas_r);
    return ok;
  }

  Pool pool;
  som_strlist_init(&pool.pool);
  SpecReflection refl = spec_reflection_make(model);
  ByRoot rb, fb, bb;
  by_root(model, release, &rb);
  by_root(model, from, &fb);
  by_root(model, base, &bb);
  result_init(out, version);
  /* The release's documents; a changed one replaced, a new one added. */
  out->documents =
      calloc(release->len + fb.roots.len + 1, sizeof(SpecDocument *));
  for (size_t i = 0; i < release->len; i++) {
    som_strlist_push_copy(&out->names, release->names[i]);
    out->documents[i] = malloc(sizeof(SpecDocument));
    spec_document_init(out->documents[i]);
    spec_document_copy(out->documents[i], release->documents[i]);
  }
  SomStrList roots;
  som_strlist_copy(&roots, &rb.roots);
  for (size_t i = 0; i < fb.roots.len; i++)
    if (index_of(&roots, fb.roots.items[i]) < 0)
      som_strlist_push_copy(&roots, fb.roots.items[i]);
  for (size_t i = 1; i < roots.len; i++) {
    char *x = roots.items[i];
    size_t j = i;
    while (j > 0 && strcmp(roots.items[j - 1], x) > 0) {
      roots.items[j] = roots.items[j - 1];
      j--;
    }
    roots.items[j] = x;
  }
  out->merges = calloc(roots.len + 1, sizeof(SpecThreeWayReport));
  SpecDocument empty;
  spec_document_init(&empty);
  for (size_t ri = 0; ri < roots.len; ri++) {
    const char *root = roots.items[ri];
    long long ir = by_root_find(&rb, root), ifr = by_root_find(&fb, root),
              ib = by_root_find(&bb, root);
    const char *name = ir >= 0 ? rb.names[ir] : fb.names[ifr];
    const SpecDocument *ours = ir >= 0 ? rb.docs[ir] : &empty;
    const SpecDocument *theirs = ifr >= 0 ? fb.docs[ifr] : &empty;
    SpecThreeWayOptions o;
    spec_three_way_options_init(&o, model);
    o.ours_label = "release";
    o.theirs_label = "take_in";
    o.view = clean_view;
    o.conflict_keeps_ours = 1;
    o.merge_change_ids = 0;
    SpecThreeWayResult r;
    spec_merge_three_way(ib >= 0 ? bb.docs[ib] : &empty, ours, theirs, &o, &r);
    SpecDocument *merged = r.merged;
    CanonicalPaths their_canon, ours_canon, merged_canon;
    spec_rm_canonical_init(&their_canon, theirs, &refl);
    spec_rm_canonical_init(&ours_canon, ours, &refl);
    spec_rm_canonical_init(&merged_canon, merged, &refl);
    SomMap their_ids, ours_ids;
    ids_once(&their_canon, theirs, &their_ids);
    ids_once(&ours_canon, ours, &ours_ids);
    const SpecThreeWayReport *rep = &r.report;

    /* Items added from theirs: their heading change ids qualified. */
    for (size_t a = 0; a < rep->added_len; a++) {
      const SpecThreeWayChange *x = &rep->added[a];
      if (strcmp(x->from, "theirs") != 0)
        continue;
      SomStrList paths;
      spec_document_changes_paths(merged, &paths);
      for (size_t p = 0; p < paths.len; p++) {
        if (!spec_rm_under(paths.items[p], x->path))
          continue;
        SomStrList ids, q;
        spec_document_changes(merged, paths.items[p], &ids);
        som_strlist_init(&q);
        for (size_t k = 0; k < ids.len; k++)
          som_strlist_push(&q, qualify(version, ids.items[k]));
        spec_document_set_changes(merged, paths.items[p], &q);
        som_strlist_free(&q);
        som_strlist_free(&ids);
      }
      som_strlist_free(&paths);
      SomStrList items;
      items_at(theirs, version,
               path_in(&pool, &merged_canon, x->path, &their_canon, &their_ids),
               &items);
      record(merged, &items, model, options, x->path);
      add_mark(out, name, x->path, NULL, "added", &items);
      som_strlist_free(&items);
    }
    /* Items removed or moved by theirs: recorded on the list or the item. */
    for (size_t a = 0; a < rep->removed_len; a++) {
      const SpecThreeWayChange *x = &rep->removed[a];
      if (strcmp(x->from, "theirs") != 0)
        continue;
      char *list = keep(&pool, list_of_item(x->path));
      char *in_theirs =
          path_in(&pool, &merged_canon, list, &their_canon, &their_ids);
      SomStrList items;
      items_at(theirs, version, in_theirs ? in_theirs : list, &items);
      CanonicalPaths now;
      spec_rm_canonical_init(&now, merged, &refl);
      SomMap now_ids;
      ids_once(&now, merged, &now_ids);
      char *at = path_in(&pool, &merged_canon, list, &merged_canon, &now_ids);
      som_map_free(&now_ids);
      spec_rm_canonical_free(&now);
      record(merged, &items, model, options, at ? at : list);
      add_mark(out, name, x->path, NULL, "removed", &items);
      som_strlist_free(&items);
    }
    for (size_t a = 0; a < rep->moved_len; a++) {
      const SpecThreeWayChange *x = &rep->moved[a];
      if (strcmp(x->from, "theirs") != 0)
        continue;
      SomStrList items;
      items_at(theirs, version,
               path_in(&pool, &merged_canon, x->path, &their_canon, &their_ids),
               &items);
      record(merged, &items, model, options, x->path);
      add_mark(out, name, x->path, NULL, "moved", &items);
      som_strlist_free(&items);
    }
    spec_rm_canonical_free(&merged_canon);
    spec_rm_canonical_init(&merged_canon, merged, &refl);
    /* Values taken from theirs: written as marks against the release's. */
    SomStrList added;
    som_strlist_init(&added);
    for (size_t a = 0; a < rep->added_len; a++)
      if (strcmp(rep->added[a].from, "theirs") == 0)
        som_strlist_push_copy(&added, rep->added[a].path);
    for (size_t m = 0; m < rep->merged_len; m++) {
      const SpecThreeWayChange *v = &rep->merged[m];
      if (strcmp(v->from, "theirs") != 0)
        continue;
      int skip = 0;
      for (size_t a = 0; a < added.len && !skip; a++)
        skip = spec_rm_under(v->path, added.items[a]);
      if (skip)
        continue;
      const char *field = v->field != NULL && strcmp(v->field, "headline") == 0
                              ? SPEC_HEADLINE_FIELD
                              : v->field;
      char *section =
          keep(&pool, spec_change_writer_section_of(v->path, field));
      SomStrList items;
      items_at(theirs, version,
               path_in(&pool, &merged_canon, section, &their_canon, &their_ids),
               &items);
      add_mark(out, name, v->path, v->field, v->kind, &items);
      SpecChangeWriter *w = writer_for(merged, &items, model, options);
      som_strlist_free(&items);
      if (w == NULL)
        continue;
      int textual = field != NULL && strcmp(field, SPEC_HEADLINE_FIELD) == 0;
      if (field != NULL &&
          (strcmp(field, "codeSpec") == 0 || strcmp(field, "units") == 0 ||
           strcmp(field, "changes") == 0)) {
        textual = -1;
      } else if (!textual) {
        textual = spec_rm_is_text(&refl, v->path, field);
      }
      if (textual != 1) {
        spec_change_writer_record_change(w, section);
        spec_change_writer_free(w);
        continue;
      }
      char *taken = keep(&pool, som_strdup(read_value(merged, v->path, field)));
      const char *earlier = read_value(
          ours, path_in(&pool, &merged_canon, v->path, &ours_canon, &ours_ids),
          field);
      put_plain(merged, v->path, field, earlier);
      SpecChangeMarkedText marked;
      memset(&marked, 0, sizeof marked);
      SpecChangeRefusal werr;
      spec_change_refusal_init(&werr);
      if (spec_change_writer_set_value(w, v->path, field, taken, &marked,
                                       &werr))
        spec_change_marked_text_free(&marked);
      spec_change_refusal_free(&werr);
      spec_change_writer_free(w);
    }
    som_strlist_free(&added);
    som_map_free(&their_ids);
    som_map_free(&ours_ids);
    spec_rm_canonical_free(&their_canon);
    spec_rm_canonical_free(&ours_canon);
    spec_rm_canonical_free(&merged_canon);

    som_strlist_push_copy(&out->merge_names, name);
    out->merges[out->merge_names.len - 1] = r.report;
    spec_three_way_report_init(&r.report);
    if (!same_document(merged, ours)) {
      long long at = index_of(&out->names, name);
      if (at < 0) {
        at = (long long)out->names.len;
        som_strlist_push_copy(&out->names, name);
        out->documents[at] = NULL;
      }
      if (out->documents[at] != NULL) {
        spec_document_free(out->documents[at]);
        free(out->documents[at]);
      }
      out->documents[at] = merged;
      r.merged = NULL;
      som_strlist_push_copy(&out->changed, name);
    }
    spec_three_way_result_free(&r);
  }
  spec_document_free(&empty);

  /* The take-in recorded in the PRM. */
  out->prm = malloc(sizeof(SpecDocument));
  spec_document_init(out->prm);
  {
    DocumentJson j;
    spec_document_to_json(release->prm, &j);
    spec_document_load_json(out->prm, &j);
    document_json_free(&j);
  }
  const char *kind =
      frm->kind != NULL && frm->kind[0] != '\0' ? frm->kind : "release";
  char *headline =
      fmt("%c%s %s taken in",
          (kind[0] >= 'a' && kind[0] <= 'z') ? kind[0] - 32 : kind[0], kind + 1,
          version);
  SomStrList all_items;
  som_strlist_init(&all_items);
  for (size_t i = 0; i < out->marks_len; i++) {
    for (size_t k = 0; k < out->marks[i].items.len; k++)
      if (index_of(&all_items, out->marks[i].items.items[k]) < 0)
        som_strlist_push_copy(&all_items, out->marks[i].items.items[k]);
  }
  char *joined = all_items.len ? som_strlist_join(&all_items, ", ") : NULL;
  const char *keys[4] = {"version", "date", "changeItems", "how"};
  const char *vals[4] = {version, options->date, joined,
                         "tomspecs :spec-take-in"};
  free(spec_ti_add_release_entry(model, out->prm, "takenIn", headline, keys,
                                 vals, 4));
  free(joined);
  free(headline);
  som_strlist_free(&all_items);

  /* The document-set checks over the merged set. */
  SpecNamedDocument *named =
      calloc(out->names.len + 2, sizeof(SpecNamedDocument));
  for (size_t i = 0; i < out->names.len; i++) {
    named[i].name = out->names.items[i];
    named[i].document = out->documents[i];
  }
  named[out->names.len].name = "prm.tomspecs.yaml";
  named[out->names.len].document = out->prm;
  SpecDocumentSet set;
  SpecDocumentSetError serr;
  spec_document_set_error_init(&serr);
  int set_ok =
      spec_document_set_new(model, named, out->names.len + 1, &set, &serr);
  free(named);
  if (!set_ok) {
    char *display = spec_document_set_error_display(&serr);
    refuse(err, SPEC_TAKE_IN_PRM_INVALID,
           fmt("the merged documents do not form a set: %s", display));
    free(display);
    ok = 0;
  } else {
    SpecSyncReport report;
    spec_sync_report(&set, NULL, &report);
    out->checks = spec_sync_report_to_json(&report);
    spec_sync_report_free(&report);
    spec_document_set_free(&set);
  }
  spec_document_set_error_free(&serr);

  /* The overlap with the impact set. */
  if (ok && options->impact != NULL) {
    out->impact_checked = 1;
    const char *kinds[2] = {"written", "reliedOn"};
    for (int k = 0; k < 2; k++) {
      const SomJson *rows = som_json_get(options->impact, kinds[k]);
      for (size_t i = 0; i < som_json_array_len(rows); i++) {
        const SomJson *row = som_json_array_at(rows, i);
        const char *section = som_json_as_str(som_json_get(row, "path"));
        if (row->type != SOM_JSON_OBJECT || section == NULL)
          continue;
        for (size_t p = 0; p < out->changed_paths.len; p++) {
          const char *path = out->changed_paths.items[p];
          if (!meets(path, section))
            continue;
          const char *slash = strchr(path, '/');
          SpecTakeInOverlap ov;
          ov.path = som_strdup(path);
          ov.root = slash ? som_strdup_n(path, (size_t)(slash - path))
                          : som_strdup(path);
          ov.overlap = som_strdup(kinds[k]);
          ov.section = som_strdup(section);
          PUSH(out->overlaps, out->overlaps_len, out->overlaps_cap, ov);
        }
      }
    }
  }
  som_strlist_free(&roots);
  by_root_free(&rb);
  by_root_free(&fb);
  by_root_free(&bb);
  som_strlist_free(&pool.pool);
  for (size_t i = 0; i < options->others_len; i++)
    release_drop(others[i]);
  free(others);
  release_drop(rel_r);
  release_drop(frm_r);
  release_drop(bas_r);
  if (!ok)
    spec_take_in_result_free(out);
  return ok;
}
