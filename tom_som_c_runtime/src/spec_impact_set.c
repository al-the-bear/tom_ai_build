/* spec_impact_set — the impact set of a release's change set. A port of the
 * Dart `spec_impact_set.dart`; see include/spec_impact_set.h. */
#include "spec_impact_set.h"

#include <ctype.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "spec_embedded.h"
#include "spec_json_schema.h"
#include "spec_markdown_table.h"

/* ---- names ----------------------------------------------------------------
 */

static const char *const kVerdictNames[] = {"affected", "needed", "unaffected"};

const char *spec_impact_verdict_kind_name(SpecImpactVerdictKind k) {
  return kVerdictNames[k];
}

const char *spec_impact_set_refusal_code_name(SpecImpactSetRefusalCode c) {
  return c == SPEC_IMPACT_SET_REFUSAL_VERDICTS_INVALID ? "verdictsInvalid"
                                                       : "testsMapInvalid";
}

static const char *const kFindingNames[] = {
    "missingVerdict",    "unknownPath",      "invalidVerdict",
    "unknownChangeItem", "duplicateVerdict", "noChangeItems"};

const char *spec_impact_finding_code_name(SpecImpactFindingCode c) {
  return kFindingNames[c];
}

/* ---- small JSON helpers ---------------------------------------------------
 */

static SomJson *js_str_or_null(const char *s) {
  return s == NULL ? som_json_new_null() : som_json_new_str(s);
}

static SomJson *js_strs(const SomStrList *l) {
  SomJson *a = som_json_new_array();
  for (size_t i = 0; i < l->len; i++)
    som_json_array_push(a, som_json_new_str(l->items[i]));
  return a;
}

/* ---- refusals --------------------------------------------------------------
 */

void spec_impact_set_refusal_free(SpecImpactSetRefusal *r) {
  if (r == NULL)
    return;
  free(r->message);
  r->message = NULL;
}

SomJson *spec_impact_set_refusal_to_json(const SpecImpactSetRefusal *r) {
  SomJson *o = som_json_new_object();
  som_json_object_put(
      o, "code", som_json_new_str(spec_impact_set_refusal_code_name(r->code)));
  som_json_object_put(o, "message", som_json_new_str(r->message));
  return o;
}

static int refuse(SpecImpactSetRefusal *r, SpecImpactSetRefusalCode code,
                  const char *lead, const char *why) {
  if (r != NULL) {
    SomBuf b;
    som_buf_init(&b);
    som_buf_puts(&b, lead);
    som_buf_puts(&b, why);
    r->code = code;
    r->message = som_buf_take(&b);
  }
  return 0;
}

/* The parse of `text`, or the refusal when it does not read. */
static int parse_or_refuse(const char *text, SpecEmbeddedParse *p,
                           SpecImpactSetRefusal *r,
                           SpecImpactSetRefusalCode code, const char *lead) {
  spec_embedded_parse_yaml(text, p);
  if (p->errors_len > 0) {
    char why[128];
    int line = p->errors[0].line;
    if (line > 0)
      snprintf(why, sizeof why, "the YAML does not parse at line %d", line);
    else
      snprintf(why, sizeof why, "the YAML does not parse");
    spec_embedded_parse_free(p);
    return refuse(r, code, lead, why);
  }
  return 1;
}

static int is_str_list(const SomJson *v) {
  if (v == NULL || v->type != SOM_JSON_ARRAY)
    return 0;
  for (size_t i = 0; i < v->as.array.len; i++) {
    if (v->as.array.items[i]->type != SOM_JSON_STR)
      return 0;
  }
  return 1;
}

static void str_list_of(const SomJson *v, SomStrList *out) {
  som_strlist_init(out);
  for (size_t i = 0; v != NULL && i < v->as.array.len; i++)
    som_strlist_push_copy(out, v->as.array.items[i]->as.str);
}

static int is_null(const SomJson *v) {
  return v == NULL || v->type == SOM_JSON_NULL;
}

/* ---- verdicts -------------------------------------------------------------
 */

void spec_impact_verdicts_free(SpecImpactVerdicts *v) {
  if (v == NULL)
    return;
  som_strlist_free(&v->change_items);
  for (size_t i = 0; i < v->verdicts_len; i++) {
    free(v->verdicts[i].path);
    free(v->verdicts[i].verdict);
    som_strlist_free(&v->verdicts[i].change_items);
    free(v->verdicts[i].reason);
  }
  free(v->verdicts);
  memset(v, 0, sizeof *v);
}

SomJson *spec_impact_verdicts_to_json(const SpecImpactVerdicts *v) {
  SomJson *o = som_json_new_object();
  som_json_object_put(o, "changeItems", js_strs(&v->change_items));
  SomJson *a = som_json_new_array();
  for (size_t i = 0; i < v->verdicts_len; i++) {
    const SpecImpactVerdict *e = &v->verdicts[i];
    SomJson *x = som_json_new_object();
    som_json_object_put(x, "path", som_json_new_str(e->path));
    som_json_object_put(x, "verdict", som_json_new_str(e->verdict));
    if (e->has_change_items)
      som_json_object_put(x, "changeItems", js_strs(&e->change_items));
    if (e->reason != NULL)
      som_json_object_put(x, "reason", som_json_new_str(e->reason));
    som_json_array_push(a, x);
  }
  som_json_object_put(o, "verdicts", a);
  return o;
}

int spec_impact_verdicts_read(const char *text, SpecImpactVerdicts *out,
                              SpecImpactSetRefusal *refusal) {
  static const char *lead = "the verdicts do not read: ";
  const SpecImpactSetRefusalCode code =
      SPEC_IMPACT_SET_REFUSAL_VERDICTS_INVALID;
  memset(out, 0, sizeof *out);
  som_strlist_init(&out->change_items);
  SpecEmbeddedParse p;
  if (!parse_or_refuse(text, &p, refusal, code, lead))
    return 0;
  const SomJson *value = p.value;
  int ok = 0;
  char why[160];
  if (value == NULL || value->type != SOM_JSON_OBJECT) {
    refuse(refusal, code, lead, "the file is no map");
    goto done;
  }
  const SomJson *items = som_json_get(value, "changeItems");
  if (!is_null(items) && !is_str_list(items)) {
    refuse(refusal, code, lead, "changeItems is no list of strings");
    goto done;
  }
  const SomJson *list = som_json_get(value, "verdicts");
  if (list == NULL || list->type != SOM_JSON_ARRAY) {
    refuse(refusal, code, lead, "verdicts is no list");
    goto done;
  }
  som_strlist_free(&out->change_items);
  str_list_of(is_null(items) ? NULL : items, &out->change_items);
  out->verdicts = calloc(list->as.array.len + 1, sizeof(SpecImpactVerdict));
  for (size_t i = 0; i < list->as.array.len; i++) {
    const SomJson *e = list->as.array.items[i];
    const SomJson *path = som_json_get(e, "path");
    const SomJson *verdict = som_json_get(e, "verdict");
    if (e->type != SOM_JSON_OBJECT || path == NULL ||
        path->type != SOM_JSON_STR || verdict == NULL ||
        verdict->type != SOM_JSON_STR) {
      snprintf(why, sizeof why, "verdict %zu has no path or no verdict", i + 1);
      refuse(refusal, code, lead, why);
      goto done;
    }
    const SomJson *reason = som_json_get(e, "reason");
    if (!is_null(reason) && reason->type != SOM_JSON_STR) {
      snprintf(why, sizeof why, "verdict %zu: reason is no text", i + 1);
      refuse(refusal, code, lead, why);
      goto done;
    }
    const SomJson *its = som_json_get(e, "changeItems");
    if (!is_null(its) && !is_str_list(its)) {
      snprintf(why, sizeof why,
               "verdict %zu: changeItems is no list of strings", i + 1);
      refuse(refusal, code, lead, why);
      goto done;
    }
    SpecImpactVerdict *v = &out->verdicts[out->verdicts_len++];
    v->path = som_strdup(path->as.str);
    v->verdict = som_strdup(verdict->as.str);
    v->has_change_items = !is_null(its);
    str_list_of(is_null(its) ? NULL : its, &v->change_items);
    v->reason = is_null(reason) ? NULL : som_strdup(reason->as.str);
  }
  ok = 1;
done:
  spec_embedded_parse_free(&p);
  if (!ok)
    spec_impact_verdicts_free(out);
  return ok;
}

/* ---- the test mapping -----------------------------------------------------
 */

void spec_impact_test_mapping_list_free(SpecImpactTestMappingList *l) {
  if (l == NULL)
    return;
  for (size_t i = 0; i < l->len; i++) {
    free(l->items[i].test);
    som_strlist_free(&l->items[i].sections);
  }
  free(l->items);
  l->items = NULL;
  l->len = 0;
}

int spec_read_impact_tests_map(const char *text, SpecImpactTestMappingList *out,
                               SpecImpactSetRefusal *refusal) {
  static const char *lead = "the test mapping does not read: ";
  const SpecImpactSetRefusalCode code =
      SPEC_IMPACT_SET_REFUSAL_TESTS_MAP_INVALID;
  out->items = NULL;
  out->len = 0;
  SpecEmbeddedParse p;
  if (!parse_or_refuse(text, &p, refusal, code, lead))
    return 0;
  const SomJson *value = p.value;
  const SomJson *tests = som_json_get(value, "tests");
  int ok = 0;
  if (value == NULL || value->type != SOM_JSON_OBJECT || tests == NULL ||
      tests->type != SOM_JSON_ARRAY) {
    refuse(refusal, code, lead, "it has no tests list");
    goto done;
  }
  out->items = calloc(tests->as.array.len + 1, sizeof(SpecImpactTestMapping));
  for (size_t i = 0; i < tests->as.array.len; i++) {
    const SomJson *e = tests->as.array.items[i];
    const SomJson *t = som_json_get(e, "test");
    const SomJson *s = som_json_get(e, "sections");
    if (e->type != SOM_JSON_OBJECT || t == NULL || t->type != SOM_JSON_STR ||
        !is_str_list(s)) {
      refuse(refusal, code, lead, "a test has no name or no list of sections");
      goto done;
    }
    SpecImpactTestMapping *m = &out->items[out->len++];
    m->test = som_strdup(t->as.str);
    str_list_of(s, &m->sections);
  }
  ok = 1;
done:
  spec_embedded_parse_free(&p);
  if (!ok)
    spec_impact_test_mapping_list_free(out);
  return ok;
}

/* ---- the set
 * ------------------------------------------------------------------ */

void spec_impact_set_free(SpecImpactSet *s) {
  if (s == NULL)
    return;
  for (size_t i = 0; i < s->findings_len; i++) {
    free(s->findings[i].path);
    som_strlist_free(&s->findings[i].change_items);
    free(s->findings[i].message);
  }
  free(s->findings);
  som_json_free(s->data);
  memset(s, 0, sizeof *s);
}

SomJson *spec_impact_set_to_json(const SpecImpactSet *s) {
  SomJson *o = som_json_new_object();
  SomJson *a = som_json_new_array();
  for (size_t i = 0; i < s->findings_len; i++) {
    const SpecImpactFinding *f = &s->findings[i];
    SomJson *x = som_json_new_object();
    som_json_object_put(
        x, "code", som_json_new_str(spec_impact_finding_code_name(f->code)));
    som_json_object_put(x, "path", js_str_or_null(f->path));
    som_json_object_put(x, "changeItems", js_strs(&f->change_items));
    som_json_object_put(x, "message", som_json_new_str(f->message));
    som_json_array_push(a, x);
  }
  som_json_object_put(o, "findings", a);
  som_json_object_put(o, "set",
                      s->data == NULL ? som_json_new_null()
                                      : som_json_clone(s->data));
  return o;
}

/* Whether the path `section` holds `path`: the path itself, a path below it,
 * or (a list) one of its items and below. */
static int covers(const char *section, const char *path) {
  size_t n = strlen(section);
  if (strncmp(path, section, n) != 0)
    return 0;
  if (path[n] == '\0' || path[n] == '/')
    return 1;
  if (path[n] != '-')
    return 0;
  size_t k = n + 1, start = k;
  while (path[k] >= '0' && path[k] <= '9')
    k++;
  return k > start && (path[k] == '\0' || path[k] == '/');
}

char *spec_codespecs_ir_document(const CodeSpecsArea *area) {
  const char *id = area->canonical_id;
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, area->code);
  som_buf_putc(&b, '_');
  for (size_t i = 0; id[i] != '\0'; i++) {
    char ch = id[i];
    if (i > 0 && ch >= 'A' && ch <= 'Z') {
      char prev = id[i - 1];
      if ((prev >= 'a' && prev <= 'z') || (prev >= '0' && prev <= '9'))
        som_buf_putc(&b, '_');
    }
    som_buf_putc(&b, (char)tolower((unsigned char)ch));
  }
  som_buf_puts(&b, ".ir.yaml");
  return som_buf_take(&b);
}

typedef struct {
  const SpecImpactRow *row;
  const char *root;
  int *verdicts; /* per change item: a SpecImpactVerdictKind, or -1 */
} Row;

/* The last segment of the row's chain. */
static const char *own_id(const Row *r) {
  const char *c = r->row->chain;
  const char *last = c;
  for (const char *p = strstr(c, " > "); p != NULL; p = strstr(p + 1, " > "))
    last = p + 3;
  return last;
}

static int identified(const Row *r) {
  return r->row->kind == SPEC_IMPACT_ROW_ITEM ||
         r->row->kind == SPEC_IMPACT_ROW_ROOT;
}

typedef struct {
  const SpecImpactVerdict *v;
  SpecImpactVerdictKind kind;
  const SomStrList *its;
} Valid;

/* A list of row pointers. */
typedef struct {
  Row **items;
  size_t len, cap;
} RowList;

static void rl_push(RowList *l, Row *r) {
  if (l->len == l->cap) {
    l->cap = l->cap ? l->cap * 2 : 8;
    l->items = realloc(l->items, l->cap * sizeof(Row *));
  }
  l->items[l->len++] = r;
}

static int rl_has(const RowList *l, const Row *r) {
  for (size_t i = 0; i < l->len; i++) {
    if (l->items[i] == r)
      return 1;
  }
  return 0;
}

/* A map from a key (area code, test, code place) to its rows, in order. */
typedef struct {
  SomStrList keys;
  RowList *rows;
} KeyRows;

static RowList *kr_get(KeyRows *m, const char *key, int create) {
  for (size_t i = 0; i < m->keys.len; i++) {
    if (strcmp(m->keys.items[i], key) == 0)
      return &m->rows[i];
  }
  if (!create)
    return NULL;
  som_strlist_push_copy(&m->keys, key);
  m->rows = realloc(m->rows, m->keys.len * sizeof(RowList));
  memset(&m->rows[m->keys.len - 1], 0, sizeof(RowList));
  return &m->rows[m->keys.len - 1];
}

static void kr_free(KeyRows *m) {
  for (size_t i = 0; i < m->keys.len; i++)
    free(m->rows[i].items);
  free(m->rows);
  som_strlist_free(&m->keys);
}

static void add_finding(SpecImpactSet *s, size_t *cap,
                        SpecImpactFindingCode code, const char *path,
                        const SomStrList *items, char *message) {
  if (s->findings_len == *cap) {
    *cap = *cap ? *cap * 2 : 8;
    s->findings = realloc(s->findings, *cap * sizeof(SpecImpactFinding));
  }
  SpecImpactFinding *f = &s->findings[s->findings_len++];
  f->code = code;
  f->path = path == NULL ? NULL : som_strdup(path);
  som_strlist_init(&f->change_items);
  if (items != NULL)
    som_strlist_copy(&f->change_items, items);
  f->message = message;
}

static char *fmt2(const char *a, const char *b, const char *c, const char *d,
                  const char *e) {
  SomBuf x;
  som_buf_init(&x);
  som_buf_puts(&x, a);
  som_buf_puts(&x, b);
  if (c != NULL)
    som_buf_puts(&x, c);
  if (d != NULL)
    som_buf_puts(&x, d);
  if (e != NULL)
    som_buf_puts(&x, e);
  return som_buf_take(&x);
}

/* The items of `r` with verdict `kind`, in `items` order. */
static void items_with(const Row *r, int kind, const SomStrList *items,
                       SomStrList *out) {
  som_strlist_init(out);
  for (size_t i = 0; i < items->len; i++) {
    if (r->verdicts[i] == kind)
      som_strlist_push_copy(out, items->items[i]);
  }
}

static int has_kind(const Row *r, int kind, size_t n) {
  for (size_t i = 0; i < n; i++) {
    if (r->verdicts[i] == kind)
      return 1;
  }
  return 0;
}

static void row_items(const Row *r, const SomStrList *items, SomStrList *out) {
  items_with(r, SPEC_IMPACT_VERDICT_AFFECTED, items, out);
  if (out->len == 0) {
    som_strlist_free(out);
    items_with(r, SPEC_IMPACT_VERDICT_NEEDED, items, out);
  }
}

static SomJson *row_json(const Row *r, const SomStrList *items) {
  SomJson *o = som_json_new_object();
  som_json_object_put(o, "path", som_json_new_str(r->row->path));
  som_json_object_put(o, "root", som_json_new_str(r->root));
  som_json_object_put(o, "chain", som_json_new_str(r->row->chain));
  som_json_object_put(
      o, "kind", som_json_new_str(spec_impact_row_kind_name(r->row->kind)));
  som_json_object_put(
      o, "routing",
      som_json_new_str(spec_codespecs_verdict_name(r->row->routing)));
  som_json_object_put(o, "routingValues", js_strs(&r->row->routing_values));
  SomStrList its;
  row_items(r, items, &its);
  som_json_object_put(o, "changeItems", js_strs(&its));
  som_strlist_free(&its);
  return o;
}

static SomJson *paths_of(const RowList *hit, const RowList *among) {
  SomJson *a = som_json_new_array();
  for (size_t i = 0; i < among->len; i++) {
    if (rl_has(hit, among->items[i]))
      som_json_array_push(a, som_json_new_str(among->items[i]->row->path));
  }
  return a;
}

static SomJson *items_of(const RowList *hit, const SomStrList *items) {
  SomJson *a = som_json_new_array();
  for (size_t i = 0; i < items->len; i++) {
    int any = 0;
    for (size_t k = 0; k < hit->len && !any; k++) {
      SomStrList its;
      row_items(hit->items[k], items, &its);
      any = som_strlist_contains(&its, items->items[i]);
      som_strlist_free(&its);
    }
    if (any)
      som_json_array_push(a, som_json_new_str(items->items[i]));
  }
  return a;
}

/* A value as Dart's string interpolation prints it. */
static void dart_text_into(SomBuf *b, const SomJson *v) {
  if (is_null(v)) {
    som_buf_puts(b, "null");
  } else if (v->type == SOM_JSON_STR) {
    som_buf_puts(b, v->as.str);
  } else if (v->type == SOM_JSON_BOOL) {
    som_buf_puts(b, v->as.boolean ? "true" : "false");
  } else {
    char *t = spec_json_encode(v);
    som_buf_puts(b, t);
    free(t);
  }
}

static SomJson *clone_or_null(const SomJson *v) {
  return v == NULL ? som_json_new_null() : som_json_clone(v);
}

/* The row of `path`, else of its nearest ancestor path. */
static Row *section_of(Row *rows, size_t n, const char *path) {
  char *p = som_strdup(path);
  Row *found = NULL;
  while (found == NULL) {
    for (size_t i = 0; i < n; i++) {
      if (strcmp(rows[i].row->path, p) == 0) {
        found = &rows[i];
        break;
      }
    }
    if (found != NULL)
      break;
    char *slash = strrchr(p, '/');
    if (slash == NULL || slash == p)
      break;
    *slash = '\0';
  }
  free(p);
  return found;
}

/* Whether any row of `hit` gives change item `i` affected or needed. */
static int touches(const RowList *hit, size_t i) {
  for (size_t k = 0; k < hit->len; k++) {
    int v = hit->items[k]->verdicts[i];
    if (v == SPEC_IMPACT_VERDICT_AFFECTED || v == SPEC_IMPACT_VERDICT_NEEDED)
      return 1;
  }
  return 0;
}

void spec_impact_set(const SpecImpactSetInput *in, SpecImpactSet *out) {
  memset(out, 0, sizeof *out);
  size_t fcap = 0;
  const SpecImpactVerdicts *verdicts = in->verdicts;
  size_t nrows = 0;
  for (size_t w = 0; w < in->walk->roots_len; w++)
    nrows += in->walk->roots[w].rows_len;
  Row *rows = calloc(nrows + 1, sizeof(Row));
  size_t k = 0;
  for (size_t w = 0; w < in->walk->roots_len; w++) {
    const SpecImpactRootWalk *rw = &in->walk->roots[w];
    for (size_t r = 0; r < rw->rows_len; r++) {
      rows[k].row = &rw->rows[r];
      rows[k].root = rw->section_id;
      k++;
    }
  }

  /* 1. The verdicts. */
  SomStrList items;
  som_strlist_init(&items);
  som_strlist_copy(&items, &verdicts->change_items);
  if (items.len == 0) {
    for (size_t i = 0; i < verdicts->verdicts_len; i++) {
      const SpecImpactVerdict *v = &verdicts->verdicts[i];
      for (size_t j = 0; v->has_change_items && j < v->change_items.len; j++) {
        if (!som_strlist_contains(&items, v->change_items.items[j]))
          som_strlist_push_copy(&items, v->change_items.items[j]);
      }
    }
  }
  for (size_t r = 0; r < nrows; r++) {
    rows[r].verdicts = malloc((items.len + 1) * sizeof(int));
    for (size_t i = 0; i < items.len; i++)
      rows[r].verdicts[i] = -1;
  }
  if (items.len == 0) {
    add_finding(out, &fcap, SPEC_IMPACT_FINDING_NO_CHANGE_ITEMS, NULL, NULL,
                som_strdup("the verdicts judge no change item"));
  }
  Valid *valid = calloc(verdicts->verdicts_len + 1, sizeof(Valid));
  size_t valid_len = 0;
  SomStrList seen_paths;
  som_strlist_init(&seen_paths);
  SomStrList *seen_items =
      calloc(verdicts->verdicts_len + 1, sizeof(SomStrList));
  for (size_t vi = 0; vi < verdicts->verdicts_len; vi++) {
    const SpecImpactVerdict *v = &verdicts->verdicts[vi];
    int kind = -1;
    for (int kk = 0; kk < 3; kk++) {
      if (strcmp(kVerdictNames[kk], v->verdict) == 0)
        kind = kk;
    }
    const SomStrList *its = v->has_change_items ? &v->change_items : &items;
    int ok = 1;
    int known = 0;
    for (size_t r = 0; r < nrows && !known; r++)
      known = strcmp(rows[r].row->path, v->path) == 0;
    if (!known) {
      add_finding(
          out, &fcap, SPEC_IMPACT_FINDING_UNKNOWN_PATH, v->path, its,
          fmt2("the walk holds no section ", v->path, NULL, NULL, NULL));
      ok = 0;
    }
    if (kind < 0) {
      add_finding(out, &fcap, SPEC_IMPACT_FINDING_INVALID_VERDICT, v->path, its,
                  fmt2("\"", v->verdict,
                       "\" is none of affected, needed, unaffected", NULL,
                       NULL));
      ok = 0;
    }
    SomStrList unknown;
    som_strlist_init(&unknown);
    for (size_t j = 0; j < its->len; j++) {
      if (!som_strlist_contains(&items, its->items[j]))
        som_strlist_push_copy(&unknown, its->items[j]);
    }
    if (unknown.len > 0) {
      char *names = som_strlist_join(&unknown, ", ");
      add_finding(out, &fcap, SPEC_IMPACT_FINDING_UNKNOWN_CHANGE_ITEM, v->path,
                  &unknown,
                  fmt2("the verdict on ", v->path, " names ", names,
                       ", which the file does not judge"));
      free(names);
      ok = 0;
    }
    som_strlist_free(&unknown);
    size_t si = 0;
    for (; si < seen_paths.len; si++) {
      if (strcmp(seen_paths.items[si], v->path) == 0)
        break;
    }
    if (si == seen_paths.len) {
      som_strlist_push_copy(&seen_paths, v->path);
      som_strlist_init(&seen_items[si]);
    }
    SomStrList twice;
    som_strlist_init(&twice);
    for (size_t j = 0; j < its->len; j++) {
      if (som_strlist_contains(&seen_items[si], its->items[j]))
        som_strlist_push_copy(&twice, its->items[j]);
    }
    for (size_t j = 0; j < its->len; j++) {
      if (!som_strlist_contains(&seen_items[si], its->items[j]))
        som_strlist_push_copy(&seen_items[si], its->items[j]);
    }
    if (twice.len > 0) {
      char *names = som_strlist_join(&twice, ", ");
      add_finding(out, &fcap, SPEC_IMPACT_FINDING_DUPLICATE_VERDICT, v->path,
                  &twice,
                  fmt2(v->path, " has two verdicts for ", names, NULL, NULL));
      free(names);
      ok = 0;
    }
    som_strlist_free(&twice);
    if (ok) {
      valid[valid_len].v = v;
      valid[valid_len].kind = (SpecImpactVerdictKind)kind;
      valid[valid_len].its = its;
      valid_len++;
    }
  }
  for (size_t i = 0; i < seen_paths.len; i++)
    som_strlist_free(&seen_items[i]);
  free(seen_items);
  som_strlist_free(&seen_paths);

  SomStrList missing;
  som_strlist_init(&missing);
  for (size_t r = 0; r < nrows; r++) {
    Row *row = &rows[r];
    SomStrList lacking;
    som_strlist_init(&lacking);
    for (size_t i = 0; i < items.len; i++) {
      const Valid *best = NULL;
      for (size_t e = 0; e < valid_len; e++) {
        if (!som_strlist_contains(valid[e].its, items.items[i]) ||
            !covers(valid[e].v->path, row->row->path))
          continue;
        if (best == NULL || strlen(valid[e].v->path) > strlen(best->v->path))
          best = &valid[e];
      }
      if (best == NULL)
        som_strlist_push_copy(&lacking, items.items[i]);
      else
        row->verdicts[i] = (int)best->kind;
    }
    int under = 0;
    for (size_t m = 0; m < missing.len && !under; m++)
      under = covers(missing.items[m], row->row->path);
    if (lacking.len > 0 && !under) {
      som_strlist_push_copy(&missing, row->row->path);
      char *names = som_strlist_join(&lacking, ", ");
      add_finding(out, &fcap, SPEC_IMPACT_FINDING_MISSING_VERDICT,
                  row->row->path, &lacking,
                  fmt2(row->row->path,
                       " and the sections below it have no verdict for ", names,
                       NULL, NULL));
      free(names);
    }
    som_strlist_free(&lacking);
  }
  som_strlist_free(&missing);
  if (out->findings_len > 0)
    goto cleanup;

  /* 2. Written and relied on. */
  RowList written = {0}, relied = {0}, scoped = {0};
  for (size_t r = 0; r < nrows; r++) {
    if (has_kind(&rows[r], SPEC_IMPACT_VERDICT_AFFECTED, items.len))
      rl_push(&written, &rows[r]);
  }
  for (size_t r = 0; r < nrows; r++) {
    if (!has_kind(&rows[r], SPEC_IMPACT_VERDICT_AFFECTED, items.len) &&
        has_kind(&rows[r], SPEC_IMPACT_VERDICT_NEEDED, items.len))
      rl_push(&relied, &rows[r]);
  }
  /* scoped: keyed by path, in first-insertion order, last row winning. */
  for (int pass = 0; pass < 2; pass++) {
    const RowList *src = pass == 0 ? &written : &relied;
    for (size_t i = 0; i < src->len; i++) {
      size_t j = 0;
      for (; j < scoped.len; j++) {
        if (strcmp(scoped.items[j]->row->path, src->items[i]->row->path) == 0)
          break;
      }
      if (j < scoped.len)
        scoped.items[j] = src->items[i];
      else
        rl_push(&scoped, src->items[i]);
    }
  }

  /* 3. Areas. */
  KeyRows area_rows = {0};
  som_strlist_init(&area_rows.keys);
  for (size_t s = 0; s < scoped.len; s++) {
    Row *r = scoped.items[s];
    if (r->row->routing != CODESPECS_VERDICT_FEEDS_CODE)
      continue;
    for (size_t p = 0; p < r->row->routing_values.len; p++) {
      for (size_t a = 0; a < in->catalog->areas_len; a++) {
        const CodeSpecsArea *area = &in->catalog->areas[a];
        if (strcmp(area->part, r->row->routing_values.items[p]) == 0) {
          RowList *l = kr_get(&area_rows, area->code, 1);
          if (!rl_has(l, r))
            rl_push(l, r);
        }
      }
    }
  }
  /* entryRows: every extract entry with its section row, in order. */
  size_t n_entries = 0;
  for (size_t x = 0; in->has_extracts && x < in->extracts_len; x++)
    n_entries += in->extracts[x].entries_len;
  const CodeSpecsExtractEntry **entries =
      calloc(n_entries + 1, sizeof(CodeSpecsExtractEntry *));
  Row **entry_rows = calloc(n_entries + 1, sizeof(Row *));
  size_t ne = 0;
  for (size_t x = 0; in->has_extracts && x < in->extracts_len; x++) {
    const CodeSpecsExtract *ex = &in->extracts[x];
    for (size_t e = 0; e < ex->entries_len; e++) {
      Row *r = section_of(rows, nrows, ex->entries[e].path);
      if (r == NULL)
        continue;
      entries[ne] = &ex->entries[e];
      entry_rows[ne] = r;
      ne++;
      int in_scope = 0;
      for (size_t s = 0; s < scoped.len && !in_scope; s++)
        in_scope = strcmp(scoped.items[s]->row->path, r->row->path) == 0;
      if (in_scope) {
        RowList *l = kr_get(&area_rows, ex->area->code, 1);
        if (!rl_has(l, r))
          rl_push(l, r);
      }
    }
  }

  SomJson *areas = som_json_new_array();
  for (size_t a = 0; a < in->catalog->areas_len; a++) {
    const CodeSpecsArea *area = &in->catalog->areas[a];
    RowList *hit = kr_get(&area_rows, area->code, 0);
    if (hit == NULL)
      continue;
    SomJson *o = som_json_new_object();
    som_json_object_put(o, "area", som_json_new_str(area->code));
    som_json_object_put(o, "part", som_json_new_str(area->part));
    char *ir = spec_codespecs_ir_document(area);
    char *irp = fmt2("irspecs/", ir, NULL, NULL, NULL);
    som_json_object_put(o, "ir", som_json_new_str(irp));
    free(ir);
    free(irp);
    som_json_object_put(o, "written", paths_of(hit, &written));
    som_json_object_put(o, "reliedOn", paths_of(hit, &relied));
    som_json_object_put(o, "changeItems", items_of(hit, &items));
    som_json_array_push(areas, o);
  }

  /* 4. Tests. */
  SomJson *test_list = som_json_new_array();
  KeyRows test_rows = {0};
  som_strlist_init(&test_rows.keys);
  for (size_t t = 0; in->tests != NULL && t < in->tests->len; t++) {
    const SpecImpactTestMapping *m = &in->tests->items[t];
    RowList hit = {0};
    for (size_t s = 0; s < scoped.len; s++) {
      Row *r = scoped.items[s];
      int any = 0;
      for (size_t j = 0; j < m->sections.len && !any; j++) {
        const char *sec = m->sections.items[j];
        any = covers(sec, r->row->path) ||
              (identified(r) && strcmp(own_id(r), sec) == 0);
      }
      if (any)
        rl_push(&hit, r);
    }
    if (hit.len == 0) {
      free(hit.items);
      continue;
    }
    RowList *slot = kr_get(&test_rows, m->test, 1);
    free(slot->items);
    *slot = hit;
    SomJson *o = som_json_new_object();
    som_json_object_put(o, "test", som_json_new_str(m->test));
    som_json_object_put(o, "written", paths_of(&hit, &written));
    som_json_object_put(o, "reliedOn", paths_of(&hit, &relied));
    som_json_object_put(o, "changeItems", items_of(&hit, &items));
    som_json_array_push(test_list, o);
  }

  /* 5. Code. */
  SomJson *code_list = som_json_new_array();
  KeyRows code_rows = {0};
  som_strlist_init(&code_rows.keys);
  const SomJson *decls = som_json_get(in->backlinks, "declarations");
  for (size_t di = 0; decls != NULL && decls->type == SOM_JSON_ARRAY &&
                      di < decls->as.array.len;
       di++) {
    const SomJson *d = decls->as.array.items[di];
    SomStrList tokens;
    som_strlist_init(&tokens);
    const SomJson *tl = som_json_get(d, "tokens");
    for (size_t t = 0;
         tl != NULL && tl->type == SOM_JSON_ARRAY && t < tl->as.array.len;
         t++) {
      SomBuf b;
      som_buf_init(&b);
      dart_text_into(&b, tl->as.array.items[t]);
      som_strlist_push(&tokens, som_buf_take(&b));
    }
    RowList hit = {0};
    for (size_t e = 0; e < ne; e++) {
      Row *r = entry_rows[e];
      int in_scope = 0;
      for (size_t s = 0; s < scoped.len && !in_scope; s++)
        in_scope = scoped.items[s] == r ||
                   strcmp(scoped.items[s]->row->path, r->row->path) == 0;
      if (!in_scope || rl_has(&hit, r))
        continue;
      if ((entries[e]->section_id != NULL &&
           som_strlist_contains(&tokens, entries[e]->section_id)) ||
          (entries[e]->instance_id != NULL &&
           som_strlist_contains(&tokens, entries[e]->instance_id)))
        rl_push(&hit, r);
    }
    for (size_t s = 0; s < scoped.len; s++) {
      Row *r = scoped.items[s];
      if (identified(r) && som_strlist_contains(&tokens, own_id(r)) &&
          !rl_has(&hit, r))
        rl_push(&hit, r);
    }
    som_strlist_free(&tokens);
    if (hit.len == 0) {
      free(hit.items);
      continue;
    }
    SomBuf pb;
    som_buf_init(&pb);
    dart_text_into(&pb, som_json_get(d, "file"));
    som_buf_putc(&pb, ':');
    dart_text_into(&pb, som_json_get(d, "line"));
    char *place = som_buf_take(&pb);
    RowList *slot = kr_get(&code_rows, place, 1);
    free(slot->items);
    *slot = hit;
    free(place);
    SomJson *o = som_json_new_object();
    som_json_object_put(o, "locus", clone_or_null(som_json_get(d, "locus")));
    som_json_object_put(o, "package",
                        clone_or_null(som_json_get(d, "package")));
    som_json_object_put(o, "name", clone_or_null(som_json_get(d, "name")));
    som_json_object_put(o, "file", clone_or_null(som_json_get(d, "file")));
    som_json_object_put(o, "line", clone_or_null(som_json_get(d, "line")));
    som_json_object_put(o, "written", paths_of(&hit, &written));
    som_json_object_put(o, "reliedOn", paths_of(&hit, &relied));
    som_json_object_put(o, "changeItems", items_of(&hit, &items));
    som_json_array_push(code_list, o);
  }

  /* 6. Per change item. */
  SomJson *by_item = som_json_new_object();
  for (size_t i = 0; i < items.len; i++) {
    SomJson *o = som_json_new_object();
    SomJson *w = som_json_new_array(), *rl = som_json_new_array();
    for (size_t r = 0; r < nrows; r++) {
      if (rows[r].verdicts[i] == SPEC_IMPACT_VERDICT_AFFECTED)
        som_json_array_push(w, som_json_new_str(rows[r].row->path));
      if (rows[r].verdicts[i] == SPEC_IMPACT_VERDICT_NEEDED)
        som_json_array_push(rl, som_json_new_str(rows[r].row->path));
    }
    som_json_object_put(o, "written", w);
    som_json_object_put(o, "reliedOn", rl);
    SomJson *ar = som_json_new_array();
    for (size_t a = 0; a < in->catalog->areas_len; a++) {
      RowList *hit = kr_get(&area_rows, in->catalog->areas[a].code, 0);
      if (hit != NULL && touches(hit, i))
        som_json_array_push(ar, som_json_new_str(in->catalog->areas[a].code));
    }
    som_json_object_put(o, "areas", ar);
    SomJson *ts = som_json_new_array();
    for (size_t t = 0; t < test_rows.keys.len; t++) {
      if (touches(&test_rows.rows[t], i))
        som_json_array_push(ts, som_json_new_str(test_rows.keys.items[t]));
    }
    som_json_object_put(o, "tests", ts);
    SomJson *cs = som_json_new_array();
    for (size_t t = 0; t < code_rows.keys.len; t++) {
      if (touches(&code_rows.rows[t], i))
        som_json_array_push(cs, som_json_new_str(code_rows.keys.items[t]));
    }
    som_json_object_put(o, "code", cs);
    som_json_object_put(by_item, items.items[i], o);
  }

  /* 7. The size measure. */
  SomStrList subtrees, documents;
  som_strlist_init(&subtrees);
  som_strlist_init(&documents);
  for (size_t e = 0; e < valid_len; e++) {
    if (valid[e].kind == SPEC_IMPACT_VERDICT_AFFECTED &&
        !som_strlist_contains(&subtrees, valid[e].v->path))
      som_strlist_push_copy(&subtrees, valid[e].v->path);
  }
  for (size_t i = 0; i < written.len; i++) {
    if (!som_strlist_contains(&documents, written.items[i]->root))
      som_strlist_push_copy(&documents, written.items[i]->root);
  }
  SomJson *new_docs = som_json_new_array();
  for (size_t d = 0; d < documents.len; d++) {
    int absent = 0;
    for (size_t w = 0; w < in->walk->roots_len; w++) {
      if (!in->walk->roots[w].present &&
          strcmp(in->walk->roots[w].section_id, documents.items[d]) == 0)
        absent = 1;
    }
    if (absent)
      som_json_array_push(new_docs, som_json_new_str(documents.items[d]));
  }

  SomJson *data = som_json_new_object();
  som_json_object_put(data, "format", som_json_new_str(SPEC_IMPACT_SET_FORMAT));
  som_json_object_put(data, "formatVersion",
                      som_json_new_int(SPEC_IMPACT_SET_FORMAT_VERSION));
  som_json_object_put(data, "product", js_str_or_null(in->product));
  som_json_object_put(data, "version", js_str_or_null(in->version));
  som_json_object_put(data, "changeItems", js_strs(&items));
  SomJson *wj = som_json_new_array(), *rj = som_json_new_array();
  for (size_t i = 0; i < written.len; i++)
    som_json_array_push(wj, row_json(written.items[i], &items));
  for (size_t i = 0; i < relied.len; i++)
    som_json_array_push(rj, row_json(relied.items[i], &items));
  som_json_object_put(data, "written", wj);
  som_json_object_put(data, "reliedOn", rj);
  som_json_object_put(data, "areas", areas);
  som_json_object_put(data, "tests", test_list);
  som_json_object_put(data, "code", code_list);
  som_json_object_put(data, "byChangeItem", by_item);
  SomJson *measure = som_json_new_object();
  som_json_object_put(measure, "subtrees",
                      som_json_new_int((long long)subtrees.len));
  som_json_object_put(measure, "subtreePaths", js_strs(&subtrees));
  som_json_object_put(measure, "sections",
                      som_json_new_int((long long)written.len));
  som_json_object_put(measure, "documents", js_strs(&documents));
  som_json_object_put(measure, "newDocuments", new_docs);
  som_json_object_put(data, "measure", measure);
  SomJson *notes = som_json_new_array();
  if (!in->has_extracts)
    som_json_array_push(
        notes,
        som_json_new_str(
            "no CodeSpecs extracts: the areas come from the walk's routing "
            "only"));
  if (in->tests == NULL)
    som_json_array_push(
        notes, som_json_new_str("no test mapping: the tests are left empty"));
  if (in->backlinks == NULL)
    som_json_array_push(
        notes, som_json_new_str("no back-link index: the code is left empty"));
  som_json_object_put(data, "notes", notes);
  out->data = data;

  som_strlist_free(&subtrees);
  som_strlist_free(&documents);
  kr_free(&area_rows);
  kr_free(&test_rows);
  kr_free(&code_rows);
  free(entries);
  free(entry_rows);
  free(written.items);
  free(relied.items);
  free(scoped.items);
cleanup:
  free(valid);
  for (size_t r = 0; r < nrows; r++)
    free(rows[r].verdicts);
  free(rows);
  som_strlist_free(&items);
}

/* ---- evaluation.md ----------------------------------------------------------
 */

static char *cell(const char *s) {
  SomBuf b;
  som_buf_init(&b);
  for (const char *p = s; *p; p++) {
    if (*p == '|')
      som_buf_puts(&b, "\\|");
    else if (*p == '\n')
      som_buf_putc(&b, ' ');
    else
      som_buf_putc(&b, *p);
  }
  return som_buf_take(&b);
}

static void json_strings(const SomJson *a, SomStrList *out) {
  som_strlist_init(out);
  for (size_t i = 0; a != NULL && i < som_json_array_len(a); i++) {
    const char *s = som_json_as_str(som_json_array_at(a, i));
    som_strlist_push_copy(out, s == NULL ? "" : s);
  }
}

static void put_joined(SomBuf *b, const SomJson *a, const char *empty) {
  SomStrList l;
  json_strings(a, &l);
  if (l.len == 0) {
    som_buf_puts(b, empty);
  } else {
    char *j = som_strlist_join(&l, ", ");
    som_buf_puts(b, j);
    free(j);
  }
  som_strlist_free(&l);
}

char *spec_impact_evaluation_markdown(const SpecImpactVerdicts *verdicts,
                                      const SpecImpactSet *set,
                                      const char *product,
                                      const char *version) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "# Impact Evaluation\n\n"
                   "Generated from `impact/verdicts.yaml`; edit the verdicts, "
                   "not this part. The evaluation of record follows it.\n\n");
  if (product != NULL || version != NULL) {
    SomBuf l;
    som_buf_init(&l);
    som_buf_puts(&l, "Release: ");
    som_buf_puts(&l, product ? product : "");
    som_buf_putc(&l, ' ');
    som_buf_puts(&l, version ? version : "");
    char *line = som_buf_take(&l);
    size_t n = strlen(line);
    while (n > 0 && isspace((unsigned char)line[n - 1]))
      line[--n] = '\0';
    som_buf_puts(&b, line);
    som_buf_putc(&b, '\n');
    free(line);
  }
  const SomJson *data = set->data;
  SomStrList items;
  if (data == NULL) {
    som_strlist_init(&items);
    som_strlist_copy(&items, &verdicts->change_items);
  } else {
    json_strings(som_json_get(data, "changeItems"), &items);
  }
  som_buf_puts(&b, "Change items: ");
  if (items.len == 0) {
    som_buf_puts(&b, "-");
  } else {
    char *j = som_strlist_join(&items, ", ");
    som_buf_puts(&b, j);
    free(j);
  }
  som_buf_puts(&b, "\n\n## Verdicts\n\n| Path | Verdict | Change items | "
                   "Reason |\n| --- | --- | --- | --- |\n");
  for (size_t i = 0; i < verdicts->verdicts_len; i++) {
    const SpecImpactVerdict *v = &verdicts->verdicts[i];
    char *cp = cell(v->path);
    char *c0 = fmt2("`", cp, "`", NULL, NULL);
    char *c1 = cell(v->verdict);
    char *c2 =
        som_strlist_join(v->has_change_items ? &v->change_items : &items, ", ");
    char *c3 = cell(v->reason ? v->reason : "");
    const char *cells[4] = {c0, c1, c2, c3};
    spec_markdown_table_put_row(&b, cells, 4);
    som_buf_putc(&b, '\n');
    free(cp);
    free(c0);
    free(c1);
    free(c2);
    free(c3);
  }
  if (data == NULL) {
    som_buf_puts(&b, "\n## Findings\n\nThe impact set is not written until "
                     "these are resolved.\n\n");
    for (size_t i = 0; i < set->findings_len; i++) {
      som_buf_puts(&b, "- `");
      som_buf_puts(&b, spec_impact_finding_code_name(set->findings[i].code));
      som_buf_puts(&b, "`: ");
      som_buf_puts(&b, set->findings[i].message);
      som_buf_putc(&b, '\n');
    }
    som_strlist_free(&items);
    return som_buf_take(&b);
  }
  const SomJson *by_item = som_json_get(data, "byChangeItem");
  som_buf_puts(&b, "\n## Per Change Item\n");
  for (size_t i = 0; i < items.len; i++) {
    const SomJson *e = som_json_get(by_item, items.items[i]);
    som_buf_puts(&b, "\n### ");
    som_buf_puts(&b, items.items[i]);
    som_buf_puts(&b, "\n\n- Written: ");
    som_buf_puti(&b, (long long)som_json_array_len(som_json_get(e, "written")));
    som_buf_puts(&b, " section(s)\n- Relied on: ");
    som_buf_puti(&b,
                 (long long)som_json_array_len(som_json_get(e, "reliedOn")));
    som_buf_puts(&b, " section(s)\n- CodeSpecs areas: ");
    put_joined(&b, som_json_get(e, "areas"), "-");
    som_buf_puts(&b, "\n- Tests: ");
    put_joined(&b, som_json_get(e, "tests"), "-");
    som_buf_puts(&b, "\n- Code: ");
    put_joined(&b, som_json_get(e, "code"), "-");
    som_buf_putc(&b, '\n');
  }
  const SomJson *m = som_json_get(data, "measure");
  long long n = 0;
  som_buf_puts(&b, "\n## Size Measure\n\n- Subtrees written: ");
  som_json_as_i64(som_json_get(m, "subtrees"), &n);
  som_buf_puti(&b, n);
  som_buf_puts(&b, " (the `affected` verdicts)\n- Sections written: ");
  som_json_as_i64(som_json_get(m, "sections"), &n);
  som_buf_puti(&b, n);
  som_buf_puts(&b, "\n- Documents written: ");
  put_joined(&b, som_json_get(m, "documents"), "none");
  som_buf_puts(&b, "\n- New documents: ");
  put_joined(&b, som_json_get(m, "newDocuments"), "none");
  som_buf_putc(&b, '\n');
  const SomJson *notes = som_json_get(data, "notes");
  if (som_json_array_len(notes) > 0) {
    som_buf_puts(&b, "\n## Notes\n\n");
    for (size_t i = 0; i < som_json_array_len(notes); i++) {
      som_buf_puts(&b, "- ");
      som_buf_puts(&b, som_json_as_str(som_json_array_at(notes, i)));
      som_buf_putc(&b, '\n');
    }
  }
  som_strlist_free(&items);
  return som_buf_take(&b);
}
