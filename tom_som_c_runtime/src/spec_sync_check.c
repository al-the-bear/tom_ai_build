/* spec_sync_check — the cross-product check over shared sections. A port of
 * the Dart reference `release/spec_sync_check.dart`; see
 * include/spec_sync_check.h. */
#include "spec_sync_check.h"

#include <ctype.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "spec_paths.h"
#include "spec_reflection.h"
#include "spec_section_id.h"
#include "spec_version_compare.h"

static const char *const VERDICT_NAMES[] = {
    "equal",    "changedHere",   "changedThere",      "conflict",
    "oneSided", "notComparable", "partnerUnavailable"};

const char *spec_sync_verdict_name(SpecSyncVerdict v) {
  return VERDICT_NAMES[v];
}

int spec_sync_verdict_is_clean(SpecSyncVerdict v) {
  return v == SPEC_SYNC_EQUAL || v == SPEC_SYNC_NOT_COMPARABLE;
}

static char *fmt(const char *format, ...) __attribute__((format(printf, 1, 2)));

static char *fmt(const char *format, ...) {
  va_list ap;
  va_start(ap, format);
  int n = vsnprintf(NULL, 0, format, ap);
  va_end(ap);
  char *s = malloc((size_t)n + 1);
  va_start(ap, format);
  vsnprintf(s, (size_t)n + 1, format, ap);
  va_end(ap);
  return s;
}

static char *dup_opt(const char *s) { return s != NULL ? som_strdup(s) : NULL; }

static int eq(const char *a, const char *b) {
  if (a == NULL || b == NULL)
    return a == b;
  return strcmp(a, b) == 0;
}

static char *trim_n(const char *s) {
  if (s == NULL)
    return som_strdup("");
  while (*s != '\0' && isspace((unsigned char)*s))
    s++;
  size_t n = strlen(s);
  while (n > 0 && isspace((unsigned char)s[n - 1]))
    n--;
  return som_strdup_n(s, n);
}

static int starts_with(const char *s, const char *prefix) {
  return strncmp(s, prefix, strlen(prefix)) == 0;
}

/* `p` starts with `<path>/`. */
static int below(const char *p, const char *path) {
  size_t n = strlen(path);
  return strncmp(p, path, n) == 0 && p[n] == '/';
}

/* `^<path>-[0-9]+(/|$)` */
static int item_of(const char *p, const char *path) {
  size_t n = strlen(path);
  if (strncmp(p, path, n) != 0 || p[n] != '-')
    return 0;
  const char *q = p + n + 1;
  if (*q < '0' || *q > '9')
    return 0;
  while (*q >= '0' && *q <= '9')
    q++;
  return *q == '\0' || *q == '/';
}

static int under(const char *p, const char *path) {
  return strcmp(p, path) == 0 || below(p, path) || item_of(p, path);
}

static const char *last_segment(const char *path) {
  const char *slash = strrchr(path, '/');
  return slash == NULL ? path : slash + 1;
}

/* The section id pattern of the list at `list_path`, or NULL. */
static char *pattern_of(const SpecReflection *refl, const char *list_path) {
  SpecResolution r;
  if (!spec_reflection_resolve(refl, list_path, &r))
    return NULL;
  char *p = r.field != NULL && r.field->section_id_pattern != NULL &&
                    r.field->section_id_pattern[0] != '\0'
                ? som_strdup(r.field->section_id_pattern)
                : NULL;
  spec_resolution_free(&r);
  return p;
}

static int resolves(const SpecReflection *refl, const char *path) {
  SpecResolution r;
  if (!spec_reflection_resolve(refl, path, &r))
    return 0;
  spec_resolution_free(&r);
  return 1;
}

/* ---- the register ---------------------------------------------------------
 */

void spec_shared_sections_free(SpecSharedSections *l) {
  for (size_t i = 0; i < l->len; i++) {
    SpecSharedSection *s = &l->items[i];
    free(s->path);
    free(s->id);
    free(s->name);
    free(s->local_section);
    free(s->partner_product);
    free(s->partner_section);
    free(s->role);
    free(s->relation);
    free(s->agreed_version);
  }
  free(l->items);
  l->items = NULL;
  l->len = 0;
}

static char *form_value(const SpecDocument *doc, const char *form,
                        const char *field) {
  const char *v = spec_document_form_field(doc, form, field);
  if (v == NULL)
    return NULL;
  char *t = trim_n(v);
  if (t[0] == '\0') {
    free(t);
    return NULL;
  }
  return t;
}

static int cmp_str(const void *a, const void *b) {
  return strcmp(*(char *const *)a, *(char *const *)b);
}

void spec_shared_sections_of(const SpecDocumentSet *set,
                             SpecSharedSections *out) {
  out->items = NULL;
  out->len = 0;
  size_t cap = 0;
  SomStrList seen, names, all;
  som_strlist_init(&seen);
  som_strlist_init(&names);
  const char *blueprint = spec_document_set_name_of(set, "SBP");
  if (blueprint != NULL)
    som_strlist_push_copy(&names, blueprint);
  spec_document_set_names(set, &all);
  for (size_t i = 0; i < all.len; i++) {
    if (!eq(all.items[i], blueprint))
      som_strlist_push_copy(&names, all.items[i]);
  }
  som_strlist_free(&all);
  for (size_t n = 0; n < names.len; n++) {
    const SpecDocument *doc = spec_document_set_get(set, names.items[n]);
    SomStrList lists, keep;
    spec_document_list_paths(doc, &lists);
    som_strlist_init(&keep);
    for (size_t l = 0; l < lists.len; l++) {
      if (strcmp(last_segment(lists.items[l]), SPEC_SHARED_SECTIONS_LIST_ID) ==
          0)
        som_strlist_push_copy(&keep, lists.items[l]);
    }
    qsort(keep.items, keep.len, sizeof(char *), cmp_str);
    for (size_t l = 0; l < keep.len; l++) {
      const SomStrList *items = spec_document_list_items(doc, keep.items[l]);
      for (size_t i = 0; items != NULL && i < items->len; i++) {
        const char *item = items->items[i];
        char *id = spec_effective_list_item_section_id(
            spec_document_item_section_id(doc, item), "SHSEC-SHAR-xxx",
            (long long)i + 1, "sharedSections");
        if (som_strlist_contains(&seen, id)) {
          free(id);
          continue;
        }
        som_strlist_push_copy(&seen, id);
        if (out->len == cap) {
          cap = cap ? cap * 2 : 4;
          out->items = realloc(out->items, cap * sizeof(SpecSharedSection));
        }
        SpecSharedSection *s = &out->items[out->len++];
        char *form = fmt("%s/content", item);
        s->path = som_strdup(item);
        s->id = id;
        s->name = dup_opt(spec_document_headline(doc, item));
        s->local_section = form_value(doc, form, "localSection");
        s->partner_product = form_value(doc, form, "partnerProduct");
        s->partner_section = form_value(doc, form, "partnerSection");
        s->role = form_value(doc, form, "role");
        s->relation = form_value(doc, form, "relation");
        if (s->relation == NULL)
          s->relation = som_strdup("equal");
        s->agreed_version = form_value(doc, form, "agreedVersion");
        free(form);
      }
    }
    som_strlist_free(&keep);
    som_strlist_free(&lists);
  }
  som_strlist_free(&names);
  som_strlist_free(&seen);
}

static void json_key(SomBuf *b, int *first, const char *k) {
  if (!*first)
    som_buf_putc(b, ',');
  *first = 0;
  char *e = som_json_encode_str(k);
  som_buf_puts(b, e);
  free(e);
  som_buf_putc(b, ':');
}

static void json_str(SomBuf *b, const char *s) {
  if (s == NULL) {
    som_buf_puts(b, "null");
    return;
  }
  char *e = som_json_encode_str(s);
  som_buf_puts(b, e);
  free(e);
}

static void json_strs(SomBuf *b, const SomStrList *l) {
  som_buf_putc(b, '[');
  for (size_t i = 0; i < l->len; i++) {
    if (i > 0)
      som_buf_putc(b, ',');
    json_str(b, l->items[i]);
  }
  som_buf_putc(b, ']');
}

char *spec_shared_section_to_json(const SpecSharedSection *s) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_putc(&b, '{');
  int f = 1;
  const char *keys[] = {
      "path",           "id",       "name", "localSection", "partnerProduct",
      "partnerSection", "relation", "role", "agreedVersion"};
  const char *vals[] = {s->path,
                        s->id,
                        s->name,
                        s->local_section,
                        s->partner_product,
                        s->partner_section,
                        s->relation,
                        s->role,
                        s->agreed_version};
  for (size_t i = 0; i < 9; i++) {
    json_key(&b, &f, keys[i]);
    json_str(&b, vals[i]);
  }
  som_buf_putc(&b, '}');
  return som_buf_take(&b);
}

/* ---- resolving a section --------------------------------------------------
 */

int spec_resolve_shared_section(const SpecDocumentSet *set, const char *path,
                                char **document, char **section_path) {
  if (path == NULL || path[0] == '\0')
    return 0;
  SpecReflection refl = spec_reflection_make(set->model);
  SomStrList names, segs;
  spec_document_set_names(set, &names);
  spec_path_segments(path, &segs);
  int found_any = 0;
  for (size_t n = 0; n < names.len && !found_any && segs.len > 0; n++) {
    const SpecDocument *doc = spec_document_set_get(set, names.items[n]);
    char *cur = som_strdup(segs.items[0]);
    if (!spec_document_has_values_under(doc, cur)) {
      free(cur);
      continue;
    }
    int ok = 1;
    for (size_t s = 1; s < segs.len && ok; s++) {
      const char *seg = segs.items[s];
      char *cand = fmt("%s/%s", cur, seg);
      if (resolves(&refl, cand) && spec_document_has_values_under(doc, cand)) {
        free(cur);
        cur = cand;
        continue;
      }
      free(cand);
      char *found = NULL;
      SomStrList lists;
      spec_document_list_paths(doc, &lists);
      for (size_t l = 0; l < lists.len && found == NULL; l++) {
        const char *lp = lists.items[l];
        if (!below(lp, cur) || strchr(lp + strlen(cur) + 1, '/') != NULL)
          continue;
        const SomStrList *items = spec_document_list_items(doc, lp);
        char *pattern = pattern_of(&refl, lp);
        for (size_t i = 0; items != NULL && i < items->len && found == NULL;
             i++) {
          char *id = spec_effective_list_item_section_id(
              spec_document_item_section_id(doc, items->items[i]), pattern,
              (long long)i + 1, last_segment(lp));
          if (strcmp(id, seg) == 0)
            found = som_strdup(items->items[i]);
          free(id);
        }
        free(pattern);
      }
      som_strlist_free(&lists);
      if (found == NULL) {
        ok = 0;
        break;
      }
      free(cur);
      cur = found;
    }
    if (ok && spec_document_has_values_under(doc, cur)) {
      *document = som_strdup(names.items[n]);
      *section_path = cur;
      found_any = 1;
    } else {
      free(cur);
    }
  }
  som_strlist_free(&names);
  som_strlist_free(&segs);
  return found_any;
}

/* Whether `a` and `b` name one place of `set`. */
static int same_place(const SpecDocumentSet *set, const char *a,
                      const char *b) {
  if (a == NULL || b == NULL)
    return 0;
  if (strcmp(a, b) == 0)
    return 1;
  char *xd = NULL, *xp = NULL, *yd = NULL, *yp = NULL;
  int x = spec_resolve_shared_section(set, a, &xd, &xp);
  int y = spec_resolve_shared_section(set, b, &yd, &yp);
  int same = x && y && strcmp(xd, yd) == 0 && strcmp(xp, yp) == 0;
  free(xd);
  free(xp);
  free(yd);
  free(yp);
  return same;
}

/* The heading change ids at and below `path`, sorted, each once. */
static void change_items(const SpecDocument *doc, const char *path,
                         SomStrList *out) {
  som_strlist_init(out);
  SomStrList paths;
  spec_document_changes_paths(doc, &paths);
  for (size_t i = 0; i < paths.len; i++) {
    if (!under(paths.items[i], path))
      continue;
    SomStrList items;
    spec_document_changes(doc, paths.items[i], &items);
    for (size_t k = 0; k < items.len; k++) {
      if (items.items[k][0] != '\0' &&
          !som_strlist_contains(out, items.items[k]))
        som_strlist_push_copy(out, items.items[k]);
    }
    som_strlist_free(&items);
  }
  som_strlist_free(&paths);
  qsort(out->items, out->len, sizeof(char *), cmp_str);
}

/* ---- the values of a section ----------------------------------------------
 */

/* The document path of `key` under `section` (see the Dart `_placePath`).
 * Owned. */
static char *place_path(const char *section, const char *key) {
  char *k = som_strdup(key);
  char *hash = strchr(k, '#');
  if (hash != NULL)
    *hash = '\0';
  size_t n = strlen(k);
  if (n >= 9 && strcmp(k + n - 9, "@headline") == 0)
    k[n - 9] = '\0';
  n = strlen(k);
  if (n > 0 && k[n - 1] == '/')
    k[n - 1] = '\0';
  SomStrList raw, segs, own;
  som_strlist_init(&raw);
  som_strlist_init(&segs);
  for (char *s = k; s != NULL;) {
    char *slash = strchr(s, '/');
    if (slash != NULL)
      *slash = '\0';
    if (s[0] != '\0')
      som_strlist_push_copy(&raw, s);
    s = slash != NULL ? slash + 1 : NULL;
  }
  for (size_t i = 0; i < raw.len; i++) {
    const char *s = raw.items[i];
    size_t l = strlen(s);
    const char *open = NULL;
    if (l > 0 && s[l - 1] == ']') {
      open = strrchr(s, '[');
      if (open != NULL &&
          memchr(open + 1, ']', (size_t)(s + l - 1 - (open + 1))) != NULL)
        open = NULL;
    }
    if (open != NULL) {
      SomBuf b;
      som_buf_init(&b);
      som_buf_putn(&b, s, (size_t)(open - s));
      som_buf_puts(&b, "-1");
      som_strlist_push(&segs, som_buf_take(&b));
    } else {
      som_strlist_push_copy(&segs, s);
    }
  }
  spec_path_segments(section, &own);
  SomBuf out;
  som_buf_init(&out);
  int whole_list = 0;
  if (raw.len > 0 && own.len > 0) {
    char *p = fmt("%s[", own.items[own.len - 1]);
    whole_list = starts_with(raw.items[0], p);
    free(p);
  }
  if (whole_list) {
    int first = 1;
    for (size_t i = 0; i + 1 < own.len; i++) {
      if (!first)
        som_buf_putc(&out, '/');
      first = 0;
      som_buf_puts(&out, own.items[i]);
    }
    for (size_t i = 0; i < segs.len; i++) {
      if (!first)
        som_buf_putc(&out, '/');
      first = 0;
      som_buf_puts(&out, segs.items[i]);
    }
  } else {
    som_buf_puts(&out, section);
    for (size_t i = 0; i < segs.len; i++) {
      som_buf_putc(&out, '/');
      som_buf_puts(&out, segs.items[i]);
    }
  }
  som_strlist_free(&raw);
  som_strlist_free(&segs);
  som_strlist_free(&own);
  free(k);
  return som_buf_take(&out);
}

/* Whether the relative place `key` of a section at `section` exists in
 * `model`. */
static int place_exists(const SpecModel *model, const char *section,
                        const char *key) {
  SpecReflection refl = spec_reflection_make(model);
  char *p = place_path(section, key);
  SpecResolution r;
  int ok = spec_reflection_resolve(&refl, p, &r);
  free(p);
  if (!ok)
    return 0;
  const char *hash = strchr(key, '#');
  int result = 1;
  if (hash != NULL) {
    result = 0;
    const char *name = hash + 1;
    for (size_t i = 0; r.field != NULL && i < r.field->form_fields_len; i++) {
      if (strcmp(r.field->form_fields[i].name, name) == 0)
        result = 1;
    }
  }
  spec_resolution_free(&r);
  return result;
}

/* The key of `p` relative to `section`. Owned. */
static char *relative_key(const SpecDocument *doc, const SpecModel *model,
                          const char *section, const char *p) {
  SomStrList full, own;
  spec_path_segments(p, &full);
  spec_path_segments(section, &own);
  size_t anchor = own.len;
  if (anchor > 0 && full.len >= anchor &&
      strcmp(full.items[anchor - 1], own.items[own.len - 1]) != 0)
    anchor--;
  SpecReflection refl = spec_reflection_make(model);
  SomBuf out;
  som_buf_init(&out);
  SomBuf pre;
  som_buf_init(&pre);
  for (size_t i = 0; i < anchor && i < full.len; i++) {
    if (i > 0)
      som_buf_putc(&pre, '/');
    som_buf_puts(&pre, full.items[i]);
  }
  char *prefix = som_buf_take(&pre);
  for (size_t i = anchor; i < full.len; i++) {
    const char *seg = full.items[i];
    char *base = NULL;
    long long seq = 0;
    int split = spec_split_list_item_segment(seg, &base, &seq);
    char *item_path = fmt("%s/%s", prefix, seg);
    int done = 0;
    if (split) {
      char *list_path = fmt("%s/%s", prefix, base);
      const SomStrList *items = spec_document_list_items(doc, list_path);
      size_t at = 0;
      int has = 0;
      for (size_t k = 0; items != NULL && k < items->len; k++) {
        if (strcmp(items->items[k], item_path) == 0) {
          at = k;
          has = 1;
          break;
        }
      }
      if (has) {
        char *pattern = pattern_of(&refl, list_path);
        char *id = spec_effective_list_item_section_id(
            spec_document_item_section_id(doc, item_path), pattern,
            (long long)at + 1, base);
        if (i > anchor)
          som_buf_putc(&out, '/');
        som_buf_puts(&out, base);
        som_buf_putc(&out, '[');
        som_buf_puts(&out, id);
        som_buf_putc(&out, ']');
        free(id);
        free(pattern);
        done = 1;
      }
      free(list_path);
    }
    if (!done) {
      if (i > anchor)
        som_buf_putc(&out, '/');
      som_buf_puts(&out, seg);
    }
    free(base);
    free(prefix);
    prefix = item_path;
  }
  free(prefix);
  som_strlist_free(&full);
  som_strlist_free(&own);
  return som_buf_take(&out);
}

static int field_derived(const SpecField *f) {
  return f != NULL && (spec_annotations_have(&f->annotations, "DerivedFrom") ||
                       spec_annotations_have(&f->annotations, "SummaryOf"));
}

/* The field `p` resolves to, or NULL (borrowed from the model). */
static const SpecField *field_at(const SpecReflection *refl, const char *p) {
  SpecResolution r;
  if (!spec_reflection_resolve(refl, p, &r))
    return NULL;
  const SpecField *f = r.field;
  spec_resolution_free(&r);
  return f;
}

void spec_shared_section_values(const SpecModel *model, const SpecDocument *doc,
                                const char *path, SomMap *out) {
  som_map_init(out);
  SpecReflection refl = spec_reflection_make(model);
  SomStrList paths;
  spec_document_content_paths(doc, &paths);
  for (size_t i = 0; i < paths.len; i++) {
    const char *p = paths.items[i];
    if (!under(p, path))
      continue;
    if (field_derived(field_at(&refl, p)))
      continue;
    const char *c = spec_document_content(doc, p);
    char *view =
        spec_compare_view_text(c != NULL ? c : "", SPEC_COMPARE_VIEW_RELEASE);
    char *v = trim_n(view);
    free(view);
    if (v[0] != '\0') {
      char *k = relative_key(doc, model, path, p);
      som_map_set(out, k, v);
      free(k);
    }
    free(v);
  }
  som_strlist_free(&paths);
  spec_document_form_paths(doc, &paths);
  for (size_t i = 0; i < paths.len; i++) {
    const char *p = paths.items[i];
    if (!under(p, path))
      continue;
    const SpecField *f = field_at(&refl, p);
    if (field_derived(f))
      continue;
    SomStrList names;
    spec_document_form_field_names(doc, p, &names);
    char *k = NULL;
    for (size_t n = 0; n < names.len; n++) {
      const char *name = names.items[n];
      const FormFieldSpec *spec = NULL;
      for (size_t x = 0; f != NULL && x < f->form_fields_len && spec == NULL;
           x++) {
        if (strcmp(f->form_fields[x].name, name) == 0)
          spec = &f->form_fields[x];
      }
      if (spec != NULL &&
          (spec->derived_from != NULL || spec->inverse_of != NULL ||
           spec->summary_of != NULL))
        continue;
      const char *raw = spec_document_form_field(doc, p, name);
      char *view = spec_compare_view_text(raw != NULL ? raw : "",
                                          SPEC_COMPARE_VIEW_RELEASE);
      char *v = trim_n(view);
      free(view);
      if (v[0] != '\0') {
        if (k == NULL)
          k = relative_key(doc, model, path, p);
        char *full = fmt("%s#%s", k, name);
        som_map_set(out, full, v);
        free(full);
      }
      free(v);
    }
    free(k);
    som_strlist_free(&names);
  }
  som_strlist_free(&paths);
  spec_document_headline_paths(doc, &paths);
  for (size_t i = 0; i < paths.len; i++) {
    const char *p = paths.items[i];
    if (!under(p, path))
      continue;
    char *v = trim_n(spec_document_headline(doc, p));
    if (v[0] != '\0') {
      char *k = relative_key(doc, model, path, p);
      char *full =
          k[0] == '\0' ? som_strdup("@headline") : fmt("%s@headline", k);
      som_map_set(out, full, v);
      free(full);
      free(k);
    }
    free(v);
  }
  som_strlist_free(&paths);
}

/* ---- the check ------------------------------------------------------------
 */

static void section_free(SpecSyncSectionResult *s) {
  free(s->section);
  free(s->our_path);
  free(s->partner_path);
  free(s->relation);
  free(s->role);
  free(s->reason);
  for (size_t i = 0; i < s->entries_len; i++) {
    free(s->entries[i].path);
    free(s->entries[i].old);
    free(s->entries[i].new_value);
  }
  free(s->entries);
  som_strlist_free(&s->not_comparable);
  som_strlist_free(&s->our_change_items);
  som_strlist_free(&s->partner_change_items);
}

void spec_sync_result_free(SpecSyncResult *r) {
  free(r->product);
  free(r->partner_product);
  for (size_t i = 0; i < r->sections_len; i++)
    section_free(&r->sections[i]);
  free(r->sections);
  memset(r, 0, sizeof *r);
}

int spec_sync_result_clean(const SpecSyncResult *r) {
  for (size_t i = 0; i < r->sections_len; i++) {
    if (!spec_sync_verdict_is_clean(r->sections[i].verdict))
      return 0;
  }
  return 1;
}

char *spec_sync_result_to_json(const SpecSyncResult *r) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_putc(&b, '{');
  int f = 1;
  json_key(&b, &f, "product");
  json_str(&b, r->product);
  json_key(&b, &f, "partnerProduct");
  json_str(&b, r->partner_product);
  json_key(&b, &f, "partnerAvailable");
  som_buf_puts(&b, r->partner_available ? "true" : "false");
  json_key(&b, &f, "clean");
  som_buf_puts(&b, spec_sync_result_clean(r) ? "true" : "false");
  json_key(&b, &f, "counts");
  som_buf_putc(&b, '{');
  int g = 1;
  for (int v = 0; v < SPEC_SYNC_VERDICT_COUNT; v++) {
    long long n = 0;
    for (size_t i = 0; i < r->sections_len; i++)
      n += (int)r->sections[i].verdict == v;
    json_key(&b, &g, VERDICT_NAMES[v]);
    som_buf_puti(&b, n);
  }
  som_buf_putc(&b, '}');
  json_key(&b, &f, "sections");
  som_buf_putc(&b, '[');
  for (size_t i = 0; i < r->sections_len; i++) {
    const SpecSyncSectionResult *s = &r->sections[i];
    if (i > 0)
      som_buf_putc(&b, ',');
    som_buf_putc(&b, '{');
    int h = 1;
    json_key(&b, &h, "section");
    json_str(&b, s->section);
    json_key(&b, &h, "side");
    json_str(&b, s->side);
    json_key(&b, &h, "ourPath");
    json_str(&b, s->our_path);
    json_key(&b, &h, "partnerPath");
    json_str(&b, s->partner_path);
    json_key(&b, &h, "relation");
    json_str(&b, s->relation);
    json_key(&b, &h, "role");
    json_str(&b, s->role);
    json_key(&b, &h, "verdict");
    json_str(&b, VERDICT_NAMES[s->verdict]);
    json_key(&b, &h, "reason");
    json_str(&b, s->reason);
    json_key(&b, &h, "agreed");
    som_buf_puts(&b, s->agreed ? "true" : "false");
    json_key(&b, &h, "entries");
    som_buf_putc(&b, '[');
    for (size_t k = 0; k < s->entries_len; k++) {
      if (k > 0)
        som_buf_putc(&b, ',');
      som_buf_putc(&b, '{');
      int z = 1;
      json_key(&b, &z, "path");
      json_str(&b, s->entries[k].path);
      json_key(&b, &z, "old");
      json_str(&b, s->entries[k].old);
      json_key(&b, &z, "new");
      json_str(&b, s->entries[k].new_value);
      som_buf_putc(&b, '}');
    }
    som_buf_putc(&b, ']');
    json_key(&b, &h, "notComparable");
    json_strs(&b, &s->not_comparable);
    json_key(&b, &h, "ourChangeItems");
    json_strs(&b, &s->our_change_items);
    json_key(&b, &h, "partnerChangeItems");
    json_strs(&b, &s->partner_change_items);
    som_buf_putc(&b, '}');
  }
  som_buf_putc(&b, ']');
  som_buf_putc(&b, '}');
  return som_buf_take(&b);
}

typedef struct {
  SpecSyncSectionResult *items;
  size_t len, cap;
} Sections;

static SpecSyncSectionResult *section_add(Sections *s) {
  if (s->len == s->cap) {
    s->cap = s->cap ? s->cap * 2 : 4;
    s->items = realloc(s->items, s->cap * sizeof(SpecSyncSectionResult));
  }
  SpecSyncSectionResult *r = &s->items[s->len++];
  memset(r, 0, sizeof *r);
  som_strlist_init(&r->not_comparable);
  som_strlist_init(&r->our_change_items);
  som_strlist_init(&r->partner_change_items);
  return r;
}

/* Fills the common parts of our entry `e`'s result. */
static void ours_result(SpecSyncSectionResult *r, const SpecSharedSection *e,
                        SpecSyncVerdict verdict, char *reason, int agreed) {
  r->section = som_strdup(e->id);
  r->side = "ours";
  r->our_path = dup_opt(e->local_section);
  r->partner_path = dup_opt(e->partner_section);
  r->relation = som_strdup(e->relation);
  r->role = dup_opt(e->role);
  r->verdict = verdict;
  r->reason = reason;
  r->agreed = agreed;
}

static const char *or_none(const char *s) {
  return s != NULL ? s : "(no path)";
}

/* The differences of `to` from `from`, sorted by place. */
static void diff(const SomMap *from, const SomMap *to, int subset,
                 SpecSyncDiffEntry **out, size_t *len) {
  SomStrList keys;
  som_strlist_init(&keys);
  for (size_t i = 0; i < from->len; i++)
    som_strlist_push_copy(&keys, from->entries[i].key);
  if (!subset) {
    for (size_t i = 0; i < to->len; i++) {
      if (!som_strlist_contains(&keys, to->entries[i].key))
        som_strlist_push_copy(&keys, to->entries[i].key);
    }
  }
  qsort(keys.items, keys.len, sizeof(char *), cmp_str);
  *out = NULL;
  *len = 0;
  for (size_t i = 0; i < keys.len; i++) {
    const char *x = som_map_get(from, keys.items[i]);
    const char *y = som_map_get(to, keys.items[i]);
    if (eq(x, y))
      continue;
    *out = realloc(*out, (*len + 1) * sizeof(SpecSyncDiffEntry));
    (*out)[*len].path = som_strdup(keys.items[i]);
    (*out)[*len].old = dup_opt(x);
    (*out)[*len].new_value = dup_opt(y);
    (*len)++;
  }
  som_strlist_free(&keys);
}

static void diff_free(SpecSyncDiffEntry *e, size_t n) {
  for (size_t i = 0; i < n; i++) {
    free(e[i].path);
    free(e[i].old);
    free(e[i].new_value);
  }
  free(e);
}

/* Drops from `side` every key whose place `other` has not; adds it to `nc`.
 */
static void comparable_only(SomMap *side, const SpecModel *other,
                            const char *other_section, SomStrList *nc) {
  size_t i = 0;
  while (i < side->len) {
    const char *k = side->entries[i].key;
    if (!place_exists(other, other_section, k)) {
      if (!som_strlist_contains(nc, k))
        som_strlist_push_copy(nc, k);
      char *copy = som_strdup(k);
      som_map_remove(side, copy);
      free(copy);
    } else {
      i++;
    }
  }
}

static void check_one(SpecSyncSectionResult *r, const SpecSyncSide *ours,
                      const SpecSyncSide *partner, const SpecSharedSection *e,
                      const SpecSharedSection *match,
                      const SpecSyncAgreed *agreed) {
  int has_agreed = agreed != NULL;
  if (match == NULL) {
    ours_result(r, e, SPEC_SYNC_ONE_SIDED,
                fmt("%s declares no share of %s with %s", partner->product,
                    or_none(e->partner_section), ours->product),
                has_agreed);
    return;
  }
  int roles_ok = !eq(e->role, match->role) &&
                 (eq(e->role, "provider") || eq(e->role, "consumer")) &&
                 (eq(match->role, "provider") || eq(match->role, "consumer"));
  if (!roles_ok) {
    ours_result(r, e, SPEC_SYNC_ONE_SIDED,
                fmt("the two declarations do not pair a provider with a "
                    "consumer (%s, %s): each consumer is checked against the "
                    "provider only",
                    e->role != NULL ? e->role : "-",
                    match->role != NULL ? match->role : "-"),
                has_agreed);
    return;
  }
  char *od = NULL, *op = NULL, *td = NULL, *tp = NULL;
  if (!spec_resolve_shared_section(ours->set, e->local_section, &od, &op)) {
    ours_result(
        r, e, SPEC_SYNC_ONE_SIDED,
        fmt("%s holds nothing in %s", or_none(e->local_section), ours->product),
        has_agreed);
    return;
  }
  if (!spec_resolve_shared_section(partner->set, e->partner_section, &td,
                                   &tp)) {
    ours_result(r, e, SPEC_SYNC_ONE_SIDED,
                fmt("%s holds nothing in %s", or_none(e->partner_section),
                    partner->product),
                has_agreed);
    free(od);
    free(op);
    return;
  }
  const SpecDocument *our_doc = spec_document_set_get(ours->set, od);
  const SpecDocument *their_doc = spec_document_set_get(partner->set, td);
  const SpecModel *our_model = ours->set->model;
  const SpecModel *their_model = partner->set->model;
  SomMap o, t;
  spec_shared_section_values(our_model, our_doc, op, &o);
  spec_shared_section_values(their_model, their_doc, tp, &t);
  SomStrList our_items, partner_items;
  change_items(our_doc, op, &our_items);
  change_items(their_doc, tp, &partner_items);
  int subset = eq(e->relation, "subset");
  SomStrList nc;
  som_strlist_init(&nc);
  comparable_only(&o, their_model, tp, &nc);
  comparable_only(&t, our_model, op, &nc);
  SomMap a;
  int have_a = 0;
  if (agreed != NULL) {
    have_a = 1;
    spec_shared_section_values(agreed->model != NULL ? agreed->model
                                                     : our_model,
                               agreed->document, agreed->path, &a);
    size_t i = 0;
    while (i < a.len) {
      const char *k = a.entries[i].key;
      if (!place_exists(our_model, op, k) ||
          !place_exists(their_model, tp, k)) {
        if (!som_strlist_contains(&nc, k))
          som_strlist_push_copy(&nc, k);
        char *copy = som_strdup(k);
        som_map_remove(&a, copy);
        free(copy);
      } else {
        i++;
      }
    }
  }
  qsort(nc.items, nc.len, sizeof(char *), cmp_str);
  SpecSyncDiffEntry *entries = NULL;
  size_t entries_len = 0;
  SpecSyncVerdict verdict;
  SpecSyncVerdict same =
      nc.len == 0 ? SPEC_SYNC_EQUAL : SPEC_SYNC_NOT_COMPARABLE;
  if (!have_a) {
    diff(&o, &t, subset, &entries, &entries_len);
    verdict = entries_len == 0 ? same : SPEC_SYNC_CONFLICT;
  } else {
    SpecSyncDiffEntry *here, *there;
    size_t nh, nt;
    diff(&a, &o, 0, &here, &nh);
    diff(&a, &t, subset, &there, &nt);
    if (nh == 0 && nt == 0) {
      verdict = same;
      diff_free(here, nh);
      diff_free(there, nt);
    } else if (nt == 0) {
      entries = here;
      entries_len = nh;
      verdict = SPEC_SYNC_CHANGED_HERE;
      diff_free(there, nt);
    } else if (nh == 0) {
      entries = there;
      entries_len = nt;
      verdict = SPEC_SYNC_CHANGED_THERE;
      diff_free(here, nh);
    } else {
      diff_free(here, nh);
      diff_free(there, nt);
      diff(&o, &t, subset, &entries, &entries_len);
      verdict = entries_len == 0 ? same : SPEC_SYNC_CONFLICT;
    }
    som_map_free(&a);
  }
  char *reason = NULL;
  if (verdict == SPEC_SYNC_NOT_COMPARABLE) {
    char *joined = som_strlist_join(&nc, ", ");
    reason = fmt("places one model version has only: %s", joined);
    free(joined);
  }
  ours_result(r, e, verdict, reason, has_agreed);
  r->entries = entries;
  r->entries_len = entries_len;
  som_strlist_free(&r->not_comparable);
  r->not_comparable = nc;
  som_strlist_free(&r->our_change_items);
  r->our_change_items = our_items;
  som_strlist_free(&r->partner_change_items);
  r->partner_change_items = partner_items;
  som_map_free(&o);
  som_map_free(&t);
  free(od);
  free(op);
  free(td);
  free(tp);
}

static const char *other_role(const char *role) {
  if (eq(role, "provider"))
    return "consumer";
  if (eq(role, "consumer"))
    return "provider";
  return NULL;
}

void spec_sync_check(const SpecSyncSide *ours, const SpecSyncSide *partner,
                     const char *partner_product, const SpecSyncAgreed *agreed,
                     size_t agreed_len, const SomStrList *only,
                     SpecSyncResult *out) {
  memset(out, 0, sizeof *out);
  out->product = som_strdup(ours->product);
  out->partner_product = som_strdup(partner_product);
  SpecSharedSections all;
  spec_shared_sections_of(ours->set, &all);
  const SpecSharedSection **mine =
      calloc(all.len + 1, sizeof(SpecSharedSection *));
  size_t nm = 0;
  for (size_t i = 0; i < all.len; i++) {
    const SpecSharedSection *e = &all.items[i];
    if (eq(e->partner_product, partner_product) &&
        (only == NULL || som_strlist_contains(only, e->id)))
      mine[nm++] = e;
  }
  Sections sections = {NULL, 0, 0};
  if (partner == NULL) {
    for (size_t i = 0; i < nm; i++) {
      int has = 0;
      for (size_t k = 0; k < agreed_len; k++)
        has |= strcmp(agreed[k].id, mine[i]->id) == 0;
      ours_result(section_add(&sections), mine[i],
                  SPEC_SYNC_PARTNER_UNAVAILABLE,
                  fmt("the documents of %s were not given or are not readable",
                      partner_product),
                  has);
    }
    out->partner_available = 0;
  } else {
    out->partner_available = 1;
    SpecSharedSections pall;
    spec_shared_sections_of(partner->set, &pall);
    const SpecSharedSection **theirs =
        calloc(pall.len + 1, sizeof(SpecSharedSection *));
    size_t nt = 0;
    for (size_t i = 0; i < pall.len; i++) {
      if (eq(pall.items[i].partner_product, ours->product))
        theirs[nt++] = &pall.items[i];
    }
    SomStrList paired;
    som_strlist_init(&paired);
    for (size_t i = 0; i < nm; i++) {
      const SpecSharedSection *e = mine[i];
      const SpecSharedSection *match = NULL;
      for (size_t k = 0; k < nt && match == NULL; k++) {
        const SpecSharedSection *t = theirs[k];
        if (!som_strlist_contains(&paired, t->id) &&
            same_place(partner->set, t->local_section, e->partner_section) &&
            same_place(ours->set, t->partner_section, e->local_section))
          match = t;
      }
      if (match != NULL)
        som_strlist_push_copy(&paired, match->id);
      const SpecSyncAgreed *a = NULL;
      for (size_t k = 0; k < agreed_len && a == NULL; k++) {
        if (strcmp(agreed[k].id, e->id) == 0)
          a = &agreed[k];
      }
      check_one(section_add(&sections), ours, partner, e, match, a);
    }
    if (only == NULL) {
      for (size_t k = 0; k < nt; k++) {
        const SpecSharedSection *t = theirs[k];
        if (som_strlist_contains(&paired, t->id))
          continue;
        SpecSyncSectionResult *r = section_add(&sections);
        r->section = som_strdup(t->id);
        r->side = "partner";
        r->our_path = dup_opt(t->partner_section);
        r->partner_path = dup_opt(t->local_section);
        r->relation = som_strdup(t->relation);
        r->role = dup_opt(other_role(t->role));
        r->verdict = SPEC_SYNC_ONE_SIDED;
        r->reason = fmt("%s declares %s; %s declares no share of %s with it",
                        partner_product, t->id, ours->product,
                        or_none(t->partner_section));
      }
    }
    som_strlist_free(&paired);
    free(theirs);
    spec_shared_sections_free(&pall);
  }
  out->sections = sections.items;
  out->sections_len = sections.len;
  free(mine);
  spec_shared_sections_free(&all);
}

/* ---- the extract ----------------------------------------------------------
 */

static int keep(const char *p, const SomStrList *roots) {
  for (size_t i = 0; i < roots->len; i++) {
    const char *r = roots->items[i];
    if (under(p, r) || below(r, p) || item_of(r, p))
      return 1;
  }
  return 0;
}

/* The path of the list item of `doc` whose effective section id is `id`. */
static char *item_with_id(const SpecDocument *doc, const SpecModel *model,
                          const char *id) {
  SpecReflection refl = spec_reflection_make(model);
  SomStrList lists;
  spec_document_list_paths(doc, &lists);
  char *found = NULL;
  for (size_t l = 0; l < lists.len && found == NULL; l++) {
    const SomStrList *items = spec_document_list_items(doc, lists.items[l]);
    char *pattern = NULL;
    int have_pattern = 0;
    for (size_t i = 0; items != NULL && i < items->len && found == NULL; i++) {
      const char *stored = spec_document_item_section_id(doc, items->items[i]);
      if (eq(stored, id)) {
        found = som_strdup(items->items[i]);
        break;
      }
      if (stored != NULL)
        continue;
      if (!have_pattern) {
        pattern = pattern_of(&refl, lists.items[l]);
        have_pattern = 1;
      }
      char *eff = spec_effective_list_item_section_id(
          NULL, pattern, (long long)i + 1, last_segment(lists.items[l]));
      if (strcmp(eff, id) == 0)
        found = som_strdup(items->items[i]);
      free(eff);
    }
    free(pattern);
  }
  som_strlist_free(&lists);
  return found;
}

/* A copy of `doc` holding only the subtrees at `roots` and the list
 * structure that holds them. Owned. */
static SpecDocument *keep_only(const SpecDocument *doc,
                               const SomStrList *roots) {
  DocumentJson j;
  spec_document_to_json(doc, &j);
  SpecDocument *x = calloc(1, sizeof(SpecDocument));
  spec_document_init(x);
  spec_document_load_json(x, &j);
  document_json_free(&j);
  free(x->model_version);
  x->model_version =
      som_strdup(doc->model_version != NULL ? doc->model_version : "");

  SomStrList paths;
  spec_document_content_paths(x, &paths);
  for (size_t i = 0; i < paths.len; i++)
    if (!keep(paths.items[i], roots))
      spec_document_set_content(x, paths.items[i], "");
  som_strlist_free(&paths);
  spec_document_form_paths(x, &paths);
  for (size_t i = 0; i < paths.len; i++) {
    if (keep(paths.items[i], roots))
      continue;
    SomStrList names;
    spec_document_form_field_names(x, paths.items[i], &names);
    for (size_t n = 0; n < names.len; n++)
      spec_document_set_form_field(x, paths.items[i], names.items[n], "");
    som_strlist_free(&names);
  }
  som_strlist_free(&paths);
  spec_document_headline_paths(x, &paths);
  for (size_t i = 0; i < paths.len; i++)
    if (!keep(paths.items[i], roots))
      spec_document_set_headline(x, paths.items[i], "");
  som_strlist_free(&paths);
  spec_document_code_spec_paths(x, &paths);
  for (size_t i = 0; i < paths.len; i++)
    if (!keep(paths.items[i], roots))
      spec_document_set_code_spec(x, paths.items[i], "");
  som_strlist_free(&paths);
  spec_document_units_paths(x, &paths);
  for (size_t i = 0; i < paths.len; i++)
    if (!keep(paths.items[i], roots))
      spec_document_set_units(x, paths.items[i], "");
  som_strlist_free(&paths);
  spec_document_changes_paths(x, &paths);
  for (size_t i = 0; i < paths.len; i++)
    if (!keep(paths.items[i], roots))
      spec_document_set_changes(x, paths.items[i], NULL);
  som_strlist_free(&paths);
  spec_document_list_paths(x, &paths);
  for (size_t l = 0; l < paths.len; l++) {
    const SomStrList *live = spec_document_list_items(x, paths.items[l]);
    if (live == NULL)
      continue;
    SomStrList items;
    som_strlist_copy(&items, live);
    for (size_t k = items.len; k > 0; k--) {
      const char *item = items.items[k - 1];
      if (keep(item, roots) || spec_document_has_values_under(x, item))
        break;
      spec_document_remove_list_item(x, item);
    }
    som_strlist_free(&items);
  }
  som_strlist_free(&paths);
  return x;
}

void spec_section_extract(const SpecModel *model, const SpecDocument *doc,
                          const char *path, SpecSectionExtract *out) {
  spec_section_extract_in_set(model, doc, path, NULL, out);
}

void spec_section_extract_in_set(const SpecModel *model,
                                 const SpecDocument *doc, const char *path,
                                 const SpecDocumentSet *set,
                                 SpecSectionExtract *out) {
  SpecReflection refl = spec_reflection_make(model);
  memset(out, 0, sizeof *out);
  out->path = som_strdup(path);
  som_strlist_init(&out->referenced);
  som_strlist_init(&out->external);

  /* The ids the section's reference fields name. */
  SomStrList ids, paths;
  som_strlist_init(&ids);
  spec_document_form_paths(doc, &paths);
  for (size_t i = 0; i < paths.len; i++) {
    const char *p = paths.items[i];
    if (!under(p, path))
      continue;
    const SpecField *f = field_at(&refl, p);
    for (size_t s = 0; f != NULL && s < f->form_fields_len; s++) {
      const FormFieldSpec *spec = &f->form_fields[s];
      if (spec->refers_to.len == 0)
        continue;
      const char *v = spec_document_form_field(doc, p, spec->name);
      if (v == NULL)
        continue;
      const char *at = v;
      for (;;) {
        const char *comma = strchr(at, ',');
        char *part =
            som_strdup_n(at, comma != NULL ? (size_t)(comma - at) : strlen(at));
        char *t = trim_n(part);
        free(part);
        if (t[0] != '\0' && !som_strlist_contains(&ids, t))
          som_strlist_push(&ids, t);
        else
          free(t);
        if (comma == NULL)
          break;
        at = comma + 1;
      }
    }
  }
  som_strlist_free(&paths);
  SomStrList missing;
  som_strlist_init(&missing);
  for (size_t i = 0; i < ids.len; i++) {
    char *at = item_with_id(doc, model, ids.items[i]);
    if (at == NULL)
      som_strlist_push_copy(&missing, ids.items[i]);
    else if (!under(at, path))
      som_strlist_push_copy(&out->referenced, at);
    free(at);
  }
  som_strlist_free(&ids);

  /* The ids the section's own document does not hold, from the other
   * documents of the set: in the set's name order, the Blueprint last. */
  SomStrList names, others;
  som_strlist_init(&names);
  som_strlist_init(&others);
  if (set != NULL) {
    som_strlist_free(&names);
    spec_document_set_names(set, &names);
    const char *blueprint =
        set->blueprint_root != NULL && set->blueprint_root[0] != '\0'
            ? spec_document_set_name_of(set, set->blueprint_root)
            : NULL;
    for (size_t i = 0; i < names.len; i++) {
      const char *n = names.items[i];
      if (!eq(n, blueprint) && spec_document_set_get(set, n) != doc)
        som_strlist_push_copy(&others, n);
    }
    if (blueprint != NULL && spec_document_set_get(set, blueprint) != doc)
      som_strlist_push_copy(&others, blueprint);
  }
  /* The entries found, per document of `others`. */
  SomStrList *found = calloc(others.len + 1, sizeof(SomStrList));
  for (size_t k = 0; k < others.len; k++)
    som_strlist_init(&found[k]);
  for (size_t i = 0; i < missing.len; i++) {
    int held = 0;
    for (size_t k = 0; k < others.len && !held; k++) {
      char *at = item_with_id(spec_document_set_get(set, others.items[k]),
                              model, missing.items[i]);
      if (at == NULL)
        continue;
      som_strlist_push(&found[k], at);
      held = 1;
    }
    if (!held)
      som_strlist_push_copy(&out->external, missing.items[i]);
  }
  som_strlist_free(&missing);

  /* A fragment per document giving entries, in the set's name order. */
  out->fragments = calloc(others.len + 1, sizeof(SpecExtractFragment));
  for (size_t i = 0; i < names.len; i++) {
    for (size_t k = 0; k < others.len; k++) {
      if (strcmp(others.items[k], names.items[i]) != 0 || found[k].len == 0)
        continue;
      SpecExtractFragment *f = &out->fragments[out->fragments_len++];
      f->name = som_strdup(names.items[i]);
      f->root_type = som_strdup(spec_document_set_root_of(set, names.items[i]));
      f->document =
          keep_only(spec_document_set_get(set, names.items[i]), &found[k]);
      som_strlist_copy(&f->referenced, &found[k]);
    }
  }
  for (size_t k = 0; k < others.len; k++)
    som_strlist_free(&found[k]);
  free(found);
  som_strlist_free(&others);
  som_strlist_free(&names);

  SomStrList roots;
  som_strlist_init(&roots);
  som_strlist_push_copy(&roots, path);
  for (size_t i = 0; i < out->referenced.len; i++)
    if (!som_strlist_contains(&roots, out->referenced.items[i]))
      som_strlist_push_copy(&roots, out->referenced.items[i]);
  out->document = keep_only(doc, &roots);
  som_strlist_free(&roots);
}

void spec_section_extract_free(SpecSectionExtract *e) {
  if (e->document != NULL) {
    spec_document_free(e->document);
    free(e->document);
  }
  for (size_t i = 0; i < e->fragments_len; i++) {
    SpecExtractFragment *f = &e->fragments[i];
    free(f->name);
    free(f->root_type);
    if (f->document != NULL) {
      spec_document_free(f->document);
      free(f->document);
    }
    som_strlist_free(&f->referenced);
  }
  free(e->fragments);
  free(e->path);
  som_strlist_free(&e->referenced);
  som_strlist_free(&e->external);
  memset(e, 0, sizeof *e);
}

/* `s` holds nothing but white space. */
static int blank(const char *s) {
  for (; *s != '\0'; s++)
    if (!isspace((unsigned char)*s))
      return 0;
  return 1;
}

/* Adds a part of a body: the first always, a later one when not blank. */
static void body_part(SomStrList *out, const char *from, size_t n) {
  char *piece = som_strdup_n(from, n);
  if (out->len == 0 || !blank(piece))
    som_strlist_push(out, piece);
  else
    free(piece);
}

void spec_extract_body_documents(const char *text, SomStrList *out) {
  som_strlist_init(out);
  const char *part = text;
  const char *p = text;
  int parts = 0;
  for (;;) {
    /* `p` is at the start of a line. */
    if (strncmp(p, "---", 3) == 0 &&
        (p[3] == '\0' || p[3] == '\n' || p[3] == '\r')) {
      if (parts++ == 0)
        som_strlist_push(out, som_strdup_n(part, (size_t)(p - part)));
      else
        body_part(out, part, (size_t)(p - part));
      p += 3;
      if (*p == '\n')
        p++;
      part = p;
      if (*p == '\0')
        break;
      continue;
    }
    const char *nl = strchr(p, '\n');
    if (nl == NULL)
      break;
    p = nl + 1;
  }
  if (parts == 0)
    som_strlist_push(out, som_strdup(part));
  else
    body_part(out, part, strlen(part));
}

SpecDocument *spec_align_extract(const SpecModel *model, SpecDocument *fragment,
                                 const SpecDocument *reference,
                                 const char *path) {
  SomStrList segs;
  spec_path_segments(path, &segs);
  char *prefix = som_strdup("");
  for (size_t s = 0; s < segs.len; s++) {
    const char *seg = segs.items[s];
    char *target =
        prefix[0] == '\0' ? som_strdup(seg) : fmt("%s/%s", prefix, seg);
    char *base = NULL;
    long long seq = 0;
    if (prefix[0] != '\0' && spec_split_list_item_segment(seg, &base, &seq)) {
      char *list_path = fmt("%s/%s", prefix, base);
      const char *id = spec_document_item_section_id(reference, target);
      const SomStrList *items = spec_document_list_items(fragment, list_path);
      int in_place = 0;
      for (size_t i = 0; items != NULL && i < items->len; i++) {
        if (strcmp(items->items[i], target) == 0 &&
            eq(spec_document_item_section_id(fragment, target), id))
          in_place = 1;
      }
      if (id != NULL && !in_place && items != NULL) {
        size_t count = 0, at = 0;
        for (size_t i = 0; i < items->len; i++) {
          if (eq(spec_document_item_section_id(fragment, items->items[i]),
                 id)) {
            count++;
            at = i;
          }
        }
        if (count == 1 && (long long)at < seq - 1) {
          char *item = som_strdup(items->items[at]);
          while ((long long)spec_document_list_item_count(fragment, list_path) <
                 seq)
            free(spec_document_add_list_item(fragment, list_path));
          SpecListItemMove move;
          SpecListMoveError err;
          spec_list_move_error_init(&err);
          spec_document_move_list_item(fragment, model, item, seq - 1, NULL,
                                       &move, &err);
          spec_list_item_move_free(&move);
          spec_list_move_error_free(&err);
          free(item);
        }
      }
      free(list_path);
    }
    free(base);
    free(prefix);
    prefix = target;
  }
  free(prefix);
  som_strlist_free(&segs);
  return fragment;
}
