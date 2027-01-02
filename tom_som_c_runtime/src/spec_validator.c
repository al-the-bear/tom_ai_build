#include "spec_validator.h"
#include "spec_change_items.h"
#include "spec_change_marks.h"
#include "spec_embedded_api.h"

#include <ctype.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "spec_generation_units.h"
#include "spec_links_validator.h"
#include "spec_paths.h"
#include "spec_place.h"
#include "spec_prose_references_internal.h"
#include "spec_reference_aliases_internal.h"
#include "spec_reference_declarations_internal.h"
#include "spec_reflection.h"
#include "spec_review_annotations.h"
#include "spec_section_id.h"

const char *const SPEC_VALIDATION_ALL_CODES[SPEC_VALIDATION_ALL_CODES_COUNT] = {
    SPEC_VALIDATION_CODE_DANGLING_PATH,
    SPEC_VALIDATION_CODE_KIND_MISMATCH,
    SPEC_VALIDATION_CODE_UNKNOWN_FORM_FIELD,
    SPEC_VALIDATION_CODE_MIN_ITEMS,
    SPEC_VALIDATION_CODE_ONE_OF_CASE_MISMATCH,
    SPEC_VALIDATION_CODE_DANGLING_REFERENCE,
    SPEC_VALIDATION_CODE_ENUM_VALUE_UNKNOWN,
    SPEC_VALIDATION_CODE_COUNT_MISMATCH,
    SPEC_VALIDATION_CODE_VALUE_TYPE_MISMATCH,
    SPEC_VALIDATION_CODE_DERIVED_VALUE_MISMATCH,
    SPEC_VALIDATION_CODE_MISSING_REQUIRED_FIELD,
    SPEC_VALIDATION_CODE_MULTIPLE_REFERENCES,
    SPEC_VALIDATION_CODE_ANNOTATION_MISPLACED,
    SPEC_VALIDATION_CODE_ANNOTATION_MALFORMED,
    SPEC_VALIDATION_CODE_DUPLICATE_ANNOTATION_ID,
    SPEC_VALIDATION_CODE_UNKNOWN_UNIT,
    SPEC_VALIDATION_CODE_UNITS_UNROUTED,
    SPEC_VALIDATION_CODE_DUPLICATE_UNIT_ID,
    SPEC_VALIDATION_CODE_UNIT_BUILDS_NOTHING,
    SPEC_VALIDATION_CODE_UNIT_AREA_MALFORMED,
    SPEC_VALIDATION_CODE_UNIT_EMITTER_UNKNOWN,
    SPEC_VALIDATION_CODE_CHANGES_MALFORMED,
    SPEC_VALIDATION_CODE_CHANGE_TOKEN_WITHOUT_MARK,
    SPEC_VALIDATION_CODE_CHANGE_TOKEN_MALFORMED,
    SPEC_VALIDATION_CODE_CHANGE_ITEM_INVALID,
    SPEC_VALIDATION_CODE_DERIVED_LOOKUP_MISS,
    SPEC_VALIDATION_CODE_DERIVED_VALUE_UNBACKED,
    SPEC_VALIDATION_CODE_DERIVED_ITEM_MISSING,
    SPEC_VALIDATION_CODE_DERIVED_ITEM_UNBACKED,
    SPEC_VALIDATION_CODE_DUPLICATE_LINK_ROW,
    SPEC_VALIDATION_CODE_INVERSE_MISSING,
    SPEC_VALIDATION_CODE_EXTRACTED_LINK_MISSING,
    SPEC_VALIDATION_CODE_EXTRACTED_LINK_STALE,
    SPEC_VALIDATION_CODE_SUMMARY_NOT_IN_DETAIL,
    SPEC_VALIDATION_CODE_DETAIL_NOT_IN_SUMMARY,
    SPEC_VALIDATION_CODE_SUMMARY_DUPLICATE,
    SPEC_VALIDATION_CODE_SAME_AS_MISMATCH,
    SPEC_VALIDATION_CODE_LINK_VALUE_PENDING,
    SPEC_VALIDATION_CODE_UNMARKABLE,
    SPEC_VALIDATION_CODE_EMBEDDED_MISSING,
    SPEC_VALIDATION_CODE_EMBEDDED_PARSE,
    SPEC_VALIDATION_CODE_EMBEDDED_SCHEMA,
    SPEC_VALIDATION_CODE_EMBEDDED_DUPLICATE_KEY,
    SPEC_VALIDATION_CODE_EMBEDDED_SCHEMA_NOT_FOUND,
    SPEC_VALIDATION_CODE_EMBEDDED_SCHEMA_UNSUPPORTED,
    SPEC_VALIDATION_CODE_EMBEDDED_COMMENTS,
    SPEC_VALIDATION_CODE_DANGLING_PROSE_REFERENCE,
    SPEC_VALIDATION_CODE_USE_CASE_STEP_NUMBERING,
    SPEC_VALIDATION_CODE_EXTENSION_LABEL_MISMATCH,
    SPEC_VALIDATION_CODE_EXTENSION_TARGET_FOREIGN,
    SPEC_VALIDATION_CODE_RESUME_STEP_MISSING,
};

int spec_validation_code_index(const char *code) {
  for (int i = 0; i < SPEC_VALIDATION_ALL_CODES_COUNT; i++) {
    if (code != NULL && strcmp(SPEC_VALIDATION_ALL_CODES[i], code) == 0) {
      return i;
    }
  }
  return -1;
}
#include "spec_typed_values.h"

static void errors_push(SpecValidationErrors *errs, const char *path,
                        const char *code, char *message_owned) {
  if (errs->len == errs->cap) {
    errs->cap = errs->cap ? errs->cap * 2 : 4;
    errs->items = (SpecValidationError *)realloc(
        errs->items, errs->cap * sizeof(SpecValidationError));
  }
  errs->items[errs->len].path = som_strdup(path);
  errs->items[errs->len].code = som_strdup(code);
  errs->items[errs->len].message = message_owned;
  errs->items[errs->len].line = 0;
  errs->len++;
}

int spec_validation_error_is_warning(const SpecValidationError *e) {
  return strcmp(e->code, SPEC_VALIDATION_CODE_EMBEDDED_COMMENTS) == 0;
}

void spec_validation_errors_push(SpecValidationErrors *errs, const char *path,
                                 const char *code, const char *message) {
  errors_push(errs, path, code, som_strdup(message));
}

static char *fmt_kind(const char *prefix, const char *kind) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, prefix);
  som_buf_puts(&b, kind);
  return som_buf_take(&b);
}

/* ---- shared small helpers ------------------------------------------------ */

static int cmp_str(const void *a, const void *b) {
  return strcmp(*(const char *const *)a, *(const char *const *)b);
}

static void strlist_sort(SomStrList *l) {
  if (l->len > 1) {
    qsort(l->items, l->len, sizeof(char *), cmp_str);
  }
}

/* Pushes `s` unless already present (set semantics over an ordered list). */
static void set_add(SomStrList *l, const char *s) {
  if (!som_strlist_contains(l, s)) {
    som_strlist_push_copy(l, s);
  }
}

/* Returns a fresh owned copy of `s` with leading/trailing whitespace removed.
 */
static char *trim_dup(const char *s) {
  while (*s != '\0' && isspace((unsigned char)*s)) {
    s++;
  }
  size_t n = strlen(s);
  while (n > 0 && isspace((unsigned char)s[n - 1])) {
    n--;
  }
  return som_strdup_n(s, n);
}

/* A form field's value as the instance tier reads it: a typed value (an enum,
   `int`, `double`, `num`, `bool`) or a reference (`refersTo`) holding inline
   marks reads as its old value (SOM §11.9.3); any other value as stored.
   Owned; NULL for a NULL `raw`. */
static char *typed_value(const char *raw, const FormFieldSpec *spec) {
  if (raw == NULL)
    return NULL;
  if (som_is_typed_field(spec->type, &spec->enum_values) ||
      spec->refers_to.len > 0) {
    return som_typed_reading(raw);
  }
  return som_strdup(raw);
}

static const SpecAnnotation *annotation_named(const SpecAnnotationList *anns,
                                              const char *name) {
  for (size_t i = 0; i < anns->len; i++) {
    if (strcmp(anns->items[i].name, name) == 0) {
      return &anns->items[i];
    }
  }
  return NULL;
}

/* The constant part of a qualified `EnumType.constant` `@Case` token (or the
 * whole string when it is not qualified). */
static const char *case_constant(const char *token) {
  const char *dot = strchr(token, '.');
  return dot != NULL ? dot + 1 : token;
}

/* ---- reference declarations (key → set of declared values) -------------- */

void spec_reference_declarations_init(SpecReferenceDeclarations *d) {
  d->declared = NULL;
  d->declared_len = 0;
  d->declared_cap = 0;
  d->headlines.items = NULL;
  d->headlines.len = 0;
  d->headlines.cap = 0;
  d->alias_cache.items = NULL;
  d->alias_cache.len = 0;
  d->alias_cache.cap = 0;
}

static void declarations_add(SpecReferenceDeclarations *d, const char *key,
                             const char *value) {
  for (size_t i = 0; i < d->declared_len; i++) {
    if (strcmp(d->declared[i].key, key) == 0) {
      set_add(&d->declared[i].values, value);
      return;
    }
  }
  if (d->declared_len == d->declared_cap) {
    d->declared_cap = d->declared_cap ? d->declared_cap * 2 : 8;
    d->declared = (SpecRefRegistryEntry *)realloc(
        d->declared, d->declared_cap * sizeof(SpecRefRegistryEntry));
  }
  d->declared[d->declared_len].key = som_strdup(key);
  som_strlist_init(&d->declared[d->declared_len].values);
  som_strlist_push_copy(&d->declared[d->declared_len].values, value);
  d->declared_len++;
}

int spec_reference_declarations_has(const SpecReferenceDeclarations *d,
                                    const char *key, const char *id) {
  for (size_t i = 0; i < d->declared_len; i++) {
    if (strcmp(d->declared[i].key, key) == 0) {
      return som_strlist_contains(&d->declared[i].values, id);
    }
  }
  return 0;
}

/* ---- keyed string maps (key → SomMap) ------------------------------------ */

/* The headlines of each `@sectionId` registry (key → id → headline), and the
   aliases computed over a field's targets (joined targets → name → id). */
typedef SpecRefKeyedMap KeyedMap;
typedef SpecRefKeyedMaps KeyedMaps;

static void keyed_maps_init(KeyedMaps *m) {
  m->items = NULL;
  m->len = 0;
  m->cap = 0;
}

static SomMap *keyed_maps_get(const KeyedMaps *m, const char *key) {
  for (size_t i = 0; i < m->len; i++) {
    if (strcmp(m->items[i].key, key) == 0) {
      return &m->items[i].map;
    }
  }
  return NULL;
}

/* The map under `key`, added empty when missing. Borrowed. */
static SomMap *keyed_maps_put(KeyedMaps *m, const char *key) {
  SomMap *hit = keyed_maps_get(m, key);
  if (hit != NULL) {
    return hit;
  }
  if (m->len == m->cap) {
    m->cap = m->cap ? m->cap * 2 : 8;
    m->items = (KeyedMap *)realloc(m->items, m->cap * sizeof(KeyedMap));
  }
  m->items[m->len].key = som_strdup(key);
  som_map_init(&m->items[m->len].map);
  return &m->items[m->len++].map;
}

static void keyed_maps_free(KeyedMaps *m) {
  for (size_t i = 0; i < m->len; i++) {
    free(m->items[i].key);
    som_map_free(&m->items[i].map);
  }
  free(m->items);
  keyed_maps_init(m);
}

/* The aliases of a field's `@sectionId` registries (rule 8): computed over the
   union of its targets, so a name two of them carry names neither. Cached in
   `cache` by the joined targets; borrowed. */
static const SomMap *aliases_of(KeyedMaps *cache, const KeyedMaps *headlines,
                                const SomStrList *targets) {
  char *key = som_strlist_join(targets, ",");
  SomMap *hit = keyed_maps_get(cache, key);
  if (hit == NULL) {
    SomMap all;
    som_map_init(&all);
    for (size_t t = 0; t < targets->len; t++) {
      const SomMap *h = keyed_maps_get(headlines, targets->items[t]);
      for (size_t k = 0; h != NULL && k < h->len; k++) {
        som_map_set(&all, h->entries[k].key, h->entries[k].val);
      }
    }
    hit = keyed_maps_put(cache, key);
    som_map_free(hit);
    spec_reference_aliases(&all, hit);
    som_map_free(&all);
  }
  free(key);
  return hit;
}

const SomMap *spec_reference_declarations_aliases(SpecReferenceDeclarations *d,
                                                  const SomStrList *targets) {
  return aliases_of(&d->alias_cache, &d->headlines, targets);
}

void spec_reference_declarations_merge(SpecReferenceDeclarations *into,
                                       const SpecReferenceDeclarations *from) {
  for (size_t i = 0; i < from->declared_len; i++) {
    const SpecRefRegistryEntry *e = &from->declared[i];
    for (size_t k = 0; k < e->values.len; k++) {
      declarations_add(into, e->key, e->values.items[k]);
    }
  }
  for (size_t i = 0; i < from->headlines.len; i++) {
    const SomMap *h = &from->headlines.items[i].map;
    SomMap *to = keyed_maps_put(&into->headlines, from->headlines.items[i].key);
    for (size_t k = 0; k < h->len; k++) {
      som_map_set(to, h->entries[k].key, h->entries[k].val);
    }
  }
}

void spec_reference_declarations_free(SpecReferenceDeclarations *d) {
  for (size_t i = 0; i < d->declared_len; i++) {
    free(d->declared[i].key);
    som_strlist_free(&d->declared[i].values);
  }
  free(d->declared);
  keyed_maps_free(&d->headlines);
  keyed_maps_free(&d->alias_cache);
  spec_reference_declarations_init(d);
}

/* ---- phase 4: @OneOf/@Case instances (csmb6) ----------------------------- */

/* Adds `full` and every ancestor prefix of it to the section-path set. A
   container's own discriminator form lives at `<container>/<form>`, so the
   container path is always a prefix of a populated path. */
static void add_prefixes(SomStrList *set, const char *full) {
  SomBuf b;
  som_buf_init(&b);
  for (const char *p = full;; p++) {
    if (*p == '/' || *p == '\0') {
      char *prefix = som_strdup_n(b.data != NULL ? b.data : "", b.len);
      set_add(set, prefix);
      free(prefix);
      if (*p == '\0') {
        break;
      }
    }
    som_buf_putc(&b, *p);
  }
  som_buf_free(&b);
}

/* Every section-instance path present in `doc`: each stored value path plus all
   of its ancestor prefixes, sorted. */
static void document_section_paths(const SpecDocument *doc, SomStrList *out) {
  som_strlist_init(out);
  SomStrList groups[4];
  spec_document_content_paths(doc, &groups[0]);
  spec_document_form_paths(doc, &groups[1]);
  spec_document_list_paths(doc, &groups[2]);
  spec_document_headline_paths(doc, &groups[3]);
  for (size_t g = 0; g < 4; g++) {
    for (size_t i = 0; i < groups[g].len; i++) {
      add_prefixes(out, groups[g].items[i]);
    }
    som_strlist_free(&groups[g]);
  }
  strlist_sort(out);
}

/* Instance-tier `@OneOf`/`@Case` check (csmb6): for every `@OneOf` container
   instance present in `doc`, verify the populated case subsections match the
   chosen discriminator value. */
static void validate_one_of_instances(const SpecReflection *refl,
                                      const SpecDocument *doc,
                                      SpecValidationErrors *out) {
  SomStrList section_paths;
  document_section_paths(doc, &section_paths);

  for (size_t pi = 0; pi < section_paths.len; pi++) {
    const char *path = section_paths.items[pi];
    SpecResolution res;
    if (!spec_reflection_resolve(refl, path, &res)) {
      continue;
    }
    const SpecClass *cls = res.target_class;
    spec_resolution_free(&res);
    if (cls == NULL) {
      continue;
    }
    const SpecAnnotation *one_of = annotation_named(&cls->annotations, "OneOf");
    if (one_of == NULL) {
      continue;
    }
    const char *discriminator =
        som_json_as_str(spec_annotation_argument(one_of, "discriminator"));
    if (discriminator == NULL || discriminator[0] == '\0') {
      continue;
    }

    /* Read the chosen discriminator value from the container's own @Form. */
    const SpecField *form_holder = NULL;
    for (size_t i = 0; i < cls->fields_len && form_holder == NULL; i++) {
      const SpecField *f = &cls->fields[i];
      if (strcmp(f->kind, SPEC_FIELD_KIND_FORM) != 0) {
        continue;
      }
      for (size_t j = 0; j < f->form_fields_len; j++) {
        if (strcmp(f->form_fields[j].name, discriminator) == 0) {
          form_holder = f;
          break;
        }
      }
    }
    if (form_holder == NULL) {
      continue; /* static tier flagged the mismatch */
    }
    SomBuf fb;
    som_buf_init(&fb);
    som_buf_puts(&fb, path);
    som_buf_puts(&fb, "/");
    som_buf_puts(&fb, spec_reflection_field_segment(form_holder));
    char *form_path = som_buf_take(&fb);
    /* The discriminator is an enum: under review it reads as its old value. */
    char *chosen = som_typed_reading(
        spec_document_form_field(doc, form_path, discriminator));
    free(form_path);
    if (chosen == NULL || chosen[0] == '\0') {
      free(chosen);
      continue; /* no case chosen yet */
    }

    /* Inspect each case-bound subsection: present + not-selected → mismatch. */
    SomStrList present_for_chosen;
    som_strlist_init(&present_for_chosen);
    for (size_t i = 0; i < cls->fields_len; i++) {
      const SpecField *f = &cls->fields[i];
      SomStrList cases;
      som_strlist_init(&cases);
      for (size_t a = 0; a < f->annotations.len; a++) {
        const SpecAnnotation *ann = &f->annotations.items[a];
        if (strcmp(ann->name, "Case") != 0) {
          continue;
        }
        const char *value =
            som_json_as_str(spec_annotation_argument(ann, "value"));
        if (value != NULL) {
          set_add(&cases, case_constant(value));
        }
      }
      if (cases.len == 0) {
        som_strlist_free(&cases);
        continue; /* common subsection — always allowed */
      }
      som_buf_init(&fb);
      som_buf_puts(&fb, path);
      som_buf_puts(&fb, "/");
      som_buf_puts(&fb, spec_reflection_field_segment(f));
      char *child_path = som_buf_take(&fb);
      if (!spec_document_has_values_under(doc, child_path)) {
        free(child_path);
        som_strlist_free(&cases);
        continue;
      }
      if (som_strlist_contains(&cases, chosen)) {
        som_strlist_push_copy(&present_for_chosen, f->name);
      } else {
        strlist_sort(&cases);
        char *joined = som_strlist_join(&cases, ", ");
        SomBuf mb;
        som_buf_init(&mb);
        som_buf_puts(&mb, "subsection \"");
        som_buf_puts(&mb, f->name);
        som_buf_puts(&mb, "\" is present but the chosen ");
        som_buf_puts(&mb, discriminator);
        som_buf_puts(&mb, "=\"");
        som_buf_puts(&mb, chosen);
        som_buf_puts(&mb, "\" does not select it (cases: ");
        som_buf_puts(&mb, joined);
        som_buf_puts(&mb, ")");
        free(joined);
        errors_push(out, child_path, SPEC_VALIDATION_CODE_ONE_OF_CASE_MISMATCH,
                    som_buf_take(&mb));
      }
      free(child_path);
      som_strlist_free(&cases);
    }
    if (present_for_chosen.len > 1) {
      strlist_sort(&present_for_chosen);
      char *joined = som_strlist_join(&present_for_chosen, ", ");
      SomBuf mb;
      som_buf_init(&mb);
      som_buf_puts(&mb, "chosen ");
      som_buf_puts(&mb, discriminator);
      som_buf_puts(&mb, "=\"");
      som_buf_puts(&mb, chosen);
      som_buf_puts(&mb, "\" selects more than one populated subsection (");
      som_buf_puts(&mb, joined);
      som_buf_puts(&mb, ") — at most one case subsection may be present");
      free(joined);
      errors_push(out, path, SPEC_VALIDATION_CODE_ONE_OF_CASE_MISMATCH,
                  som_buf_take(&mb));
    }
    som_strlist_free(&present_for_chosen);
    free(chosen);
  }
  som_strlist_free(&section_paths);
}

/* ---- phase 5: refersTo instances (csrb3) --------------------------------- */

/* A resolved form section: its path, the class it sits on (which carries the
   `@SectionId` a registry key is written against) and the form field itself. */
typedef struct {
  char *path;
  const SpecClass *cls;
  const SpecField *field;
} FormInstance;

/* The section id part of a registry key written `<SECTIONID>.<slot>`. A key
   with no dot is malformed — the static tier reports it — and is treated whole
   here so it simply fails to match any section id. Owned result. */
static char *registry_section_id(const char *target) {
  const char *dot = strchr(target, '.');
  if (dot == NULL || dot == target) {
    return som_strdup(target);
  }
  return som_strdup_n(target, (size_t)(dot - target));
}

/* The registry section ids that are **in scope** for `doc` (csre2): the
   `@SectionId` of every class reachable from a document root the document
   actually uses. Anything outside this set is absent from the document by
   construction — precisely the case the dangling-reference check must not call
   an error. A document spanning several roots contributes the union. */
static void registry_scope(const SpecReflection *refl, const SpecDocument *doc,
                           SomStrList *out) {
  som_strlist_init(out);
  SomMap root_types;
  spec_document_root_types(refl, doc, &root_types);

  for (size_t i = 0; i < root_types.len; i++) {
    SomStrList names;
    spec_reflection_reachable_class_names(refl, root_types.entries[i].key,
                                          &names);
    for (size_t j = 0; j < names.len; j++) {
      const SpecClass *cls =
          spec_model_class_named(refl->model, names.items[j]);
      if (cls != NULL && cls->section_id != NULL &&
          cls->section_id[0] != '\0') {
        set_add(out, cls->section_id);
      }
    }
    som_strlist_free(&names);
  }
  som_map_free(&root_types);
}

/* Every form instance in `doc` with its field and the class it sits on, in path
   order — the shape both the reference and the count check sweep. A form
   resolution names the form *field*, not a class — the section id a registry
   key is written against belongs to the class the form sits on, so the owner is
   resolved from the parent path. `*out` is owned; release with
   `form_instances_free`. */
static void resolved_forms(const SpecReflection *refl, const SpecDocument *doc,
                           FormInstance **out, size_t *out_len) {
  SomStrList form_paths;
  spec_document_form_paths(doc, &form_paths);
  strlist_sort(&form_paths);
  FormInstance *forms = (FormInstance *)calloc(
      form_paths.len ? form_paths.len : 1, sizeof(FormInstance));
  size_t forms_len = 0;
  for (size_t i = 0; i < form_paths.len; i++) {
    const char *path = form_paths.items[i];
    SpecResolution res;
    if (!spec_reflection_resolve(refl, path, &res)) {
      continue;
    }
    int usable =
        res.field != NULL && strcmp(res.kind, SPEC_NODE_KIND_FORM) == 0;
    const SpecField *field = res.field;
    spec_resolution_free(&res);
    if (!usable) {
      continue;
    }
    const char *slash = strrchr(path, '/');
    if (slash == NULL || slash == path) {
      continue;
    }
    char *parent = som_strdup_n(path, (size_t)(slash - path));
    SpecResolution pres;
    const SpecClass *cls = NULL;
    if (spec_reflection_resolve(refl, parent, &pres)) {
      cls = pres.target_class;
      spec_resolution_free(&pres);
    }
    free(parent);
    if (cls == NULL) {
      continue;
    }
    forms[forms_len].path = som_strdup(path);
    forms[forms_len].cls = cls;
    forms[forms_len].field = field;
    forms_len++;
  }
  som_strlist_free(&form_paths);
  *out = forms;
  *out_len = forms_len;
}

static void form_instances_free(FormInstance *forms, size_t len) {
  for (size_t i = 0; i < len; i++) {
    free(forms[i].path);
  }
  free(forms);
}

/* What `doc` declares for the reference check, from its resolved `forms`:
   per registry key the ids its entries carry, and per `@sectionId` key the
   headline of each entry (the source of the references by name, rule 8). The
   instance tier resolves a document's references against its own; the
   document-set check against those of every document of the set. `*out`
   initialised here. */
static void reference_declarations(const SpecReflection *refl,
                                   const SpecDocument *doc,
                                   const FormInstance *forms, size_t forms_len,
                                   SpecReferenceDeclarations *out) {
  spec_reference_declarations_init(out);
  /* Every form instance contributes `<SECTIONID>.<formField>`. */
  for (size_t i = 0; i < forms_len; i++) {
    const char *section_id = forms[i].cls->section_id;
    if (section_id == NULL || section_id[0] == '\0') {
      continue;
    }
    for (size_t j = 0; j < forms[i].field->form_fields_len; j++) {
      const FormFieldSpec *ff = &forms[i].field->form_fields[j];
      char *raw = typed_value(
          spec_document_form_field(doc, forms[i].path, ff->name), ff);
      if (raw == NULL) {
        continue;
      }
      char *value = trim_dup(raw);
      free(raw);
      if (value[0] != '\0') {
        SomBuf kb;
        som_buf_init(&kb);
        som_buf_puts(&kb, section_id);
        som_buf_puts(&kb, ".");
        som_buf_puts(&kb, ff->name);
        char *key = som_buf_take(&kb);
        declarations_add(out, key, value);
        free(key);
      }
      free(value);
    }
  }

  /* 1b. Declare the per-item section ids under the reserved `@sectionId` slot.
     The key is the *element class's* section id, not the `-LST` container's: a
     target names the entry, so `FRE.@sectionId` reads as "an id of some
     functional-requirement entry". That half is what makes a registry keeping
     its id nowhere but the section id referenceable at all. */
  SomStrList list_paths;
  spec_document_list_paths(doc, &list_paths);
  strlist_sort(&list_paths);
  for (size_t i = 0; i < list_paths.len; i++) {
    const char *list_path = list_paths.items[i];
    const char *pattern = "";
    const char *stem = NULL;
    SpecResolution lres;
    if (spec_reflection_resolve(refl, list_path, &lres)) {
      if (lres.field != NULL) {
        pattern = lres.field->section_id_pattern;
        stem = lres.field->name;
      }
      spec_resolution_free(&lres);
    }
    if (stem == NULL) {
      const char *slash = strrchr(list_path, '/');
      stem = slash != NULL ? slash + 1 : list_path;
    }
    const SomStrList *items = spec_document_list_items(doc, list_path);
    if (items == NULL) {
      continue;
    }
    for (size_t j = 0; j < items->len; j++) {
      const char *item_path = items->items[j];
      const SpecClass *element_class = NULL;
      SpecResolution ires;
      if (spec_reflection_resolve(refl, item_path, &ires)) {
        element_class = ires.target_class;
        spec_resolution_free(&ires);
      }
      if (element_class == NULL || element_class->section_id == NULL ||
          element_class->section_id[0] == '\0') {
        continue;
      }
      char *item_id = spec_effective_list_item_section_id(
          spec_document_item_section_id(doc, item_path), pattern,
          (long long)j + 1, stem);
      SomBuf kb;
      som_buf_init(&kb);
      som_buf_puts(&kb, element_class->section_id);
      som_buf_puts(&kb, "." SPEC_SECTION_ID_SLOT);
      char *key = som_buf_take(&kb);
      declarations_add(out, key, item_id);
      const char *headline = spec_document_headline(doc, item_path);
      char *applied =
          spec_apply_inline_marks_text(headline != NULL ? headline : "", 0);
      som_map_set(keyed_maps_put(&out->headlines, key), item_id, applied);
      free(applied);
      free(key);
      free(item_id);
    }
  }
  som_strlist_free(&list_paths);
}

void spec_reference_declarations(const SpecReflection *refl,
                                 const SpecDocument *doc,
                                 SpecReferenceDeclarations *out) {
  FormInstance *forms = NULL;
  size_t forms_len = 0;
  resolved_forms(refl, doc, &forms, &forms_len);
  reference_declarations(refl, doc, forms, forms_len, out);
  form_instances_free(forms, forms_len);
}

void spec_reference_values(const SpecReflection *refl, const SpecDocument *doc,
                           SpecReferenceValues *out) {
  out->items = NULL;
  out->len = 0;
  out->cap = 0;
  FormInstance *forms = NULL;
  size_t forms_len = 0;
  resolved_forms(refl, doc, &forms, &forms_len);
  for (size_t i = 0; i < forms_len; i++) {
    for (size_t j = 0; j < forms[i].field->form_fields_len; j++) {
      const FormFieldSpec *ff = &forms[i].field->form_fields[j];
      if (ff->refers_to.len == 0) {
        continue;
      }
      char *raw = typed_value(
          spec_document_form_field(doc, forms[i].path, ff->name), ff);
      if (raw == NULL) {
        continue;
      }
      char *trimmed = trim_dup(raw);
      int empty = trimmed[0] == '\0';
      free(trimmed);
      if (empty) {
        free(raw);
        continue;
      }
      if (out->len == out->cap) {
        out->cap = out->cap ? out->cap * 2 : 8;
        out->items = (SpecReferenceValue *)realloc(
            out->items, out->cap * sizeof(SpecReferenceValue));
      }
      out->items[out->len].path = som_strdup(forms[i].path);
      out->items[out->len].field = ff;
      out->items[out->len].value = raw;
      out->len++;
    }
  }
  form_instances_free(forms, forms_len);
}

void spec_reference_values_free(SpecReferenceValues *v) {
  for (size_t i = 0; i < v->len; i++) {
    free(v->items[i].path);
    free(v->items[i].value);
  }
  free(v->items);
  v->items = NULL;
  v->len = 0;
  v->cap = 0;
}

void spec_registry_scope(const SpecReflection *refl, const SpecDocument *doc,
                         SomStrList *out) {
  registry_scope(refl, doc, out);
}

char *spec_registry_section_id(const char *target) {
  return registry_section_id(target);
}

/* Instance-tier cross-registry reference check (csrb3): every id written into a
   `refersTo` form field must be declared by some entry of one of its target
   registries *in this document*. Two sweeps over the document's form sections
   (declare, then resolve), so it costs one extra walk rather than a resolve per
   reference. An empty value is not a dangling reference — it means "not filled
   in yet", the schema-completeness concern this validator leaves to its
   caller. */
static void validate_reference_instances(const SpecReflection *refl,
                                         const SpecDocument *doc,
                                         SpecValidationErrors *out) {
  SomStrList scope;
  registry_scope(refl, doc, &scope);

  /* Resolve every form path once; both sweeps read the same resolutions. */
  FormInstance *forms = NULL;
  size_t forms_len = 0;
  resolved_forms(refl, doc, &forms, &forms_len);

  /* 1. Declare. */
  SpecReferenceDeclarations decl;
  reference_declarations(refl, doc, forms, forms_len, &decl);

  /* 2. Resolve. */
  for (size_t i = 0; i < forms_len; i++) {
    for (size_t j = 0; j < forms[i].field->form_fields_len; j++) {
      const FormFieldSpec *ff = &forms[i].field->form_fields[j];
      if (ff->refers_to.len == 0) {
        continue;
      }
      char *raw = typed_value(
          spec_document_form_field(doc, forms[i].path, ff->name), ff);
      if (raw == NULL) {
        continue;
      }
      char *value = trim_dup(raw);
      free(raw);
      if (value[0] == '\0') {
        free(value);
        continue;
      }

      /* One id, unless the field says it holds several. Decidable without the
         registries, so it is checked before the scope test below. */
      if (!ff->multiple) {
        SomStrList ids;
        som_strlist_init(&ids);
        const char *mseg = value;
        while (1) {
          const char *comma = strchr(mseg, ',');
          char *piece = comma == NULL
                            ? som_strdup(mseg)
                            : som_strdup_n(mseg, (size_t)(comma - mseg));
          char *id = trim_dup(piece);
          free(piece);
          if (id[0] != '\0') {
            som_strlist_push(&ids, id);
          } else {
            free(id);
          }
          if (comma == NULL) {
            break;
          }
          mseg = comma + 1;
        }
        if (ids.len > 1) {
          char *joined = som_strlist_join(&ids, ", ");
          char num[32];
          snprintf(num, sizeof num, "%zu", ids.len);
          SomBuf mb;
          som_buf_init(&mb);
          som_buf_puts(&mb, "form field \"");
          som_buf_puts(&mb, ff->name);
          som_buf_puts(&mb, "\" holds ");
          som_buf_puts(&mb, num);
          som_buf_puts(&mb, " references (");
          som_buf_puts(&mb, joined);
          som_buf_puts(&mb, ") but takes one");
          free(joined);
          errors_push(out, forms[i].path,
                      SPEC_VALIDATION_CODE_MULTIPLE_REFERENCES,
                      som_buf_take(&mb));
        }
        som_strlist_free(&ids);
      }

      /* Every target must be in scope, not merely one of them: a disjunction
         says the id may come from any of the listed registries, so one absent
         registry is enough to make "no registry declares it" unsound — the id
         could legitimately be declared by the one this document cannot see. */
      int all_in_scope = 1;
      for (size_t t = 0; t < ff->refers_to.len; t++) {
        char *rid = registry_section_id(ff->refers_to.items[t]);
        int in_scope = som_strlist_contains(&scope, rid);
        free(rid);
        if (!in_scope) {
          all_in_scope = 0;
          break;
        }
      }
      if (!all_in_scope) {
        free(value);
        continue;
      }

      /* A value naming several ids writes them comma-separated, so each segment
         resolves independently. A value is valid when it resolves in **any**
         listed registry. */
      const char *seg = value;
      while (1) {
        const char *comma = strchr(seg, ',');
        char *piece = comma == NULL ? som_strdup(seg)
                                    : som_strdup_n(seg, (size_t)(comma - seg));
        char *id = trim_dup(piece);
        free(piece);
        if (id[0] != '\0') {
          int resolves = 0;
          for (size_t t = 0; t < ff->refers_to.len && !resolves; t++) {
            resolves = spec_reference_declarations_has(
                &decl, ff->refers_to.items[t], id);
          }
          if (!resolves) {
            resolves = som_map_get(spec_reference_declarations_aliases(
                                       &decl, &ff->refers_to),
                                   id) != NULL;
          }
          if (!resolves) {
            char *targets = som_strlist_join(&ff->refers_to, ", ");
            SomBuf mb;
            som_buf_init(&mb);
            som_buf_puts(&mb, "form field \"");
            som_buf_puts(&mb, ff->name);
            som_buf_puts(&mb, "\" references \"");
            som_buf_puts(&mb, id);
            som_buf_puts(&mb, "\", which no entry of ");
            som_buf_puts(&mb,
                         ff->refers_to.len == 1 ? "registry " : "registries ");
            som_buf_puts(&mb, targets);
            som_buf_puts(&mb, " declares");
            free(targets);
            errors_push(out, forms[i].path,
                        SPEC_VALIDATION_CODE_DANGLING_REFERENCE,
                        som_buf_take(&mb));
          }
        }
        free(id);
        if (comma == NULL) {
          break;
        }
        seg = comma + 1;
      }
      free(value);
    }
  }

  form_instances_free(forms, forms_len);
  spec_reference_declarations_free(&decl);
  som_strlist_free(&scope);
}

/* ---- phase 6: stated counts (vsctsa43) ----------------------------------- */

/* An entry: a list item whose element class carries a `@SectionId`. Both
   pointers borrow (the id from the model, the item path from the document). */
typedef struct {
  const char *section_id;
  const char *item_path;
} CountEntry;

/* Whether some form member of `item_path` — a form at `<item>/<member>` —
   declares the filter's form field and holds one of its values in it (trimmed;
   a typed value under review read as its old value, `read_proposed`: with its
   marks accepted, as `spec_derived_numbers` reads it when asked to). */
static int item_holds(const SpecReflection *refl, const SpecDocument *doc,
                      const SomStrList *form_paths, const char *item_path,
                      const SpecPlaceFilter *filter, int marks_mode) {
  const char *field = filter->field;
  size_t item_len = strlen(item_path);
  for (size_t i = 0; i < form_paths->len; i++) {
    const char *path = form_paths->items[i];
    const char *slash = strrchr(path, '/');
    if (slash == NULL || slash == path || (size_t)(slash - path) != item_len ||
        strncmp(path, item_path, item_len) != 0) {
      continue;
    }
    SpecResolution res;
    if (!spec_reflection_resolve(refl, path, &res)) {
      continue;
    }
    const SpecField *spec = res.field;
    spec_resolution_free(&res);
    if (spec == NULL) {
      continue;
    }
    for (size_t k = 0; k < spec->form_fields_len; k++) {
      if (strcmp(spec->form_fields[k].name, field) != 0) {
        continue;
      }
      const char *stored = spec_document_form_field(doc, path, field);
      if (stored == NULL) {
        continue;
      }
      char *raw;
      if (marks_mode < 0) {
        raw = typed_value(stored, &spec->form_fields[k]);
      } else {
        raw = strchr(stored, '{') == NULL
                  ? som_strdup(stored)
                  : spec_apply_inline_marks_text(stored, marks_mode);
      }
      char *v = trim_dup(raw);
      free(raw);
      const char *one = v;
      int match = v[0] != '\0' && spec_place_filter_matches(filter, &one, 1);
      free(v);
      if (match) {
        return 1;
      }
    }
  }
  return 0;
}

/* Whether `item_path` lies beneath `owner` (`<owner>/...`). */
static int item_in_scope(const char *item_path, const char *owner) {
  size_t n = strlen(owner);
  return strncmp(item_path, owner, n) == 0 && item_path[n] == '/';
}

/* How many entries `target` counts: every entry of section id `X` for target
   `X`, only those holding `v` in form field `f` for `X.f=v`, and those holding
   either alternative for `X.f=a|b`. A target written `./...` counts only the
   entries beneath `owner`, the section holding the form, one written `../...`
   those beneath its parent; any other target counts the whole document.
   `marks_mode` as `item_holds` reads it. */
static long long count_target(const SpecReflection *refl,
                              const SpecDocument *doc,
                              const SomStrList *form_paths,
                              const CountEntry *entries, size_t entries_len,
                              const SpecPlaceFilter *target, const char *owner,
                              int marks_mode) {
  long long n = 0;
  char *within = spec_place_filter_within(target, owner);
  for (size_t i = 0; i < entries_len; i++) {
    if (strcmp(entries[i].section_id, target->section_id) != 0)
      continue;
    if (within != NULL && !item_in_scope(entries[i].item_path, within))
      continue;
    if (target->field != NULL &&
        !item_holds(refl, doc, form_paths, entries[i].item_path, target,
                    marks_mode)) {
      continue;
    }
    n++;
  }
  free(within);
  return n;
}

/* Reads every `countOf` target as a SpecPlaceFilter into `out` (`count`
   entries, initialised here); 0 when one is no filter or names entries the
   document's root cannot reach (`scope`), which makes the count undecidable.
   Release with `count_filters_free`. */
static int count_filters(const SomStrList *count_of, const SomStrList *scope,
                         SpecPlaceFilter **out) {
  SpecPlaceFilter *filters = (SpecPlaceFilter *)calloc(
      count_of->len ? count_of->len : 1, sizeof(SpecPlaceFilter));
  for (size_t t = 0; t < count_of->len; t++) {
    int ok = spec_place_filter_try_parse_count(count_of->items[t], &filters[t]);
    if (ok) {
      char *rid = registry_section_id(filters[t].section_id);
      ok = som_strlist_contains(scope, rid);
      free(rid);
    }
    if (!ok) {
      for (size_t k = 0; k <= t; k++)
        spec_place_filter_free(&filters[k]);
      free(filters);
      *out = NULL;
      return 0;
    }
  }
  *out = filters;
  return 1;
}

static void count_filters_free(SpecPlaceFilter *filters, size_t n) {
  if (filters == NULL)
    return;
  for (size_t i = 0; i < n; i++)
    spec_place_filter_free(&filters[i]);
  free(filters);
}

/* Whether `s` is a non-empty run of ASCII digits (`^[0-9]+$`). */
static int all_digits(const char *s) {
  if (s[0] == '\0') {
    return 0;
  }
  for (; *s != '\0'; s++) {
    if (*s < '0' || *s > '9') {
      return 0;
    }
  }
  return 1;
}

/* Whether the digit string `digits` names the number `n`. Compared as decimal
   text (leading zeros stripped), so a stated value too large for any integer
   type is simply unequal rather than overflowing. */
static int digits_equal(const char *digits, long long n) {
  while (digits[0] == '0' && digits[1] != '\0') {
    digits++;
  }
  SomBuf b;
  som_buf_init(&b);
  som_buf_puti(&b, n);
  char *text = som_buf_take(&b);
  int eq = strcmp(digits, text) == 0;
  free(text);
  return eq;
}

/* Instance-tier stated-count check (vsctsa43): every non-empty value of a
   `countOf` form field must be a whole number equal to the number of entries
   the document holds.

   An **entry** is a list item whose element class carries `@SectionId(X)`. A
   target `X` counts every such entry; `X.f=v` counts only the entries one of
   whose own forms — a form member of the entry, at `<item>/<member>` — holds
   `v` in form field `f`, and `X.f=a|b` those holding either alternative. A
   target is read as a SpecPlaceFilter. The count is the sum over the
   targets. As with the reference check, a target whose section id the
   document's root cannot reach — or that is no filter at all — makes the
   field undecidable here, so it is skipped rather than reported, and an empty
   value is completeness, not a count. */
static void validate_count_instances(const SpecReflection *refl,
                                     const SpecDocument *doc,
                                     SpecValidationErrors *out) {
  FormInstance *forms = NULL;
  size_t forms_len = 0;
  resolved_forms(refl, doc, &forms, &forms_len);
  int any = 0;
  for (size_t i = 0; i < forms_len && !any; i++) {
    for (size_t j = 0; j < forms[i].field->form_fields_len && !any; j++) {
      any = forms[i].field->form_fields[j].count_of.len > 0;
    }
  }
  if (!any) {
    form_instances_free(forms, forms_len);
    return;
  }
  SomStrList scope;
  registry_scope(refl, doc, &scope);

  /* Every entry, by its class's section id. */
  CountEntry *entries = NULL;
  size_t entries_len = 0;
  size_t entries_cap = 0;
  SomStrList list_paths;
  spec_document_list_paths(doc, &list_paths);
  strlist_sort(&list_paths);
  for (size_t i = 0; i < list_paths.len; i++) {
    const SomStrList *items =
        spec_document_list_items(doc, list_paths.items[i]);
    if (items == NULL) {
      continue;
    }
    for (size_t j = 0; j < items->len; j++) {
      const SpecClass *cls = NULL;
      SpecResolution ires;
      if (spec_reflection_resolve(refl, items->items[j], &ires)) {
        cls = ires.target_class;
        spec_resolution_free(&ires);
      }
      if (cls == NULL || cls->section_id == NULL ||
          cls->section_id[0] == '\0') {
        continue;
      }
      if (entries_len == entries_cap) {
        entries_cap = entries_cap ? entries_cap * 2 : 8;
        entries =
            (CountEntry *)realloc(entries, entries_cap * sizeof(CountEntry));
      }
      entries[entries_len].section_id = cls->section_id;
      entries[entries_len].item_path = items->items[j];
      entries_len++;
    }
  }

  SomStrList form_paths;
  spec_document_form_paths(doc, &form_paths);

  for (size_t i = 0; i < forms_len; i++) {
    for (size_t j = 0; j < forms[i].field->form_fields_len; j++) {
      const FormFieldSpec *ff = &forms[i].field->form_fields[j];
      if (ff->count_of.len == 0) {
        continue;
      }
      char *raw = typed_value(
          spec_document_form_field(doc, forms[i].path, ff->name), ff);
      if (raw == NULL) {
        continue;
      }
      char *stated = trim_dup(raw);
      free(raw);
      if (stated[0] == '\0') {
        free(stated);
        continue;
      }
      /* A target that is no filter, or whose entries the root cannot reach,
         makes the count undecidable here: skipped, never reported. */
      SpecPlaceFilter *filters = NULL;
      if (!count_filters(&ff->count_of, &scope, &filters)) {
        free(stated);
        continue;
      }
      const char *last_slash = strrchr(forms[i].path, '/');
      char *owner = last_slash == NULL
                        ? som_strdup("")
                        : som_strdup_n(forms[i].path,
                                       (size_t)(last_slash - forms[i].path));
      long long counted = 0;
      for (size_t t = 0; t < ff->count_of.len; t++) {
        counted += count_target(refl, doc, &form_paths, entries, entries_len,
                                &filters[t], owner, -1);
      }
      count_filters_free(filters, ff->count_of.len);
      free(owner);
      if (!all_digits(stated)) {
        char *targets = som_strlist_join(&ff->count_of, " + ");
        SomBuf mb;
        som_buf_init(&mb);
        som_buf_puts(&mb, "form field \"");
        som_buf_puts(&mb, ff->name);
        som_buf_puts(&mb, "\" states \"");
        som_buf_puts(&mb, stated);
        som_buf_puts(&mb,
                     "\", which is not a whole number \xE2\x80\x94 it counts ");
        som_buf_puts(&mb, targets);
        som_buf_puts(&mb, ", of which the document holds ");
        som_buf_puti(&mb, counted);
        free(targets);
        errors_push(out, forms[i].path, SPEC_VALIDATION_CODE_COUNT_MISMATCH,
                    som_buf_take(&mb));
      } else if (!digits_equal(stated, counted)) {
        char *targets = som_strlist_join(&ff->count_of, " + ");
        SomBuf mb;
        som_buf_init(&mb);
        som_buf_puts(&mb, "form field \"");
        som_buf_puts(&mb, ff->name);
        som_buf_puts(&mb, "\" states ");
        som_buf_puts(&mb, stated);
        som_buf_puts(&mb, ", but the document holds ");
        som_buf_puti(&mb, counted);
        som_buf_puts(&mb, " (counting ");
        som_buf_puts(&mb, targets);
        som_buf_puts(&mb, ")");
        free(targets);
        errors_push(out, forms[i].path, SPEC_VALIDATION_CODE_COUNT_MISMATCH,
                    som_buf_take(&mb));
      }
      free(stated);
    }
  }

  som_strlist_free(&form_paths);
  som_strlist_free(&list_paths);
  free(entries);
  som_strlist_free(&scope);
  form_instances_free(forms, forms_len);
}

/* ---- phase 7: derived values (uamtc10) ----------------------------------- */

/* Whether `s` reads as `^-?[0-9]+(\.[0-9]+)?$`. */
static int is_number_text(const char *s) {
  if (*s == '-') {
    s++;
  }
  if (*s < '0' || *s > '9') {
    return 0;
  }
  while (*s >= '0' && *s <= '9') {
    s++;
  }
  if (*s == '.') {
    s++;
    if (*s < '0' || *s > '9') {
      return 0;
    }
    while (*s >= '0' && *s <= '9') {
      s++;
    }
  }
  return *s == '\0';
}

static double pow10_int(int exponent) {
  double v = 1.0;
  int n = exponent < 0 ? -exponent : exponent;
  for (int i = 0; i < n; i++) {
    v *= 10.0;
  }
  return exponent < 0 ? 1.0 / v : v;
}

/* Appends `v` to `b`: as a whole number when it is one, else with up to 17
   significant digits. */
static void buf_put_number(SomBuf *b, double v) {
  char text[64];
  if (v > -9e18 && v < 9e18 && (double)(long long)v == v) {
    som_buf_puti(b, (long long)v);
    return;
  }
  snprintf(text, sizeof(text), "%.17g", v);
  /* Prefer the shortest text that reads back as the same double. */
  for (int prec = 1; prec <= 17; prec++) {
    char shorter[64];
    snprintf(shorter, sizeof(shorter), "%.*g", prec, v);
    if (strtod(shorter, NULL) == v) {
      som_buf_puts(b, shorter);
      return;
    }
  }
  som_buf_puts(b, text);
}

/* The spec of form field `name` of the form at `path`, or NULL when `path` is
   no form or the form declares no such field. */
static const FormFieldSpec *form_field_spec_at(const SpecReflection *refl,
                                               const char *path,
                                               const char *name) {
  SpecResolution res;
  if (!spec_reflection_resolve(refl, path, &res)) {
    return NULL;
  }
  const FormFieldSpec *found = NULL;
  if (strcmp(res.kind, SPEC_NODE_KIND_FORM) == 0 && res.field != NULL) {
    for (size_t k = 0; k < res.field->form_fields_len; k++) {
      if (strcmp(res.field->form_fields[k].name, name) == 0) {
        found = &res.field->form_fields[k];
        break;
      }
    }
  }
  spec_resolution_free(&res);
  return found;
}

/* The number the filled form field `spec` of the form at `path` contributes:
   an enum value its 1-based position among the enum's values, any other a
   number written `^-?[0-9]+(\.[0-9]+)?$`. Returns 0 when it is empty or
   unreadable (undecidable). */
static int number_of(const SpecDocument *doc, const char *path,
                     const FormFieldSpec *spec, double *out) {
  char *raw =
      typed_value(spec_document_form_field(doc, path, spec->name), spec);
  if (raw == NULL) {
    return 0;
  }
  char *v = trim_dup(raw);
  free(raw);
  int ok = 0;
  if (v[0] != '\0') {
    if (spec->enum_values.len > 0) {
      for (size_t k = 0; k < spec->enum_values.len; k++) {
        if (strcmp(spec->enum_values.items[k], v) == 0) {
          *out = (double)(k + 1);
          ok = 1;
          break;
        }
      }
    } else if (is_number_text(v)) {
      *out = strtod(v, NULL);
      ok = 1;
    }
  }
  free(v);
  return ok;
}

/* One ranked instance. `path` borrows from the form instances, `name` from
   the model; `stated` is owned. */
typedef struct {
  const char *path;
  const char *name;
  char *stated;
  double score;
  int has_rank;
  long long rank;
} RankEntry;

typedef struct {
  char *key; /* owned: class#field#rankField */
  RankEntry *items;
  size_t len;
  size_t cap;
} RankGroup;

/* Instance-tier derived-value check (uamtc10): a `productOf` field must hold
   the product of its operands, and a `rankOf` field must rank the instances of
   its form by their score, highest first.

   **Operands.** A plain operand is a field of the same form; `F.x` is field
   `x` of the form `F` beside it, at `<owner>/F` where `<owner>` is the section
   holding this form. A numeric operand contributes its number, an enum operand
   its 1-based position among the enum's values. When the value or any operand
   is empty — or an operand is unreadable, which other checks report — the
   product is undecidable and is skipped; a stated value that is no number is
   reported regardless.

   **Precision.** The stated number is held to the precision it is written in:
   `2.8` matches 0.7 × 4.0, and `15` matches 3 × 5, but `2.9` does not.

   **Ranks.** Over every instance of the same form whose rank and score are
   both filled, the ranks must be the whole numbers 1 to n, each once, and an
   instance may not rank below one that scores lower. Equal scores take their
   ranks in any order. Each offending instance is reported once.

   The phase's findings, products and ranks together, are stable-sorted by
   form path. */
static void validate_derived_values(const SpecReflection *refl,
                                    const SpecDocument *doc,
                                    SpecValidationErrors *out) {
  FormInstance *forms = NULL;
  size_t forms_len = 0;
  resolved_forms(refl, doc, &forms, &forms_len);
  int any = 0;
  for (size_t i = 0; i < forms_len && !any; i++) {
    for (size_t j = 0; j < forms[i].field->form_fields_len && !any; j++) {
      const FormFieldSpec *ff = &forms[i].field->form_fields[j];
      any = ff->product_of.len > 0 || ff->rank_of != NULL;
    }
  }
  if (!any) {
    form_instances_free(forms, forms_len);
    return;
  }

  /* This phase's findings start here; they are ordered by path at the end. */
  size_t first = out->len;
  RankGroup *groups = NULL;
  size_t groups_len = 0;
  size_t groups_cap = 0;

  for (size_t i = 0; i < forms_len; i++) {
    const char *path = forms[i].path;
    const char *last_slash = strrchr(path, '/');
    char *owner = last_slash == NULL
                      ? som_strdup("")
                      : som_strdup_n(path, (size_t)(last_slash - path));
    for (size_t j = 0; j < forms[i].field->form_fields_len; j++) {
      const FormFieldSpec *ff = &forms[i].field->form_fields[j];
      if (ff->product_of.len > 0) {
        char *raw =
            typed_value(spec_document_form_field(doc, path, ff->name), ff);
        char *stated = raw == NULL ? NULL : trim_dup(raw);
        free(raw);
        if (stated != NULL && stated[0] != '\0') {
          double product = 1.0;
          int decidable = 1;
          for (size_t t = 0; t < ff->product_of.len && decidable; t++) {
            const char *operand = ff->product_of.items[t];
            const char *dot = strchr(operand, '.');
            char *opath;
            const char *oname;
            if (dot == NULL) {
              opath = som_strdup(path);
              oname = operand;
            } else {
              SomBuf pb;
              som_buf_init(&pb);
              som_buf_puts(&pb, owner);
              som_buf_putc(&pb, '/');
              som_buf_putn(&pb, operand, (size_t)(dot - operand));
              opath = som_buf_take(&pb);
              oname = dot + 1;
            }
            const FormFieldSpec *ospec = form_field_spec_at(refl, opath, oname);
            double n = 0.0;
            if (ospec == NULL || !number_of(doc, opath, ospec, &n)) {
              decidable = 0;
            } else {
              product *= n;
            }
            free(opath);
          }
          if (!is_number_text(stated)) {
            char *operands = som_strlist_join(&ff->product_of, " \xC3\x97 ");
            SomBuf mb;
            som_buf_init(&mb);
            som_buf_puts(&mb, "form field \"");
            som_buf_puts(&mb, ff->name);
            som_buf_puts(&mb, "\" states \"");
            som_buf_puts(&mb, stated);
            som_buf_puts(
                &mb,
                "\", which is not a number \xE2\x80\x94 it is the product ");
            som_buf_puts(&mb, operands);
            free(operands);
            errors_push(out, path, SPEC_VALIDATION_CODE_DERIVED_VALUE_MISMATCH,
                        som_buf_take(&mb));
          } else if (decidable) {
            const char *sdot = strchr(stated, '.');
            int decimals = sdot == NULL ? 0 : (int)strlen(sdot + 1);
            double tolerance = 0.5 * pow10_int(-decimals) + 1e-9;
            double diff = strtod(stated, NULL) - product;
            if (diff < 0) {
              diff = -diff;
            }
            if (diff > tolerance) {
              char *operands = som_strlist_join(&ff->product_of, " \xC3\x97 ");
              SomBuf mb;
              som_buf_init(&mb);
              som_buf_puts(&mb, "form field \"");
              som_buf_puts(&mb, ff->name);
              som_buf_puts(&mb, "\" states ");
              som_buf_puts(&mb, stated);
              som_buf_puts(&mb, ", but ");
              som_buf_puts(&mb, operands);
              som_buf_puts(&mb, " gives ");
              buf_put_number(&mb, product);
              free(operands);
              errors_push(out, path,
                          SPEC_VALIDATION_CODE_DERIVED_VALUE_MISMATCH,
                          som_buf_take(&mb));
            }
          }
        }
        free(stated);
      }
      if (ff->rank_of != NULL) {
        char *raw =
            typed_value(spec_document_form_field(doc, path, ff->name), ff);
        char *stated = raw == NULL ? NULL : trim_dup(raw);
        free(raw);
        const FormFieldSpec *sspec =
            form_field_spec_at(refl, path, ff->rank_of);
        double score = 0.0;
        if (stated != NULL && stated[0] != '\0' && sspec != NULL &&
            number_of(doc, path, sspec, &score)) {
          SomBuf kb;
          som_buf_init(&kb);
          som_buf_puts(&kb, forms[i].cls != NULL ? forms[i].cls->name : "");
          som_buf_putc(&kb, '#');
          som_buf_puts(&kb, forms[i].field->name);
          som_buf_putc(&kb, '#');
          som_buf_puts(&kb, ff->name);
          char *key = som_buf_take(&kb);
          RankGroup *g = NULL;
          for (size_t k = 0; k < groups_len; k++) {
            if (strcmp(groups[k].key, key) == 0) {
              g = &groups[k];
              break;
            }
          }
          if (g == NULL) {
            if (groups_len == groups_cap) {
              groups_cap = groups_cap ? groups_cap * 2 : 4;
              groups =
                  (RankGroup *)realloc(groups, groups_cap * sizeof(RankGroup));
            }
            g = &groups[groups_len++];
            g->key = key;
            g->items = NULL;
            g->len = 0;
            g->cap = 0;
          } else {
            free(key);
          }
          if (g->len == g->cap) {
            g->cap = g->cap ? g->cap * 2 : 4;
            g->items =
                (RankEntry *)realloc(g->items, g->cap * sizeof(RankEntry));
          }
          RankEntry *e = &g->items[g->len++];
          e->path = path;
          e->name = ff->name;
          e->stated = stated;
          e->score = score;
          e->has_rank = 0;
          e->rank = 0;
          stated = NULL;
        }
        free(stated);
      }
    }
    free(owner);
  }

  for (size_t gi = 0; gi < groups_len; gi++) {
    RankGroup *g = &groups[gi];
    long long n = (long long)g->len;
    for (size_t k = 0; k < g->len; k++) {
      RankEntry *e = &g->items[k];
      /* A rank too long for any integer type is out of 1..n anyway. */
      if (all_digits(e->stated)) {
        e->has_rank = 1;
        e->rank = strlen(e->stated) > 18 ? n + 1 : strtoll(e->stated, NULL, 10);
      }
    }
    for (size_t k = 0; k < g->len; k++) {
      RankEntry *e = &g->items[k];
      SomBuf mb;
      som_buf_init(&mb);
      int problem = 0;
      if (!e->has_rank) {
        som_buf_puts(&mb, "states \"");
        som_buf_puts(&mb, e->stated);
        som_buf_puts(&mb, "\", which is not a whole number");
        problem = 1;
      } else {
        size_t uses = 0;
        for (size_t o = 0; o < g->len; o++) {
          if (g->items[o].has_rank && g->items[o].rank == e->rank) {
            uses++;
          }
        }
        if (e->rank < 1 || e->rank > n || uses > 1) {
          som_buf_puts(&mb, "states rank ");
          som_buf_puti(&mb, e->rank);
          som_buf_puts(&mb, ", but the ");
          som_buf_puti(&mb, n);
          som_buf_puts(&mb, " ranked entries take the ranks 1 to ");
          som_buf_puti(&mb, n);
          som_buf_puts(&mb, ", each once");
          problem = 1;
        } else {
          for (size_t o = 0; o < g->len; o++) {
            const RankEntry *other = &g->items[o];
            if (other->has_rank && other->score < e->score &&
                other->rank < e->rank) {
              som_buf_puts(&mb, "ranks ");
              som_buf_puti(&mb, e->rank);
              som_buf_puts(&mb, " with score ");
              buf_put_number(&mb, e->score);
              som_buf_puts(&mb, ", below an entry ranked ");
              som_buf_puti(&mb, other->rank);
              som_buf_puts(&mb, " with the lower score ");
              buf_put_number(&mb, other->score);
              problem = 1;
              break;
            }
          }
        }
      }
      char *problem_text = som_buf_take(&mb);
      if (problem) {
        SomBuf eb;
        som_buf_init(&eb);
        som_buf_puts(&eb, "form field \"");
        som_buf_puts(&eb, e->name);
        som_buf_puts(&eb, "\" ");
        som_buf_puts(&eb, problem_text);
        errors_push(out, e->path, SPEC_VALIDATION_CODE_DERIVED_VALUE_MISMATCH,
                    som_buf_take(&eb));
      }
      free(problem_text);
    }
  }

  for (size_t gi = 0; gi < groups_len; gi++) {
    for (size_t k = 0; k < groups[gi].len; k++) {
      free(groups[gi].items[k].stated);
    }
    free(groups[gi].items);
    free(groups[gi].key);
  }
  free(groups);
  form_instances_free(forms, forms_len);

  /* Like every phase's group, the findings are ordered by path; the sort is
     stable (insertion), so a path's own findings keep the order they were
     found in — product findings before rank findings. */
  for (size_t i = first + 1; i < out->len; i++) {
    SpecValidationError moving = out->items[i];
    size_t j = i;
    while (j > first && strcmp(out->items[j - 1].path, moving.path) > 0) {
      out->items[j] = out->items[j - 1];
      j--;
    }
    out->items[j] = moving;
  }
}

/* ---- phase 8: generation units (SOM §11.2 `units`) ----------------------- */

/* A stored comma-joined `units` value (SOM §11.2) as its unit ids, written into
 * `out` (initialised by the callee): split at the commas, each trimmed, empty
 * pieces dropped; NULL reads as none. */
static void split_units(const char *units, SomStrList *out) {
  som_strlist_init(out);
  if (units == NULL) {
    return;
  }
  const char *p = units;
  for (;;) {
    const char *comma = strchr(p, ',');
    size_t n = comma != NULL ? (size_t)(comma - p) : strlen(p);
    char *piece = som_strdup_n(p, n);
    char *id = trim_dup(piece);
    free(piece);
    if (id[0] != '\0') {
      som_strlist_push(out, id);
    } else {
      free(id);
    }
    if (comma == NULL) {
      break;
    }
    p = comma + 1;
  }
}

/* `CE-` followed by one or more capital letters — the area-code shape
 * (`^CE-[A-Z]+$`). */
static int is_unit_area_code(const char *s) {
  if (strncmp(s, "CE-", 3) != 0 || s[3] == '\0') {
    return 0;
  }
  for (const char *q = s + 3; *q != '\0'; q++) {
    if (*q < 'A' || *q > 'Z') {
      return 0;
    }
  }
  return 1;
}

/* A class *routes* when it carries `@CodeSpecKind` or declares a field that
 * carries one. */
static int class_routes(const SpecReflection *refl, const char *name) {
  const SpecClass *cls = spec_model_class_named(refl->model, name);
  if (cls == NULL) {
    return 0;
  }
  if (spec_annotations_have(&cls->annotations, "CodeSpecKind")) {
    return 1;
  }
  for (size_t i = 0; i < cls->fields_len; i++) {
    if (spec_annotations_have(&cls->fields[i].annotations, "CodeSpecKind")) {
      return 1;
    }
  }
  return 0;
}

/* Whether any class reachable from `type` (itself included) routes. */
static int reach_routes(const SpecReflection *refl, const char *type) {
  SomStrList names;
  spec_reflection_reachable_class_names(refl, type, &names);
  int hit = 0;
  for (size_t i = 0; !hit && i < names.len; i++) {
    hit = class_routes(refl, names.items[i]);
  }
  som_strlist_free(&names);
  return hit;
}

/* Whether the section `res` resolves to routes anything to CodeSpecs — the
 * `unitsUnrouted` test. A class node (root, section, complex, complex list
 * item) routes when any class reachable from its class routes. Any other node
 * (a content, scalar or enum leaf, a form, a list, a scalar list item) routes
 * when its field carries `@CodeSpecKind`, when the class declaring it — the
 * class at the parent path — carries one, or when it is a list of complex items
 * some class reachable from whose element class routes. */
static int routes_to_code_specs(const SpecReflection *refl,
                                const SpecResolution *res) {
  if (res->target_class != NULL) {
    return reach_routes(refl, res->target_class->name);
  }
  const SpecField *field = res->field;
  if (field == NULL) {
    return 0;
  }
  if (spec_annotations_have(&field->annotations, "CodeSpecKind")) {
    return 1;
  }
  const char *slash = strrchr(res->path, '/');
  if (slash != NULL && slash > res->path) {
    char *parent = som_strdup_n(res->path, (size_t)(slash - res->path));
    SpecResolution owner;
    int owner_routes = 0;
    if (spec_reflection_resolve(refl, parent, &owner)) {
      owner_routes = owner.target_class != NULL &&
                     spec_annotations_have(&owner.target_class->annotations,
                                           "CodeSpecKind");
      spec_resolution_free(&owner);
    }
    free(parent);
    if (owner_routes) {
      return 1;
    }
  }
  return strcmp(field->kind, SPEC_FIELD_KIND_LIST) == 0 &&
         field->element_is_complex && field->element_type[0] != '\0' &&
         reach_routes(refl, field->element_type);
}

static char *quoted_message(const char *before, const char *value,
                            const char *after) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, before);
  som_buf_puts(&b, value);
  som_buf_puts(&b, after);
  return som_buf_take(&b);
}

/* Instance-tier generation-unit check (SOM §11.2, phase 8).

   A **generation-unit entry** is a list item whose class carries
   `@NoArtifact(generation)` and declares a form field `unitId`; a **mapping**
   is a list item whose class carries `@NoArtifact(generation)` and declares a
   form field `area`; an **emitter** is such a list item declaring a form
   field `emitter`. All three are recognised by these facts, never by class
   name. Entries and mappings are visited in sorted list-path order, each
   list's items in their stored order — that order decides which of two
   entries declaring one `unitId` is "the second". An entry or mapping whose
   form holds no value at all is absence (an item just added), not a finding.

   Findings, at the list item's path for the register and at the section's
   path for `units`: `duplicateUnitId`, `unitBuildsNothing`,
   `unitAreaMalformed`, `unitEmitterUnknown`, then per section carrying
   `units` one `unknownUnit` per undeclared id (in the order written) and
   `unitsUnrouted`. The group is sorted by path, stably, like every phase's. */
static void validate_generation_units(const SpecReflection *refl,
                                      const SpecDocument *doc,
                                      SpecValidationErrors *out) {
  size_t first = out->len;
  SomStrList declared;
  som_strlist_init(&declared);
  SomStrList list_paths;
  spec_document_list_paths(doc, &list_paths);
  strlist_sort(&list_paths);
  for (size_t li = 0; li < list_paths.len; li++) {
    const SomStrList *items =
        spec_document_list_items(doc, list_paths.items[li]);
    for (size_t ii = 0; items != NULL && ii < items->len; ii++) {
      const char *item = items->items[ii];
      SpecResolution res;
      if (!spec_reflection_resolve(refl, item, &res)) {
        continue;
      }
      const SpecClass *cls = res.target_class;
      spec_resolution_free(&res);
      if (cls == NULL || !spec_generation_is_register(cls)) {
        continue;
      }

      const SpecField *unit_form =
          spec_generation_form_declaring(cls, "unitId");
      if (unit_form != NULL) {
        char *form_path =
            spec_path_join(item, spec_reflection_field_segment(unit_form));
        SomStrList names;
        spec_document_form_field_names(doc, form_path, &names);
        if (names.len > 0) {
          const char *raw_id =
              spec_document_form_field(doc, form_path, "unitId");
          char *id = trim_dup(raw_id != NULL ? raw_id : "");
          if (id[0] != '\0') {
            if (som_strlist_contains(&declared, id)) {
              errors_push(out, item, SPEC_VALIDATION_CODE_DUPLICATE_UNIT_ID,
                          quoted_message("generation unit \"", id,
                                         "\" is declared twice"));
            } else {
              som_strlist_push_copy(&declared, id);
            }
          }
          const char *raw_target =
              spec_document_form_field(doc, form_path, "deploymentTarget");
          const char *raw_component =
              spec_document_form_field(doc, form_path, "component");
          char *target = trim_dup(raw_target != NULL ? raw_target : "");
          char *component =
              trim_dup(raw_component != NULL ? raw_component : "");
          if (target[0] == '\0' && component[0] == '\0') {
            errors_push(out, item, SPEC_VALIDATION_CODE_UNIT_BUILDS_NOTHING,
                        quoted_message("generation unit \"", id,
                                       "\" builds neither a deploymentTarget "
                                       "nor a component"));
          }
          free(target);
          free(component);
          free(id);
        }
        som_strlist_free(&names);
        free(form_path);
      }

      const SpecField *area_form = spec_generation_form_declaring(cls, "area");
      if (area_form != NULL) {
        char *form_path =
            spec_path_join(item, spec_reflection_field_segment(area_form));
        const char *raw_area = spec_document_form_field(doc, form_path, "area");
        char *area = trim_dup(raw_area != NULL ? raw_area : "");
        if (area[0] != '\0' && !is_unit_area_code(area)) {
          errors_push(
              out, item, SPEC_VALIDATION_CODE_UNIT_AREA_MALFORMED,
              quoted_message("mapping area \"", area,
                             "\" is not an area code (CE-\xe2\x80\xa6)"));
        }
        free(area);
        free(form_path);
      }

      const SpecField *emitter_form =
          spec_generation_form_declaring(cls, "emitter");
      if (emitter_form != NULL) {
        char *form_path =
            spec_path_join(item, spec_reflection_field_segment(emitter_form));
        const char *raw_emitter =
            spec_document_form_field(doc, form_path, "emitter");
        char *emitter = trim_dup(raw_emitter != NULL ? raw_emitter : "");
        if (emitter[0] != '\0' && !spec_is_standard_emitter(emitter)) {
          SomBuf known;
          som_buf_init(&known);
          som_buf_puts(&known, "\" is no standard emitter (");
          for (size_t k = 0; k < SPEC_STANDARD_EMITTERS_LEN; k++) {
            if (k > 0) {
              som_buf_puts(&known, ", ");
            }
            som_buf_puts(&known, SPEC_STANDARD_EMITTERS[k]);
          }
          som_buf_puts(&known, ")");
          char *after = som_buf_take(&known);
          errors_push(out, item, SPEC_VALIDATION_CODE_UNIT_EMITTER_UNKNOWN,
                      quoted_message("emitter \"", emitter, after));
          free(after);
        }
        free(emitter);
        free(form_path);
      }
    }
  }
  som_strlist_free(&list_paths);

  SomStrList unit_paths;
  spec_document_units_paths(doc, &unit_paths);
  strlist_sort(&unit_paths);
  for (size_t i = 0; i < unit_paths.len; i++) {
    const char *path = unit_paths.items[i];
    SomStrList ids;
    split_units(spec_document_units(doc, path), &ids);
    for (size_t k = 0; k < ids.len; k++) {
      if (!som_strlist_contains(&declared, ids.items[k])) {
        errors_push(out, path, SPEC_VALIDATION_CODE_UNKNOWN_UNIT,
                    quoted_message("units names \"", ids.items[k],
                                   "\", which no generation unit declares"));
      }
    }
    som_strlist_free(&ids);
    SpecResolution res;
    if (spec_reflection_resolve(refl, path, &res)) {
      if (!routes_to_code_specs(refl, &res)) {
        errors_push(out, path, SPEC_VALIDATION_CODE_UNITS_UNROUTED,
                    som_strdup("units is set on a section that routes nothing "
                               "to CodeSpecs"));
      }
      spec_resolution_free(&res);
    }
  }
  som_strlist_free(&unit_paths);
  som_strlist_free(&declared);

  /* The group is ordered by path; the sort is stable (insertion), so a path's
     own findings keep the order they were found in. */
  for (size_t i = first + 1; i < out->len; i++) {
    SpecValidationError moving = out->items[i];
    size_t j = i;
    while (j > first && strcmp(out->items[j - 1].path, moving.path) > 0) {
      out->items[j] = out->items[j - 1];
      j--;
    }
    out->items[j] = moving;
  }
}

/* ---- section ids named in prose (phase 12) ------------------------------- */

static int has_chars(const char *s) { return s != NULL && s[0] != '\0'; }

void spec_document_root_types(const SpecReflection *refl,
                              const SpecDocument *doc, SomMap *out) {
  som_map_init(out);
  SomStrList groups[4];
  spec_document_content_paths(doc, &groups[0]);
  spec_document_form_paths(doc, &groups[1]);
  spec_document_list_paths(doc, &groups[2]);
  spec_document_headline_paths(doc, &groups[3]);
  for (size_t g = 0; g < 4; g++) {
    for (size_t i = 0; i < groups[g].len; i++) {
      const char *path = groups[g].items[i];
      const char *slash = strchr(path, '/');
      char *segment = slash == NULL
                          ? som_strdup(path)
                          : som_strdup_n(path, (size_t)(slash - path));
      const SpecRoot *root = spec_reflection_root_for_segment(refl, segment);
      free(segment);
      if (root != NULL) {
        som_map_set(out, root->type, "");
      }
    }
    som_strlist_free(&groups[g]);
  }
}

int spec_prose_form_field(const FormFieldSpec *ff) {
  char *base = som_scalar_base(ff->type);
  int text = base == NULL || base[0] == '\0' || strcmp(base, "String") == 0;
  free(base);
  return text && ff->enum_values.len == 0 && ff->refers_to.len == 0 &&
         !ff->code && !ff->url && ff->count_of.len == 0 &&
         ff->product_of.len == 0 && ff->rank_of == NULL;
}

static void prose_values_push(SpecProseValues *v, const char *path,
                              const char *field, const char *text) {
  if (v->len == v->cap) {
    v->cap = v->cap ? v->cap * 2 : 8;
    v->items =
        (SpecProseValue *)realloc(v->items, v->cap * sizeof(SpecProseValue));
  }
  v->items[v->len].path = som_strdup(path);
  v->items[v->len].field = field == NULL ? NULL : som_strdup(field);
  v->items[v->len].text = som_strdup(text);
  v->len++;
}

void spec_prose_values(const SpecReflection *refl, const SpecDocument *doc,
                       SpecProseValues *out) {
  memset(out, 0, sizeof(*out));
  SomStrList content_paths;
  spec_document_content_paths(doc, &content_paths);
  strlist_sort(&content_paths);
  for (size_t i = 0; i < content_paths.len; i++) {
    const char *path = content_paths.items[i];
    SpecResolution res;
    if (!spec_reflection_resolve(refl, path, &res))
      continue;
    int prose = strcmp(res.kind, SPEC_NODE_KIND_CONTENT) == 0 ||
                strcmp(res.kind, SPEC_NODE_KIND_FORM) == 0 ||
                (strcmp(res.kind, SPEC_NODE_KIND_SECTION) == 0 &&
                 res.target_class == NULL);
    int embedded = spec_prose_field_is_embedded(res.field);
    spec_resolution_free(&res);
    if (!prose || embedded)
      continue;
    const char *text = spec_document_content(doc, path);
    if (has_chars(text))
      prose_values_push(out, path, NULL, text);
  }
  som_strlist_free(&content_paths);

  SomStrList form_paths;
  spec_document_form_paths(doc, &form_paths);
  strlist_sort(&form_paths);
  for (size_t i = 0; i < form_paths.len; i++) {
    const char *path = form_paths.items[i];
    SpecResolution res;
    if (!spec_reflection_resolve(refl, path, &res))
      continue;
    const SpecField *field = res.field;
    int form = strcmp(res.kind, SPEC_NODE_KIND_FORM) == 0;
    spec_resolution_free(&res);
    if (!form || field == NULL)
      continue;
    for (size_t k = 0; k < field->form_fields_len; k++) {
      const FormFieldSpec *ff = &field->form_fields[k];
      if (!spec_prose_form_field(ff))
        continue;
      const char *value = spec_document_form_field(doc, path, ff->name);
      if (has_chars(value))
        prose_values_push(out, path, ff->name, value);
    }
  }
  som_strlist_free(&form_paths);
}

void spec_prose_values_free(SpecProseValues *v) {
  for (size_t i = 0; i < v->len; i++) {
    free(v->items[i].path);
    free(v->items[i].field);
    free(v->items[i].text);
  }
  free(v->items);
  memset(v, 0, sizeof(*v));
}

void spec_item_section_ids(const SpecReflection *refl, const SpecDocument *doc,
                           SomMap *ids) {
  SomStrList list_paths;
  spec_document_list_paths(doc, &list_paths);
  for (size_t i = 0; i < list_paths.len; i++) {
    const char *list_path = list_paths.items[i];
    const char *pattern = "";
    const char *stem = NULL;
    SpecResolution lres;
    if (spec_reflection_resolve(refl, list_path, &lres)) {
      if (lres.field != NULL) {
        pattern = lres.field->section_id_pattern;
        stem = lres.field->name;
      }
      spec_resolution_free(&lres);
    }
    if (stem == NULL) {
      const char *slash = strrchr(list_path, '/');
      stem = slash != NULL ? slash + 1 : list_path;
    }
    const SomStrList *items = spec_document_list_items(doc, list_path);
    for (size_t j = 0; items != NULL && j < items->len; j++) {
      char *id = spec_effective_list_item_section_id(
          spec_document_item_section_id(doc, items->items[j]), pattern,
          (long long)j + 1, stem);
      som_map_set(ids, id, "");
      free(id);
    }
  }
  som_strlist_free(&list_paths);
}

void spec_section_id_names(const SpecReflection *refl, const SomMap *roots,
                           SpecSectionIdNames *out) {
  som_map_init(&out->fixed);
  som_map_init(&out->model_ids);
  som_map_init(&out->stems);
  for (size_t r = 0; r < roots->len; r++) {
    SomStrList names;
    spec_reflection_reachable_class_names(refl, roots->entries[r].key, &names);
    for (size_t n = 0; n < names.len; n++) {
      const SpecClass *c = spec_model_class_named(refl->model, names.items[n]);
      if (c == NULL)
        continue;
      if (has_chars(c->section_id))
        som_map_set(&out->fixed, c->section_id, "");
      for (size_t f = 0; f < c->fields_len; f++) {
        const SpecField *field = &c->fields[f];
        if (has_chars(field->section_id))
          som_map_set(&out->fixed, field->section_id, "");
        const char *pattern = field->section_id_pattern;
        size_t plen = pattern == NULL ? 0 : strlen(pattern);
        if (plen > 3 && strcmp(pattern + plen - 3, "xxx") == 0) {
          char *stem = som_strdup_n(pattern, plen - 3);
          som_map_set(&out->stems, stem, "");
          free(stem);
        }
      }
    }
    som_strlist_free(&names);
  }
  for (size_t i = 0; i < refl->model->classes_len; i++) {
    const SpecClass *c = refl->model->classes[i].cls;
    if (has_chars(c->section_id))
      som_map_set(&out->model_ids, c->section_id, "");
    for (size_t f = 0; f < c->fields_len; f++) {
      if (has_chars(c->fields[f].section_id))
        som_map_set(&out->model_ids, c->fields[f].section_id, "");
    }
  }
}

void spec_section_id_names_free(SpecSectionIdNames *n) {
  som_map_free(&n->fixed);
  som_map_free(&n->model_ids);
  som_map_free(&n->stems);
}

/* `^[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*$`: section-id shaped. */
static int section_id_shaped(const char *id) {
  if (id[0] < 'A' || id[0] > 'Z')
    return 0;
  int after_hyphen = 0;
  for (const char *p = id + 1; *p != '\0'; p++) {
    if (*p == '-') {
      if (after_hyphen)
        return 0;
      after_hyphen = 1;
    } else if ((*p >= 'A' && *p <= 'Z') || (*p >= '0' && *p <= '9')) {
      after_hyphen = 0;
    } else {
      return 0;
    }
  }
  return !after_hyphen;
}

int spec_section_id_names_is_model_id(const SpecSectionIdNames *n,
                                      const char *id) {
  if (!section_id_shaped(id))
    return 0;
  if (som_map_get(&n->model_ids, id) != NULL)
    return 1;
  const char *dash = strchr(id, '-');
  if (dash == NULL)
    return 0;
  char *first = som_strdup_n(id, (size_t)(dash - id));
  int known = som_map_get(&n->model_ids, first) != NULL;
  free(first);
  return known;
}

int spec_section_id_names_in_scope_stem(const SpecSectionIdNames *n,
                                        const char *id) {
  size_t len = strlen(id);
  for (size_t i = 0; i < n->stems.len; i++) {
    const char *stem = n->stems.entries[i].key;
    size_t slen = strlen(stem);
    if (len > slen && strncmp(id, stem, slen) == 0)
      return 1;
  }
  return 0;
}

/* Phase 12: the section ids a value's prose names (`danglingProseReference`,
   `tom_specs_model_rules.md` §6.2.8). A same-document reference `[ID]` must
   name a section of the document: a section the document's roots reach in the
   model (its fixed section id) or a list item it holds (its effective id). A
   candidate is section-id shaped, its first segment a section id of the model
   (an `[x]` or `[1]` names no section). A bare id counts only when it starts
   with the item-id stem of a list whose entries the document can hold
   (`INEN-INTE-` of `INEN-INTE-xxx`); one of a registry out of scope is another
   document's, resolved in the set (`crossProseReferenceDangling`). Read:
   content leaves and form preambles holding prose, and the text form fields
   that are no reference, enum, code, URL or stated value; embedded members are
   not prose. */
static void validate_prose_references(const SpecReflection *refl,
                                      const SpecDocument *doc,
                                      SpecValidationErrors *out) {
  SomMap roots;
  spec_document_root_types(refl, doc, &roots);
  if (roots.len == 0) {
    som_map_free(&roots);
    return;
  }
  SpecSectionIdNames names;
  spec_section_id_names(refl, &roots, &names);
  som_map_free(&roots);
  SomMap known;
  som_map_init(&known);
  for (size_t i = 0; i < names.fixed.len; i++)
    som_map_set(&known, names.fixed.entries[i].key, "");
  spec_item_section_ids(refl, doc, &known);

  SpecProseValues values;
  spec_prose_values(refl, doc, &values);
  for (size_t i = 0; i < values.len; i++) {
    const SpecProseValue *v = &values.items[i];
    if (strchr(v->text, '-') == NULL && strchr(v->text, '[') == NULL)
      continue;
    char *where = som_strdup("the text");
    if (v->field != NULL) {
      SomBuf w;
      som_buf_init(&w);
      som_buf_puts(&w, "form field \"");
      som_buf_puts(&w, v->field);
      som_buf_putc(&w, '"');
      free(where);
      where = som_buf_take(&w);
    }
    SpecProseReferences refs;
    spec_prose_references(v->text, &refs);
    SomMap seen;
    som_map_init(&seen);
    for (size_t k = 0; k < refs.same_document.len; k++) {
      const char *id = refs.same_document.items[k];
      if (!spec_section_id_names_is_model_id(&names, id) ||
          som_map_get(&known, id) != NULL || som_map_get(&seen, id) != NULL)
        continue;
      som_map_set(&seen, id, "");
      SomBuf b;
      som_buf_init(&b);
      som_buf_puts(&b, where);
      som_buf_puts(&b, " names [");
      som_buf_puts(&b, id);
      som_buf_puts(&b, "], which names no section of the document");
      errors_push(out, v->path, SPEC_VALIDATION_CODE_DANGLING_PROSE_REFERENCE,
                  som_buf_take(&b));
    }
    for (size_t k = 0; k < refs.bare.len; k++) {
      const char *id = refs.bare.items[k];
      if (!spec_section_id_names_in_scope_stem(&names, id) ||
          som_map_get(&known, id) != NULL || som_map_get(&seen, id) != NULL)
        continue;
      som_map_set(&seen, id, "");
      SomBuf b;
      som_buf_init(&b);
      som_buf_puts(&b, where);
      som_buf_puts(&b, " names ");
      som_buf_puts(&b, id);
      som_buf_puts(&b, ", which names no section of the document");
      errors_push(out, v->path, SPEC_VALIDATION_CODE_DANGLING_PROSE_REFERENCE,
                  som_buf_take(&b));
    }
    som_map_free(&seen);
    spec_prose_references_free(&refs);
    free(where);
  }
  spec_prose_values_free(&values);
  som_map_free(&known);
  spec_section_id_names_free(&names);
}

/* ---- phase 13: the shape of a use case ----------------------------------- */

/* The first form field of `cls` whose form holds a field `name`; NULL when
   none. */
static const SpecField *uc_form_with(const SpecClass *cls, const char *name) {
  for (size_t i = 0; i < cls->fields_len; i++) {
    const SpecField *f = &cls->fields[i];
    if (f->kind == NULL || strcmp(f->kind, SPEC_FIELD_KIND_FORM) != 0)
      continue;
    for (size_t j = 0; j < f->form_fields_len; j++) {
      if (strcmp(f->form_fields[j].name, name) == 0)
        return f;
    }
  }
  return NULL;
}

/* One use case's steps, in list order. */
typedef struct {
  char *owner;      /* owned */
  SomStrList steps; /* owned copies */
} UcOwnerSteps;

typedef struct {
  const SpecDocument *doc;
  SomStrList items;          /* every list item with a class, in path order */
  const SpecClass **classes; /* parallel to `items` */
  SomMap item_index;         /* item → its index in `items` */
  SomMap list_of;            /* every list item → its list path */
  UcOwnerSteps *owners;
  size_t owners_len;
  size_t owners_cap;
  SomMap step_id;    /* step → its effective section id */
  SomMap step_owner; /* step → its use case */
} UcContext;

static const SpecClass *uc_class_of(const UcContext *u, const char *item) {
  const char *index = som_map_get(&u->item_index, item);
  return index == NULL ? NULL : u->classes[strtoul(index, NULL, 10)];
}

/* The nearest list item strictly above `path`; NULL when none. Owned. */
static char *uc_nearest_item(const UcContext *u, const char *path) {
  size_t n = strlen(path);
  for (;;) {
    while (n > 0 && path[n - 1] != '/')
      n--;
    if (n == 0)
      return NULL;
    n--;
    char *prefix = som_strdup_n(path, n);
    if (som_map_get(&u->list_of, prefix) != NULL)
      return prefix;
    free(prefix);
  }
}

static UcOwnerSteps *uc_owner_steps(const UcContext *u, const char *owner) {
  for (size_t i = 0; owner != NULL && i < u->owners_len; i++) {
    if (strcmp(u->owners[i].owner, owner) == 0)
      return &u->owners[i];
  }
  return NULL;
}

static UcOwnerSteps *uc_owner_steps_put(UcContext *u, const char *owner) {
  UcOwnerSteps *hit = uc_owner_steps(u, owner);
  if (hit != NULL)
    return hit;
  if (u->owners_len == u->owners_cap) {
    u->owners_cap = u->owners_cap ? u->owners_cap * 2 : 4;
    u->owners = (UcOwnerSteps *)realloc(u->owners,
                                        u->owners_cap * sizeof(UcOwnerSteps));
  }
  u->owners[u->owners_len].owner = som_strdup(owner);
  som_strlist_init(&u->owners[u->owners_len].steps);
  return &u->owners[u->owners_len++];
}

static int uc_cmp_owner(const void *a, const void *b) {
  return strcmp(((const UcOwnerSteps *)a)->owner,
                ((const UcOwnerSteps *)b)->owner);
}

/* `<item>/<segment of the form holding field>`. The form must exist. Owned. */
static char *uc_form_path(const UcContext *u, const char *item,
                          const char *field) {
  const SpecField *f = uc_form_with(uc_class_of(u, item), field);
  return spec_path_join(item, spec_reflection_field_segment(f));
}

/* Form field `field` of `item`, read with every inline mark rejected, trimmed;
   "" when its class has no form holding it. Owned. */
static char *uc_value(const UcContext *u, const char *item, const char *field) {
  const SpecClass *cls = uc_class_of(u, item);
  const SpecField *f = cls == NULL ? NULL : uc_form_with(cls, field);
  if (f == NULL)
    return som_strdup("");
  char *path = spec_path_join(item, spec_reflection_field_segment(f));
  const char *raw = spec_document_form_field(u->doc, path, field);
  free(path);
  char *applied = spec_apply_inline_marks_text(raw != NULL ? raw : "", 0);
  char *value = trim_dup(applied);
  free(applied);
  return value;
}

/* The step of `steps` whose effective id is `id`; NULL when none. Borrowed. */
static const char *uc_resolve(const UcContext *u, const UcOwnerSteps *steps,
                              const char *id) {
  for (size_t i = 0; steps != NULL && i < steps->steps.len; i++) {
    const char *sid = som_map_get(&u->step_id, steps->steps.items[i]);
    if (sid != NULL && strcmp(sid, id) == 0)
      return steps->steps.items[i];
  }
  return NULL;
}

/* Whether a step of another use case than `owner` has the id `id`. */
static int uc_elsewhere(const UcContext *u, const char *owner, const char *id) {
  for (size_t i = 0; i < u->step_id.len; i++) {
    if (strcmp(u->step_id.entries[i].val, id) != 0)
      continue;
    const char *o = som_map_get(&u->step_owner, u->step_id.entries[i].key);
    if (owner == NULL || o == NULL || strcmp(o, owner) != 0)
      return 1;
  }
  return 0;
}

/* `^(\d+)([a-z]+)$` over `word`, matched by hand (the runtime has no regex
   engine): the length of its number, or 0 when it is no label. */
static size_t uc_label_number_len(const char *word) {
  size_t n = 0;
  while (word[n] >= '0' && word[n] <= '9')
    n++;
  if (n == 0)
    return 0;
  size_t k = n;
  while (word[k] >= 'a' && word[k] <= 'z')
    k++;
  return k > n && word[k] == '\0' ? n : 0;
}

/* Builds "the <kind> step <id> is a step of another use case, ...". */
static char *uc_foreign_message(const char *kind, const char *id) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "the ");
  som_buf_puts(&b, kind);
  som_buf_puts(&b, " step ");
  som_buf_puts(&b, id);
  som_buf_puts(&b, " is a step of another use case, not of this one");
  return som_buf_take(&b);
}

/* Rule 1: the step numbers of each use case (sorted by use case) run 1 … n;
   the first mismatch of a use case is reported. */
static void uc_check_numbering(const UcContext *u, SpecValidationErrors *out) {
  if (u->owners_len == 0)
    return;
  UcOwnerSteps *sorted =
      (UcOwnerSteps *)malloc(u->owners_len * sizeof(UcOwnerSteps));
  memcpy(sorted, u->owners, u->owners_len * sizeof(UcOwnerSteps));
  qsort(sorted, u->owners_len, sizeof(UcOwnerSteps), uc_cmp_owner);
  for (size_t o = 0; o < u->owners_len; o++) {
    const SomStrList *list = &sorted[o].steps;
    SomStrList numbers;
    som_strlist_init(&numbers);
    for (size_t i = 0; i < list->len; i++)
      som_strlist_push(&numbers, uc_value(u, list->items[i], "stepNumber"));
    for (size_t i = 0; i < list->len; i++) {
      char expected[32];
      snprintf(expected, sizeof(expected), "%zu", i + 1);
      if (strcmp(numbers.items[i], expected) == 0)
        continue;
      SomBuf b;
      som_buf_init(&b);
      som_buf_puts(&b, "step ");
      som_buf_puti(&b, (long long)i + 1);
      som_buf_puts(&b, " of the use case is numbered \"");
      som_buf_puts(&b, numbers.items[i]);
      som_buf_puts(&b, "\"; the steps are numbered ");
      for (size_t k = 0; k < numbers.len; k++) {
        if (k > 0)
          som_buf_puts(&b, ", ");
        som_buf_puts(&b, numbers.items[k][0] == '\0' ? "?" : numbers.items[k]);
      }
      som_buf_puts(&b, ", not 1 \xe2\x80\xa6 ");
      som_buf_puti(&b, (long long)list->len);
      char *path = uc_form_path(u, list->items[i], "stepNumber");
      errors_push(out, path, SPEC_VALIDATION_CODE_USE_CASE_STEP_NUMBERING,
                  som_buf_take(&b));
      free(path);
      break;
    }
    som_strlist_free(&numbers);
  }
  free(sorted);
}

/* Rules 2–4 for one extension: its branch and resume steps, its label and its
   return. `labels` holds each use case's labels (label → first extension). */
static void uc_check_extension(const UcContext *u, const char *ext,
                               KeyedMaps *labels, SpecValidationErrors *out) {
  char *owner = uc_nearest_item(u, ext);
  const UcOwnerSteps *steps = uc_owner_steps(u, owner);

  char *branch = uc_value(u, ext, "branchPoint");
  const char *branch_step =
      branch[0] == '\0' ? NULL : uc_resolve(u, steps, branch);
  const SpecField *resume_form =
      uc_form_with(uc_class_of(u, ext), "resumeStep");
  char *resume =
      resume_form == NULL ? som_strdup("") : uc_value(u, ext, "resumeStep");
  if (branch[0] != '\0' && uc_resolve(u, steps, branch) == NULL &&
      uc_elsewhere(u, owner, branch)) {
    char *path = uc_form_path(u, ext, "branchPoint");
    errors_push(out, path, SPEC_VALIDATION_CODE_EXTENSION_TARGET_FOREIGN,
                uc_foreign_message("branch", branch));
    free(path);
  }
  if (resume[0] != '\0' && uc_resolve(u, steps, resume) == NULL &&
      uc_elsewhere(u, owner, resume)) {
    char *path = uc_form_path(u, ext, "resumeStep");
    errors_push(out, path, SPEC_VALIDATION_CODE_EXTENSION_TARGET_FOREIGN,
                uc_foreign_message("resume", resume));
    free(path);
  }

  /* The label names the branch step's number, once per use case. */
  const char *raw_headline = spec_document_headline(u->doc, ext);
  char *applied =
      spec_apply_inline_marks_text(raw_headline != NULL ? raw_headline : "", 0);
  char *word = trim_dup(applied);
  free(applied);
  size_t wlen = 0;
  while (word[wlen] != '\0' && !isspace((unsigned char)word[wlen]))
    wlen++;
  word[wlen] = '\0';
  size_t number_len = uc_label_number_len(word);
  if (number_len > 0) {
    SomMap *seen = keyed_maps_put(labels, owner != NULL ? owner : "");
    const char *first = som_map_get(seen, word);
    if (first != NULL) {
      SomBuf b;
      som_buf_init(&b);
      som_buf_puts(&b, "the label ");
      som_buf_puts(&b, word);
      som_buf_puts(&b, " is used by ");
      som_buf_puts(&b, first);
      som_buf_puts(&b, " too");
      errors_push(out, ext, SPEC_VALIDATION_CODE_EXTENSION_LABEL_MISMATCH,
                  som_buf_take(&b));
    } else {
      som_map_set(seen, word, ext);
    }
    if (branch_step != NULL) {
      char *number = uc_value(u, branch_step, "stepNumber");
      if (number[0] != '\0' && (strlen(number) != number_len ||
                                strncmp(number, word, number_len) != 0)) {
        SomBuf b;
        som_buf_init(&b);
        som_buf_puts(&b, "the label ");
        som_buf_puts(&b, word);
        som_buf_puts(&b, " names step ");
        som_buf_putn(&b, word, number_len);
        som_buf_puts(&b, ", but the branch step ");
        som_buf_puts(&b, branch);
        som_buf_puts(&b, " is step ");
        som_buf_puts(&b, number);
        errors_push(out, ext, SPEC_VALIDATION_CODE_EXTENSION_LABEL_MISMATCH,
                    som_buf_take(&b));
      }
      free(number);
    }
  }
  free(word);

  /* A resuming extension names its resume step; no other one does. */
  char *return_kind = uc_value(u, ext, "returnKind");
  if (resume_form != NULL && return_kind[0] != '\0') {
    int resumes = strcmp(return_kind, "resumeAtStep") == 0;
    char *message = NULL;
    if (resumes && resume[0] == '\0') {
      message = som_strdup(
          "the extension resumes at a step but names no resume step");
    } else if (!resumes && resume[0] != '\0') {
      SomBuf b;
      som_buf_init(&b);
      som_buf_puts(&b, "the extension does not resume (");
      som_buf_puts(&b, return_kind);
      som_buf_puts(&b, ") but names the resume step ");
      som_buf_puts(&b, resume);
      message = som_buf_take(&b);
    }
    if (message != NULL) {
      char *path = uc_form_path(u, ext, "resumeStep");
      errors_push(out, path, SPEC_VALIDATION_CODE_RESUME_STEP_MISSING, message);
      free(path);
    }
  }
  free(return_kind);
  free(resume);
  free(branch);
  free(owner);
}

/* Phase 13: the shape of a use case (SOM §9). Recognised by the model's facts,
   never by class name: an **extension** is a list item whose class has a form
   field `branchPoint` referring to `S.@sectionId`, and may hold a `returnKind`
   (`resumeAtStep` resumes) and, in a member form, a `resumeStep`; a **step**
   is a list item of class `S` holding the form field `stepNumber`; a **use
   case** is the nearest list item above a step list. Steps and extensions are
   read in path order, the use cases' steps in list order. */
static void validate_use_cases(const SpecReflection *refl,
                               const SpecDocument *doc,
                               SpecValidationErrors *out) {
  UcContext u;
  memset(&u, 0, sizeof(u));
  u.doc = doc;
  som_strlist_init(&u.items);
  som_map_init(&u.item_index);
  som_map_init(&u.list_of);
  som_map_init(&u.step_id);
  som_map_init(&u.step_owner);
  size_t classes_cap = 0;

  /* Every list item, with its class. */
  SomStrList list_paths;
  spec_document_list_paths(doc, &list_paths);
  strlist_sort(&list_paths);
  for (size_t i = 0; i < list_paths.len; i++) {
    const SomStrList *items =
        spec_document_list_items(doc, list_paths.items[i]);
    for (size_t j = 0; items != NULL && j < items->len; j++) {
      const char *item = items->items[j];
      SpecResolution res;
      if (spec_reflection_resolve(refl, item, &res)) {
        if (res.target_class != NULL) {
          if (u.items.len == classes_cap) {
            classes_cap = classes_cap ? classes_cap * 2 : 16;
            u.classes = (const SpecClass **)realloc(
                u.classes, classes_cap * sizeof(const SpecClass *));
          }
          char index[32];
          snprintf(index, sizeof(index), "%zu", u.items.len);
          som_map_set(&u.item_index, item, index);
          u.classes[u.items.len] = res.target_class;
          som_strlist_push_copy(&u.items, item);
        }
        spec_resolution_free(&res);
      }
      som_map_set(&u.list_of, item, list_paths.items[i]);
    }
  }

  /* The step classes the model's `branchPoint` fields name, and the extension
     classes holding them. */
  SomStrList step_classes;
  SomStrList extension_classes;
  som_strlist_init(&step_classes);
  som_strlist_init(&extension_classes);
  const char *suffix = "." SPEC_SECTION_ID_SLOT;
  size_t slen = strlen(suffix);
  for (size_t c = 0; c < refl->model->classes_len; c++) {
    const SpecClass *cls = refl->model->classes_in_order[c];
    const SpecField *branch = uc_form_with(cls, "branchPoint");
    if (branch == NULL)
      continue;
    const FormFieldSpec *ff = NULL;
    for (size_t j = 0; ff == NULL && j < branch->form_fields_len; j++) {
      if (strcmp(branch->form_fields[j].name, "branchPoint") == 0)
        ff = &branch->form_fields[j];
    }
    SomStrList targets;
    som_strlist_init(&targets);
    for (size_t t = 0; t < ff->refers_to.len; t++) {
      const char *target = ff->refers_to.items[t];
      size_t tlen = strlen(target);
      if (tlen >= slen && strcmp(target + tlen - slen, suffix) == 0)
        som_strlist_push(&targets, som_strdup_n(target, tlen - slen));
    }
    if (targets.len > 0 && has_chars(cls->section_id)) {
      for (size_t t = 0; t < targets.len; t++)
        set_add(&step_classes, targets.items[t]);
      set_add(&extension_classes, cls->section_id);
    }
    som_strlist_free(&targets);
  }

  if (step_classes.len > 0) {
    /* The steps, by use case (in list order), with their effective ids. */
    for (size_t i = 0; i < list_paths.len; i++) {
      const char *list_path = list_paths.items[i];
      const char *pattern = "";
      const char *stem = NULL;
      SpecResolution lres;
      if (spec_reflection_resolve(refl, list_path, &lres)) {
        if (lres.field != NULL) {
          pattern = lres.field->section_id_pattern;
          stem = lres.field->name;
        }
        spec_resolution_free(&lres);
      }
      if (stem == NULL) {
        const char *slash = strrchr(list_path, '/');
        stem = slash != NULL ? slash + 1 : list_path;
      }
      const SomStrList *items = spec_document_list_items(doc, list_path);
      for (size_t j = 0; items != NULL && j < items->len; j++) {
        const char *item = items->items[j];
        const SpecClass *cls = uc_class_of(&u, item);
        if (cls == NULL || !has_chars(cls->section_id) ||
            !som_strlist_contains(&step_classes, cls->section_id) ||
            uc_form_with(cls, "stepNumber") == NULL)
          continue;
        char *owner = uc_nearest_item(&u, item);
        if (owner == NULL)
          continue;
        som_strlist_push_copy(&uc_owner_steps_put(&u, owner)->steps, item);
        som_map_set(&u.step_owner, item, owner);
        char *id = spec_effective_list_item_section_id(
            spec_document_item_section_id(doc, item), pattern, (long long)j + 1,
            stem);
        som_map_set(&u.step_id, item, id);
        free(id);
        free(owner);
      }
    }

    /* 1. The step numbers of each use case run 1 … n. */
    uc_check_numbering(&u, out);

    /* 2–4. Each extension's label, branch and resume steps, and return, in
       the path order of the items. */
    KeyedMaps labels;
    keyed_maps_init(&labels);
    for (size_t i = 0; i < u.items.len; i++) {
      if (has_chars(u.classes[i]->section_id) &&
          som_strlist_contains(&extension_classes, u.classes[i]->section_id))
        uc_check_extension(&u, u.items.items[i], &labels, out);
    }
    keyed_maps_free(&labels);
  }

  som_strlist_free(&step_classes);
  som_strlist_free(&extension_classes);
  som_strlist_free(&list_paths);
  for (size_t i = 0; i < u.owners_len; i++) {
    free(u.owners[i].owner);
    som_strlist_free(&u.owners[i].steps);
  }
  free(u.owners);
  som_strlist_free(&u.items);
  free(u.classes);
  som_map_free(&u.item_index);
  som_map_free(&u.list_of);
  som_map_free(&u.step_id);
  som_map_free(&u.step_owner);
}

/* Whether a value of `doc` (content, form field or headline) holds a release
 * change mark. */
static int holds_release_change_marks(const SpecDocument *doc) {
  for (size_t i = 0; i < doc->content.len; i++) {
    if (spec_has_release_change_marks(doc->content.entries[i].val))
      return 1;
  }
  for (size_t i = 0; i < doc->forms_len; i++) {
    for (size_t k = 0; k < doc->forms[i].fields.len; k++) {
      if (spec_has_release_change_marks(doc->forms[i].fields.entries[k].val))
        return 1;
    }
  }
  for (size_t i = 0; i < doc->headline.len; i++) {
    if (spec_has_release_change_marks(doc->headline.entries[i].val))
      return 1;
  }
  return 0;
}

/* One `changesMalformed` per section whose heading change ids are not a list
 * of distinct change items, naming the first problem. */
static void validate_changes(const SpecDocument *doc,
                             SpecValidationErrors *out) {
  for (size_t i = 0; i < doc->changes.len; i++) {
    SomStrList items;
    spec_split_changes(doc->changes.entries[i].val, &items);
    char *problem = spec_changes_problem(&items);
    if (problem != NULL) {
      SomBuf b;
      som_buf_init(&b);
      som_buf_puts(&b, "heading change ids \"");
      som_buf_puts(&b, doc->changes.entries[i].val);
      som_buf_puts(&b, "\": ");
      som_buf_puts(&b, problem);
      errors_push(out, doc->changes.entries[i].key,
                  SPEC_VALIDATION_CODE_CHANGES_MALFORMED, som_buf_take(&b));
      free(problem);
    }
    som_strlist_free(&items);
  }
}

/* Phase 11: the findings of every filled embedded content leaf of `doc`. */
static void validate_embedded(const SpecModel *model,
                              const SpecReflection *refl,
                              const SpecDocument *doc,
                              SpecSchemaResolver *schemas,
                              SpecValidationErrors *out) {
  SpecSchemaResolver *made = NULL;
  for (size_t i = 0; i < doc->content.len; i++) {
    const char *path = doc->content.entries[i].key;
    SpecResolution res;
    if (!spec_reflection_resolve(refl, path, &res))
      continue;
    SpecEmbeddedContent def;
    int embedded = strcmp(res.kind, SPEC_NODE_KIND_CONTENT) == 0 &&
                   spec_embedded_content_of_field(res.field, &def);
    spec_resolution_free(&res);
    if (!embedded)
      continue;
    if (schemas == NULL)
      schemas = made = spec_schema_resolver_new_bundled(NULL, 0, NULL);
    char *section = spec_embedded_section_id(model, doc, path);
    SpecEmbeddedFindingList found;
    spec_embedded_finding_list_init(&found);
    spec_check_embedded_stored(doc->content.entries[i].val, &def, schemas,
                               section, &found);
    for (size_t k = 0; k < found.len; k++) {
      errors_push(out, path, found.items[k].code,
                  som_strdup(found.items[k].message));
      out->items[out->len - 1].line = found.items[k].line;
    }
    spec_embedded_finding_list_free(&found);
    free(section);
    spec_embedded_content_free(&def);
  }
  spec_schema_resolver_free(made);
}

void validate_document(const SpecModel *model, const SpecDocument *doc,
                       SpecValidationErrors *out) {
  validate_document_with_schemas(model, doc, NULL, out);
}

void validate_document_with_schemas(const SpecModel *model,
                                    const SpecDocument *stored,
                                    SpecSchemaResolver *schemas,
                                    SpecValidationErrors *out) {
  /* A document holding release change marks (SOM §11.9.3) is checked as the
   * release has it so far (its release view, the marks read accepted); the
   * embedded members, the review annotations and the heading change ids stay
   * on the document as stored. */
  SpecDocument *view = holds_release_change_marks(stored)
                           ? spec_release_view(stored, model, schemas)
                           : NULL;
  const SpecDocument *doc = view != NULL ? view : stored;
  out->items = NULL;
  out->len = 0;
  out->cap = 0;

  SpecReflection refl = spec_reflection_make(model);

  /* 1. Content/scalar/enum leaves (content_paths already sorted). */
  SomStrList content_paths;
  spec_document_content_paths(doc, &content_paths);
  for (size_t i = 0; i < content_paths.len; i++) {
    const char *path = content_paths.items[i];
    SpecResolution res;
    if (!spec_reflection_resolve(&refl, path, &res)) {
      errors_push(out, path, SPEC_VALIDATION_CODE_DANGLING_PATH,
                  som_strdup("path does not resolve to any model node"));
      continue;
    }
    /* A form node is the one non-leaf that legitimately carries content: it is
     * the form's preamble, the free text before the first field line (SOM §11.4
     * rule 7), in the same slot a plain section's body uses. */
    /* A wrapper section (TextSection, ...) is the other: its class is not
     * exported, so it resolves to no class and its text is stored at its own
     * path, the way the YAML codec writes it. */
    int is_wrapper_section = strcmp(res.kind, SPEC_NODE_KIND_SECTION) == 0 &&
                             res.target_class == NULL;
    if (!spec_resolution_is_value_leaf(&res) &&
        strcmp(res.kind, SPEC_NODE_KIND_FORM) != 0 && !is_wrapper_section) {
      errors_push(
          out, path, SPEC_VALIDATION_CODE_KIND_MISMATCH,
          fmt_kind("expected a value leaf but path resolves to ", res.kind));
    } else if (strcmp(res.kind, SPEC_NODE_KIND_SCALAR) == 0) {
      const char *type = res.field != NULL ? res.field->type : NULL;
      const char *value = spec_document_content(doc, path);
      if (!som_typed_text_readable(type, value)) {
        char *base = som_scalar_base(type);
        SomBuf b;
        som_buf_init(&b);
        som_buf_puts(&b, "holds \"");
        som_buf_puts(&b, value);
        som_buf_puts(&b, "\", which is not readable as ");
        som_buf_puts(&b, base != NULL ? base : "null");
        free(base);
        errors_push(out, path, SPEC_VALIDATION_CODE_VALUE_TYPE_MISMATCH,
                    som_buf_take(&b));
      }
    }
    spec_resolution_free(&res);
  }
  som_strlist_free(&content_paths);

  /* 2. Form sections. */
  SomStrList form_paths;
  spec_document_form_paths(doc, &form_paths);
  for (size_t i = 0; i < form_paths.len; i++) {
    const char *path = form_paths.items[i];
    SpecResolution res;
    if (!spec_reflection_resolve(&refl, path, &res)) {
      errors_push(out, path, SPEC_VALIDATION_CODE_DANGLING_PATH,
                  som_strdup("path does not resolve to any model node"));
      continue;
    }
    if (res.field == NULL || strcmp(res.kind, SPEC_NODE_KIND_FORM) != 0) {
      errors_push(
          out, path, SPEC_VALIDATION_CODE_KIND_MISMATCH,
          fmt_kind("expected a form section but path resolves to ", res.kind));
      spec_resolution_free(&res);
      continue;
    }
    const SpecField *field = res.field;
    SomStrList names;
    spec_document_form_field_names(doc, path, &names);
    for (size_t j = 0; j < names.len; j++) {
      const FormFieldSpec *spec = NULL;
      for (size_t k = 0; k < field->form_fields_len; k++) {
        if (strcmp(field->form_fields[k].name, names.items[j]) == 0) {
          spec = &field->form_fields[k];
          break;
        }
      }
      if (spec == NULL) {
        SomBuf b;
        som_buf_init(&b);
        som_buf_puts(&b, "form field \"");
        som_buf_puts(&b, names.items[j]);
        som_buf_puts(&b, "\" is not declared on ");
        som_buf_puts(&b, field->name);
        errors_push(out, path, SPEC_VALIDATION_CODE_UNKNOWN_FORM_FIELD,
                    som_buf_take(&b));
        continue;
      }
      if (spec->enum_values.len == 0) {
        char *text = typed_value(
            spec_document_form_field(doc, path, names.items[j]), spec);
        /* A stated count (`countOf`) is checked by countMismatch, a derived
           value (`productOf` / `rankOf`) by derivedValueMismatch, which already
           report text that is no number; one finding is enough. */
        if (spec->count_of.len == 0 && spec->product_of.len == 0 &&
            spec->rank_of == NULL &&
            !som_typed_text_readable(spec->type, text)) {
          char *base = som_scalar_base(spec->type);
          SomBuf b;
          som_buf_init(&b);
          som_buf_puts(&b, "form field \"");
          som_buf_puts(&b, names.items[j]);
          som_buf_puts(&b, "\" holds \"");
          som_buf_puts(&b, text);
          som_buf_puts(&b, "\", which is not readable as ");
          som_buf_puts(&b, base != NULL ? base : "null");
          free(base);
          errors_push(out, path, SPEC_VALIDATION_CODE_VALUE_TYPE_MISMATCH,
                      som_buf_take(&b));
        }
        free(text);
        continue;
      }
      char *value = typed_value(
          spec_document_form_field(doc, path, names.items[j]), spec);
      /* Absence is not a bad value. */
      if (value == NULL || value[0] == '\0') {
        free(value);
        continue;
      }
      int known = 0;
      for (size_t k = 0; k < spec->enum_values.len; k++) {
        if (strcmp(spec->enum_values.items[k], value) == 0) {
          known = 1;
          break;
        }
      }
      if (!known) {
        SomBuf b;
        som_buf_init(&b);
        som_buf_puts(&b, "form field \"");
        som_buf_puts(&b, names.items[j]);
        som_buf_puts(&b, "\" holds \"");
        som_buf_puts(&b, value);
        som_buf_puts(&b, "\", which ");
        som_buf_puts(&b, spec->type);
        som_buf_puts(&b, " does not declare (");
        for (size_t k = 0; k < spec->enum_values.len; k++) {
          if (k > 0) {
            som_buf_puts(&b, ", ");
          }
          som_buf_puts(&b, spec->enum_values.items[k]);
        }
        som_buf_puts(&b, ")");
        errors_push(out, path, SPEC_VALIDATION_CODE_ENUM_VALUE_UNKNOWN,
                    som_buf_take(&b));
      }
      free(value);
    }
    som_strlist_free(&names);
    /* A form the document holds must fill its required fields; the declared
       order makes the findings for one form stable. */
    const char *owner = NULL;
    SpecResolution owner_res;
    int have_owner = 0;
    const char *slash = strrchr(path, '/');
    if (slash != NULL && slash > path) {
      char *parent = som_strdup_n(path, (size_t)(slash - path));
      if (spec_reflection_resolve(&refl, parent, &owner_res)) {
        have_owner = 1;
        if (owner_res.target_class != NULL) {
          owner = owner_res.target_class->name;
        }
      }
      free(parent);
    }
    for (size_t k = 0; k < field->form_fields_len; k++) {
      const FormFieldSpec *ff = &field->form_fields[k];
      if (!ff->required) {
        continue;
      }
      char *raw =
          typed_value(spec_document_form_field(doc, path, ff->name), ff);
      int empty = 1;
      if (raw != NULL) {
        char *t = trim_dup(raw);
        empty = t[0] == '\0';
        free(t);
      }
      free(raw);
      if (!empty) {
        continue;
      }
      SomBuf b;
      som_buf_init(&b);
      som_buf_puts(&b, "form field \"");
      som_buf_puts(&b, ff->name);
      som_buf_puts(&b, "\" is required on ");
      if (owner != NULL) {
        som_buf_puts(&b, owner);
        som_buf_puts(&b, ".");
      }
      som_buf_puts(&b, field->name);
      som_buf_puts(&b, " but empty");
      errors_push(out, path, SPEC_VALIDATION_CODE_MISSING_REQUIRED_FIELD,
                  som_buf_take(&b));
    }
    if (have_owner) {
      spec_resolution_free(&owner_res);
    }
    spec_resolution_free(&res);
  }
  som_strlist_free(&form_paths);

  /* 3. Lists (container kind + @Min count on populated lists). */
  SomStrList list_paths;
  spec_document_list_paths(doc, &list_paths);
  for (size_t i = 0; i < list_paths.len; i++) {
    const char *path = list_paths.items[i];
    SpecResolution res;
    if (!spec_reflection_resolve(&refl, path, &res)) {
      errors_push(out, path, SPEC_VALIDATION_CODE_DANGLING_PATH,
                  som_strdup("path does not resolve to any model node"));
      continue;
    }
    if (res.field == NULL || strcmp(res.kind, SPEC_NODE_KIND_LIST) != 0) {
      errors_push(out, path, SPEC_VALIDATION_CODE_KIND_MISMATCH,
                  fmt_kind("expected a list but path resolves to ", res.kind));
      spec_resolution_free(&res);
      continue;
    }
    const SpecField *field = res.field;
    if (field->has_min) {
      long long count = (long long)spec_document_list_item_count(doc, path);
      if (count < field->min) {
        SomBuf b;
        som_buf_init(&b);
        som_buf_puts(&b, "list holds ");
        som_buf_puti(&b, count);
        som_buf_puts(&b, " item(s) but requires at least ");
        som_buf_puti(&b, field->min);
        errors_push(out, path, SPEC_VALIDATION_CODE_MIN_ITEMS,
                    som_buf_take(&b));
      }
    }
    spec_resolution_free(&res);
  }
  som_strlist_free(&list_paths);

  /* 4. @OneOf/@Case instances: a populated subsection the chosen discriminator
     does not select. Only here can we see which case a document actually
     wrote — the static tier can only check the annotations are well formed. */
  validate_one_of_instances(&refl, doc, out);

  /* 5. `refersTo` references: an id no entry of its target registries declares
     in this document. The static tier has checked the targets are resolvable;
     only here can we see whether the id a document wrote is one it declares. */
  validate_reference_instances(&refl, doc, out);

  /* 6. Stated counts: a `countOf` form field states how many entries the
     document holds; only the instance tier can count them. */
  validate_count_instances(&refl, doc, out);

  /* 7. Derived values: a `productOf` field holds the product of its operands,
     a `rankOf` field ranks the instances of its form by their score. */
  validate_derived_values(&refl, doc, out);

  /* 8. Generation units (SOM §11.2 `units`, instance-tier phase 8): the ids a
     section names must be declared, a section carrying units must route
     something, and the register itself must be well-formed. */
  validate_generation_units(&refl, doc, out);

  /* 9 and 10. The link checks of one document (`tom_specs_model_rules.md`
     §9.7): phase 9 the derivations (`@DerivedFrom`, in dependency order),
     phase 10 the links read against them (summaries, extracted links, inverse
     ends, `@SameAs` copies). Phase 10 reads the values phase 9 derives and a
     pending value is listed once for both, so the two report together, as
     `spec_validate_links` returns them: sorted by path, then by code. Each
     message moves into `out`. */
  {
    SpecValidationErrors links;
    spec_validate_links(model, doc, &links);
    for (size_t i = 0; i < links.len; i++) {
      errors_push(out, links.items[i].path, links.items[i].code,
                  links.items[i].message);
      links.items[i].message = NULL;
    }
    spec_validation_errors_free(&links);
  }

  /* 11. Embedded members (SOM §11.3 rule 7): each filled embedded content
     leaf, in path order, parsed and checked against its schema as DocSpecs
     checks it. */
  validate_embedded(model, &refl, stored, schemas, out);

  /* 12. Section ids named in prose (`danglingProseReference`): a `[ID]` or a
     bare id of a registry the document reaches that names no section of it. */
  validate_prose_references(&refl, doc, out);

  /* 13. The shape of a use case: its step numbers, its extensions' labels,
     branch and resume steps (`useCaseStepNumbering`, `extensionLabelMismatch`,
     `extensionTargetForeign`, `resumeStepMissing`). */
  validate_use_cases(&refl, doc, out);

  /* Last: review annotations (SOM §11.9.5): malformed, misplaced or duplicated
     comment blocks, question blocks and inline marks. Findings, never parse
     rejections — the rest of the document still validates. The annotation
     reader writes nothing, so the const document is safe to wrap. */
  {
    SpecReviewAnnotations review =
        spec_review_annotations_make((SpecDocument *)stored, NULL);
    SpecValidationErrors found;
    spec_review_annotations_validate(&review, &found);
    for (size_t i = 0; i < found.len; i++) {
      errors_push(out, found.items[i].path, found.items[i].code,
                  found.items[i].message);
      found.items[i].message = NULL;
    }
    spec_validation_errors_free(&found);
  }

  /* And the heading change ids (SOM §11.2 `changes`, SOM §11.9.5
     `changesMalformed`), in path order. */
  validate_changes(stored, out);
  if (view != NULL) {
    spec_document_free(view);
    free(view);
  }
}

void spec_validation_errors_free(SpecValidationErrors *errs) {
  for (size_t i = 0; i < errs->len; i++) {
    free(errs->items[i].path);
    free(errs->items[i].code);
    free(errs->items[i].message);
  }
  free(errs->items);
  errs->items = NULL;
  errs->len = 0;
  errs->cap = 0;
}

/* ---- derived numbers (what `deriveFields` writes, step 3) ---------------- */

static void derived_push(SpecDerivedNumbers *n, const char *path,
                         const char *field, char *value_owned) {
  if (n->len == n->cap) {
    n->cap = n->cap ? n->cap * 2 : 8;
    n->items = (SpecDerivedNumber *)realloc(n->items,
                                            n->cap * sizeof(SpecDerivedNumber));
  }
  n->items[n->len].path = som_strdup(path);
  n->items[n->len].field = som_strdup(field);
  n->items[n->len].value = value_owned;
  n->len++;
}

void spec_derived_numbers_free(SpecDerivedNumbers *n) {
  for (size_t i = 0; i < n->len; i++) {
    free(n->items[i].path);
    free(n->items[i].field);
    free(n->items[i].value);
  }
  free(n->items);
  n->items = NULL;
  n->len = 0;
  n->cap = 0;
}

/* The trimmed value of form field `name` at `path`, with pending marks
   accepted (`read_proposed`) or rejected; NULL when the form holds no such
   field. Owned. */
static char *derived_read(const SpecDocument *doc, const char *path,
                          const char *name, int read_proposed) {
  const char *raw = spec_document_form_field(doc, path, name);
  if (raw == NULL)
    return NULL;
  if (strchr(raw, '{') == NULL)
    return trim_dup(raw);
  char *applied = spec_apply_inline_marks_text(raw, read_proposed);
  char *out = trim_dup(applied);
  free(applied);
  return out;
}

/* The products derived so far, `path#name` -> value, with the fraction digits
   each carries (the sum of its operands'). */
typedef struct {
  SomStrList keys;
  double *values;
  int *digits;
} DerivedProducts;

static char *product_key(const char *path, const char *name) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, path);
  som_buf_putc(&b, '#');
  som_buf_puts(&b, name);
  return som_buf_take(&b);
}

/* The number `spec` at `path` contributes: a product derived before, an enum
   value's 1-based position, or a decimal number. 0 when undecidable. */
static int derived_number_of(const SpecDocument *doc,
                             const DerivedProducts *products, const char *path,
                             const FormFieldSpec *spec, int read_proposed,
                             double *out) {
  char *key = product_key(path, spec->name);
  for (size_t i = 0; i < products->keys.len; i++) {
    if (strcmp(products->keys.items[i], key) == 0) {
      *out = products->values[i];
      free(key);
      return 1;
    }
  }
  free(key);
  char *v = derived_read(doc, path, spec->name, read_proposed);
  int ok = 0;
  if (v != NULL && v[0] != '\0') {
    if (spec->enum_values.len > 0) {
      for (size_t k = 0; k < spec->enum_values.len; k++) {
        if (strcmp(spec->enum_values.items[k], v) == 0) {
          *out = (double)(k + 1);
          ok = 1;
          break;
        }
      }
    } else if (is_number_text(v)) {
      *out = strtod(v, NULL);
      ok = 1;
    }
  }
  free(v);
  return ok;
}

/* The fraction digits of the operand `spec` at `path`: a product derived
   before carries its own, an enum value 0, a number the digits after its
   dot. */
static int derived_fraction_digits(const SpecDocument *doc,
                                   const DerivedProducts *products,
                                   const char *path, const FormFieldSpec *spec,
                                   int read_proposed) {
  char *key = product_key(path, spec->name);
  for (size_t i = 0; i < products->keys.len; i++) {
    if (strcmp(products->keys.items[i], key) == 0) {
      free(key);
      return products->digits[i];
    }
  }
  free(key);
  if (spec->enum_values.len > 0)
    return 0;
  char *v = derived_read(doc, path, spec->name, read_proposed);
  int digits = 0;
  if (v != NULL) {
    const char *dot = strchr(v, '.');
    if (dot != NULL) {
      /* The characters after it, as a Dart string's length counts them. */
      for (const unsigned char *u = (const unsigned char *)dot + 1; *u; u++) {
        if ((*u & 0xC0) != 0x80)
          digits += *u >= 0xF0 ? 2 : 1;
      }
    }
  }
  free(v);
  return digits;
}

/* Whether `s` is `^[+-]?[0-9]+$`. */
static int is_int_text(const char *s) {
  if (*s == '+' || *s == '-')
    s++;
  return all_digits(s);
}

typedef struct {
  const char *path;
  const char *name;
  double score;
  long long had;
  int has_had;
} DerivedRank;

typedef struct {
  char *key;
  DerivedRank *items;
  size_t len, cap;
} DerivedRankGroup;

static long long had_key(const DerivedRank *e) {
  return e->has_had ? e->had : (1LL << 30);
}

/* Highest score first; equal scores keep the order their ranks give (the rule
   leaves it open), then path order. */
static int derived_rank_before(const DerivedRank *a, const DerivedRank *b) {
  if (a->score != b->score)
    return a->score > b->score;
  if (had_key(a) != had_key(b))
    return had_key(a) < had_key(b);
  return strcmp(a->path, b->path) < 0;
}

void spec_derived_numbers(const SpecModel *model, const SpecDocument *doc,
                          int read_proposed, SpecDerivedNumbers *out) {
  out->items = NULL;
  out->len = 0;
  out->cap = 0;
  SpecReflection refl = spec_reflection_make(model);
  FormInstance *forms = NULL;
  size_t forms_len = 0;
  resolved_forms(&refl, doc, &forms, &forms_len);

  /* countOf. */
  SomStrList scope;
  registry_scope(&refl, doc, &scope);
  CountEntry *entries = NULL;
  size_t entries_len = 0, entries_cap = 0;
  SomStrList list_paths;
  spec_document_list_paths(doc, &list_paths);
  strlist_sort(&list_paths);
  for (size_t i = 0; i < list_paths.len; i++) {
    const SomStrList *items =
        spec_document_list_items(doc, list_paths.items[i]);
    if (items == NULL)
      continue;
    for (size_t j = 0; j < items->len; j++) {
      const SpecClass *cls = NULL;
      SpecResolution ires;
      if (spec_reflection_resolve(&refl, items->items[j], &ires)) {
        cls = ires.target_class;
        spec_resolution_free(&ires);
      }
      if (cls == NULL || cls->section_id == NULL ||
          cls->section_id[0] == '\0') {
        continue;
      }
      if (entries_len == entries_cap) {
        entries_cap = entries_cap ? entries_cap * 2 : 8;
        entries =
            (CountEntry *)realloc(entries, entries_cap * sizeof(CountEntry));
      }
      entries[entries_len].section_id = cls->section_id;
      entries[entries_len].item_path = items->items[j];
      entries_len++;
    }
  }
  SomStrList form_paths;
  spec_document_form_paths(doc, &form_paths);
  for (size_t i = 0; i < forms_len; i++) {
    const char *slash = strrchr(forms[i].path, '/');
    char *owner = som_strdup_n(forms[i].path, (size_t)(slash - forms[i].path));
    for (size_t j = 0; j < forms[i].field->form_fields_len; j++) {
      const FormFieldSpec *ff = &forms[i].field->form_fields[j];
      if (ff->count_of.len == 0)
        continue;
      SpecPlaceFilter *filters = NULL;
      if (!count_filters(&ff->count_of, &scope, &filters))
        continue;
      long long counted = 0;
      for (size_t t = 0; t < ff->count_of.len; t++) {
        counted += count_target(&refl, doc, &form_paths, entries, entries_len,
                                &filters[t], owner, read_proposed ? 1 : 0);
      }
      count_filters_free(filters, ff->count_of.len);
      derived_push(out, forms[i].path, ff->name, som_format_i64(counted));
    }
    free(owner);
  }
  som_strlist_free(&form_paths);
  som_strlist_free(&list_paths);
  free(entries);
  som_strlist_free(&scope);

  /* productOf, then rankOf over the products just derived. */
  DerivedProducts products;
  som_strlist_init(&products.keys);
  products.values = NULL;
  products.digits = NULL;
  for (size_t i = 0; i < forms_len; i++) {
    const char *slash = strrchr(forms[i].path, '/');
    char *owner = som_strdup_n(forms[i].path, (size_t)(slash - forms[i].path));
    for (size_t j = 0; j < forms[i].field->form_fields_len; j++) {
      const FormFieldSpec *ff = &forms[i].field->form_fields[j];
      if (ff->product_of.len == 0)
        continue;
      double product = 1.0;
      int digits = 0;
      int decidable = 1;
      for (size_t t = 0; t < ff->product_of.len && decidable; t++) {
        const char *operand = ff->product_of.items[t];
        const char *dot = strchr(operand, '.');
        char *opath;
        const char *oname;
        if (dot == NULL) {
          opath = som_strdup(forms[i].path);
          oname = operand;
        } else {
          SomBuf pb;
          som_buf_init(&pb);
          som_buf_puts(&pb, owner);
          som_buf_putc(&pb, '/');
          som_buf_putn(&pb, operand, (size_t)(dot - operand));
          opath = som_buf_take(&pb);
          oname = dot + 1;
        }
        const FormFieldSpec *ospec = form_field_spec_at(&refl, opath, oname);
        double n = 0.0;
        if (ospec == NULL || !derived_number_of(doc, &products, opath, ospec,
                                                read_proposed, &n)) {
          decidable = 0;
        } else {
          product *= n;
          digits += derived_fraction_digits(doc, &products, opath, ospec,
                                            read_proposed);
        }
        free(opath);
      }
      if (!decidable)
        continue;
      /* A product of decimals is written exactly: rounded to the sum of its
         operands' fraction digits (0.7 x 3 = 2.1, never 2.0999999999999996). */
      if (digits > 15)
        digits = 15;
      {
        char fixed[512];
        snprintf(fixed, sizeof(fixed), "%.*f", digits, product);
        product = strtod(fixed, NULL);
      }
      som_strlist_push(&products.keys, product_key(forms[i].path, ff->name));
      products.values = (double *)realloc(products.values,
                                          products.keys.len * sizeof(double));
      products.values[products.keys.len - 1] = product;
      products.digits =
          (int *)realloc(products.digits, products.keys.len * sizeof(int));
      products.digits[products.keys.len - 1] = digits;
      /* Written as the field's type writes it (`3.0` in a double). */
      char *base = som_scalar_base(ff->type);
      char *text;
      int whole = product > -9e18 && product < 9e18 &&
                  (double)(long long)product == product;
      if (base != NULL && strcmp(base, "double") == 0) {
        text = som_format_double(product);
      } else if (base != NULL && strcmp(base, "int") == 0 && whole) {
        text = som_format_i64((long long)product);
      } else {
        SomBuf nb;
        som_buf_init(&nb);
        buf_put_number(&nb, product);
        text = som_buf_take(&nb);
      }
      free(base);
      derived_push(out, forms[i].path, ff->name, text);
    }
    free(owner);
  }

  DerivedRankGroup *groups = NULL;
  size_t groups_len = 0, groups_cap = 0;
  for (size_t i = 0; i < forms_len; i++) {
    for (size_t j = 0; j < forms[i].field->form_fields_len; j++) {
      const FormFieldSpec *ff = &forms[i].field->form_fields[j];
      if (ff->rank_of == NULL)
        continue;
      const FormFieldSpec *sspec =
          form_field_spec_at(&refl, forms[i].path, ff->rank_of);
      double score = 0.0;
      if (sspec == NULL || !derived_number_of(doc, &products, forms[i].path,
                                              sspec, read_proposed, &score)) {
        continue;
      }
      DerivedRank e;
      e.path = forms[i].path;
      e.name = ff->name;
      e.score = score;
      e.had = 0;
      e.has_had = 0;
      char *had = derived_read(doc, forms[i].path, ff->name, read_proposed);
      if (had != NULL && is_int_text(had)) {
        const char *digits = had[0] == '+' ? had + 1 : had;
        if (strlen(digits) <= 18) {
          e.had = strtoll(digits, NULL, 10);
          e.has_had = 1;
        }
      }
      free(had);
      SomBuf kb;
      som_buf_init(&kb);
      som_buf_puts(&kb, forms[i].cls->name);
      som_buf_putc(&kb, '#');
      som_buf_puts(&kb, forms[i].field->name);
      som_buf_putc(&kb, '#');
      som_buf_puts(&kb, ff->name);
      char *key = som_buf_take(&kb);
      DerivedRankGroup *g = NULL;
      for (size_t k = 0; k < groups_len; k++) {
        if (strcmp(groups[k].key, key) == 0)
          g = &groups[k];
      }
      if (g == NULL) {
        if (groups_len == groups_cap) {
          groups_cap = groups_cap ? groups_cap * 2 : 4;
          groups = (DerivedRankGroup *)realloc(
              groups, groups_cap * sizeof(DerivedRankGroup));
        }
        g = &groups[groups_len++];
        memset(g, 0, sizeof(*g));
        g->key = key;
      } else {
        free(key);
      }
      if (g->len == g->cap) {
        g->cap = g->cap ? g->cap * 2 : 4;
        g->items =
            (DerivedRank *)realloc(g->items, g->cap * sizeof(DerivedRank));
      }
      g->items[g->len++] = e;
    }
  }
  for (size_t gi = 0; gi < groups_len; gi++) {
    DerivedRankGroup *g = &groups[gi];
    /* A stable insertion sort. */
    for (size_t k = 1; k < g->len; k++) {
      DerivedRank moving = g->items[k];
      size_t m = k;
      while (m > 0 && derived_rank_before(&moving, &g->items[m - 1])) {
        g->items[m] = g->items[m - 1];
        m--;
      }
      g->items[m] = moving;
    }
    for (size_t k = 0; k < g->len; k++) {
      derived_push(out, g->items[k].path, g->items[k].name,
                   som_format_i64((long long)k + 1));
    }
    free(g->items);
    free(g->key);
  }
  free(groups);
  som_strlist_free(&products.keys);
  free(products.values);
  free(products.digits);
  form_instances_free(forms, forms_len);
}

void spec_deprecated_field_findings(const SpecModel *model,
                                    const SpecDocument *doc,
                                    SpecDeprecatedFields *out) {
  out->items = NULL;
  out->len = 0;
  out->cap = 0;
  SpecReflection refl = spec_reflection_make(model);
  FormInstance *forms = NULL;
  size_t forms_len = 0;
  resolved_forms(&refl, doc, &forms, &forms_len);
  for (size_t i = 0; i < forms_len; i++) {
    for (size_t j = 0; j < forms[i].field->form_fields_len; j++) {
      const FormFieldSpec *ff = &forms[i].field->form_fields[j];
      if (ff->deprecated == NULL)
        continue;
      const char *value =
          spec_document_form_field(doc, forms[i].path, ff->name);
      if (value == NULL || value[0] == '\0')
        continue;
      if (out->len == out->cap) {
        out->cap = out->cap ? out->cap * 2 : 4;
        out->items = (SpecDeprecatedField *)realloc(
            out->items, out->cap * sizeof(SpecDeprecatedField));
      }
      out->items[out->len].path = som_strdup(forms[i].path);
      out->items[out->len].field = som_strdup(ff->name);
      out->items[out->len].value = som_strdup(value);
      out->items[out->len].reason = som_strdup(ff->deprecated);
      out->len++;
    }
  }
  form_instances_free(forms, forms_len);
}

void spec_deprecated_fields_free(SpecDeprecatedFields *f) {
  for (size_t i = 0; i < f->len; i++) {
    free(f->items[i].path);
    free(f->items[i].field);
    free(f->items[i].value);
    free(f->items[i].reason);
  }
  free(f->items);
  f->items = NULL;
  f->len = 0;
  f->cap = 0;
}

void spec_preamble_prose_findings(const SpecModel *model,
                                  const SpecDocument *doc,
                                  SpecPreambleProses *out) {
  out->items = NULL;
  out->len = 0;
  out->cap = 0;
  SpecReflection refl = spec_reflection_make(model);
  SomStrList paths;
  spec_document_content_paths(doc, &paths); /* byte-sorted */
  for (size_t i = 0; i < paths.len; i++) {
    const char *path = paths.items[i];
    SpecResolution res;
    if (!spec_reflection_resolve(&refl, path, &res)) {
      continue;
    }
    int is_form = strcmp(res.kind, SPEC_NODE_KIND_FORM) == 0;
    spec_resolution_free(&res);
    if (!is_form) {
      continue;
    }
    const char *content = spec_document_content(doc, path);
    char *stripped =
        spec_strip_annotations_text(content != NULL ? content : "");
    char *text = trim_dup(stripped);
    free(stripped);
    if (text[0] == '\0') {
      free(text);
      continue;
    }
    if (out->len == out->cap) {
      out->cap = out->cap ? out->cap * 2 : 4;
      out->items = (SpecPreambleProse *)realloc(
          out->items, out->cap * sizeof(SpecPreambleProse));
    }
    out->items[out->len].path = som_strdup(path);
    out->items[out->len].text = text;
    out->len++;
  }
  som_strlist_free(&paths);
}

void spec_preamble_proses_free(SpecPreambleProses *f) {
  for (size_t i = 0; i < f->len; i++) {
    free(f->items[i].path);
    free(f->items[i].text);
  }
  free(f->items);
  f->items = NULL;
  f->len = 0;
  f->cap = 0;
}
