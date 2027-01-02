/* spec_change_set — the change set of a release written. A port of the Dart
 * reference `release/spec_change_set.dart`; see include/spec_change_set.h. */
#include "spec_change_set.h"

#include <ctype.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "spec_change_items.h"
#include "spec_document_set.h"
#include "spec_json_schema.h"
#include "spec_release.h"

static const char *const CODE_NAMES[] = {
    "invalidOp",           "releaseClosed",  "initialDevelopment",
    "kindRefusesCategory", "featureBlocked", "todoInSet",
    "wrongStatus",         "unknownItem",    "unknownLink"};

const char *spec_change_set_refusal_code_name(SpecChangeSetRefusalCode code) {
  return CODE_NAMES[code];
}

const char *const SPEC_CHANGE_CATEGORY_LETTERS[][2] = {
    {"A", "aRequest"}, {"B", "bInternal"}, {"C", "cFeature"},
    {"D", "dFix"},     {"E", "eCoreIdea"}, {"F", "fDefect"}};
const char *const SPEC_CHANGE_SOURCES[] = {"request", "issue", "feature",
                                           "stage", "team"};
const char *const SPEC_CHANGE_LINK_FIELDS[][2] = {
    {"FPE-", "features"},      {"FRE-", "requirements"},
    {"TERQ-", "requirements"}, {"SECRQ-", "requirements"},
    {"ORRQ-", "requirements"}, {"STAGE-", "stages"}};
const char *const SPEC_REMOVABLE_ITEM_STATUSES[] = {"proposed", "taken"};

static const char *const CHANGED_ITEM_STATUSES[] = {"specified", "realized",
                                                    "delivered"};
static const char *const FEATURE_REGISTRY[] = {"FPE"};
static const char *const REQUIREMENT_REGISTRIES[] = {"FRE", "TERQ", "SECRQ",
                                                     "ORRQ"};
static const char *const STAGE_REGISTRY[] = {"STAGE"};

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

static int in_list(const char *s, const char *const *list, size_t n) {
  if (s == NULL)
    return 0;
  for (size_t i = 0; i < n; i++) {
    if (strcmp(s, list[i]) == 0)
      return 1;
  }
  return 0;
}

/* `s` trimmed (ASCII whitespace). Owned; "" for NULL. */
static char *trim(const char *s) {
  if (s == NULL)
    return som_strdup("");
  while (*s != '\0' && isspace((unsigned char)*s))
    s++;
  size_t n = strlen(s);
  while (n > 0 && isspace((unsigned char)s[n - 1]))
    n--;
  return som_strdup_n(s, n);
}

/* ---- operations -----------------------------------------------------------
 */

/* `'${json[k]}'`, or NULL. */
static char *value_text(const SomJson *v) {
  if (v == NULL || v->type == SOM_JSON_NULL)
    return NULL;
  if (v->type == SOM_JSON_STR)
    return som_strdup(v->as.str);
  return spec_json_encode(v);
}

void spec_change_set_op_from_json(const SomJson *json, SpecChangeSetOp *out) {
  memset(out, 0, sizeof *out);
  out->op = value_text(som_json_get(json, "op"));
  if (out->op == NULL)
    out->op = som_strdup("");
  out->item = value_text(som_json_get(json, "item"));
  out->todo = value_text(som_json_get(json, "todo"));
  out->category = value_text(som_json_get(json, "category"));
  out->title = value_text(som_json_get(json, "title"));
  out->source = value_text(som_json_get(json, "source"));
  out->status = value_text(som_json_get(json, "status"));
  out->reason = value_text(som_json_get(json, "reason"));
  out->to = value_text(som_json_get(json, "to"));
  const SomJson *links = som_json_get(json, "links");
  if (links != NULL && links->type == SOM_JSON_ARRAY) {
    som_strlist_init(&out->links);
    for (size_t i = 0; i < links->as.array.len; i++) {
      char *t = value_text(links->as.array.items[i]);
      som_strlist_push(&out->links, t != NULL ? t : som_strdup("null"));
    }
  } else {
    char *t = value_text(links);
    spec_split_release_list(t, &out->links);
    free(t);
  }
}

void spec_change_set_op_free(SpecChangeSetOp *op) {
  free(op->op);
  free(op->item);
  free(op->todo);
  free(op->category);
  free(op->title);
  free(op->source);
  som_strlist_free(&op->links);
  free(op->status);
  free(op->reason);
  free(op->to);
  memset(op, 0, sizeof *op);
}

static void put(SomBuf *b, int *first, const char *key, const char *value) {
  if (!*first)
    som_buf_putc(b, ',');
  *first = 0;
  char *k = som_json_encode_str(key);
  som_buf_puts(b, k);
  free(k);
  som_buf_putc(b, ':');
  if (value == NULL) {
    som_buf_puts(b, "null");
  } else {
    char *v = som_json_encode_str(value);
    som_buf_puts(b, v);
    free(v);
  }
}

static void put_raw(SomBuf *b, int *first, const char *key, char *owned) {
  if (!*first)
    som_buf_putc(b, ',');
  *first = 0;
  char *k = som_json_encode_str(key);
  som_buf_puts(b, k);
  free(k);
  som_buf_putc(b, ':');
  som_buf_puts(b, owned);
  free(owned);
}

static char *strs_json(const SomStrList *l) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_putc(&b, '[');
  for (size_t i = 0; i < l->len; i++) {
    if (i > 0)
      som_buf_putc(&b, ',');
    char *v = som_json_encode_str(l->items[i]);
    som_buf_puts(&b, v);
    free(v);
  }
  som_buf_putc(&b, ']');
  return som_buf_take(&b);
}

char *spec_change_set_op_to_json(const SpecChangeSetOp *op) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_putc(&b, '{');
  int first = 1;
  put(&b, &first, "op", op->op);
  const char *keys[] = {"item", "todo", "category", "title", "source"};
  const char *vals[] = {op->item, op->todo, op->category, op->title,
                        op->source};
  for (size_t i = 0; i < 5; i++) {
    if (vals[i] != NULL)
      put(&b, &first, keys[i], vals[i]);
  }
  if (op->links.len > 0)
    put_raw(&b, &first, "links", strs_json(&op->links));
  if (op->status != NULL)
    put(&b, &first, "status", op->status);
  if (op->reason != NULL)
    put(&b, &first, "reason", op->reason);
  if (op->to != NULL)
    put(&b, &first, "to", op->to);
  som_buf_putc(&b, '}');
  return som_buf_take(&b);
}

/* ---- results --------------------------------------------------------------
 */

static void result_free(SpecChangeSetOpResult *r) {
  free(r->op);
  free(r->item);
  free(r->status);
  som_strlist_free(&r->confirm);
  free(r->message);
}

void spec_change_set_result_free(SpecChangeSetResult *r) {
  for (size_t i = 0; i < r->ops_len; i++)
    result_free(&r->ops[i]);
  free(r->ops);
  if (r->prm != NULL) {
    spec_document_free(r->prm);
    free(r->prm);
  }
  memset(r, 0, sizeof *r);
}

char *spec_change_set_result_to_json(const SpecChangeSetResult *r) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_putc(&b, '{');
  int first = 1;
  put_raw(&b, &first, "applied", som_strdup(r->prm != NULL ? "true" : "false"));
  put(&b, &first, "featureCheck", r->feature_check);
  SomBuf a;
  som_buf_init(&a);
  som_buf_putc(&a, '[');
  for (size_t i = 0; i < r->ops_len; i++) {
    const SpecChangeSetOpResult *o = &r->ops[i];
    if (i > 0)
      som_buf_putc(&a, ',');
    som_buf_putc(&a, '{');
    int f = 1;
    put_raw(&a, &f, "index", som_format_i64((long long)o->index));
    put(&a, &f, "op", o->op);
    put(&a, &f, "item", o->item);
    put(&a, &f, "status", o->status);
    put_raw(&a, &f, "confirm", strs_json(&o->confirm));
    if (o->refused) {
      SomBuf x;
      som_buf_init(&x);
      som_buf_putc(&x, '{');
      int g = 1;
      put(&x, &g, "code", CODE_NAMES[o->code]);
      put(&x, &g, "message", o->message);
      som_buf_putc(&x, '}');
      put_raw(&a, &f, "refused", som_buf_take(&x));
    } else {
      put_raw(&a, &f, "refused", som_strdup("null"));
    }
    som_buf_putc(&a, '}');
  }
  som_buf_putc(&a, ']');
  put_raw(&b, &first, "ops", som_buf_take(&a));
  som_buf_putc(&b, '}');
  return som_buf_take(&b);
}

char *spec_change_set_error_to_json(const char *message) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_putc(&b, '{');
  int first = 1;
  put(&b, &first, "code", "prmInvalid");
  put(&b, &first, "message", message);
  som_buf_putc(&b, '}');
  return som_buf_take(&b);
}

/* ---- applying -------------------------------------------------------------
 */

/* A release read from the work document (and the Blueprint). */
typedef struct {
  SpecDocumentSet set;
  SpecRelease release;
} Read;

/* 1 with `*out`; 0 with `*error` (owned). */
static int read_release(const SpecModel *model, const SpecDocument *work,
                        const SpecDocument *blueprint, Read *out,
                        char **error) {
  SpecNamedDocument named[2] = {{"prm.tomspecs.yaml", work},
                                {"sbp.tomspecs.yaml", blueprint}};
  SpecDocumentSetError e;
  spec_document_set_error_init(&e);
  if (!spec_document_set_new(model, named, blueprint != NULL ? 2 : 1, &out->set,
                             &e)) {
    char *d = spec_document_set_error_display(&e);
    *error = fmt("the documents do not form a set: %s", d);
    free(d);
    spec_document_set_error_free(&e);
    return 0;
  }
  spec_document_set_error_free(&e);
  if (!spec_release_read(&out->set, &out->release)) {
    spec_document_set_free(&out->set);
    *error = som_strdup("the release document holds no release (PRM)");
    return 0;
  }
  return 1;
}

static void read_free(Read *r) {
  spec_release_free(&r->release);
  spec_document_set_free(&r->set);
}

typedef struct {
  SpecChangeSetRefusalCode code;
  char *message;
  const char *item; /* NULL: the op's */
} Refuse;

static void confirm_of(const char *kind, const char *category,
                       SomStrList *out) {
  som_strlist_init(out);
  if (kind != NULL && strcmp(kind, "patch") == 0 && category != NULL &&
      strcmp(category, "aRequest") == 0)
    som_strlist_push_copy(out, "fixSized");
  if (kind != NULL && strcmp(kind, "emergency") == 0)
    som_strlist_push_copy(out, "urgent");
}

static int todo_ref(const char *s) {
  const char *slash = strchr(s, '/');
  if (slash == NULL || slash == s || slash[1] == '\0' ||
      strchr(slash + 1, '/') != NULL)
    return 0;
  for (const char *p = s; *p != '\0'; p++) {
    if (isspace((unsigned char)*p))
      return 0;
  }
  return 1;
}

static const char *const *registries_of(const char *field, size_t *n) {
  if (strcmp(field, "features") == 0) {
    *n = 1;
    return FEATURE_REGISTRY;
  }
  if (strcmp(field, "requirements") == 0) {
    *n = 4;
    return REQUIREMENT_REGISTRIES;
  }
  *n = 1;
  return STAGE_REGISTRY;
}

static char *join_c(const char *const *v, size_t n) {
  SomBuf b;
  som_buf_init(&b);
  for (size_t i = 0; i < n; i++) {
    if (i > 0)
      som_buf_puts(&b, ", ");
    som_buf_puts(&b, v[i]);
  }
  return som_buf_take(&b);
}

/* `add`: 1 with `*res` filled, else 0 with `*why`. */
static int add(const SpecChangeSetOp *o, const SpecRelease *release,
               SpecDocument *work, const SomStrList *declared,
               int check_features, SpecChangeSetOpResult *res, Refuse *why) {
  char *todo = trim(o->todo);
  char *title = NULL, *written = NULL, *source = NULL, *status = NULL;
  SomStrList by[3];
  const char *fields[3] = {"features", "requirements", "stages"};
  for (int f = 0; f < 3; f++)
    som_strlist_init(&by[f]);
  int ok = 0;
  const char *category = NULL;
  if (!todo_ref(todo)) {
    char *q = todo[0] == '\0' ? som_strdup("none") : fmt("\"%s\"", todo);
    why->code = SPEC_CHANGE_SET_INVALID_OP;
    why->message = fmt("add names no todo as <quest>/<id> (%s)", q);
    free(q);
    goto done;
  }
  title = trim(o->title);
  if (title[0] == '\0' || strchr(title, '\n') != NULL) {
    why->code = SPEC_CHANGE_SET_INVALID_OP;
    why->message = fmt("add of %s gives no title on one line", todo);
    goto done;
  }
  written = trim(o->category);
  for (size_t i = 0; i < SPEC_CHANGE_CATEGORY_LETTERS_COUNT; i++) {
    if (strcmp(written, SPEC_CHANGE_CATEGORY_LETTERS[i][0]) == 0)
      category = SPEC_CHANGE_CATEGORY_LETTERS[i][1];
  }
  if (category == NULL) {
    for (size_t i = 0; i < SPEC_CHANGE_CATEGORIES_COUNT; i++) {
      if (strcmp(written, SPEC_CHANGE_CATEGORIES[i]) == 0)
        category = SPEC_CHANGE_CATEGORIES[i];
    }
  }
  if (category == NULL) {
    char *q = written[0] == '\0' ? som_strdup("none") : fmt("\"%s\"", written);
    why->code = SPEC_CHANGE_SET_INVALID_OP;
    why->message = fmt("add of %s gives no category A to F (%s)", todo, q);
    free(q);
    goto done;
  }
  source = o->source != NULL ? trim(o->source) : NULL;
  if (source != NULL &&
      !in_list(source, SPEC_CHANGE_SOURCES, SPEC_CHANGE_SOURCES_COUNT)) {
    char *all = join_c(SPEC_CHANGE_SOURCES, SPEC_CHANGE_SOURCES_COUNT);
    why->code = SPEC_CHANGE_SET_INVALID_OP;
    why->message = fmt("the source \"%s\" is none of %s", source, all);
    free(all);
    goto done;
  }
  status = o->status != NULL ? trim(o->status) : som_strdup("proposed");
  if (strcmp(status, "proposed") != 0 && strcmp(status, "taken") != 0) {
    why->code = SPEC_CHANGE_SET_INVALID_OP;
    why->message =
        fmt("an item is added proposed or taken, not \"%s\"", status);
    goto done;
  }
  const char *kind = release->release.kind != NULL ? release->release.kind : "";
  if (spec_release_category_condition(kind, category) == NULL) {
    why->code = SPEC_CHANGE_SET_KIND_REFUSES_CATEGORY;
    why->message =
        fmt("%s %s release takes no %s item",
            strcmp(kind, "emergency") == 0 ? "an" : "a", kind, category);
    goto done;
  }
  for (size_t i = 0; i < release->change_items_len; i++) {
    const SpecChangeItem *it = &release->change_items[i];
    if (it->todo != NULL && strcmp(it->todo, todo) == 0) {
      why->code = SPEC_CHANGE_SET_TODO_IN_SET;
      why->message =
          fmt("the todo %s is %s of the change set already", todo, it->id);
      why->item = it->id;
      goto done;
    }
  }
  for (size_t l = 0; l < o->links.len; l++) {
    char *link = trim(o->links.items[l]);
    int field = -1;
    for (size_t k = 0; k < SPEC_CHANGE_LINK_FIELDS_COUNT && field < 0; k++) {
      const char *prefix = SPEC_CHANGE_LINK_FIELDS[k][0];
      if (strncmp(link, prefix, strlen(prefix)) == 0) {
        const char *f = SPEC_CHANGE_LINK_FIELDS[k][1];
        field = strcmp(f, "features") == 0       ? 0
                : strcmp(f, "requirements") == 0 ? 1
                                                 : 2;
      }
    }
    if (field < 0) {
      why->code = SPEC_CHANGE_SET_UNKNOWN_LINK;
      why->message = fmt("the link \"%s\" is no feature (FPE-), requirement "
                         "(FRE-, TERQ-, SECRQ-, ORRQ-) or stage (STAGE-)",
                         link);
      free(link);
      goto done;
    }
    if (check_features) {
      size_t n;
      const char *const *regs = registries_of(fields[field], &n);
      int found = 0;
      for (size_t g = 0; g < n && !found; g++)
        found = spec_release_registry_declares(declared, regs[g], link);
      if (!found) {
        char *all = join_c(regs, n);
        why->code = SPEC_CHANGE_SET_UNKNOWN_LINK;
        why->message =
            fmt("the link %s is declared by no entry of %s in the Blueprint",
                link, all);
        free(all);
        free(link);
        goto done;
      }
    }
    if (!som_strlist_contains(&by[field], link))
      som_strlist_push(&by[field], link);
    else
      free(link);
  }
  if (check_features && strcmp(category, "cFeature") == 0) {
    const char *planned = release->release.planned_release;
    for (size_t f = 0; f < by[0].len; f++) {
      for (size_t d = 0; d < release->dependency_changes_len; d++) {
        const SpecDependencyChange *dc = &release->dependency_changes[d];
        int needs = 0;
        for (size_t x = 0; x < dc->needed_by_features.len; x++) {
          if (strcmp(dc->needed_by_features.items[x], by[0].items[f]) == 0)
            needs = 1;
        }
        if (!needs || spec_dependency_change_available(dc, planned))
          continue;
        why->code = SPEC_CHANGE_SET_FEATURE_BLOCKED;
        why->message = fmt("feature %s needs %s, which is still unavailable "
                           "for this release",
                           by[0].items[f], dc->id);
        goto done;
      }
    }
  }
  long long highest = 0;
  for (size_t i = 0; i < release->change_items_len; i++) {
    const char *id = release->change_items[i].id;
    if (id != NULL && spec_is_change_item_id(id)) {
      long long n = atoll(id + 9);
      if (n > highest)
        highest = n;
    }
  }
  char *id = fmt("CHI-ITEM-%lld", highest + 1);
  char *path = spec_document_add_list_item_with_section_id(
      work, release->change_set_path, id, NULL);
  char *form = fmt("%s/content", path);
  spec_document_set_headline(work, path, title);
  spec_document_set_form_field(work, form, "category", category);
  spec_document_set_form_field(work, form, "todo", todo);
  if (source != NULL)
    spec_document_set_form_field(work, form, "source", source);
  for (int f = 0; f < 3; f++) {
    if (by[f].len > 0) {
      char *joined = som_strlist_join(&by[f], ", ");
      spec_document_set_form_field(work, form, fields[f], joined);
      free(joined);
    }
  }
  spec_document_set_form_field(work, form, "status", status);
  free(form);
  free(path);
  res->item = id;
  res->status = som_strdup(status);
  confirm_of(kind, category, &res->confirm);
  ok = 1;
done:
  for (int f = 0; f < 3; f++)
    som_strlist_free(&by[f]);
  free(todo);
  free(title);
  free(written);
  free(source);
  free(status);
  return ok;
}

static const SpecChangeItem *find_item(const SpecRelease *r, const char *id) {
  for (size_t i = 0; i < r->change_items_len; i++) {
    if (strcmp(r->change_items[i].id, id) == 0)
      return &r->change_items[i];
  }
  return NULL;
}

int spec_apply_change_set_ops(const SpecModel *model, const SpecDocument *prm,
                              const SpecChangeSetOp *ops, size_t len,
                              const SpecDocument *blueprint,
                              SpecChangeSetResult *out, char **error) {
  memset(out, 0, sizeof *out);
  *error = NULL;
  DocumentJson j;
  spec_document_to_json(prm, &j);
  SpecDocument *work = calloc(1, sizeof(SpecDocument));
  spec_document_init(work);
  spec_document_load_json(work, &j);
  document_json_free(&j);

  SomStrList declared;
  som_strlist_init(&declared);
  if (blueprint != NULL) {
    som_strlist_free(&declared);
    spec_release_registry_ids(model, &blueprint, 1, &declared);
  }

  Read first;
  if (!read_release(model, work, blueprint, &first, error)) {
    som_strlist_free(&declared);
    spec_document_free(work);
    free(work);
    return 0;
  }
  read_free(&first);

  out->ops = calloc(len + 1, sizeof(SpecChangeSetOpResult));
  out->feature_check = blueprint == NULL ? "notRun" : "run";
  int refused = 0;
  for (size_t index = 0; index < len; index++) {
    const SpecChangeSetOp *o = &ops[index];
    SpecChangeSetOpResult *res = &out->ops[index];
    out->ops_len = index + 1;
    res->index = index;
    res->op = som_strdup(o->op);
    som_strlist_init(&res->confirm);
    Read rd;
    if (!read_release(model, work, blueprint, &rd, error)) {
      spec_change_set_result_free(out);
      som_strlist_free(&declared);
      spec_document_free(work);
      free(work);
      return 0;
    }
    const SpecRelease *release = &rd.release;
    const SpecReleasePart *rel = &release->release;
    Refuse why = {SPEC_CHANGE_SET_INVALID_OP, NULL, NULL};
    int ok = 0;
    const SpecChangeItem *i = NULL;
    if (rel->status != NULL && (strcmp(rel->status, "released") == 0 ||
                                strcmp(rel->status, "withdrawn") == 0)) {
      why.code = SPEC_CHANGE_SET_RELEASE_CLOSED;
      why.message = fmt("the release %s is %s: its change set is closed",
                        rel->version != NULL ? rel->version : "", rel->status);
      goto refuse;
    }
    if (rel->kind != NULL && strcmp(rel->kind, "initial") == 0) {
      why.code = SPEC_CHANGE_SET_INITIAL_DEVELOPMENT;
      why.message = som_strdup("the initial development has no change set");
      goto refuse;
    }
    int is_add = strcmp(o->op, "add") == 0;
    int is_take = strcmp(o->op, "take") == 0;
    int is_remove = strcmp(o->op, "remove") == 0;
    int is_drop = strcmp(o->op, "drop") == 0;
    int is_move = strcmp(o->op, "move") == 0;
    if (is_add) {
      ok = add(o, release, work, &declared, blueprint != NULL, res, &why);
      if (!ok)
        goto refuse;
      goto next;
    }
    if (!(is_take || is_remove || is_drop || is_move)) {
      why.code = SPEC_CHANGE_SET_INVALID_OP;
      why.message = fmt("\"%s\" is no operation (add, take, remove, drop, "
                        "move)",
                        o->op);
      goto refuse;
    }
    if (o->item == NULL || o->item[0] == '\0') {
      why.code = SPEC_CHANGE_SET_INVALID_OP;
      why.message = fmt("%s names no item", o->op);
      goto refuse;
    }
    i = find_item(release, o->item);
    if (i == NULL) {
      why.code = SPEC_CHANGE_SET_UNKNOWN_ITEM;
      why.message = fmt("no item of the change set is %s", o->item);
      why.item = o->item;
      goto refuse;
    }
    const char *st = i->status != NULL ? i->status : "without a status";
    char *form = fmt("%s/content", i->path);
    if (is_take) {
      if (i->status == NULL || strcmp(i->status, "proposed") != 0) {
        why.code = SPEC_CHANGE_SET_WRONG_STATUS;
        why.message = fmt("%s is %s; only a proposed item is taken", i->id, st);
        why.item = i->id;
        free(form);
        goto refuse;
      }
      spec_document_set_form_field(work, form, "status", "taken");
      res->item = som_strdup(i->id);
      res->status = som_strdup("taken");
      som_strlist_free(&res->confirm);
      confirm_of(rel->kind, i->category, &res->confirm);
    } else if (is_remove) {
      if (!in_list(i->status, SPEC_REMOVABLE_ITEM_STATUSES,
                   SPEC_REMOVABLE_ITEM_STATUSES_COUNT)) {
        why.code = SPEC_CHANGE_SET_WRONG_STATUS;
        why.message = fmt("%s is %s; only a proposed or taken item is "
                          "removed (drop or move it instead)",
                          i->id, st);
        why.item = i->id;
        free(form);
        goto refuse;
      }
      res->item = som_strdup(i->id);
      res->status = som_strdup("removed");
      spec_document_remove_list_item(work, i->path);
    } else {
      char *reason = trim(o->reason);
      char *to = trim(o->to);
      int bad = 0;
      if (reason[0] == '\0') {
        why.code = SPEC_CHANGE_SET_INVALID_OP;
        why.message = fmt("%s of %s gives no reason", o->op, i->id);
        bad = 1;
      } else if (is_move && !spec_is_release_version(to)) {
        char *q = to[0] == '\0' ? som_strdup("none") : fmt("\"%s\"", to);
        why.code = SPEC_CHANGE_SET_INVALID_OP;
        why.message = fmt("move of %s names no release version to move to "
                          "(%s)",
                          i->id, q);
        free(q);
        bad = 1;
      } else if (!in_list(i->status, CHANGED_ITEM_STATUSES, 3)) {
        why.code = SPEC_CHANGE_SET_WRONG_STATUS;
        why.message = fmt("%s is %s; only an item from specified on is %s%s",
                          i->id, st, is_drop ? "dropped" : "moved",
                          in_list(i->status, SPEC_REMOVABLE_ITEM_STATUSES,
                                  SPEC_REMOVABLE_ITEM_STATUSES_COUNT)
                              ? " (remove it instead)"
                              : "");
        bad = 1;
      }
      if (bad) {
        why.item = i->id;
        free(reason);
        free(to);
        free(form);
        goto refuse;
      }
      const char *status = is_drop ? "dropped" : "moved";
      char *text = is_move ? fmt("to %s: %s", to, reason) : som_strdup(reason);
      spec_document_set_form_field(work, form, "status", status);
      spec_document_set_form_field(work, form, "statusReason", text);
      free(text);
      free(reason);
      free(to);
      res->item = som_strdup(i->id);
      res->status = som_strdup(status);
    }
    free(form);
    goto next;
  refuse:
    refused = 1;
    res->refused = 1;
    res->code = why.code;
    res->message = why.message;
    free(res->item);
    free(res->status);
    res->status = NULL;
    som_strlist_free(&res->confirm);
    som_strlist_init(&res->confirm);
    {
      const char *item = why.item != NULL ? why.item : o->item;
      res->item = item != NULL ? som_strdup(item) : NULL;
    }
  next:
    read_free(&rd);
  }
  som_strlist_free(&declared);
  if (refused) {
    spec_document_free(work);
    free(work);
    out->prm = NULL;
  } else {
    out->prm = work;
  }
  return 1;
}
