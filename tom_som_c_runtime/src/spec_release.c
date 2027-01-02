/* spec_release — see include/spec_release.h: the release document reader. A
 * port of the C++ runtime's spec_release.cpp. */
#include "spec_release.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "spec_change_items.h"
#include "spec_embedded_api.h"
#include "spec_meta.h"
#include "spec_meta_bridge.h"
#include "spec_section_id.h"
#include "yaml.h"

/* ---- the release's allocations --------------------------------------------
 */

static void *ra_keep(SpecRelease *r, void *p) {
  if (r->allocs_len == r->allocs_cap) {
    r->allocs_cap = r->allocs_cap ? r->allocs_cap * 2 : 64;
    r->allocs = realloc(r->allocs, r->allocs_cap * sizeof(void *));
  }
  r->allocs[r->allocs_len++] = p;
  return p;
}

static void *ra_alloc(SpecRelease *r, size_t size) {
  return ra_keep(r, calloc(1, size ? size : 1));
}

static const char *ra_str(SpecRelease *r, const char *s) {
  return s == NULL ? NULL : (const char *)ra_keep(r, som_strdup(s));
}

/* An owned string kept by the release. */
static const char *ra_take(SpecRelease *r, char *owned) {
  return owned == NULL ? NULL : (const char *)ra_keep(r, owned);
}

static SpecStrs ra_strs(SpecRelease *r, const SomStrList *l) {
  SpecStrs out;
  out.len = l->len;
  out.items = ra_alloc(r, (l->len + 1) * sizeof(char *));
  for (size_t i = 0; i < l->len; i++)
    out.items[i] = ra_str(r, l->items[i]);
  return out;
}

/* Grows the array `*items` (of `size`-byte records, `*len` used) by one
 * zeroed record kept by the release; answers it. */
static void *ra_push(SpecRelease *r, void **items, size_t *len, size_t size) {
  void *grown = ra_alloc(r, (*len + 1) * size);
  if (*len > 0)
    memcpy(grown, *items, *len * size);
  *items = grown;
  (*len)++;
  return (char *)grown + (*len - 1) * size;
}

void spec_release_free(SpecRelease *r) {
  if (r == NULL)
    return;
  for (size_t i = 0; i < r->allocs_len; i++)
    free(r->allocs[i]);
  free(r->allocs);
  som_json_free(r->dependency_changes_json);
  if (r->owned_set != NULL) {
    spec_document_set_free(r->owned_set);
    free(r->owned_set);
  }
  memset(r, 0, sizeof(*r));
}

/* ---- JSON forms ------------------------------------------------------------
 */

typedef struct {
  SomBuf b;
  int first;
} Jw;

static void jw_open(Jw *w) {
  som_buf_init(&w->b);
  som_buf_putc(&w->b, '{');
  w->first = 1;
}

static void jw_key(Jw *w, const char *key) {
  if (!w->first)
    som_buf_putc(&w->b, ',');
  w->first = 0;
  som_buf_putc(&w->b, '"');
  som_buf_puts(&w->b, key);
  som_buf_puts(&w->b, "\":");
}

static void jw_s(SomBuf *b, const char *v) {
  if (v == NULL) {
    som_buf_puts(b, "null");
    return;
  }
  char *e = som_json_encode_str(v);
  som_buf_puts(b, e);
  free(e);
}

static void jw_str(Jw *w, const char *key, const char *v) {
  jw_key(w, key);
  jw_s(&w->b, v);
}

static void jw_bool(Jw *w, const char *key, SpecOptBool v) {
  jw_key(w, key);
  som_buf_puts(&w->b, v < 0 ? "null" : v ? "true" : "false");
}

static void jw_strs(Jw *w, const char *key, SpecStrs v) {
  jw_key(w, key);
  som_buf_putc(&w->b, '[');
  for (size_t i = 0; i < v.len; i++) {
    if (i > 0)
      som_buf_putc(&w->b, ',');
    jw_s(&w->b, v.items[i]);
  }
  som_buf_putc(&w->b, ']');
}

/* A raw JSON value (owned). */
static void jw_raw(Jw *w, const char *key, char *json) {
  jw_key(w, key);
  som_buf_puts(&w->b, json);
  free(json);
}

static char *jw_close(Jw *w) {
  som_buf_putc(&w->b, '}');
  return som_buf_take(&w->b);
}

typedef char *(*ToJson)(const void *item);

static char *jw_list(const void *items, size_t len, size_t size, ToJson f) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_putc(&b, '[');
  for (size_t i = 0; i < len; i++) {
    if (i > 0)
      som_buf_putc(&b, ',');
    char *j = f((const char *)items + i * size);
    som_buf_puts(&b, j);
    free(j);
  }
  som_buf_putc(&b, ']');
  return som_buf_take(&b);
}

static char *taken_in_json(const void *p) {
  const SpecTakenInRelease *t = p;
  Jw w;
  jw_open(&w);
  jw_str(&w, "path", t->path);
  jw_str(&w, "id", t->id);
  jw_str(&w, "version", t->version);
  jw_str(&w, "date", t->date);
  return jw_close(&w);
}

static char *replay_json(const void *p) {
  const SpecReplayedRelease *t = p;
  Jw w;
  jw_open(&w);
  jw_str(&w, "path", t->path);
  jw_str(&w, "id", t->id);
  jw_str(&w, "version", t->version);
  return jw_close(&w);
}

static char *owed_json(const void *p) {
  const SpecOwedReplay *t = p;
  Jw w;
  jw_open(&w);
  jw_str(&w, "path", t->path);
  jw_str(&w, "id", t->id);
  jw_str(&w, "version", t->version);
  jw_str(&w, "date", t->date);
  return jw_close(&w);
}

static char *part_json(const SpecReleasePart *r) {
  Jw w;
  jw_open(&w);
  jw_str(&w, "path", r->path);
  jw_str(&w, "product", r->product);
  jw_str(&w, "version", r->version);
  jw_str(&w, "kind", r->kind);
  jw_str(&w, "line", r->line);
  jw_str(&w, "releasePath", r->release_path);
  jw_str(&w, "status", r->status);
  jw_str(&w, "base", r->base);
  jw_str(&w, "plannedStart", r->planned_start);
  jw_str(&w, "actualStart", r->actual_start);
  jw_str(&w, "plannedRelease", r->planned_release);
  jw_str(&w, "actualRelease", r->actual_release);
  jw_str(&w, "tag", r->tag);
  jw_str(&w, "nextReview", r->next_review);
  jw_raw(&w, "takenIn",
         jw_list(r->taken_in, r->taken_in_len, sizeof(SpecTakenInRelease),
                 taken_in_json));
  jw_raw(&w, "replays",
         jw_list(r->replays, r->replays_len, sizeof(SpecReplayedRelease),
                 replay_json));
  jw_raw(&w, "owedReplays",
         jw_list(r->owed_replays, r->owed_replays_len, sizeof(SpecOwedReplay),
                 owed_json));
  return jw_close(&w);
}

static char *evidence_json(const void *p) {
  const SpecEvidenceRun *e = p;
  Jw w;
  jw_open(&w);
  jw_str(&w, "path", e->path);
  jw_str(&w, "id", e->id);
  jw_str(&w, "side", e->side);
  jw_str(&w, "commit", e->commit);
  jw_str(&w, "date", e->date);
  jw_str(&w, "result", e->result);
  jw_str(&w, "record", e->record);
  return jw_close(&w);
}

static char *gap_json(const void *p) {
  const SpecGapClosure *g = p;
  Jw w;
  jw_open(&w);
  jw_str(&w, "path", g->path);
  jw_str(&w, "id", g->id);
  jw_str(&w, "place", g->place);
  jw_str(&w, "closedBy", g->closed_by);
  return jw_close(&w);
}

static char *defect_json(const SpecDefectDetail *d) {
  Jw w;
  jw_open(&w);
  jw_str(&w, "path", d->path);
  jw_str(&w, "rootCause", d->root_cause);
  jw_strs(&w, "clarifications", d->clarifications);
  jw_strs(&w, "regressionTests", d->regression_tests);
  jw_str(&w, "escapeNote", d->escape_note);
  jw_raw(&w, "evidence",
         jw_list(d->evidence, d->evidence_len, sizeof(SpecEvidenceRun),
                 evidence_json));
  jw_raw(&w, "sameGapElsewhere",
         jw_list(d->same_gap_elsewhere, d->same_gap_elsewhere_len,
                 sizeof(SpecGapClosure), gap_json));
  return jw_close(&w);
}

static char *item_json(const void *p) {
  const SpecChangeItem *i = p;
  Jw w;
  jw_open(&w);
  jw_str(&w, "path", i->path);
  jw_str(&w, "id", i->id);
  jw_str(&w, "title", i->title);
  jw_str(&w, "category", i->category);
  jw_str(&w, "todo", i->todo);
  jw_str(&w, "source", i->source);
  jw_strs(&w, "features", i->features);
  jw_strs(&w, "requirements", i->requirements);
  jw_strs(&w, "stages", i->stages);
  jw_str(&w, "status", i->status);
  jw_str(&w, "statusReason", i->status_reason);
  jw_str(&w, "replaces", i->replaces);
  jw_str(&w, "intendedEffect", i->intended_effect);
  jw_str(&w, "exclusions", i->exclusions);
  jw_str(&w, "userVisibleOutcome", i->user_visible_outcome);
  jw_raw(&w, "defect",
         i->defect != NULL ? defect_json(i->defect) : som_strdup("null"));
  return jw_close(&w);
}

static char *provider_json(const void *p) {
  const SpecProvider *v = p;
  Jw w;
  jw_open(&w);
  jw_str(&w, "path", v->path);
  jw_str(&w, "id", v->id);
  jw_str(&w, "name", v->name);
  jw_str(&w, "kind", v->kind);
  jw_str(&w, "quest", v->quest);
  jw_str(&w, "repository", v->repository);
  jw_str(&w, "forkOrOrganisation", v->fork_or_organisation);
  jw_str(&w, "specRoot", v->spec_root);
  jw_str(&w, "flow", v->flow);
  return jw_close(&w);
}

static char *generated_json(const void *p) {
  const SpecGeneratedTodo *g = p;
  Jw w;
  jw_open(&w);
  jw_str(&w, "todo", g->todo);
  jw_str(&w, "flow", g->flow);
  jw_str(&w, "flowStatus", g->flow_status);
  jw_str(&w, "status", g->status);
  return jw_close(&w);
}

static char *dependency_json(const void *p) {
  const SpecDependencyChange *d = p;
  Jw w;
  jw_open(&w);
  jw_str(&w, "id", d->id);
  jw_str(&w, "title", d->title);
  jw_str(&w, "status", d->status);
  jw_str(&w, "due", d->due);
  jw_str(&w, "provider", d->provider);
  jw_str(&w, "form", d->form);
  jw_str(&w, "interface", d->interface_path);
  Jw n;
  jw_open(&n);
  jw_strs(&n, "changeItems", d->needed_by_change_items);
  jw_strs(&n, "features", d->needed_by_features);
  jw_strs(&n, "stages", d->needed_by_stages);
  jw_strs(&n, "deferred", d->needed_by_deferred);
  jw_str(&n, "byContract", d->by_contract);
  jw_str(&n, "byImplementation", d->by_implementation);
  jw_str(&n, "release", d->needed_by_release);
  jw_raw(&w, "neededBy", jw_close(&n));
  jw_str(&w, "state", d->state);
  jw_str(&w, "plannedAvailability", d->planned_availability);
  jw_str(&w, "providerRelease", d->provider_release);
  jw_str(&w, "providerReleaseStatus", d->provider_release_status);
  jw_strs(&w, "changeItems", d->change_items);
  jw_raw(&w, "generated",
         jw_list(d->generated, d->generated_len, sizeof(SpecGeneratedTodo),
                 generated_json));
  return jw_close(&w);
}

static char *sync_json(const void *p) {
  const SpecSyncPoint *s = p;
  Jw w;
  jw_open(&w);
  jw_str(&w, "path", s->path);
  jw_str(&w, "id", s->id);
  jw_str(&w, "partnerProduct", s->partner_product);
  jw_str(&w, "partnerRelease", s->partner_release);
  jw_str(&w, "position", s->position);
  jw_str(&w, "state", s->state);
  jw_str(&w, "agreedDate", s->agreed_date);
  jw_str(&w, "decision", s->decision);
  jw_strs(&w, "sharedSections", s->shared_sections);
  return jw_close(&w);
}

static char *delivered_json(const void *p) {
  const SpecDeliveredItem *e = p;
  Jw w;
  jw_open(&w);
  jw_str(&w, "path", e->path);
  jw_str(&w, "id", e->id);
  jw_str(&w, "changeItem", e->change_item);
  jw_bool(&w, "delivered", e->delivered);
  jw_bool(&w, "released", e->released);
  jw_bool(&w, "acceptancePassed", e->acceptance_passed);
  jw_bool(&w, "dependenciesInProduction", e->dependencies_in_production);
  jw_bool(&w, "enabledForUsers", e->enabled_for_users);
  jw_bool(&w, "documentationUpdated", e->documentation_updated);
  return jw_close(&w);
}

static char *switched_json(const void *p) {
  const SpecSwitchedOffFeature *s = p;
  Jw w;
  jw_open(&w);
  jw_str(&w, "path", s->path);
  jw_str(&w, "id", s->id);
  jw_str(&w, "feature", s->feature);
  jw_str(&w, "dependency", s->dependency);
  return jw_close(&w);
}

static char *status_json(const void *p) {
  const SpecFeatureStatus *s = p;
  Jw w;
  jw_open(&w);
  jw_str(&w, "path", s->path);
  jw_str(&w, "id", s->id);
  jw_str(&w, "feature", s->feature);
  jw_str(&w, "status", s->status);
  return jw_close(&w);
}

static char *delivery_json(const SpecDeliveryRecord *d) {
  Jw w;
  jw_open(&w);
  jw_str(&w, "path", d->path);
  jw_key(&w, "present");
  som_buf_puts(&w.b, d->present ? "true" : "false");
  jw_strs(&w, "stagesDelivered", d->stages_delivered);
  jw_str(&w, "changeReport", d->change_report);
  jw_raw(&w, "items",
         jw_list(d->items, d->items_len, sizeof(SpecDeliveredItem),
                 delivered_json));
  jw_raw(&w, "switchedOff",
         jw_list(d->switched_off, d->switched_off_len,
                 sizeof(SpecSwitchedOffFeature), switched_json));
  jw_raw(&w, "featureStatus",
         jw_list(d->feature_status, d->feature_status_len,
                 sizeof(SpecFeatureStatus), status_json));
  return jw_close(&w);
}

char *spec_release_to_json(const SpecRelease *r) {
  Jw w;
  jw_open(&w);
  jw_str(&w, "prm", r->prm_name);
  jw_str(&w, "blueprint", r->blueprint_name);
  jw_raw(&w, "release", part_json(&r->release));
  jw_str(&w, "changeSet", r->change_set_path);
  jw_raw(&w, "changeItems",
         jw_list(r->change_items, r->change_items_len, sizeof(SpecChangeItem),
                 item_json));
  jw_raw(&w, "providers",
         jw_list(r->providers, r->providers_len, sizeof(SpecProvider),
                 provider_json));
  jw_raw(&w, "dependencyChanges",
         jw_list(r->dependency_changes, r->dependency_changes_len,
                 sizeof(SpecDependencyChange), dependency_json));
  jw_str(&w, "dependencyChangesError", r->dependency_changes_error);
  jw_raw(&w, "syncPoints",
         jw_list(r->sync_points, r->sync_points_len, sizeof(SpecSyncPoint),
                 sync_json));
  jw_str(&w, "impactSet", r->impact_set);
  jw_raw(&w, "deliveryRecord", delivery_json(&r->delivery_record));
  return jw_close(&w);
}

char *spec_change_item_to_json(const SpecChangeItem *item) {
  return item_json(item);
}

char *spec_dependency_change_address(const SpecDependencyChange *d) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, d->path);
  som_buf_putc(&b, '#');
  som_buf_puts(&b, d->id);
  return som_buf_take(&b);
}

/* ---- small forms -----------------------------------------------------------
 */

static int is_trim(char c) {
  return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f' ||
         c == '\v';
}

void spec_split_release_list(const char *value, SomStrList *out) {
  som_strlist_init(out);
  if (value == NULL)
    return;
  const char *from = value;
  for (;;) {
    const char *comma = strchr(from, ',');
    const char *end = comma != NULL ? comma : from + strlen(from);
    const char *a = from, *z = end;
    while (a < z && is_trim(*a))
      a++;
    while (z > a && is_trim(z[-1]))
      z--;
    if (z > a)
      som_strlist_push(out, som_strdup_n(a, (size_t)(z - a)));
    if (comma == NULL)
      return;
    from = comma + 1;
  }
}

int spec_change_item_ref_parse(const char *text, SpecChangeItemRef *out) {
  SpecChangeItemName n;
  if (!spec_parse_change_item(text, &n))
    return 0;
  out->version = n.version[0] != '\0' ? som_strdup(n.version) : NULL;
  out->id = som_strdup(n.id);
  spec_change_item_name_free(&n);
  return 1;
}

void spec_change_item_ref_free(SpecChangeItemRef *r) {
  free(r->version);
  free(r->id);
  r->version = NULL;
  r->id = NULL;
}

const SpecDocument *spec_release_prm(const SpecRelease *r) {
  return spec_document_set_get(r->set, r->prm_name);
}

const SpecDocument *spec_release_blueprint(const SpecRelease *r) {
  return r->blueprint_name != NULL
             ? spec_document_set_get(r->set, r->blueprint_name)
             : NULL;
}

const SpecChangeItem *spec_release_item(const SpecRelease *r, const char *id) {
  for (size_t i = 0; i < r->change_items_len; i++) {
    if (strcmp(r->change_items[i].id, id) == 0)
      return &r->change_items[i];
  }
  return NULL;
}

char *spec_release_label(const SpecRelease *r) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, r->release.product != NULL ? r->release.product : "?");
  som_buf_putc(&b, '@');
  som_buf_puts(&b, r->release.version != NULL ? r->release.version : "?");
  return som_buf_take(&b);
}

/* ---- reading ---------------------------------------------------------------
 */

static char *join_node(const char *path, const SomMetaNode *node) {
  if (node == NULL)
    return som_strdup(path);
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, path);
  som_buf_putc(&b, '/');
  som_buf_puts(&b, som_meta_node_segment(node));
  return som_buf_take(&b);
}

static char *cat(const char *a, const char *b) {
  SomBuf buf;
  som_buf_init(&buf);
  som_buf_puts(&buf, a);
  som_buf_puts(&buf, b);
  return som_buf_take(&buf);
}

static SpecOptBool bool_of(const char *v) {
  if (v != NULL && strcmp(v, "true") == 0)
    return 1;
  if (v != NULL && strcmp(v, "false") == 0)
    return 0;
  return -1;
}

/* A scalar of the parsed YAML as text: a string as it is, a whole number
 * without a fraction, `true` / `false` (Dart's `_scalarText`). Owned. */
static char *scalar_str(const SomJson *v) {
  if (v == NULL)
    return NULL;
  switch (v->type) {
  case SOM_JSON_STR:
    return som_strdup(v->as.str);
  case SOM_JSON_BOOL:
    return som_strdup(v->as.boolean ? "true" : "false");
  case SOM_JSON_INT:
    return som_format_i64(v->as.integer);
  case SOM_JSON_FLOAT: {
    double x = v->as.real;
    if (isnan(x))
      return som_strdup("NaN");
    if (isinf(x))
      return som_strdup(x > 0 ? "Infinity" : "-Infinity");
    if (x == rint(x) && fabs(x) < 1e18)
      return som_format_i64((long long)x);
    YamlValue *y = yaml_value_from_json(v);
    char *out = yaml_scalar_string(y);
    yaml_value_free(y);
    return out;
  }
  default:
    return NULL;
  }
}

static const char *rstr(SpecRelease *r, const SomJson *v) {
  return ra_take(r, scalar_str(v));
}

static SpecStrs rstrs(SpecRelease *r, const SomJson *v) {
  SomStrList l;
  som_strlist_init(&l);
  if (v != NULL && v->type == SOM_JSON_ARRAY) {
    for (size_t i = 0; i < v->as.array.len; i++) {
      char *s = scalar_str(v->as.array.items[i]);
      if (s != NULL)
        som_strlist_push(&l, s);
    }
  }
  SpecStrs out = ra_strs(r, &l);
  som_strlist_free(&l);
  return out;
}

static SpecStrs rlist(SpecRelease *r, const char *value) {
  SomStrList l;
  spec_split_release_list(value, &l);
  SpecStrs out = ra_strs(r, &l);
  som_strlist_free(&l);
  return out;
}

static void read_dependency(SpecRelease *r, const char *path,
                            const SomJson *entry, SpecDependencyChange *d) {
  const SomJson *spec = som_json_get(entry, "spec");
  const SomJson *needed = som_json_get(spec, "neededBy");
  d->path = path;
  d->id = rstr(r, som_json_get(entry, "id"));
  if (d->id == NULL)
    d->id = "";
  d->title = rstr(r, som_json_get(entry, "title"));
  d->status = rstr(r, som_json_get(entry, "status"));
  d->due = rstr(r, som_json_get(entry, "due"));
  d->provider = rstr(r, som_json_get(spec, "provider"));
  d->form = rstr(r, som_json_get(spec, "form"));
  d->interface_path = rstr(r, som_json_get(spec, "interface"));
  d->needed_by_change_items = rstrs(r, som_json_get(needed, "changeItems"));
  d->needed_by_features = rstrs(r, som_json_get(needed, "features"));
  d->needed_by_stages = rstrs(r, som_json_get(needed, "stages"));
  d->needed_by_deferred = rstrs(r, som_json_get(needed, "deferred"));
  d->by_contract = rstr(r, som_json_get(needed, "byContract"));
  d->by_implementation = rstr(r, som_json_get(needed, "byImplementation"));
  d->needed_by_release = rstr(r, som_json_get(needed, "release"));
  d->state = rstr(r, som_json_get(spec, "state"));
  d->planned_availability = rstr(r, som_json_get(spec, "plannedAvailability"));
  d->provider_release = rstr(r, som_json_get(spec, "providerRelease"));
  d->provider_release_status =
      rstr(r, som_json_get(spec, "providerReleaseStatus"));
  d->change_items = rstrs(r, som_json_get(spec, "changeItems"));
  const SomJson *generated = som_json_get(spec, "generated");
  if (generated != NULL && generated->type == SOM_JSON_ARRAY) {
    for (size_t i = 0; i < generated->as.array.len; i++) {
      const SomJson *g = generated->as.array.items[i];
      if (g == NULL || g->type != SOM_JSON_OBJECT)
        continue;
      SpecGeneratedTodo *t =
          ra_push(r, (void **)&d->generated, &d->generated_len,
                  sizeof(SpecGeneratedTodo));
      t->todo = rstr(r, som_json_get(g, "todo"));
      t->flow = rstr(r, som_json_get(g, "flow"));
      t->flow_status = rstr(r, som_json_get(g, "flowStatus"));
      t->status = rstr(r, som_json_get(g, "status"));
    }
  }
  d->entry = entry;
}

/* An item of a list: its path, its effective section id, its form's values. */
typedef struct {
  const char *path;
  const char *id;
  SomMap form;
} Item;

typedef struct {
  Item *items;
  size_t len;
} Items;

static const char *item_f(const Item *i, const char *key) {
  return som_map_get(&i->form, key);
}

typedef struct {
  SpecRelease *r;
  const SpecDocument *doc;
  const SomMetaTree *tree;
} Reader;

/* The values of the class-level form of the section `node` at `path`. */
static void reader_form(const Reader *rd, const char *path,
                        const SomMetaNode *node, SomMap *out) {
  som_map_init(out);
  const SomMetaNode *f =
      node == NULL ? NULL : som_meta_node_child_by_member(node, "content");
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, path);
  som_buf_putc(&b, '/');
  som_buf_puts(&b, f == NULL ? "content" : som_meta_node_segment(f));
  char *form_path = som_buf_take(&b);
  SomStrList names;
  spec_document_form_field_names(rd->doc, form_path, &names);
  for (size_t i = 0; i < names.len; i++)
    som_map_set(out, names.items[i],
                spec_document_form_field(rd->doc, form_path, names.items[i]));
  som_strlist_free(&names);
  free(form_path);
}

/* The items of the list member `member` of `owner` at `owner_path`. */
static void reader_items(const Reader *rd, const char *owner_path,
                         const SomMetaNode *owner, const char *member,
                         Items *out) {
  out->items = NULL;
  out->len = 0;
  const SomMetaNode *list =
      owner == NULL ? NULL : som_meta_node_child_by_member(owner, member);
  if (list == NULL)
    return;
  char *list_path = join_node(owner_path, list);
  const char *pattern = list->section_id_pattern;
  if (pattern[0] == '\0' && list->element_node != NULL)
    pattern = list->element_node->section_id_pattern;
  const char *stem = list->member_name[0] != '\0' ? list->member_name
                                                  : som_meta_node_segment(list);
  const SomStrList *items = spec_document_list_items(rd->doc, list_path);
  if (items != NULL && items->len > 0) {
    out->items = calloc(items->len, sizeof(Item));
    for (size_t i = 0; i < items->len; i++) {
      const char *item = items->items[i];
      Item *it = &out->items[out->len++];
      it->path = ra_str(rd->r, item);
      it->id = ra_take(rd->r, spec_effective_list_item_section_id(
                                  spec_document_item_section_id(rd->doc, item),
                                  pattern[0] != '\0' ? pattern : NULL,
                                  (long long)i + 1, stem));
      reader_form(rd, item, list->element_node, &it->form);
    }
  }
  free(list_path);
}

static void items_free(Items *it) {
  for (size_t i = 0; i < it->len; i++)
    som_map_free(&it->items[i].form);
  free(it->items);
  it->items = NULL;
  it->len = 0;
}

#define F(it, key) ra_str(r, item_f(it, key))

static void reader_read(const Reader *rd) {
  SpecRelease *r = rd->r;
  const SomMetaNode *root = rd->tree->root;
  const char *root_path = som_meta_node_segment(root);

  const SomMetaNode *rel = som_meta_node_child_by_member(root, "release");
  char *rel_path = join_node(root_path, rel);
  Item rel_form;
  rel_form.path = rel_path;
  reader_form(rd, rel_path, rel, &rel_form.form);
  SpecReleasePart *part = &r->release;
  part->path = ra_take(r, cat(rel_path, "/content"));
  part->product = F(&rel_form, "product");
  part->version = F(&rel_form, "version");
  part->kind = F(&rel_form, "kind");
  part->line = F(&rel_form, "line");
  part->release_path = F(&rel_form, "path");
  part->status = F(&rel_form, "status");
  part->base = F(&rel_form, "base");
  part->planned_start = F(&rel_form, "plannedStart");
  part->actual_start = F(&rel_form, "actualStart");
  part->planned_release = F(&rel_form, "plannedRelease");
  part->actual_release = F(&rel_form, "actualRelease");
  part->tag = F(&rel_form, "tag");
  part->next_review = F(&rel_form, "nextReview");
  som_map_free(&rel_form.form);
  Items its;
  reader_items(rd, rel_path, rel, "takenIn", &its);
  for (size_t k = 0; k < its.len; k++) {
    SpecTakenInRelease *t =
        ra_push(r, (void **)&part->taken_in, &part->taken_in_len,
                sizeof(SpecTakenInRelease));
    t->path = its.items[k].path;
    t->id = its.items[k].id;
    t->version = F(&its.items[k], "version");
    t->date = F(&its.items[k], "date");
  }
  items_free(&its);
  reader_items(rd, rel_path, rel, "replays", &its);
  for (size_t k = 0; k < its.len; k++) {
    SpecReplayedRelease *t =
        ra_push(r, (void **)&part->replays, &part->replays_len,
                sizeof(SpecReplayedRelease));
    t->path = its.items[k].path;
    t->id = its.items[k].id;
    t->version = F(&its.items[k], "version");
  }
  items_free(&its);
  reader_items(rd, rel_path, rel, "owedReplays", &its);
  for (size_t k = 0; k < its.len; k++) {
    SpecOwedReplay *t =
        ra_push(r, (void **)&part->owed_replays, &part->owed_replays_len,
                sizeof(SpecOwedReplay));
    t->path = its.items[k].path;
    t->id = its.items[k].id;
    t->version = F(&its.items[k], "version");
    t->date = F(&its.items[k], "date");
  }
  items_free(&its);
  free(rel_path);

  const SomMetaNode *change_set =
      som_meta_node_child_by_member(root, "changeSet");
  reader_items(rd, root_path, root, "changeSet", &its);
  for (size_t k = 0; k < its.len; k++) {
    const Item *v = &its.items[k];
    const SomMetaNode *element =
        change_set == NULL ? NULL : change_set->element_node;
    const SomMetaNode *defect_node =
        element == NULL
            ? NULL
            : som_meta_node_child_by_member(element, "defectDetail");
    char *defect_path = join_node(v->path, defect_node);
    SpecChangeItem *ci = ra_push(r, (void **)&r->change_items,
                                 &r->change_items_len, sizeof(SpecChangeItem));
    if (defect_node != NULL &&
        spec_document_has_values_under(rd->doc, defect_path)) {
      Item df;
      reader_form(rd, defect_path, defect_node, &df.form);
      SpecDefectDetail *d = ra_alloc(r, sizeof(SpecDefectDetail));
      d->path = ra_str(r, defect_path);
      d->root_cause = F(&df, "rootCause");
      d->escape_note = F(&df, "escapeNote");
      d->clarifications = rlist(r, item_f(&df, "clarifications"));
      d->regression_tests = rlist(r, item_f(&df, "regressionTests"));
      som_map_free(&df.form);
      Items ev;
      reader_items(rd, defect_path, defect_node, "evidence", &ev);
      for (size_t e = 0; e < ev.len; e++) {
        SpecEvidenceRun *x = ra_push(r, (void **)&d->evidence, &d->evidence_len,
                                     sizeof(SpecEvidenceRun));
        x->path = ev.items[e].path;
        x->id = ev.items[e].id;
        x->side = F(&ev.items[e], "side");
        x->commit = F(&ev.items[e], "commit");
        x->date = F(&ev.items[e], "date");
        x->result = F(&ev.items[e], "result");
        x->record = F(&ev.items[e], "path");
      }
      items_free(&ev);
      reader_items(rd, defect_path, defect_node, "sameGapElsewhere", &ev);
      for (size_t e = 0; e < ev.len; e++) {
        SpecGapClosure *x =
            ra_push(r, (void **)&d->same_gap_elsewhere,
                    &d->same_gap_elsewhere_len, sizeof(SpecGapClosure));
        x->path = ev.items[e].path;
        x->id = ev.items[e].id;
        x->place = F(&ev.items[e], "place");
        x->closed_by = F(&ev.items[e], "closedBy");
      }
      items_free(&ev);
      ci->defect = d;
    }
    free(defect_path);
    ci->path = v->path;
    ci->id = v->id;
    ci->title = ra_str(r, spec_document_headline(rd->doc, v->path));
    ci->category = F(v, "category");
    ci->todo = F(v, "todo");
    ci->source = F(v, "source");
    ci->status = F(v, "status");
    ci->status_reason = F(v, "statusReason");
    ci->replaces = F(v, "replaces");
    ci->features = rlist(r, item_f(v, "features"));
    ci->requirements = rlist(r, item_f(v, "requirements"));
    ci->stages = rlist(r, item_f(v, "stages"));
    ci->intended_effect = F(v, "intendedEffect");
    ci->exclusions = F(v, "exclusions");
    ci->user_visible_outcome = F(v, "userVisibleOutcome");
  }
  items_free(&its);
  r->change_set_path = ra_take(r, join_node(root_path, change_set));

  reader_items(rd, root_path, root, "providers", &its);
  for (size_t k = 0; k < its.len; k++) {
    const Item *v = &its.items[k];
    SpecProvider *p = ra_push(r, (void **)&r->providers, &r->providers_len,
                              sizeof(SpecProvider));
    p->path = v->path;
    p->id = v->id;
    p->name = ra_str(r, spec_document_headline(rd->doc, v->path));
    p->kind = F(v, "kind");
    p->quest = F(v, "quest");
    p->repository = F(v, "repository");
    p->fork_or_organisation = F(v, "forkOrOrganisation");
    p->spec_root = F(v, "specRoot");
    p->flow = F(v, "flow");
  }
  items_free(&its);

  const SomMetaNode *sync_node =
      som_meta_node_child_by_member(root, "synchronizationPoints");
  reader_items(rd, root_path, root, "synchronizationPoints", &its);
  for (size_t k = 0; k < its.len; k++) {
    const Item *v = &its.items[k];
    const SomMetaNode *shared =
        sync_node == NULL || sync_node->element_node == NULL
            ? NULL
            : som_meta_node_child_by_member(sync_node->element_node,
                                            "sharedSections");
    SpecSyncPoint *s = ra_push(r, (void **)&r->sync_points, &r->sync_points_len,
                               sizeof(SpecSyncPoint));
    s->path = v->path;
    s->id = v->id;
    s->partner_product = F(v, "partnerProduct");
    s->partner_release = F(v, "partnerRelease");
    s->position = F(v, "position");
    s->state = F(v, "state");
    s->agreed_date = F(v, "agreedDate");
    s->decision = F(v, "decision");
    if (shared != NULL) {
      s->shared_sections_path = ra_take(r, join_node(v->path, shared));
      s->shared_sections =
          rlist(r, spec_document_form_field(rd->doc, s->shared_sections_path,
                                            "refs"));
    } else {
      s->shared_sections = rlist(r, NULL);
    }
  }
  items_free(&its);

  const SomMetaNode *dep_node =
      som_meta_node_child_by_member(root, "dependencyChanges");
  char *dep_owner = join_node(root_path, dep_node);
  r->dependency_changes_path = ra_take(r, cat(dep_owner, "/content"));
  free(dep_owner);
  SpecEmbeddedError err;
  spec_embedded_error_init(&err);
  SomJson *value = NULL;
  if (spec_embedded(rd->doc, r->dependency_changes_path, &value, &err)) {
    if (value != NULL && value->type == SOM_JSON_ARRAY) {
      for (size_t i = 0; i < value->as.array.len; i++) {
        const SomJson *e = value->as.array.items[i];
        if (e == NULL || e->type != SOM_JSON_OBJECT)
          continue;
        SpecDependencyChange *d =
            ra_push(r, (void **)&r->dependency_changes,
                    &r->dependency_changes_len, sizeof(SpecDependencyChange));
        read_dependency(r, r->dependency_changes_path, e, d);
      }
    }
    r->dependency_changes_json = value;
  } else {
    r->dependency_changes_error = err.code;
  }
  spec_embedded_error_free(&err);

  const SomMetaNode *impact_node =
      som_meta_node_child_by_member(root, "impactSet");
  char *impact_owner = join_node(root_path, impact_node);
  r->impact_set_path = ra_take(r, cat(impact_owner, "/content"));
  free(impact_owner);
  r->impact_set =
      ra_str(r, spec_document_form_field(rd->doc, r->impact_set_path, "path"));

  const SomMetaNode *dlr_node =
      som_meta_node_child_by_member(root, "deliveryRecord");
  char *dlr_path = join_node(root_path, dlr_node);
  Item dlr_form;
  reader_form(rd, dlr_path, dlr_node, &dlr_form.form);
  SpecDeliveryRecord *dlr = &r->delivery_record;
  dlr->path = ra_str(r, dlr_path);
  dlr->present = spec_document_has_values_under(rd->doc, dlr_path);
  dlr->stages_delivered = rlist(r, item_f(&dlr_form, "stagesDelivered"));
  dlr->change_report = F(&dlr_form, "changeReport");
  som_map_free(&dlr_form.form);
  reader_items(rd, dlr_path, dlr_node, "items", &its);
  for (size_t k = 0; k < its.len; k++) {
    const Item *v = &its.items[k];
    SpecDeliveredItem *e = ra_push(r, (void **)&dlr->items, &dlr->items_len,
                                   sizeof(SpecDeliveredItem));
    e->path = v->path;
    e->id = v->id;
    e->change_item = F(v, "changeItem");
    e->delivered = bool_of(item_f(v, "delivered"));
    e->released = bool_of(item_f(v, "released"));
    e->acceptance_passed = bool_of(item_f(v, "acceptancePassed"));
    e->dependencies_in_production =
        bool_of(item_f(v, "dependenciesInProduction"));
    e->enabled_for_users = bool_of(item_f(v, "enabledForUsers"));
    e->documentation_updated = bool_of(item_f(v, "documentationUpdated"));
  }
  items_free(&its);
  reader_items(rd, dlr_path, dlr_node, "switchedOff", &its);
  for (size_t k = 0; k < its.len; k++) {
    const Item *v = &its.items[k];
    SpecSwitchedOffFeature *s =
        ra_push(r, (void **)&dlr->switched_off, &dlr->switched_off_len,
                sizeof(SpecSwitchedOffFeature));
    s->path = v->path;
    s->id = v->id;
    s->feature = F(v, "feature");
    s->dependency = F(v, "dependency");
  }
  items_free(&its);
  reader_items(rd, dlr_path, dlr_node, "featureStatus", &its);
  for (size_t k = 0; k < its.len; k++) {
    const Item *v = &its.items[k];
    SpecFeatureStatus *s =
        ra_push(r, (void **)&dlr->feature_status, &dlr->feature_status_len,
                sizeof(SpecFeatureStatus));
    s->path = v->path;
    s->id = v->id;
    s->feature = F(v, "feature");
    s->status = F(v, "status");
  }
  items_free(&its);
  free(dlr_path);
}

#undef F

int spec_release_read(const SpecDocumentSet *set, SpecRelease *out) {
  const char *prm =
      spec_document_set_name_of(set, SPEC_RELEASE_PRM_ROOT_SECTION_ID);
  if (prm == NULL)
    return 0;
  memset(out, 0, sizeof(*out));
  out->set = set;
  out->prm_name = ra_str(out, prm);
  out->blueprint_name = ra_str(
      out,
      spec_document_set_name_of(set, SPEC_RELEASE_BLUEPRINT_ROOT_SECTION_ID));
  const char *root_type = spec_document_set_root_of(set, prm);
  SomMetaTree *tree = som_build_meta_tree(set->model, root_type, NULL);
  if (tree == NULL)
    return 1;
  Reader rd = {out, spec_document_set_get(set, prm), tree};
  reader_read(&rd);
  som_meta_tree_free(tree);
  return 1;
}
