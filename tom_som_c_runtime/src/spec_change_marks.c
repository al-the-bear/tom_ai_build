/* spec_change_marks — see include/spec_change_marks.h. A port of the C++
 * runtime's spec_change_marks.cpp. */
#include "spec_change_marks.h"

#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "spec_change_items.h"
#include "spec_embedded_api.h"
#include "spec_reflection.h"
#include "spec_value_markdown.h"

/* ---- small helpers --------------------------------------------------------- */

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

static int is_under(const char *path, const char *prefix) {
  size_t n = strlen(prefix);
  return strncmp(path, prefix, n) == 0 && (path[n] == '\0' || path[n] == '/');
}

/* The list an item path `<list>-<n>` belongs to (owned), or NULL. */
static char *list_of(const char *item_path) {
  const char *dash = strrchr(item_path, '-');
  if (dash == NULL || dash[1] == '\0')
    return NULL;
  for (const char *q = dash + 1; *q != '\0'; q++) {
    if (*q < '0' || *q > '9')
      return NULL;
  }
  return som_strdup_n(item_path, (size_t)(dash - item_path));
}

static int cmp_str(const void *a, const void *b) {
  return strcmp(*(const char *const *)a, *(const char *const *)b);
}

/* `l` sorted, each once. */
static void sort_unique(SomStrList *l) {
  qsort(l->items, l->len, sizeof(char *), cmp_str);
  size_t k = 0;
  for (size_t i = 0; i < l->len; i++) {
    if (k > 0 && strcmp(l->items[k - 1], l->items[i]) == 0) {
      free(l->items[i]);
      continue;
    }
    l->items[k++] = l->items[i];
  }
  l->len = k;
}

static size_t slashes(const char *s) {
  size_t n = 0;
  for (; *s != '\0'; s++)
    n += *s == '/';
  return n;
}

/* A copy of `doc`'s stores (unbound). */
static void copy_of(SpecDocument *dst, const SpecDocument *src) {
  spec_document_init(dst);
  DocumentJson j;
  document_json_init(&j);
  spec_document_to_json(src, &j);
  spec_document_load_json(dst, &j);
  document_json_free(&j);
}

/* `path` after the renames `from[i]` → `to[i]`: the longest old item path it
 * equals or lies beneath is replaced. Owned. */
static char *renamed_path(const SomStrList *from, const SomStrList *to,
                          const char *path) {
  size_t best = (size_t)-1, best_len = 0;
  for (size_t i = 0; from != NULL && i < from->len; i++) {
    size_t n = strlen(from->items[i]);
    if (is_under(path, from->items[i]) && (best == (size_t)-1 || n > best_len)) {
      best = i;
      best_len = n;
    }
  }
  if (best == (size_t)-1)
    return som_strdup(path);
  return fmt("%s%s", to->items[best], path + best_len);
}

/* Sets `key` to `value` in the pairs (`keys[i]` → `values[i]`). */
static void put_pair(SomStrList *keys, SomStrList *values, const char *key,
                     const char *value) {
  for (size_t i = 0; i < keys->len; i++) {
    if (strcmp(keys->items[i], key) == 0) {
      free(values->items[i]);
      values->items[i] = som_strdup(value);
      return;
    }
  }
  som_strlist_push_copy(keys, key);
  som_strlist_push_copy(values, value);
}

/* ---- small forms ----------------------------------------------------------- */

static void put_opt(SomBuf *b, const char *v) {
  if (v == NULL) {
    som_buf_puts(b, "null");
    return;
  }
  char *e = som_json_encode_str(v);
  som_buf_puts(b, e);
  free(e);
}

char *spec_change_context_to_json(const SpecChangeContext *c) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "{\"changeItems\":[");
  for (size_t i = 0; c->change_items != NULL && i < c->change_items->len; i++) {
    if (i > 0)
      som_buf_putc(&b, ',');
    put_opt(&b, c->change_items->items[i]);
  }
  som_buf_puts(&b, "],\"author\":");
  put_opt(&b, c->author);
  som_buf_puts(&b, ",\"at\":");
  put_opt(&b, c->at);
  som_buf_putc(&b, '}');
  return som_buf_take(&b);
}

const char *spec_change_mode_name(SpecChangeMode mode) {
  return mode == SPEC_CHANGE_MODE_MARKED ? "marked" : "plain";
}

void spec_change_refusal_init(SpecChangeRefusal *r) {
  r->code = NULL;
  r->message = NULL;
  r->path = NULL;
  r->field = NULL;
}

void spec_change_refusal_free(SpecChangeRefusal *r) {
  if (r == NULL)
    return;
  free(r->message);
  free(r->path);
  free(r->field);
  spec_change_refusal_init(r);
}

int spec_change_refusal_is_set(const SpecChangeRefusal *r) {
  return r->code != NULL || r->message != NULL;
}

char *spec_change_refusal_to_json(const SpecChangeRefusal *r) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "{\"code\":");
  put_opt(&b, r->code);
  som_buf_puts(&b, ",\"path\":");
  put_opt(&b, r->path);
  som_buf_puts(&b, ",\"field\":");
  put_opt(&b, r->field);
  som_buf_puts(&b, ",\"message\":");
  put_opt(&b, r->message != NULL ? r->message : "");
  som_buf_putc(&b, '}');
  return som_buf_take(&b);
}

/* Sets `*err` (when non-NULL) to `code` with `message` (owned). */
static void refuse(SpecChangeRefusal *err, const char *code, char *message,
                   const char *path, const char *field) {
  if (err == NULL) {
    free(message);
    return;
  }
  spec_change_refusal_free(err);
  err->code = code;
  err->message = message;
  err->path = path != NULL ? som_strdup(path) : NULL;
  err->field = field != NULL ? som_strdup(field) : NULL;
}

/* A failure that is no refusal of the write path. */
static void fail(SpecChangeRefusal *err, char *message) {
  refuse(err, NULL, message, NULL, NULL);
}

static void fail_embedded(SpecChangeRefusal *err, const SpecEmbeddedError *e) {
  fail(err, fmt("%s: %s", e->code != NULL ? e->code : "",
                e->message != NULL ? e->message : ""));
}

/* ---- the mode and the release ---------------------------------------------- */

static int str_eq(const char *a, const char *b) {
  return a != NULL && b != NULL && strcmp(a, b) == 0;
}

int spec_change_mode(const SpecRelease *release, int allow_released,
                     SpecChangeMode *out, SpecChangeRefusal *err) {
  *out = SPEC_CHANGE_MODE_PLAIN;
  if (release == NULL)
    return 1;
  const char *status = release->release.status;
  if (str_eq(status, "released") || str_eq(status, "withdrawn")) {
    if (allow_released)
      return 1;
    char *label = spec_release_label(release);
    refuse(err, SPEC_CHANGE_REFUSAL_RELEASED_FOLDER,
           fmt("the release %s is %s: its documents are not written (pass "
               "allowReleased to write them anyway)",
               label, status),
           NULL, NULL);
    free(label);
    return 0;
  }
  if (str_eq(status, "inWork") && !str_eq(release->release.kind, "initial") &&
      release->change_items_len > 0)
    *out = SPEC_CHANGE_MODE_MARKED;
  return 1;
}

SpecRelease *spec_release_of_prm(const SpecModel *model,
                                 const SpecDocument *prm) {
  SpecDocument copy;
  copy_of(&copy, prm);
  SpecNamedDocument named = {"prm.tomspecs.yaml", &copy};
  SpecDocumentSet *set = calloc(1, sizeof(SpecDocumentSet));
  SpecDocumentSetError e;
  spec_document_set_error_init(&e);
  int ok = spec_document_set_new(model, &named, 1, set, &e);
  spec_document_set_error_free(&e);
  spec_document_free(&copy);
  if (!ok) {
    free(set);
    return NULL;
  }
  SpecRelease *r = calloc(1, sizeof(SpecRelease));
  if (!spec_release_read(set, r)) {
    free(r);
    spec_document_set_free(set);
    free(set);
    return NULL;
  }
  r->owned_set = set;
  return r;
}

char *spec_change_section_of(const char *value_path) {
  const char *slash = strrchr(value_path, '/');
  if (slash != NULL && slash > value_path && strcmp(slash + 1, "content") == 0)
    return som_strdup_n(value_path, (size_t)(slash - value_path));
  return som_strdup(value_path);
}

SpecDocument *spec_release_view(const SpecDocument *document,
                                const SpecModel *model,
                                SpecSchemaResolver *schemas) {
  SpecDocument *view = malloc(sizeof(SpecDocument));
  copy_of(view, document);
  SomStrList paths;
  spec_document_content_paths(view, &paths);
  for (size_t i = 0; i < paths.len; i++) {
    const char *v = spec_document_content(view, paths.items[i]);
    if (v == NULL || !spec_has_release_change_marks(v))
      continue;
    char *t = spec_accept_release_changes_text(v);
    if (model != NULL) {
      char *c =
          spec_embedded_canonical_text(model, paths.items[i], t, schemas);
      if (c != NULL) {
        free(t);
        t = c;
      }
    }
    spec_document_set_content(view, paths.items[i], t);
    free(t);
  }
  som_strlist_free(&paths);
  spec_document_form_paths(view, &paths);
  for (size_t i = 0; i < paths.len; i++) {
    SomStrList fields;
    spec_document_form_field_names(view, paths.items[i], &fields);
    for (size_t f = 0; f < fields.len; f++) {
      const char *v =
          spec_document_form_field(view, paths.items[i], fields.items[f]);
      if (v == NULL || !spec_has_release_change_marks(v))
        continue;
      char *t = spec_accept_release_changes_text(v);
      spec_document_set_form_field(view, paths.items[i], fields.items[f], t);
      free(t);
    }
    som_strlist_free(&fields);
  }
  som_strlist_free(&paths);
  spec_document_headline_paths(view, &paths);
  for (size_t i = 0; i < paths.len; i++) {
    const char *v = spec_document_headline(view, paths.items[i]);
    if (v == NULL || !spec_has_release_change_marks(v))
      continue;
    char *t = spec_accept_release_changes_text(v);
    spec_document_set_headline(view, paths.items[i], t);
    free(t);
  }
  som_strlist_free(&paths);
  return view;
}

/* ---- the writer ------------------------------------------------------------ */

struct SpecChangeWriter {
  SpecDocument *document;
  SomStrList change_items;
  char *author;
  char *at;
  const SpecModel *model;
  SpecSchemaResolver *schemas; /* borrowed, or owned (`owns_schemas`) */
  int owns_schemas;
  char *changed_at;
  SomStrList added; /* the items this writer added */
};

SpecChangeWriter *spec_change_writer_new(SpecDocument *document,
                                         const SpecChangeContext *context,
                                         const SpecModel *model,
                                         SpecSchemaResolver *schemas,
                                         SpecReviewClock clock,
                                         void *clock_context,
                                         SpecChangeRefusal *err) {
  char *changed_at = NULL;
  if (context->at != NULL) {
    SpecReviewAnnotationError e;
    spec_review_annotation_error_init(&e);
    changed_at = spec_review_normalize_time(context->at, &e);
    if (changed_at == NULL) {
      fail(err, som_strdup(e.message != NULL ? e.message : "not a time"));
      spec_review_annotation_error_free(&e);
      return NULL;
    }
    spec_review_annotation_error_free(&e);
  } else if (clock != NULL) {
    changed_at = clock(clock_context);
  }
  if (changed_at == NULL)
    changed_at = spec_review_system_time();
  const SomStrList *items = context->change_items;
  if (items == NULL || items->len == 0) {
    refuse(err, SPEC_CHANGE_REFUSAL_NO_ACTIVE_CHANGE_ITEMS,
           som_strdup("the release marks its changes, and the write names no "
                      "change item"),
           NULL, NULL);
    free(changed_at);
    return NULL;
  }
  char *problem = spec_changes_problem(items);
  if (problem != NULL) {
    refuse(err, SPEC_CHANGE_REFUSAL_CHANGE_ITEM_INVALID,
           fmt("the change items of the write are not a list of change "
               "items: %s",
               problem),
           NULL, NULL);
    free(problem);
    free(changed_at);
    return NULL;
  }
  if (context->author != NULL && !spec_review_is_member_id(context->author)) {
    fail(err, som_strdup("is not a member id"));
    free(changed_at);
    return NULL;
  }
  SpecChangeWriter *w = calloc(1, sizeof(SpecChangeWriter));
  w->document = document;
  som_strlist_copy(&w->change_items, items);
  w->author = context->author != NULL ? som_strdup(context->author) : NULL;
  w->at = context->at != NULL ? som_strdup(context->at) : NULL;
  w->model = model;
  w->schemas = schemas;
  w->changed_at = changed_at;
  som_strlist_init(&w->added);
  return w;
}

int spec_change_writer_for_release(SpecDocument *document,
                                   const SpecRelease *release,
                                   const SpecChangeContext *context,
                                   int allow_released, const SpecModel *model,
                                   SpecSchemaResolver *schemas,
                                   SpecChangeWriter **out,
                                   SpecChangeRefusal *err) {
  *out = NULL;
  SpecChangeMode mode;
  if (!spec_change_mode(release, allow_released, &mode, err))
    return 0;
  if (mode == SPEC_CHANGE_MODE_PLAIN)
    return 1;
  if (context == NULL) {
    char *label = spec_release_label(release);
    refuse(err, SPEC_CHANGE_REFUSAL_NO_ACTIVE_CHANGE_ITEMS,
           fmt("the release %s is in work and marks its changes; name the "
               "change items the write serves",
               label),
           NULL, NULL);
    free(label);
    return 0;
  }
  *out = spec_change_writer_new(document, context, model, schemas, NULL, NULL,
                                err);
  return *out != NULL;
}

void spec_change_writer_free(SpecChangeWriter *w) {
  if (w == NULL)
    return;
  som_strlist_free(&w->change_items);
  free(w->author);
  free(w->at);
  free(w->changed_at);
  som_strlist_free(&w->added);
  if (w->owns_schemas)
    spec_schema_resolver_free(w->schemas);
  free(w);
}

SpecDocument *spec_change_writer_document(const SpecChangeWriter *w) {
  return w->document;
}

const char *spec_change_writer_changed_at(const SpecChangeWriter *w) {
  return w->changed_at;
}

static SpecSchemaResolver *writer_schemas(SpecChangeWriter *w) {
  if (w->schemas == NULL) {
    w->schemas = spec_schema_resolver_new_bundled(NULL, 0, NULL);
    w->owns_schemas = 1;
  }
  return w->schemas;
}

void spec_change_writer_record_change(SpecChangeWriter *w,
                                      const char *section_path) {
  SomStrList ids;
  spec_document_changes(w->document, section_path, &ids);
  int grew = 0;
  for (size_t i = 0; i < w->change_items.len; i++) {
    if (!som_strlist_contains(&ids, w->change_items.items[i])) {
      som_strlist_push_copy(&ids, w->change_items.items[i]);
      grew = 1;
    }
  }
  if (grew)
    spec_document_set_changes(w->document, section_path, &ids);
  som_strlist_free(&ids);
}

static int is_new(const SpecChangeWriter *w, const char *path) {
  for (size_t i = 0; i < w->added.len; i++) {
    if (is_under(path, w->added.items[i]))
      return 1;
  }
  return 0;
}

static int is_embedded(const SpecChangeWriter *w, const char *path,
                       const char *field) {
  if (field != NULL || w->model == NULL)
    return 0;
  SpecEmbeddedContent def;
  if (!spec_embedded_content_at(w->model, path, &def))
    return 0;
  spec_embedded_content_free(&def);
  return 1;
}

static int is_markdown(const SpecChangeWriter *w, const char *path,
                       const char *field) {
  if (w->model == NULL)
    return 0;
  SpecReflection refl = spec_reflection_make(w->model);
  return spec_value_is_markdown(&refl, path, field);
}

static int is_headline(const char *field) {
  return field != NULL && strcmp(field, SPEC_HEADLINE_FIELD) == 0;
}

static const char *get(const SpecChangeWriter *w, const char *path,
                       const char *field) {
  const char *v = is_headline(field) ? spec_document_headline(w->document, path)
                  : field != NULL
                      ? spec_document_form_field(w->document, path, field)
                      : spec_document_content(w->document, path);
  return v != NULL ? v : "";
}

/* Writes `value` at `path` / `field`; 0 with `*err` when the embedded binding
 * refuses it. */
static int set(SpecChangeWriter *w, const char *path, const char *field,
               const char *value, SpecChangeRefusal *err) {
  if (is_headline(field)) {
    spec_document_set_headline(w->document, path, value);
  } else if (field == NULL) {
    SpecEmbeddedError e;
    spec_embedded_error_init(&e);
    int ok = spec_document_try_set_content(w->document, path, value, &e);
    if (!ok)
      fail_embedded(err, &e);
    spec_embedded_error_free(&e);
    return ok;
  } else {
    spec_document_set_form_field(w->document, path, field, value);
  }
  return 1;
}

char *spec_change_writer_section_of(const char *path, const char *field) {
  return is_headline(field) ? som_strdup(path) : spec_change_section_of(path);
}

static void record_of(SpecChangeWriter *w, const char *path,
                      const char *field) {
  char *section = spec_change_writer_section_of(path, field);
  spec_change_writer_record_change(w, section);
  free(section);
}

/* change_mark_text for the writer: refused when it touches a proposal. */
static int mark(SpecChangeWriter *w, const char *path, const char *field,
                const char *current, const char *text,
                SpecChangeMarkedText *out, SpecChangeRefusal *err) {
  *out = spec_change_mark_text(current, text, &w->change_items, w->author,
                               w->changed_at, is_markdown(w, path, field));
  if (out->refused_mark != NULL) {
    refuse(err, SPEC_CHANGE_REFUSAL_REVIEW_MARK_IN_THE_WAY,
           fmt("the change at %s%s%s touches the proposal %s; decide it "
               "first, or change the text beside it",
               path, field != NULL ? " / " : "", field != NULL ? field : "",
               out->refused_mark),
           path, field);
    spec_change_marked_text_free(out);
    return 0;
  }
  return 1;
}

static SpecChangeMarkedText marked(const char *text, int exact, int changed) {
  SpecChangeMarkedText t = {som_strdup(text), exact, changed, NULL};
  return t;
}

int spec_change_writer_set_value(SpecChangeWriter *w, const char *path,
                                 const char *field, const char *text,
                                 SpecChangeMarkedText *out,
                                 SpecChangeRefusal *err) {
  memset(out, 0, sizeof(*out));
  char *current = som_strdup(get(w, path, field));
  if (is_new(w, path)) {
    if (!set(w, path, field, text, err)) {
      free(current);
      return 0;
    }
    *out = marked(get(w, path, field), 1, strcmp(current, text) != 0);
    free(current);
    return 1;
  }
  if (is_embedded(w, path, field) && text[0] != '\0') {
    SpecEmbeddedParse parsed;
    spec_embedded_parse_yaml(text, &parsed);
    if (parsed.errors_len == 0) {
      int ok = spec_change_writer_set_embedded(w, path, parsed.value, err);
      spec_embedded_parse_free(&parsed);
      if (!ok) {
        free(current);
        return 0;
      }
      const char *now = get(w, path, field);
      *out = marked(now, 1, strcmp(now, current) != 0);
      free(current);
      return 1;
    }
    spec_embedded_parse_free(&parsed);
  }
  if (!mark(w, path, field, current, text, out, err)) {
    free(current);
    return 0;
  }
  free(current);
  if (out->changed) {
    if (!set(w, path, field, out->text, err)) {
      spec_change_marked_text_free(out);
      return 0;
    }
    record_of(w, path, field);
  }
  return 1;
}

int spec_change_writer_mark_against(SpecChangeWriter *w, const char *path,
                                    const char *field, const char *earlier,
                                    SpecChangeMarkedText *out,
                                    SpecChangeRefusal *err) {
  memset(out, 0, sizeof(*out));
  char *current = som_strdup(get(w, path, field));
  char *clean = spec_release_clean_text(current);
  SpecChangeMarkedText r;
  if (!mark(w, path, field, earlier, clean, &r, err)) {
    free(clean);
    free(current);
    return 0;
  }
  /* No change: the value is its clean text — the earlier text itself, or,
   * for a Markdown value that only differs from it in form, the text as
   * written. */
  const char *text = r.changed ? r.text : clean;
  int changed = strcmp(text, current) != 0;
  if (changed) {
    if (!set(w, path, field, text, err)) {
      spec_change_marked_text_free(&r);
      free(clean);
      free(current);
      return 0;
    }
    record_of(w, path, field);
  }
  *out = marked(text, r.exact, changed);
  spec_change_marked_text_free(&r);
  free(clean);
  free(current);
  return 1;
}

/* ---- embedded members ------------------------------------------------------- */

static const SomJson *obj_field(const SomJson *o, const char *key, int *has) {
  *has = 0;
  if (o == NULL || o->type != SOM_JSON_OBJECT)
    return NULL;
  for (size_t i = 0; i < o->as.object.len; i++) {
    if (strcmp(o->as.object.members[i].key, key) == 0) {
      *has = 1;
      return o->as.object.members[i].value;
    }
  }
  return NULL;
}

static SomJson *copy_value(const SomJson *v) {
  return v == NULL ? som_json_new_null() : som_json_clone(v);
}

/* The merge of `neu` over `old` (owned); NULL with `*err` when a prose string
 * refused to mark. */
static SomJson *merge_embedded(SpecChangeWriter *w, const char *path,
                               const SomJson *old, const SomJson *neu,
                               const SpecSchemaView *view,
                               const char *item_key, SpecChangeRefusal *err) {
  if (neu != NULL && neu->type == SOM_JSON_STR) {
    int old_string = old == NULL || old->type == SOM_JSON_NULL ||
                     old->type == SOM_JSON_STR;
    if (view != NULL && spec_schema_view_is_prose(view) && old_string) {
      const char *o = old != NULL && old->type == SOM_JSON_STR ? old->as.str
                                                               : "";
      SpecChangeMarkedText r;
      if (!mark(w, path, NULL, o, neu->as.str, &r, err))
        return NULL;
      SomJson *out = som_json_new_str(r.text);
      spec_change_marked_text_free(&r);
      return out;
    }
    return copy_value(neu);
  }
  if (neu != NULL && neu->type == SOM_JSON_OBJECT) {
    if (old == NULL || old->type != SOM_JSON_OBJECT)
      return copy_value(neu);
    SomJson *out = som_json_new_object();
    for (size_t i = 0; i < neu->as.object.len; i++) {
      const char *key = neu->as.object.members[i].key;
      int has;
      const SomJson *o = obj_field(old, key, &has);
      SpecSchemaView *child = spec_schema_view_child(view, key);
      SomJson *m = merge_embedded(w, path, o, neu->as.object.members[i].value,
                                  child, "", err);
      spec_schema_view_free(child);
      if (m == NULL) {
        som_json_free(out);
        return NULL;
      }
      som_json_object_put(out, key, m);
    }
    return out;
  }
  if (neu != NULL && neu->type == SOM_JSON_ARRAY) {
    if (old == NULL || old->type != SOM_JSON_ARRAY)
      return copy_value(neu);
    SpecSchemaView *items = spec_schema_view_items(view);
    SomJson *out = som_json_new_array();
    for (size_t i = 0; i < neu->as.array.len; i++) {
      const SomJson *item = neu->as.array.items[i];
      const SomJson *match = NULL;
      int has_key = 0;
      const SomJson *key =
          item_key[0] == '\0' ? NULL : obj_field(item, item_key, &has_key);
      if (has_key) {
        char *ks = spec_embedded_key_string(key);
        for (size_t x = 0; x < old->as.array.len && match == NULL; x++) {
          const SomJson *o = old->as.array.items[x];
          int has;
          const SomJson *xk = obj_field(o, item_key, &has);
          if (o == NULL || o->type != SOM_JSON_OBJECT)
            continue;
          char *xs = spec_embedded_key_string(has ? xk : NULL);
          if (strcmp(xs, ks) == 0)
            match = o;
          free(xs);
        }
        free(ks);
      } else if (item_key[0] == '\0' && i < old->as.array.len) {
        match = old->as.array.items[i];
      }
      SomJson *m = match == NULL
                       ? copy_value(item)
                       : merge_embedded(w, path, match, item, items, "", err);
      if (m == NULL) {
        spec_schema_view_free(items);
        som_json_free(out);
        return NULL;
      }
      som_json_array_push(out, m);
    }
    spec_schema_view_free(items);
    return out;
  }
  return copy_value(neu);
}

int spec_change_writer_set_embedded(SpecChangeWriter *w, const char *path,
                                    const SomJson *value,
                                    SpecChangeRefusal *err) {
  if (w->model == NULL) {
    fail(err, fmt("the change writer needs the model for %s", path));
    return 0;
  }
  SpecEmbeddedContent def;
  int has_def = spec_embedded_content_at(w->model, path, &def);
  char *current = som_strdup(get(w, path, NULL));
  SpecEmbeddedError e;
  spec_embedded_error_init(&e);
  int ok;
  if (is_new(w, path) || !has_def) {
    ok = spec_set_embedded(w->document, path, value, w->model, w->schemas, &e);
    if (!ok)
      fail_embedded(err, &e);
  } else {
    SpecEmbeddedParse parsed;
    memset(&parsed, 0, sizeof parsed);
    int has_old = 0;
    if (current[0] != '\0' && !spec_is_embedded_rendition_text(current)) {
      spec_embedded_parse_yaml(current, &parsed);
      has_old = parsed.errors_len == 0;
    }
    SpecSchemaView *view = spec_embedded_schema_view(&def, writer_schemas(w));
    SomJson *merged = NULL;
    ok = 1;
    if (has_old && parsed.value != NULL &&
        parsed.value->type != SOM_JSON_NULL) {
      merged = merge_embedded(w, path, parsed.value, value, view,
                              def.item_key != NULL ? def.item_key : "", err);
      ok = merged != NULL;
    }
    spec_schema_view_free(view);
    if (ok) {
      ok = spec_set_embedded(w->document, path,
                             merged != NULL ? merged : value, w->model,
                             w->schemas, &e);
      if (!ok)
        fail_embedded(err, &e);
    }
    som_json_free(merged);
    spec_embedded_parse_free(&parsed);
    if (ok) {
      const char *now = get(w, path, NULL);
      if (strcmp(now, current) != 0) {
        char *section = spec_change_section_of(path);
        spec_change_writer_record_change(w, section);
        free(section);
      }
    }
  }
  spec_embedded_error_free(&e);
  free(current);
  if (has_def)
    spec_embedded_content_free(&def);
  return ok;
}

/* ---- structure -------------------------------------------------------------- */

char *spec_change_writer_add_list_item(SpecChangeWriter *w,
                                       const char *list_path,
                                       const char *section_id,
                                       SpecChangeRefusal *err) {
  char *item;
  if (section_id != NULL) {
    SpecSectionIdError e;
    spec_section_id_error_init(&e);
    item = spec_document_add_list_item_with_section_id(w->document, list_path,
                                                       section_id, &e);
    if (item == NULL)
      fail(err, fmt("SpecSectionIdCollision: section id \"%s\" is already "
                    "used in list \"%s\"; section ids within a list must be "
                    "unique.",
                    section_id, list_path));
    spec_section_id_error_free(&e);
    if (item == NULL)
      return NULL;
  } else {
    item = spec_document_add_list_item(w->document, list_path);
  }
  som_strlist_push_copy(&w->added, item);
  spec_change_writer_record_change(w, item);
  return item;
}

int spec_change_writer_remove_list_item(SpecChangeWriter *w,
                                        const char *item_path) {
  char *list = list_of(item_path);
  if (!spec_document_remove_list_item(w->document, item_path)) {
    free(list);
    return 0;
  }
  size_t k = 0;
  for (size_t i = 0; i < w->added.len; i++) {
    if (is_under(w->added.items[i], item_path))
      free(w->added.items[i]);
    else
      w->added.items[k++] = w->added.items[i];
  }
  w->added.len = k;
  if (list != NULL && !is_new(w, list))
    spec_change_writer_record_change(w, list);
  free(list);
  return 1;
}

int spec_change_writer_move_list_item(SpecChangeWriter *w,
                                      const SpecModel *model,
                                      const char *item_path,
                                      long long to_index, const char *to_list,
                                      SpecListItemMove *out,
                                      SpecChangeRefusal *err) {
  SpecListMoveError e;
  spec_list_move_error_init(&e);
  if (!spec_document_move_list_item(w->document, model, item_path, to_index,
                                    to_list, out, &e)) {
    fail(err, som_strdup(e.message != NULL ? e.message : "the move failed"));
    spec_list_move_error_free(&e);
    return 0;
  }
  spec_list_move_error_free(&e);
  SomStrList before = w->added;
  som_strlist_init(&w->added);
  for (size_t i = 0; i < before.len; i++) {
    char *r = renamed_path(&out->renamed_from, &out->renamed_to,
                           before.items[i]);
    if (som_strlist_contains(&w->added, r))
      free(r);
    else
      som_strlist_push(&w->added, r);
  }
  som_strlist_free(&before);
  if (!is_new(w, out->path))
    spec_change_writer_record_change(w, out->path);
  return 1;
}

int spec_change_writer_set_item_section_id(SpecChangeWriter *w,
                                           const char *item_path,
                                           const char *section_id,
                                           SpecChangeRefusal *err) {
  const char *held = spec_document_item_section_id(w->document, item_path);
  char *before = held != NULL ? som_strdup(held) : NULL;
  SpecSectionIdError e;
  spec_section_id_error_init(&e);
  if (!spec_document_set_item_section_id(w->document, item_path, section_id,
                                         &e)) {
    fail(err, fmt("the section id %s was not set at %s", section_id,
                  item_path));
    spec_section_id_error_free(&e);
    free(before);
    return 0;
  }
  spec_section_id_error_free(&e);
  if ((before == NULL || strcmp(before, section_id) != 0) &&
      !is_new(w, item_path))
    spec_change_writer_record_change(w, item_path);
  free(before);
  return 1;
}

static int do_clear_section(SpecChangeWriter *w, const char *path,
                            SpecChangeRefusal *err) {
  SpecDocument *d = w->document;
  SomStrList all, lists;
  som_strlist_init(&lists);
  spec_document_list_paths(d, &all);
  for (size_t i = 0; i < all.len; i++) {
    if (is_under(all.items[i], path))
      som_strlist_push_copy(&lists, all.items[i]);
  }
  som_strlist_free(&all);
  /* shorter paths first, stable */
  for (size_t i = 1; i < lists.len; i++) {
    char *x = lists.items[i];
    size_t j = i;
    while (j > 0 && strlen(lists.items[j - 1]) > strlen(x)) {
      lists.items[j] = lists.items[j - 1];
      j--;
    }
    lists.items[j] = x;
  }
  for (size_t l = 0; l < lists.len; l++) {
    const SomStrList *items = spec_document_list_items(d, lists.items[l]);
    SomStrList copy;
    if (items != NULL)
      som_strlist_copy(&copy, items);
    else
      som_strlist_init(&copy);
    for (size_t i = 0; i < copy.len; i++)
      spec_change_writer_remove_list_item(w, copy.items[i]);
    som_strlist_free(&copy);
  }
  som_strlist_free(&lists);
  int ok = 1;
  SomStrList paths;
  spec_document_content_paths(d, &paths);
  sort_unique(&paths);
  for (size_t i = 0; i < paths.len && ok; i++) {
    if (!is_under(paths.items[i], path))
      continue;
    SpecChangeMarkedText t;
    ok = spec_change_writer_set_value(w, paths.items[i], NULL, "", &t, err);
    if (ok)
      spec_change_marked_text_free(&t);
  }
  som_strlist_free(&paths);
  spec_document_form_paths(d, &paths);
  sort_unique(&paths);
  for (size_t i = 0; i < paths.len && ok; i++) {
    if (!is_under(paths.items[i], path))
      continue;
    SomStrList fields;
    spec_document_form_field_names(d, paths.items[i], &fields);
    sort_unique(&fields);
    for (size_t f = 0; f < fields.len && ok; f++) {
      SpecChangeMarkedText t;
      ok = spec_change_writer_set_value(w, paths.items[i], fields.items[f], "",
                                        &t, err);
      if (ok)
        spec_change_marked_text_free(&t);
    }
    som_strlist_free(&fields);
  }
  som_strlist_free(&paths);
  spec_document_headline_paths(d, &paths);
  sort_unique(&paths);
  for (size_t i = 0; i < paths.len && ok; i++) {
    if (!is_under(paths.items[i], path))
      continue;
    SpecChangeMarkedText t;
    ok = spec_change_writer_set_value(w, paths.items[i], SPEC_HEADLINE_FIELD,
                                      "", &t, err);
    if (ok)
      spec_change_marked_text_free(&t);
  }
  som_strlist_free(&paths);
  if (!ok)
    return 0;
  spec_document_code_spec_paths(d, &paths);
  sort_unique(&paths);
  for (size_t i = 0; i < paths.len; i++) {
    if (!is_under(paths.items[i], path))
      continue;
    spec_document_set_code_spec(d, paths.items[i], "");
    if (!is_new(w, paths.items[i]))
      spec_change_writer_record_change(w, paths.items[i]);
  }
  som_strlist_free(&paths);
  spec_document_units_paths(d, &paths);
  sort_unique(&paths);
  for (size_t i = 0; i < paths.len; i++) {
    if (!is_under(paths.items[i], path))
      continue;
    spec_document_set_units(d, paths.items[i], "");
    if (!is_new(w, paths.items[i]))
      spec_change_writer_record_change(w, paths.items[i]);
  }
  som_strlist_free(&paths);
  return 1;
}

/* Puts the document back to `before` (unbound load, binding kept). */
static void restore(SpecChangeWriter *w, const DocumentJson *before) {
  SpecEmbeddedBinding *binding = spec_document_embedded_binding(w->document);
  spec_embedded_binding_retain(binding);
  spec_document_set_embedded_binding(w->document, NULL);
  spec_document_load_json(w->document, before);
  spec_document_set_embedded_binding(w->document, binding);
  spec_embedded_binding_release(binding);
}

int spec_change_writer_clear_section(SpecChangeWriter *w, const char *path,
                                     SpecChangeRefusal *err) {
  DocumentJson before;
  document_json_init(&before);
  spec_document_to_json(w->document, &before);
  SomStrList was;
  som_strlist_copy(&was, &w->added);
  int ok = do_clear_section(w, path, err);
  if (!ok) {
    restore(w, &before);
    som_strlist_free(&w->added);
    w->added = was;
  } else {
    som_strlist_free(&was);
  }
  document_json_free(&before);
  return ok;
}

/* ---- whole documents ----------------------------------------------------------- */

static int is_new_here(const char *p, int fresh, const SomStrList *added) {
  if (fresh)
    return 1;
  for (size_t i = 0; i < added->len; i++) {
    if (is_under(p, added->items[i]))
      return 1;
  }
  return 0;
}

/* Whether every item an old path lies under survives. */
static int live_old(const char *old, const SpecDocument *view,
                    const SomStrList *kept) {
  size_t n = strlen(old);
  for (size_t at = 0; at <= n; at++) {
    if (old[at] != '/' && old[at] != '\0')
      continue;
    char *prefix = som_strdup_n(old, at);
    char *list = list_of(prefix);
    if (list != NULL) {
      const SomStrList *items = spec_document_list_items(view, list);
      int dead = items != NULL && som_strlist_contains(items, prefix) &&
                 !som_strlist_contains(kept, prefix);
      free(list);
      if (dead) {
        free(prefix);
        return 0;
      }
    }
    free(prefix);
  }
  return 1;
}

static const char *nz(const char *s) { return s == NULL ? "" : s; }

static int adopt_value(SpecChangeWriter *w, const char *p, const char *field,
                       const char *a, const char *v, const char *o,
                       int new_here, SomStrList *changed_sections,
                       SpecChangeRefusal *err) {
  if (new_here)
    return 1;
  if (strcmp(a, v) == 0)
    return set(w, p, field, o, err);
  if (field == NULL && is_embedded(w, p, field) && a[0] != '\0') {
    SpecEmbeddedParse old_parsed, new_parsed;
    int has_old = o[0] != '\0';
    memset(&old_parsed, 0, sizeof old_parsed);
    if (has_old)
      spec_embedded_parse_yaml(o, &old_parsed);
    spec_embedded_parse_yaml(a, &new_parsed);
    if (new_parsed.errors_len == 0 &&
        (!has_old || old_parsed.errors_len == 0)) {
      SpecEmbeddedContent def;
      int has_def = spec_embedded_content_at(w->model, p, &def);
      SpecSchemaView *schema =
          spec_embedded_schema_view(has_def ? &def : NULL, writer_schemas(w));
      SomJson *merged =
          !has_old ? som_json_clone(new_parsed.value)
                   : merge_embedded(w, p, old_parsed.value, new_parsed.value,
                                    schema,
                                    has_def && def.item_key != NULL
                                        ? def.item_key
                                        : "",
                                    err);
      int ok = merged != NULL;
      if (ok) {
        char *text = spec_write_embedded_yaml(merged, schema);
        ok = set(w, p, NULL, text != NULL ? text : "", err);
        free(text);
        if (ok)
          som_strlist_push(changed_sections, spec_change_section_of(p));
      }
      som_json_free(merged);
      spec_schema_view_free(schema);
      if (has_def)
        spec_embedded_content_free(&def);
      spec_embedded_parse_free(&new_parsed);
      spec_embedded_parse_free(&old_parsed);
      return ok;
    }
    spec_embedded_parse_free(&new_parsed);
    spec_embedded_parse_free(&old_parsed);
  }
  SpecChangeMarkedText r;
  if (!mark(w, p, field, o, a, &r, err))
    return 0;
  int ok = set(w, p, field, r.text, err);
  if (ok && r.changed)
    som_strlist_push(changed_sections, spec_change_writer_section_of(p, field));
  spec_change_marked_text_free(&r);
  return ok;
}

static int by_depth(const void *x, const void *y) {
  const char *a = *(const char *const *)x, *b = *(const char *const *)y;
  size_t sa = slashes(a), sb = slashes(b);
  if (sa != sb)
    return sa < sb ? -1 : 1;
  return strcmp(a, b);
}

static void sorted_paths(void (*lister)(const SpecDocument *, SomStrList *),
                         const SpecDocument *d, SomStrList *out) {
  lister(d, out);
  sort_unique(out);
}

int spec_change_writer_adopt(SpecChangeWriter *w, const SpecDocument *after,
                             const SpecDocument *view,
                             const SomStrList *renamed_from,
                             const SomStrList *renamed_to,
                             SpecChangeRefusal *err) {
  SpecDocument original;
  copy_of(&original, w->document);
  SomStrList inv_from, inv_to, fwd_from, fwd_to;
  som_strlist_init(&inv_from);
  som_strlist_init(&inv_to);
  som_strlist_init(&fwd_from);
  som_strlist_init(&fwd_to);
  for (size_t i = 0; renamed_from != NULL && i < renamed_from->len; i++) {
    put_pair(&inv_from, &inv_to, renamed_to->items[i], renamed_from->items[i]);
    put_pair(&fwd_from, &fwd_to, renamed_from->items[i], renamed_to->items[i]);
  }
  const int fresh = spec_document_is_empty(view);

  SomStrList kept, added_items, renamed_ids, lists;
  som_strlist_init(&kept);
  som_strlist_init(&added_items);
  som_strlist_init(&renamed_ids);
  spec_document_list_paths(after, &lists);
  qsort(lists.items, lists.len, sizeof(char *), by_depth);
  for (size_t l = 0; l < lists.len; l++) {
    const char *list = lists.items[l];
    char *old_list = renamed_path(&inv_from, &inv_to, list);
    const SomStrList *old_items_p = spec_document_list_items(view, old_list);
    free(old_list);
    SomStrList old_items;
    if (old_items_p != NULL)
      som_strlist_copy(&old_items, old_items_p);
    else
      som_strlist_init(&old_items);
    const SomStrList *items_p = spec_document_list_items(after, list);
    SomStrList items;
    if (items_p != NULL)
      som_strlist_copy(&items, items_p);
    else
      som_strlist_init(&items);
    /* match[i]: the old item of items[i], NULL when none */
    char **match = calloc(items.len + 1, sizeof(char *));
    SomStrList claimed;
    som_strlist_init(&claimed);
    for (size_t i = 0; i < items.len; i++) {
      const char *id = spec_document_item_section_id(after, items.items[i]);
      if (id == NULL)
        continue;
      /* the first old item of that id */
      const char *hit = NULL;
      for (size_t o = 0; o < old_items.len && hit == NULL; o++) {
        const char *oid = spec_document_item_section_id(view, old_items.items[o]);
        if (oid != NULL && strcmp(oid, id) == 0)
          hit = old_items.items[o];
      }
      if (hit != NULL && !som_strlist_contains(&claimed, hit)) {
        som_strlist_push_copy(&claimed, hit);
        match[i] = som_strdup(hit);
      }
    }
    for (size_t i = 0; i < items.len; i++) {
      if (match[i] != NULL)
        continue;
      char *o = renamed_path(&inv_from, &inv_to, items.items[i]);
      if (som_strlist_contains(&old_items, o) &&
          !som_strlist_contains(&claimed, o)) {
        som_strlist_push_copy(&claimed, o);
        match[i] = o;
      } else {
        free(o);
      }
    }
    for (size_t i = 0; i < items.len; i++) {
      const char *item = items.items[i];
      if (match[i] == NULL) {
        som_strlist_push_copy(&added_items, item);
        continue;
      }
      const char *o = match[i];
      som_strlist_push_copy(&kept, o);
      char *r = renamed_path(&inv_from, &inv_to, item);
      if (strcmp(o, r) != 0) {
        put_pair(&inv_from, &inv_to, item, o);
        put_pair(&fwd_from, &fwd_to, o, item);
      }
      free(r);
      const char *a = spec_document_item_section_id(after, item);
      const char *b = spec_document_item_section_id(view, o);
      if ((a == NULL) != (b == NULL) ||
          (a != NULL && b != NULL && strcmp(a, b) != 0))
        som_strlist_push_copy(&renamed_ids, item);
    }
    for (size_t i = 0; i < items.len; i++)
      free(match[i]);
    free(match);
    som_strlist_free(&claimed);
    som_strlist_free(&items);
    som_strlist_free(&old_items);
  }
  som_strlist_free(&lists);

  SpecEmbeddedBinding *binding = spec_document_embedded_binding(w->document);
  spec_embedded_binding_retain(binding);
  spec_document_set_embedded_binding(w->document, NULL);
  {
    DocumentJson j;
    document_json_init(&j);
    spec_document_to_json(after, &j);
    spec_document_load_json(w->document, &j);
    document_json_free(&j);
  }
  SomStrList changed;
  som_strlist_init(&changed);
  int ok = 1;
  SomStrList paths;
  sorted_paths(spec_document_content_paths, after, &paths);
  for (size_t i = 0; i < paths.len && ok; i++) {
    const char *p = paths.items[i];
    char *old = renamed_path(&inv_from, &inv_to, p);
    ok = adopt_value(w, p, NULL, nz(spec_document_content(after, p)),
                     nz(spec_document_content(view, old)),
                     nz(spec_document_content(&original, old)),
                     is_new_here(p, fresh, &added_items), &changed, err);
    free(old);
  }
  som_strlist_free(&paths);
  sorted_paths(spec_document_form_paths, after, &paths);
  for (size_t i = 0; i < paths.len && ok; i++) {
    const char *p = paths.items[i];
    char *old = renamed_path(&inv_from, &inv_to, p);
    SomStrList fields;
    spec_document_form_field_names(after, p, &fields);
    sort_unique(&fields);
    for (size_t f = 0; f < fields.len && ok; f++) {
      const char *fd = fields.items[f];
      ok = adopt_value(w, p, fd, nz(spec_document_form_field(after, p, fd)),
                       nz(spec_document_form_field(view, old, fd)),
                       nz(spec_document_form_field(&original, old, fd)),
                       is_new_here(p, fresh, &added_items), &changed, err);
    }
    som_strlist_free(&fields);
    free(old);
  }
  som_strlist_free(&paths);
  sorted_paths(spec_document_headline_paths, after, &paths);
  for (size_t i = 0; i < paths.len && ok; i++) {
    const char *p = paths.items[i];
    char *old = renamed_path(&inv_from, &inv_to, p);
    ok = adopt_value(w, p, SPEC_HEADLINE_FIELD,
                     nz(spec_document_headline(after, p)),
                     nz(spec_document_headline(view, old)),
                     nz(spec_document_headline(&original, old)),
                     is_new_here(p, fresh, &added_items), &changed, err);
    free(old);
  }
  som_strlist_free(&paths);
  sorted_paths(spec_document_content_paths, view, &paths);
  for (size_t i = 0; i < paths.len && ok; i++) {
    const char *old = paths.items[i];
    char *p = renamed_path(&fwd_from, &fwd_to, old);
    if (live_old(old, view, &kept) && spec_document_content(after, p) == NULL)
      ok = adopt_value(w, p, NULL, "", nz(spec_document_content(view, old)),
                       nz(spec_document_content(&original, old)),
                       is_new_here(p, fresh, &added_items), &changed, err);
    free(p);
  }
  som_strlist_free(&paths);
  sorted_paths(spec_document_form_paths, view, &paths);
  for (size_t i = 0; i < paths.len && ok; i++) {
    const char *old = paths.items[i];
    char *p = renamed_path(&fwd_from, &fwd_to, old);
    if (live_old(old, view, &kept)) {
      SomStrList fields;
      spec_document_form_field_names(view, old, &fields);
      sort_unique(&fields);
      for (size_t f = 0; f < fields.len && ok; f++) {
        const char *fd = fields.items[f];
        if (spec_document_form_field(after, p, fd) != NULL)
          continue;
        ok = adopt_value(w, p, fd, "", nz(spec_document_form_field(view, old, fd)),
                         nz(spec_document_form_field(&original, old, fd)),
                         is_new_here(p, fresh, &added_items), &changed, err);
      }
      som_strlist_free(&fields);
    }
    free(p);
  }
  som_strlist_free(&paths);
  sorted_paths(spec_document_headline_paths, view, &paths);
  for (size_t i = 0; i < paths.len && ok; i++) {
    const char *old = paths.items[i];
    char *p = renamed_path(&fwd_from, &fwd_to, old);
    if (live_old(old, view, &kept) && spec_document_headline(after, p) == NULL)
      ok = adopt_value(w, p, SPEC_HEADLINE_FIELD, "",
                       nz(spec_document_headline(view, old)),
                       nz(spec_document_headline(&original, old)),
                       is_new_here(p, fresh, &added_items), &changed, err);
    free(p);
  }
  som_strlist_free(&paths);
  if (!ok) {
    DocumentJson j;
    document_json_init(&j);
    spec_document_to_json(&original, &j);
    spec_document_load_json(w->document, &j);
    document_json_free(&j);
  }
  spec_document_set_embedded_binding(w->document, binding);
  spec_embedded_binding_release(binding);
  if (ok && fresh) {
    SomStrList roots, all;
    som_strlist_init(&roots);
    void (*listers[])(const SpecDocument *, SomStrList *) = {
        spec_document_content_paths, spec_document_form_paths,
        spec_document_list_paths, spec_document_headline_paths};
    for (size_t k = 0; k < 4; k++) {
      listers[k](after, &all);
      for (size_t i = 0; i < all.len; i++) {
        const char *slash = strchr(all.items[i], '/');
        char *root = slash == NULL
                         ? som_strdup(all.items[i])
                         : som_strdup_n(all.items[i],
                                        (size_t)(slash - all.items[i]));
        if (som_strlist_contains(&roots, root))
          free(root);
        else
          som_strlist_push(&roots, root);
      }
      som_strlist_free(&all);
    }
    sort_unique(&roots);
    for (size_t i = 0; i < roots.len; i++)
      spec_change_writer_record_change(w, roots.items[i]);
    som_strlist_free(&roots);
  } else if (ok) {
    for (size_t i = 0; i < changed.len; i++)
      spec_change_writer_record_change(w, changed.items[i]);
    for (size_t i = 0; i < added_items.len; i++) {
      char *list = list_of(added_items.items[i]);
      int skip = list != NULL && is_new_here(list, fresh, &added_items);
      free(list);
      if (!skip)
        spec_change_writer_record_change(w, added_items.items[i]);
    }
    SomStrList vlists;
    sorted_paths(spec_document_list_paths, view, &vlists);
    for (size_t l = 0; l < vlists.len; l++) {
      if (!live_old(vlists.items[l], view, &kept))
        continue;
      const SomStrList *its = spec_document_list_items(view, vlists.items[l]);
      int removed = 0;
      for (size_t i = 0; its != NULL && i < its->len && !removed; i++)
        removed = !som_strlist_contains(&kept, its->items[i]);
      if (removed) {
        char *p = renamed_path(&fwd_from, &fwd_to, vlists.items[l]);
        spec_change_writer_record_change(w, p);
        free(p);
      }
    }
    som_strlist_free(&vlists);
    for (size_t i = 0; i < renamed_ids.len; i++)
      spec_change_writer_record_change(w, renamed_ids.items[i]);
    SomStrList places, more;
    spec_document_code_spec_paths(after, &places);
    spec_document_units_paths(after, &more);
    for (size_t i = 0; i < more.len; i++)
      som_strlist_push_copy(&places, more.items[i]);
    som_strlist_free(&more);
    spec_document_code_spec_paths(view, &more);
    for (size_t i = 0; i < more.len; i++) {
      if (live_old(more.items[i], view, &kept))
        som_strlist_push(&places,
                         renamed_path(&fwd_from, &fwd_to, more.items[i]));
    }
    som_strlist_free(&more);
    spec_document_units_paths(view, &more);
    for (size_t i = 0; i < more.len; i++) {
      if (live_old(more.items[i], view, &kept))
        som_strlist_push(&places,
                         renamed_path(&fwd_from, &fwd_to, more.items[i]));
    }
    som_strlist_free(&more);
    sort_unique(&places);
    for (size_t i = 0; i < places.len; i++) {
      const char *p = places.items[i];
      if (is_new_here(p, fresh, &added_items))
        continue;
      char *old = renamed_path(&inv_from, &inv_to, p);
      const char *ac = spec_document_code_spec(after, p);
      const char *vc = spec_document_code_spec(view, old);
      const char *au = spec_document_units(after, p);
      const char *vu = spec_document_units(view, old);
      if (strcmp(nz(ac), nz(vc)) != 0 || (ac == NULL) != (vc == NULL) ||
          strcmp(nz(au), nz(vu)) != 0 || (au == NULL) != (vu == NULL))
        spec_change_writer_record_change(w, p);
      free(old);
    }
    som_strlist_free(&places);
  }
  som_strlist_free(&changed);
  som_strlist_free(&renamed_ids);
  som_strlist_free(&added_items);
  som_strlist_free(&kept);
  som_strlist_free(&inv_from);
  som_strlist_free(&inv_to);
  som_strlist_free(&fwd_from);
  som_strlist_free(&fwd_to);
  spec_document_free(&original);
  return ok;
}

/* ---- the rename of a release in work ---------------------------------------- */

int spec_rename_id_in_release(SpecDocumentSet *set, const char *from,
                              const char *to, const SpecChangeContext *context,
                              SpecRenameChanges *out, SpecRenameError *err) {
  if (context == NULL)
    return spec_rename_id(set, from, to, out, err);
  memset(out, 0, sizeof(*out));
  SomStrList names;
  spec_document_set_names(set, &names);
  SpecDocument **befores = calloc(names.len + 1, sizeof(SpecDocument *));
  SpecNamedDocument *copies = calloc(names.len + 1, sizeof(SpecNamedDocument));
  for (size_t i = 0; i < names.len; i++) {
    befores[i] =
        spec_release_view(spec_document_set_get(set, names.items[i]),
                          set->model, NULL);
    copies[i].name = names.items[i];
    copies[i].document = befores[i];
  }
  SpecDocumentSet views;
  SpecDocumentSetError se;
  spec_document_set_error_init(&se);
  int ok = spec_document_set_new(set->model, copies, names.len, &views, &se);
  spec_document_set_error_free(&se);
  if (ok)
    ok = spec_rename_id(&views, from, to, out, err);
  if (ok) {
    SomStrList touched;
    som_strlist_init(&touched);
    for (size_t i = 0; i < out->len; i++) {
      if (!som_strlist_contains(&touched, out->items[i].document))
        som_strlist_push_copy(&touched, out->items[i].document);
    }
    for (size_t t = 0; t < touched.len; t++) {
      size_t k = 0;
      while (k < names.len && strcmp(names.items[k], touched.items[t]) != 0)
        k++;
      SpecChangeWriter *w =
          spec_change_writer_new(spec_document_set_get_mut(set, touched.items[t]),
                                 context, set->model, NULL, NULL, NULL, NULL);
      if (w != NULL) {
        spec_change_writer_adopt(w, spec_document_set_get(&views, touched.items[t]),
                                 befores[k], NULL, NULL, NULL);
        spec_change_writer_free(w);
      }
    }
    som_strlist_free(&touched);
    spec_document_set_free(&views);
  }
  for (size_t i = 0; i < names.len; i++) {
    spec_document_free(befores[i]);
    free(befores[i]);
  }
  free(befores);
  free(copies);
  som_strlist_free(&names);
  return ok;
}
