/* spec_candidates_sync — the candidates sync; see the header. A port of the
 * Dart reference `release/spec_candidates_sync.dart`. */
#include "spec_candidates_sync.h"

#include <stdlib.h>
#include <string.h>

#include "spec_json_schema.h"
#include "spec_rcy_internal.h"
#include "spec_reflection.h"
#include "spec_section_id.h"

const char *const SPEC_CANDIDATE_CLOSED_STATUSES[] = {"cancelled", "completed"};

/* The section ids of the Blueprint classes the sync reads. */
static const char *const FEATURE = "FPE";
static const char *const STAGE = "STAGE";
static const char *const DEFERRED = "DFSCP";

static int is_closed(const char *status) {
  if (status == NULL)
    return 0;
  for (size_t i = 0; i < SPEC_CANDIDATE_CLOSED_STATUSES_COUNT; i++) {
    if (strcmp(status, SPEC_CANDIDATE_CLOSED_STATUSES[i]) == 0)
      return 1;
  }
  return 0;
}

/* ---- the plan ------------------------------------------------------------ */

int spec_candidates_sync_plan_is_empty(const SpecCandidatesSyncPlan *plan) {
  return som_json_array_len(plan->ensure_groups) == 0 &&
         som_json_array_len(plan->create) == 0 &&
         som_json_array_len(plan->update) == 0 &&
         som_json_array_len(plan->move) == 0 &&
         som_json_array_len(plan->cancel) == 0;
}

static SomJson *str_or_null(const char *s) {
  return s == NULL ? som_json_new_null() : som_json_new_str(s);
}

static void put_str(SomJson *o, const char *key, const char *value) {
  som_json_object_put(o, key, str_or_null(value));
}

static SomJson *strs_json(const SomStrList *l) {
  SomJson *a = som_json_new_array();
  for (size_t i = 0; i < l->len; i++)
    som_json_array_push(a, som_json_new_str(l->items[i]));
  return a;
}

static SomJson *array_or_empty(const SomJson *v) {
  return v == NULL ? som_json_new_array() : som_json_clone(v);
}

SomJson *
spec_candidates_sync_plan_to_json_value(const SpecCandidatesSyncPlan *plan) {
  SomJson *o = som_json_new_object();
  put_str(o, "format", SPEC_CANDIDATES_SYNC_PLAN_FORMAT);
  put_str(o, "formatVersion", SPEC_CANDIDATES_SYNC_PLAN_VERSION);
  put_str(o, "quest", plan->quest);
  put_str(o, "product", plan->product);
  put_str(o, "blueprint", plan->blueprint);
  put_str(o, "idStem", plan->id_stem);
  put_str(o, "candidatesGroup", plan->candidates_group);
  som_json_object_put(o, "releases", strs_json(&plan->releases));
  som_json_object_put(o, "ensureGroups", array_or_empty(plan->ensure_groups));
  som_json_object_put(o, "create", array_or_empty(plan->create));
  som_json_object_put(o, "update", array_or_empty(plan->update));
  som_json_object_put(o, "move", array_or_empty(plan->move));
  som_json_object_put(o, "cancel", array_or_empty(plan->cancel));
  som_json_object_put(o, "findings", array_or_empty(plan->findings));
  return o;
}

char *spec_candidates_sync_plan_to_json(const SpecCandidatesSyncPlan *plan) {
  SomJson *v = spec_candidates_sync_plan_to_json_value(plan);
  char *text = spec_json_encode(v);
  som_json_free(v);
  return text;
}

void spec_candidates_sync_plan_free(SpecCandidatesSyncPlan *plan) {
  if (plan == NULL)
    return;
  free(plan->quest);
  free(plan->product);
  free(plan->blueprint);
  free(plan->id_stem);
  free(plan->candidates_group);
  som_strlist_free(&plan->releases);
  som_json_free(plan->ensure_groups);
  som_json_free(plan->create);
  som_json_free(plan->update);
  som_json_free(plan->move);
  som_json_free(plan->cancel);
  som_json_free(plan->findings);
  memset(plan, 0, sizeof *plan);
}

char *spec_candidates_sync_id_stem(const char *product) {
  const char *p = product == NULL ? "" : product;
  if (rcy_starts(p, "tom_"))
    p += 4;
  SomBuf b;
  som_buf_init(&b);
  for (; *p != '\0'; p++) {
    if ((*p >= 'a' && *p <= 'z') || (*p >= '0' && *p <= '9'))
      som_buf_putc(&b, *p);
  }
  som_buf_puts(&b, "cand");
  return som_buf_take(&b);
}

char *spec_candidates_file_of(const char *quest) {
  return rcy_fmt("candidates.%s.todo.yaml", quest == NULL ? "" : quest);
}

/* ---- small maps ---------------------------------------------------------- */

/* A string map in insertion order; keys and values owned. */
typedef struct {
  SomStrList keys, values;
} StrMap;

static void map_init(StrMap *m) {
  som_strlist_init(&m->keys);
  som_strlist_init(&m->values);
}

static void map_free(StrMap *m) {
  som_strlist_free(&m->keys);
  som_strlist_free(&m->values);
}

static const char *map_get(const StrMap *m, const char *key) {
  long i = rcy_index_of(&m->keys, key);
  return i < 0 ? NULL : m->values.items[i];
}

static void map_put_if_absent(StrMap *m, const char *key, const char *value) {
  if (rcy_index_of(&m->keys, key) >= 0)
    return;
  som_strlist_push_copy(&m->keys, key);
  som_strlist_push_copy(&m->values, value);
}

/* Sets `key` to `value_owned`. */
static void map_set(StrMap *m, const char *key, char *value_owned) {
  long i = rcy_index_of(&m->keys, key);
  if (i >= 0) {
    free(m->values.items[i]);
    m->values.items[i] = value_owned;
    return;
  }
  som_strlist_push_copy(&m->keys, key);
  som_strlist_push(&m->values, value_owned);
}

/* ---- the sync ------------------------------------------------------------ */

/* One item of the Blueprint's feature register, stage plan or deferred
 * list. */
typedef struct {
  const char *kind; /* FEATURE, STAGE or DEFERRED */
  char *id;
  const char *path; /* borrowed from the document */
  char *list_id;
} Item;

/* One candidate the specification asks for. */
typedef struct {
  const char *kind; /* `feature` or `deferred` */
  char *id, *title, *description;
  char *group; /* `stage/<id>` or `deferred` */
  /* The labels of the dependency changes that need it, in the order
   * found. */
  SomStrList dependencies;
} Wanted;

/* A dependency change that needs a candidate: the entry as the findings
 * name it (`<product>@<version>#DEP-<n>`) and the todos filed for it. */
typedef struct {
  char *label;
  SomStrList todos;
} Need;

/* What a dependency change names in `neededBy`: a feature (`f`), a stage
 * (`s`) or a deferred item (`d`), and the need (an index of the needs). */
typedef struct {
  char kind;
  const char *id; /* borrowed from the release */
  size_t need;
} NeedRef;

/* The todos the sync owns for one Blueprint id, sorted by ref. */
typedef struct {
  char *id;
  const SpecDepTodo **todos;
  size_t len, cap;
} Owned;

typedef struct {
  const SpecDocument *doc;
  const SpecModel *model;
  const char *quest, *product, *bp;
  const SpecRelease *const *releases;
  size_t releases_len;
  const SpecDepTodo *todos;
  size_t todos_len;
  char *file, *stem;
  SomStrList forms; /* the document's form paths, sorted */
  StrMap parent_of;
  Owned *owned;
  size_t owned_len, owned_cap;
  Need *needs;
  size_t needs_len, needs_cap;
  NeedRef *need_refs;
  size_t need_refs_len, need_refs_cap;
  SomJson *ensure_groups, *create, *update, *move, *cancel, *findings;
} Sync;

static char *source_of(const Sync *s, const char *id) {
  return rcy_fmt("tomspecs:%s#%s", s->bp, id);
}

/* The last todo of the snapshot with `ref` (Dart's `byRef`), or NULL. */
static const SpecDepTodo *by_ref(const Sync *s, const char *ref) {
  for (size_t i = s->todos_len; i > 0; i--) {
    if (rcy_eq(s->todos[i - 1].ref, ref))
      return &s->todos[i - 1];
  }
  return NULL;
}

/* A member `m` of the group `g` as `<quest>/<id>`: a todo file names a
 * member of the group's own quest by its id alone. Owned. */
static char *member_ref(const SpecDepTodo *g, const char *m) {
  if (strchr(m, '/') != NULL)
    return som_strdup(m);
  char *quest = spec_dep_todo_quest(g);
  char *out = rcy_fmt("%s/%s", quest, m);
  free(quest);
  return out;
}

/* `ref` as `blocked_by` names it: plain in the product's quest. Owned. */
static char *local_ref(const Sync *s, const char *ref) {
  size_t n = strlen(s->quest);
  if (strncmp(ref, s->quest, n) == 0 && ref[n] == '/')
    return som_strdup(ref + n + 1);
  return som_strdup(ref);
}

/* Whether `t` is taken: it, or a group holding it, carries a change item. */
static int is_taken(const Sync *s, const SpecDepTodo *t) {
  SomStrList seen;
  som_strlist_init(&seen);
  int taken = 0;
  for (const SpecDepTodo *at = t; at != NULL;) {
    if (!rcy_add(&seen, at->ref == NULL ? "" : at->ref))
      break;
    if (at->change_item != NULL) {
      taken = 1;
      break;
    }
    const char *parent = map_get(&s->parent_of, at->ref == NULL ? "" : at->ref);
    at = parent == NULL ? NULL : by_ref(s, parent);
  }
  som_strlist_free(&seen);
  return taken;
}

/* Whether `id` is a dependency change entry, `DEP-<n>`. */
static int is_dep_entry(const char *id) {
  if (!rcy_starts(id, "DEP-"))
    return 0;
  const char *p = id + 4;
  if (*p < '1' || *p > '9')
    return 0;
  for (p++; *p != '\0'; p++) {
    if (*p < '0' || *p > '9')
      return 0;
  }
  return 1;
}

/* The id `source` names after `#`, for a Blueprint source; NULL for any
 * other (a dependency change `DEP-<n>`, no `tomspecs:` source). Owned. */
static char *fragment_of(const char *source) {
  if (source == NULL || !rcy_starts(source, "tomspecs:"))
    return NULL;
  const char *hash = strrchr(source, '#');
  if (hash == NULL)
    return NULL;
  const char *id = hash + 1;
  return id[0] == '\0' || is_dep_entry(id) ? NULL : som_strdup(id);
}

/* Whether the path segment `seg` (`n` bytes) ends with `-LST-<digits>`. */
static int is_list_item_segment(const char *seg, size_t n) {
  size_t d = n;
  while (d > 0 && seg[d - 1] >= '0' && seg[d - 1] <= '9')
    d--;
  if (d == n || d < 5)
    return 0;
  return memcmp(seg + d - 5, "-LST-", 5) == 0;
}

/* The first non-empty value of the form field `name` in a form of the item
 * at `item` (not in a nested list item), trimmed; NULL when none. Owned. */
static char *field_of(const Sync *s, const char *item, const char *name) {
  size_t n = strlen(item);
  for (size_t i = 0; i < s->forms.len; i++) {
    const char *f = s->forms.items[i];
    if (strncmp(f, item, n) != 0 || f[n] != '/')
      continue;
    int nested = 0;
    const char *seg = f + n + 1;
    for (;;) {
      const char *slash = strchr(seg, '/');
      size_t len = slash == NULL ? strlen(seg) : (size_t)(slash - seg);
      if (is_list_item_segment(seg, len)) {
        nested = 1;
        break;
      }
      if (slash == NULL)
        break;
      seg = slash + 1;
    }
    if (nested)
      continue;
    const char *v = spec_document_form_field(s->doc, f, name);
    if (v == NULL)
      continue;
    const char *a = v, *z = v + strlen(v);
    while (a < z && rcy_space(*a))
      a++;
    while (z > a && rcy_space(z[-1]))
      z--;
    if (z > a)
      return som_strdup_n(a, (size_t)(z - a));
  }
  return NULL;
}

static void split_field(const Sync *s, const char *item, const char *name,
                        SomStrList *out) {
  char *v = field_of(s, item, name);
  spec_split_release_list(v, out);
  free(v);
}

static char *deferred_description(const Sync *s, const char *path,
                                  const char *text) {
  SomStrList lines;
  som_strlist_init(&lines);
  if (text != NULL)
    som_strlist_push_copy(&lines, text);
  char *phase = field_of(s, path, "targetPhase");
  if (phase != NULL)
    som_strlist_push(&lines, rcy_fmt("Target phase: %s", phase));
  free(phase);
  char *reason = field_of(s, path, "deferralReason");
  if (reason != NULL)
    som_strlist_push(&lines, rcy_fmt("Deferral reason: %s", reason));
  free(reason);
  char *out = lines.len == 0 ? NULL : som_strlist_join(&lines, "\n\n");
  som_strlist_free(&lines);
  return out;
}

static void finding(Sync *s, const char *code, char *detail_owned,
                    const char *item, const char *todo) {
  SomJson *f = som_json_new_object();
  put_str(f, "code", code);
  if (item != NULL)
    put_str(f, "item", item);
  if (todo != NULL)
    put_str(f, "todo", todo);
  put_str(f, "detail", detail_owned);
  free(detail_owned);
  char *text = spec_json_encode(f);
  for (size_t i = 0; i < som_json_array_len(s->findings); i++) {
    char *other = spec_json_encode(som_json_array_at(s->findings, i));
    int same = strcmp(other, text) == 0;
    free(other);
    if (same) {
      free(text);
      som_json_free(f);
      return;
    }
  }
  free(text);
  som_json_array_push(s->findings, f);
}

/* Records the dependency changes of the product's releases that are not
 * withdrawn, by what they name in `neededBy`. */
static void needs_of(Sync *s) {
  for (size_t ri = 0; ri < s->releases_len; ri++) {
    const SpecRelease *r = s->releases[ri];
    if (rcy_eq(r->release.status, "withdrawn") ||
        !rcy_eq(r->release.product, s->product))
      continue;
    char *label = spec_release_label(r);
    for (size_t k = 0; k < r->dependency_changes_len; k++) {
      const SpecDependencyChange *d = &r->dependency_changes[k];
      if (s->needs_len == s->needs_cap) {
        s->needs_cap = s->needs_cap ? s->needs_cap * 2 : 8;
        s->needs = realloc(s->needs, s->needs_cap * sizeof(Need));
      }
      Need *n = &s->needs[s->needs_len];
      n->label = rcy_fmt("%s#%s", label, d->id != NULL ? d->id : "null");
      som_strlist_init(&n->todos);
      for (size_t g = 0; g < d->generated_len; g++) {
        if (d->generated[g].todo != NULL)
          som_strlist_push_copy(&n->todos, d->generated[g].todo);
      }
      const SpecStrs *named[3] = {&d->needed_by_features, &d->needed_by_stages,
                                  &d->needed_by_deferred};
      const char kinds[3] = {'f', 's', 'd'};
      for (int x = 0; x < 3; x++) {
        for (size_t i = 0; i < named[x]->len; i++) {
          if (s->need_refs_len == s->need_refs_cap) {
            s->need_refs_cap = s->need_refs_cap ? s->need_refs_cap * 2 : 8;
            s->need_refs =
                realloc(s->need_refs, s->need_refs_cap * sizeof(NeedRef));
          }
          NeedRef *nr = &s->need_refs[s->need_refs_len++];
          nr->kind = kinds[x];
          nr->id = named[x]->items[i];
          nr->need = s->needs_len;
        }
      }
      s->needs_len++;
    }
    free(label);
  }
}

/* Adds the labels of the needs of the `kind` item `id` to `out`, in the
 * order found, each label once. */
static void add_needs(const Sync *s, char kind, const char *id,
                      SomStrList *out) {
  if (id == NULL)
    return;
  for (size_t i = 0; i < s->need_refs_len; i++) {
    const NeedRef *nr = &s->need_refs[i];
    if (nr->kind == kind && rcy_eq(nr->id, id))
      rcy_add(out, s->needs[nr->need].label);
  }
}

/* The first need with `label`, or NULL. */
static const Need *need_of(const Sync *s, const char *label) {
  for (size_t i = 0; i < s->needs_len; i++) {
    if (strcmp(s->needs[i].label, label) == 0)
      return &s->needs[i];
  }
  return NULL;
}

/* The open generated todos of the dependency changes that need `w`, as
 * `blocked_by` names them, sorted (`*out` initialised here); an entry no
 * todo was filed for yet is a finding. A generated todo the snapshot does
 * not hold blocks nothing (the dependency check reports it). */
static void blockers_of(Sync *s, const Wanted *w, SomStrList *out) {
  som_strlist_init(out);
  for (size_t d = 0; d < w->dependencies.len; d++) {
    const char *label = w->dependencies.items[d];
    const Need *n = need_of(s, label);
    if (n == NULL || n->todos.len == 0) {
      finding(
          s, "unfiledDependency",
          rcy_fmt("the dependency change %s has no generated todo yet", label),
          w->id, NULL);
      continue;
    }
    for (size_t i = 0; i < n->todos.len; i++) {
      const SpecDepTodo *t = by_ref(s, n->todos.items[i]);
      if (t == NULL || t->deleted || is_closed(t->status))
        continue;
      char *l = local_ref(s, t->ref);
      rcy_add(out, l);
      free(l);
    }
  }
  rcy_sort_strs(out);
}

/* The todo field `key` of `t` as the update compares it; NULL for one it
 * does not compare. */
static const char *had_of(const SpecDepTodo *t, const char *key) {
  if (strcmp(key, "title") == 0)
    return t->title;
  if (strcmp(key, "description") == 0)
    return t->description;
  if (strcmp(key, "source") == 0)
    return t->source;
  if (strcmp(key, "status") == 0)
    return t->status;
  return NULL;
}

/* Plans the fields of `wanted` (an object, consumed) that `t` does not hold
 * yet; `blocked_by` and `status` always count. */
static void update_todo(Sync *s, const SpecDepTodo *t, SomJson *wanted,
                        const char *id) {
  SomJson *changed = som_json_new_object();
  for (size_t i = 0; i < wanted->as.object.len; i++) {
    const char *key = wanted->as.object.members[i].key;
    const SomJson *value = wanted->as.object.members[i].value;
    const char *v = som_json_as_str(value);
    int always = strcmp(key, "blocked_by") == 0 || strcmp(key, "status") == 0;
    if (always || !rcy_eq(had_of(t, key), v))
      som_json_object_put(changed, key, som_json_clone(value));
  }
  som_json_free(wanted);
  if (changed->as.object.len == 0) {
    som_json_free(changed);
    return;
  }
  SomJson *u = som_json_new_object();
  put_str(u, "todo", t->ref);
  put_str(u, "quest", s->quest);
  put_str(u, "file", t->file != NULL ? t->file : s->file);
  char *src = source_of(s, id);
  put_str(u, "source", src);
  free(src);
  put_str(u, "item", id);
  som_json_object_put(u, "fields", changed);
  som_json_array_push(s->update, u);
}

static void move_todo(Sync *s, const SpecDepTodo *t, const char *to,
                      const char *id) {
  SomJson *m = som_json_new_object();
  put_str(m, "todo", t->ref);
  put_str(m, "quest", s->quest);
  put_str(m, "file", t->file != NULL ? t->file : s->file);
  char *src = source_of(s, id);
  put_str(m, "source", src);
  free(src);
  put_str(m, "item", id);
  put_str(m, "from", map_get(&s->parent_of, t->ref));
  put_str(m, "to", to);
  som_json_array_push(s->move, m);
}

/* The feature register, stage plan and deferred list of the Blueprint root,
 * in document order. */
static void items_of(const Sync *s, Item **out, size_t *out_len) {
  SpecReflection refl = spec_reflection_make(s->model);
  SomStrList lists;
  spec_document_list_paths(s->doc, &lists);
  size_t len = 0, cap = 0;
  Item *items = NULL;
  for (size_t l = 0; l < lists.len; l++) {
    const char *list_path = lists.items[l];
    /* The Blueprint's own lists; a file holding another root too (a detail
     * document's copy) never doubles a feature. */
    if (!rcy_starts(list_path, SPEC_RELEASE_BLUEPRINT_ROOT_SECTION_ID "/"))
      continue;
    SpecResolution lr;
    int has_list = spec_reflection_resolve(&refl, list_path, &lr);
    const SpecField *field = has_list ? lr.field : NULL;
    const char *slash = strrchr(list_path, '/');
    const char *list_id = slash == NULL ? list_path : slash + 1;
    const SomStrList *entries = spec_document_list_items(s->doc, list_path);
    for (size_t i = 0; entries != NULL && i < entries->len; i++) {
      SpecResolution r;
      if (!spec_reflection_resolve(&refl, entries->items[i], &r))
        continue;
      const char *section =
          r.target_class != NULL ? r.target_class->section_id : NULL;
      const char *kind = NULL;
      if (rcy_eq(section, FEATURE))
        kind = FEATURE;
      else if (rcy_eq(section, STAGE))
        kind = STAGE;
      else if (rcy_eq(section, DEFERRED))
        kind = DEFERRED;
      spec_resolution_free(&r);
      if (kind == NULL)
        continue;
      const char *pattern = field != NULL &&
                                    field->section_id_pattern != NULL &&
                                    field->section_id_pattern[0] != '\0'
                                ? field->section_id_pattern
                                : NULL;
      if (len == cap) {
        cap = cap ? cap * 2 : 16;
        items = realloc(items, cap * sizeof(Item));
      }
      Item *it = &items[len++];
      it->kind = kind;
      it->id = spec_effective_list_item_section_id(
          spec_document_item_section_id(s->doc, entries->items[i]), pattern,
          (long long)i + 1, field != NULL ? field->name : list_id);
      it->path = entries->items[i];
      it->list_id = som_strdup(list_id);
    }
    if (has_list)
      spec_resolution_free(&lr);
  }
  som_strlist_free(&lists);
  *out = items;
  *out_len = len;
}

static int cmp_todo_ref(const void *a, const void *b, void *ctx) {
  (void)ctx;
  const SpecDepTodo *x = *(const SpecDepTodo *const *)a;
  const SpecDepTodo *y = *(const SpecDepTodo *const *)b;
  return strcmp(x->ref == NULL ? "" : x->ref, y->ref == NULL ? "" : y->ref);
}

static int cmp_by_todo(const void *a, const void *b, void *ctx) {
  (void)ctx;
  const char *x = som_json_str_or(*(SomJson *const *)a, "todo");
  const char *y = som_json_str_or(*(SomJson *const *)b, "todo");
  return strcmp(x, y);
}

static void sort_by_todo(SomJson *arr) {
  rcy_sort(arr->as.array.items, arr->as.array.len, sizeof(SomJson *),
           cmp_by_todo, NULL);
}

static Owned *owned_of(const Sync *s, const char *id) {
  for (size_t i = 0; i < s->owned_len; i++) {
    if (strcmp(s->owned[i].id, id) == 0)
      return &s->owned[i];
  }
  return NULL;
}

static void owned_add(Sync *s, char *id_owned, const SpecDepTodo *t) {
  Owned *o = owned_of(s, id_owned);
  if (o == NULL) {
    if (s->owned_len == s->owned_cap) {
      s->owned_cap = s->owned_cap ? s->owned_cap * 2 : 16;
      s->owned = realloc(s->owned, s->owned_cap * sizeof(Owned));
    }
    o = &s->owned[s->owned_len++];
    memset(o, 0, sizeof *o);
    o->id = id_owned;
  } else {
    free(id_owned);
  }
  if (o->len == o->cap) {
    o->cap = o->cap ? o->cap * 2 : 4;
    o->todos = realloc(o->todos, o->cap * sizeof(SpecDepTodo *));
  }
  o->todos[o->len++] = t;
}

/* The live todo of `id` the sync manages (or NULL) into `*live`; 1 when one
 * is taken (or done), so nothing is planned for it. */
static int find_live(Sync *s, const char *id, const SpecDepTodo **live) {
  const SpecDepTodo *found = NULL;
  int taken = 0;
  Owned *o = owned_of(s, id);
  for (size_t i = 0; o != NULL && i < o->len; i++) {
    const SpecDepTodo *t = o->todos[i];
    if (rcy_eq(t->status, "cancelled"))
      continue;
    if (is_taken(s, t) || rcy_eq(t->status, "completed")) {
      taken = 1;
      continue;
    }
    if (found == NULL) {
      found = t;
    } else {
      finding(s, "duplicateCandidate",
              rcy_fmt("%s is a second candidate of %s beside %s; only %s is "
                      "kept level",
                      t->ref, id, found->ref, found->ref),
              id, t->ref);
    }
  }
  *live = taken ? NULL : found;
  return taken;
}

/* Lower-case ASCII letters of `s` alone (Dart's
 * `toLowerCase().replaceAll(RegExp('[^a-z]'), '')`). Owned. */
static char *letters_of(const char *s) {
  SomBuf b;
  som_buf_init(&b);
  for (const char *p = s == NULL ? "" : s; *p != '\0'; p++) {
    char c = *p;
    if (c >= 'A' && c <= 'Z')
      c = (char)(c - 'A' + 'a');
    if (c >= 'a' && c <= 'z')
      som_buf_putc(&b, c);
  }
  return som_buf_take(&b);
}

/* Whether `s` lower-cased (ASCII) is `lower`. */
static int lower_eq(const char *s, const char *lower) {
  if (s == NULL || strlen(s) != strlen(lower))
    return 0;
  for (size_t i = 0; s[i] != '\0'; i++) {
    char c = s[i];
    if (c >= 'A' && c <= 'Z')
      c = (char)(c - 'A' + 'a');
    if (c != lower[i])
      return 0;
  }
  return 1;
}

static void wanted_free(Wanted *w) {
  free(w->id);
  free(w->title);
  free(w->description);
  free(w->group);
  som_strlist_free(&w->dependencies);
}

void spec_plan_candidates_sync(const SpecDocument *blueprint,
                               const SpecModel *model,
                               const SpecCandidatesSyncOptions *options,
                               SpecCandidatesSyncPlan *out) {
  Sync sx;
  Sync *s = &sx;
  memset(s, 0, sizeof *s);
  s->doc = blueprint;
  s->model = model;
  s->quest = options->quest != NULL ? options->quest : "";
  s->product = options->product != NULL ? options->product : "";
  s->bp = options->blueprint_source != NULL ? options->blueprint_source : "";
  s->releases = options->releases;
  s->releases_len = options->releases_len;
  s->todos = options->todos;
  s->todos_len = options->todos_len;
  s->file = spec_candidates_file_of(s->quest);
  s->stem = spec_candidates_sync_id_stem(s->product);
  spec_document_form_paths(blueprint, &s->forms);
  map_init(&s->parent_of);
  s->ensure_groups = som_json_new_array();
  s->create = som_json_new_array();
  s->update = som_json_new_array();
  s->move = som_json_new_array();
  s->cancel = som_json_new_array();
  s->findings = som_json_new_array();

  for (size_t i = 0; i < s->todos_len; i++) {
    const SpecDepTodo *t = &s->todos[i];
    if (t->deleted)
      continue;
    for (size_t k = 0; k < t->members.len; k++) {
      char *m = member_ref(t, t->members.items[k]);
      map_put_if_absent(&s->parent_of, m, t->ref == NULL ? "" : t->ref);
      free(m);
    }
  }

  /* --- The Blueprint. */
  Item *items;
  size_t items_len;
  items_of(s, &items, &items_len);
  SomStrList stage_ids, feature_ids;
  som_strlist_init(&stage_ids);
  som_strlist_init(&feature_ids);
  const char *deferred_list_id = NULL;
  for (size_t i = 0; i < items_len; i++) {
    if (items[i].kind == STAGE)
      rcy_add(&stage_ids, items[i].id);
    else if (items[i].kind == FEATURE)
      rcy_add(&feature_ids, items[i].id);
    else if (deferred_list_id == NULL)
      deferred_list_id = items[i].list_id;
  }

  /* --- What the released releases delivered. */
  SomStrList used;
  som_strlist_init(&used);
  StrMap delivered_stages, delivered_features, in_work_features;
  map_init(&delivered_stages);
  map_init(&delivered_features);
  map_init(&in_work_features);
  for (size_t ri = 0; ri < s->releases_len; ri++) {
    const SpecRelease *r = s->releases[ri];
    if (!rcy_eq(r->release.status, "released") ||
        !rcy_eq(r->release.product, s->product))
      continue;
    char *label = spec_release_label(r);
    const SpecDeliveryRecord *dr = &r->delivery_record;
    for (size_t k = 0; k < dr->stages_delivered.len; k++)
      map_put_if_absent(&delivered_stages, dr->stages_delivered.items[k],
                        label);
    for (size_t k = 0; k < dr->feature_status_len; k++) {
      const SpecFeatureStatus *f = &dr->feature_status[k];
      if (f->feature != NULL && lower_eq(f->status, "delivered"))
        map_put_if_absent(&delivered_features, f->feature, label);
    }
    SomStrList delivered_items;
    som_strlist_init(&delivered_items);
    for (size_t k = 0; k < dr->items_len; k++) {
      if (dr->items[k].delivered == 1 && dr->items[k].change_item != NULL)
        rcy_add(&delivered_items, dr->items[k].change_item);
    }
    for (size_t k = 0; k < r->change_items_len; k++) {
      const SpecChangeItem *ci = &r->change_items[k];
      if (!rcy_eq(ci->status, "delivered") &&
          !(ci->id != NULL && som_strlist_contains(&delivered_items, ci->id)))
        continue;
      for (size_t x = 0; x < ci->features.len; x++)
        map_put_if_absent(&delivered_features, ci->features.items[x], label);
    }
    som_strlist_free(&delivered_items);
    som_strlist_push(&used, label);
  }
  /* What a release in work has in its scope: every feature its delivery
   * record lists with another status than `Not in this release`. */
  for (size_t ri = 0; ri < s->releases_len; ri++) {
    const SpecRelease *r = s->releases[ri];
    if (!rcy_eq(r->release.status, "inWork") ||
        !rcy_eq(r->release.product, s->product))
      continue;
    char *label = spec_release_label(r);
    const SpecDeliveryRecord *dr = &r->delivery_record;
    for (size_t k = 0; k < dr->feature_status_len; k++) {
      const SpecFeatureStatus *f = &dr->feature_status[k];
      char *status = letters_of(f->status);
      if (f->feature != NULL && status[0] != '\0' &&
          strcmp(status, "notinthisrelease") != 0)
        map_put_if_absent(&in_work_features, f->feature, label);
      free(status);
    }
    free(label);
  }

  /* --- The dependency changes of the product's releases, by what they name
   * in `neededBy`. */
  needs_of(s);

  /* --- The candidates the specification asks for, and why the others are
   * not. */
  Wanted *wanted = calloc(items_len + 1, sizeof(Wanted));
  size_t wanted_len = 0;
  StrMap not_wanted, stage_titles, included_in;
  map_init(&not_wanted);
  map_init(&stage_titles);
  map_init(&included_in);
  for (size_t i = 0; i < items_len; i++) {
    const Item *st = &items[i];
    if (st->kind != STAGE)
      continue;
    const char *h = spec_document_headline(blueprint, st->path);
    char *name = h != NULL ? NULL : field_of(s, st->path, "name");
    map_set(&stage_titles, st->id,
            som_strdup(h != NULL      ? h
                       : name != NULL ? name
                                      : st->id));
    free(name);
    SomStrList included;
    split_field(s, st->path, "includedFeatures", &included);
    for (size_t k = 0; k < included.len; k++)
      map_put_if_absent(&included_in, included.items[k], st->id);
    som_strlist_free(&included);
  }
  for (size_t i = 0; i < items_len; i++) {
    const Item *f = &items[i];
    if (f->kind != FEATURE)
      continue;
    char *target = field_of(s, f->path, "targetStage");
    if (target == NULL) {
      const char *inc = map_get(&included_in, f->id);
      target = rcy_dup(inc);
    }
    if (target == NULL) {
      map_set(&not_wanted, f->id,
              som_strdup("it is no longer in the stage plan"));
      continue;
    }
    const char *stage_delivered = map_get(&delivered_stages, target);
    const char *feature_delivered = map_get(&delivered_features, f->id);
    if (feature_delivered != NULL || stage_delivered != NULL) {
      map_set(&not_wanted, f->id,
              rcy_fmt("it was delivered by %s", feature_delivered != NULL
                                                    ? feature_delivered
                                                    : stage_delivered));
      free(target);
      continue;
    }
    const char *in_work = map_get(&in_work_features, f->id);
    if (in_work != NULL) {
      map_set(&not_wanted, f->id,
              rcy_fmt("it is in the scope of %s, in work", in_work));
      free(target);
      continue;
    }
    if (!som_strlist_contains(&stage_ids, target))
      finding(s, "unknownStage",
              rcy_fmt("the target stage %s names no stage of the stage plan",
                      target),
              f->id, NULL);
    Wanted *w = &wanted[wanted_len++];
    w->kind = "feature";
    w->id = som_strdup(f->id);
    const char *h = spec_document_headline(blueprint, f->path);
    char *name = h != NULL ? NULL : field_of(s, f->path, "name");
    w->title = som_strdup(h != NULL ? h : name != NULL ? name : f->id);
    free(name);
    w->description = field_of(s, f->path, "featureDescription");
    w->group = rcy_fmt("stage/%s", target);
    som_strlist_init(&w->dependencies);
    add_needs(s, 'f', f->id, &w->dependencies);
    add_needs(s, 's', target, &w->dependencies);
    free(target);
  }
  for (size_t i = 0; i < items_len; i++) {
    const Item *d = &items[i];
    if (d->kind != DEFERRED)
      continue;
    const char *delivered = map_get(&delivered_features, d->id);
    if (delivered != NULL) {
      map_set(&not_wanted, d->id, rcy_fmt("it was delivered by %s", delivered));
      continue;
    }
    char *text = field_of(s, d->path, "itemDescription");
    char *linked = field_of(s, d->path, "feature");
    int done = 0;
    if (linked != NULL && !som_strlist_contains(&feature_ids, linked)) {
      finding(s, "unknownFeature",
              rcy_fmt("the deferred item names %s, no feature of the register",
                      linked),
              d->id, NULL);
    } else if (linked != NULL) {
      Wanted *w = NULL;
      for (size_t k = 0; k < wanted_len && w == NULL; k++) {
        if (strcmp(wanted[k].id, linked) == 0)
          w = &wanted[k];
      }
      if (w != NULL) {
        /* One candidate: the feature's, carrying the deferred item. */
        char *deferred_text = deferred_description(s, d->path, text);
        SomStrList parts;
        som_strlist_init(&parts);
        if (w->description != NULL)
          som_strlist_push_copy(&parts, w->description);
        if (deferred_text != NULL)
          som_strlist_push(
              &parts, rcy_fmt("Deferred item %s: %s", d->id, deferred_text));
        free(deferred_text);
        free(w->description);
        w->description = som_strlist_join(&parts, "\n\n");
        som_strlist_free(&parts);
        add_needs(s, 'd', d->id, &w->dependencies);
        map_set(&not_wanted, d->id,
                rcy_fmt("it is the feature %s, whose candidate it is", linked));
        done = 1;
      } else {
        const char *why = map_get(&not_wanted, linked);
        if (why != NULL && !rcy_starts(why, "it is no longer")) {
          map_set(&not_wanted, d->id,
                  rcy_fmt("it is the feature %s: %s", linked, why));
          done = 1;
        }
      }
    }
    if (!done) {
      Wanted *w = &wanted[wanted_len++];
      w->kind = "deferred";
      w->id = som_strdup(d->id);
      const char *h = spec_document_headline(blueprint, d->path);
      if (h != NULL) {
        w->title = som_strdup(h);
      } else if (text != NULL) {
        const char *nl = strchr(text, '\n');
        const char *a = text, *z = nl == NULL ? text + strlen(text) : nl;
        while (a < z && rcy_space(*a))
          a++;
        while (z > a && rcy_space(z[-1]))
          z--;
        w->title = som_strdup_n(a, (size_t)(z - a));
      } else {
        w->title = som_strdup(d->id);
      }
      w->description = deferred_description(s, d->path, text);
      w->group = som_strdup("deferred");
      som_strlist_init(&w->dependencies);
      add_needs(s, 'd', d->id, &w->dependencies);
    }
    free(text);
    free(linked);
  }

  /* --- The todos the sync owns: this product's, filed from a Blueprint. */
  for (size_t i = 0; i < s->todos_len; i++) {
    const SpecDepTodo *t = &s->todos[i];
    if (t->deleted || !rcy_eq(t->product, s->product))
      continue;
    char *quest = spec_dep_todo_quest(t);
    int same = strcmp(quest, s->quest) == 0;
    free(quest);
    if (!same)
      continue;
    char *id = fragment_of(t->source);
    if (id == NULL)
      continue;
    owned_add(s, id, t);
  }
  for (size_t i = 0; i < s->owned_len; i++)
    rcy_sort((void *)s->owned[i].todos, s->owned[i].len, sizeof(SpecDepTodo *),
             cmp_todo_ref, NULL);

  const char *candidates_group = NULL;
  for (size_t i = 0; i < s->todos_len; i++) {
    const SpecDepTodo *t = &s->todos[i];
    if (t->deleted || !rcy_eq(t->group_kind, "candidates") ||
        !rcy_eq(t->product, s->product) || is_closed(t->status))
      continue;
    const char *ref = t->ref == NULL ? "" : t->ref;
    if (candidates_group == NULL || strcmp(ref, candidates_group) < 0)
      candidates_group = ref;
  }

  /* --- The groups: the candidates group, a group per stage that holds a
   * candidate, the deferred group. */
  StrMap group_refs;
  map_init(&group_refs);
  SomStrList groups_needed;
  som_strlist_init(&groups_needed);
  size_t *managed = calloc(wanted_len + 1, sizeof(size_t));
  const SpecDepTodo **managed_live =
      calloc(wanted_len + 1, sizeof(SpecDepTodo *));
  size_t managed_len = 0;
  for (size_t i = 0; i < wanted_len; i++) {
    const SpecDepTodo *live;
    if (find_live(s, wanted[i].id, &live))
      continue;
    managed[managed_len] = i;
    managed_live[managed_len++] = live;
    rcy_add(&groups_needed, wanted[i].group);
  }
  const char *candidates_key =
      candidates_group != NULL ? candidates_group : "candidates";
  if (candidates_group == NULL && managed_len > 0) {
    SomJson *g = som_json_new_object();
    put_str(g, "key", "candidates");
    put_str(g, "kind", "candidates");
    put_str(g, "quest", s->quest);
    put_str(g, "file", s->file);
    put_str(g, "stem", s->stem);
    char *title = rcy_fmt("Candidates of %s", s->product);
    put_str(g, "title", title);
    free(title);
    put_str(g, "product", s->product);
    som_json_array_push(s->ensure_groups, g);
  }
  SomStrList ordered;
  som_strlist_init(&ordered);
  for (size_t i = 0; i < items_len; i++) {
    if (items[i].kind != STAGE)
      continue;
    char *key = rcy_fmt("stage/%s", items[i].id);
    if (som_strlist_contains(&groups_needed, key))
      som_strlist_push(&ordered, key);
    else
      free(key);
  }
  for (size_t i = 0; i < groups_needed.len; i++) {
    const char *g = groups_needed.items[i];
    if (rcy_starts(g, "stage/") && !som_strlist_contains(&stage_ids, g + 6))
      som_strlist_push_copy(&ordered, g);
  }
  if (som_strlist_contains(&groups_needed, "deferred"))
    som_strlist_push_copy(&ordered, "deferred");
  for (size_t i = 0; i < ordered.len; i++) {
    const char *key = ordered.items[i];
    int is_deferred = strcmp(key, "deferred") == 0;
    const char *id = is_deferred ? deferred_list_id : key + 6;
    char *title;
    char *description;
    if (is_deferred) {
      title = som_strdup("Deferred features");
      description =
          som_strdup("The deferred features of the Solution Blueprint.");
    } else {
      const char *st = map_get(&stage_titles, id);
      title = rcy_fmt("Stage %s", st != NULL ? st : id);
      description = rcy_fmt(
          "The open features of stage %s of the Solution Blueprint.", id);
    }
    char *src = source_of(s, id);
    const SpecDepTodo *live;
    find_live(s, id, &live);
    if (live != NULL) {
      map_set(&group_refs, key, som_strdup(live->ref));
      SomJson *fields = som_json_new_object();
      put_str(fields, "title", title);
      put_str(fields, "description", description);
      put_str(fields, "source", src);
      update_todo(s, live, fields, id);
      if (!rcy_eq(map_get(&s->parent_of, live->ref), candidates_group))
        move_todo(s, live, candidates_key, id);
    } else {
      map_set(&group_refs, key, som_strdup(key));
      SomJson *g = som_json_new_object();
      put_str(g, "key", key);
      put_str(g, "kind", is_deferred ? "deferred" : "stage");
      put_str(g, "quest", s->quest);
      put_str(g, "file", s->file);
      put_str(g, "stem", s->stem);
      put_str(g, "title", title);
      put_str(g, "description", description);
      put_str(g, "source", src);
      put_str(g, "product", s->product);
      put_str(g, "group", candidates_key);
      som_json_array_push(s->ensure_groups, g);
    }
    free(src);
    free(title);
    free(description);
  }

  /* --- The candidates. */
  for (size_t m = 0; m < managed_len; m++) {
    const Wanted *w = &wanted[managed[m]];
    const SpecDepTodo *live = managed_live[m];
    SomStrList blockers;
    blockers_of(s, w, &blockers);
    const char *group = map_get(&group_refs, w->group);
    char *src = source_of(s, w->id);
    if (live == NULL) {
      SomJson *c = som_json_new_object();
      char *key = rcy_fmt("%s/%s", w->kind, w->id);
      put_str(c, "key", key);
      free(key);
      put_str(c, "kind", w->kind);
      put_str(c, "item", w->id);
      put_str(c, "quest", s->quest);
      put_str(c, "file", s->file);
      put_str(c, "stem", s->stem);
      put_str(c, "title", w->title);
      if (w->description != NULL)
        put_str(c, "description", w->description);
      put_str(c, "source", src);
      put_str(c, "product", s->product);
      put_str(c, "category", SPEC_CANDIDATE_CATEGORY_FEATURE);
      put_str(c, "group", group);
      put_str(c, "status", blockers.len == 0 ? "not-started" : "blocked");
      if (blockers.len > 0)
        som_json_object_put(c, "blocked_by", strs_json(&blockers));
      SomJson *procs = som_json_new_array();
      SomJson *p = som_json_new_object();
      put_str(p, "process", SPEC_CANDIDATE_FLOW);
      put_str(p, "owner", s->product);
      put_str(p, "status", SPEC_CANDIDATE_FLOW_ACCEPTED);
      som_json_array_push(procs, p);
      som_json_object_put(c, "processes", procs);
      som_json_array_push(s->create, c);
    } else {
      SomJson *fields = som_json_new_object();
      put_str(fields, "title", w->title);
      put_str(fields, "description", w->description);
      put_str(fields, "source", src);
      SomStrList had;
      som_strlist_init(&had);
      for (size_t k = 0; k < live->blocked_by.len; k++)
        som_strlist_push(&had, local_ref(s, live->blocked_by.items[k]));
      rcy_sort_strs(&had);
      int same = had.len == blockers.len;
      for (size_t k = 0; same && k < had.len; k++)
        same = strcmp(had.items[k], blockers.items[k]) == 0;
      som_strlist_free(&had);
      if (!same)
        som_json_object_put(fields, "blocked_by", strs_json(&blockers));
      if (blockers.len > 0 && rcy_eq(live->status, "not-started"))
        put_str(fields, "status", "blocked");
      else if (blockers.len == 0 && rcy_eq(live->status, "blocked"))
        put_str(fields, "status", "not-started");
      update_todo(s, live, fields, w->id);
      if (!rcy_eq(map_get(&s->parent_of, live->ref), group))
        move_todo(s, live, group, w->id);
    }
    free(src);
    som_strlist_free(&blockers);
  }

  /* --- What the specification no longer asks for. */
  SomStrList wanted_ids;
  som_strlist_init(&wanted_ids);
  for (size_t m = 0; m < managed_len; m++)
    rcy_add(&wanted_ids, wanted[managed[m]].id);
  for (size_t i = 0; i < ordered.len; i++) {
    const char *g = ordered.items[i];
    rcy_add(&wanted_ids, strcmp(g, "deferred") == 0 ? deferred_list_id : g + 6);
  }
  SomStrList cancelled;
  som_strlist_init(&cancelled);
  const SpecDepTodo **left_over =
      calloc(s->todos_len + 1, sizeof(SpecDepTodo *));
  size_t left_over_len = 0;
  for (size_t o = 0; o < s->owned_len; o++) {
    const Owned *own = &s->owned[o];
    if (som_strlist_contains(&wanted_ids, own->id))
      continue;
    for (size_t k = 0; k < own->len; k++) {
      const SpecDepTodo *t = own->todos[k];
      if (is_taken(s, t) || is_closed(t->status))
        continue;
      if (rcy_eq(t->status, "group")) {
        left_over[left_over_len++] = t;
        continue;
      }
      rcy_add(&cancelled, t->ref);
      const char *why = map_get(&not_wanted, own->id);
      SomJson *x = som_json_new_object();
      put_str(x, "todo", t->ref);
      put_str(x, "quest", s->quest);
      put_str(x, "file", t->file != NULL ? t->file : s->file);
      put_str(x, "source", t->source);
      put_str(x, "kind", "candidate");
      put_str(x, "item", own->id);
      char *note = why != NULL
                       ? rcy_fmt("Cancelled by the candidates sync: %s.", why)
                       : som_strdup("Cancelled by the candidates sync: it was "
                                    "removed from the specification.");
      put_str(x, "note", note);
      free(note);
      som_json_array_push(s->cancel, x);
    }
  }
  /* A group no longer asked for is cancelled once nothing open is left in
   * it. */
  for (size_t i = 0; i < left_over_len; i++) {
    const SpecDepTodo *g = left_over[i];
    int open = 0;
    for (size_t k = 0; k < g->members.len && !open; k++) {
      char *m = member_ref(g, g->members.items[k]);
      int skip = som_strlist_contains(&cancelled, m);
      for (size_t x = 0; !skip && x < som_json_array_len(s->move); x++)
        skip = strcmp(som_json_str_or(som_json_array_at(s->move, x), "todo"),
                      m) == 0;
      if (!skip) {
        const SpecDepTodo *t = by_ref(s, m);
        open = t != NULL && !t->deleted && !is_closed(t->status);
      }
      free(m);
    }
    if (open)
      continue;
    char *id = fragment_of(g->source);
    SomJson *x = som_json_new_object();
    put_str(x, "todo", g->ref);
    put_str(x, "quest", s->quest);
    put_str(x, "file", g->file != NULL ? g->file : s->file);
    put_str(x, "source", g->source);
    put_str(x, "kind", "group");
    put_str(x, "item", id);
    char *note = rcy_fmt(
        "Cancelled by the candidates sync: no open feature of %s is left.", id);
    put_str(x, "note", note);
    free(note);
    free(id);
    som_json_array_push(s->cancel, x);
  }

  sort_by_todo(s->update);
  sort_by_todo(s->move);
  sort_by_todo(s->cancel);

  memset(out, 0, sizeof *out);
  out->quest = som_strdup(s->quest);
  out->product = som_strdup(s->product);
  out->blueprint = som_strdup(s->bp);
  out->id_stem = s->stem;
  out->candidates_group = rcy_dup(candidates_group);
  out->releases = used;
  out->ensure_groups = s->ensure_groups;
  out->create = s->create;
  out->update = s->update;
  out->move = s->move;
  out->cancel = s->cancel;
  out->findings = s->findings;

  free(left_over);
  som_strlist_free(&cancelled);
  som_strlist_free(&wanted_ids);
  som_strlist_free(&ordered);
  free(managed);
  free(managed_live);
  som_strlist_free(&groups_needed);
  map_free(&group_refs);
  for (size_t i = 0; i < wanted_len; i++)
    wanted_free(&wanted[i]);
  free(wanted);
  map_free(&not_wanted);
  map_free(&stage_titles);
  map_free(&included_in);
  map_free(&delivered_stages);
  map_free(&delivered_features);
  map_free(&in_work_features);
  som_strlist_free(&stage_ids);
  som_strlist_free(&feature_ids);
  for (size_t i = 0; i < items_len; i++) {
    free(items[i].id);
    free(items[i].list_id);
  }
  free(items);
  for (size_t i = 0; i < s->owned_len; i++) {
    free(s->owned[i].id);
    free(s->owned[i].todos);
  }
  free(s->owned);
  for (size_t i = 0; i < s->needs_len; i++) {
    free(s->needs[i].label);
    som_strlist_free(&s->needs[i].todos);
  }
  free(s->needs);
  free(s->need_refs);
  map_free(&s->parent_of);
  som_strlist_free(&s->forms);
  free(s->file);
}
