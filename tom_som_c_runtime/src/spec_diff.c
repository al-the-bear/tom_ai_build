/* spec_diff — the semantic diff of two versions of a specification. A port of
 * the Dart reference `spec_diff.dart`; see include/spec_diff.h. */
#include "spec_diff.h"

#include <stdlib.h>
#include <string.h>

#include "spec_change_marks.h"
#include "spec_embedded_api.h"
#include "spec_rcy_internal.h"
#include "spec_reflection.h"
#include "spec_review_annotations.h"

const char *spec_diff_marks_name(SpecDiffMarks m) {
  switch (m) {
  case SPEC_DIFF_MARKS_REJECT:
    return "reject";
  case SPEC_DIFF_MARKS_KEEP:
    return "keep";
  default:
    return "accept";
  }
}

int spec_diff_marks_from_name(const char *name, SpecDiffMarks *out) {
  for (int m = 0; m < SPEC_DIFF_MARKS_COUNT; m++) {
    if (name != NULL && strcmp(name, spec_diff_marks_name(m)) == 0) {
      *out = (SpecDiffMarks)m;
      return 1;
    }
  }
  return 0;
}

const char *spec_diff_change_kind_name(SpecDiffChangeKind k) {
  static const char *names[] = {"added", "removed", "moved", "changed"};
  return names[k];
}

const char *spec_diff_refusal_code_name(SpecDiffRefusalCode c) {
  switch (c) {
  case SPEC_DIFF_REFUSAL_FROM_DOCUMENTS:
    return "fromDocuments";
  case SPEC_DIFF_REFUSAL_TO_DOCUMENTS:
    return "toDocuments";
  default:
    return "";
  }
}

void spec_diff_refusal_init(SpecDiffRefusal *r) {
  r->code = SPEC_DIFF_REFUSAL_NONE;
  r->set = NULL;
  r->message = NULL;
}

void spec_diff_refusal_free(SpecDiffRefusal *r) {
  free(r->set);
  free(r->message);
  spec_diff_refusal_init(r);
}

char *spec_diff_refusal_to_json(const SpecDiffRefusal *r) {
  char *code = som_json_encode_str(spec_diff_refusal_code_name(r->code));
  char *msg = som_json_encode_str(r->message);
  char *out = rcy_fmt("{\"code\":%s,\"set\":%s,\"message\":%s}", code,
                      r->set == NULL ? "null" : r->set, msg);
  free(code);
  free(msg);
  return out;
}

/* ---- changes ------------------------------------------------------------- */

void spec_diff_change_free(SpecDiffChange *c) {
  free(c->path);
  free(c->field);
  free(c->from);
  free(c->to);
  som_json_free(c->old_value);
  som_json_free(c->new_value);
  free(c->text_diff);
  som_strlist_free(&c->change_ids);
  free(c->section);
}

static void put_sep(SomBuf *b, const char *key) {
  som_buf_putc(b, ',');
  char *k = som_json_encode_str(key);
  som_buf_puts(b, k);
  free(k);
  som_buf_putc(b, ':');
}

static void put_opt_str(SomBuf *b, const char *key, const char *v) {
  if (v == NULL)
    return;
  put_sep(b, key);
  char *s = som_json_encode_str(v);
  som_buf_puts(b, s);
  free(s);
}

char *spec_diff_change_to_json(const SpecDiffChange *c) {
  SomBuf b;
  som_buf_init(&b);
  char *p = som_json_encode_str(c->path);
  som_buf_puts(&b, "{\"path\":");
  som_buf_puts(&b, p);
  free(p);
  som_buf_puts(&b, ",\"kind\":\"");
  som_buf_puts(&b, spec_diff_change_kind_name(c->kind));
  som_buf_putc(&b, '"');
  put_opt_str(&b, "field", c->field);
  put_opt_str(&b, "from", c->from);
  put_opt_str(&b, "to", c->to);
  if (c->old_value != NULL) {
    put_sep(&b, "old");
    char *t = spec_json_encode(c->old_value);
    som_buf_puts(&b, t);
    free(t);
  }
  if (c->new_value != NULL) {
    put_sep(&b, "new");
    char *t = spec_json_encode(c->new_value);
    som_buf_puts(&b, t);
    free(t);
  }
  put_opt_str(&b, "textDiff", c->text_diff);
  if (c->has_change_ids) {
    put_sep(&b, "changeIds");
    som_buf_putc(&b, '[');
    for (size_t i = 0; i < c->change_ids.len; i++) {
      if (i > 0)
        som_buf_putc(&b, ',');
      char *s = som_json_encode_str(c->change_ids.items[i]);
      som_buf_puts(&b, s);
      free(s);
    }
    som_buf_putc(&b, ']');
  }
  som_buf_putc(&b, '}');
  return som_buf_take(&b);
}

typedef struct {
  SpecDiffChange *items;
  size_t len, cap;
} Changes;

static SpecDiffChange *push(Changes *l) {
  if (l->len == l->cap) {
    l->cap = l->cap ? l->cap * 2 : 16;
    l->items = realloc(l->items, l->cap * sizeof *l->items);
  }
  SpecDiffChange *c = &l->items[l->len++];
  memset(c, 0, sizeof *c);
  som_strlist_init(&c->change_ids);
  return c;
}

/* ---- the diff ------------------------------------------------------------ */

void spec_diff_init(SpecDiff *d) { memset(d, 0, sizeof *d); }

void spec_diff_free(SpecDiff *d) {
  for (size_t i = 0; i < d->len; i++) {
    SpecDiffDocument *doc = &d->documents[i];
    for (size_t k = 0; k < doc->len; k++)
      spec_diff_change_free(&doc->changes[k]);
    free(doc->changes);
    free(doc->document);
    free(doc->root);
  }
  free(d->documents);
  free(d->from);
  free(d->to);
  spec_diff_init(d);
}

size_t spec_diff_counts(const SpecDiff *d,
                        size_t counts[SPEC_DIFF_CHANGE_KIND_COUNT]) {
  size_t total = 0;
  for (int k = 0; k < SPEC_DIFF_CHANGE_KIND_COUNT; k++)
    counts[k] = 0;
  for (size_t i = 0; i < d->len; i++) {
    for (size_t k = 0; k < d->documents[i].len; k++) {
      counts[d->documents[i].changes[k].kind]++;
      total++;
    }
  }
  return total;
}

char *spec_diff_counts_json(const SpecDiff *d) {
  size_t c[SPEC_DIFF_CHANGE_KIND_COUNT];
  size_t total = spec_diff_counts(d, c);
  return rcy_fmt("{\"added\":%zu,\"removed\":%zu,\"moved\":%zu,\"changed\":"
                 "%zu,\"total\":%zu}",
                 c[0], c[1], c[2], c[3], total);
}

int spec_diff_is_empty(const SpecDiff *d) {
  for (size_t i = 0; i < d->len; i++) {
    if (d->documents[i].len > 0)
      return 0;
  }
  return 1;
}

char *spec_diff_to_json(const SpecDiff *d) {
  SomBuf b;
  som_buf_init(&b);
  char *from = som_json_encode_str(d->from), *to = som_json_encode_str(d->to);
  som_buf_puts(&b, "{\"from\":");
  som_buf_puts(&b, from);
  som_buf_puts(&b, ",\"to\":");
  som_buf_puts(&b, to);
  free(from);
  free(to);
  som_buf_puts(&b, ",\"documents\":[");
  for (size_t i = 0; i < d->len; i++) {
    const SpecDiffDocument *doc = &d->documents[i];
    if (i > 0)
      som_buf_putc(&b, ',');
    char *n = som_json_encode_str(doc->document);
    char *r = som_json_encode_str(doc->root);
    som_buf_puts(&b, "{\"document\":");
    som_buf_puts(&b, n);
    som_buf_puts(&b, ",\"root\":");
    som_buf_puts(&b, r);
    som_buf_puts(&b, ",\"changes\":[");
    free(n);
    free(r);
    for (size_t k = 0; k < doc->len; k++) {
      if (k > 0)
        som_buf_putc(&b, ',');
      char *c = spec_diff_change_to_json(&doc->changes[k]);
      som_buf_puts(&b, c);
      free(c);
    }
    som_buf_puts(&b, "]}");
  }
  som_buf_puts(&b, "],\"counts\":");
  char *counts = spec_diff_counts_json(d);
  som_buf_puts(&b, counts);
  free(counts);
  som_buf_putc(&b, '}');
  return som_buf_take(&b);
}

/* A copy of `doc` with every text read as `marks` says (heap). */
static SpecDocument *resolved(const SpecDocument *doc, SpecDiffMarks marks) {
  SpecDocument *copy = malloc(sizeof *copy);
  spec_document_init(copy);
  DocumentJson j;
  document_json_init(&j);
  spec_document_to_json(doc, &j);
  spec_document_load_json(copy, &j);
  document_json_free(&j);
  if (marks == SPEC_DIFF_MARKS_KEEP)
    return copy;
  int accept = marks == SPEC_DIFF_MARKS_ACCEPT;
  SomStrList paths;
  spec_document_content_paths(copy, &paths);
  for (size_t i = 0; i < paths.len; i++) {
    const char *raw = spec_document_content(copy, paths.items[i]);
    if (strchr(raw, '{') == NULL && strchr(raw, '>') == NULL)
      continue;
    char *blocks = spec_remove_annotation_blocks_text(raw);
    char *v = spec_apply_inline_marks_text(blocks, accept);
    spec_document_set_content(copy, paths.items[i], v);
    free(v);
    free(blocks);
  }
  som_strlist_free(&paths);
  spec_document_form_paths(copy, &paths);
  for (size_t i = 0; i < paths.len; i++) {
    SomStrList fields;
    spec_document_form_field_names(copy, paths.items[i], &fields);
    for (size_t k = 0; k < fields.len; k++) {
      const char *raw =
          spec_document_form_field(copy, paths.items[i], fields.items[k]);
      if (strchr(raw, '{') == NULL && strchr(raw, '>') == NULL)
        continue;
      char *blocks = spec_remove_annotation_blocks_text(raw);
      char *v = spec_apply_inline_marks_text(blocks, accept);
      spec_document_set_form_field(copy, paths.items[i], fields.items[k], v);
      free(v);
      free(blocks);
    }
    som_strlist_free(&fields);
  }
  som_strlist_free(&paths);
  spec_document_headline_paths(copy, &paths);
  for (size_t i = 0; i < paths.len; i++) {
    const char *raw = spec_document_headline(copy, paths.items[i]);
    if (strchr(raw, '{') == NULL && strchr(raw, '>') == NULL)
      continue;
    char *blocks = spec_remove_annotation_blocks_text(raw);
    char *v = spec_apply_inline_marks_text(blocks, accept);
    spec_document_set_headline(copy, paths.items[i], v);
    free(v);
    free(blocks);
  }
  som_strlist_free(&paths);
  return copy;
}

static void free_doc(SpecDocument *d) {
  spec_document_free(d);
  free(d);
}

typedef struct {
  const SpecDocument *a, *b; /* earlier, later */
  Changes *out;
} DiffCtx;

/* The heading change ids of `section` in `d` into `c`. */
static void set_ids(SpecDiffChange *c, const SpecDocument *d,
                    const char *section) {
  SomStrList v;
  if (spec_document_changes(d, section, &v) && v.len > 0) {
    c->has_change_ids = 1;
    som_strlist_free(&c->change_ids);
    c->change_ids = v;
    return;
  }
  som_strlist_free(&v);
}

static SomJson *str_json(const char *s) {
  return s == NULL ? NULL : som_json_new_str(s);
}

static void clone_into(SomJson **dst, const SomJson *v) {
  *dst = v == NULL ? NULL : som_json_clone(v);
}

/* One value change (at `at` in `section`, NULL: the change's own). */
static void emit_value(DiffCtx *x, const SpecVersionChange *c, const char *at,
                       const char *section) {
  const char *p = at != NULL ? at : c->path;
  const char *s = section != NULL ? section : c->section;
  int removed = c->kind == SPEC_VERSION_CHANGE_REMOVED;
  const SpecDocument *holder = removed ? x->a : x->b;
  if (c->has_embedded && c->embedded.len > 0) {
    for (size_t i = 0; i < c->embedded.len; i++) {
      const SpecEmbeddedChange *e = &c->embedded.items[i];
      SpecDiffChange *d = push(x->out);
      d->path = som_strdup(p);
      d->kind = (SpecDiffChangeKind)(e->kind == SPEC_VERSION_CHANGE_ADDED
                                         ? SPEC_DIFF_ADDED
                                     : e->kind == SPEC_VERSION_CHANGE_REMOVED
                                         ? SPEC_DIFF_REMOVED
                                         : SPEC_DIFF_CHANGED);
      d->section = som_strdup(s);
      d->field = e->key == NULL ? som_strdup(e->pointer)
                                : rcy_fmt("#%s%s", e->key, e->pointer);
      clone_into(&d->old_value, e->old_value);
      clone_into(&d->new_value, e->new_value);
      set_ids(d, holder, s);
    }
    return;
  }
  int text = c->what == SPEC_VERSION_VALUE_CONTENT ||
             c->what == SPEC_VERSION_VALUE_FORM_FIELD ||
             c->what == SPEC_VERSION_VALUE_HEADLINE;
  SpecDiffChange *d = push(x->out);
  d->path = som_strdup(p);
  d->kind = c->kind == SPEC_VERSION_CHANGE_ADDED     ? SPEC_DIFF_ADDED
            : c->kind == SPEC_VERSION_CHANGE_REMOVED ? SPEC_DIFF_REMOVED
                                                     : SPEC_DIFF_CHANGED;
  d->section = som_strdup(s);
  d->field = rcy_dup(c->field);
  d->old_value = str_json(c->old_value);
  d->new_value = str_json(c->new_value);
  if (text && c->kind == SPEC_VERSION_CHANGE_CHANGED && c->old_value != NULL &&
      c->new_value != NULL) {
    SpecMarkedChange m = spec_mark_change_text(c->old_value, c->new_value);
    d->text_diff = m.text;
    m.text = NULL;
    spec_marked_change_free(&m);
  }
  set_ids(d, holder, s);
}

/* ---- a subtree moved to another list ------------------------------------- */

typedef struct {
  char *key;
  SpecVersionValueKind kind;
  const char *path;  /* borrowed from the document */
  const char *field; /* static or borrowed */
  const char *value; /* borrowed */
  char *path_owned;
  char *field_owned;
} SubValue;

typedef struct {
  SubValue *items;
  size_t len, cap;
} SubValues;

static void sub_push(SubValues *l, char *key, SpecVersionValueKind kind,
                     const char *path, const char *field, const char *value) {
  if (l->len == l->cap) {
    l->cap = l->cap ? l->cap * 2 : 16;
    l->items = realloc(l->items, l->cap * sizeof *l->items);
  }
  SubValue *v = &l->items[l->len++];
  v->key = key;
  v->kind = kind;
  v->path_owned = som_strdup(path);
  v->field_owned = rcy_dup(field);
  v->path = v->path_owned;
  v->field = v->field_owned;
  v->value = value;
}

static void sub_free(SubValues *l) {
  for (size_t i = 0; i < l->len; i++) {
    free(l->items[i].key);
    free(l->items[i].path_owned);
    free(l->items[i].field_owned);
  }
  free(l->items);
}

static int sub_by_key(const void *a, const void *b, void *ctx) {
  (void)ctx;
  return strcmp(((const SubValue *)a)->key, ((const SubValue *)b)->key);
}

typedef const char *(*ReadFn)(const SpecDocument *d, const char *p);
typedef void (*PathsFn)(const SpecDocument *d, SomStrList *out);

static void sub_kind(const SpecDocument *d, const char *item, SubValues *out,
                     char tag, SpecVersionValueKind kind, PathsFn paths,
                     ReadFn read, const char *field) {
  SomStrList ps;
  paths(d, &ps);
  for (size_t i = 0; i < ps.len; i++) {
    const char *p = ps.items[i];
    if (!rcy_under(p, item))
      continue;
    const char *v = read(d, p);
    if (v == NULL || v[0] == '\0')
      continue;
    sub_push(out, rcy_fmt("%c%s", tag, p + strlen(item)), kind, p, field, v);
  }
  som_strlist_free(&ps);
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

static void sub_values(const SpecDocument *d, const char *item,
                       SubValues *out) {
  memset(out, 0, sizeof *out);
  sub_kind(d, item, out, 'c', SPEC_VERSION_VALUE_CONTENT,
           spec_document_content_paths, rd_content, NULL);
  SomStrList ps;
  spec_document_form_paths(d, &ps);
  for (size_t i = 0; i < ps.len; i++) {
    const char *p = ps.items[i];
    if (!rcy_under(p, item))
      continue;
    SomStrList fs;
    spec_document_form_field_names(d, p, &fs);
    for (size_t k = 0; k < fs.len; k++) {
      const char *v = spec_document_form_field(d, p, fs.items[k]);
      if (v == NULL || v[0] == '\0')
        continue;
      sub_push(out, rcy_fmt("f%s\x01%s", p + strlen(item), fs.items[k]),
               SPEC_VERSION_VALUE_FORM_FIELD, p, fs.items[k], v);
    }
    som_strlist_free(&fs);
  }
  som_strlist_free(&ps);
  sub_kind(d, item, out, 'h', SPEC_VERSION_VALUE_HEADLINE,
           spec_document_headline_paths, rd_headline, "@headline");
  sub_kind(d, item, out, 's', SPEC_VERSION_VALUE_CODE_SPEC,
           spec_document_code_spec_paths, rd_code_spec, "@codeSpec");
  sub_kind(d, item, out, 'u', SPEC_VERSION_VALUE_UNITS,
           spec_document_units_paths, rd_units, "@units");
  rcy_sort(out->items, out->len, sizeof *out->items, sub_by_key, NULL);
}

static const SubValue *sub_find(const SubValues *l, const char *key) {
  size_t lo = 0, hi = l->len;
  while (lo < hi) {
    size_t mid = (lo + hi) / 2;
    int c = strcmp(l->items[mid].key, key);
    if (c == 0)
      return &l->items[mid];
    if (c < 0)
      lo = mid + 1;
    else
      hi = mid;
  }
  return NULL;
}

static void subtree(DiffCtx *x, const char *old_item, const char *new_item) {
  SubValues before, after;
  sub_values(x->a, old_item, &before);
  sub_values(x->b, new_item, &after);
  SomMap keys;
  som_map_init(&keys);
  for (size_t i = 0; i < before.len; i++)
    som_map_set(&keys, before.items[i].key, "");
  for (size_t i = 0; i < after.len; i++)
    som_map_set(&keys, after.items[i].key, "");
  for (size_t i = 0; i < keys.len; i++) {
    const SubValue *bx = sub_find(&before, keys.entries[i].key);
    const SubValue *ay = sub_find(&after, keys.entries[i].key);
    if (bx != NULL && ay != NULL && strcmp(bx->value, ay->value) == 0)
      continue;
    const SubValue *one = ay != NULL ? ay : bx;
    SpecVersionChange c;
    memset(&c, 0, sizeof c);
    spec_embedded_changes_init(&c.embedded);
    c.kind = bx == NULL   ? SPEC_VERSION_CHANGE_ADDED
             : ay == NULL ? SPEC_VERSION_CHANGE_REMOVED
                          : SPEC_VERSION_CHANGE_CHANGED;
    c.what = one->kind;
    c.path = som_strdup(one->path);
    c.from_path = bx == NULL ? NULL : som_strdup(bx->path);
    c.field = rcy_dup(one->field);
    c.section = spec_change_section_of(one->path);
    c.old_value = bx == NULL ? NULL : som_strdup(bx->value);
    c.new_value = ay == NULL ? NULL : som_strdup(ay->value);
    const char *section = (one->kind == SPEC_VERSION_VALUE_HEADLINE ||
                           one->kind == SPEC_VERSION_VALUE_CODE_SPEC ||
                           one->kind == SPEC_VERSION_VALUE_UNITS)
                              ? one->path
                              : c.section;
    emit_value(x, &c, one->path, section);
    spec_version_change_free(&c);
  }
  som_map_free(&keys);
  sub_free(&before);
  sub_free(&after);
}

/* ---- one document ---------------------------------------------------------
 */

typedef struct {
  size_t index;
  SpecDiffChange change;
} Indexed;

static int by_indexed(const void *a, const void *b, void *ctx) {
  (void)ctx;
  const Indexed *x = a, *y = b;
  int c = strcmp(x->change.path, y->change.path);
  if (c != 0)
    return c;
  return x->index < y->index ? -1 : x->index > y->index;
}

static void diff_document(const SpecModel *model, const SpecDocument *a,
                          const SpecDocument *b, SpecSchemaResolver *schemas,
                          Changes *result) {
  SpecVersionComparison cmp;
  spec_compare_spec_versions(a, b, model, SPEC_COMPARE_VIEW_RAW, schemas, &cmp);
  Changes out;
  memset(&out, 0, sizeof out);
  DiffCtx x = {a, b, &out};

  /* Items of one side only whose stored section id the other side holds
   * elsewhere: moved to another list. */
  SomMap added, removed, added_twice, removed_twice;
  som_map_init(&added);
  som_map_init(&removed);
  som_map_init(&added_twice);
  som_map_init(&removed_twice);
  for (size_t i = 0; i < cmp.len; i++) {
    const SpecVersionChange *c = &cmp.changes[i];
    if (c->what != SPEC_VERSION_VALUE_ITEM)
      continue;
    int is_added = c->kind == SPEC_VERSION_CHANGE_ADDED;
    const char *id = spec_document_item_section_id(is_added ? b : a, c->path);
    if (id == NULL)
      continue;
    SomMap *map = is_added ? &added : &removed;
    SomMap *twice = is_added ? &added_twice : &removed_twice;
    if (som_map_get(map, id) != NULL)
      som_map_set(twice, id, "");
    som_map_set(map, id, c->path);
  }
  SomMap cross;
  som_map_init(&cross);
  for (size_t i = 0; i < added.len; i++) {
    const char *id = added.entries[i].key;
    if (som_map_get(&removed, id) != NULL &&
        som_map_get(&added_twice, id) == NULL &&
        som_map_get(&removed_twice, id) == NULL)
      som_map_set(&cross, id, "");
  }

  for (size_t i = 0; i < cmp.len; i++) {
    const SpecVersionChange *c = &cmp.changes[i];
    switch (c->what) {
    case SPEC_VERSION_VALUE_ORDER:
      continue;
    case SPEC_VERSION_VALUE_ITEM: {
      int is_added = c->kind == SPEC_VERSION_CHANGE_ADDED;
      const char *id = spec_document_item_section_id(is_added ? b : a, c->path);
      if (id != NULL && som_map_get(&cross, id) != NULL) {
        if (c->kind == SPEC_VERSION_CHANGE_REMOVED)
          continue;
        char *old = som_strdup(som_map_get(&removed, id));
        SpecDiffChange *d = push(&out);
        d->path = som_strdup(c->path);
        d->kind = SPEC_DIFF_MOVED;
        d->section = som_strdup(c->path);
        d->from = som_strdup(old);
        d->to = som_strdup(c->path);
        set_ids(d, b, c->path);
        subtree(&x, old, c->path);
        free(old);
        continue;
      }
      SpecDiffChange *d = push(&out);
      d->path = som_strdup(c->path);
      d->kind = is_added                                 ? SPEC_DIFF_ADDED
                : c->kind == SPEC_VERSION_CHANGE_REMOVED ? SPEC_DIFF_REMOVED
                                                         : SPEC_DIFF_CHANGED;
      d->section = som_strdup(c->section);
      set_ids(d, c->kind == SPEC_VERSION_CHANGE_REMOVED ? a : b, c->section);
      break;
    }
    case SPEC_VERSION_VALUE_ITEM_ID: {
      SpecDiffChange *d = push(&out);
      d->path = som_strdup(c->path);
      d->kind = SPEC_DIFF_CHANGED;
      d->section = som_strdup(c->section);
      d->field = som_strdup("@sectionId");
      d->old_value = str_json(c->old_value);
      d->new_value = str_json(c->new_value);
      set_ids(d, b, c->section);
      break;
    }
    default:
      emit_value(&x, c, NULL, NULL);
    }
  }

  /* Items standing at another path in the same list. */
  const SomStrList *rf = &cmp.renamed_from, *rt = &cmp.renamed_to;
  for (size_t i = 0; i < rf->len; i++) {
    const char *o = rf->items[i], *n = rt->items[i];
    if (strcmp(o, n) == 0)
      continue;
    long parent = -1;
    for (size_t k = 0; k < rf->len; k++) {
      const char *kk = rf->items[k];
      size_t kl = strlen(kk);
      if (k != i && strncmp(o, kk, kl) == 0 && o[kl] == '/' &&
          (parent < 0 || kl > strlen(rf->items[parent])))
        parent = (long)k;
    }
    if (parent >= 0) {
      char *via =
          rcy_fmt("%s%s", rt->items[parent], o + strlen(rf->items[parent]));
      int same = strcmp(via, n) == 0;
      free(via);
      if (same)
        continue;
    }
    SpecDiffChange *d = push(&out);
    d->path = som_strdup(n);
    d->kind = SPEC_DIFF_MOVED;
    d->section = som_strdup(n);
    d->from = som_strdup(o);
    d->to = som_strdup(n);
    set_ids(d, b, n);
  }

  Indexed *ix = calloc(out.len + 1, sizeof *ix);
  for (size_t i = 0; i < out.len; i++) {
    ix[i].index = i;
    ix[i].change = out.items[i];
  }
  rcy_sort(ix, out.len, sizeof *ix, by_indexed, NULL);
  for (size_t i = 0; i < out.len; i++) {
    SpecDiffChange *d = push(result);
    *d = ix[i].change;
  }
  free(ix);
  free(out.items);
  som_map_free(&added);
  som_map_free(&removed);
  som_map_free(&added_twice);
  som_map_free(&removed_twice);
  som_map_free(&cross);
  spec_version_comparison_free(&cmp);
}

/* ---- the entry point ------------------------------------------------------
 */

static int assemble(const SpecModel *model, const SpecNamedDocument *docs,
                    size_t len, SpecDocumentSet *set, SpecDiffRefusalCode code,
                    const char *label, SpecDiffRefusal *refusal) {
  SpecDocumentSetError err;
  spec_document_set_error_init(&err);
  if (spec_document_set_from_fragments(model, docs, len, set, &err)) {
    spec_document_set_error_free(&err);
    return 1;
  }
  refusal->code = code;
  refusal->message = rcy_fmt("the %s documents do not form a set: %s", label,
                             err.message == NULL ? "" : err.message);
  refusal->set = spec_document_set_error_to_json(&err);
  spec_document_set_error_free(&err);
  return 0;
}

static int under_or_at(const char *p, const char *prefix) {
  return rcy_under(p, prefix);
}

int spec_diff(const SpecModel *model, const SpecNamedDocument *from,
              size_t from_len, const SpecNamedDocument *to, size_t to_len,
              const char *from_label, const char *to_label, SpecDiffMarks marks,
              const char *path, SpecSchemaResolver *schemas, SpecDiff *out,
              SpecDiffRefusal *refusal) {
  spec_diff_init(out);
  spec_diff_refusal_init(refusal);
  const char *fl = from_label == NULL ? "from" : from_label;
  const char *tl = to_label == NULL ? "to" : to_label;
  SpecDocumentSet from_set, to_set;
  if (!assemble(model, from, from_len, &from_set,
                SPEC_DIFF_REFUSAL_FROM_DOCUMENTS, fl, refusal))
    return 0;
  if (!assemble(model, to, to_len, &to_set, SPEC_DIFF_REFUSAL_TO_DOCUMENTS, tl,
                refusal)) {
    spec_document_set_free(&from_set);
    return 0;
  }
  out->from = som_strdup(fl);
  out->to = som_strdup(tl);
  SpecDocument empty;
  spec_document_init(&empty);
  SomStrList names;
  spec_document_set_names(&to_set, &names);
  SomStrList pair_names, pair_roots;
  som_strlist_init(&pair_names);
  som_strlist_init(&pair_roots);
  const SpecDocument **befores = NULL, **afters = NULL;
  size_t n = 0;
  SomStrList fnames;
  spec_document_set_names(&from_set, &fnames);
  befores = calloc(names.len + fnames.len + 1, sizeof *befores);
  afters = calloc(names.len + fnames.len + 1, sizeof *afters);
  for (size_t i = 0; i < names.len; i++) {
    const char *root = spec_document_set_root_of(&to_set, names.items[i]);
    const char *old = spec_document_set_name_of(&from_set, root);
    som_strlist_push_copy(&pair_names, names.items[i]);
    som_strlist_push_copy(&pair_roots, root);
    befores[n] = old == NULL ? &empty : spec_document_set_get(&from_set, old);
    afters[n] = spec_document_set_get(&to_set, names.items[i]);
    n++;
  }
  for (size_t i = 0; i < fnames.len; i++) {
    const char *root = spec_document_set_root_of(&from_set, fnames.items[i]);
    if (spec_document_set_name_of(&to_set, root) != NULL)
      continue;
    som_strlist_push_copy(&pair_names, fnames.items[i]);
    som_strlist_push_copy(&pair_roots, root);
    befores[n] = spec_document_set_get(&from_set, fnames.items[i]);
    afters[n] = &empty;
    n++;
  }
  out->documents = calloc(n + 1, sizeof *out->documents);
  for (size_t i = 0; i < n; i++) {
    SpecDocument *ra = resolved(befores[i], marks);
    SpecDocument *rb = resolved(afters[i], marks);
    Changes changes;
    memset(&changes, 0, sizeof changes);
    diff_document(model, ra, rb, schemas, &changes);
    SpecDiffDocument *doc = &out->documents[out->len++];
    doc->document = som_strdup(pair_names.items[i]);
    const SpecRoot *root =
        spec_model_root_by_type(model, pair_roots.items[i], NULL);
    doc->root = som_strdup(root == NULL ? pair_roots.items[i]
                                        : spec_reflection_root_segment(root));
    for (size_t k = 0; k < changes.len; k++) {
      SpecDiffChange *c = &changes.items[k];
      int keep = path == NULL || under_or_at(c->path, path) ||
                 (c->from != NULL && under_or_at(c->from, path));
      if (!keep) {
        spec_diff_change_free(c);
        continue;
      }
      if (doc->len == doc->cap) {
        doc->cap = doc->cap ? doc->cap * 2 : 16;
        doc->changes = realloc(doc->changes, doc->cap * sizeof *doc->changes);
      }
      doc->changes[doc->len++] = *c;
    }
    free(changes.items);
    free_doc(ra);
    free_doc(rb);
  }
  out->cap = n;
  free(befores);
  free(afters);
  som_strlist_free(&names);
  som_strlist_free(&fnames);
  som_strlist_free(&pair_names);
  som_strlist_free(&pair_roots);
  spec_document_free(&empty);
  spec_document_set_free(&from_set);
  spec_document_set_free(&to_set);
  return 1;
}

/* ---- the report -----------------------------------------------------------
 */

/* The longest run of backticks starting a line of `text` (after its leading
 * white space). */
static size_t longest_fence_run(const char *text) {
  size_t longest = 0;
  const char *line = text;
  for (;;) {
    const char *p = line;
    while (*p == ' ' || *p == '\t' || *p == '\r' || *p == '\f' || *p == '\v')
      p++;
    size_t n = 0;
    while (p[n] == '`')
      n++;
    if (n > longest)
      longest = n;
    const char *nl = strchr(line, '\n');
    if (nl == NULL)
      break;
    line = nl + 1;
  }
  return longest;
}

static char *trim_right(char *s) {
  size_t n = strlen(s);
  while (n > 0 && rcy_space(s[n - 1]))
    n--;
  s[n] = '\0';
  return s;
}

static void write_value(SomBuf *b, const char *label, const SomJson *value) {
  char *text = value->type == SOM_JSON_STR
                   ? som_strdup(value->as.str)
                   : trim_right(spec_write_embedded_yaml(value, NULL));
  if (strchr(text, '\n') == NULL) {
    som_buf_puts(b, "  - ");
    som_buf_puts(b, label);
    som_buf_puts(b, ": ");
    som_buf_puts(b, text);
    som_buf_putc(b, '\n');
    free(text);
    return;
  }
  size_t longest = longest_fence_run(text);
  size_t fence = longest + 1 < 3 ? 3 : longest + 1;
  som_buf_puts(b, "  - ");
  som_buf_puts(b, label);
  som_buf_puts(b, ":\n\n    ");
  for (size_t i = 0; i < fence; i++)
    som_buf_putc(b, '`');
  som_buf_puts(b, "text\n");
  const char *line = text;
  for (;;) {
    const char *nl = strchr(line, '\n');
    size_t n = nl == NULL ? strlen(line) : (size_t)(nl - line);
    if (n > 0) {
      som_buf_puts(b, "    ");
      som_buf_putn(b, line, n);
    }
    som_buf_putc(b, '\n');
    if (nl == NULL)
      break;
    line = nl + 1;
  }
  som_buf_puts(b, "    ");
  for (size_t i = 0; i < fence; i++)
    som_buf_putc(b, '`');
  som_buf_putc(b, '\n');
  free(text);
}

char *spec_diff_markdown(const SpecDiff *d) {
  size_t c[SPEC_DIFF_CHANGE_KIND_COUNT];
  size_t total = spec_diff_counts(d, c);
  SomBuf b;
  som_buf_init(&b);
  char *head = rcy_fmt("# Specification Diff\n\nFrom: %s\nTo: %s\nSummary: "
                       "%zu change(s): %zu added, %zu removed, %zu moved, %zu "
                       "changed\n",
                       d->from, d->to, total, c[0], c[1], c[2], c[3]);
  som_buf_puts(&b, head);
  free(head);
  for (size_t i = 0; i < d->len; i++) {
    const SpecDiffDocument *doc = &d->documents[i];
    som_buf_puts(&b, "\n## ");
    som_buf_puts(&b, doc->document);
    som_buf_puts(&b, " (");
    som_buf_puts(&b, doc->root);
    som_buf_puts(&b, ")\n\n");
    if (doc->len == 0) {
      som_buf_puts(&b, "No change.\n");
      continue;
    }
    /* The sections, in the order of their first change. */
    SomStrList sections;
    som_strlist_init(&sections);
    for (size_t k = 0; k < doc->len; k++)
      rcy_add(&sections, doc->changes[k].section);
    for (size_t s = 0; s < sections.len; s++) {
      if (s > 0)
        som_buf_putc(&b, '\n');
      som_buf_puts(&b, "### `");
      som_buf_puts(&b, sections.items[s]);
      som_buf_puts(&b, "`\n");
      const SpecDiffChange *first = NULL;
      for (size_t k = 0; k < doc->len && first == NULL; k++) {
        if (strcmp(doc->changes[k].section, sections.items[s]) == 0)
          first = &doc->changes[k];
      }
      if (first->has_change_ids) {
        char *ids = som_strlist_join(&first->change_ids, ", ");
        som_buf_puts(&b, "\nChange ids: ");
        som_buf_puts(&b, ids);
        som_buf_putc(&b, '\n');
        free(ids);
      }
      for (size_t k = 0; k < doc->len; k++) {
        const SpecDiffChange *ch = &doc->changes[k];
        if (strcmp(ch->section, sections.items[s]) != 0)
          continue;
        som_buf_puts(&b, "\n- ");
        if (ch->kind == SPEC_DIFF_MOVED) {
          char *t = rcy_fmt("**moved** `%s` \xe2\x86\x92 `%s`",
                            ch->from == NULL ? "null" : ch->from,
                            ch->to == NULL ? "null" : ch->to);
          som_buf_puts(&b, t);
          free(t);
        } else {
          som_buf_puts(&b, "**");
          som_buf_puts(&b, spec_diff_change_kind_name(ch->kind));
          som_buf_puts(&b, "** `");
          som_buf_puts(&b, ch->path);
          som_buf_putc(&b, '`');
          if (ch->field != NULL) {
            som_buf_puts(&b, " `");
            som_buf_puts(&b, ch->field);
            som_buf_putc(&b, '`');
          }
        }
        som_buf_putc(&b, '\n');
        if (ch->old_value != NULL)
          write_value(&b, "Old", ch->old_value);
        if (ch->new_value != NULL)
          write_value(&b, "New", ch->new_value);
        if (ch->text_diff != NULL) {
          SomJson *t = som_json_new_str(ch->text_diff);
          write_value(&b, "Diff", t);
          som_json_free(t);
        }
      }
    }
    som_strlist_free(&sections);
  }
  return som_buf_take(&b);
}
