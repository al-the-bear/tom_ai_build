/* spec_dep_check — the dependency double check: a port of the Dart reference
 * `release/spec_dep_check.dart` (see include/spec_dep_check.h). */
#include "spec_dep_check.h"

#include <ctype.h>
#include <stdlib.h>
#include <string.h>

#include "spec_consolidate.h"
#include "spec_diff.h"
#include "spec_meta.h"
#include "spec_meta_bridge.h"
#include "spec_rcy_internal.h"
#include "spec_sync_check.h"

const char *const SPEC_DEP_AGREED_FLOW_STATUSES[] = {"agreed", "accepted"};

const char *const SPEC_OPEN_TODO_STATUSES[] = {
    "not-started", "in-progress",        "blocked", "decision-needed",
    "failed",      "waiting-for-repeat", "group"};

static const char *const LEFT_ITEM_STATUSES[] = {"dropped", "moved"};

static const char *const CODE_NAMES[SPEC_DEP_CHECK_CODE_COUNT] = {
    "depNotFiled",   "depOrphanTodo",     "depStateMismatch", "depBodyDrift",
    "depAddedTodo",  "depNotAvailable",   "depUnneeded",      "depMissing",
    "depRefDeleted", "ciNoTodo",          "ciTodoNotInSet",   "ciStateMismatch",
    "ciTwoTodos",    "todoFileUnreadable"};

const char *spec_dep_check_code_name(SpecDepCheckCode code) {
  return (int)code >= 0 && code < SPEC_DEP_CHECK_CODE_COUNT ? CODE_NAMES[code]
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

static int left_status(const char *s) {
  return in_list(s, LEFT_ITEM_STATUSES, 2);
}

static int taken_status(const char *s) {
  return in_list(s, SPEC_TAKEN_ITEM_STATUSES, SPEC_TAKEN_ITEM_STATUSES_COUNT);
}

static int strs_has(const SpecStrs *l, const char *s) {
  for (size_t i = 0; i < l->len; i++) {
    if (strcmp(l->items[i], s) == 0)
      return 1;
  }
  return 0;
}

/* The part of `ref` after its last `#` (all of it without one). */
static const char *after_hash(const char *ref) {
  const char *h = strrchr(ref, '#');
  return h == NULL ? ref : h + 1;
}

/* ---- the todo snapshot --------------------------------------------------- */

void spec_dep_todo_init(SpecDepTodo *t) {
  memset(t, 0, sizeof *t);
  som_strlist_init(&t->members);
  som_strlist_init(&t->blocked_by);
  som_strlist_init(&t->dependencies);
}

/* A JSON scalar as Dart's interpolation writes it (owned). */
static char *interp(const SomJson *v) {
  if (v == NULL || v->type == SOM_JSON_NULL)
    return som_strdup("null");
  switch (v->type) {
  case SOM_JSON_STR:
    return som_strdup(v->as.str);
  case SOM_JSON_BOOL:
    return som_strdup(v->as.boolean ? "true" : "false");
  case SOM_JSON_INT:
    return som_format_i64(v->as.integer);
  default:
    return som_strdup("");
  }
}

/* The string at `key`, NULL when absent or not a string. */
static char *opt_str(const SomJson *o, const char *key) {
  return rcy_dup(som_json_as_str(som_json_get(o, key)));
}

static void str_list(const SomJson *v, SomStrList *out) {
  for (size_t i = 0; i < som_json_array_len(v); i++)
    som_strlist_push(out, interp(som_json_array_at(v, i)));
}

void spec_dep_todo_from_json(const SomJson *json, SpecDepTodo *out) {
  spec_dep_todo_init(out);
  out->ref = interp(som_json_get(json, "ref"));
  out->status = opt_str(json, "status");
  out->source = opt_str(json, "source");
  out->change_item = opt_str(json, "change_item");
  out->body = opt_str(json, "body");
  out->body_type = opt_str(json, "body_type");
  out->due = opt_str(json, "due");
  out->file = opt_str(json, "file");
  const SomJson *del = som_json_get(json, "deleted");
  out->deleted = del != NULL && del->type == SOM_JSON_BOOL && del->as.boolean;
  const SomJson *ps = som_json_get(json, "processes");
  out->processes_len = som_json_array_len(ps);
  out->processes = calloc(out->processes_len + 1, sizeof(SpecDepTodoProcess));
  for (size_t i = 0; i < out->processes_len; i++) {
    const SomJson *p = som_json_array_at(ps, i);
    out->processes[i].process = interp(som_json_get(p, "process"));
    out->processes[i].owner = opt_str(p, "owner");
    out->processes[i].status = opt_str(p, "status");
  }
  str_list(som_json_get(json, "members"), &out->members);
  out->title = opt_str(json, "title");
  out->description = opt_str(json, "description");
  out->group_kind = opt_str(json, "group_kind");
  out->product = opt_str(json, "product");
  str_list(som_json_get(json, "blocked_by"), &out->blocked_by);
  str_list(som_json_get(json, "dependencies"), &out->dependencies);
  const SomJson *fb = som_json_get(json, "filed_by");
  const SomJson *fbt = som_json_get(fb, "todo");
  if (fb != NULL && fb->type == SOM_JSON_OBJECT && fbt != NULL &&
      fbt->type != SOM_JSON_NULL)
    out->filed_by_todo = interp(fbt);
}

void spec_dep_todo_free(SpecDepTodo *t) {
  free(t->ref);
  free(t->status);
  free(t->source);
  free(t->change_item);
  free(t->body);
  free(t->body_type);
  free(t->due);
  free(t->file);
  for (size_t i = 0; i < t->processes_len; i++) {
    free(t->processes[i].process);
    free(t->processes[i].owner);
    free(t->processes[i].status);
  }
  free(t->processes);
  som_strlist_free(&t->members);
  free(t->title);
  free(t->description);
  free(t->group_kind);
  free(t->product);
  som_strlist_free(&t->blocked_by);
  som_strlist_free(&t->dependencies);
  free(t->filed_by_todo);
  spec_dep_todo_init(t);
}

char *spec_dep_todo_quest(const SpecDepTodo *t) {
  const char *slash = t->ref == NULL ? NULL : strchr(t->ref, '/');
  return slash == NULL ? som_strdup("")
                       : som_strdup_n(t->ref, (size_t)(slash - t->ref));
}

/* ---- findings and the result --------------------------------------------- */

static void json_key(SomBuf *b, const char *key, const char *value) {
  som_buf_putc(b, '"');
  som_buf_puts(b, key);
  som_buf_puts(b, "\":");
  char *e = som_json_encode_str(value);
  som_buf_puts(b, e);
  free(e);
}

static void finding_into(SomBuf *b, const SpecDepCheckFinding *f) {
  som_buf_putc(b, '{');
  json_key(b, "code", spec_dep_check_code_name(f->code));
  const char *keys[] = {"entry", "item", "todo", "side"};
  const char *vals[] = {f->entry, f->item, f->todo, f->side};
  for (size_t i = 0; i < 4; i++) {
    if (vals[i] == NULL)
      continue;
    som_buf_putc(b, ',');
    json_key(b, keys[i], vals[i]);
  }
  som_buf_putc(b, ',');
  json_key(b, "detail", f->detail);
  som_buf_putc(b, '}');
}

char *spec_dep_check_finding_to_json(const SpecDepCheckFinding *f) {
  SomBuf b;
  som_buf_init(&b);
  finding_into(&b, f);
  return som_buf_take(&b);
}

char *spec_dep_check_finding_to_string(const SpecDepCheckFinding *f) {
  const char *what = f->entry != NULL  ? f->entry
                     : f->item != NULL ? f->item
                     : f->todo != NULL ? f->todo
                                       : "";
  if (f->side == NULL)
    return rcy_fmt("[%s] %s: %s", spec_dep_check_code_name(f->code), what,
                   f->detail);
  return rcy_fmt("[%s] %s (%s): %s", spec_dep_check_code_name(f->code), what,
                 f->side, f->detail);
}

void spec_dep_check_result_free(SpecDepCheckResult *r) {
  for (size_t i = 0; i < r->len; i++) {
    SpecDepCheckFinding *f = &r->findings[i];
    free(f->entry);
    free(f->item);
    free(f->todo);
    free(f->side);
    free(f->detail);
  }
  free(r->findings);
  memset(r, 0, sizeof *r);
}

const char *spec_dep_check_result_outcome(const SpecDepCheckResult *r) {
  return r->len == 0 ? "clean" : "findings";
}

char *spec_dep_check_result_to_json(const SpecDepCheckResult *r) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_putc(&b, '{');
  json_key(&b, "outcome", spec_dep_check_result_outcome(r));
  som_buf_puts(&b, ",\"findings\":[");
  for (size_t i = 0; i < r->len; i++) {
    if (i > 0)
      som_buf_putc(&b, ',');
    finding_into(&b, &r->findings[i]);
  }
  som_buf_puts(&b, "]}");
  return som_buf_take(&b);
}

/* ---- the phases ---------------------------------------------------------- */

int spec_phase_after_gate(const char *gate) {
  if (gate == NULL)
    return -1;
  const char *s = gate;
  const char *e = gate + strlen(gate);
  while (s < e && rcy_space(*s))
    s++;
  while (e > s && rcy_space(e[-1]))
    e--;
  size_t n = (size_t)(e - s);
  char g[8];
  if (n == 0 || n >= sizeof g)
    return -1;
  for (size_t i = 0; i < n; i++)
    g[i] = (char)toupper((unsigned char)s[i]);
  g[n] = '\0';
  if (strcmp(g, "GS") == 0 || strcmp(g, "GE") == 0 || strcmp(g, "GR") == 0)
    return 9;
  if (g[0] != 'G' || g[1] < '0' || g[1] > '8')
    return -1;
  int phase = g[1] - '0';
  if (n == 2)
    return phase + 1;
  if (n == 4 && g[2] == '.' && (g[3] == '1' || g[3] == '2'))
    return g[3] == '1' ? phase : phase + 1;
  return -1;
}

/* The first digit 1 to 8 of `phase`, else `fallback`. */
static int phase_number(const char *phase, int fallback) {
  for (const char *p = phase; p != NULL && *p != '\0'; p++) {
    if (*p >= '1' && *p <= '8')
      return *p - '0';
  }
  return fallback;
}

/* ---- the check ----------------------------------------------------------- */

typedef struct {
  const SpecRelease *r;
  const SpecModel *model;
  const SpecDepCheckOptions *o;
  /* The todos by ref, in first-seen order (a live record wins over a
   * deleted one of the same ref). */
  const char **refs;
  const SpecDepTodo **by_ref;
  size_t refs_len;
  const SpecDocument *iis;
  SomMetaTree *tree;
  SpecDepCheckResult *out;
} DepCheck;

static const SpecDepTodo *lookup(const DepCheck *c, const char *ref) {
  if (ref == NULL)
    return NULL;
  for (size_t i = 0; i < c->refs_len; i++) {
    if (strcmp(c->refs[i], ref) == 0)
      return c->by_ref[i];
  }
  return NULL;
}

static int live(const SpecDepTodo *t) { return t != NULL && !t->deleted; }

/* Adds a finding; `detail` is owned and taken. */
static void add(DepCheck *c, SpecDepCheckCode code, char *detail,
                const char *entry, const char *item, const char *todo,
                const char *side) {
  SpecDepCheckResult *r = c->out;
  if (r->len == r->cap) {
    r->cap = r->cap ? r->cap * 2 : 8;
    r->findings = realloc(r->findings, r->cap * sizeof(SpecDepCheckFinding));
  }
  SpecDepCheckFinding *f = &r->findings[r->len++];
  f->code = code;
  f->detail = detail;
  f->entry = rcy_dup(entry);
  f->item = rcy_dup(item);
  f->todo = rcy_dup(todo);
  f->side = rcy_dup(side);
}

/* `s`, or "(none)" for NULL. */
static const char *or_none(const char *s) { return s == NULL ? "(none)" : s; }
/* `s`, or "null" for NULL (Dart's interpolation of null). */
static const char *or_null(const char *s) { return s == NULL ? "null" : s; }

/* The entry a `source` names when it names the `PRM` of `rel`: `DEP-<n>`
 * (owned), else NULL (another document, or no `tomspecs:` anchor). */
static char *entry_of_source(const DepCheck *c, const char *source,
                             const SpecRelease *rel) {
  const char *prefix = "tomspecs:";
  if (source == NULL || !rcy_starts(source, prefix))
    return NULL;
  const char *hash = strrchr(source, '#');
  if (hash == NULL)
    return NULL;
  size_t plen = strlen(prefix);
  if (hash < source + plen)
    return NULL;
  char *file = som_strdup_n(source + plen, (size_t)(hash - source - plen));
  const char *version =
      rel->release.version == NULL ? "" : rel->release.version;
  const char *name = rel == c->r ? c->o->prm_file : NULL;
  char *mid = rcy_fmt("/releases/%s/", version);
  char *start = rcy_fmt("releases/%s/", version);
  int in_release = strstr(file, mid) != NULL || rcy_starts(file, start);
  int named;
  if (name == NULL) {
    const char *suffix = ".prm.tomspecs.yaml";
    size_t fl = strlen(file), sl = strlen(suffix);
    named = fl >= sl && strcmp(file + fl - sl, suffix) == 0;
  } else {
    const char *last = strrchr(file, '/');
    named = strcmp(last == NULL ? file : last + 1, name) == 0;
  }
  free(mid);
  free(start);
  free(file);
  return in_release && named ? som_strdup(hash + 1) : NULL;
}

/* Whether the section at `path` differs between `a` and `b`: the semantic
 * diff (inline marks read accepted) restricted to `path`. Two documents that
 * do not form a set differ. */
static int differs(const DepCheck *c, const SpecDocument *a,
                   const SpecDocument *b, const char *path) {
  SpecNamedDocument from = {"integration", a};
  SpecNamedDocument to = {"integration", b};
  SpecDiff d;
  SpecDiffRefusal refusal;
  if (!spec_diff(c->model, &from, 1, &to, 1, NULL, NULL, SPEC_DIFF_MARKS_ACCEPT,
                 path, NULL, &d, &refusal)) {
    spec_diff_refusal_free(&refusal);
    return 1;
  }
  int out = !spec_diff_is_empty(&d);
  spec_diff_free(&d);
  return out;
}

/* The `fragment:` header of an interface extract: its `key: value` lines
 * (quotes taken off, `null` left out) into `keys` / `values`. */
static void header_of(const char *text, SomStrList *keys, SomStrList *values) {
  som_strlist_init(keys);
  som_strlist_init(values);
  const char *at = strstr(text, "\nfragment:");
  const char *start;
  if (rcy_starts(text, "fragment:"))
    start = text;
  else if (at != NULL)
    start = at + 1;
  else
    start = text; /* as the reference reads it: from the text's start */
  const char *line = strchr(start, '\n');
  while (line != NULL) {
    line++;
    const char *end = strchr(line, '\n');
    size_t n = end == NULL ? strlen(line) : (size_t)(end - line);
    if (n < 2 || line[0] != ' ' || line[1] != ' ')
      break;
    const char *s = line, *e = line + n;
    while (s < e && rcy_space(*s))
      s++;
    while (e > s && rcy_space(e[-1]))
      e--;
    const char *colon = memchr(s, ':', (size_t)(e - s));
    if (colon != NULL) {
      const char *v = colon + 1, *ve = e;
      while (v < ve && rcy_space(*v))
        v++;
      size_t vn = (size_t)(ve - v);
      if (!(vn == 4 && strncmp(v, "null", 4) == 0)) {
        if (vn >= 2 && v[0] == '"' && v[vn - 1] == '"') {
          v++;
          vn -= 2;
        }
        char *k = som_strdup_n(s, (size_t)(colon - s));
        long i = rcy_index_of(keys, k);
        if (i >= 0) {
          free(values->items[i]);
          values->items[i] = som_strdup_n(v, vn);
          free(k);
        } else {
          som_strlist_push(keys, k);
          som_strlist_push(values, som_strdup_n(v, vn));
        }
      }
    }
    line = end;
  }
}

static const char *header_get(const SomStrList *keys, const SomStrList *values,
                              const char *key) {
  long i = rcy_index_of(keys, key);
  return i < 0 ? NULL : values->items[i];
}

/* 0 when the body agrees with the section (or there is nothing to compare),
 * else 1 with `*side` (static) and `*detail` (owned). */
static int drift_of(const DepCheck *c, const SpecDependencyChange *d,
                    const SpecDepTodo *t, const char **side, char **detail) {
  if (c->iis == NULL || t->body == NULL || t->body_type == NULL ||
      strcmp(t->body_type, SPEC_DEP_FRAGMENT_MEDIA_TYPE) != 0)
    return 0;
  /* The interface's own fragment: the first document of the body; the
   * fragments of other documents after it hold referenced entries only. */
  SomStrList parts;
  spec_extract_body_documents(t->body, &parts);
  const char *own = parts.items[0];
  char *err = NULL;
  SpecDocument *body = spec_document_from_yaml(own, c->tree, &err);
  if (body == NULL) {
    *side = "unknown";
    *detail = rcy_fmt("the body is no interface extract that reads: %s",
                      err == NULL ? "" : err);
    free(err);
    som_strlist_free(&parts);
    return 1;
  }
  SomStrList keys, values;
  header_of(own, &keys, &values);
  const char *hp = header_get(&keys, &values, "path");
  char *path = som_strdup(hp != NULL ? hp : or_null(d->interface_path));
  /* A body taken before extracts kept the items ahead of a kept one holds the
   * interface's item at an earlier position: placed back by its id. */
  spec_align_extract(c->model, body, c->iis, path);
  int out = 0;
  if (differs(c, body, c->iis, path)) {
    out = 1;
    const char *commit = header_get(&keys, &values, "commit");
    const SpecDocument *at = NULL;
    for (size_t i = 0; i < c->o->integration_at_len; i++) {
      if (strcmp(c->o->integration_at[i].commit, or_null(commit)) == 0)
        at = c->o->integration_at[i].document;
    }
    if (at == NULL) {
      *side = "unknown";
      *detail = rcy_fmt(
          "the body differs from %s; the section at the extract's commit %s "
          "was not given, so the side is unknown",
          or_null(d->interface_path), commit == NULL ? "(none)" : commit);
    } else {
      int ours = differs(c, at, c->iis, path);
      int theirs = differs(c, at, body, path);
      if (ours && theirs) {
        *side = "both";
        *detail = rcy_fmt("both %s and the body changed since the extract "
                          "was taken",
                          or_null(d->interface_path));
      } else if (ours) {
        *side = "ours";
        *detail = rcy_fmt("%s changed since the extract was taken; the body "
                          "is to be refreshed (sent to the provider as a "
                          "proposal)",
                          or_null(d->interface_path));
      } else {
        *side = "theirs";
        *detail = som_strdup(
            "the provider edited the body: a proposal for our interface");
      }
    }
  }
  free(path);
  som_strlist_free(&keys);
  som_strlist_free(&values);
  som_strlist_free(&parts);
  spec_document_free(body);
  free(body);
  return out;
}

static int shared_accepted(const DepCheck *c, const SpecDependencyChange *d,
                           const SpecDepTodo *t) {
  for (size_t k = 0; k < c->o->other_releases_len; k++) {
    const SpecRelease *o = c->o->other_releases[k];
    char *id = entry_of_source(c, t->source, o);
    if (id == NULL)
      continue;
    for (size_t j = 0; j < o->dependency_changes_len; j++) {
      const SpecDependencyChange *od = &o->dependency_changes[j];
      if (rcy_eq(od->id, id) && rcy_eq(od->interface_path, d->interface_path)) {
        free(id);
        const char *side = NULL;
        char *detail = NULL;
        int drift = drift_of(c, d, t, &side, &detail);
        free(detail);
        return !drift;
      }
    }
    free(id);
  }
  return 0;
}

static void check_state(DepCheck *c, const SpecDependencyChange *d,
                        const SpecGeneratedTodo *g, const SpecDepTodo *t) {
  char *own = entry_of_source(c, t->source, c->r);
  if (!rcy_eq(own, d->id) && !shared_accepted(c, d, t)) {
    add(c, SPEC_DEP_CHECK_DEP_STATE_MISMATCH,
        t->source == NULL
            ? som_strdup("the todo carries no source back to the entry")
            : rcy_fmt("the todo's source %s names another entry, and no "
                      "release of the product has that entry for the same "
                      "interface",
                      t->source),
        d->id, NULL, t->ref, NULL);
  }
  free(own);
  if (g->status != NULL && !rcy_eq(g->status, t->status)) {
    add(c, SPEC_DEP_CHECK_DEP_STATE_MISMATCH,
        rcy_fmt("the entry records the status %s, the todo is %s", g->status,
                or_none(t->status)),
        d->id, NULL, t->ref, NULL);
  }
  if (g->flow != NULL) {
    const char *at = strchr(g->flow, '@');
    char *process = at == NULL ? som_strdup(g->flow)
                               : som_strdup_n(g->flow, (size_t)(at - g->flow));
    const char *owner = at == NULL ? NULL : at + 1;
    char *quest = spec_dep_todo_quest(t);
    const SpecDepTodoProcess *entry = NULL;
    for (size_t i = 0; i < t->processes_len; i++) {
      const SpecDepTodoProcess *p = &t->processes[i];
      const char *p_owner = p->owner != NULL ? p->owner : quest;
      if (rcy_eq(p->process, process) &&
          (owner == NULL || strcmp(p_owner, owner) == 0))
        entry = p;
    }
    if (entry == NULL) {
      add(c, SPEC_DEP_CHECK_DEP_STATE_MISMATCH,
          rcy_fmt("the entry records the flow %s, the todo does not run it",
                  g->flow),
          d->id, NULL, t->ref, NULL);
    } else if (g->flow_status != NULL &&
               !rcy_eq(g->flow_status, entry->status)) {
      add(c, SPEC_DEP_CHECK_DEP_STATE_MISMATCH,
          rcy_fmt("the entry records the flow status %s, the todo's %s is %s",
                  g->flow_status, g->flow, or_none(entry->status)),
          d->id, NULL, t->ref, NULL);
    }
    free(quest);
    free(process);
  }
}

static void check_drift(DepCheck *c, const SpecDependencyChange *d,
                        const SpecDepTodo *t) {
  const char *side = NULL;
  char *detail = NULL;
  if (drift_of(c, d, t, &side, &detail))
    add(c, SPEC_DEP_CHECK_DEP_BODY_DRIFT, detail, d->id, NULL, t->ref, side);
}

static int item_needs(const DepCheck *c, const char *ref) {
  const SpecChangeItem *i = spec_release_item(c->r, after_hash(ref));
  return i != NULL && !left_status(i->status);
}

static void check_needed(DepCheck *c, const SpecDependencyChange *d) {
  const SpecRelease *r = c->r;
  const SpecDocument *bp = spec_release_blueprint(r);
  SomStrList ids;
  som_strlist_init(&ids);
  if (bp != NULL) {
    som_strlist_free(&ids);
    spec_release_registry_ids(c->model, &bp, 1, &ids);
  }
  int needed = 0;
  for (size_t k = 0; !needed && k < d->needed_by_change_items.len; k++)
    needed = item_needs(c, d->needed_by_change_items.items[k]);
  for (size_t k = 0; !needed && k < d->needed_by_features.len; k++) {
    const char *f = d->needed_by_features.items[k];
    for (size_t i = 0; !needed && i < r->change_items_len; i++) {
      if (!left_status(r->change_items[i].status) &&
          strs_has(&r->change_items[i].features, f))
        needed = 1;
    }
    if (!needed && bp != NULL)
      needed = spec_release_registry_declares(&ids, "FPE", f);
  }
  for (size_t k = 0; !needed && k < d->needed_by_stages.len; k++) {
    needed = bp == NULL || spec_release_registry_declares(
                               &ids, "STAGE", d->needed_by_stages.items[k]);
  }
  for (size_t k = 0; !needed && k < d->needed_by_deferred.len; k++) {
    needed = bp == NULL || spec_release_registry_declares(
                               &ids, "DFSCP", d->needed_by_deferred.items[k]);
  }
  som_strlist_free(&ids);
  if (!needed) {
    add(c, SPEC_DEP_CHECK_DEP_UNNEEDED,
        som_strdup("no change item, feature, stage or deferred item needs the "
                   "dependency change any more"),
        d->id, NULL, NULL, NULL);
  }
}

/* Whether every todo `d` filed is completed. */
static int is_available(const SpecDependencyChange *d) {
  return spec_dependency_change_available(d, NULL);
}

/* Whether the interface of `d` is agreed: available, or a filed todo's flow
 * at `agreed` or `accepted`. */
static int is_agreed(const DepCheck *c, const SpecDependencyChange *d) {
  if (is_available(d))
    return 1;
  for (size_t i = 0; i < d->generated_len; i++) {
    const SpecDepTodo *t = lookup(c, d->generated[i].todo);
    if (!live(t))
      continue;
    for (size_t p = 0; p < t->processes_len; p++) {
      if (in_list(t->processes[p].status, SPEC_DEP_AGREED_FLOW_STATUSES,
                  SPEC_DEP_AGREED_FLOW_STATUSES_COUNT))
        return 1;
    }
  }
  return 0;
}

static void check_available(DepCheck *c, const SpecDependencyChange *d) {
  const SpecRelease *r = c->r;
  SomStrList takers;
  som_strlist_init(&takers);
  for (size_t k = 0; k < r->change_items_len; k++) {
    const SpecChangeItem *i = &r->change_items[k];
    if (!taken_status(i->status))
      continue;
    int needs = 0;
    for (size_t x = 0; !needs && x < d->needed_by_change_items.len; x++)
      needs = rcy_eq(after_hash(d->needed_by_change_items.items[x]), i->id);
    for (size_t x = 0; !needs && x < i->features.len; x++)
      needs = strs_has(&d->needed_by_features, i->features.items[x]);
    if (needs)
      som_strlist_push_copy(&takers, or_null(i->id));
  }
  if (takers.len == 0) {
    som_strlist_free(&takers);
    return;
  }
  char *joined = rcy_join(&takers, ", ");
  char *who = rcy_fmt("%s %s", joined, takers.len == 1 ? "needs" : "need");
  free(joined);
  som_strlist_free(&takers);
  const char *g = c->o->gate;
  if (g == NULL) {
    if (!spec_dependency_change_available(d, r->release.planned_release)) {
      add(c, SPEC_DEP_CHECK_DEP_NOT_AVAILABLE,
          rcy_fmt("%s it; it is neither available nor planned available by "
                  "the release (%s)",
                  who,
                  r->release.planned_release == NULL
                      ? "no planned release date"
                      : r->release.planned_release),
          d->id, NULL, NULL, NULL);
    }
    free(who);
    return;
  }
  int next = spec_phase_after_gate(g);
  if (next >= 0) {
    int by_contract = phase_number(d->by_contract, 4);
    int by_implementation = phase_number(d->by_implementation, 7);
    if (by_implementation <= next && !is_available(d)) {
      add(c, SPEC_DEP_CHECK_DEP_NOT_AVAILABLE,
          rcy_fmt("%s it available before phase %d; at %s not every todo it "
                  "filed is completed",
                  who, by_implementation, g),
          d->id, NULL, NULL, NULL);
    } else if (by_contract <= next && !is_agreed(c, d)) {
      add(c, SPEC_DEP_CHECK_DEP_NOT_AVAILABLE,
          rcy_fmt("%s it agreed before phase %d; at %s no todo it filed is "
                  "agreed or accepted",
                  who, by_contract, g),
          d->id, NULL, NULL, NULL);
    }
  }
  free(who);
}

/* Whether the entry is needed by a release other than `version` (its
 * `neededBy.release` names another version). */
static int needed_by_other_release(const SpecDependencyChange *d,
                                   const char *version) {
  if (d->needed_by_release == NULL)
    return 0;
  const char *at = strchr(d->needed_by_release, '@');
  const char *v = at == NULL ? d->needed_by_release : at + 1;
  return v[0] != '\0' && !rcy_eq(v, version);
}

static int excused(const DepCheck *c, const char *id) {
  return in_list(id, c->o->excused_entries, c->o->excused_entries_len);
}

static void check_entries(DepCheck *c) {
  const SpecRelease *r = c->r;
  for (size_t k = 0; k < r->dependency_changes_len; k++) {
    const SpecDependencyChange *d = &r->dependency_changes[k];
    if (rcy_eq(d->status, "cancelled"))
      continue;
    size_t resolving = 0;
    for (size_t i = 0; i < d->generated_len; i++) {
      const SpecDepTodo *t = lookup(c, d->generated[i].todo);
      if (live(t))
        resolving++;
      if (t != NULL && t->deleted) {
        add(c, SPEC_DEP_CHECK_DEP_REF_DELETED,
            rcy_fmt("the generated todo %s resolves to a deleted record",
                    d->generated[i].todo),
            d->id, NULL, d->generated[i].todo, NULL);
      }
    }
    if (resolving == 0 && !excused(c, d->id)) {
      char *detail;
      if (d->generated_len == 0) {
        detail = som_strdup("no todo was filed for the dependency change");
      } else {
        SomStrList refs;
        som_strlist_init(&refs);
        for (size_t i = 0; i < d->generated_len; i++)
          som_strlist_push_copy(&refs, or_null(d->generated[i].todo));
        char *joined = rcy_join(&refs, ", ");
        detail = rcy_fmt("none of its generated todos (%s) resolves to a "
                         "live record",
                         joined);
        free(joined);
        som_strlist_free(&refs);
      }
      add(c, SPEC_DEP_CHECK_DEP_NOT_FILED, detail, d->id, NULL, NULL, NULL);
    }
    for (size_t i = 0; i < d->generated_len; i++) {
      const SpecDepTodo *t = lookup(c, d->generated[i].todo);
      if (!live(t))
        continue;
      check_state(c, d, &d->generated[i], t);
      check_drift(c, d, t);
    }
    /* An entry a later release needs is filed now and checked like the
     * others, but neither needed by nor counted for this release's gate. */
    if (needed_by_other_release(d, r->release.version))
      continue;
    check_needed(c, d);
    check_available(c, d);
  }
}

static void check_orphans(DepCheck *c) {
  const SpecRelease *r = c->r;
  for (size_t k = 0; k < c->refs_len; k++) {
    const SpecDepTodo *t = c->by_ref[k];
    if (t->deleted)
      continue;
    char *id = entry_of_source(c, t->source, r);
    if (id == NULL)
      continue;
    int known = 0;
    for (size_t j = 0; !known && j < r->dependency_changes_len; j++)
      known = rcy_eq(r->dependency_changes[j].id, id);
    if (!known) {
      add(c, SPEC_DEP_CHECK_DEP_ORPHAN_TODO,
          rcy_fmt("its source %s names %s, which the PRM does not have",
                  t->source, id),
          id, NULL, t->ref, NULL);
    }
    free(id);
  }
}

static void check_added_members(DepCheck *c) {
  const SpecRelease *r = c->r;
  SomStrList listed;
  som_strlist_init(&listed);
  for (size_t k = 0; k < r->dependency_changes_len; k++) {
    const SpecDependencyChange *d = &r->dependency_changes[k];
    for (size_t i = 0; i < d->generated_len; i++) {
      if (d->generated[i].todo != NULL)
        rcy_add(&listed, d->generated[i].todo);
    }
  }
  for (size_t k = 0; k < r->dependency_changes_len; k++) {
    const SpecDependencyChange *d = &r->dependency_changes[k];
    for (size_t i = 0; i < d->generated_len; i++) {
      const SpecDepTodo *group = lookup(c, d->generated[i].todo);
      if (group == NULL || group->deleted)
        continue;
      char *quest = spec_dep_todo_quest(group);
      for (size_t m = 0; m < group->members.len; m++) {
        const char *member = group->members.items[m];
        char *ref = strchr(member, '/') != NULL
                        ? som_strdup(member)
                        : rcy_fmt("%s/%s", quest, member);
        if (!som_strlist_contains(&listed, ref)) {
          add(c, SPEC_DEP_CHECK_DEP_ADDED_TODO,
              rcy_fmt("a member of the generated group %s that no entry "
                      "lists",
                      group->ref),
              d->id, NULL, ref, NULL);
        }
        free(ref);
      }
      free(quest);
    }
  }
  som_strlist_free(&listed);
}

static void check_missing(DepCheck *c) {
  const SpecDocument *doc = c->iis;
  if (doc == NULL)
    return;
  const SpecRelease *r = c->r;
  const SomStrList *items =
      spec_document_list_items(doc, "IIS/externalInterfaces/EIE-INTE-LST");
  for (size_t k = 0; items != NULL && k < items->len; k++) {
    const char *item = items->items[k];
    char *form = rcy_fmt("%s/EIE-IDEN", item);
    const char *raw = spec_document_form_field(doc, form, "provider");
    const char *offers =
        spec_document_form_field(doc, form, "providerOffersAsIs");
    free(form);
    if (raw == NULL)
      raw = "";
    const char *s = raw, *e = raw + strlen(raw);
    while (s < e && rcy_space(*s))
      s++;
    while (e > s && rcy_space(e[-1]))
      e--;
    if (s == e || rcy_eq(offers, "true"))
      continue;
    char *provider = som_strdup_n(s, (size_t)(e - s));
    int covered = 0;
    for (size_t j = 0; !covered && j < r->dependency_changes_len; j++) {
      const SpecDependencyChange *d = &r->dependency_changes[j];
      covered = !rcy_eq(d->status, "cancelled") && d->interface_path != NULL &&
                rcy_under(d->interface_path, item);
    }
    if (!covered) {
      int known = 0;
      for (size_t j = 0; !known && j < r->providers_len; j++)
        known = rcy_eq(r->providers[j].id, provider);
      add(c, SPEC_DEP_CHECK_DEP_MISSING,
          known ? rcy_fmt("the interface uses %s and has no dependency "
                          "change; file one, or record that the provider "
                          "offers it as is",
                          provider)
                : rcy_fmt("the interface names the provider %s, which the "
                          "PRM's providers do not have",
                          provider),
          item, NULL, NULL, NULL);
    }
    free(provider);
  }
}

static void check_change_items(DepCheck *c) {
  const SpecRelease *r = c->r;
  char *label = spec_release_label(r);
  size_t label_len = strlen(label);
  /* The todos naming each item, the items in first-named order. */
  SomStrList named_ids;
  som_strlist_init(&named_ids);
  SomStrList *naming = calloc(c->refs_len + 1, sizeof(SomStrList));
  for (size_t k = 0; k < c->refs_len; k++) {
    const SpecDepTodo *t = c->by_ref[k];
    if (t->deleted || t->change_item == NULL)
      continue;
    const char *hash = strchr(t->change_item, '#');
    if (hash == NULL || (size_t)(hash - t->change_item) != label_len ||
        strncmp(t->change_item, label, label_len) != 0)
      continue;
    const char *id = hash + 1;
    const SpecChangeItem *i = spec_release_item(r, id);
    if (i == NULL || left_status(i->status)) {
      add(c, SPEC_DEP_CHECK_CI_TODO_NOT_IN_SET,
          i == NULL ? rcy_fmt("its change_item names %s, which the change set "
                              "does not have",
                              id)
                    : rcy_fmt("its change_item names %s, which is %s", id,
                              or_null(i->status)),
          NULL, id, t->ref, NULL);
      continue;
    }
    long at = rcy_index_of(&named_ids, id);
    if (at < 0) {
      at = (long)named_ids.len;
      som_strlist_push_copy(&named_ids, id);
      som_strlist_init(&naming[at]);
    }
    som_strlist_push_copy(&naming[at], t->ref);
  }
  for (size_t k = 0; k < named_ids.len; k++) {
    if (naming[k].len >= 2) {
      char *joined = rcy_join(&naming[k], ", ");
      add(c, SPEC_DEP_CHECK_CI_TWO_TODOS, rcy_fmt("named by %s", joined), NULL,
          named_ids.items[k], NULL, NULL);
      free(joined);
    }
    som_strlist_free(&naming[k]);
  }
  free(naming);
  som_strlist_free(&named_ids);
  free(label);
  for (size_t k = 0; k < r->change_items_len; k++) {
    const SpecChangeItem *i = &r->change_items[k];
    if (left_status(i->status))
      continue;
    const char *raw = i->todo == NULL ? "" : i->todo;
    const char *s = raw, *e = raw + strlen(raw);
    while (s < e && rcy_space(*s))
      s++;
    while (e > s && rcy_space(e[-1]))
      e--;
    char *ref = som_strdup_n(s, (size_t)(e - s));
    const SpecDepTodo *t = lookup(c, ref);
    if (ref[0] == '\0' || !live(t)) {
      add(c, SPEC_DEP_CHECK_CI_NO_TODO,
          ref[0] == '\0'
              ? som_strdup("the item names no todo")
              : rcy_fmt("its todo %s does not resolve to a live record", ref),
          NULL, i->id, ref[0] == '\0' ? NULL : ref, NULL);
    } else if (taken_status(i->status) && rcy_eq(t->status, "cancelled")) {
      add(c, SPEC_DEP_CHECK_CI_STATE_MISMATCH,
          rcy_fmt("the item is %s, its todo is cancelled", i->status), NULL,
          i->id, ref, NULL);
    } else if (rcy_eq(i->status, "delivered") &&
               in_list(t->status, SPEC_OPEN_TODO_STATUSES,
                       SPEC_OPEN_TODO_STATUSES_COUNT)) {
      add(c, SPEC_DEP_CHECK_CI_STATE_MISMATCH,
          rcy_fmt("the item is delivered, its todo is %s", t->status), NULL,
          i->id, ref, NULL);
    }
    free(ref);
  }
}

void spec_check_dependencies(const SpecRelease *release,
                             const SpecDepTodo *todos, size_t todos_len,
                             const SpecDepCheckOptions *options,
                             SpecDepCheckResult *out) {
  memset(out, 0, sizeof *out);
  SpecDepCheckOptions none;
  memset(&none, 0, sizeof none);
  DepCheck c;
  memset(&c, 0, sizeof c);
  c.r = release;
  c.model = release->set->model;
  c.o = options != NULL ? options : &none;
  c.out = out;
  c.refs = calloc(todos_len + 1, sizeof(char *));
  c.by_ref = calloc(todos_len + 1, sizeof(SpecDepTodo *));
  for (size_t i = 0; i < todos_len; i++) {
    const SpecDepTodo *t = &todos[i];
    if (t->ref == NULL)
      continue;
    size_t k = 0;
    while (k < c.refs_len && strcmp(c.refs[k], t->ref) != 0)
      k++;
    if (k == c.refs_len) {
      c.refs[c.refs_len] = t->ref;
      c.by_ref[c.refs_len++] = t;
    } else if (c.by_ref[k]->deleted && !t->deleted) {
      /* A live record wins over an archived or deleted one of the same id. */
      c.by_ref[k] = t;
    }
  }
  const char *iis_name = spec_document_set_name_of(release->set, "IIS");
  if (iis_name != NULL) {
    c.iis = spec_document_set_get(release->set, iis_name);
    char *err = NULL;
    c.tree = som_build_meta_tree(
        c.model, spec_document_set_root_of(release->set, iis_name), &err);
    free(err);
    if (c.tree == NULL)
      c.iis = NULL;
  }

  for (size_t i = 0; i < c.o->unreadable_len; i++) {
    const char *f = c.o->unreadable[i];
    add(&c, SPEC_DEP_CHECK_TODO_FILE_UNREADABLE,
        rcy_fmt("the todo file %s does not parse; its todos are not checked",
                f),
        NULL, NULL, f, NULL);
  }
  check_entries(&c);
  check_orphans(&c);
  check_added_members(&c);
  check_missing(&c);
  check_change_items(&c);

  if (c.tree != NULL)
    som_meta_tree_free(c.tree);
  free(c.refs);
  free(c.by_ref);
}
