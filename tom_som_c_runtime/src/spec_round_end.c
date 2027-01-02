/* spec_round_end — the end of a review round and the base-to-release report.
 * A port of the Dart reference `spec_round_end.dart`; see
 * include/spec_round_end.h. */
#include "spec_round_end.h"

#include <stdlib.h>
#include <string.h>

#include "spec_change_marks.h"
#include "spec_document_markdown.h"
#include "spec_embedded_api.h"
#include "spec_rcy_internal.h"
#include "spec_reflection.h"
#include "spec_review_annotations.h"

const char *const SPEC_DEP_PLANNING_PLACES[] = {
    "/spec/generated", "/spec/state", "/spec/plannedAvailability",
    "/spec/providerRelease", "/spec/providerReleaseStatus"};

static int at_place(const char *pointer) {
  for (int i = 0; i < SPEC_DEP_PLANNING_PLACES_COUNT; i++) {
    if (rcy_under(pointer, SPEC_DEP_PLANNING_PLACES[i]))
      return 1;
  }
  return 0;
}

void spec_planning_writes(const SpecEmbeddedContent *def,
                          const SpecEmbeddedChanges *changes, size_t **out,
                          size_t *out_len) {
  *out = NULL;
  *out_len = 0;
  if (def == NULL || def->media_type == NULL ||
      strcmp(def->media_type, SPEC_DEP_CHANGES_MEDIA_TYPE) != 0)
    return;
  SomMap mixed;
  som_map_init(&mixed);
  for (size_t i = 0; i < changes->len; i++) {
    const SpecEmbeddedChange *c = &changes->items[i];
    if (c->key != NULL && !at_place(c->pointer))
      som_map_set(&mixed, c->key, "");
  }
  for (size_t i = 0; i < changes->len; i++) {
    const SpecEmbeddedChange *c = &changes->items[i];
    if (c->key == NULL || som_map_get(&mixed, c->key) != NULL)
      continue;
    *out = realloc(*out, (*out_len + 1) * sizeof(size_t));
    (*out)[(*out_len)++] = i;
  }
  som_map_free(&mixed);
}

static int idx_has(const size_t *a, size_t n, size_t v) {
  for (size_t i = 0; i < n; i++) {
    if (a[i] == v)
      return 1;
  }
  return 0;
}

/* ---- refusals ------------------------------------------------------------ */

const char *spec_round_end_refusal_code_name(SpecRoundEndRefusalCode c) {
  switch (c) {
  case SPEC_ROUND_END_REFUSAL_PRM_INVALID:
    return "prmInvalid";
  case SPEC_ROUND_END_REFUSAL_NOT_IN_WORK:
    return "notInWork";
  case SPEC_ROUND_END_REFUSAL_FROM_DOCUMENTS:
    return "fromDocuments";
  case SPEC_ROUND_END_REFUSAL_TO_DOCUMENTS:
    return "toDocuments";
  default:
    return "";
  }
}

void spec_round_end_refusal_init(SpecRoundEndRefusal *r) {
  memset(r, 0, sizeof *r);
}

void spec_round_end_refusal_free(SpecRoundEndRefusal *r) {
  free(r->concerns);
  free(r->set);
  free(r->message);
  spec_round_end_refusal_init(r);
}

static char *jstr(const char *s) {
  return s == NULL ? som_strdup("null") : som_json_encode_str(s);
}

char *spec_round_end_refusal_to_json(const SpecRoundEndRefusal *r) {
  char *code = jstr(spec_round_end_refusal_code_name(r->code));
  char *concerns = jstr(r->concerns);
  char *msg = jstr(r->message);
  char *out = rcy_fmt("{\"code\":%s,\"concerns\":%s,\"set\":%s,\"message\":%s}",
                      code, concerns, r->set == NULL ? "null" : r->set, msg);
  free(code);
  free(concerns);
  free(msg);
  return out;
}

SpecRelease *spec_round_end_release(const SpecModel *model,
                                    const SpecDocument *prm,
                                    SpecRoundEndRefusal *refusal) {
  spec_round_end_refusal_init(refusal);
  SpecRelease *release = spec_release_of_prm(model, prm);
  if (release == NULL) {
    refusal->code = SPEC_ROUND_END_REFUSAL_PRM_INVALID;
    refusal->message =
        som_strdup("the release document holds no release (PRM)");
    return NULL;
  }
  const char *status = release->release.status;
  if (status == NULL || strcmp(status, "inWork") != 0) {
    char *label = spec_release_label(release);
    refusal->code = SPEC_ROUND_END_REFUSAL_NOT_IN_WORK;
    refusal->message = rcy_fmt(
        "%s is %s, not in work: only a release in work ends review rounds",
        label, status == NULL ? "without a status" : status);
    refusal->concerns = label;
    spec_release_free(release);
    free(release);
    return NULL;
  }
  return release;
}

/* ---- JSON values ----------------------------------------------------------
 */

static SomJson *jv_str(const char *s) {
  return s == NULL ? som_json_new_null() : som_json_new_str(s);
}

static SomJson *jv_clone(const SomJson *v) {
  return v == NULL ? som_json_new_null() : som_json_clone(v);
}

static SomJson *jv_strs(const SomStrList *l) {
  SomJson *a = som_json_new_array();
  for (size_t i = 0; i < l->len; i++)
    som_json_array_push(a, som_json_new_str(l->items[i]));
  return a;
}

char *spec_planning_write_address(const SpecPlanningWrite *w) {
  if (w->section == NULL || w->change.key == NULL)
    return NULL;
  return spec_embedded_entry_address(w->section, w->change.key);
}

SomJson *spec_planning_write_to_json_value(const SpecPlanningWrite *w) {
  SomJson *o = som_json_new_object();
  som_json_object_put(o, "document", som_json_new_str(w->document));
  som_json_object_put(o, "path", som_json_new_str(w->path));
  som_json_object_put(o, "section", jv_str(w->section));
  som_json_object_put(o, "key", jv_str(w->change.key));
  char *address = spec_planning_write_address(w);
  som_json_object_put(o, "address", jv_str(address));
  free(address);
  som_json_object_put(o, "pointer", som_json_new_str(w->change.pointer));
  som_json_object_put(
      o, "kind",
      som_json_new_str(spec_version_change_kind_name(w->change.kind)));
  som_json_object_put(o, "old", jv_clone(w->change.old_value));
  som_json_object_put(o, "new", jv_clone(w->change.new_value));
  return o;
}

SomJson *spec_round_change_report_entry(const SpecRoundChange *rc) {
  const SpecVersionChange *c = &rc->change;
  SomJson *o = som_json_new_object();
  som_json_object_put(o, "document", som_json_new_str(rc->document));
  som_json_object_put(o, "path", som_json_new_str(c->path));
  som_json_object_put(o, "fromPath", jv_str(c->from_path));
  som_json_object_put(o, "section", som_json_new_str(c->section));
  som_json_object_put(o, "chain", som_json_new_str(rc->chain));
  som_json_object_put(o, "kind",
                      som_json_new_str(spec_version_change_kind_name(c->kind)));
  som_json_object_put(o, "what",
                      som_json_new_str(spec_version_value_kind_name(c->what)));
  som_json_object_put(o, "field", jv_str(c->field));
  som_json_object_put(o, "sectionId", jv_str(c->section_id));
  som_json_object_put(o, "changeItems", jv_strs(&rc->change_items));
  som_json_object_put(o, "unattributed", som_json_new_bool(rc->unattributed));
  som_json_object_put(o, "old", jv_str(c->old_value));
  som_json_object_put(o, "new", jv_str(c->new_value));
  if (c->has_embedded) {
    SomJson *list = som_json_new_array();
    for (size_t i = 0; i < c->embedded.len; i++) {
      const SpecEmbeddedChange *e = &c->embedded.items[i];
      SomJson *x = som_json_new_object();
      som_json_object_put(
          x, "kind", som_json_new_str(spec_version_change_kind_name(e->kind)));
      som_json_object_put(x, "key", jv_str(e->key));
      char *address =
          e->key == NULL || rc->embedded_section == NULL
              ? NULL
              : spec_embedded_entry_address(rc->embedded_section, e->key);
      som_json_object_put(x, "address", jv_str(address));
      free(address);
      som_json_object_put(x, "pointer", som_json_new_str(e->pointer));
      som_json_object_put(x, "old", jv_clone(e->old_value));
      som_json_object_put(x, "new", jv_clone(e->new_value));
      if (idx_has(rc->planning, rc->planning_len, i))
        som_json_object_put(x, "planning", som_json_new_bool(1));
      som_json_array_push(list, x);
    }
    som_json_object_put(o, "embedded", list);
  }
  return o;
}

/* ---- the result ------------------------------------------------------------
 */

static void round_change_free(SpecRoundChange *c) {
  free(c->document);
  spec_version_change_free(&c->change);
  free(c->chain);
  som_strlist_free(&c->change_items);
  free(c->embedded_section);
  free(c->planning);
}

void spec_round_end_free(SpecRoundEnd *r) {
  free(r->product);
  free(r->version);
  free(r->kind);
  free(r->round);
  free(r->step);
  free(r->from_commit);
  free(r->to_commit);
  som_strlist_free(&r->documents);
  for (size_t i = 0; i < r->changes_len; i++)
    round_change_free(&r->changes[i]);
  free(r->changes);
  for (size_t i = 0; i < r->sections_len; i++) {
    SpecRoundSection *s = &r->sections[i];
    free(s->document);
    free(s->path);
    free(s->chain);
    free(s->start);
    free(s->now);
    free(s->changes);
  }
  free(r->sections);
  for (size_t i = 0; i < r->planning_writes_len; i++) {
    SpecPlanningWrite *w = &r->planning_writes[i];
    free(w->document);
    free(w->path);
    free(w->section);
    free(w->change.key);
    free(w->change.pointer);
    som_json_free(w->change.old_value);
    som_json_free(w->change.new_value);
  }
  free(r->planning_writes);
  som_json_free(r->data);
  free(r->report);
  for (size_t i = 0; i < r->cleaned_len; i++) {
    SpecRoundEndCleaned *c = &r->cleaned[i];
    free(c->file);
    if (c->document != NULL) {
      spec_document_free(c->document);
      free(c->document);
    }
    for (size_t k = 0; k < c->removed_len; k++) {
      free(c->removed[k].path);
      free(c->removed[k].field);
    }
    free(c->removed);
  }
  free(r->cleaned);
  memset(r, 0, sizeof *r);
}

size_t spec_round_end_unattributed(const SpecRoundEnd *r) {
  size_t n = 0;
  for (size_t i = 0; i < r->changes_len; i++)
    n += r->changes[i].unattributed != 0;
  return n;
}

char *spec_round_end_to_json(const SpecRoundEnd *r) {
  SomJson *o = som_json_new_object();
  SomJson *rel = som_json_new_object();
  som_json_object_put(rel, "product", jv_str(r->product));
  som_json_object_put(rel, "version", jv_str(r->version));
  som_json_object_put(rel, "kind", jv_str(r->kind));
  som_json_object_put(o, "release", rel);
  som_json_object_put(o, "round", jv_str(r->round));
  som_json_object_put(o, "step", jv_str(r->step));
  som_json_object_put(o, "fromCommit", jv_str(r->from_commit));
  som_json_object_put(o, "toCommit", jv_str(r->to_commit));
  som_json_object_put(o, "documents", jv_strs(&r->documents));
  SomJson *changes = som_json_new_array();
  for (size_t i = 0; i < r->changes_len; i++)
    som_json_array_push(changes,
                        spec_round_change_report_entry(&r->changes[i]));
  som_json_object_put(o, "changes", changes);
  SomJson *sections = som_json_new_array();
  for (size_t i = 0; i < r->sections_len; i++) {
    const SpecRoundSection *s = &r->sections[i];
    SomJson *x = som_json_new_object();
    som_json_object_put(x, "number", som_json_new_int(s->number));
    som_json_object_put(x, "document", som_json_new_str(s->document));
    som_json_object_put(x, "path", som_json_new_str(s->path));
    som_json_object_put(x, "chain", som_json_new_str(s->chain));
    som_json_object_put(x, "start", jv_str(s->start));
    som_json_object_put(x, "now", jv_str(s->now));
    SomJson *idx = som_json_new_array();
    for (size_t k = 0; k < s->changes_len; k++)
      som_json_array_push(idx, som_json_new_int((long long)s->changes[k]));
    som_json_object_put(x, "changes", idx);
    som_json_array_push(sections, x);
  }
  som_json_object_put(o, "sections", sections);
  if (r->planning_writes_len > 0) {
    SomJson *pw = som_json_new_array();
    for (size_t i = 0; i < r->planning_writes_len; i++)
      som_json_array_push(
          pw, spec_planning_write_to_json_value(&r->planning_writes[i]));
    som_json_object_put(o, "planningWrites", pw);
  }
  som_json_object_put(
      o, "unattributed",
      som_json_new_int((long long)spec_round_end_unattributed(r)));
  SomJson *removed = som_json_new_object();
  for (size_t i = 0; i < r->cleaned_len; i++) {
    SomJson *list = som_json_new_array();
    for (size_t k = 0; k < r->cleaned[i].removed_len; k++) {
      SomJson *m = som_json_new_object();
      som_json_object_put(m, "path",
                          som_json_new_str(r->cleaned[i].removed[k].path));
      som_json_object_put(m, "field", jv_str(r->cleaned[i].removed[k].field));
      som_json_array_push(list, m);
    }
    som_json_object_put(removed, r->cleaned[i].file, list);
  }
  som_json_object_put(o, "removed", removed);
  char *out = spec_json_encode(o);
  som_json_free(o);
  return out;
}

/* ---- the rendition cut into sections ----------------------------------------
 */

typedef struct {
  const SpecMarkdownRendition *r; /* NULL: no rendition */
  const char *root_segment;
  SomStrList lines;
} Chunks;

static void chunks_init(Chunks *c, const SpecMarkdownRendition *r,
                        const char *root_segment) {
  c->r = r;
  c->root_segment = root_segment;
  if (r != NULL)
    rcy_split(r->markdown, '\n', &c->lines);
  else
    som_strlist_init(&c->lines);
}

static void chunks_free(Chunks *c) { som_strlist_free(&c->lines); }

/* The path of the heading at `line`, NULL when none. */
static const char *heading_at(const Chunks *c, int line) {
  if (c->r == NULL)
    return NULL;
  size_t lo = 0, hi = c->r->headings_len;
  while (lo < hi) {
    size_t mid = (lo + hi) / 2;
    int l = c->r->headings[mid].line;
    if (l == line)
      return c->r->headings[mid].path;
    if (l < line)
      lo = mid + 1;
    else
      hi = mid;
  }
  return NULL;
}

static int covers(const char *heading, const char *path) {
  if (rcy_under(path, heading))
    return 1;
  size_t n = strlen(heading);
  if (strncmp(path, heading, n) != 0 || path[n] != '-')
    return 0;
  size_t k = n + 1, start = k;
  while (path[k] >= '0' && path[k] <= '9')
    k++;
  return k > start && (path[k] == '\0' || path[k] == '/');
}

static int line_of(const Chunks *c, const char *path) {
  if (c->r == NULL)
    return 0;
  int best = 0;
  long best_len = -1;
  for (size_t i = 0; i < c->r->headings_len; i++) {
    const char *hp = c->r->headings[i].path;
    if (covers(hp, path) && (long)strlen(hp) > best_len) {
      best = c->r->headings[i].line;
      best_len = (long)strlen(hp);
    }
  }
  return best;
}

static int level_of(const char *line) {
  size_t n = 0;
  while (line[n] == '#')
    n++;
  if (n > 0 && line[n] == ' ')
    return (int)n;
  const char *div = "<div class=\"heading";
  if (rcy_starts(line, div)) {
    const char *p = line + strlen(div);
    int v = 0, digits = 0;
    while (*p >= '0' && *p <= '9') {
      v = v * 10 + (*p - '0');
      p++;
      digits++;
    }
    if (digits > 0 && *p == '"')
      return v;
  }
  return 0;
}

/* The first `<!--[id]` id of `line` (owned), "" when none. */
static char *heading_id(const char *line) {
  for (const char *p = strstr(line, "<!--["); p != NULL;
       p = strstr(p + 1, "<!--[")) {
    const char *s = p + 5;
    const char *e = s;
    while (*e != '\0' && *e != ']')
      e++;
    if (*e == ']' && e > s)
      return som_strdup_n(s, (size_t)(e - s));
  }
  return NULL;
}

static char *chunks_chain(const Chunks *c, const char *path,
                          const char *section_id) {
  int line = line_of(c, path);
  if (line == 0)
    return som_strdup(section_id != NULL ? section_id : c->root_segment);
  SomStrList ids;
  som_strlist_init(&ids);
  const char *l0 = c->lines.items[line - 1];
  int level = level_of(l0);
  char *id = heading_id(l0);
  som_strlist_push(&ids, id == NULL ? som_strdup("") : id);
  for (int l = line - 1; l >= 1 && level > 1; l--) {
    if (heading_at(c, l) == NULL)
      continue;
    int lv = level_of(c->lines.items[l - 1]);
    if (lv > 0 && lv < level) {
      char *hid = heading_id(c->lines.items[l - 1]);
      /* insert at the front */
      som_strlist_push(&ids, NULL);
      memmove(ids.items + 1, ids.items, (ids.len - 1) * sizeof(char *));
      ids.items[0] = hid == NULL ? som_strdup("") : hid;
      level = lv;
    }
  }
  const char *own = heading_at(c, line);
  if (strcmp(own, path) != 0 && section_id != NULL)
    som_strlist_push_copy(&ids, section_id);
  char *out = som_strlist_join(&ids, " > ");
  som_strlist_free(&ids);
  return out;
}

static char *chunks_chunk(const Chunks *c, const char *path) {
  int line = line_of(c, path);
  if (line == 0)
    return NULL;
  int next = 0;
  for (size_t i = 0; i < c->r->headings_len; i++) {
    if (c->r->headings[i].line > line) {
      next = c->r->headings[i].line;
      break;
    }
  }
  size_t end = next == 0 ? c->lines.len : (size_t)(next - 1);
  size_t start = (size_t)(line - 1);
  while (end > start && rcy_blank(c->lines.items[end - 1]))
    end--;
  SomBuf b;
  som_buf_init(&b);
  for (size_t i = start; i < end; i++) {
    if (i > start)
      som_buf_putc(&b, '\n');
    som_buf_puts(&b, c->lines.items[i]);
  }
  return som_buf_take(&b);
}

/* A rendition of `doc` at `root` (heap), NULL for an empty document. */
static SpecMarkdownRendition *rendition_of(const SpecModel *model,
                                           const SpecDocument *doc,
                                           const SpecRoot *root) {
  if (spec_document_is_empty(doc))
    return NULL;
  SpecMarkdownRendition *r = calloc(1, sizeof *r);
  char *err = NULL;
  if (!spec_markdown_export_root_with_map(model, doc, root, r, &err)) {
    free(err);
    spec_markdown_rendition_free(r);
    free(r);
    return NULL;
  }
  return r;
}

static void rendition_free(SpecMarkdownRendition *r) {
  if (r == NULL)
    return;
  spec_markdown_rendition_free(r);
  free(r);
}

char *spec_section_chain(const SpecModel *model, const SpecDocument *document,
                         const char *section) {
  SpecReflection refl = spec_reflection_make(model);
  const char *slash = strchr(section, '/');
  char *first = slash == NULL
                    ? som_strdup(section)
                    : som_strdup_n(section, (size_t)(slash - section));
  const SpecRoot *root = spec_reflection_root_for_segment(&refl, first);
  free(first);
  if (root == NULL)
    return NULL;
  SpecMarkdownRendition *view = rendition_of(model, document, root);
  Chunks c;
  chunks_init(&c, view, spec_reflection_root_segment(root));
  char *sid = spec_list_item_section_id(model, document, section);
  char *out = chunks_chain(&c, section, sid);
  free(sid);
  chunks_free(&c);
  rendition_free(view);
  return out;
}

/* ---- attribution ------------------------------------------------------------
 */

/* The change items of `text`'s release change marks, in order, each once. */
static void tokens_of(const char *text, SomStrList *out) {
  som_strlist_init(out);
  if (text == NULL || strstr(text, "{#") == NULL)
    return;
  SpecReviewMarks marks;
  spec_review_marks(text, &marks);
  for (size_t i = 0; i < marks.len; i++) {
    if (!marks.items[i].release_change)
      continue;
    for (size_t k = 0; k < marks.items[i].change_items.len; k++)
      rcy_add(out, marks.items[i].change_items.items[k]);
  }
  spec_review_marks_free(&marks);
}

static int is_value(const SpecVersionChange *c) {
  return c->what == SPEC_VERSION_VALUE_CONTENT ||
         c->what == SPEC_VERSION_VALUE_FORM_FIELD ||
         c->what == SPEC_VERSION_VALUE_HEADLINE;
}

static void heading_ids(const SpecDocument *d, const char *path,
                        SomStrList *out) {
  if (!spec_document_changes(d, path, out)) {
    som_strlist_free(out);
    som_strlist_init(out);
  }
}

static void merge_into(SomStrList *a, const SomStrList *b) {
  for (size_t i = 0; i < b->len; i++)
    rcy_add(a, b->items[i]);
}

static int attribute_by_heading(const SpecVersionChange *c,
                                const SpecDocument *holder, SomStrList *items) {
  tokens_of(c->new_value, items);
  SomStrList h;
  heading_ids(holder, c->section, &h);
  merge_into(items, &h);
  som_strlist_free(&h);
  return items->len == 0;
}

static int is_prose_at(const SpecSchemaView *view, const char *pointer,
                       int keyed) {
  if (pointer[0] == '\0')
    return 0;
  SpecSchemaView *v = keyed ? spec_schema_view_items(view) : NULL;
  const SpecSchemaView *cur = keyed ? v : view;
  SomStrList segs;
  rcy_split(pointer + 1, '/', &segs);
  int ok = 1;
  for (size_t i = 0; i < segs.len && ok; i++) {
    SomBuf k;
    som_buf_init(&k);
    for (const char *p = segs.items[i]; *p; p++) {
      if (p[0] == '~' && p[1] == '1') {
        som_buf_putc(&k, '/');
        p++;
      } else if (p[0] == '~' && p[1] == '0') {
        som_buf_putc(&k, '~');
        p++;
      } else {
        som_buf_putc(&k, *p);
      }
    }
    char *key = som_buf_take(&k);
    SpecSchemaView *next =
        cur == NULL ? NULL : spec_schema_view_child(cur, key);
    free(key);
    spec_schema_view_free(v);
    v = next;
    cur = next;
    if (next == NULL)
      ok = 0;
  }
  som_strlist_free(&segs);
  int prose = ok && cur != NULL && spec_schema_view_is_prose(cur);
  spec_schema_view_free(v);
  return prose;
}

static char *renamed_of(const SpecVersionComparison *cmp, const char *path) {
  const char *best = NULL, *to = NULL;
  for (size_t i = 0; i < cmp->renamed_from.len; i++) {
    const char *old = cmp->renamed_from.items[i];
    if (rcy_under(path, old) && (best == NULL || strlen(old) > strlen(best))) {
      best = old;
      to = cmp->renamed_to.items[i];
    }
  }
  return best == NULL ? som_strdup(path)
                      : rcy_fmt("%s%s", to, path + strlen(best));
}

static int parse_ok(const char *text, SomJson **value) {
  SpecEmbeddedParse p;
  spec_embedded_parse_yaml(text, &p);
  int ok = p.errors_len == 0;
  *value = ok ? p.value : NULL;
  if (ok)
    p.value = NULL;
  spec_embedded_parse_free(&p);
  return ok;
}

/* The change items of `c` into `items` (initialised here); answers whether it
 * is unattributed. */
static int attribute(const SpecModel *model, SpecSchemaResolver *resolver,
                     const SpecVersionChange *c, const SpecDocument *after,
                     const SpecVersionComparison *cmp, SomStrList *items) {
  switch (c->what) {
  case SPEC_VERSION_VALUE_CONTENT:
  case SPEC_VERSION_VALUE_FORM_FIELD:
  case SPEC_VERSION_VALUE_HEADLINE: {
    tokens_of(c->new_value, items);
    SpecEmbeddedContent def;
    int has_def = c->what == SPEC_VERSION_VALUE_CONTENT &&
                  spec_embedded_content_at(model, c->path, &def);
    char *orig_new =
        spec_round_original_text(c->new_value == NULL ? "" : c->new_value);
    char *orig_old =
        spec_round_original_text(c->old_value == NULL ? "" : c->old_value);
    int result = -1;
    if (has_def && orig_new[0] != '\0' && orig_old[0] != '\0') {
      SomJson *pn = NULL, *po = NULL;
      int okn = parse_ok(orig_new, &pn), oko = parse_ok(orig_old, &po);
      if (okn && oko) {
        SpecEmbeddedChanges all;
        spec_diff_embedded_values(
            po, pn,
            def.item_key != NULL && def.item_key[0] ? def.item_key : NULL,
            &all);
        size_t *planning = NULL, planning_len = 0;
        spec_planning_writes(&def, &all, &planning, &planning_len);
        SomStrList heading;
        heading_ids(after, c->section, &heading);
        merge_into(items, &heading);
        size_t rest = 0;
        for (size_t i = 0; i < all.len; i++)
          rest += !idx_has(planning, planning_len, i);
        if (rest == 0) {
          result = 0;
        } else {
          SpecSchemaView *view = spec_embedded_schema_view(&def, resolver);
          int unmarked_prose = 0, recorded_only = 0;
          int keyed = def.item_key != NULL && def.item_key[0] != '\0';
          for (size_t i = 0; i < all.len; i++) {
            if (idx_has(planning, planning_len, i))
              continue;
            const SpecEmbeddedChange *r = &all.items[i];
            if (r->kind == SPEC_VERSION_CHANGE_CHANGED &&
                r->old_value != NULL && r->old_value->type == SOM_JSON_STR &&
                r->new_value != NULL && r->new_value->type == SOM_JSON_STR &&
                is_prose_at(view, r->pointer, keyed))
              unmarked_prose = 1;
            else
              recorded_only = 1;
          }
          spec_schema_view_free(view);
          result = unmarked_prose || (recorded_only && heading.len == 0);
        }
        som_strlist_free(&heading);
        free(planning);
        spec_embedded_changes_free(&all);
      }
      som_json_free(pn);
      som_json_free(po);
    }
    if (result < 0)
      result = strcmp(orig_new, orig_old) != 0;
    if (has_def)
      spec_embedded_content_free(&def);
    free(orig_new);
    free(orig_old);
    return result;
  }
  case SPEC_VERSION_VALUE_CODE_SPEC:
  case SPEC_VERSION_VALUE_UNITS:
  case SPEC_VERSION_VALUE_ITEM_ID:
    heading_ids(after, c->section, items);
    return items->len == 0;
  case SPEC_VERSION_VALUE_ITEM:
    if (c->kind == SPEC_VERSION_CHANGE_ADDED) {
      heading_ids(after, c->path, items);
      return items->len == 0;
    } else {
      char *list = spec_list_of_item(c->path);
      if (list == NULL) {
        som_strlist_init(items);
        return 1;
      }
      char *now = renamed_of(cmp, list);
      heading_ids(after, now, items);
      free(now);
      free(list);
      return items->len == 0;
    }
  case SPEC_VERSION_VALUE_ORDER: {
    heading_ids(after, c->path, items);
    const SomStrList *its = spec_document_list_items(after, c->path);
    for (size_t i = 0; its != NULL && i < its->len; i++) {
      SomStrList h;
      heading_ids(after, its->items[i], &h);
      merge_into(items, &h);
      som_strlist_free(&h);
    }
    return items->len == 0;
  }
  }
  som_strlist_init(items);
  return 0;
}

/* ---- comparing the sets
 * -------------------------------------------------------
 */

typedef struct {
  SomStrList documents;
  SpecRoundChange *changes;
  size_t changes_len, changes_cap;
  SpecRoundSection *sections;
  size_t sections_len, sections_cap;
  SpecPlanningWrite *planning;
  size_t planning_len, planning_cap;
} Compared;

static char *from_section_of(const SpecVersionChange *c) {
  if (c->from_path == NULL)
    return NULL;
  if (c->what == SPEC_VERSION_VALUE_CONTENT ||
      c->what == SPEC_VERSION_VALUE_FORM_FIELD)
    return spec_change_section_of(c->from_path);
  return som_strdup(c->from_path);
}

static void compare_sets(const SpecModel *model, SpecSchemaResolver *resolver,
                         const SpecDocumentSet *from_set,
                         const SpecDocumentSet *to_set, int attributing,
                         int by_heading_ids, Compared *out) {
  memset(out, 0, sizeof *out);
  som_strlist_init(&out->documents);
  SpecDocument empty;
  spec_document_init(&empty);
  SomStrList names, fnames, roots;
  spec_document_set_names(to_set, &names);
  spec_document_set_names(from_set, &fnames);
  som_strlist_init(&roots);
  size_t cap = names.len + fnames.len + 1;
  const SpecDocument **befores = calloc(cap, sizeof *befores);
  const SpecDocument **afters = calloc(cap, sizeof *afters);
  size_t n = 0;
  for (size_t i = 0; i < names.len; i++) {
    const char *root = spec_document_set_root_of(to_set, names.items[i]);
    const char *old = spec_document_set_name_of(from_set, root);
    som_strlist_push_copy(&out->documents, names.items[i]);
    som_strlist_push_copy(&roots, root);
    befores[n] = old == NULL ? &empty : spec_document_set_get(from_set, old);
    afters[n] = spec_document_set_get(to_set, names.items[i]);
    n++;
  }
  for (size_t i = 0; i < fnames.len; i++) {
    const char *root = spec_document_set_root_of(from_set, fnames.items[i]);
    if (spec_document_set_name_of(to_set, root) != NULL)
      continue;
    som_strlist_push_copy(&out->documents, fnames.items[i]);
    som_strlist_push_copy(&roots, root);
    befores[n] = spec_document_set_get(from_set, fnames.items[i]);
    afters[n] = &empty;
    n++;
  }

  for (size_t d = 0; d < n; d++) {
    const char *name = out->documents.items[d];
    const SpecDocument *before = befores[d], *after = afters[d];
    SpecVersionComparison cmp;
    spec_compare_spec_versions(before, after, model, SPEC_COMPARE_VIEW_RELEASE,
                               resolver, &cmp);
    if (cmp.len == 0) {
      spec_version_comparison_free(&cmp);
      continue;
    }
    const SpecRoot *root = spec_model_root_by_type(model, roots.items[d], NULL);
    SpecMarkdownRendition *from_view = rendition_of(model, before, root);
    SpecMarkdownRendition *to_view = rendition_of(model, after, root);
    Chunks from_chunks, to_chunks;
    chunks_init(&from_chunks, from_view, spec_reflection_root_segment(root));
    chunks_init(&to_chunks, to_view, spec_reflection_root_segment(root));
    SomMap by_section;
    som_map_init(&by_section);
    for (size_t i = 0; i < cmp.len; i++) {
      const SpecVersionChange *c = &cmp.changes[i];
      int removed = c->kind == SPEC_VERSION_CHANGE_REMOVED;
      size_t *planning = NULL, planning_len = 0;
      if (c->has_embedded) {
        SpecEmbeddedContent def;
        if (spec_embedded_content_at(model, c->path, &def)) {
          spec_planning_writes(&def, &c->embedded, &planning, &planning_len);
          spec_embedded_content_free(&def);
        }
      }
      if (planning_len > 0) {
        char *section =
            spec_embedded_section_id(model, removed ? before : after, c->path);
        for (size_t k = 0; k < planning_len; k++) {
          if (out->planning_len == out->planning_cap) {
            out->planning_cap = out->planning_cap ? out->planning_cap * 2 : 8;
            out->planning = realloc(out->planning,
                                    out->planning_cap * sizeof *out->planning);
          }
          SpecPlanningWrite *w = &out->planning[out->planning_len++];
          const SpecEmbeddedChange *e = &c->embedded.items[planning[k]];
          w->document = som_strdup(name);
          w->path = som_strdup(c->path);
          w->section = rcy_dup(section);
          w->change.kind = e->kind;
          w->change.key = rcy_dup(e->key);
          w->change.pointer = som_strdup(e->pointer);
          w->change.old_value =
              e->old_value == NULL ? NULL : som_json_clone(e->old_value);
          w->change.new_value =
              e->new_value == NULL ? NULL : som_json_clone(e->new_value);
        }
        free(section);
        if (planning_len == c->embedded.len) {
          free(planning);
          continue;
        }
      }
      SomStrList items;
      int unattributed =
          by_heading_ids && is_value(c)
              ? attribute_by_heading(c, removed ? before : after, &items)
              : attribute(model, resolver, c, after, &cmp, &items);
      Chunks *chunks = removed ? &from_chunks : &to_chunks;
      char *chain = chunks_chain(chunks, c->section, c->section_id);
      size_t index = out->changes_len;
      if (out->changes_len == out->changes_cap) {
        out->changes_cap = out->changes_cap ? out->changes_cap * 2 : 16;
        out->changes =
            realloc(out->changes, out->changes_cap * sizeof *out->changes);
      }
      SpecRoundChange *rc = &out->changes[out->changes_len++];
      memset(rc, 0, sizeof *rc);
      rc->document = som_strdup(name);
      spec_version_change_copy(&rc->change, c);
      rc->chain = som_strdup(chain);
      rc->change_items = items;
      rc->unattributed = attributing && unattributed;
      rc->embedded_section = c->has_embedded
                                 ? spec_embedded_section_id(
                                       model, removed ? before : after, c->path)
                                 : NULL;
      rc->planning = planning;
      rc->planning_len = planning_len;
      const char *key = c->section;
      const char *at = som_map_get(&by_section, key);
      if (at != NULL) {
        SpecRoundSection *s = &out->sections[atol(at)];
        if (s->changes_len == s->changes_cap) {
          s->changes_cap = s->changes_cap ? s->changes_cap * 2 : 4;
          s->changes = realloc(s->changes, s->changes_cap * sizeof(size_t));
        }
        s->changes[s->changes_len++] = index;
        free(chain);
        continue;
      }
      char *num = rcy_fmt("%zu", out->sections_len);
      som_map_set(&by_section, key, num);
      free(num);
      char *from_section = from_section_of(c);
      int is_item = c->what == SPEC_VERSION_VALUE_ITEM;
      char *now_path = removed ? renamed_of(&cmp, key) : som_strdup(key);
      int existed_before = !(is_item && c->kind == SPEC_VERSION_CHANGE_ADDED) &&
                           from_section != NULL &&
                           spec_document_has_values_under(before, from_section);
      int exists_now = !(is_item && removed) &&
                       spec_document_has_values_under(after, now_path);
      if (out->sections_len == out->sections_cap) {
        out->sections_cap = out->sections_cap ? out->sections_cap * 2 : 8;
        out->sections =
            realloc(out->sections, out->sections_cap * sizeof *out->sections);
      }
      SpecRoundSection *s = &out->sections[out->sections_len];
      memset(s, 0, sizeof *s);
      s->number = (int)out->sections_len + 1;
      s->document = som_strdup(name);
      s->path = som_strdup(key);
      s->chain = chain;
      s->start =
          existed_before ? chunks_chunk(&from_chunks, from_section) : NULL;
      s->now = exists_now ? chunks_chunk(&to_chunks, now_path) : NULL;
      s->changes = malloc(4 * sizeof(size_t));
      s->changes_cap = 4;
      s->changes[s->changes_len++] = index;
      out->sections_len++;
      free(from_section);
      free(now_path);
    }
    som_map_free(&by_section);
    chunks_free(&from_chunks);
    chunks_free(&to_chunks);
    rendition_free(from_view);
    rendition_free(to_view);
    spec_version_comparison_free(&cmp);
  }
  free(befores);
  free(afters);
  som_strlist_free(&names);
  som_strlist_free(&fnames);
  som_strlist_free(&roots);
  spec_document_free(&empty);
}

/* ---- the marks removed ----------------------------------------------------
 */

static int by_removed(const void *a, const void *b, void *ctx) {
  (void)ctx;
  const SpecRemovedMarks *x = a, *y = b;
  int c = strcmp(x->path, y->path);
  return c != 0 ? c
                : strcmp(x->field == NULL ? "" : x->field,
                         y->field == NULL ? "" : y->field);
}

static void push_removed(SpecRoundEndCleaned *c, const char *path,
                         const char *field) {
  c->removed = realloc(c->removed, (c->removed_len + 1) * sizeof *c->removed);
  c->removed[c->removed_len].path = som_strdup(path);
  c->removed[c->removed_len].field = rcy_dup(field);
  c->removed_len++;
}

static void marked_values(const SpecDocument *doc, SpecRoundEndCleaned *out) {
  SomStrList paths;
  spec_document_content_paths(doc, &paths);
  rcy_sort_strs(&paths);
  for (size_t i = 0; i < paths.len; i++) {
    if (spec_has_release_change_marks(
            spec_document_content(doc, paths.items[i])))
      push_removed(out, paths.items[i], NULL);
  }
  som_strlist_free(&paths);
  spec_document_form_paths(doc, &paths);
  rcy_sort_strs(&paths);
  for (size_t i = 0; i < paths.len; i++) {
    SomStrList fields;
    spec_document_form_field_names(doc, paths.items[i], &fields);
    rcy_sort_strs(&fields);
    for (size_t k = 0; k < fields.len; k++) {
      if (spec_has_release_change_marks(
              spec_document_form_field(doc, paths.items[i], fields.items[k])))
        push_removed(out, paths.items[i], fields.items[k]);
    }
    som_strlist_free(&fields);
  }
  som_strlist_free(&paths);
  spec_document_headline_paths(doc, &paths);
  rcy_sort_strs(&paths);
  for (size_t i = 0; i < paths.len; i++) {
    if (spec_has_release_change_marks(
            spec_document_headline(doc, paths.items[i])))
      push_removed(out, paths.items[i], SPEC_HEADLINE_FIELD);
  }
  som_strlist_free(&paths);
  rcy_sort(out->removed, out->removed_len, sizeof *out->removed, by_removed,
           NULL);
}

/* ---- the report ------------------------------------------------------------
 */

static char *fenced(const char *language, const char *text) {
  size_t longest = 0;
  SomStrList lines;
  rcy_split(text, '\n', &lines);
  for (size_t i = 0; i < lines.len; i++) {
    const char *p = lines.items[i];
    while (rcy_space(*p))
      p++;
    size_t n = 0;
    while (p[n] == '`')
      n++;
    if (n > longest)
      longest = n;
  }
  som_strlist_free(&lines);
  size_t f = longest + 1 < 3 ? 3 : longest + 1;
  SomBuf b;
  som_buf_init(&b);
  for (size_t i = 0; i < f; i++)
    som_buf_putc(&b, '`');
  som_buf_puts(&b, language);
  som_buf_putc(&b, '\n');
  som_buf_puts(&b, text);
  som_buf_putc(&b, '\n');
  for (size_t i = 0; i < f; i++)
    som_buf_putc(&b, '`');
  return som_buf_take(&b);
}

static void describe(SomBuf *b, const SpecRoundChange *rc) {
  const SpecVersionChange *c = &rc->change;
  som_buf_puts(b, spec_version_change_kind_name(c->kind));
  som_buf_putc(b, ' ');
  switch (c->what) {
  case SPEC_VERSION_VALUE_FORM_FIELD:
    som_buf_puts(b, "form field ");
    som_buf_puts(b, c->field == NULL ? "null" : c->field);
    break;
  case SPEC_VERSION_VALUE_ITEM:
    som_buf_puts(b, "item ");
    som_buf_puts(b, c->section_id != NULL ? c->section_id : c->path);
    break;
  case SPEC_VERSION_VALUE_ITEM_ID:
    som_buf_puts(b, "section id");
    break;
  default:
    som_buf_puts(b, spec_version_value_kind_name(c->what));
  }
  if (rc->change_items.len > 0) {
    char *items = som_strlist_join(&rc->change_items, ", ");
    som_buf_puts(b, " (");
    som_buf_puts(b, items);
    som_buf_putc(b, ')');
    free(items);
  }
  if (rc->unattributed)
    som_buf_puts(b, ", unattributed");
}

typedef struct {
  const char *kind; /* `round` or `base-to-release` */
  const char *base, *round, *step, *from_commit, *to_commit;
} ReportParts;

static char *json_or_null_text(const SomJson *v) {
  return v == NULL ? som_strdup("null") : spec_json_encode(v);
}

static char *report_text(const SpecRoundEnd *r, const ReportParts *p) {
  size_t unattributed = spec_round_end_unattributed(r);
  int is_round = strcmp(p->kind, "round") == 0;
  int planning = r->planning_writes_len > 0;
  const char *product = r->product == NULL ? "" : r->product;
  const char *version = r->version == NULL ? "" : r->version;
  SomBuf b;
  som_buf_init(&b);
  char *t = rcy_fmt(
      "<!-- docspec: %s -->\n# <!--[CHANGE-REPORT]--> Change Report %s: %s "
      "%s\n\n## <!--[REPORT]--> Report\n\nKind: %s\nProduct: %s\nVersion: "
      "%s\n",
      planning ? SPEC_CHANGE_REPORT_PLANNING_DOCSPEC
               : SPEC_CHANGE_REPORT_DOCSPEC,
      is_round ? (p->round == NULL ? "null" : p->round) : p->kind, product,
      version, p->kind, product, version);
  som_buf_puts(&b, t);
  free(t);
  if (!is_round) {
    som_buf_puts(&b, "Base: ");
    som_buf_puts(&b, p->base == NULL ? "-" : p->base);
    som_buf_putc(&b, '\n');
  }
  const char *labels[] = {"Round: ", "Step: ", "FromCommit: ", "ToCommit: "};
  const char *values[] = {p->round, p->step, p->from_commit, p->to_commit};
  for (int i = 0; i < 4; i++) {
    if (values[i] == NULL)
      continue;
    som_buf_puts(&b, labels[i]);
    som_buf_puts(&b, values[i]);
    som_buf_putc(&b, '\n');
  }
  char *docs = r->documents.len == 0 ? som_strdup("-")
                                     : som_strlist_join(&r->documents, ", ");
  char *pw = planning
                 ? rcy_fmt(", %zu planning write(s)", r->planning_writes_len)
                 : som_strdup("");
  t = rcy_fmt("Documents: %s\nSummary: %zu change(s) in %zu section(s), %zu "
              "unattributed%s\n\n## <!--[SECTIONS]--> Changed Sections\n\n",
              docs, r->changes_len, r->sections_len, unattributed, pw);
  som_buf_puts(&b, t);
  free(t);
  free(docs);
  free(pw);
  som_buf_puts(
      &b,
      r->sections_len == 0
          ? (is_round ? "The round changed no section."
                      : "The release changed no section of its base.")
      : is_round
          ? "Every section the round changed, as it stood at the round start "
            "and as it stands now, with all its markers."
          : "Every section the release changed, as it stood in the base and "
            "as it stands in the release, with its heading change ids.");
  som_buf_putc(&b, '\n');
  for (size_t i = 0; i < r->sections_len; i++) {
    const SpecRoundSection *s = &r->sections[i];
    SomStrList items;
    som_strlist_init(&items);
    size_t un = 0;
    for (size_t k = 0; k < s->changes_len; k++) {
      const SpecRoundChange *c = &r->changes[s->changes[k]];
      merge_into(&items, &c->change_items);
      un += c->unattributed != 0;
    }
    char *its =
        items.len == 0 ? som_strdup("-") : som_strlist_join(&items, ", ");
    t = rcy_fmt("\n### <!--[CS-%d]--> %s: %s\n\nDocument: %s\nPath: "
                "%s\nChangeItems: %s\nUnattributed: %zu\nChanges: ",
                s->number, s->document, s->chain, s->document, s->path, its,
                un);
    som_buf_puts(&b, t);
    free(t);
    free(its);
    som_strlist_free(&items);
    for (size_t k = 0; k < s->changes_len; k++) {
      if (k > 0)
        som_buf_puts(&b, "; ");
      describe(&b, &r->changes[s->changes[k]]);
    }
    som_buf_putc(&b, '\n');
    if (s->start != NULL) {
      char *f = fenced("markdown", s->start);
      t = rcy_fmt("\n#### <!--[START-%d]--> %s\n\n%s\n", s->number,
                  is_round ? "At the Round Start" : "In the Base", f);
      som_buf_puts(&b, t);
      free(t);
      free(f);
    }
    if (s->now != NULL) {
      char *f = fenced("markdown", s->now);
      t = rcy_fmt("\n#### <!--[NOW-%d]--> %s\n\n%s\n", s->number,
                  is_round ? "Now" : "In the Release", f);
      som_buf_puts(&b, t);
      free(t);
      free(f);
    }
  }
  if (planning) {
    som_buf_puts(&b, "\n## <!--[PLANNING]--> Planning Writes\n\nThe "
                     "dependency update's planning writes, apart from the "
                     "specification's changes: never change marks, never "
                     "unattributed.\n\n");
    for (size_t i = 0; i < r->planning_writes_len; i++) {
      const SpecPlanningWrite *w = &r->planning_writes[i];
      char *address = spec_planning_write_address(w);
      char *o = json_or_null_text(w->change.old_value);
      char *n = json_or_null_text(w->change.new_value);
      t = rcy_fmt("- %s: %s `%s` %s: %s \xe2\x86\x92 %s\n", w->document,
                  address != NULL         ? address
                  : w->change.key != NULL ? w->change.key
                                          : "null",
                  w->change.pointer,
                  spec_version_change_kind_name(w->change.kind), o, n);
      som_buf_puts(&b, t);
      free(t);
      free(o);
      free(n);
      free(address);
    }
  }
  som_buf_puts(&b, "\n## <!--[CHANGES]--> Changes\n\n");
  char *yaml = spec_write_embedded_yaml(r->data, NULL);
  char *fence = spec_embedded_yaml_fence(yaml == NULL ? "" : yaml);
  som_buf_puts(&b, fence);
  som_buf_putc(&b, '\n');
  free(yaml);
  free(fence);
  return som_buf_take(&b);
}

/* The embedded section's value. */
static SomJson *report_data(const SpecRoundEnd *r, const char *kind,
                            const char *base, int with_round) {
  SomJson *d = som_json_new_object();
  som_json_object_put(d, "kind", som_json_new_str(kind));
  som_json_object_put(d, "product",
                      som_json_new_str(r->product == NULL ? "" : r->product));
  som_json_object_put(d, "version",
                      som_json_new_str(r->version == NULL ? "" : r->version));
  if (with_round) {
    som_json_object_put(d, "round", jv_str(r->round));
    som_json_object_put(d, "step", jv_str(r->step));
    som_json_object_put(d, "fromCommit", jv_str(r->from_commit));
    som_json_object_put(d, "toCommit", jv_str(r->to_commit));
  } else if (base != NULL) {
    som_json_object_put(d, "base", som_json_new_str(base));
  }
  som_json_object_put(d, "documents", jv_strs(&r->documents));
  SomJson *summary = som_json_new_object();
  som_json_object_put(summary, "changes",
                      som_json_new_int((long long)r->changes_len));
  som_json_object_put(summary, "sections",
                      som_json_new_int((long long)r->sections_len));
  som_json_object_put(
      summary, "unattributed",
      som_json_new_int((long long)spec_round_end_unattributed(r)));
  if (r->planning_writes_len > 0)
    som_json_object_put(summary, "planningWrites",
                        som_json_new_int((long long)r->planning_writes_len));
  som_json_object_put(d, "summary", summary);
  SomJson *changes = som_json_new_array();
  for (size_t i = 0; i < r->changes_len; i++)
    som_json_array_push(changes,
                        spec_round_change_report_entry(&r->changes[i]));
  som_json_object_put(d, "changes", changes);
  if (r->planning_writes_len > 0) {
    SomJson *pw = som_json_new_array();
    for (size_t i = 0; i < r->planning_writes_len; i++)
      som_json_array_push(
          pw, spec_planning_write_to_json_value(&r->planning_writes[i]));
    som_json_object_put(d, "planningWrites", pw);
  }
  return d;
}

static void take_compared(SpecRoundEnd *r, Compared *c) {
  r->documents = c->documents;
  r->changes = c->changes;
  r->changes_len = c->changes_len;
  r->sections = c->sections;
  r->sections_len = c->sections_len;
  r->planning_writes = c->planning;
  r->planning_writes_len = c->planning_len;
}

static int assemble(const SpecModel *model, const SpecNamedDocument *docs,
                    size_t len, SpecDocumentSet *set,
                    SpecRoundEndRefusalCode code, const char *when,
                    SpecRoundEndRefusal *refusal) {
  SpecDocumentSetError err;
  spec_document_set_error_init(&err);
  if (spec_document_set_from_fragments(model, docs, len, set, &err)) {
    spec_document_set_error_free(&err);
    return 1;
  }
  refusal->code = code;
  refusal->message = rcy_fmt("the documents %s do not form a document set: %s",
                             when, err.message == NULL ? "" : err.message);
  refusal->set = spec_document_set_error_to_json(&err);
  spec_document_set_error_free(&err);
  return 0;
}

int spec_round_end(const SpecModel *model, const SpecDocument *prm,
                   const SpecNamedDocument *from, size_t from_len,
                   const SpecNamedDocument *to, size_t to_len,
                   const char *round, const char *step, const char *from_commit,
                   const char *to_commit, int report_only,
                   SpecSchemaResolver *schemas, SpecRoundEnd *out,
                   SpecRoundEndRefusal *refusal) {
  memset(out, 0, sizeof *out);
  SpecRelease *release = spec_round_end_release(model, prm, refusal);
  if (release == NULL)
    return 0;
  SpecDocumentSet from_set, to_set;
  if (!assemble(model, from, from_len, &from_set,
                SPEC_ROUND_END_REFUSAL_FROM_DOCUMENTS, "at the round start",
                refusal)) {
    spec_release_free(release);
    free(release);
    return 0;
  }
  if (!assemble(model, to, to_len, &to_set, SPEC_ROUND_END_REFUSAL_TO_DOCUMENTS,
                "now", refusal)) {
    spec_document_set_free(&from_set);
    spec_release_free(release);
    free(release);
    return 0;
  }
  SpecSchemaResolver *own = NULL;
  SpecSchemaResolver *resolver = schemas;
  if (resolver == NULL)
    resolver = own = spec_schema_resolver_new_bundled(NULL, 0, NULL);
  const SpecReleasePart *rel = &release->release;
  Compared compared;
  compare_sets(model, resolver, &from_set, &to_set,
               rel->kind == NULL || strcmp(rel->kind, "initial") != 0, 0,
               &compared);
  take_compared(out, &compared);

  if (!report_only) {
    for (size_t i = 0; i < to_len; i++) {
      SpecRoundEndCleaned c;
      memset(&c, 0, sizeof c);
      marked_values(to[i].document, &c);
      if (c.removed_len == 0) {
        free(c.removed);
        continue;
      }
      c.file = som_strdup(to[i].name);
      c.document = spec_release_view(to[i].document, model, resolver);
      SpecEmbeddedBinding *b = spec_document_embedded_binding(to[i].document);
      if (b != NULL)
        spec_document_set_embedded_binding(c.document, b);
      out->cleaned =
          realloc(out->cleaned, (out->cleaned_len + 1) * sizeof *out->cleaned);
      out->cleaned[out->cleaned_len++] = c;
    }
  }
  out->product = rcy_dup(rel->product);
  out->version = rcy_dup(rel->version);
  out->kind = rcy_dup(rel->kind);
  out->round = som_strdup(round);
  out->step = rcy_dup(step);
  out->from_commit = som_strdup(from_commit);
  out->to_commit = som_strdup(to_commit);
  out->data = report_data(out, "round", NULL, 1);
  ReportParts parts = {"round", NULL, round, step, from_commit, to_commit};
  out->report = report_text(out, &parts);
  if (own != NULL)
    spec_schema_resolver_free(own);
  spec_document_set_free(&from_set);
  spec_document_set_free(&to_set);
  spec_release_free(release);
  free(release);
  return 1;
}

int spec_base_to_release_report(const SpecModel *model,
                                const SpecNamedDocument *base, size_t base_len,
                                const SpecNamedDocument *release,
                                size_t release_len, const char *product,
                                const char *version, const char *kind,
                                const char *base_version,
                                SpecSchemaResolver *schemas, SpecRoundEnd *out,
                                SpecRoundEndRefusal *refusal) {
  memset(out, 0, sizeof *out);
  spec_round_end_refusal_init(refusal);
  SpecDocumentSet base_set, rel_set;
  if (!assemble(model, base, base_len, &base_set,
                SPEC_ROUND_END_REFUSAL_FROM_DOCUMENTS, "of the base", refusal))
    return 0;
  if (!assemble(model, release, release_len, &rel_set,
                SPEC_ROUND_END_REFUSAL_TO_DOCUMENTS, "of the release",
                refusal)) {
    spec_document_set_free(&base_set);
    return 0;
  }
  SpecSchemaResolver *own = NULL;
  SpecSchemaResolver *resolver = schemas;
  if (resolver == NULL)
    resolver = own = spec_schema_resolver_new_bundled(NULL, 0, NULL);
  Compared compared;
  compare_sets(model, resolver, &base_set, &rel_set,
               kind == NULL || strcmp(kind, "initial") != 0, 1, &compared);
  take_compared(out, &compared);
  out->product = som_strdup(product);
  out->version = som_strdup(version);
  out->kind = rcy_dup(kind);
  out->round = som_strdup("base-to-release");
  out->from_commit = som_strdup("");
  out->to_commit = som_strdup("");
  out->data = report_data(out, "base-to-release", base_version, 0);
  ReportParts parts = {"base-to-release", base_version, NULL, NULL, NULL, NULL};
  out->report = report_text(out, &parts);
  if (own != NULL)
    spec_schema_resolver_free(own);
  spec_document_set_free(&base_set);
  spec_document_set_free(&rel_set);
  return 1;
}
