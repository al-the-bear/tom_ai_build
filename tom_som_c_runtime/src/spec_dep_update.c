/* spec_dep_update — the dependency update: a port of the Dart reference
 * `release/spec_dep_update.dart` (see include/spec_dep_update.h). */
#include "spec_dep_update.h"

#include <stdlib.h>
#include <string.h>

#include "spec_document_set.h"
#include "spec_embedded_api.h"
#include "spec_rcy_internal.h"

typedef SomJson J;

/* ---- the planning writes (the round end uses them) ----------------------- */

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

/* ---- the constants ------------------------------------------------------- */

const SpecDepUpdateOnEvent SPEC_DEP_UPDATE_ON_EVENT[] = {
    {"status", "dependency_update"},
    {"flow", "dependency_update"},
    {"member_added", "dependency_update"}};

const char *const SPEC_DEP_ENTRY_STATES[] = {"to-file", "filed",    "accepted",
                                             "agreed",  "in-work",  "available",
                                             "refused", "withdrawn"};

const char *const SPEC_DEP_AGREED_STATES[] = {"agreed", "in-work", "available"};

const char *const SPEC_DEP_REFUSED_FLOW_STATUSES[] = {"refused", "rejected"};

const char *const SPEC_DEP_NEGOTIATION_OUTCOMES[] = {"agreed", "modified"};

static const char *const LEFT_ITEM_STATUSES[] = {"dropped", "moved"};

static const char *const PROPOSAL_KIND_NAMES[SPEC_DEP_PROPOSAL_KIND_COUNT] = {
    "interfaceChanged", "negotiationOutcome", "bodyRefresh", "memberAdded",
    "todoDeleted"};

const char *spec_dep_proposal_kind_name(SpecDepProposalKind kind) {
  return (int)kind >= 0 && kind < SPEC_DEP_PROPOSAL_KIND_COUNT
             ? PROPOSAL_KIND_NAMES[kind]
             : "";
}

static int in_list(const char *s, const char *const *list, size_t n) {
  if (s == NULL)
    return 0;
  for (size_t i = 0; i < n; i++) {
    if (strcmp(s, list[i]) == 0)
      return 1;
  }
  return 0;
}

const char *spec_dep_tracking_status_of_state(const char *state) {
  static const char *const from[] = {"filed",    "accepted",  "agreed",
                                     "in-work",  "available", "refused",
                                     "withdrawn"};
  static const char *const to[] = {"filed",    "accepted",  "accepted",
                                   "in-work",  "delivered", "refused",
                                   "withdrawn"};
  for (size_t i = 0; state != NULL && i < 7; i++) {
    if (strcmp(state, from[i]) == 0)
      return to[i];
  }
  return NULL;
}

const char *spec_dep_group_tracking_status(const char *const *statuses,
                                           size_t len) {
  if (len == 0)
    return NULL;
  size_t open = 0;
  int all_refused = 1, all_ended = 1, working = 0, accepted = 0;
  for (size_t i = 0; i < len; i++) {
    const char *s = statuses[i];
    if (strcmp(s, "withdrawn") == 0)
      continue;
    open++;
    if (strcmp(s, "refused") != 0)
      all_refused = 0;
    if (strcmp(s, "delivered") != 0 && strcmp(s, "refused") != 0)
      all_ended = 0;
    if (strcmp(s, "in-work") == 0 || strcmp(s, "delivered") == 0)
      working = 1;
    if (strcmp(s, "accepted") == 0)
      accepted = 1;
  }
  if (open == 0)
    return "withdrawn";
  if (all_refused)
    return "refused";
  if (all_ended)
    return "delivered";
  if (working)
    return "in-work";
  if (accepted)
    return "accepted";
  return "filed";
}

/* ---- refusal, plan and result -------------------------------------------- */

void spec_dep_update_refusal_init(SpecDepUpdateRefusal *r) {
  memset(r, 0, sizeof *r);
}

void spec_dep_update_refusal_free(SpecDepUpdateRefusal *r) {
  free(r->code);
  free(r->message);
  memset(r, 0, sizeof *r);
}

static void refuse(SpecDepUpdateRefusal *r, const char *code, char *message) {
  if (r == NULL) {
    free(message);
    return;
  }
  free(r->code);
  free(r->message);
  r->code = som_strdup(code);
  r->message = message;
}

static J *jstr(const char *s) {
  return s == NULL ? som_json_new_null() : som_json_new_str(s);
}

SomJson *spec_dep_update_plan_to_json_value(const SpecDepUpdatePlan *p) {
  J *o = som_json_new_object();
  som_json_object_put(o, "format", jstr(SPEC_DEP_UPDATE_PLAN_FORMAT));
  som_json_object_put(o, "formatVersion", jstr(SPEC_DEP_UPDATE_PLAN_VERSION));
  som_json_object_put(o, "release", jstr(p->release));
  som_json_object_put(o, "prm", jstr(p->prm));
  som_json_object_put(o, "ownerQuest", jstr(p->owner_quest));
  som_json_object_put(o, "idStem", jstr(p->id_stem));
  som_json_object_put(o, "create", som_json_clone(p->create));
  som_json_object_put(o, "update", som_json_clone(p->update));
  som_json_object_put(o, "place", som_json_clone(p->place));
  som_json_object_put(o, "proposals", som_json_clone(p->proposals));
  som_json_object_put(o, "messages", som_json_clone(p->messages));
  som_json_object_put(o, "derived", som_json_clone(p->derived));
  som_json_object_put(o, "prmWrites", som_json_clone(p->prm_writes));
  char *check = spec_dep_check_result_to_json(&p->check);
  J *c = som_json_parse(check, NULL);
  free(check);
  som_json_object_put(o, "check", c != NULL ? c : som_json_new_null());
  return o;
}

char *spec_dep_update_plan_to_json(const SpecDepUpdatePlan *plan) {
  J *v = spec_dep_update_plan_to_json_value(plan);
  char *out = spec_json_encode(v);
  som_json_free(v);
  return out;
}

void spec_dep_update_result_free(SpecDepUpdateResult *r) {
  SpecDepUpdatePlan *p = &r->plan;
  free(p->release);
  free(p->prm);
  free(p->owner_quest);
  free(p->id_stem);
  som_json_free(p->create);
  som_json_free(p->update);
  som_json_free(p->place);
  som_json_free(p->proposals);
  som_json_free(p->messages);
  som_json_free(p->derived);
  som_json_free(p->prm_writes);
  spec_dep_check_result_free(&p->check);
  som_json_free(r->entries);
  free(r->path);
  memset(r, 0, sizeof *r);
}

int spec_dep_update_result_changes_prm(const SpecDepUpdateResult *r) {
  return som_json_array_len(r->plan.prm_writes) > 0;
}

int spec_dep_update_result_write_to(const SpecDepUpdateResult *r,
                                    SpecDocument *prm, const SpecModel *model,
                                    SpecSchemaResolver *schemas,
                                    SpecEmbeddedError *err) {
  if (!spec_dep_update_result_changes_prm(r))
    return 1;
  return spec_set_embedded(prm, r->path, r->entries, model, schemas, err);
}

char *spec_dep_update_id_stem(const SpecRelease *release) {
  const char *product =
      release->release.product != NULL ? release->release.product : "product";
  if (strncmp(product, "tom_", 4) == 0)
    product += 4;
  SomBuf b;
  som_buf_init(&b);
  for (const char *p = product; *p != '\0'; p++) {
    if ((*p >= 'a' && *p <= 'z') || (*p >= '0' && *p <= '9'))
      som_buf_putc(&b, *p);
  }
  som_buf_puts(&b, "dep");
  const char *version = release->release.version;
  for (const char *p = version != NULL ? version : ""; *p != '\0'; p++) {
    if (*p >= '0' && *p <= '9')
      som_buf_putc(&b, *p);
  }
  return som_buf_take(&b);
}

/* ---- JSON helpers -------------------------------------------------------- */

static const char *jgets(const J *o, const char *k) {
  return som_json_as_str(som_json_get(o, k));
}

static int jnull(const J *v) { return v == NULL || v->type == SOM_JSON_NULL; }

/* Dart's `==` over JSON values (maps and lists deeply, as `_same`). */
static int jsame(const J *a, const J *b) {
  if (jnull(a) || jnull(b))
    return jnull(a) && jnull(b);
  int an = a->type == SOM_JSON_INT || a->type == SOM_JSON_FLOAT;
  int bn = b->type == SOM_JSON_INT || b->type == SOM_JSON_FLOAT;
  if (an || bn) {
    if (!(an && bn))
      return 0;
    double x = a->type == SOM_JSON_INT ? (double)a->as.integer : a->as.real;
    double y = b->type == SOM_JSON_INT ? (double)b->as.integer : b->as.real;
    return x == y;
  }
  if (a->type != b->type)
    return 0;
  switch (a->type) {
  case SOM_JSON_BOOL:
    return a->as.boolean == b->as.boolean;
  case SOM_JSON_STR:
    return strcmp(a->as.str, b->as.str) == 0;
  case SOM_JSON_ARRAY:
    if (a->as.array.len != b->as.array.len)
      return 0;
    for (size_t i = 0; i < a->as.array.len; i++) {
      if (!jsame(a->as.array.items[i], b->as.array.items[i]))
        return 0;
    }
    return 1;
  case SOM_JSON_OBJECT:
    if (a->as.object.len != b->as.object.len)
      return 0;
    for (size_t i = 0; i < a->as.object.len; i++) {
      const char *k = a->as.object.members[i].key;
      int found = 0;
      for (size_t j = 0; j < b->as.object.len; j++) {
        if (strcmp(b->as.object.members[j].key, k) == 0) {
          found = 1;
          if (!jsame(a->as.object.members[i].value,
                     b->as.object.members[j].value))
            return 0;
          break;
        }
      }
      if (!found)
        return 0;
    }
    return 1;
  default:
    return 1;
  }
}

static void jremove(J *o, const char *k) {
  if (o == NULL || o->type != SOM_JSON_OBJECT)
    return;
  for (size_t i = 0; i < o->as.object.len; i++) {
    if (strcmp(o->as.object.members[i].key, k) != 0)
      continue;
    free(o->as.object.members[i].key);
    som_json_free(o->as.object.members[i].value);
    memmove(&o->as.object.members[i], &o->as.object.members[i + 1],
            (o->as.object.len - i - 1) * sizeof(SomJsonMember));
    o->as.object.len--;
    return;
  }
}

static void put(J *o, const char *k, J *v) { som_json_object_put(o, k, v); }
static void put_str(J *o, const char *k, const char *s) {
  som_json_object_put(o, k, jstr(s));
}
static void push(J *a, J *v) { som_json_array_push(a, v); }

/* The array at `key` of the object `map`, created when missing. */
static J *list_at(J *map, const char *key) {
  J *l = (J *)som_json_get(map, key);
  if (l == NULL) {
    l = som_json_new_array();
    put(map, key, l);
  }
  return l;
}

/* Whether the array `a` holds the string `s`. */
static int jarr_has(const J *a, const char *s) {
  for (size_t i = 0; i < som_json_array_len(a); i++) {
    const char *x = som_json_as_str(som_json_array_at(a, i));
    if (x != NULL && strcmp(x, s) == 0)
      return 1;
  }
  return 0;
}

/* `'${i['todo']}'`: the todo of an item as Dart interpolates it. */
static const char *itodo(const J *i) {
  const char *s = jgets(i, "todo");
  return s != NULL ? s : "null";
}

static const char *pair_get(const SpecDepUpdatePair *p, size_t n,
                            const char *key) {
  const char *out = NULL;
  for (size_t i = 0; key != NULL && i < n; i++) {
    if (p[i].key != NULL && strcmp(p[i].key, key) == 0)
      out = p[i].value;
  }
  return out;
}

/* The phase number in `phase4`, `beforePhase4`; `beforeRelease` is 9; -1 for
 * none. */
static int phase_number(const char *v) {
  if (v == NULL)
    return -1;
  if (strcmp(v, "beforeRelease") == 0)
    return 9;
  for (const char *p = v; *p != '\0'; p++) {
    if (*p >= '1' && *p <= '9')
      return *p - '0';
  }
  return -1;
}

static int is_date(const char *s) {
  if (s == NULL || strlen(s) != 10)
    return 0;
  for (int i = 0; i < 10; i++) {
    int dash = i == 4 || i == 7;
    if (dash ? s[i] != '-' : (s[i] < '0' || s[i] > '9'))
      return 0;
  }
  return 1;
}

/* ---- the update ---------------------------------------------------------- */

typedef struct {
  const SpecRelease *r;
  const SpecDepUpdateOptions *o;
  const J *applied; /* entry id → created items; NULL for none */
  const SpecDepTodo **todos;
  size_t todos_len;
  char *stem, *label, *prm_file, *owner_file;
  J *create, *update, *place, *messages, *writes;
  SomMap states;    /* the state each entry was derived to */
  J *generated;     /* entry id → its items after the back-sync */
  J *place_in;      /* entry id → the todos it gains */
  J *place_out;     /* entry id → the todos it gives up */
  J *groups_listed; /* group ref → the first entry listing it */
} Update;

static const SpecDepTodo *by_ref(const Update *u, const char *ref) {
  for (size_t i = 0; ref != NULL && i < u->todos_len; i++) {
    if (strcmp(u->todos[i]->ref, ref) == 0)
      return u->todos[i];
  }
  return NULL;
}

static int live(const SpecDepTodo *t) { return t != NULL && !t->deleted; }

static char *source_of(const Update *u, const SpecDependencyChange *d) {
  return rcy_fmt("tomspecs:%s#%s", u->o->prm_source, d->id);
}

static const SpecProvider *provider_of(const Update *u,
                                       const SpecDependencyChange *d) {
  for (size_t i = 0; i < u->r->providers_len; i++) {
    if (rcy_eq(u->r->providers[i].id, d->provider))
      return &u->r->providers[i];
  }
  return NULL;
}

static char *ref_in(const char *quest, const char *id) {
  return strchr(id, '/') != NULL ? som_strdup(id) : rcy_fmt("%s/%s", quest, id);
}

static int is_group(const SpecDepTodo *t, const char *item_status) {
  const char *s = t != NULL && t->status != NULL ? t->status : item_status;
  return rcy_eq(s, "group");
}

/* The process `flow` (`<process>@<owner>`) of `t`: the last that matches. */
static const SpecDepTodoProcess *process_of(const SpecDepTodo *t,
                                            const char *flow) {
  const char *at = strchr(flow, '@');
  size_t n = at == NULL ? strlen(flow) : (size_t)(at - flow);
  const char *owner = at == NULL ? NULL : at + 1;
  char *quest = spec_dep_todo_quest(t);
  const SpecDepTodoProcess *found = NULL;
  for (size_t i = 0; i < t->processes_len; i++) {
    const SpecDepTodoProcess *p = &t->processes[i];
    if (p->process == NULL || strlen(p->process) != n ||
        strncmp(p->process, flow, n) != 0)
      continue;
    const char *own = p->owner != NULL ? p->owner : quest;
    if (owner == NULL || strcmp(own, owner) == 0)
      found = p;
  }
  free(quest);
  return found;
}

static const SpecDepTodoProcess *tracking_of(const Update *u,
                                             const SpecDepTodo *t) {
  char *flow = rcy_fmt("%s@%s", SPEC_DEP_TRACKING_FLOW, u->o->owner_quest);
  const SpecDepTodoProcess *p = process_of(t, flow);
  free(flow);
  return p;
}

/* `{process: tracking, owner: <owner quest>, status?}`. */
static J *tracking_process(const Update *u, const char *status) {
  J *p = som_json_new_object();
  put_str(p, "process", SPEC_DEP_TRACKING_FLOW);
  put_str(p, "owner", u->o->owner_quest);
  if (status != NULL)
    put_str(p, "status", status);
  return p;
}

static const char *entry_of_own_source(const Update *u, const char *source) {
  for (size_t k = 0; k < u->r->dependency_changes_len; k++) {
    const SpecDependencyChange *d = &u->r->dependency_changes[k];
    char *s = source_of(u, d);
    int same = strcmp(s, source) == 0;
    free(s);
    if (same)
      return d->id;
  }
  return NULL;
}

/* A lookup in `{...anchors, ...attributed}`. */
static const char *anchor_of(const SomMap *anchors, const SomMap *attributed,
                             const char *ref) {
  const char *v = som_map_get(attributed, ref);
  return v != NULL ? v : som_map_get(anchors, ref);
}

/* The entry todo `t` serves (Dart's `_attribute`), borrowed; NULL when it
 * cannot be attributed. */
static const char *attribute(const Update *u, const SpecDepTodo *t,
                             const SomMap *anchors, const SomMap *attributed) {
  if (t->source != NULL && rcy_starts(t->source, "tomspecs:"))
    return entry_of_own_source(u, t->source);
  char *quest = spec_dep_todo_quest(t);
  if (t->filed_by_todo != NULL) {
    char *ref = ref_in(quest, t->filed_by_todo);
    const char *by = anchor_of(anchors, attributed, ref);
    free(ref);
    if (by != NULL) {
      free(quest);
      return by;
    }
  }
  const char *linked[2] = {NULL, NULL};
  size_t n = 0;
  const SomStrList *lists[] = {&t->blocked_by, &t->dependencies};
  for (size_t l = 0; l < 2; l++) {
    for (size_t i = 0; i < lists[l]->len; i++) {
      char *ref = ref_in(quest, lists[l]->items[i]);
      const char *e = anchor_of(anchors, attributed, ref);
      free(ref);
      if (e == NULL)
        continue;
      int seen = 0;
      for (size_t k = 0; k < n && k < 2; k++)
        seen |= strcmp(linked[k], e) == 0;
      if (seen)
        continue;
      if (n < 2)
        linked[n] = e;
      n++;
    }
  }
  free(quest);
  return n == 1 ? linked[0] : NULL;
}

/* Attributes every todo the entries hold or their groups comprise to its own
 * entry (Dart's `_place`). */
static void place_todos(Update *u) {
  SomMap anchors, listed_in, attributed;
  som_map_init(&anchors);
  som_map_init(&listed_in);
  som_map_init(&attributed);
  SomStrList candidates;
  som_strlist_init(&candidates);
  for (size_t k = 0; k < u->r->dependency_changes_len; k++) {
    const SpecDependencyChange *d = &u->r->dependency_changes[k];
    for (size_t g = 0; g < d->generated_len; g++) {
      const char *ref = d->generated[g].todo;
      if (ref == NULL)
        continue;
      if (som_map_get(&listed_in, ref) == NULL)
        som_map_set(&listed_in, ref, d->id);
      const SpecDepTodo *t = by_ref(u, ref);
      if (!live(t))
        continue;
      if (is_group(t, d->generated[g].status)) {
        if (som_json_get(u->groups_listed, ref) == NULL)
          put_str(u->groups_listed, ref, d->id);
        char *quest = spec_dep_todo_quest(t);
        for (size_t m = 0; m < t->members.len; m++) {
          char *r = ref_in(quest, t->members.items[m]);
          rcy_add(&candidates, r);
          free(r);
        }
        free(quest);
      } else {
        char *source = source_of(u, d);
        if (rcy_eq(t->source, source))
          som_map_set(&anchors, ref, d->id);
        else
          rcy_add(&candidates, ref);
        free(source);
      }
    }
  }
  for (int changed = 1; changed;) {
    changed = 0;
    for (size_t i = 0; i < candidates.len; i++) {
      const char *ref = candidates.items[i];
      if (som_map_get(&attributed, ref) != NULL ||
          som_map_get(&anchors, ref) != NULL)
        continue;
      const SpecDepTodo *t = by_ref(u, ref);
      if (!live(t) || is_group(t, NULL))
        continue;
      const char *entry = attribute(u, t, &anchors, &attributed);
      if (entry == NULL)
        continue;
      char *copy = som_strdup(entry);
      som_map_set(&attributed, ref, copy);
      free(copy);
      changed = 1;
    }
  }
  for (size_t i = 0; i < candidates.len; i++) {
    const char *ref = candidates.items[i];
    const char *entry = som_map_get(&attributed, ref);
    const char *listed = som_map_get(&listed_in, ref);
    if (entry == NULL || rcy_eq(listed, entry))
      continue;
    if (listed != NULL) {
      J *out = list_at(u->place_out, listed);
      if (!jarr_has(out, ref))
        push(out, jstr(ref));
    }
    push(list_at(u->place_in, entry), jstr(ref));
  }
  som_strlist_free(&candidates);
  som_map_free(&anchors);
  som_map_free(&listed_in);
  som_map_free(&attributed);
}

/* The tracking flow of every group the entries list (Dart's
 * `_groupTracking`). */
static void group_tracking(Update *u) {
  for (size_t gi = 0; gi < u->groups_listed->as.object.len; gi++) {
    const char *ref = u->groups_listed->as.object.members[gi].key;
    const char *listing =
        som_json_as_str(u->groups_listed->as.object.members[gi].value);
    const SpecDepTodo *g = by_ref(u, ref);
    if (g == NULL)
      continue;
    char *quest = spec_dep_todo_quest(g);
    SomStrList members;
    som_strlist_init(&members);
    for (size_t m = 0; m < g->members.len; m++)
      som_strlist_push(&members, ref_in(quest, g->members.items[m]));
    SomStrList entries;
    som_strlist_init(&entries);
    for (size_t e = 0; e < u->generated->as.object.len; e++) {
      const J *items = u->generated->as.object.members[e].value;
      int any = 0;
      for (size_t i = 0; i < som_json_array_len(items) && !any; i++) {
        const char *t = itodo(som_json_array_at(items, i));
        any = strcmp(t, ref) != 0 && som_strlist_contains(&members, t);
      }
      if (any)
        som_strlist_push_copy(&entries, u->generated->as.object.members[e].key);
    }
    if (entries.len == 0)
      som_strlist_push_copy(&entries, listing);
    const char **statuses = calloc(entries.len + 1, sizeof(char *));
    size_t n = 0;
    for (size_t e = 0; e < entries.len; e++) {
      const char *s = spec_dep_tracking_status_of_state(
          som_map_get(&u->states, entries.items[e]));
      if (s != NULL)
        statuses[n++] = s;
    }
    const char *status = spec_dep_group_tracking_status(statuses, n);
    free(statuses);
    som_strlist_free(&entries);
    som_strlist_free(&members);
    const SpecDepTodoProcess *p = status == NULL ? NULL : tracking_of(u, g);
    if (status != NULL && !(p != NULL && rcy_eq(p->status, status))) {
      J *up = som_json_new_object();
      put_str(up, "entry", listing);
      put_str(up, "todo", ref);
      put_str(up, "quest", quest);
      char *file = rcy_fmt("todos.%s.todo.yaml", quest);
      put_str(up, "file", file);
      free(file);
      J *fields = som_json_new_object();
      J *ps = som_json_new_array();
      push(ps, tracking_process(u, status));
      put(fields, "processes", ps);
      put(up, "fields", fields);
      push(u->update, up);
    }
    free(quest);
  }
}

static J *item_of_generated(const SpecGeneratedTodo *g) {
  J *i = som_json_new_object();
  if (g->todo != NULL)
    put_str(i, "todo", g->todo);
  if (g->flow != NULL)
    put_str(i, "flow", g->flow);
  if (g->flow_status != NULL)
    put_str(i, "flowStatus", g->flow_status);
  if (g->status != NULL)
    put_str(i, "status", g->status);
  return i;
}

static int items_have(const J *items, const J *todo) {
  for (size_t i = 0; i < som_json_array_len(items); i++) {
    if (jsame(som_json_get(som_json_array_at(items, i), "todo"), todo))
      return 1;
  }
  return 0;
}

/* The items whose todos do the work: every item but a group's for a change
 * entry, else the first that is no group. Borrowed into `work`; answers the
 * count. */
static size_t work_items(const SpecDependencyChange *d, const J *items,
                         const J **work) {
  size_t n = 0;
  for (size_t i = 0; i < som_json_array_len(items); i++) {
    const J *x = som_json_array_at(items, i);
    if (!rcy_eq(jgets(x, "status"), "group"))
      work[n++] = x;
  }
  if (rcy_eq(d->form, "change") || n == 0)
    return n;
  return 1;
}

/* The latest `due` of the live work todos, or NULL. Borrowed. */
static const char *planned_availability(const Update *u, const J **work,
                                        size_t n) {
  const char *latest = NULL;
  for (size_t i = 0; i < n; i++) {
    const SpecDepTodo *t = by_ref(u, itodo(work[i]));
    const char *due = live(t) ? t->due : NULL;
    if (!is_date(due))
      continue;
    if (latest == NULL || strcmp(due, latest) > 0)
      latest = due;
  }
  return latest;
}

/* The entry's state (Dart's `_state`). Borrowed (static or the release's). */
static const char *derive_state(const Update *u, const SpecDependencyChange *d,
                                const J *items, const J **work, size_t n,
                                const char *provider_status) {
  if (rcy_eq(d->status, "cancelled"))
    return "withdrawn";
  if (som_json_array_len(items) == 0)
    return "to-file";
  const SpecDepTodo **todos = calloc(n + 1, sizeof(SpecDepTodo *));
  size_t tn = 0;
  for (size_t i = 0; i < n; i++) {
    const SpecDepTodo *t = by_ref(u, itodo(work[i]));
    if (live(t))
      todos[tn++] = t;
  }
  if (tn == 0) {
    free(todos);
    return d->state != NULL ? d->state : "filed";
  }
  SomStrList flows;
  som_strlist_init(&flows);
  for (size_t i = 0; i < n; i++) {
    const J *fs = som_json_get(work[i], "flowStatus");
    if (jnull(fs))
      continue;
    const char *s = som_json_as_str(fs);
    som_strlist_push_copy(&flows, s != NULL ? s : "");
  }
  const char *out = NULL;
  int refused = 0;
  for (size_t i = 0; i < tn; i++)
    refused |= rcy_eq(todos[i]->status, "failed") ||
               rcy_eq(todos[i]->status, "cancelled");
  for (size_t i = 0; i < flows.len; i++)
    refused |= in_list(flows.items[i], SPEC_DEP_REFUSED_FLOW_STATUSES,
                       SPEC_DEP_REFUSED_FLOW_STATUSES_COUNT);
  int candidate = rcy_eq(d->form, "candidate");
  int all_completed = 1, in_progress = 0;
  for (size_t i = 0; i < tn; i++) {
    all_completed &= rcy_eq(todos[i]->status, "completed");
    in_progress |= rcy_eq(todos[i]->status, "in-progress") ||
                   rcy_eq(todos[i]->status, "completed");
  }
  int worked = rcy_eq(d->form, "change") || rcy_eq(d->form, "fork");
  if (refused)
    out = "refused";
  else if (candidate ? rcy_eq(provider_status, "released") : all_completed)
    out = "available";
  else if (candidate ? rcy_eq(provider_status, "inWork")
                     : worked && in_progress)
    out = "in-work";
  else if (candidate ? provider_status != NULL
                     : som_strlist_contains(&flows, "agreed"))
    out = "agreed";
  else if (som_strlist_contains(&flows, "accepted"))
    out = "accepted";
  else
    out = "filed";
  som_strlist_free(&flows);
  free(todos);
  return out;
}

/* Sets `key` of `spec` to `value` (owned; NULL removes it) and records the
 * write when the value changed. */
static void set_field(Update *u, const SpecDependencyChange *d, J *spec,
                      const char *key, J *value) {
  const J *old = som_json_get(spec, key);
  if (jsame(old, value)) {
    som_json_free(value);
    return;
  }
  J *w = som_json_new_object();
  put_str(w, "entry", d->id);
  char *field = rcy_fmt("spec.%s", key);
  put_str(w, "field", field);
  free(field);
  put(w, "old", old != NULL ? som_json_clone(old) : som_json_new_null());
  put(w, "new", value != NULL ? som_json_clone(value) : som_json_new_null());
  push(u->writes, w);
  if (value == NULL)
    jremove(spec, key);
  else
    put(spec, key, value);
}

/* Whether `source` names entry `d`'s id in another release's `PRM` of the
 * same product folder: the entry moved to this `PRM`. */
static int moved_here(const Update *u, const char *source,
                      const SpecDependencyChange *d) {
  (void)d;
  if (source == NULL || !rcy_starts(source, "tomspecs:"))
    return 0;
  const char *hash = strrchr(source, '#');
  if (hash == NULL)
    return 0;
  const char *start = source + strlen("tomspecs:");
  if (hash < start)
    return 0;
  char *file = som_strdup_n(start, (size_t)(hash - start));
  const char *sep = "/releases/";
  const char *here = strstr(u->o->prm_source, sep);
  const char *there = strstr(file, sep);
  int out =
      here != NULL && there != NULL &&
      strstr(here + strlen(sep), sep) == NULL &&
      strstr(there + strlen(sep), sep) == NULL &&
      here - u->o->prm_source == there - file &&
      strncmp(u->o->prm_source, file, (size_t)(here - u->o->prm_source)) == 0 &&
      strcmp(file, u->o->prm_source) != 0;
  free(file);
  return out;
}

/* The owner's tracking flow follows the entry's state on every live todo it
 * filed but a group (Dart's `_trackingUpdates`). */
static void tracking_updates(Update *u, const SpecDependencyChange *d,
                             const J *items, const char *state,
                             const SpecProvider *provider) {
  int told = 0;
  const J *in = som_json_get(u->place_in, d->id);
  for (size_t k = 0; k < som_json_array_len(items); k++) {
    const char *ref = itodo(som_json_array_at(items, k));
    const SpecDepTodo *t = by_ref(u, ref);
    if (!live(t) || is_group(t, NULL))
      continue;
    J *fields = som_json_new_object();
    const SpecDepTodoProcess *tracking = tracking_of(u, t);
    const char *status = spec_dep_tracking_status_of_state(state);
    if (status != NULL &&
        !(tracking != NULL && rcy_eq(tracking->status, status))) {
      J *ps = som_json_new_array();
      push(ps, tracking_process(u, status));
      put(fields, "processes", ps);
    }
    char *source = source_of(u, d);
    if (!rcy_eq(t->source, source) &&
        (moved_here(u, t->source, d) ||
         (t->source == NULL && jarr_has(in, ref))))
      put_str(fields, "source", source);
    free(source);
    if (fields->as.object.len == 0) {
      som_json_free(fields);
      continue;
    }
    char *quest = spec_dep_todo_quest(t);
    J *up = som_json_new_object();
    put_str(up, "entry", d->id);
    put_str(up, "todo", ref);
    put_str(up, "quest", quest);
    char *file = rcy_fmt("todos.%s.todo.yaml", quest);
    put_str(up, "file", file);
    free(file);
    free(quest);
    put(up, "fields", fields);
    push(u->update, up);
    if (strcmp(state, "withdrawn") == 0 && !told && provider != NULL &&
        provider->quest != NULL) {
      told = 1;
      J *m = som_json_new_object();
      put_str(m, "entry", d->id);
      put_str(m, "to", "questMaster");
      put_str(m, "quest", provider->quest);
      const char *what = d->title != NULL            ? d->title
                         : d->interface_path != NULL ? d->interface_path
                                                     : "null";
      char *text = rcy_fmt(
          "%s withdrew its dependency change %s (%s); the todos filed for it "
          "are no longer needed by %s.",
          u->label, d->id, what, u->label);
      put_str(m, "text", text);
      free(text);
      push(u->messages, m);
    }
  }
}

/* The entries with the planning state brought in, in their order (Dart's
 * `backSync`). Owned array. */
static J *back_sync(Update *u) {
  place_todos(u);
  J *out = som_json_new_array();
  for (size_t k = 0; k < u->r->dependency_changes_len; k++) {
    const SpecDependencyChange *d = &u->r->dependency_changes[k];
    J *entry = d->entry != NULL && d->entry->type == SOM_JSON_OBJECT
                   ? som_json_clone(d->entry)
                   : som_json_new_object();
    J *spec = (J *)som_json_get(entry, "spec");
    if (spec == NULL || spec->type != SOM_JSON_OBJECT) {
      spec = som_json_new_object();
      put(entry, "spec", spec);
    }

    const J *gone = som_json_get(u->place_out, d->id);
    J *items = som_json_new_array();
    for (size_t g = 0; g < d->generated_len; g++) {
      if (d->generated[g].todo != NULL && jarr_has(gone, d->generated[g].todo))
        continue;
      push(items, item_of_generated(&d->generated[g]));
    }
    const J *applied = som_json_get(u->applied, d->id);
    for (size_t a = 0; a < som_json_array_len(applied); a++) {
      const J *x = som_json_array_at(applied, a);
      if (items_have(items, som_json_get(x, "todo")))
        continue;
      push(items, som_json_clone(x));
    }
    const J *in = som_json_get(u->place_in, d->id);
    for (size_t a = 0; a < som_json_array_len(in); a++) {
      const J *ref = som_json_array_at(in, a);
      if (items_have(items, ref))
        continue;
      J *i = som_json_new_object();
      put(i, "todo", som_json_clone(ref));
      push(items, i);
    }
    /* Each item as its todo holds it now; a deleted todo keeps its item. */
    for (size_t n = 0; n < items->as.array.len; n++) {
      J *i = items->as.array.items[n];
      const SpecDepTodo *t = by_ref(u, itodo(i));
      if (!live(t))
        continue;
      if (t->status != NULL)
        put_str(i, "status", t->status);
      const char *flow = jgets(i, "flow");
      const SpecDepTodoProcess *p = flow == NULL ? NULL : process_of(t, flow);
      if (p != NULL && p->status != NULL)
        put_str(i, "flowStatus", p->status);
    }
    /* The schema's key order: todo, flow, flowStatus, status. */
    for (size_t n = 0; n < items->as.array.len; n++) {
      J *i = items->as.array.items[n];
      J *o = som_json_new_object();
      static const char *const keys[] = {"todo", "flow", "flowStatus",
                                         "status"};
      for (size_t x = 0; x < 4; x++) {
        const J *v = som_json_get(i, keys[x]);
        if (!jnull(v))
          put(o, keys[x], som_json_clone(v));
      }
      som_json_free(i);
      items->as.array.items[n] = o;
    }
    put(u->generated, d->id, items);

    const SpecProvider *provider = provider_of(u, d);
    const J **work = calloc(items->as.array.len + 1, sizeof(J *));
    size_t wn = work_items(d, items, work);
    const char *due = planned_availability(u, work, wn);
    char *provider_release = NULL;
    const char *provider_status = NULL;
    const SpecDepTodo *candidate_todo = !rcy_eq(d->form, "candidate") || wn == 0
                                            ? NULL
                                            : by_ref(u, itodo(work[0]));
    if (live(candidate_todo)) {
      const char *ci = candidate_todo->change_item;
      const char *hash = ci == NULL ? NULL : strchr(ci, '#');
      if (hash != NULL && hash > ci) {
        provider_release = som_strdup_n(ci, (size_t)(hash - ci));
        provider_status =
            pair_get(u->o->provider_releases, u->o->provider_releases_len,
                     provider_release);
        if (provider_status == NULL &&
            rcy_eq(provider_release, d->provider_release))
          provider_status = d->provider_release_status;
      }
    }
    const char *state = derive_state(u, d, items, work, wn, provider_status);
    free(work);
    som_map_set(&u->states, d->id, state);

    set_field(u, d, spec, "generated",
              items->as.array.len == 0 ? NULL : som_json_clone(items));
    set_field(u, d, spec, "state", jstr(state));
    const char *planned = due != NULL ? due : d->planned_availability;
    set_field(u, d, spec, "plannedAvailability",
              planned != NULL ? jstr(planned) : NULL);
    /* A deleted candidate keeps what was recorded. */
    if (live(candidate_todo)) {
      set_field(u, d, spec, "providerRelease",
                provider_release != NULL ? jstr(provider_release) : NULL);
      set_field(u, d, spec, "providerReleaseStatus",
                provider_status != NULL ? jstr(provider_status) : NULL);
    }
    free(provider_release);
    push(out, entry);

    tracking_updates(u, d, items, som_map_get(&u->states, d->id), provider);
  }
  group_tracking(u);
  return out;
}

/* ---- filing -------------------------------------------------------------- */

static const char *name_of(const SpecProvider *p) {
  if (p != NULL && p->name != NULL)
    return p->name;
  if (p != NULL && p->id != NULL)
    return p->id;
  return "the provider";
}

static const char *title_of(const SpecDependencyChange *d) {
  return d->title != NULL ? d->title : d->id;
}

static int needed_by_other_release(const SpecDependencyChange *d,
                                   const char *version) {
  const char *named = d->needed_by_release;
  if (named == NULL)
    return 0;
  const char *at = strchr(named, '@');
  const char *v = at == NULL ? named : at + 1;
  return v[0] != '\0' && !rcy_eq(v, version);
}

/* The date `phase` of this release's phase plan: NULL for an entry a later
 * release needs, whose phases are that release's. Borrowed. */
static const char *due_of(const Update *u, const SpecDependencyChange *d,
                          const char *phase) {
  if (needed_by_other_release(d, u->r->release.version))
    return NULL;
  int n = phase_number(phase);
  if (n < 0)
    return NULL;
  char key[16];
  snprintf(key, sizeof key, "phase%d", n);
  return pair_get(u->o->phase_dates, u->o->phase_dates_len, key);
}

static J *on_event(void) {
  J *a = som_json_new_array();
  for (size_t i = 0; i < SPEC_DEP_UPDATE_ON_EVENT_COUNT; i++) {
    J *e = som_json_new_object();
    put_str(e, "when", SPEC_DEP_UPDATE_ON_EVENT[i].when);
    put_str(e, "action", SPEC_DEP_UPDATE_ON_EVENT[i].action);
    push(a, e);
  }
  return a;
}

/* `{process, owner?}`. */
static J *flow_of(const char *process, const char *owner) {
  J *f = som_json_new_object();
  put_str(f, "process", process);
  if (owner != NULL)
    put_str(f, "owner", owner);
  return f;
}

typedef struct {
  J *flows; /* owned array or NULL */
  int body, user_action, optional, primary;
  const char *due, *group, *category;
  J *remind, *reminders; /* owned or NULL */
} TodoArgs;

/* A todo to create (Dart's `_todo`); consumes the owned parts of `a`. */
static J *new_todo(const Update *u, const SpecDependencyChange *d,
                   const char *role, const char *title, TodoArgs a) {
  const char *b = a.body ? pair_get(u->o->interface_bodies,
                                    u->o->interface_bodies_len, d->id)
                         : NULL;
  J *t = som_json_new_object();
  char *key = rcy_fmt("%s/%s", d->id, role);
  put_str(t, "key", key);
  free(key);
  put_str(t, "entry", d->id);
  put_str(t, "role", role);
  put_str(t, "quest", u->o->owner_quest);
  put_str(t, "file", u->owner_file);
  put_str(t, "stem", u->stem);
  put_str(t, "title", title);
  const char *description = jgets(d->entry, "description");
  if (description != NULL)
    put_str(t, "description", description);
  if (b != NULL) {
    put_str(t, "body", b);
    put_str(t, "body_type", SPEC_DEP_FRAGMENT_MEDIA_TYPE);
  }
  char *source = source_of(u, d);
  put_str(t, "source", source);
  free(source);
  if (a.category != NULL)
    put_str(t, "category", a.category);
  if (a.user_action)
    put(t, "user_action", som_json_new_bool(1));
  if (a.due != NULL)
    put_str(t, "due", a.due);
  if (a.remind != NULL)
    put(t, "remind", a.remind);
  if (a.reminders != NULL)
    put(t, "reminders", a.reminders);
  if (a.group != NULL)
    put_str(t, "group", a.group);
  if (a.optional)
    put(t, "optional", som_json_new_bool(1));
  if (a.primary)
    put(t, "primary", som_json_new_bool(1));
  J *ps = som_json_new_array();
  push(ps, tracking_process(u, NULL));
  for (size_t i = 0; i < som_json_array_len(a.flows); i++)
    push(ps, som_json_clone(som_json_array_at(a.flows, i)));
  som_json_free(a.flows);
  put(t, "processes", ps);
  put(t, "on_event", on_event());
  return t;
}

static J *one(J *v) {
  J *a = som_json_new_array();
  push(a, v);
  return a;
}

static J *rule(const char *r) {
  J *o = som_json_new_object();
  put_str(o, "rule", r);
  return o;
}

static void file_candidate(Update *u, const SpecDependencyChange *d,
                           const SpecProvider *p) {
  const char *quest = p != NULL ? p->quest : NULL;
  const char *flow = p != NULL && p->flow != NULL ? p->flow : "candidate";
  TodoArgs a = {0};
  a.body = 1;
  a.category = "A";
  a.due = due_of(u, d, d->by_contract);
  a.primary = 1;
  a.flows = one(flow_of(flow, quest));
  J *todo = new_todo(u, d, "candidate", title_of(d), a);
  J *pl = som_json_new_object();
  put_str(pl, "entry", d->id);
  put_str(pl, "kind", "candidatesGroup");
  put_str(pl, "target", jgets(todo, "key"));
  put_str(pl, "quest", quest);
  char *file = quest == NULL ? NULL : rcy_fmt("todos.%s.todo.yaml", quest);
  put_str(pl, "file", file);
  free(file);
  put_str(pl, "provider", d->provider);
  char *detail = rcy_fmt("a reference todo to the candidate in the candidates "
                         "group of %s, through its candidates write path",
                         name_of(p));
  put_str(pl, "detail", detail);
  free(detail);
  push(u->create, todo);
  push(u->place, pl);
}

typedef struct {
  const SpecSyncPoint *s;
  int phase;
} Point;

static int point_cmp(const void *a, const void *b, void *ctx) {
  (void)ctx;
  const Point *x = a, *y = b;
  return x->phase < y->phase ? -1 : x->phase > y->phase ? 1 : 0;
}

static void file_change(Update *u, const SpecDependencyChange *d,
                        const SpecProvider *p, SomMap *groups) {
  const char *key = d->provider != NULL ? d->provider : "";
  const char *found = som_map_get(groups, key);
  char *group = found != NULL ? som_strdup(found) : NULL;
  if (group == NULL) {
    group = rcy_fmt("group/%s", key);
    som_map_set(groups, key, group);
    /* By position, then in written order (a stable sort). */
    Point *points = calloc(u->r->sync_points_len + 1, sizeof(Point));
    size_t n = 0;
    for (size_t i = 0; i < u->r->sync_points_len; i++) {
      const SpecSyncPoint *s = &u->r->sync_points[i];
      if (!rcy_eq(s->partner_product, d->provider))
        continue;
      int ph = phase_number(s->position);
      points[n].s = s;
      points[n].phase = ph < 0 ? 9 : ph;
      n++;
    }
    rcy_sort(points, n, sizeof(Point), point_cmp, NULL);
    J *g = som_json_new_object();
    put_str(g, "key", group);
    put_str(g, "entry", d->id);
    put_str(g, "role", "group");
    put_str(g, "quest", u->o->owner_quest);
    put_str(g, "file", u->owner_file);
    put_str(g, "stem", u->stem);
    char *title =
        rcy_fmt("Dependency changes of %s at %s", u->label, name_of(p));
    put_str(g, "title", title);
    free(title);
    put_str(g, "status", "group");
    char *source = source_of(u, d);
    put_str(g, "source", source);
    free(source);
    put(g, "members", som_json_new_array());
    J *phases = som_json_new_array();
    for (size_t i = 0; i < n; i++) {
      J *ph = som_json_new_object();
      put_str(ph, "moment", points[i].s->id);
      put_str(ph, "position", points[i].s->position);
      put(ph, "members", som_json_new_array());
      push(phases, ph);
    }
    free(points);
    put(g, "phases", phases);
    put(g, "processes", one(tracking_process(u, NULL)));
    put(g, "on_event", on_event());
    push(u->create, g);
    const char *quest = p != NULL ? p->quest : NULL;
    J *pl = som_json_new_object();
    put_str(pl, "entry", d->id);
    put_str(pl, "kind", "questMaster");
    put_str(pl, "target", group);
    put_str(pl, "quest", quest);
    char *file = quest == NULL ? NULL : rcy_fmt("todos.%s.todo.yaml", quest);
    put_str(pl, "file", file);
    free(file);
    put_str(pl, "provider", d->provider);
    char *detail = rcy_fmt(
        "a reference todo to the group in the quest of %s, delivered as a "
        "request to its quest master, who places it in its own lane",
        name_of(p));
    put_str(pl, "detail", detail);
    free(detail);
    push(u->place, pl);
  }
  TodoArgs a = {0};
  a.body = 1;
  a.group = group;
  a.due = due_of(u, d, d->by_implementation);
  a.primary = 1;
  a.flows = som_json_new_array();
  if (p != NULL && p->flow != NULL)
    push(a.flows, flow_of(p->flow, p->quest));
  J *member = new_todo(u, d, "change", title_of(d), a);
  push(u->create, member);
  const char *member_key = jgets(member, "key");
  for (size_t i = 0; i < u->create->as.array.len; i++) {
    J *c = u->create->as.array.items[i];
    if (!rcy_eq(jgets(c, "key"), group))
      continue;
    push((J *)som_json_get(c, "members"), jstr(member_key));
    J *phases = (J *)som_json_get(c, "phases");
    size_t pn = som_json_array_len(phases);
    if (pn == 0)
      continue;
    int contract = phase_number(d->by_contract);
    if (contract < 0)
      contract = 4;
    J *at = phases->as.array.items[pn - 1];
    for (size_t k = 0; k < pn; k++) {
      int ph = phase_number(jgets(phases->as.array.items[k], "position"));
      if ((ph < 0 ? 9 : ph) >= contract) {
        at = phases->as.array.items[k];
        break;
      }
    }
    push((J *)som_json_get(at, "members"), jstr(member_key));
  }
  free(group);
}

static void file_fork(Update *u, const SpecDependencyChange *d) {
  const char *title = title_of(d);
  const char *due = due_of(u, d, d->by_implementation);
  TodoArgs a = {0};
  a.body = 1;
  a.primary = 1;
  a.due = due;
  push(u->create, new_todo(u, d, "change", title, a));
  TodoArgs pr = {0};
  pr.user_action = 1;
  pr.flows = one(flow_of("pull-request", u->o->owner_quest));
  char *t = rcy_fmt("File the pull request upstream: %s", title);
  push(u->create, new_todo(u, d, "pullRequest", t, pr));
  free(t);
  TodoArgs re = {0};
  re.due = due;
  if (due != NULL) {
    J *r = som_json_new_object();
    put_str(r, "before", "P7D");
    put_str(r, "time", "09:00");
    re.reminders = one(r);
  } else {
    re.remind = rule("weekly");
  }
  t = rcy_fmt("Re-check what upstream did: %s", title);
  push(u->create, new_todo(u, d, "recheck", t, re));
  free(t);
}

static void file_negotiation(Update *u, const SpecDependencyChange *d,
                             const SpecProvider *p) {
  TodoArgs a = {0};
  a.body = 1;
  a.user_action = 1;
  a.primary = 1;
  a.due = due_of(u, d, d->by_contract);
  a.flows = one(flow_of("negotiation", u->o->owner_quest));
  char *t = rcy_fmt("Negotiate with %s: %s", name_of(p), title_of(d));
  push(u->create, new_todo(u, d, "negotiation", t, a));
  free(t);
}

static void file_product(Update *u, const SpecDependencyChange *d,
                         const SpecProvider *p) {
  TodoArgs w = {0};
  w.primary = 1;
  w.remind = rule("monthly");
  char *t = rcy_fmt("Watch the releases of %s: %s", name_of(p), title_of(d));
  push(u->create, new_todo(u, d, "watch", t, w));
  free(t);
  TodoArgs r = {0};
  r.body = 1;
  r.user_action = 1;
  r.optional = 1;
  t = rcy_fmt("Ask %s: %s", name_of(p), title_of(d));
  push(u->create, new_todo(u, d, "request", t, r));
  free(t);
}

/* The plan's `create` and `place` for every entry nothing was filed for. */
static void file_todos(Update *u) {
  SomMap groups; /* provider → group key or ref */
  som_map_init(&groups);
  for (size_t k = 0; k < u->r->dependency_changes_len; k++) {
    const SpecDependencyChange *d = &u->r->dependency_changes[k];
    const J *items = som_json_get(u->generated, d->id);
    if (rcy_eq(d->status, "cancelled") || !rcy_eq(d->form, "change") ||
        som_json_array_len(items) == 0)
      continue;
    for (size_t i = 0; i < som_json_array_len(items); i++) {
      const J *x = som_json_array_at(items, i);
      const SpecDepTodo *t = by_ref(u, itodo(x));
      const char *key = d->provider != NULL ? d->provider : "";
      if (rcy_eq(jgets(x, "status"), "group") && live(t) &&
          som_map_get(&groups, key) == NULL)
        som_map_set(&groups, key, itodo(x));
    }
  }
  for (size_t k = 0; k < u->r->dependency_changes_len; k++) {
    const SpecDependencyChange *d = &u->r->dependency_changes[k];
    if (rcy_eq(d->status, "cancelled"))
      continue;
    if (som_json_array_len(som_json_get(u->generated, d->id)) > 0)
      continue;
    const SpecProvider *p = provider_of(u, d);
    if (rcy_eq(d->form, "candidate"))
      file_candidate(u, d, p);
    else if (rcy_eq(d->form, "change"))
      file_change(u, d, p, &groups);
    else if (rcy_eq(d->form, "fork"))
      file_fork(u, d);
    else if (rcy_eq(d->form, "negotiation"))
      file_negotiation(u, d, p);
    else if (rcy_eq(d->form, "product"))
      file_product(u, d, p);
  }
  som_map_free(&groups);
}

/* ---- the check, the proposals, the derived ------------------------------- */

/* The release with `entries` written into a copy of its `PRM` (heap, with
 * its own set), or NULL when it does not read. */
static SpecRelease *reread(const Update *u, const J *entries) {
  const SpecRelease *r = u->r;
  const SpecDocumentSet *set = r->set;
  SpecDocument prm;
  spec_document_copy(&prm, spec_release_prm(r));
  SpecEmbeddedError err;
  spec_embedded_error_init(&err);
  spec_set_embedded(&prm, r->dependency_changes_path, entries, set->model, NULL,
                    &err);
  spec_embedded_error_free(&err);
  SpecNamedDocument *named =
      calloc(set->entries_len + 1, sizeof(SpecNamedDocument));
  for (size_t i = 0; i < set->entries_len; i++) {
    named[i].name = set->entries[i].name;
    named[i].document = strcmp(set->entries[i].name, r->prm_name) == 0
                            ? &prm
                            : set->entries[i].document;
  }
  SpecDocumentSet *copy = calloc(1, sizeof(SpecDocumentSet));
  SpecDocumentSetError se;
  spec_document_set_error_init(&se);
  int ok =
      spec_document_set_new(set->model, named, set->entries_len, copy, &se);
  spec_document_set_error_free(&se);
  free(named);
  spec_document_free(&prm);
  if (!ok) {
    free(copy);
    return NULL;
  }
  SpecRelease *out = calloc(1, sizeof(SpecRelease));
  if (!spec_release_read(copy, out)) {
    free(out);
    spec_document_set_free(copy);
    free(copy);
    return NULL;
  }
  out->owned_set = copy;
  return out;
}

/* The live group the entries list that comprises `todo`, or NULL. */
static const char *group_of(const Update *u, const char *todo) {
  if (todo == NULL)
    return NULL;
  for (size_t gi = 0; gi < u->groups_listed->as.object.len; gi++) {
    const char *ref = u->groups_listed->as.object.members[gi].key;
    const SpecDepTodo *g = by_ref(u, ref);
    if (g == NULL)
      continue;
    char *quest = spec_dep_todo_quest(g);
    int has = 0;
    for (size_t m = 0; m < g->members.len && !has; m++) {
      char *r = ref_in(quest, g->members.items[m]);
      has = strcmp(r, todo) == 0;
      free(r);
    }
    free(quest);
    if (has)
      return ref;
  }
  return NULL;
}

static J *options_of(const char *const *options, size_t n) {
  J *a = som_json_new_array();
  for (size_t i = 0; i < n; i++)
    push(a, jstr(options[i]));
  return a;
}

static J *proposals_of(const Update *u, const SpecDepCheckResult *check) {
  J *out = som_json_new_array();
  for (size_t k = 0; k < check->len; k++) {
    const SpecDepCheckFinding *f = &check->findings[k];
    const SpecDepTodo *t = f->todo == NULL ? NULL : by_ref(u, f->todo);
    J *p = NULL;
    if (f->code == SPEC_DEP_CHECK_DEP_BODY_DRIFT) {
      const char *ours = pair_get(u->o->interface_bodies,
                                  u->o->interface_bodies_len, f->entry);
      int negotiation = 0;
      for (size_t i = 0; t != NULL && i < t->processes_len; i++) {
        negotiation |=
            rcy_eq(t->processes[i].process, "negotiation") &&
            in_list(t->processes[i].status, SPEC_DEP_NEGOTIATION_OUTCOMES,
                    SPEC_DEP_NEGOTIATION_OUTCOMES_COUNT);
      }
      SpecDepProposalKind kind =
          rcy_eq(f->side, "ours") ? SPEC_DEP_PROPOSAL_BODY_REFRESH
          : negotiation           ? SPEC_DEP_PROPOSAL_NEGOTIATION_OUTCOME
                                  : SPEC_DEP_PROPOSAL_INTERFACE_CHANGED;
      static const char *const send[] = {"send", "keep"};
      static const char *const adopt[] = {"adopt", "keep"};
      p = som_json_new_object();
      put_str(p, "kind", spec_dep_proposal_kind_name(kind));
      put_str(p, "entry", f->entry);
      put_str(p, "todo", f->todo);
      put_str(p, "concerns", "text");
      put_str(p, "side", f->side);
      put_str(p, "ours", ours);
      put_str(p, "theirs", t != NULL ? t->body : NULL);
      put(p, "options",
          options_of(kind == SPEC_DEP_PROPOSAL_BODY_REFRESH ? send : adopt, 2));
      put_str(p, "detail", f->detail);
    } else if (f->code == SPEC_DEP_CHECK_DEP_ADDED_TODO) {
      static const char *const opts[] = {"newEntry", "addToEntry", "ignore"};
      p = som_json_new_object();
      put_str(p, "kind",
              spec_dep_proposal_kind_name(SPEC_DEP_PROPOSAL_MEMBER_ADDED));
      put_str(p, "entry", f->entry);
      put_str(p, "todo", f->todo);
      put_str(p, "group", group_of(u, f->todo));
      put_str(p, "concerns", "todo");
      put(p, "ours", som_json_new_null());
      put_str(p, "theirs", f->todo);
      put(p, "options", options_of(opts, 3));
      put_str(p, "detail", f->detail);
    } else if (f->code == SPEC_DEP_CHECK_DEP_REF_DELETED) {
      static const char *const opts[] = {"refile", "markRefused"};
      p = som_json_new_object();
      put_str(p, "kind",
              spec_dep_proposal_kind_name(SPEC_DEP_PROPOSAL_TODO_DELETED));
      put_str(p, "entry", f->entry);
      put_str(p, "todo", f->todo);
      put_str(p, "concerns", "todo");
      put_str(p, "ours", f->todo);
      put(p, "theirs", som_json_new_null());
      put(p, "options", options_of(opts, 2));
      put_str(p, "detail", f->detail);
    }
    if (p != NULL)
      push(out, p);
  }
  return out;
}

static int agreed(const Update *u, const char *entry) {
  return in_list(som_map_get(&u->states, entry), SPEC_DEP_AGREED_STATES,
                 SPEC_DEP_AGREED_STATES_COUNT);
}

/* Adds `v` to the list at `key` of `map` unless it holds it. */
static void add_to(J *map, const char *key, const char *v) {
  J *l = list_at(map, key);
  if (!jarr_has(l, v))
    push(l, jstr(v));
}

/* The keys of the object `map`, sorted by byte order. */
static void sorted_keys(const J *map, SomStrList *out) {
  som_strlist_init(out);
  for (size_t i = 0; i < map->as.object.len; i++)
    som_strlist_push_copy(out, map->as.object.members[i].key);
  rcy_sort_strs(out);
}

/* The strings of the array `a`, sorted by byte order. */
static void sorted_strs(const J *a, SomStrList *out) {
  som_strlist_init(out);
  for (size_t i = 0; i < som_json_array_len(a); i++) {
    const char *s = som_json_as_str(som_json_array_at(a, i));
    if (s != NULL)
      som_strlist_push_copy(out, s);
  }
  rcy_sort_strs(out);
}

/* The stage item a Blueprint form lies in (`.../STAGE-STAG-LST-<n>`), its
 * number into `*number` (owned); NULL when it lies in none. Owned. */
static char *stage_item_of(const char *form, char **number) {
  const char *marker = "/STAGE-STAG-LST-";
  for (const char *at = strstr(form, marker); at != NULL;
       at = strstr(at + 1, marker)) {
    const char *d = at + strlen(marker);
    const char *e = d;
    while (*e >= '0' && *e <= '9')
      e++;
    if (e == d || (*e != '\0' && *e != '/'))
      continue;
    *number = som_strdup_n(d, (size_t)(e - d));
    return som_strdup_n(form, (size_t)(e - form));
  }
  return NULL;
}

/* The features the entries are needed by and the stages (Dart's
 * `_derived`). Owned object. */
static J *derived_of(const Update *u) {
  const SpecRelease *r = u->r;
  J *item_features = som_json_new_object();
  for (size_t i = 0; i < r->change_items_len; i++) {
    const SpecChangeItem *c = &r->change_items[i];
    if (in_list(c->status, LEFT_ITEM_STATUSES, 2))
      continue;
    J *fs = som_json_new_array();
    for (size_t k = 0; k < c->features.len; k++)
      push(fs, jstr(c->features.items[k]));
    put(item_features, c->id, fs);
  }
  J *needs = som_json_new_object();
  for (size_t k = 0; k < r->dependency_changes_len; k++) {
    const SpecDependencyChange *d = &r->dependency_changes[k];
    if (rcy_eq(som_map_get(&u->states, d->id), "withdrawn"))
      continue;
    for (size_t f = 0; f < d->needed_by_features.len; f++)
      add_to(needs, d->needed_by_features.items[f], d->id);
    for (size_t c = 0; c < d->needed_by_change_items.len; c++) {
      const char *id = d->needed_by_change_items.items[c];
      const char *hash = strrchr(id, '#');
      const J *fs = som_json_get(item_features, hash != NULL ? hash + 1 : id);
      for (size_t f = 0; f < som_json_array_len(fs); f++)
        add_to(needs, som_json_as_str(som_json_array_at(fs, f)), d->id);
    }
  }
  for (size_t i = 0; i < item_features->as.object.len; i++) {
    const J *fs = item_features->as.object.members[i].value;
    for (size_t f = 0; f < som_json_array_len(fs); f++)
      list_at(needs, som_json_as_str(som_json_array_at(fs, f)));
  }
  J *features = som_json_new_array();
  SomStrList takeable;
  som_strlist_init(&takeable);
  SomStrList keys;
  sorted_keys(needs, &keys);
  for (size_t i = 0; i < keys.len; i++) {
    const J *es = som_json_get(needs, keys.items[i]);
    int all = 1;
    J *waiting = som_json_new_array();
    for (size_t e = 0; e < som_json_array_len(es); e++) {
      const char *entry = som_json_as_str(som_json_array_at(es, e));
      if (!agreed(u, entry)) {
        all = 0;
        push(waiting, jstr(entry));
      }
    }
    J *f = som_json_new_object();
    put_str(f, "feature", keys.items[i]);
    put(f, "takeable", som_json_new_bool(all));
    put(f, "entries", som_json_clone(es));
    put(f, "waitingFor", waiting);
    push(features, f);
    if (all)
      som_strlist_push_copy(&takeable, keys.items[i]);
  }
  som_strlist_free(&keys);

  J *stage_features = som_json_new_object();
  J *stage_entries = som_json_new_object();
  for (size_t i = 0; i < r->change_items_len; i++) {
    const SpecChangeItem *c = &r->change_items[i];
    if (in_list(c->status, LEFT_ITEM_STATUSES, 2))
      continue;
    for (size_t s = 0; s < c->stages.len; s++) {
      list_at(stage_features, c->stages.items[s]);
      for (size_t f = 0; f < c->features.len; f++)
        add_to(stage_features, c->stages.items[s], c->features.items[f]);
    }
  }
  const SpecDocument *bp = spec_release_blueprint(r);
  if (bp != NULL) {
    SomStrList forms;
    spec_document_form_paths(bp, &forms);
    for (size_t i = 0; i < forms.len; i++) {
      char *number = NULL;
      char *item = stage_item_of(forms.items[i], &number);
      if (item == NULL)
        continue;
      const char *stored = spec_document_item_section_id(bp, item);
      char *id = stored != NULL ? som_strdup(stored)
                                : rcy_fmt("STAGE-STAG-%s", number);
      const char *included =
          spec_document_form_field(bp, forms.items[i], "includedFeatures");
      if (included != NULL) {
        SomStrList fs;
        spec_split_release_list(included, &fs);
        for (size_t f = 0; f < fs.len; f++)
          add_to(stage_features, id, fs.items[f]);
        som_strlist_free(&fs);
      }
      free(id);
      free(item);
      free(number);
    }
    som_strlist_free(&forms);
  }
  for (size_t k = 0; k < r->dependency_changes_len; k++) {
    const SpecDependencyChange *d = &r->dependency_changes[k];
    if (rcy_eq(som_map_get(&u->states, d->id), "withdrawn"))
      continue;
    for (size_t s = 0; s < d->needed_by_stages.len; s++) {
      add_to(stage_entries, d->needed_by_stages.items[s], d->id);
      list_at(stage_features, d->needed_by_stages.items[s]);
    }
  }
  J *stages = som_json_new_array();
  sorted_keys(stage_features, &keys);
  for (size_t i = 0; i < keys.len; i++) {
    SomStrList fs;
    sorted_strs(som_json_get(stage_features, keys.items[i]), &fs);
    const J *es = som_json_get(stage_entries, keys.items[i]);
    J *waiting = som_json_new_array();
    J *fl = som_json_new_array();
    for (size_t f = 0; f < fs.len; f++) {
      push(fl, jstr(fs.items[f]));
      if (!som_strlist_contains(&takeable, fs.items[f]) &&
          som_json_get(needs, fs.items[f]) != NULL)
        push(waiting, jstr(fs.items[f]));
    }
    for (size_t e = 0; e < som_json_array_len(es); e++) {
      const char *entry = som_json_as_str(som_json_array_at(es, e));
      if (!agreed(u, entry))
        push(waiting, jstr(entry));
    }
    J *s = som_json_new_object();
    put_str(s, "stage", keys.items[i]);
    put(s, "ready", som_json_new_bool(waiting->as.array.len == 0));
    put(s, "features", fl);
    put(s, "waitingFor", waiting);
    push(stages, s);
    som_strlist_free(&fs);
  }
  som_strlist_free(&keys);
  som_strlist_free(&takeable);
  som_json_free(item_features);
  som_json_free(needs);
  som_json_free(stage_features);
  som_json_free(stage_entries);
  J *out = som_json_new_object();
  put(out, "features", features);
  put(out, "stages", stages);
  return out;
}

/* ---- the entry points ---------------------------------------------------- */

static int refuse_unreadable(const SpecRelease *release,
                             SpecDepUpdateRefusal *refusal) {
  const char *path = release->dependency_changes_path != NULL
                         ? release->dependency_changes_path
                         : "";
  if (release->dependency_changes_error != NULL) {
    refuse(refusal, release->dependency_changes_error,
           rcy_fmt("the dependency changes (%s) do not read as YAML; nothing "
                   "is written until a person repairs the block",
                   path));
    return 0;
  }
  /* A block that reads, but as no list, holds no entry the update could
   * rewrite without losing what a person wrote there. */
  const char *text = spec_document_content(spec_release_prm(release), path);
  int blank = 1;
  for (const char *p = text; p != NULL && *p != '\0' && blank; p++)
    blank = *p == ' ' || *p == '\t' || *p == '\n' || *p == '\r';
  if (blank)
    return 1;
  SomJson *v = NULL;
  SpecEmbeddedError err;
  spec_embedded_error_init(&err);
  int ok = spec_embedded(spec_release_prm(release), path, &v, &err);
  spec_embedded_error_free(&err);
  int list = ok && v != NULL && v->type == SOM_JSON_ARRAY;
  som_json_free(v);
  if (list)
    return 1;
  refuse(refusal, "embeddedSchema",
         rcy_fmt("the dependency changes (%s) are no list of entries; nothing "
                 "is written until a person repairs the block",
                 path));
  return 0;
}

static int run(const SpecRelease *release, const J *applied,
               const SpecDepTodo *todos, size_t todos_len,
               const SpecDepUpdateOptions *options, SpecDepUpdateResult *out) {
  Update u;
  memset(&u, 0, sizeof u);
  u.r = release;
  u.o = options;
  u.applied = applied;
  u.todos = calloc(todos_len + 1, sizeof(SpecDepTodo *));
  for (size_t i = 0; i < todos_len; i++) {
    const SpecDepTodo *t = &todos[i];
    size_t k = 0;
    while (k < u.todos_len && strcmp(u.todos[k]->ref, t->ref) != 0)
      k++;
    if (k == u.todos_len)
      u.todos[u.todos_len++] = t;
    else if (u.todos[k]->deleted && !t->deleted)
      u.todos[k] = t;
  }
  u.stem = spec_dep_update_id_stem(release);
  u.label = spec_release_label(release);
  const char *slash = strrchr(options->prm_source, '/');
  u.prm_file = som_strdup(slash != NULL ? slash + 1 : options->prm_source);
  u.owner_file = rcy_fmt("todos.%s.todo.yaml", options->owner_quest);
  u.create = som_json_new_array();
  u.update = som_json_new_array();
  u.place = som_json_new_array();
  u.messages = som_json_new_array();
  u.writes = som_json_new_array();
  som_map_init(&u.states);
  u.generated = som_json_new_object();
  u.place_in = som_json_new_object();
  u.place_out = som_json_new_object();
  u.groups_listed = som_json_new_object();

  J *entries = back_sync(&u);
  file_todos(&u);

  SpecRelease *after = u.writes->as.array.len == 0 ? NULL : reread(&u, entries);
  SpecDepTodo *snapshot = calloc(u.todos_len + 1, sizeof(SpecDepTodo));
  for (size_t i = 0; i < u.todos_len; i++)
    snapshot[i] = *u.todos[i];
  SpecDepCheckOptions co = options->check;
  co.prm_file = u.prm_file;
  memset(out, 0, sizeof *out);
  spec_check_dependencies(after != NULL ? after : release, snapshot,
                          u.todos_len, &co, &out->plan.check);
  free(snapshot);
  if (after != NULL) {
    spec_release_free(after);
    free(after);
  }

  SpecDepUpdatePlan *p = &out->plan;
  p->release = u.label;
  p->prm = som_strdup(options->prm_source);
  p->owner_quest = som_strdup(options->owner_quest);
  p->id_stem = u.stem;
  p->create = u.create;
  p->update = u.update;
  p->place = u.place;
  p->proposals = proposals_of(&u, &p->check);
  p->messages = u.messages;
  p->derived = derived_of(&u);
  p->prm_writes = u.writes;
  out->entries = entries;
  out->path = som_strdup(release->dependency_changes_path);

  free(u.prm_file);
  free(u.owner_file);
  free(u.todos);
  som_map_free(&u.states);
  som_json_free(u.generated);
  som_json_free(u.place_in);
  som_json_free(u.place_out);
  som_json_free(u.groups_listed);
  return 1;
}

int spec_plan_dependency_update(const SpecRelease *release,
                                const SpecDepTodo *todos, size_t todos_len,
                                const SpecDepUpdateOptions *options,
                                SpecDepUpdateResult *out,
                                SpecDepUpdateRefusal *refusal) {
  if (refusal != NULL)
    spec_dep_update_refusal_init(refusal);
  memset(out, 0, sizeof *out);
  if (!refuse_unreadable(release, refusal))
    return 0;
  return run(release, NULL, todos, todos_len, options, out);
}

int spec_apply_dependency_update(const SpecRelease *release,
                                 const SomJson *applied,
                                 const SpecDepTodo *todos, size_t todos_len,
                                 const SpecDepUpdateOptions *options,
                                 SpecDepUpdateResult *out,
                                 SpecDepUpdateRefusal *refusal) {
  if (refusal != NULL)
    spec_dep_update_refusal_init(refusal);
  memset(out, 0, sizeof *out);
  if (!refuse_unreadable(release, refusal))
    return 0;
  if (!rcy_eq(jgets(applied, "format"), SPEC_DEP_UPDATE_APPLIED_FORMAT)) {
    refuse(refusal, "appliedInvalid",
           rcy_fmt("the applied record is no %s record",
                   SPEC_DEP_UPDATE_APPLIED_FORMAT));
    return 0;
  }
  J *by_entry = som_json_new_object();
  const J *created = som_json_get(applied, "created");
  for (size_t i = 0; i < som_json_array_len(created); i++) {
    const J *c = som_json_array_at(created, i);
    const char *entry = jgets(c, "entry");
    const char *todo = jgets(c, "todo");
    if (c == NULL || c->type != SOM_JSON_OBJECT || entry == NULL ||
        todo == NULL) {
      som_json_free(by_entry);
      refuse(refusal, "appliedInvalid",
             som_strdup("every created todo names its entry and its todo"));
      return 0;
    }
    int known = 0;
    for (size_t k = 0; k < release->dependency_changes_len && !known; k++)
      known = strcmp(release->dependency_changes[k].id, entry) == 0;
    if (!known) {
      som_json_free(by_entry);
      refuse(refusal, "appliedInvalid",
             rcy_fmt("the applied record names %s, which the PRM does not "
                     "have",
                     entry));
      return 0;
    }
    J *x = som_json_new_object();
    put_str(x, "todo", todo);
    static const char *const keys[] = {"flow", "flowStatus", "status"};
    for (size_t k = 0; k < 3; k++) {
      const J *v = som_json_get(c, keys[k]);
      if (!jnull(v))
        put(x, keys[k], som_json_clone(v));
    }
    push(list_at(by_entry, entry), x);
  }
  int ok = run(release, by_entry, todos, todos_len, options, out);
  som_json_free(by_entry);
  return ok;
}
