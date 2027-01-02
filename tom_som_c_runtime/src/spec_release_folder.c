/* spec_release_folder — a release folder created from its base release's
 * folder. A port of the Dart reference `release/spec_release_folder.dart`;
 * see include/spec_release_folder.h. */
#include "spec_release_folder.h"

#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "spec_change_items.h"
#include "spec_embedded_api.h"
#include "spec_meta_bridge.h"

const char *const SPEC_FINISHED_DEPENDENCY_CHANGE_STATUSES[] = {"completed",
                                                                "cancelled"};
const char *const SPEC_OPEN_SYNC_POINT_STATES[] = {"open", "differences"};
const char *const SPEC_RELEASE_FOLDER_PART_KEYS[] = {
    "product", "version", "kind", "line", "status", "base"};

static const char *const REFUSAL_NAMES[] = {
    "kindInvalid",     "productMissing",  "versionInvalid",
    "initialWithBase", "baseMissing",     "basePrmInvalid",
    "productMismatch", "baseNotReleased", "baseVersionInvalid",
    "versionNotAbove", "versionBump",     "versionUsed",
    "lineInWork",      "baseDocuments",   "baseDependencyChanges"};

const char *
spec_release_folder_refusal_code_name(SpecReleaseFolderRefusalCode code) {
  return REFUSAL_NAMES[code];
}

void spec_release_folder_refusal_init(SpecReleaseFolderRefusal *r) {
  memset(r, 0, sizeof *r);
}

void spec_release_folder_refusal_free(SpecReleaseFolderRefusal *r) {
  free(r->concerns);
  free(r->set_json);
  free(r->message);
  memset(r, 0, sizeof *r);
}

static void put_key(SomBuf *b, const char *key) {
  char *k = som_json_encode_str(key);
  som_buf_puts(b, k);
  free(k);
  som_buf_putc(b, ':');
}

static void put_opt(SomBuf *b, const char *s) {
  if (s == NULL) {
    som_buf_puts(b, "null");
    return;
  }
  char *v = som_json_encode_str(s);
  som_buf_puts(b, v);
  free(v);
}

static void put_strs(SomBuf *b, const SomStrList *l) {
  som_buf_putc(b, '[');
  for (size_t i = 0; i < l->len; i++) {
    if (i > 0)
      som_buf_putc(b, ',');
    put_opt(b, l->items[i]);
  }
  som_buf_putc(b, ']');
}

char *spec_release_folder_refusal_to_json(const SpecReleaseFolderRefusal *r) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_putc(&b, '{');
  put_key(&b, "code");
  put_opt(&b, REFUSAL_NAMES[r->code]);
  som_buf_putc(&b, ',');
  put_key(&b, "concerns");
  put_opt(&b, r->concerns);
  som_buf_putc(&b, ',');
  put_key(&b, "set");
  som_buf_puts(&b, r->set_json != NULL ? r->set_json : "null");
  som_buf_putc(&b, ',');
  put_key(&b, "message");
  put_opt(&b, r->message);
  som_buf_putc(&b, '}');
  return som_buf_take(&b);
}

static void doc_free(SpecDocument *d) {
  if (d == NULL)
    return;
  spec_document_free(d);
  free(d);
}

void spec_release_folder_free(SpecReleaseFolder *f) {
  free(f->prm_name);
  doc_free(f->prm);
  for (size_t i = 0; i < f->document_names.len; i++)
    doc_free(f->documents[i]);
  free(f->documents);
  som_strlist_free(&f->document_names);
  for (size_t i = 0; i < f->stripped_names.len; i++)
    som_strlist_free(&f->stripped[i]);
  free(f->stripped);
  som_strlist_free(&f->stripped_names);
  for (size_t i = 0; i < SPEC_RELEASE_FOLDER_PART_LEN; i++)
    free(f->release[i]);
  som_strlist_free(&f->carried_dependency_changes);
  som_strlist_free(&f->left_dependency_changes);
  som_strlist_free(&f->carried_sync_points);
  som_strlist_free(&f->left_sync_points);
  som_strlist_free(&f->carried_providers);
  memset(f, 0, sizeof *f);
}

char *spec_release_folder_to_json(const SpecReleaseFolder *f) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_putc(&b, '{');
  put_key(&b, "prm");
  put_opt(&b, f->prm_name);
  som_buf_putc(&b, ',');
  put_key(&b, "release");
  som_buf_putc(&b, '{');
  for (size_t i = 0; i < SPEC_RELEASE_FOLDER_PART_LEN; i++) {
    if (i > 0)
      som_buf_putc(&b, ',');
    put_key(&b, SPEC_RELEASE_FOLDER_PART_KEYS[i]);
    put_opt(&b, f->release[i]);
  }
  som_buf_puts(&b, "},");
  put_key(&b, "documents");
  put_strs(&b, &f->document_names);
  som_buf_putc(&b, ',');
  put_key(&b, "stripped");
  som_buf_putc(&b, '{');
  for (size_t i = 0; i < f->stripped_names.len; i++) {
    if (i > 0)
      som_buf_putc(&b, ',');
    put_key(&b, f->stripped_names.items[i]);
    put_strs(&b, &f->stripped[i]);
  }
  som_buf_puts(&b, "},");
  put_key(&b, "carried");
  som_buf_putc(&b, '{');
  put_key(&b, "dependencyChanges");
  put_strs(&b, &f->carried_dependency_changes);
  som_buf_putc(&b, ',');
  put_key(&b, "synchronizationPoints");
  put_strs(&b, &f->carried_sync_points);
  som_buf_putc(&b, ',');
  put_key(&b, "providers");
  put_strs(&b, &f->carried_providers);
  som_buf_puts(&b, "},");
  put_key(&b, "left");
  som_buf_putc(&b, '{');
  put_key(&b, "dependencyChanges");
  put_strs(&b, &f->left_dependency_changes);
  som_buf_putc(&b, ',');
  put_key(&b, "synchronizationPoints");
  put_strs(&b, &f->left_sync_points);
  som_buf_puts(&b, "}}");
  return som_buf_take(&b);
}

/* ---- versions ------------------------------------------------------------ */

typedef struct {
  char *core[3];
  char *pre; /* NULL: none */
} Version;

static void version_split(const char *version, Version *out) {
  const char *plus = strchr(version, '+');
  size_t n = plus != NULL ? (size_t)(plus - version) : strlen(version);
  char *v = som_strdup_n(version, n);
  char *dash = strchr(v, '-');
  out->pre = NULL;
  if (dash != NULL) {
    out->pre = som_strdup(dash + 1);
    *dash = '\0';
  }
  const char *at = v;
  for (int i = 0; i < 3; i++) {
    if (at == NULL) {
      out->core[i] = som_strdup("");
      continue;
    }
    const char *dot = strchr(at, '.');
    if (dot == NULL) {
      out->core[i] = som_strdup(at);
      at = NULL;
    } else {
      out->core[i] = som_strdup_n(at, (size_t)(dot - at));
      at = dot + 1;
    }
  }
  free(v);
}

static void version_free(Version *v) {
  for (int i = 0; i < 3; i++)
    free(v->core[i]);
  free(v->pre);
}

static int compare_numbers(const char *a, const char *b) {
  size_t la = strlen(a), lb = strlen(b);
  if (la != lb)
    return la < lb ? -1 : 1;
  int c = strcmp(a, b);
  return c < 0 ? -1 : (c > 0 ? 1 : 0);
}

static int numeric(const char *s) {
  if (*s == '\0')
    return 0;
  for (; *s != '\0'; s++) {
    if (*s < '0' || *s > '9')
      return 0;
  }
  return 1;
}

static void split_dots(const char *s, SomStrList *out) {
  som_strlist_init(out);
  for (;;) {
    const char *dot = strchr(s, '.');
    if (dot == NULL) {
      som_strlist_push_copy(out, s);
      return;
    }
    som_strlist_push(out, som_strdup_n(s, (size_t)(dot - s)));
    s = dot + 1;
  }
}

int spec_compare_release_versions(const char *a, const char *b) {
  Version va, vb;
  version_split(a, &va);
  version_split(b, &vb);
  int result = 0;
  for (int i = 0; i < 3 && result == 0; i++)
    result = compare_numbers(va.core[i], vb.core[i]);
  if (result == 0) {
    if (va.pre == NULL && vb.pre == NULL) {
      result = 0;
    } else if (va.pre == NULL) {
      result = 1;
    } else if (vb.pre == NULL) {
      result = -1;
    } else {
      SomStrList xa, xb;
      split_dots(va.pre, &xa);
      split_dots(vb.pre, &xb);
      for (size_t i = 0; i < xa.len && i < xb.len && result == 0; i++) {
        int na = numeric(xa.items[i]), nb = numeric(xb.items[i]);
        int c;
        if (na && nb)
          c = compare_numbers(xa.items[i], xb.items[i]);
        else if (na)
          c = -1;
        else if (nb)
          c = 1;
        else
          c = strcmp(xa.items[i], xb.items[i]);
        if (c != 0)
          result = c < 0 ? -1 : 1;
      }
      if (result == 0)
        result = xa.len < xb.len ? -1 : (xa.len > xb.len ? 1 : 0);
      som_strlist_free(&xa);
      som_strlist_free(&xb);
    }
  }
  version_free(&va);
  version_free(&vb);
  return result;
}

const char *spec_release_version_bump(const char *base, const char *version) {
  Version b, v;
  version_split(base, &b);
  version_split(version, &v);
  int major = compare_numbers(v.core[0], b.core[0]);
  int minor = compare_numbers(v.core[1], b.core[1]);
  int patch = compare_numbers(v.core[2], b.core[2]);
  const char *r;
  int minor0 = strcmp(v.core[1], "0") == 0;
  int patch0 = strcmp(v.core[2], "0") == 0;
  if (major > 0)
    r = minor0 && patch0 ? "major" : NULL;
  else if (major < 0)
    r = NULL;
  else if (minor > 0)
    r = patch0 ? "minor" : NULL;
  else if (minor < 0)
    r = NULL;
  else
    r = patch > 0 ? "patch" : NULL;
  version_free(&b);
  version_free(&v);
  return r;
}

/* ---- the PRM builder ------------------------------------------------------
 */

typedef struct {
  const SpecModel *model;
  SpecSchemaResolver *schemas;
  SomMetaTree *tree;
  SpecDocument *doc;
} PrmBuilder;

static const char *prm_root_type(const SpecModel *model) {
  for (size_t r = 0; r < model->roots_len; r++) {
    if (strcmp(model->roots[r].section_id, SPEC_RELEASE_PRM_ROOT_SECTION_ID) ==
        0)
      return model->roots[r].type;
  }
  return "";
}

static int builder_init(PrmBuilder *b, const SpecModel *model,
                        SpecSchemaResolver *schemas) {
  b->model = model;
  b->schemas = schemas;
  char *err = NULL;
  b->tree = som_build_meta_tree(model, prm_root_type(model), &err);
  free(err);
  if (b->tree == NULL)
    return 0;
  b->doc = calloc(1, sizeof(SpecDocument));
  spec_document_init(b->doc);
  SpecEmbeddedBinding *binding = spec_embedded_binding_new(model, NULL);
  spec_document_set_embedded_binding(b->doc, binding);
  spec_embedded_binding_release(binding);
  return 1;
}

static const char *root_segment(const PrmBuilder *b) {
  return som_meta_node_segment(b->tree->root);
}

/* `<root>/<segment of member>`. Owned. */
static char *member_path(const PrmBuilder *b, const char *member) {
  const SomMetaNode *node =
      som_meta_node_child_by_member(b->tree->root, member);
  SomBuf p;
  som_buf_init(&p);
  som_buf_puts(&p, root_segment(b));
  som_buf_putc(&p, '/');
  som_buf_puts(&p, node == NULL ? member : som_meta_node_segment(node));
  return som_buf_take(&p);
}

/* `<member path>/<content segment>`. Owned. */
static char *content_path(const PrmBuilder *b, const char *member) {
  const SomMetaNode *node =
      som_meta_node_child_by_member(b->tree->root, member);
  const SomMetaNode *form =
      node == NULL ? NULL : som_meta_node_child_by_member(node, "content");
  char *m = member_path(b, member);
  SomBuf p;
  som_buf_init(&p);
  som_buf_puts(&p, m);
  som_buf_putc(&p, '/');
  som_buf_puts(&p, form == NULL ? "content" : som_meta_node_segment(form));
  free(m);
  return som_buf_take(&p);
}

static int under_item(const char *k, const char *item) {
  size_t n = strlen(item);
  if (strncmp(k, item, n) != 0)
    return 0;
  return k[n] == '\0' || k[n] == '/' || k[n] == '-';
}

static char *rekey(const char *k, const char *item, const char *new_path) {
  SomBuf p;
  som_buf_init(&p);
  som_buf_puts(&p, new_path);
  som_buf_puts(&p, k + strlen(item));
  return som_buf_take(&p);
}

static void copy_map(const SomMap *src, SomMap *dst, const char *item,
                     const char *new_path) {
  for (size_t i = 0; i < src->len; i++) {
    if (!under_item(src->entries[i].key, item))
      continue;
    char *k = rekey(src->entries[i].key, item, new_path);
    som_map_set(dst, k, src->entries[i].val);
    free(k);
  }
}

/* Appends a copy of the list item `item` of `from` to the list member
 * `member` of the root, with the section id `id`. */
static void copy_item(PrmBuilder *b, const SpecDocument *from, const char *item,
                      const char *member, const char *id) {
  char *list = member_path(b, member);
  char *new_path =
      spec_document_add_list_item_with_section_id(b->doc, list, id, NULL);
  free(list);
  if (new_path == NULL)
    return;
  DocumentJson src, dst;
  spec_document_to_json(from, &src);
  spec_document_to_json(b->doc, &dst);
  copy_map(&src.content, &dst.content, item, new_path);
  for (size_t i = 0; i < src.forms_len; i++) {
    if (!under_item(src.forms[i].key, item))
      continue;
    char *k = rekey(src.forms[i].key, item, new_path);
    SomMap *fields = document_json_form_fields(&dst, k);
    som_map_clear(fields);
    for (size_t f = 0; f < src.forms[i].fields.len; f++)
      som_map_set(fields, src.forms[i].fields.entries[f].key,
                  src.forms[i].fields.entries[f].val);
    free(k);
  }
  copy_map(&src.headlines, &dst.headlines, item, new_path);
  copy_map(&src.code_specs, &dst.code_specs, item, new_path);
  copy_map(&src.units, &dst.units, item, new_path);
  for (size_t i = 0; i < src.lists_len; i++) {
    const DocListEntry *s = &src.lists[i];
    if (!under_item(s->key, item))
      continue;
    char *k = rekey(s->key, item, new_path);
    DocListEntry *e = document_json_list_entry(&dst, k);
    free(k);
    e->seq = s->seq;
    som_strlist_free(&e->items);
    som_strlist_init(&e->items);
    for (size_t x = 0; x < s->items.len; x++)
      som_strlist_push(&e->items, rekey(s->items.items[x], item, new_path));
    som_map_clear(&e->ids);
    for (size_t x = 0; x < s->ids.len; x++) {
      char *p = rekey(s->ids.entries[x].key, item, new_path);
      som_map_set(&e->ids, p, s->ids.entries[x].val);
      free(p);
    }
  }
  spec_document_load_json(b->doc, &dst);
  document_json_free(&src);
  document_json_free(&dst);
  free(new_path);
}

static void builder_revision(PrmBuilder *b, const char *version,
                             const char *date, const char *author,
                             const char *summary) {
  if (som_meta_node_child_by_member(b->tree->root, "revisionHistory") == NULL)
    return;
  char *list = member_path(b, "revisionHistory");
  char *item = spec_document_add_list_item_with_section_id(
      b->doc, list, "RVENT-REVS-1", NULL);
  free(list);
  if (item == NULL)
    return;
  spec_document_set_headline(b->doc, item, version);
  SomBuf f;
  som_buf_init(&f);
  som_buf_puts(&f, item);
  som_buf_puts(&f, "/content");
  char *form = som_buf_take(&f);
  spec_document_set_form_field(b->doc, form, "version", version);
  spec_document_set_form_field(b->doc, form, "date", date);
  spec_document_set_form_field(b->doc, form, "author", author);
  spec_document_set_form_field(b->doc, form, "summary", summary);
  free(form);
  free(item);
}

/* ---- the folder ---------------------------------------------------------- */

static int str_in(const char *s, const char *const *list, size_t n) {
  if (s == NULL)
    return 0;
  for (size_t i = 0; i < n; i++) {
    if (strcmp(s, list[i]) == 0)
      return 1;
  }
  return 0;
}

static const char *article(const char *word) {
  return word[0] != '\0' && strchr("aeiou", word[0]) != NULL ? "an" : "a";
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

static int refuse(SpecReleaseFolderRefusal *r, SpecReleaseFolderRefusalCode c,
                  char *message, const char *concerns) {
  r->code = c;
  r->message = message;
  r->concerns = concerns != NULL ? som_strdup(concerns) : NULL;
  r->set_json = NULL;
  return 0;
}

/* `d`'s entry as the release `version` carries it over. Owned. */
static SomJson *owned_by(const SpecDependencyChange *d, const char *version) {
  SomJson *entry = som_json_clone(d->entry);
  if (d->needed_by_release == NULL ||
      strcmp(d->needed_by_release, version) != 0)
    return entry;
  const SomJson *spec = som_json_get(d->entry, "spec");
  const SomJson *needed = spec != NULL && spec->type == SOM_JSON_OBJECT
                              ? som_json_get(spec, "neededBy")
                              : NULL;
  if (needed == NULL || needed->type != SOM_JSON_OBJECT)
    return entry;
  SomJson *nb = som_json_new_object();
  for (size_t i = 0; i < needed->as.object.len; i++) {
    if (strcmp(needed->as.object.members[i].key, "release") == 0)
      continue;
    som_json_object_put(nb, needed->as.object.members[i].key,
                        som_json_clone(needed->as.object.members[i].value));
  }
  SomJson *s = som_json_clone(spec);
  som_json_object_put(s, "neededBy", nb);
  som_json_object_put(entry, "spec", s);
  return entry;
}

static char *line_of(const char *version) {
  const char *dot = strchr(version, '.');
  SomBuf b;
  som_buf_init(&b);
  som_buf_putn(&b, version,
               dot != NULL ? (size_t)(dot - version) : strlen(version));
  som_buf_puts(&b, ".x");
  return som_buf_take(&b);
}

static SpecDocument *copy_document(const SpecDocument *d) {
  DocumentJson j;
  spec_document_to_json(d, &j);
  SpecDocument *copy = calloc(1, sizeof(SpecDocument));
  spec_document_init(copy);
  spec_document_load_json(copy, &j);
  document_json_free(&j);
  return copy;
}

#define PROBE_NAME "\x01new"

int spec_create_release_folder(const SpecModel *model,
                               const SpecReleaseFolderRequest *q,
                               SpecReleaseFolder *out,
                               SpecReleaseFolderRefusal *refusal) {
  spec_release_folder_refusal_init(refusal);
  memset(out, 0, sizeof *out);
  const char *kind = q->kind, *product = q->product, *version = q->version;
  const SpecReleaseFolderBase *base = q->base;
  if (!str_in(kind, SPEC_RELEASE_KINDS, SPEC_RELEASE_KINDS_COUNT)) {
    SomStrList k;
    som_strlist_init(&k);
    for (size_t i = 0; i < SPEC_RELEASE_KINDS_COUNT; i++)
      som_strlist_push_copy(&k, SPEC_RELEASE_KINDS[i]);
    char *joined = som_strlist_join(&k, ", ");
    som_strlist_free(&k);
    char *m = fmt("the kind %s is none of %s", kind, joined);
    free(joined);
    return refuse(refusal, SPEC_RELEASE_FOLDER_KIND_INVALID, m, kind);
  }
  if (product[0] == '\0')
    return refuse(refusal, SPEC_RELEASE_FOLDER_PRODUCT_MISSING,
                  som_strdup("the release names no product"), NULL);
  if (!spec_is_release_version(version))
    return refuse(
        refusal, SPEC_RELEASE_FOLDER_VERSION_INVALID,
        fmt("the version %s is not semantic (major.minor.patch)", version),
        version);
  if (strcmp(kind, "initial") == 0 && base != NULL)
    return refuse(refusal, SPEC_RELEASE_FOLDER_INITIAL_WITH_BASE,
                  som_strdup("the initial development is created without a "
                             "base"),
                  base->prm_name);
  if (strcmp(kind, "initial") != 0 && base == NULL)
    return refuse(refusal, SPEC_RELEASE_FOLDER_BASE_MISSING,
                  fmt("%s %s release is created from its base release",
                      article(kind), kind),
                  NULL);

  SpecDocumentSet base_set;
  SpecRelease base_release;
  int has_base_release = 0, has_base_set = 0;
  memset(&base_set, 0, sizeof base_set);
#define CLEANUP_BASE()                                                         \
  do {                                                                         \
    if (has_base_release)                                                      \
      spec_release_free(&base_release);                                        \
    if (has_base_set)                                                          \
      spec_document_set_free(&base_set);                                       \
  } while (0)
  if (base != NULL) {
    SpecNamedDocument named = {base->prm_name, base->prm};
    SpecDocumentSetError e;
    spec_document_set_error_init(&e);
    if (spec_document_set_new(model, &named, 1, &base_set, &e)) {
      has_base_set = 1;
      has_base_release = spec_release_read(&base_set, &base_release);
    }
    spec_document_set_error_free(&e);
    if (!has_base_release) {
      CLEANUP_BASE();
      return refuse(refusal, SPEC_RELEASE_FOLDER_BASE_PRM_INVALID,
                    fmt("%s is no release document (PRM)", base->prm_name),
                    base->prm_name);
    }
    const SpecReleasePart *rel = &base_release.release;
    char *label = spec_release_label(&base_release);
    if (rel->product == NULL || strcmp(rel->product, product) != 0) {
      char *m =
          fmt("the base %s is a release of %s, not of %s", label,
              rel->product != NULL ? rel->product : "no product", product);
      free(label);
      CLEANUP_BASE();
      return refuse(refusal, SPEC_RELEASE_FOLDER_PRODUCT_MISMATCH, m,
                    base->prm_name);
    }
    if (rel->status == NULL || strcmp(rel->status, "released") != 0) {
      int withdrawn =
          rel->status != NULL && strcmp(rel->status, "withdrawn") == 0;
      char *m = fmt("the base %s is %s, not released%s", label,
                    rel->status != NULL ? rel->status : "without a status",
                    withdrawn ? "; a withdrawn release is never a base" : "");
      free(label);
      CLEANUP_BASE();
      return refuse(refusal, SPEC_RELEASE_FOLDER_BASE_NOT_RELEASED, m,
                    base->prm_name);
    }
    free(label);
    const char *bv = rel->version != NULL ? rel->version : "";
    if (!spec_is_release_version(bv)) {
      char *m = fmt("the base's version %s is not semantic",
                    bv[0] == '\0' ? "(none)" : bv);
      CLEANUP_BASE();
      return refuse(refusal, SPEC_RELEASE_FOLDER_BASE_VERSION_INVALID, m,
                    base->prm_name);
    }
    if (spec_compare_release_versions(version, bv) <= 0) {
      char *m = fmt("the version %s is not above the base %s", version, bv);
      refuse(refusal, SPEC_RELEASE_FOLDER_VERSION_NOT_ABOVE, m, bv);
      CLEANUP_BASE();
      return 0;
    }
    const char *bump = spec_release_version_bump(bv, version);
    const char *wanted = strcmp(kind, "major") == 0   ? "major"
                         : strcmp(kind, "minor") == 0 ? "minor"
                                                      : "patch";
    if (bump == NULL || strcmp(bump, wanted) != 0) {
      char *step = bump == NULL ? som_strdup("no major, minor or patch step")
                                : fmt("a %s step", bump);
      char *m = fmt(
          "from %s, %s is %s; %s %s release is a %s step%s", bv, version, step,
          article(kind), kind, wanted,
          strcmp(kind, "emergency") == 0 ? " of the production release" : "");
      free(step);
      refuse(refusal, SPEC_RELEASE_FOLDER_VERSION_BUMP, m, bv);
      CLEANUP_BASE();
      return 0;
    }
  }

  PrmBuilder b;
  if (!builder_init(&b, model, q->schemas)) {
    CLEANUP_BASE();
    return refuse(refusal, SPEC_RELEASE_FOLDER_BASE_PRM_INVALID,
                  som_strdup("the model has no release document"), NULL);
  }
  out->prm_name = q->prm_name != NULL ? som_strdup(q->prm_name)
                                      : fmt("%s.prm.tomspecs.yaml", product);
  out->release[0] = som_strdup(product);
  out->release[1] = som_strdup(version);
  out->release[2] = som_strdup(kind);
  out->release[3] = q->line != NULL ? som_strdup(q->line) : line_of(version);
  out->release[4] = som_strdup(SPEC_NEW_RELEASE_STATUS);
  out->release[5] = has_base_release && base_release.release.version != NULL
                        ? som_strdup(base_release.release.version)
                        : NULL;
  char *release_form = content_path(&b, "release");
  for (size_t i = 0; i < SPEC_RELEASE_FOLDER_PART_LEN; i++) {
    if (out->release[i] != NULL && out->release[i][0] != '\0')
      spec_document_set_form_field(b.doc, release_form,
                                   SPEC_RELEASE_FOLDER_PART_KEYS[i],
                                   out->release[i]);
  }
  som_strlist_init(&out->document_names);
  som_strlist_init(&out->stripped_names);
  som_strlist_init(&out->carried_dependency_changes);
  som_strlist_init(&out->left_dependency_changes);
  som_strlist_init(&out->carried_sync_points);
  som_strlist_init(&out->left_sync_points);
  som_strlist_init(&out->carried_providers);
  int ok = 1;

  /* The line checks: the new release taken as in work, after the others. */
  size_t mine_len = 0;
  const SpecRelease **mine =
      calloc(q->releases_len + 2, sizeof(const SpecRelease *));
  for (size_t i = 0; i < q->releases_len; i++) {
    const char *p = q->releases[i]->release.product;
    if (p != NULL && strcmp(p, product) == 0)
      mine[mine_len++] = q->releases[i];
  }
  if (mine_len > 0) {
    SpecDocument *probe = copy_document(b.doc);
    spec_document_set_form_field(probe, release_form, "status", "inWork");
    SpecNamedDocument named = {PROBE_NAME, probe};
    SpecDocumentSet probe_set;
    SpecRelease probe_release;
    SpecDocumentSetError e;
    spec_document_set_error_init(&e);
    int have = spec_document_set_new(model, &named, 1, &probe_set, &e);
    spec_document_set_error_free(&e);
    if (have && spec_release_read(&probe_set, &probe_release)) {
      mine[mine_len] = &probe_release;
      SpecReleaseFindings findings;
      spec_release_line_findings(mine, mine_len + 1, &findings);
      for (int pass = 0; pass < 2 && ok; pass++) {
        SpecReleaseFindingCode want =
            pass == 0 ? SPEC_RELEASE_FINDING_PRM_VERSION
                      : SPEC_RELEASE_FINDING_PRM_LINE_IN_WORK;
        for (size_t i = 0; i < findings.len && ok; i++) {
          const SpecReleaseFinding *f = &findings.items[i];
          if (strcmp(f->document, PROBE_NAME) != 0 || f->code != want)
            continue;
          const char *c = f->concerns != NULL ? f->concerns : "null";
          if (pass == 0)
            refuse(refusal, SPEC_RELEASE_FOLDER_VERSION_USED,
                   fmt("the version %s of %s is the version of %s already",
                       version, product, c),
                   f->concerns);
          else
            refuse(refusal, SPEC_RELEASE_FOLDER_LINE_IN_WORK,
                   fmt("line %s of %s has %s in work already; one release "
                       "that is not an emergency is in work per line",
                       out->release[3], product, c),
                   f->concerns);
          ok = 0;
        }
      }
      spec_release_findings_free(&findings);
      spec_release_free(&probe_release);
    }
    if (have)
      spec_document_set_free(&probe_set);
    doc_free(probe);
  }
  free(mine);

  if (ok && base != NULL) {
    if (base->documents_len > 0) {
      SpecDocumentSet s;
      SpecDocumentSetError e;
      spec_document_set_error_init(&e);
      if (spec_document_set_from_fragments(model, base->documents,
                                           base->documents_len, &s, &e)) {
        spec_document_set_free(&s);
      } else {
        refuse(refusal, SPEC_RELEASE_FOLDER_BASE_DOCUMENTS,
               fmt("the base's documents do not form a document set: %s",
                   e.message != NULL ? e.message : ""),
               NULL);
        refusal->set_json = spec_document_set_error_to_json(&e);
        ok = 0;
      }
      spec_document_set_error_free(&e);
    }
    if (ok) {
      out->documents = calloc(base->documents_len + 1, sizeof(SpecDocument *));
      out->stripped = calloc(base->documents_len + 1, sizeof(SomStrList));
      for (size_t i = 0; i < base->documents_len; i++) {
        const SpecDocument *d = base->documents[i].document;
        SpecDocument *copy = copy_document(d);
        spec_document_set_embedded_binding(copy,
                                           spec_document_embedded_binding(d));
        SomStrList paths;
        spec_document_changes_paths(copy, &paths);
        for (size_t p = 0; p < paths.len; p++)
          spec_document_set_changes(copy, paths.items[p], NULL);
        if (paths.len > 0) {
          out->stripped[out->stripped_names.len] = paths;
          som_strlist_push_copy(&out->stripped_names, base->documents[i].name);
        } else {
          som_strlist_free(&paths);
        }
        out->documents[out->document_names.len] = copy;
        som_strlist_push_copy(&out->document_names, base->documents[i].name);
      }
    }
  }

  if (ok && has_base_release) {
    if (base_release.dependency_changes_error != NULL) {
      refuse(refusal, SPEC_RELEASE_FOLDER_BASE_DEPENDENCY_CHANGES,
             fmt("the base's dependency changes do not read (%s)",
                 base_release.dependency_changes_error),
             base_release.dependency_changes_path);
      ok = 0;
    }
  }
  if (ok && has_base_release) {
    for (size_t i = 0; i < base_release.providers_len; i++) {
      const SpecProvider *p = &base_release.providers[i];
      copy_item(&b, base->prm, p->path, "providers", p->id);
      som_strlist_push_copy(&out->carried_providers, p->id);
    }
    for (size_t i = 0; i < base_release.sync_points_len; i++) {
      const SpecSyncPoint *s = &base_release.sync_points[i];
      if (str_in(s->state, SPEC_OPEN_SYNC_POINT_STATES,
                 SPEC_OPEN_SYNC_POINT_STATES_COUNT)) {
        copy_item(&b, base->prm, s->path, "synchronizationPoints", s->id);
        som_strlist_push_copy(&out->carried_sync_points, s->id);
      } else {
        som_strlist_push_copy(&out->left_sync_points, s->id);
      }
    }
    SomJson *entries = som_json_new_array();
    for (size_t i = 0; i < base_release.dependency_changes_len; i++) {
      const SpecDependencyChange *d = &base_release.dependency_changes[i];
      if (str_in(d->status, SPEC_FINISHED_DEPENDENCY_CHANGE_STATUSES,
                 SPEC_FINISHED_DEPENDENCY_CHANGE_STATUSES_COUNT)) {
        som_strlist_push_copy(&out->left_dependency_changes, d->id);
      } else {
        som_json_array_push(entries, owned_by(d, version));
        som_strlist_push_copy(&out->carried_dependency_changes, d->id);
      }
    }
    if (som_json_array_len(entries) > 0) {
      char *path = content_path(&b, "dependencyChanges");
      SpecEmbeddedError err;
      spec_embedded_error_init(&err);
      spec_set_embedded(b.doc, path, entries, model, q->schemas, &err);
      spec_embedded_error_free(&err);
      free(path);
    }
    som_json_free(entries);
  }

  if (ok && q->date != NULL && q->date[0] != '\0') {
    const char *from = out->release[5];
    char *since =
        from == NULL ? som_strdup("") : fmt(" from its base %s", from);
    char *summary = fmt("The release document of %s@%s (%s) created%s.",
                        product, version, kind, since);
    free(since);
    builder_revision(&b, version, q->date,
                     q->author == NULL || q->author[0] == '\0'
                         ? SPEC_RELEASE_FOLDER_AUTHOR
                         : q->author,
                     summary);
    free(summary);
  }
  free(release_form);
  som_meta_tree_free(b.tree);
  CLEANUP_BASE();
  if (!ok) {
    doc_free(b.doc);
    spec_release_folder_free(out);
    return 0;
  }
  out->prm = b.doc;
  return 1;
}
