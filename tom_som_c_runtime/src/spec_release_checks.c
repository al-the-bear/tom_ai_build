/* spec_release_checks — see include/spec_release.h: the checks of a release's
 * `PRM` together with its set (`tom_specs_model_rules.md` §2.7, the seven
 * checks; `tom_specs_release_cycles.md` §RCY-PRM-CHK). A port of the C++
 * runtime's spec_release_checks.cpp. */
#include "spec_release.h"

#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "spec_change_items.h"
#include "spec_reflection.h"
#include "spec_section_id.h"

/* ---- small helpers ---------------------------------------------------------
 */

static int str_eq(const char *a, const char *b) {
  return a != NULL && b != NULL && strcmp(a, b) == 0;
}

static int is_empty(const char *s) { return s == NULL || s[0] == '\0'; }

static int one_of(const char *s, const char *const *set) {
  if (s == NULL)
    return 0;
  for (size_t i = 0; set[i] != NULL; i++) {
    if (strcmp(s, set[i]) == 0)
      return 1;
  }
  return 0;
}

static const char *const CHANGED_ITEM_STATUSES[] = {"specified", "realized",
                                                    "delivered", NULL};
static const char *const LEFT_ITEM_STATUSES[] = {"dropped", "moved", NULL};
static const char *const CODE_ONLY_ROOT_CAUSES[] = {"f1TestNotDerived",
                                                    "f2TestWrong", NULL};
static const char *const FEATURE_REGISTRY[] = {"FPE", NULL};
static const char *const REQUIREMENT_REGISTRIES[] = {"FRE", "TERQ", "SECRQ",
                                                     "ORRQ", NULL};
static const char *const STAGE_REGISTRY[] = {"STAGE", NULL};
/* The deferred scope register of the Blueprint. */
static const char *const DEFERRED_REGISTRY[] = {"DFSCP", NULL};
static const char *const SHARED_SECTION_REGISTRY[] = {"SHSEC", NULL};

static char *fmt(const char *f, ...) {
  va_list ap;
  va_start(ap, f);
  int n = vsnprintf(NULL, 0, f, ap);
  va_end(ap);
  char *out = malloc((size_t)n + 1);
  va_start(ap, f);
  vsnprintf(out, (size_t)n + 1, f, ap);
  va_end(ap);
  return out;
}

static char *join_comma(const char *const *v) {
  SomBuf b;
  som_buf_init(&b);
  for (size_t i = 0; v[i] != NULL; i++) {
    if (i > 0)
      som_buf_puts(&b, ", ");
    som_buf_puts(&b, v[i]);
  }
  return som_buf_take(&b);
}

/* The `YYYY-MM-DD` an ISO 8601 date or date-time starts with, or NULL.
 * Owned. */
static char *date_of(const char *v) {
  if (v == NULL)
    return NULL;
  static const char shape[] = "dddd-dd-dd";
  for (size_t i = 0; i < 10; i++) {
    char c = v[i];
    if (c == '\0')
      return NULL;
    if (shape[i] == 'd' ? !(c >= '0' && c <= '9') : c != '-')
      return NULL;
  }
  return som_strdup_n(v, 10);
}

static char *trim_spaces(const char *s) {
  const char *a = s, *z = s + strlen(s);
  while (a < z && (*a == ' ' || *a == '\t' || *a == '\n' || *a == '\r'))
    a++;
  while (z > a &&
         (z[-1] == ' ' || z[-1] == '\t' || z[-1] == '\n' || z[-1] == '\r'))
    z--;
  return som_strdup_n(a, (size_t)(z - a));
}

/* ---- codes, JSON, the category table ---------------------------------------
 */

const char *spec_release_finding_code_name(SpecReleaseFindingCode code) {
  switch (code) {
  case SPEC_RELEASE_FINDING_PRM_REFERENCE:
    return "prmReference";
  case SPEC_RELEASE_FINDING_PRM_CATEGORY:
    return "prmCategory";
  case SPEC_RELEASE_FINDING_PRM_BLOCKED_FEATURE:
    return "prmBlockedFeature";
  case SPEC_RELEASE_FINDING_PRM_UNNAMED_CHANGE:
    return "prmUnnamedChange";
  case SPEC_RELEASE_FINDING_PRM_UNCHANGED_ITEM:
    return "prmUnchangedItem";
  case SPEC_RELEASE_FINDING_PRM_DEFECT_DETAIL:
    return "prmDefectDetail";
  case SPEC_RELEASE_FINDING_PRM_CLARIFICATION_ORIGIN:
    return "prmClarificationOrigin";
  case SPEC_RELEASE_FINDING_PRM_DELIVERY:
    return "prmDelivery";
  case SPEC_RELEASE_FINDING_PRM_VERSION:
    return "prmVersion";
  case SPEC_RELEASE_FINDING_PRM_BASE:
    return "prmBase";
  case SPEC_RELEASE_FINDING_PRM_LINE_IN_WORK:
    return "prmLineInWork";
  }
  return "";
}

static void put_json(SomBuf *b, const char *key, const char *v, int first) {
  if (!first)
    som_buf_putc(b, ',');
  som_buf_putc(b, '"');
  som_buf_puts(b, key);
  som_buf_puts(b, "\":");
  if (v == NULL) {
    som_buf_puts(b, "null");
  } else {
    char *e = som_json_encode_str(v);
    som_buf_puts(b, e);
    free(e);
  }
}

char *spec_release_finding_to_json(const SpecReleaseFinding *f) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_putc(&b, '{');
  put_json(&b, "code", spec_release_finding_code_name(f->code), 1);
  put_json(&b, "severity", f->info ? "info" : "finding", 0);
  put_json(&b, "document", f->document, 0);
  put_json(&b, "path", f->path, 0);
  put_json(&b, "field", f->field, 0);
  put_json(&b, "concerns", f->concerns, 0);
  put_json(&b, "message", f->message, 0);
  som_buf_putc(&b, '}');
  return som_buf_take(&b);
}

void spec_release_findings_free(SpecReleaseFindings *l) {
  for (size_t i = 0; i < l->len; i++) {
    free(l->items[i].document);
    free(l->items[i].path);
    free(l->items[i].message);
    free(l->items[i].field);
    free(l->items[i].concerns);
  }
  free(l->items);
  memset(l, 0, sizeof(*l));
}

const char *const SPEC_RELEASE_KINDS[] = {"initial", "emergency", "patch",
                                          "minor",   "major",     NULL};
const char *const SPEC_CHANGE_CATEGORIES[] = {
    "aRequest", "bInternal", "cFeature", "dFix", "eCoreIdea", "fDefect", NULL};

/* The category table: kind, then (category, condition) pairs, NULL-ended. */
typedef struct {
  const char *kind;
  const char *cells[13];
} CategoryRow;

static const CategoryRow CATEGORY_TABLE[] = {
    {"initial", {NULL}},
    {"emergency", {"dFix", "urgent", "fDefect", "urgent", NULL}},
    {"patch", {"aRequest", "fixSized", "dFix", "yes", "fDefect", "yes", NULL}},
    {"minor",
     {"aRequest", "yes", "bInternal", "yes", "cFeature", "notBlocked", "dFix",
      "yes", "fDefect", "yes", NULL}},
    {"major",
     {"aRequest", "yes", "bInternal", "yes", "cFeature", "yes", "dFix", "yes",
      "eCoreIdea", "yes", "fDefect", "yes", NULL}},
};

#define CATEGORY_ROWS (sizeof CATEGORY_TABLE / sizeof CATEGORY_TABLE[0])

const char *spec_release_category_condition(const char *kind,
                                            const char *category) {
  for (size_t r = 0; r < CATEGORY_ROWS; r++) {
    if (strcmp(CATEGORY_TABLE[r].kind, kind) != 0)
      continue;
    for (size_t c = 0; CATEGORY_TABLE[r].cells[c] != NULL; c += 2) {
      if (strcmp(CATEGORY_TABLE[r].cells[c], category) == 0)
        return CATEGORY_TABLE[r].cells[c + 1];
    }
    return NULL;
  }
  return NULL;
}

char *spec_release_category_table_json(void) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_putc(&b, '{');
  for (size_t r = 0; r < CATEGORY_ROWS; r++) {
    if (r > 0)
      som_buf_putc(&b, ',');
    som_buf_putc(&b, '"');
    som_buf_puts(&b, CATEGORY_TABLE[r].kind);
    som_buf_puts(&b, "\":{");
    for (size_t c = 0; CATEGORY_TABLE[r].cells[c] != NULL; c += 2) {
      if (c > 0)
        som_buf_putc(&b, ',');
      som_buf_putc(&b, '"');
      som_buf_puts(&b, CATEGORY_TABLE[r].cells[c]);
      som_buf_puts(&b, "\":\"");
      som_buf_puts(&b, CATEGORY_TABLE[r].cells[c + 1]);
      som_buf_putc(&b, '"');
    }
    som_buf_putc(&b, '}');
  }
  som_buf_putc(&b, '}');
  return som_buf_take(&b);
}

static int has_kind(const char *kind) {
  for (size_t r = 0; r < CATEGORY_ROWS; r++) {
    if (strcmp(CATEGORY_TABLE[r].kind, kind) == 0)
      return 1;
  }
  return 0;
}

/* ---- registry ids ----------------------------------------------------------
 */

/* The ids the list entries of `docs` declare, by the section id of their
 * element class: `ids` holds "<sectionId>\x1f<id>" entries, each once. */
static void registry_ids(const SpecModel *model,
                         const SpecDocument *const *docs, size_t len,
                         SomStrList *ids) {
  som_strlist_init(ids);
  SpecReflection refl = spec_reflection_make(model);
  for (size_t d = 0; d < len; d++) {
    SomStrList lists;
    spec_document_list_paths(docs[d], &lists);
    for (size_t l = 0; l < lists.len; l++) {
      const char *list_path = lists.items[l];
      SpecResolution lr;
      int has_list = spec_reflection_resolve(&refl, list_path, &lr);
      const char *pattern =
          has_list && lr.field != NULL && lr.field->section_id_pattern != NULL
              ? lr.field->section_id_pattern
              : "";
      const char *slash = strrchr(list_path, '/');
      const char *stem = has_list && lr.field != NULL
                             ? lr.field->name
                             : (slash == NULL ? list_path : slash + 1);
      const SomStrList *items = spec_document_list_items(docs[d], list_path);
      for (size_t i = 0; items != NULL && i < items->len; i++) {
        SpecResolution r;
        if (!spec_reflection_resolve(&refl, items->items[i], &r))
          continue;
        const char *section =
            r.target_class != NULL && r.target_class->section_id != NULL
                ? r.target_class->section_id
                : "";
        if (section[0] != '\0') {
          char *id = spec_effective_list_item_section_id(
              spec_document_item_section_id(docs[d], items->items[i]),
              pattern[0] != '\0' ? pattern : NULL, (long long)i + 1, stem);
          char *key = fmt("%s\x1f%s", section, id);
          if (!som_strlist_contains(ids, key))
            som_strlist_push(ids, key);
          else
            free(key);
          free(id);
        }
        spec_resolution_free(&r);
      }
      if (has_list)
        spec_resolution_free(&lr);
    }
    som_strlist_free(&lists);
  }
}

void spec_release_registry_ids(const SpecModel *model,
                               const SpecDocument *const *docs, size_t len,
                               SomStrList *out) {
  registry_ids(model, docs, len, out);
}

int spec_release_registry_declares(const SomStrList *ids, const char *registry,
                                   const char *id) {
  char *key = fmt("%s\x1f%s", registry, id);
  int found = som_strlist_contains(ids, key);
  free(key);
  return found;
}

/* ---- findings --------------------------------------------------------------
 */

static void push_finding(SpecReleaseFindings *out, SpecReleaseFindingCode code,
                         const char *document, const char *path,
                         char *message_owned, const char *field,
                         const char *concerns, int info) {
  if (out->len == out->cap) {
    out->cap = out->cap ? out->cap * 2 : 16;
    out->items = realloc(out->items, out->cap * sizeof(SpecReleaseFinding));
  }
  SpecReleaseFinding *f = &out->items[out->len++];
  f->code = code;
  f->document = som_strdup(document);
  f->path = som_strdup(path);
  f->message = message_owned;
  f->info = info;
  f->field = field != NULL ? som_strdup(field) : NULL;
  f->concerns = concerns != NULL ? som_strdup(concerns) : NULL;
}

static int cmp_finding(const SpecReleaseFinding *a,
                       const SpecReleaseFinding *b) {
  if (a->code != b->code)
    return (int)a->code < (int)b->code ? -1 : 1;
  int c = strcmp(a->path, b->path);
  if (c != 0)
    return c;
  c = strcmp(a->field != NULL ? a->field : "",
             b->field != NULL ? b->field : "");
  if (c != 0)
    return c;
  c = strcmp(a->concerns != NULL ? a->concerns : "",
             b->concerns != NULL ? b->concerns : "");
  if (c != 0)
    return c;
  return strcmp(a->message, b->message);
}

/* A stable insertion sort (the lists are short). */
static void sort_findings(SpecReleaseFindings *l) {
  for (size_t i = 1; i < l->len; i++) {
    SpecReleaseFinding x = l->items[i];
    size_t j = i;
    while (j > 0 && cmp_finding(&l->items[j - 1], &x) > 0) {
      l->items[j] = l->items[j - 1];
      j--;
    }
    l->items[j] = x;
  }
}

char *spec_release_line_of(const SpecReleasePart *release) {
  if (!is_empty(release->line))
    return som_strdup(release->line);
  const char *version = release->version != NULL ? release->version : "";
  const char *dot = strchr(version, '.');
  if (dot != NULL && dot > version)
    return fmt("%.*s.x", (int)(dot - version), version);
  return som_strdup("");
}

int spec_dependency_change_available(const SpecDependencyChange *d,
                                     const char *planned_release) {
  if (d->generated_len > 0) {
    int all = 1;
    for (size_t i = 0; i < d->generated_len && all; i++)
      all = str_eq(d->generated[i].status, "completed");
    if (all)
      return 1;
  }
  char *due = date_of(d->planned_availability != NULL ? d->planned_availability
                                                      : d->due);
  char *planned = date_of(planned_release);
  int out = due != NULL && planned != NULL && strcmp(due, planned) <= 0;
  free(due);
  free(planned);
  return out;
}

void spec_release_line_findings(const SpecRelease *const *releases, size_t len,
                                SpecReleaseFindings *out) {
  memset(out, 0, sizeof(*out));
  SomStrList seen_keys, in_work_keys;
  som_strlist_init(&seen_keys);
  som_strlist_init(&in_work_keys);
  const SpecRelease **seen = calloc(len + 1, sizeof(SpecRelease *));
  const SpecRelease **in_work = calloc(len + 1, sizeof(SpecRelease *));
  for (size_t k = 0; k < len; k++) {
    const SpecRelease *r = releases[k];
    const SpecReleasePart *rel = &r->release;
    const char *product = rel->product != NULL ? rel->product : "";
    if (!is_empty(rel->version)) {
      char *key = fmt("%s@%s", product, rel->version);
      size_t at = 0;
      while (at < seen_keys.len && strcmp(seen_keys.items[at], key) != 0)
        at++;
      if (at < seen_keys.len) {
        push_finding(out, SPEC_RELEASE_FINDING_PRM_VERSION, r->prm_name,
                     rel->path,
                     fmt("version %s of %s is the version of %s too",
                         rel->version, product, seen[at]->prm_name),
                     "version", seen[at]->prm_name, 0);
        free(key);
      } else {
        seen[seen_keys.len] = r;
        som_strlist_push(&seen_keys, key);
      }
    }
    if (!is_empty(rel->base) && !str_eq(rel->kind, "initial")) {
      const SpecRelease *found = NULL;
      for (size_t o = 0; o < len && found == NULL; o++) {
        const SpecReleasePart *x = &releases[o]->release;
        int same_product = (x->product == NULL && rel->product == NULL) ||
                           str_eq(x->product, rel->product);
        if (same_product && str_eq(x->version, rel->base))
          found = releases[o];
      }
      if (found == NULL) {
        push_finding(out, SPEC_RELEASE_FINDING_PRM_BASE, r->prm_name, rel->path,
                     fmt("the base %s is no release of %s", rel->base, product),
                     "base", rel->base, 0);
      } else if (!str_eq(found->release.status, "released")) {
        push_finding(out, SPEC_RELEASE_FINDING_PRM_BASE, r->prm_name, rel->path,
                     fmt("the base %s is %s, not released", rel->base,
                         found->release.status != NULL ? found->release.status
                                                       : "without a status"),
                     "base", found->prm_name, 0);
      }
    }
    if (str_eq(rel->status, "inWork") && !str_eq(rel->kind, "emergency")) {
      char *line = spec_release_line_of(rel);
      char *key = fmt("%s@%s", product, line);
      size_t at = 0;
      while (at < in_work_keys.len && strcmp(in_work_keys.items[at], key) != 0)
        at++;
      if (at < in_work_keys.len) {
        push_finding(out, SPEC_RELEASE_FINDING_PRM_LINE_IN_WORK, r->prm_name,
                     rel->path,
                     fmt("line %s of %s has %s in work already; one release "
                         "that is not an emergency is in work per line",
                         line, product, in_work[at]->prm_name),
                     "status", in_work[at]->prm_name, 0);
        free(key);
      } else {
        in_work[in_work_keys.len] = r;
        som_strlist_push(&in_work_keys, key);
      }
      free(line);
    }
  }
  som_strlist_free(&seen_keys);
  som_strlist_free(&in_work_keys);
  free(seen);
  free(in_work);
}

/* ---- one run of the checks -------------------------------------------------
 */

typedef struct {
  const SpecRelease *r;
  int at_gate;
  SpecReleaseFindings *out;
  int declared_loaded;
  SomStrList declared; /* "<sectionId>\x1f<id>" */
} Checks;

static void add(Checks *c, SpecReleaseFindingCode code, const char *path,
                char *message, const char *field, const char *concerns,
                int info) {
  push_finding(c->out, code, c->r->prm_name, path, message, field, concerns,
               info);
}

static int is_taken(const SpecChangeItem *i) {
  return !one_of(i->status, LEFT_ITEM_STATUSES);
}

static int has_item(const Checks *c, const char *id) {
  return spec_release_item(c->r, id) != NULL;
}

static int declared(Checks *c, const char *registry, const char *id) {
  if (!c->declared_loaded) {
    c->declared_loaded = 1;
    SomStrList names;
    spec_document_set_names(c->r->set, &names);
    const SpecDocument **docs = calloc(names.len + 1, sizeof(SpecDocument *));
    size_t n = 0;
    for (size_t i = 0; i < names.len; i++) {
      if (strcmp(names.items[i], c->r->prm_name) != 0)
        docs[n++] = spec_document_set_get(c->r->set, names.items[i]);
    }
    registry_ids(c->r->set->model, docs, n, &c->declared);
    free(docs);
    som_strlist_free(&names);
  }
  char *key = fmt("%s\x1f%s", registry, id);
  int out = som_strlist_contains(&c->declared, key);
  free(key);
  return out;
}

/* --- 1. References --- */

static void registry(Checks *c, int blueprint_checked, const char *path,
                     const char *field, SpecStrs ids,
                     const char *const *registries, const char *what) {
  if (!blueprint_checked)
    return;
  for (size_t i = 0; i < ids.len; i++) {
    const char *id = ids.items[i];
    int found = 0;
    for (size_t g = 0; registries[g] != NULL && !found; g++)
      found = declared(c, registries[g], id);
    if (found)
      continue;
    char *names = join_comma(registries);
    add(c, SPEC_RELEASE_FINDING_PRM_REFERENCE, path,
        fmt("%s %s is declared by no entry of %s in the set", what, id, names),
        field, id, 0);
    free(names);
  }
}

static SpecStrs one_str(const char **slot, const char *v) {
  SpecStrs s;
  *slot = v;
  s.items = slot;
  s.len = is_empty(v) ? 0 : 1;
  return s;
}

static void item_ref(Checks *c, const char *path, const char *field,
                     const char *id, const char *what) {
  if (is_empty(id) || has_item(c, id))
    return;
  add(c, SPEC_RELEASE_FINDING_PRM_REFERENCE, path,
      fmt("%s %s is no item of the change set", what, id), field, id, 0);
}

static void provider_ref(Checks *c, const char *path, const char *field,
                         const char *id) {
  if (is_empty(id))
    return;
  for (size_t i = 0; i < c->r->providers_len; i++) {
    if (strcmp(c->r->providers[i].id, id) == 0)
      return;
  }
  add(c, SPEC_RELEASE_FINDING_PRM_REFERENCE, path,
      fmt("provider %s is no provider of the release", id), field, id, 0);
}

static void version_ref(Checks *c, const char *path, const char *field,
                        const char *version, const char *what) {
  if (is_empty(version) || spec_is_release_version(version))
    return;
  add(c, SPEC_RELEASE_FINDING_PRM_REFERENCE, path,
      fmt("%s \"%s\" is no release version (major.minor.patch)", what, version),
      field, version, 0);
}

/* The product of `spec.neededBy.release` (`<product>@<version>`), or NULL;
 * owned. */
static char *needed_by_product(const SpecDependencyChange *d) {
  if (d->needed_by_release == NULL)
    return NULL;
  const char *at = strchr(d->needed_by_release, '@');
  return at == NULL ? NULL
                    : som_strdup_n(d->needed_by_release,
                                   (size_t)(at - d->needed_by_release));
}

/* The version of `spec.neededBy.release`, or NULL; borrowed. */
static const char *needed_by_version(const SpecDependencyChange *d) {
  if (d->needed_by_release == NULL)
    return NULL;
  const char *at = strchr(d->needed_by_release, '@');
  return at == NULL ? d->needed_by_release : at + 1;
}

static void needed_by_release(Checks *c, const char *at,
                              const SpecDependencyChange *d,
                              const char *product) {
  const char *field = "spec.neededBy.release";
  char *named = needed_by_product(d);
  if (named != NULL && product != NULL && strcmp(named, product) != 0) {
    add(c, SPEC_RELEASE_FINDING_PRM_REFERENCE, at,
        fmt("the release %s that needs the dependency change is one of %s, "
            "not of %s",
            d->needed_by_release, named, product),
        field, d->needed_by_release, 0);
  }
  free(named);
  version_ref(c, at, field, needed_by_version(d), "the release that needs it");
}

static void interface_ref(Checks *c, const char *at, const char *path) {
  if (is_empty(path))
    return;
  const SpecDocumentSet *set = c->r->set;
  const char *slash = strchr(path, '/');
  char *root = slash == NULL ? som_strdup(path)
                             : som_strdup_n(path, (size_t)(slash - path));
  int known = 0;
  for (size_t i = 0; i < set->model->roots_len && !known; i++)
    known = str_eq(set->model->roots[i].section_id, root);
  const char *name = known ? spec_document_set_name_of(set, root) : NULL;
  if (known && name == NULL) {
    add(c, SPEC_RELEASE_FINDING_PRM_REFERENCE, at,
        fmt("the interface %s is in a %s document the set does not hold; it "
            "is not checked",
            path, root),
        "spec.interface", path, 1);
    free(root);
    return;
  }
  if (known &&
      spec_document_has_values_under(spec_document_set_get(set, name), path)) {
    free(root);
    return;
  }
  add(c, SPEC_RELEASE_FINDING_PRM_REFERENCE, at,
      known ? fmt("the interface %s holds nothing in %s", path, name)
            : fmt("the interface %s names no document root of the model", path),
      "spec.interface", path, 0);
  free(root);
}

static void references(Checks *c) {
  const SpecRelease *r = c->r;
  const SpecReleasePart *rel = &r->release;
  if (str_eq(rel->kind, "initial")) {
    if (!is_empty(rel->base))
      add(c, SPEC_RELEASE_FINDING_PRM_REFERENCE, rel->path,
          fmt("the initial development has no base release, but names %s",
              rel->base),
          "base", rel->base, 0);
  } else if (is_empty(rel->base)) {
    add(c, SPEC_RELEASE_FINDING_PRM_REFERENCE, rel->path,
        som_strdup("a release that is not the initial development names its "
                   "base release"),
        "base", NULL, 0);
  } else {
    version_ref(c, rel->path, "base", rel->base, "the base release");
  }
  for (size_t i = 0; i < rel->taken_in_len; i++) {
    char *at = fmt("%s/content", rel->taken_in[i].path);
    version_ref(c, at, "version", rel->taken_in[i].version,
                "a release taken in");
    free(at);
  }
  for (size_t i = 0; i < rel->replays_len; i++) {
    char *at = fmt("%s/content", rel->replays[i].path);
    version_ref(c, at, "version", rel->replays[i].version,
                "a replayed release");
    free(at);
  }

  const int blueprint_checked = r->blueprint_name != NULL;
  if (!blueprint_checked) {
    const char *slash = strchr(r->change_set_path, '/');
    char *root = slash == NULL
                     ? som_strdup(r->change_set_path)
                     : som_strdup_n(r->change_set_path,
                                    (size_t)(slash - r->change_set_path));
    add(c, SPEC_RELEASE_FINDING_PRM_REFERENCE, root,
        som_strdup("the set holds no Solution Blueprint: the references into "
                   "it (features, requirements, stages, shared sections) are "
                   "not checked"),
        NULL, NULL, 1);
    free(root);
  }

  for (size_t k = 0; k < r->change_items_len; k++) {
    const SpecChangeItem *i = &r->change_items[k];
    char *form = fmt("%s/content", i->path);
    registry(c, blueprint_checked, form, "features", i->features,
             FEATURE_REGISTRY, "feature");
    registry(c, blueprint_checked, form, "requirements", i->requirements,
             REQUIREMENT_REGISTRIES, "requirement");
    registry(c, blueprint_checked, form, "stages", i->stages, STAGE_REGISTRY,
             "stage");
    if (!is_empty(i->replaces)) {
      SpecChangeItemRef ref;
      int parsed = spec_change_item_ref_parse(i->replaces, &ref);
      if (!parsed || ref.version == NULL) {
        add(c, SPEC_RELEASE_FINDING_PRM_REFERENCE, form,
            fmt("replaces \"%s\" is no item of a replayed release, "
                "<version>:CHI-ITEM-<n>",
                i->replaces),
            "replaces", i->replaces, 0);
      } else {
        int replayed = 0;
        for (size_t p = 0; p < rel->replays_len && !replayed; p++)
          replayed = str_eq(rel->replays[p].version, ref.version);
        if (!replayed)
          add(c, SPEC_RELEASE_FINDING_PRM_REFERENCE, form,
              fmt("replaces %s, but %s is no release this release replays",
                  i->replaces, ref.version),
              "replaces", i->replaces, 0);
      }
      if (parsed)
        spec_change_item_ref_free(&ref);
    }
    if (i->defect != NULL) {
      for (size_t g = 0; g < i->defect->same_gap_elsewhere_len; g++) {
        const SpecGapClosure *gc = &i->defect->same_gap_elsewhere[g];
        char *at = fmt("%s/content", gc->path);
        item_ref(c, at, "closedBy", gc->closed_by, "the closing item");
        free(at);
      }
    }
    free(form);
  }

  for (size_t k = 0; k < r->sync_points_len; k++) {
    const SpecSyncPoint *s = &r->sync_points[k];
    char *at = fmt("%s/content", s->path);
    provider_ref(c, at, "partnerProduct", s->partner_product);
    free(at);
    if (s->shared_sections_path != NULL)
      registry(c, blueprint_checked, s->shared_sections_path, "refs",
               s->shared_sections, SHARED_SECTION_REGISTRY, "shared section");
  }

  for (size_t k = 0; k < r->dependency_changes_len; k++) {
    const SpecDependencyChange *d = &r->dependency_changes[k];
    char *at = spec_dependency_change_address(d);
    provider_ref(c, at, "spec.provider", d->provider);
    interface_ref(c, at, d->interface_path);
    const char *v = needed_by_version(d);
    const int later = v != NULL && v[0] != '\0' &&
                      (rel->version == NULL || strcmp(v, rel->version) != 0);
    if (d->needed_by_release != NULL)
      needed_by_release(c, at, d, rel->product);
    /* A later release's change items are that release's, not this one's. */
    if (!later) {
      for (size_t n = 0; n < d->needed_by_change_items.len; n++)
        item_ref(c, at, "spec.neededBy.changeItems",
                 d->needed_by_change_items.items[n], "the change item");
    }
    registry(c, blueprint_checked, at, "spec.neededBy.features",
             d->needed_by_features, FEATURE_REGISTRY, "feature");
    registry(c, blueprint_checked, at, "spec.neededBy.stages",
             d->needed_by_stages, STAGE_REGISTRY, "stage");
    registry(c, blueprint_checked, at, "spec.neededBy.deferred",
             d->needed_by_deferred, DEFERRED_REGISTRY, "deferred item");
    /* As Dart interpolates it: a missing product or version reads `null`. */
    char *own = fmt("%s@%s#", rel->product != NULL ? rel->product : "null",
                    rel->version != NULL ? rel->version : "null");
    size_t own_len = strlen(own);
    for (size_t n = 0; n < d->change_items.len; n++) {
      const char *q = d->change_items.items[n];
      if (strncmp(q, own, own_len) != 0)
        continue;
      item_ref(c, at, "spec.changeItems", q + own_len, "the change item");
    }
    free(own);
    free(at);
  }

  const SpecDeliveryRecord *dlr = &r->delivery_record;
  char *dlr_form = fmt("%s/content", dlr->path);
  registry(c, blueprint_checked, dlr_form, "stagesDelivered",
           dlr->stages_delivered, STAGE_REGISTRY, "stage");
  free(dlr_form);
  for (size_t k = 0; k < dlr->items_len; k++) {
    char *at = fmt("%s/content", dlr->items[k].path);
    item_ref(c, at, "changeItem", dlr->items[k].change_item, "the change item");
    free(at);
  }
  for (size_t k = 0; k < dlr->switched_off_len; k++) {
    const char *slot;
    char *at = fmt("%s/content", dlr->switched_off[k].path);
    registry(c, blueprint_checked, at, "feature",
             one_str(&slot, dlr->switched_off[k].feature), FEATURE_REGISTRY,
             "feature");
    free(at);
  }
  for (size_t k = 0; k < dlr->feature_status_len; k++) {
    const char *slot;
    char *at = fmt("%s/content", dlr->feature_status[k].path);
    registry(c, blueprint_checked, at, "feature",
             one_str(&slot, dlr->feature_status[k].feature), FEATURE_REGISTRY,
             "feature");
    free(at);
  }
}

/* --- 2. Categories --- */

static void categories(Checks *c) {
  const char *kind = c->r->release.kind;
  if (kind == NULL || !has_kind(kind)) {
    char *kinds = join_comma(SPEC_RELEASE_KINDS);
    add(c, SPEC_RELEASE_FINDING_PRM_CATEGORY, c->r->release.path,
        kind == NULL
            ? som_strdup("the release has no kind, so no category can be "
                         "checked")
            : fmt("the kind \"%s\" is no release kind (%s)", kind, kinds),
        "kind", kind, 0);
    free(kinds);
    return;
  }
  for (size_t k = 0; k < c->r->change_items_len; k++) {
    const SpecChangeItem *i = &c->r->change_items[k];
    if (!is_taken(i))
      continue;
    const char *category = i->category;
    char *form = fmt("%s/content", i->path);
    if (category == NULL || !one_of(category, SPEC_CHANGE_CATEGORIES)) {
      char *all = join_comma(SPEC_CHANGE_CATEGORIES);
      add(c, SPEC_RELEASE_FINDING_PRM_CATEGORY, form,
          category == NULL
              ? fmt("%s has no category", i->id)
              : fmt("%s has the category \"%s\", which is none of %s", i->id,
                    category, all),
          "category", category, 0);
      free(all);
      free(form);
      continue;
    }
    const char *condition = spec_release_category_condition(kind, category);
    if (condition == NULL) {
      add(c, SPEC_RELEASE_FINDING_PRM_CATEGORY, form,
          strcmp(kind, "initial") == 0
              ? fmt("the initial development has no change set; %s (%s) is "
                    "not taken",
                    i->id, category)
              : fmt("%s %s release takes no %s item (%s)",
                    strcmp(kind, "emergency") == 0 ? "an" : "a", kind, category,
                    i->id),
          "category", category, 0);
    } else if (strcmp(condition, "urgent") == 0) {
      add(c, SPEC_RELEASE_FINDING_PRM_CATEGORY, form,
          fmt("an emergency takes %s (%s) only when it is urgent: confirmed "
              "by a person in the planning review",
              i->id, category),
          "category", category, 1);
    } else if (strcmp(condition, "fixSized") == 0) {
      add(c, SPEC_RELEASE_FINDING_PRM_CATEGORY, form,
          fmt("a patch takes %s (%s) only when it is fix-sized: confirmed by "
              "a person in the planning review",
              i->id, category),
          "category", category, 1);
    }
    free(form);
  }
}

/* --- 3. Blocked features --- */

static void blocked_features(Checks *c) {
  const char *planned = c->r->release.planned_release;
  for (size_t k = 0; k < c->r->change_items_len; k++) {
    const SpecChangeItem *i = &c->r->change_items[k];
    if (!is_taken(i) || !str_eq(i->category, "cFeature"))
      continue;
    for (size_t f = 0; f < i->features.len; f++) {
      const char *feature = i->features.items[f];
      for (size_t n = 0; n < c->r->dependency_changes_len; n++) {
        const SpecDependencyChange *d = &c->r->dependency_changes[n];
        int needs = 0;
        for (size_t x = 0; x < d->needed_by_features.len && !needs; x++)
          needs = strcmp(d->needed_by_features.items[x], feature) == 0;
        if (!needs || spec_dependency_change_available(d, planned))
          continue;
        char *form = fmt("%s/content", i->path);
        char *address = spec_dependency_change_address(d);
        add(c, SPEC_RELEASE_FINDING_PRM_BLOCKED_FEATURE, form,
            fmt("feature %s of %s needs %s, which is still unavailable for "
                "this release",
                feature, i->id, d->id),
            "features", address, 0);
        free(address);
        free(form);
      }
    }
  }
}

/* --- 4. Heading change ids --- */

static void change_ids(Checks *c) {
  const SpecRelease *r = c->r;
  SomStrList named, names;
  som_strlist_init(&named);
  spec_document_set_names(r->set, &names);
  for (size_t n = 0; n < names.len; n++) {
    const SpecDocument *d = spec_document_set_get(r->set, names.items[n]);
    SomStrList paths;
    spec_document_changes_paths(d, &paths);
    for (size_t p = 0; p < paths.len; p++) {
      const char *path = paths.items[p];
      SomStrList items;
      spec_document_changes(d, path, &items);
      for (size_t t = 0; t < items.len; t++) {
        SpecChangeItemRef ref;
        if (!spec_change_item_ref_parse(items.items[t], &ref))
          continue; /* changesMalformed, the instance tier's */
        if (ref.version == NULL) {
          if (!som_strlist_contains(&named, ref.id))
            som_strlist_push_copy(&named, ref.id);
          if (!has_item(c, ref.id))
            add(c, SPEC_RELEASE_FINDING_PRM_UNNAMED_CHANGE, r->change_set_path,
                fmt("the heading change id %s names no item of the change set",
                    ref.id),
                NULL, path, 0);
        } else {
          int taken_in = 0;
          for (size_t x = 0; x < r->release.taken_in_len && !taken_in; x++)
            taken_in = str_eq(r->release.taken_in[x].version, ref.version);
          if (!taken_in)
            add(c, SPEC_RELEASE_FINDING_PRM_UNNAMED_CHANGE, r->release.path,
                fmt("the heading change id %s:%s names release %s, which is "
                    "not taken in",
                    ref.version, ref.id, ref.version),
                "takenIn", path, 0);
        }
        spec_change_item_ref_free(&ref);
      }
      som_strlist_free(&items);
    }
    som_strlist_free(&paths);
  }
  som_strlist_free(&names);
  for (size_t k = 0; k < r->change_items_len; k++) {
    const SpecChangeItem *i = &r->change_items[k];
    if (!one_of(i->status, CHANGED_ITEM_STATUSES) ||
        som_strlist_contains(&named, i->id))
      continue;
    if (str_eq(i->category, "fDefect") && i->defect != NULL &&
        one_of(i->defect->root_cause, CODE_ONLY_ROOT_CAUSES))
      continue;
    add(c, SPEC_RELEASE_FINDING_PRM_UNCHANGED_ITEM, i->path,
        fmt("%s is %s but no heading names it among its change ids", i->id,
            i->status),
        NULL, NULL, 0);
  }
  som_strlist_free(&named);
}

/* --- 5. Defect details --- */

static void missing(Checks *c, const SpecChangeItem *i, const char *at,
                    const char *field, const char *what) {
  add(c, SPEC_RELEASE_FINDING_PRM_DEFECT_DETAIL, at,
      fmt("%s has no %s%s", i->id, what,
          c->at_gate ? "" : " yet (a gate requires it)"),
      field, NULL, !c->at_gate);
}

static void defects(Checks *c) {
  const SpecRelease *r = c->r;
  for (size_t k = 0; k < r->change_items_len; k++) {
    const SpecChangeItem *i = &r->change_items[k];
    if (!is_taken(i) || !str_eq(i->category, "fDefect"))
      continue;
    const SpecDefectDetail *d = i->defect;
    char *at =
        d != NULL ? som_strdup(d->path) : fmt("%s/defectDetail", i->path);
    if (d == NULL || is_empty(d->root_cause))
      missing(c, i, at, "rootCause", "root cause");
    if (d == NULL || d->clarifications.len == 0)
      missing(c, i, at, "clarifications", "clarification");
    if (d == NULL || d->regression_tests.len == 0)
      missing(c, i, at, "regressionTests", "regression test");
    int red = 0, green = 0;
    for (size_t e = 0; d != NULL && e < d->evidence_len; e++) {
      red = red || (str_eq(d->evidence[e].side, "base") &&
                    str_eq(d->evidence[e].result, "fail"));
      green = green || (str_eq(d->evidence[e].side, "release") &&
                        str_eq(d->evidence[e].result, "pass"));
    }
    if (!red)
      missing(c, i, at, "evidence",
              "red run on the base (a base run that fails)");
    if (!green)
      missing(c, i, at, "evidence",
              "green run on the release (a release run that passes)");
    if (d == NULL || is_empty(d->escape_note))
      missing(c, i, at, "escapeNote", "escape note");
    free(at);
  }

  const char *version = r->release.version;
  if (is_empty(version))
    return;
  SomStrList names;
  spec_document_set_names(r->set, &names);
  for (size_t n = 0; n < names.len; n++) {
    if (strcmp(names.items[n], r->prm_name) == 0)
      continue;
    const SpecDocument *d = spec_document_set_get(r->set, names.items[n]);
    SomStrList forms;
    spec_document_form_paths(d, &forms);
    for (size_t p = 0; p < forms.len; p++) {
      const char *path = forms.items[p];
      const char *raw = spec_document_form_field(d, path, "origin");
      if (raw == NULL)
        continue;
      char *origin = trim_spaces(raw);
      SpecChangeItemRef ref;
      if (origin[0] == '\0' || !spec_change_item_ref_parse(origin, &ref)) {
        free(origin);
        continue;
      }
      if (!str_eq(ref.version, version)) {
        spec_change_item_ref_free(&ref);
        free(origin);
        continue;
      }
      const SpecChangeItem *it = spec_release_item(r, ref.id);
      if (it == NULL || !str_eq(it->category, "fDefect")) {
        add(c, SPEC_RELEASE_FINDING_PRM_CLARIFICATION_ORIGIN,
            r->change_set_path,
            it == NULL
                ? fmt("the clarification origin %s names no item of the "
                      "change set",
                      origin)
                : fmt("the clarification origin %s names %s, which is no "
                      "category F item",
                      origin, ref.id),
            "origin", path, 0);
      }
      spec_change_item_ref_free(&ref);
      free(origin);
    }
    som_strlist_free(&forms);
  }
  som_strlist_free(&names);
}

/* --- 7. Delivery --- */

static void delivery(Checks *c) {
  const SpecRelease *r = c->r;
  const SpecDeliveryRecord *dlr = &r->delivery_record;
  static const char *const CONDITIONS[] = {
      "released", "acceptancePassed", "dependenciesInProduction",
      "enabledForUsers", "documentationUpdated"};
  for (size_t k = 0; k < dlr->items_len; k++) {
    const SpecDeliveredItem *e = &dlr->items[k];
    if (e->delivered != 1)
      continue;
    const SpecOptBool values[] = {
        e->released, e->acceptance_passed, e->dependencies_in_production,
        e->enabled_for_users, e->documentation_updated};
    for (size_t x = 0; x < 5; x++) {
      if (values[x] == 1)
        continue;
      char *at = fmt("%s/content", e->path);
      add(c, SPEC_RELEASE_FINDING_PRM_DELIVERY, at,
          fmt("%s is recorded delivered, but %s %s",
              e->change_item != NULL ? e->change_item : e->id, CONDITIONS[x],
              values[x] == 0 ? "is false" : "is not recorded"),
          CONDITIONS[x], e->change_item, 0);
      free(at);
    }
  }
  for (size_t k = 0; k < r->change_items_len; k++) {
    const SpecChangeItem *i = &r->change_items[k];
    if (!str_eq(i->status, "delivered"))
      continue;
    const SpecDeliveredItem *entry = NULL;
    for (size_t e = 0; e < dlr->items_len && entry == NULL; e++) {
      if (str_eq(dlr->items[e].change_item, i->id))
        entry = &dlr->items[e];
    }
    char *form = fmt("%s/content", i->path);
    if (entry == NULL) {
      add(c, SPEC_RELEASE_FINDING_PRM_DELIVERY, form,
          fmt("%s is delivered, but the delivery record holds no entry for it",
              i->id),
          "status", NULL, 0);
    } else if (entry->delivered != 1) {
      add(c, SPEC_RELEASE_FINDING_PRM_DELIVERY, form,
          fmt("%s is delivered, but its delivery record entry says it is not",
              i->id),
          "status", entry->path, 0);
    }
    free(form);
  }
  if (str_eq(r->release.status, "released")) {
    if (!dlr->present)
      add(c, SPEC_RELEASE_FINDING_PRM_DELIVERY, dlr->path,
          som_strdup("the release is released, but has no delivery record"),
          NULL, NULL, 0);
    if (is_empty(dlr->change_report)) {
      char *form = fmt("%s/content", dlr->path);
      add(c, SPEC_RELEASE_FINDING_PRM_DELIVERY, form,
          som_strdup("the release is released, but its delivery record names "
                     "no release change report"),
          "changeReport", NULL, 0);
      free(form);
    }
  }
}

void spec_release_findings(const SpecRelease *release, int at_gate,
                           SpecReleaseFindings *out) {
  memset(out, 0, sizeof(*out));
  Checks c;
  memset(&c, 0, sizeof c);
  c.r = release;
  c.at_gate = at_gate;
  c.out = out;
  som_strlist_init(&c.declared);
  references(&c);
  categories(&c);
  blocked_features(&c);
  change_ids(&c);
  defects(&c);
  delivery(&c);
  som_strlist_free(&c.declared);
  sort_findings(out);
}

void spec_release_checks(const SpecDocumentSet *set, int at_gate,
                         SpecReleaseFindings *out) {
  SpecRelease r;
  if (!spec_release_read(set, &r)) {
    memset(out, 0, sizeof(*out));
    return;
  }
  spec_release_findings(&r, at_gate, out);
  spec_release_free(&r);
}
