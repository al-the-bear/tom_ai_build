/* spec_major_baseline — the history reset at a major and the clarification
 * merge. A port of the Dart `spec_major_baseline.dart`; see
 * include/spec_major_baseline.h. */
#include "spec_major_baseline.h"

#include <ctype.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "spec_derive_fields.h"
#include "spec_document_markdown.h"
#include "spec_json_schema.h"
#include "spec_list_order_internal.h"
#include "spec_place.h"
#include "spec_reflection.h"
#include "spec_section_id.h"

/* ---- small helpers --------------------------------------------------------
 */

static SomJson *js_str_or_null(const char *s) {
  return s == NULL ? som_json_new_null() : som_json_new_str(s);
}

static char *dup_or_null(const char *s) {
  return s == NULL ? NULL : som_strdup(s);
}

/* `s` with leading and trailing white space removed. Owned. */
static char *trimmed(const char *s) {
  if (s == NULL)
    return som_strdup("");
  while (*s != '\0' && isspace((unsigned char)*s))
    s++;
  size_t n = strlen(s);
  while (n > 0 && isspace((unsigned char)s[n - 1]))
    n--;
  return som_strdup_n(s, n);
}

static int is_blank(const char *s) {
  if (s == NULL)
    return 1;
  for (; *s; s++) {
    if (!isspace((unsigned char)*s))
      return 0;
  }
  return 1;
}

static char *cat(const char *a, const char *b, const char *c) {
  SomBuf x;
  som_buf_init(&x);
  som_buf_puts(&x, a);
  som_buf_puts(&x, b);
  if (c != NULL)
    som_buf_puts(&x, c);
  return som_buf_take(&x);
}

/* The number of `seg` when it reads `^(.*)-(\d+)$`: 1 with `*stem_len` and
 * `*n` set. */
static int item_segment(const char *seg, size_t *stem_len, long long *n) {
  const char *dash = strrchr(seg, '-');
  if (dash == NULL || dash[1] == '\0' || !som_is_all_digits(dash + 1))
    return 0;
  *stem_len = (size_t)(dash - seg);
  *n = strtoll(dash + 1, NULL, 10);
  return 1;
}

/* Paths compared segment by segment, a list item's number numerically. */
static int by_document_order(const char *a, const char *b) {
  while (1) {
    const char *ea = strchr(a, '/'), *eb = strchr(b, '/');
    size_t la = ea ? (size_t)(ea - a) : strlen(a);
    size_t lb = eb ? (size_t)(eb - b) : strlen(b);
    if (la != lb || memcmp(a, b, la) != 0) {
      char *x = som_strdup_n(a, la), *y = som_strdup_n(b, lb);
      size_t sx, sy;
      long long nx, ny;
      int r;
      if (item_segment(x, &sx, &nx) && item_segment(y, &sy, &ny) && sx == sy &&
          memcmp(x, y, sx) == 0)
        r = nx < ny ? -1 : nx > ny ? 1 : 0;
      else
        r = strcmp(x, y) < 0 ? -1 : 1;
      free(x);
      free(y);
      return r;
    }
    if (ea == NULL || eb == NULL) {
      if (ea == NULL && eb == NULL)
        return 0;
      return ea == NULL ? -1 : 1;
    }
    a = ea + 1;
    b = eb + 1;
  }
}

/* Sorts `l` by document order (stable). */
static void sort_document_order(SomStrList *l) {
  for (size_t i = 1; i < l->len; i++) {
    char *x = l->items[i];
    size_t j = i;
    while (j > 0 && by_document_order(l->items[j - 1], x) > 0) {
      l->items[j] = l->items[j - 1];
      j--;
    }
    l->items[j] = x;
  }
}

/* The names of `docs` in byte order, as indexes. Owned array. */
static size_t *sorted_names(const SpecNamedDocument *docs, size_t n) {
  size_t *idx = malloc((n + 1) * sizeof(size_t));
  for (size_t i = 0; i < n; i++)
    idx[i] = i;
  for (size_t i = 1; i < n; i++) {
    size_t x = idx[i], j = i;
    while (j > 0 && strcmp(docs[idx[j - 1]].name, docs[x].name) > 0) {
      idx[j] = idx[j - 1];
      j--;
    }
    idx[j] = x;
  }
  return idx;
}

/* Whether `s` ends with `-<digits>`. */
static int ends_with_number(const char *s) {
  size_t a;
  long long b;
  return item_segment(s, &a, &b);
}

/* ---- the public helpers -----------------------------------------------------
 */

char *spec_baseline_entry_id(long long major) {
  char buf[64];
  snprintf(buf, sizeof buf, "%s%lld", SPEC_BASELINE_ENTRY_STEM, major);
  return som_strdup(buf);
}

int spec_release_major_of(const char *version, long long *out) {
  if (version == NULL)
    return 0;
  const char *p = version;
  while (*p != '\0' && isspace((unsigned char)*p))
    p++;
  if (!isdigit((unsigned char)*p))
    return 0;
  *out = strtoll(p, NULL, 10);
  return 1;
}

static const SpecRoot *root_of(const SpecModel *model,
                               const SpecDocument *doc) {
  char *err = NULL;
  const SpecRoot *r = spec_document_root_to_export(model, doc, NULL, &err);
  free(err);
  return r;
}

char *spec_revision_list_path(const SpecModel *model, const SpecDocument *doc) {
  const SpecRoot *root = root_of(model, doc);
  if (root == NULL)
    return NULL;
  SpecReflection refl = spec_reflection_make(model);
  SpecSectionPositionList ps;
  spec_section_positions(&refl, root->type, &ps);
  char *out = NULL;
  for (size_t i = 0; i < ps.len && out == NULL; i++) {
    const SpecSectionPosition *p = &ps.items[i];
    if (!p->is_member || p->member == NULL ||
        strcmp(p->member->kind, "list") != 0)
      continue;
    if (strstr(p->path, "-*") != NULL)
      continue;
    const SpecClass *c =
        spec_reflection_class_named(&refl, p->member->element_type);
    if (c == NULL || c->section_id == NULL ||
        strcmp(c->section_id, "RVENT") != 0)
      continue;
    out = som_strdup(p->path);
  }
  spec_section_position_list_free(&ps);
  return out;
}

/* The path of the document header (`DOCHD`) of `root`; NULL without. */
static char *header_path(const SpecModel *model, const SpecRoot *root) {
  SpecReflection refl = spec_reflection_make(model);
  SpecSectionPositionList ps;
  spec_section_positions(&refl, root->type, &ps);
  char *out = NULL;
  for (size_t i = 0; i < ps.len && out == NULL; i++) {
    const SpecSectionPosition *p = &ps.items[i];
    if (p->is_member || strstr(p->path, "-*") != NULL)
      continue;
    const SpecClass *c = spec_reflection_class_named(&refl, p->class_name);
    if (c != NULL && c->section_id != NULL &&
        strcmp(c->section_id, "DOCHD") == 0)
      out = som_strdup(p->path);
  }
  spec_section_position_list_free(&ps);
  return out;
}

char *spec_item_id_of(const SpecDocument *doc, const char *item_path) {
  const char *stored = spec_document_item_section_id(doc, item_path);
  if (stored != NULL)
    return som_strdup(stored);
  const char *slash = strrchr(item_path, '/');
  const char *last = slash == NULL ? item_path : slash + 1;
  size_t stem_len;
  long long n;
  if (!item_segment(last, &stem_len, &n))
    return som_strdup(last);
  char *list = som_strdup_n(last, stem_len);
  char *pattern = NULL;
  if (stem_len >= 4 && strcmp(list + stem_len - 4, "-LST") == 0) {
    char *head = som_strdup_n(list, stem_len - 3);
    pattern = cat(head, "xxx", NULL);
    free(head);
  }
  char *id = spec_effective_list_item_section_id(NULL, pattern, n, list);
  free(pattern);
  free(list);
  return id;
}

/* ---- names
 * -------------------------------------------------------------------- */

static const char *const kRefusalNames[] = {
    "releaseReleased", "notMajor", "previousNotReleased", "previousNoTag",
    "unreachableRevision"};

const char *
spec_major_baseline_refusal_code_name(SpecMajorBaselineRefusalCode c) {
  return kRefusalNames[c];
}

static const char *const kStatusNames[] = {"written", "unchanged",
                                           "noRevisionHistory"};

const char *spec_baseline_status_name(SpecBaselineStatus s) {
  return kStatusNames[s];
}

/* ---- the baseline
 * ------------------------------------------------------------- */

static void dropped_free(SpecDroppedRevision *d) {
  free(d->document);
  free(d->path);
  free(d->id);
  free(d->version);
  free(d->date);
  free(d->change_id);
}

static void dropped_copy(SpecDroppedRevision *dst,
                         const SpecDroppedRevision *src) {
  dst->document = dup_or_null(src->document);
  dst->path = dup_or_null(src->path);
  dst->id = dup_or_null(src->id);
  dst->version = dup_or_null(src->version);
  dst->date = dup_or_null(src->date);
  dst->change_id = dup_or_null(src->change_id);
  dst->reachable = src->reachable;
}

SomJson *spec_dropped_revision_to_json(const SpecDroppedRevision *d) {
  SomJson *o = som_json_new_object();
  som_json_object_put(o, "document", som_json_new_str(d->document));
  som_json_object_put(o, "path", som_json_new_str(d->path));
  som_json_object_put(o, "id", som_json_new_str(d->id));
  som_json_object_put(o, "version", js_str_or_null(d->version));
  som_json_object_put(o, "date", js_str_or_null(d->date));
  som_json_object_put(o, "changeId", js_str_or_null(d->change_id));
  som_json_object_put(o, "reachable", som_json_new_bool(d->reachable));
  return o;
}

void spec_major_baseline_refusal_free(SpecMajorBaselineRefusal *r) {
  if (r == NULL)
    return;
  free(r->message);
  free(r->concerns);
  for (size_t i = 0; i < r->entries_len; i++)
    dropped_free(&r->entries[i]);
  free(r->entries);
  memset(r, 0, sizeof *r);
}

SomJson *
spec_major_baseline_refusal_to_json(const SpecMajorBaselineRefusal *r) {
  SomJson *o = som_json_new_object();
  som_json_object_put(
      o, "code",
      som_json_new_str(spec_major_baseline_refusal_code_name(r->code)));
  som_json_object_put(o, "concerns", js_str_or_null(r->concerns));
  som_json_object_put(o, "message", som_json_new_str(r->message));
  SomJson *a = som_json_new_array();
  for (size_t i = 0; i < r->entries_len; i++)
    som_json_array_push(a, spec_dropped_revision_to_json(&r->entries[i]));
  som_json_object_put(o, "entries", a);
  return o;
}

void spec_major_baseline_free(SpecMajorBaseline *b) {
  if (b == NULL)
    return;
  free(b->release);
  free(b->previous);
  free(b->tag);
  free(b->delivery_record);
  free(b->entry_id);
  free(b->version);
  free(b->date);
  free(b->summary);
  free(b->change_id);
  for (size_t i = 0; i < b->documents_len; i++) {
    SpecBaselineDocument *d = &b->documents[i];
    free(d->name);
    free(d->list);
    free(d->entry);
    free(d->author);
    for (size_t k = 0; k < d->dropped_len; k++)
      dropped_free(&d->dropped[k]);
    free(d->dropped);
    if (d->written != NULL) {
      spec_document_free(d->written);
      free(d->written);
    }
  }
  free(b->documents);
  memset(b, 0, sizeof *b);
}

SomJson *spec_major_baseline_to_json(const SpecMajorBaseline *b) {
  SomJson *o = som_json_new_object();
  som_json_object_put(o, "major", som_json_new_int(b->major));
  som_json_object_put(o, "release", som_json_new_str(b->release));
  som_json_object_put(o, "previous", som_json_new_str(b->previous));
  som_json_object_put(o, "tag", som_json_new_str(b->tag));
  som_json_object_put(o, "deliveryRecord",
                      som_json_new_str(b->delivery_record));
  SomJson *e = som_json_new_object();
  som_json_object_put(e, "id", som_json_new_str(b->entry_id));
  som_json_object_put(e, "version", som_json_new_str(b->version));
  som_json_object_put(e, "date", som_json_new_str(b->date));
  som_json_object_put(e, "summary", som_json_new_str(b->summary));
  som_json_object_put(e, "changeId", som_json_new_str(b->change_id));
  som_json_object_put(o, "entry", e);
  SomJson *a = som_json_new_array();
  for (size_t i = 0; i < b->documents_len; i++) {
    const SpecBaselineDocument *d = &b->documents[i];
    SomJson *x = som_json_new_object();
    som_json_object_put(x, "name", som_json_new_str(d->name));
    som_json_object_put(x, "status",
                        som_json_new_str(spec_baseline_status_name(d->status)));
    som_json_object_put(x, "list", js_str_or_null(d->list));
    som_json_object_put(x, "entry", js_str_or_null(d->entry));
    som_json_object_put(x, "author", js_str_or_null(d->author));
    SomJson *dr = som_json_new_array();
    for (size_t k = 0; k < d->dropped_len; k++)
      som_json_array_push(dr, spec_dropped_revision_to_json(&d->dropped[k]));
    som_json_object_put(x, "dropped", dr);
    som_json_array_push(a, x);
  }
  som_json_object_put(o, "documents", a);
  return o;
}

static int refuse_mb(SpecMajorBaselineRefusal *r,
                     SpecMajorBaselineRefusalCode code, char *message,
                     const char *concerns) {
  if (r != NULL) {
    memset(r, 0, sizeof *r);
    r->code = code;
    r->message = message;
    r->concerns = dup_or_null(concerns);
  } else {
    free(message);
  }
  return 0;
}

/* A form field of `item`'s content: NULL when absent or empty. */
static const char *entry_field(const SpecDocument *doc, const char *item,
                               const char *f) {
  char *form = cat(item, "/content", NULL);
  const char *v = spec_document_form_field(doc, form, f);
  free(form);
  return v == NULL || v[0] == '\0' ? NULL : v;
}

typedef struct {
  char *list; /* NULL: no revision history */
  SpecDroppedRevision *dropped;
  size_t dropped_len;
  int done;
} Plan;

int spec_major_baseline(const SpecModel *model,
                        const SpecNamedDocument *documents,
                        size_t documents_len, const SpecReleasePart *release,
                        const SpecReleasePart *previous,
                        SpecRevisionReachable reachable, void *reachable_ctx,
                        const char *delivery_record, const char *date,
                        const char *author, SpecMajorBaseline *out,
                        SpecMajorBaselineRefusal *refusal) {
  memset(out, 0, sizeof *out);
  const char *version = release->version ? release->version : "";
  SomBuf m;
  som_buf_init(&m);
  if (release->status != NULL && strcmp(release->status, "released") == 0) {
    som_buf_puts(&m, "the release ");
    som_buf_puts(&m, version);
    som_buf_puts(&m, " is released; its history is final");
    return refuse_mb(refusal, SPEC_MAJOR_BASELINE_RELEASE_RELEASED,
                     som_buf_take(&m), version);
  }
  long long major = 0;
  int has_major = spec_release_major_of(version, &major);
  if (release->kind == NULL || strcmp(release->kind, "major") != 0 ||
      !has_major) {
    som_buf_puts(&m, "the release ");
    som_buf_puts(&m, version);
    som_buf_puts(&m, " is of kind ");
    som_buf_puts(&m, release->kind ? release->kind : "(none)");
    som_buf_puts(&m, ", not major: only a major starts clean");
    return refuse_mb(refusal, SPEC_MAJOR_BASELINE_NOT_MAJOR, som_buf_take(&m),
                     version);
  }
  const char *prev = previous->version ? previous->version : "";
  if (previous->status == NULL || strcmp(previous->status, "released") != 0) {
    som_buf_puts(&m, "the previous release ");
    som_buf_puts(&m, prev);
    som_buf_puts(&m, " is ");
    som_buf_puts(&m, previous->status ? previous->status : "without a status");
    som_buf_puts(&m, ", not released");
    return refuse_mb(refusal, SPEC_MAJOR_BASELINE_PREVIOUS_NOT_RELEASED,
                     som_buf_take(&m), prev);
  }
  char *tag = trimmed(previous->tag);
  if (tag[0] == '\0') {
    free(tag);
    som_buf_puts(&m, "the previous release ");
    som_buf_puts(&m, prev);
    som_buf_puts(&m, " has no tag: the dropped entries are confirmed at it");
    return refuse_mb(refusal, SPEC_MAJOR_BASELINE_PREVIOUS_NO_TAG,
                     som_buf_take(&m), prev);
  }

  char *entry_id = spec_baseline_entry_id(major);
  long long prev_major = 0;
  char pm[32];
  if (spec_release_major_of(prev, &prev_major))
    snprintf(pm, sizeof pm, "%lld", prev_major);
  else
    snprintf(pm, sizeof pm, "?");
  char mj[32];
  snprintf(mj, sizeof mj, "%lld", major);
  som_buf_puts(&m, "Baseline of major ");
  som_buf_puts(&m, mj);
  som_buf_puts(&m, ": it starts from ");
  som_buf_puts(&m, prev);
  som_buf_puts(&m, " (tag ");
  som_buf_puts(&m, tag);
  som_buf_puts(&m, "). The delivery record of major ");
  som_buf_puts(&m, pm);
  som_buf_puts(&m, ": ");
  som_buf_puts(&m, delivery_record);
  som_buf_puts(&m, ". The revision entries of major ");
  som_buf_puts(&m, pm);
  som_buf_puts(&m, " are kept in git at ");
  som_buf_puts(&m, tag);
  som_buf_puts(&m, ".");
  char *summary = som_buf_take(&m);

  size_t *names = sorted_names(documents, documents_len);
  Plan *plans = calloc(documents_len + 1, sizeof(Plan));
  SpecDroppedRevision **unreachable = calloc(1, sizeof(SpecDroppedRevision *));
  size_t unreachable_len = 0;
  for (size_t ni = 0; ni < documents_len; ni++) {
    const SpecNamedDocument *nd = &documents[names[ni]];
    const SpecDocument *doc = nd->document;
    Plan *plan = &plans[names[ni]];
    plan->list = spec_revision_list_path(model, doc);
    if (plan->list == NULL)
      continue;
    const SomStrList *items = spec_document_list_items(doc, plan->list);
    size_t n_items = items == NULL ? 0 : items->len;
    for (size_t i = 0; i < n_items && !plan->done; i++) {
      char *id = spec_item_id_of(doc, items->items[i]);
      plan->done = strcmp(id, entry_id) == 0;
      free(id);
    }
    if (plan->done)
      continue;
    plan->dropped = calloc(n_items + 1, sizeof(SpecDroppedRevision));
    for (size_t i = 0; i < n_items; i++) {
      const char *item = items->items[i];
      const char *cf = entry_field(doc, item, "changeId");
      char *change = cf == NULL ? NULL : trimmed(cf);
      int ok = change != NULL && change[0] != '\0' &&
               reachable(reachable_ctx, change);
      SpecDroppedRevision *d = &plan->dropped[plan->dropped_len++];
      d->document = som_strdup(nd->name);
      d->path = som_strdup(item);
      d->id = spec_item_id_of(doc, item);
      d->version = dup_or_null(entry_field(doc, item, "version"));
      d->date = dup_or_null(entry_field(doc, item, "date"));
      d->change_id = change;
      d->reachable = ok;
      if (!ok) {
        unreachable = realloc(unreachable, (unreachable_len + 1) *
                                               sizeof(SpecDroppedRevision *));
        unreachable[unreachable_len++] = d;
      }
    }
  }
  int ok = 1;
  if (unreachable_len > 0) {
    ok = 0;
    SomBuf u;
    som_buf_init(&u);
    som_buf_puti(&u, (long long)unreachable_len);
    som_buf_puts(&u, unreachable_len == 1 ? " revision entry is"
                                          : " revision entries are");
    som_buf_puts(&u, " not reachable at ");
    som_buf_puts(&u, tag);
    som_buf_puts(&u, ": ");
    for (size_t i = 0; i < unreachable_len; i++) {
      const SpecDroppedRevision *d = unreachable[i];
      if (i > 0)
        som_buf_puts(&u, ", ");
      som_buf_puts(&u, d->document);
      som_buf_putc(&u, ' ');
      som_buf_puts(&u, d->id);
      som_buf_puts(&u, " (");
      som_buf_puts(&u, d->change_id ? d->change_id : "no revision");
      som_buf_putc(&u, ')');
    }
    refuse_mb(refusal, SPEC_MAJOR_BASELINE_UNREACHABLE_REVISION,
              som_buf_take(&u), tag);
    if (refusal != NULL) {
      refusal->entries =
          calloc(unreachable_len + 1, sizeof(SpecDroppedRevision));
      refusal->entries_len = unreachable_len;
      for (size_t i = 0; i < unreachable_len; i++)
        dropped_copy(&refusal->entries[i], unreachable[i]);
    }
    goto cleanup;
  }

  out->documents = calloc(documents_len + 1, sizeof(SpecBaselineDocument));
  for (size_t ni = 0; ni < documents_len; ni++) {
    const SpecNamedDocument *nd = &documents[names[ni]];
    const SpecDocument *doc = nd->document;
    Plan *plan = &plans[names[ni]];
    SpecBaselineDocument *res = &out->documents[out->documents_len++];
    res->name = som_strdup(nd->name);
    if (plan->list == NULL) {
      res->status = SPEC_BASELINE_NO_REVISION_HISTORY;
      continue;
    }
    res->list = som_strdup(plan->list);
    if (plan->done) {
      const SomStrList *items = spec_document_list_items(doc, plan->list);
      for (size_t i = 0; items != NULL && i < items->len; i++) {
        char *id = spec_item_id_of(doc, items->items[i]);
        int hit = strcmp(id, entry_id) == 0;
        free(id);
        if (hit) {
          res->entry = som_strdup(items->items[i]);
          break;
        }
      }
      res->status = SPEC_BASELINE_UNCHANGED;
      char *form = cat(res->entry, "/content", NULL);
      res->author = dup_or_null(spec_document_form_field(doc, form, "author"));
      free(form);
      continue;
    }
    SpecDocument *copy = calloc(1, sizeof(SpecDocument));
    spec_document_copy(copy, doc);
    const char *newest = NULL;
    if (plan->dropped_len > 0) {
      char *form =
          cat(plan->dropped[plan->dropped_len - 1].path, "/content", NULL);
      newest = spec_document_form_field(copy, form, "author");
      free(form);
    }
    char *by = !is_blank(author)   ? trimmed(author)
               : !is_blank(newest) ? trimmed(newest)
                                   : som_strdup("release_master");
    for (size_t i = 0; i < plan->dropped_len; i++)
      spec_document_remove_list_item(copy, plan->dropped[i].path);
    char *entry = spec_document_add_list_item_with_section_id(copy, plan->list,
                                                              entry_id, NULL);
    char *form = cat(entry, "/content", NULL);
    const char *fields[5][2] = {{"version", version},
                                {"date", date},
                                {"author", by},
                                {"summary", summary},
                                {"changeId", tag}};
    for (int f = 0; f < 5; f++)
      spec_document_set_form_field(copy, form, fields[f][0], fields[f][1]);
    free(form);
    SomMap renamed;
    spec_list_renumber(model, copy, NULL, NULL, &renamed);
    char *moved = spec_list_renamed_path(&renamed, entry);
    free(entry);
    entry = moved;
    som_map_free(&renamed);
    const SpecRoot *root = root_of(model, copy);
    char *header = root == NULL ? NULL : header_path(model, root);
    if (header != NULL) {
      SomStrList scope;
      som_strlist_init(&scope);
      som_strlist_push_copy(&scope, header);
      SpecDeriveOptions opts;
      memset(&opts, 0, sizeof opts);
      opts.scope = &scope;
      SpecDeriveResult dr;
      spec_derive_fields(model, copy, &opts, &dr);
      spec_derive_result_free(&dr);
      som_strlist_free(&scope);
      free(header);
    }
    res->status = SPEC_BASELINE_WRITTEN;
    res->entry = entry;
    res->author = by;
    res->written = copy;
    res->dropped = plan->dropped;
    res->dropped_len = plan->dropped_len;
    plan->dropped = NULL;
    plan->dropped_len = 0;
  }
  out->major = major;
  out->release = som_strdup(version);
  out->previous = som_strdup(prev);
  out->tag = som_strdup(tag);
  out->delivery_record = som_strdup(delivery_record);
  out->entry_id = som_strdup(entry_id);
  out->version = som_strdup(version);
  out->date = som_strdup(date);
  out->summary = som_strdup(summary);
  out->change_id = som_strdup(tag);

cleanup:
  for (size_t i = 0; i < documents_len; i++) {
    free(plans[i].list);
    for (size_t k = 0; k < plans[i].dropped_len; k++)
      dropped_free(&plans[i].dropped[k]);
    free(plans[i].dropped);
  }
  free(plans);
  free(unreachable);
  free(names);
  free(summary);
  free(entry_id);
  free(tag);
  return ok;
}

/* ---- the clarification merge
 * -------------------------------------------------- */

/* A value as Dart's string interpolation prints it, `dflt` for null. */
static char *dart_text(const SomJson *v, const char *dflt) {
  if (v == NULL || v->type == SOM_JSON_NULL)
    return som_strdup(dflt);
  if (v->type == SOM_JSON_STR)
    return som_strdup(v->as.str);
  if (v->type == SOM_JSON_BOOL)
    return som_strdup(v->as.boolean ? "true" : "false");
  return spec_json_encode(v);
}

void spec_test_mappings_of_backlinks(const SomJson *backlinks,
                                     SpecImpactTestMappingList *out) {
  out->items = NULL;
  out->len = 0;
  const SomJson *decls = som_json_get(backlinks, "declarations");
  size_t n =
      decls != NULL && decls->type == SOM_JSON_ARRAY ? decls->as.array.len : 0;
  out->items = calloc(n + 1, sizeof(SpecImpactTestMapping));
  for (size_t i = 0; i < n; i++) {
    const SomJson *d = decls->as.array.items[i];
    if (d->type != SOM_JSON_OBJECT)
      continue;
    SomStrList sections;
    som_strlist_init(&sections);
    const SomJson *ds = som_json_get(d, "docSpec");
    for (size_t k = 0;
         ds != NULL && ds->type == SOM_JSON_ARRAY && k < ds->as.array.len;
         k++) {
      const SomJson *t = som_json_get(ds->as.array.items[k], "token");
      if (ds->as.array.items[k]->type == SOM_JSON_OBJECT && t != NULL &&
          t->type == SOM_JSON_STR)
        som_strlist_push_copy(&sections, t->as.str);
    }
    const SomJson *ts = som_json_get(d, "tokens");
    for (size_t k = 0;
         ts != NULL && ts->type == SOM_JSON_ARRAY && k < ts->as.array.len;
         k++) {
      const SomJson *t = ts->as.array.items[k];
      if (t->type == SOM_JSON_STR &&
          !som_strlist_contains(&sections, t->as.str))
        som_strlist_push_copy(&sections, t->as.str);
    }
    if (sections.len == 0) {
      som_strlist_free(&sections);
      continue;
    }
    char *p = dart_text(som_json_get(d, "package"), "");
    char *f = dart_text(som_json_get(d, "file"), "");
    char *nm = dart_text(som_json_get(d, "name"), "");
    SomBuf b;
    som_buf_init(&b);
    som_buf_puts(&b, p);
    som_buf_putc(&b, '/');
    som_buf_puts(&b, f);
    som_buf_putc(&b, '#');
    som_buf_puts(&b, nm);
    free(p);
    free(f);
    free(nm);
    out->items[out->len].test = som_buf_take(&b);
    out->items[out->len].sections = sections;
    out->len++;
  }
}

static int maps_test(const SpecImpactTestMapping *t, const char *path,
                     const char *section_id) {
  size_t pl = strlen(path);
  for (size_t i = 0; i < t->sections.len; i++) {
    const char *s = t->sections.items[i];
    if (strcmp(s, section_id) == 0 || strcmp(s, path) == 0 ||
        (strncmp(s, path, pl) == 0 && s[pl] == '/'))
      return 1;
  }
  return 0;
}

/* Whether `seg` ends with `-LST-<digits>`. */
static int is_lst_item(const char *seg) {
  size_t stem;
  long long n;
  if (!item_segment(seg, &stem, &n))
    return 0;
  return stem >= 4 && strncmp(seg + stem - 4, "-LST", 4) == 0;
}

/* The item a clarification at `item_path` belongs to: the nearest list item
 * above its list, else the root. Owned. */
static char *owner_of(const char *item_path) {
  SomStrList segs;
  som_strlist_init(&segs);
  const char *s = item_path;
  while (1) {
    const char *slash = strchr(s, '/');
    som_strlist_push(&segs,
                     som_strdup_n(s, slash ? (size_t)(slash - s) : strlen(s)));
    if (slash == NULL)
      break;
    s = slash + 1;
  }
  char *out = NULL;
  for (size_t i = segs.len >= 2 ? segs.len - 2 : 0; i > 0; i--) {
    if (is_lst_item(segs.items[i])) {
      SomBuf b;
      som_buf_init(&b);
      for (size_t k = 0; k <= i; k++) {
        if (k > 0)
          som_buf_putc(&b, '/');
        som_buf_puts(&b, segs.items[k]);
      }
      out = som_buf_take(&b);
      break;
    }
  }
  if (out == NULL)
    out = som_strdup(segs.items[0]);
  som_strlist_free(&segs);
  return out;
}

/* The form of `form_path` as a JSON object, fields sorted, empty dropped. */
static SomJson *form_of(const SpecDocument *doc, const char *form_path) {
  SomStrList names;
  spec_document_form_field_names(doc, form_path, &names);
  for (size_t i = 1; i < names.len; i++) {
    char *x = names.items[i];
    size_t j = i;
    while (j > 0 && strcmp(names.items[j - 1], x) > 0) {
      names.items[j] = names.items[j - 1];
      j--;
    }
    names.items[j] = x;
  }
  SomJson *o = som_json_new_object();
  for (size_t i = 0; i < names.len; i++) {
    const char *v = spec_document_form_field(doc, form_path, names.items[i]);
    if (v != NULL && v[0] != '\0')
      som_json_object_put(o, names.items[i], som_json_new_str(v));
  }
  som_strlist_free(&names);
  return o;
}

static SomJson *main_text_of(const SpecDocument *doc, const char *item) {
  char *form = cat(item, "/content", NULL);
  SomJson *o = form_of(doc, form);
  if (o->as.object.len == 0) {
    const char *text = spec_document_content(doc, form);
    if (text != NULL && text[0] != '\0')
      som_json_object_put(o, "content", som_json_new_str(text));
  }
  free(form);
  return o;
}

/* The kind of a clarification at `path`. Owned. */
static char *kind_of(const char *path) {
  const char *slash = strrchr(path, '/');
  const char *last = slash ? slash + 1 : path;
  size_t n = strlen(last);
  if (is_lst_item(last)) {
    size_t stem;
    long long k;
    item_segment(last, &stem, &k);
    n = stem - 4;
  }
  const char *dash = memchr(last, '-', n);
  size_t sl = dash ? (size_t)(dash - last) : n;
  char *stem = som_strdup_n(last, sl);
  const char *kind = NULL;
  if (strcmp(stem, "FACRIT") == 0 || strcmp(stem, "ACCRI") == 0)
    kind = "criterion";
  else if (strcmp(stem, "FAEXM") == 0 || strcmp(stem, "RULEX") == 0)
    kind = "example";
  if (kind != NULL) {
    free(stem);
    return som_strdup(kind);
  }
  return stem;
}

/* Every clarification of `doc`, grouped by the item it belongs to, in
 * document order: `owners` the keys in insertion order, `groups[i]` a JSON
 * array of clarification objects. */
typedef struct {
  SomStrList owners;
  SomJson **groups;
} ClarificationsBy;

static void clarifications_of(const SpecDocument *doc,
                              const SpecImpactTestMappingList *tests,
                              ClarificationsBy *out) {
  som_strlist_init(&out->owners);
  out->groups = NULL;
  SomStrList forms;
  spec_document_form_paths(doc, &forms);
  sort_document_order(&forms);
  for (size_t i = 0; i < forms.len; i++) {
    const char *form = forms.items[i];
    size_t fl = strlen(form);
    if (fl < 8 || strcmp(form + fl - 8, "/content") != 0)
      continue;
    char *origin = trimmed(spec_document_form_field(doc, form, "origin"));
    if (origin[0] == '\0') {
      free(origin);
      continue;
    }
    char *item = som_strdup_n(form, fl - 8);
    if (!ends_with_number(item)) {
      free(item);
      free(origin);
      continue;
    }
    char *id = spec_item_id_of(doc, item);
    char *owner = owner_of(item);
    size_t g = 0;
    for (; g < out->owners.len; g++) {
      if (strcmp(out->owners.items[g], owner) == 0)
        break;
    }
    if (g == out->owners.len) {
      som_strlist_push(&out->owners, owner);
      out->groups = realloc(out->groups, out->owners.len * sizeof(SomJson *));
      out->groups[g] = som_json_new_array();
    } else {
      free(owner);
    }
    SomJson *c = som_json_new_object();
    som_json_object_put(c, "sectionId", som_json_new_str(id));
    som_json_object_put(c, "path", som_json_new_str(item));
    char *kind = kind_of(item);
    som_json_object_put(c, "kind", som_json_new_str(kind));
    free(kind);
    som_json_object_put(c, "origin", som_json_new_str(origin));
    som_json_object_put(c, "fields", form_of(doc, form));
    SomJson *ts = som_json_new_array();
    for (size_t t = 0; tests != NULL && t < tests->len; t++) {
      if (maps_test(&tests->items[t], item, id))
        som_json_array_push(ts, som_json_new_str(tests->items[t].test));
    }
    som_json_object_put(c, "tests", ts);
    som_json_object_put(c, "decision", som_json_new_str("fold"));
    som_json_object_put(c, "reason", som_json_new_str(""));
    som_json_array_push(out->groups[g], c);
    free(id);
    free(item);
    free(origin);
  }
  som_strlist_free(&forms);
}

SomJson *spec_clarification_worklist(const SpecNamedDocument *documents,
                                     size_t documents_len,
                                     const SpecImpactTestMappingList *tests,
                                     const char *change_item) {
  SomJson *items = som_json_new_array();
  size_t *names = sorted_names(documents, documents_len);
  for (size_t ni = 0; ni < documents_len; ni++) {
    const SpecNamedDocument *nd = &documents[names[ni]];
    const SpecDocument *doc = nd->document;
    ClarificationsBy by;
    clarifications_of(doc, tests, &by);
    SomStrList owners;
    som_strlist_init(&owners);
    som_strlist_copy(&owners, &by.owners);
    sort_document_order(&owners);
    for (size_t o = 0; o < owners.len; o++) {
      const char *owner = owners.items[o];
      size_t g = 0;
      while (strcmp(by.owners.items[g], owner) != 0)
        g++;
      SomJson *cs = by.groups[g];
      by.groups[g] = NULL;
      /* The overlaps: same non-empty `when`, in first-seen order. */
      SomStrList whens;
      som_strlist_init(&whens);
      SomJson **byw = NULL;
      for (size_t k = 0; k < cs->as.array.len; k++) {
        const SomJson *c = cs->as.array.items[k];
        char *when = trimmed(
            som_json_as_str(som_json_get(som_json_get(c, "fields"), "when")));
        if (when[0] == '\0') {
          free(when);
          continue;
        }
        size_t w = 0;
        for (; w < whens.len; w++) {
          if (strcmp(whens.items[w], when) == 0)
            break;
        }
        if (w == whens.len) {
          som_strlist_push(&whens, when);
          byw = realloc(byw, whens.len * sizeof(SomJson *));
          byw[w] = som_json_new_array();
        } else {
          free(when);
        }
        som_json_array_push(byw[w],
                            som_json_clone(som_json_get(c, "sectionId")));
      }
      SomJson *overlaps = som_json_new_array();
      for (size_t w = 0; w < whens.len; w++) {
        if (byw[w]->as.array.len > 1)
          som_json_array_push(overlaps, byw[w]);
        else
          som_json_free(byw[w]);
      }
      free(byw);
      som_strlist_free(&whens);
      int is_root = strchr(owner, '/') == NULL;
      SomJson *it = som_json_new_object();
      som_json_object_put(it, "document", som_json_new_str(nd->name));
      som_json_object_put(it, "path", som_json_new_str(owner));
      char *sid = is_root ? som_strdup(owner) : spec_item_id_of(doc, owner);
      som_json_object_put(it, "sectionId", som_json_new_str(sid));
      free(sid);
      som_json_object_put(it, "headline",
                          js_str_or_null(spec_document_headline(doc, owner)));
      som_json_object_put(it, "mainText",
                          is_root ? som_json_new_object()
                                  : main_text_of(doc, owner));
      som_json_object_put(it, "clarifications", cs);
      som_json_object_put(it, "overlaps", overlaps);
      som_json_array_push(items, it);
    }
    som_strlist_free(&owners);
    for (size_t g = 0; g < by.owners.len; g++)
      som_json_free(by.groups[g]);
    free(by.groups);
    som_strlist_free(&by.owners);
  }
  free(names);
  SomJson *o = som_json_new_object();
  som_json_object_put(o, "format",
                      som_json_new_str(SPEC_CLARIFICATION_WORKLIST_FORMAT));
  som_json_object_put(
      o, "formatVersion",
      som_json_new_int(SPEC_CLARIFICATION_WORKLIST_FORMAT_VERSION));
  som_json_object_put(o, "changeItem", js_str_or_null(change_item));
  som_json_object_put(o, "items", items);
  return o;
}

static const char *const kFindingNames[] = {"clarificationTestUnmapped",
                                            "clarificationNotFolded"};

const char *
spec_clarification_finding_code_name(SpecClarificationFindingCode c) {
  return kFindingNames[c];
}

static const char *const kOutcomeNames[] = {"folded", "combined", "kept",
                                            "notFolded"};

const char *spec_clarification_outcome_name(SpecClarificationOutcome o) {
  return kOutcomeNames[o];
}

/* Every list item of a document by its section id (the first, in path
 * order): `ids[i]` -> `paths[i]`. */
typedef struct {
  SomStrList ids, paths;
} ItemsById;

static void items_by_id(const SpecDocument *doc, ItemsById *out) {
  som_strlist_init(&out->ids);
  som_strlist_init(&out->paths);
  SomStrList lists;
  spec_document_list_paths(doc, &lists);
  sort_document_order(&lists);
  for (size_t l = 0; l < lists.len; l++) {
    const SomStrList *items = spec_document_list_items(doc, lists.items[l]);
    for (size_t i = 0; items != NULL && i < items->len; i++) {
      char *id = spec_item_id_of(doc, items->items[i]);
      if (som_strlist_contains(&out->ids, id)) {
        free(id);
        continue;
      }
      som_strlist_push(&out->ids, id);
      som_strlist_push_copy(&out->paths, items->items[i]);
    }
  }
  som_strlist_free(&lists);
}

static const char *ib_get(const ItemsById *ib, const char *id) {
  for (size_t i = 0; ib != NULL && i < ib->ids.len; i++) {
    if (strcmp(ib->ids.items[i], id) == 0)
      return ib->paths.items[i];
  }
  return NULL;
}

static void add_clar_finding(SomJson *findings, SpecClarificationFindingCode c,
                             const char *document, const char *id,
                             const char *test, char *message) {
  SomJson *f = som_json_new_object();
  som_json_object_put(
      f, "code", som_json_new_str(spec_clarification_finding_code_name(c)));
  som_json_object_put(f, "document", som_json_new_str(document));
  som_json_object_put(f, "sectionId", som_json_new_str(id));
  som_json_object_put(f, "test", js_str_or_null(test));
  som_json_object_put(f, "message", som_json_new_str(message));
  free(message);
  som_json_array_push(findings, f);
}

static const SomJson *list_or_null(const SomJson *v) {
  return v != NULL && v->type == SOM_JSON_ARRAY ? v : NULL;
}

SomJson *spec_check_clarifications(const SpecNamedDocument *documents,
                                   size_t documents_len,
                                   const SomJson *worklist,
                                   const SpecImpactTestMappingList *tests) {
  SomJson *outcomes = som_json_new_array();
  SomJson *findings = som_json_new_array();
  ItemsById *index = calloc(documents_len + 1, sizeof(ItemsById));
  for (size_t d = 0; d < documents_len; d++)
    items_by_id(documents[d].document, &index[d]);

  const SomJson *items = list_or_null(som_json_get(worklist, "items"));
  for (size_t ii = 0; items != NULL && ii < items->as.array.len; ii++) {
    const SomJson *it = items->as.array.items[ii];
    if (it->type != SOM_JSON_OBJECT)
      continue;
    char *name = dart_text(som_json_get(it, "document"), "");
    const SpecDocument *doc = NULL;
    const ItemsById *ids = NULL;
    for (size_t d = 0; d < documents_len; d++) {
      if (strcmp(documents[d].name, name) == 0) {
        doc = documents[d].document;
        ids = &index[d];
      }
    }
    char *item_id = dart_text(som_json_get(it, "sectionId"), "");
    const char *item_path =
        strchr(item_id, '-') != NULL ? ib_get(ids, item_id) : item_id;
    const SomJson *before = som_json_get(it, "mainText");
    size_t before_len = before != NULL && before->type == SOM_JSON_OBJECT
                            ? before->as.object.len
                            : 0;
    int rewritten = 0;
    if (doc != NULL && item_path != NULL) {
      SomJson *after = strchr(item_path, '/') != NULL
                           ? main_text_of(doc, item_path)
                           : som_json_new_object();
      if (after->as.object.len != before_len) {
        rewritten = 1;
      } else {
        for (size_t k = 0; k < after->as.object.len && !rewritten; k++) {
          const SomJsonMember *mm = &after->as.object.members[k];
          const SomJson *bv =
              before_len > 0 ? som_json_get(before, mm->key) : NULL;
          if (bv == NULL) {
            rewritten = 1;
            continue;
          }
          char *bt = dart_text(bv, "null");
          rewritten = strcmp(bt, mm->value->as.str) != 0;
          free(bt);
        }
      }
      som_json_free(after);
    }
    /* The overlap groups, as strings. */
    const SomJson *ov = list_or_null(som_json_get(it, "overlaps"));
    size_t ng = ov == NULL ? 0 : ov->as.array.len;
    SomStrList *groups = calloc(ng + 1, sizeof(SomStrList));
    size_t groups_len = 0;
    for (size_t g = 0; g < ng; g++) {
      const SomJson *gl = ov->as.array.items[g];
      if (gl->type != SOM_JSON_ARRAY)
        continue;
      som_strlist_init(&groups[groups_len]);
      for (size_t k = 0; k < gl->as.array.len; k++)
        som_strlist_push(&groups[groups_len],
                         dart_text(gl->as.array.items[k], "null"));
      groups_len++;
    }

    const SomJson *cs = list_or_null(som_json_get(it, "clarifications"));
    for (size_t ci = 0; cs != NULL && ci < cs->as.array.len; ci++) {
      const SomJson *c = cs->as.array.items[ci];
      if (c->type != SOM_JSON_OBJECT)
        continue;
      char *id = dart_text(som_json_get(c, "sectionId"), "");
      char *o0 = dart_text(som_json_get(c, "origin"), "");
      char *origin = trimmed(o0);
      char *d0 = dart_text(som_json_get(c, "decision"), "fold");
      char *decision = trimmed(d0);
      char *r0 = dart_text(som_json_get(c, "reason"), "");
      char *reason = trimmed(r0);
      free(o0);
      free(d0);
      free(r0);

      const SomJson *tl = list_or_null(som_json_get(c, "tests"));
      for (size_t t = 0; tl != NULL && t < tl->as.array.len; t++) {
        char *test = dart_text(tl->as.array.items[t], "null");
        const SpecImpactTestMapping *mapping = NULL;
        for (size_t k = 0; tests != NULL && k < tests->len && !mapping; k++) {
          if (strcmp(tests->items[k].test, test) == 0)
            mapping = &tests->items[k];
        }
        int resolved = 0;
        for (size_t s = 0;
             mapping != NULL && s < mapping->sections.len && !resolved; s++) {
          const char *sec = mapping->sections.items[s];
          size_t sl = strlen(sec);
          for (size_t d = 0; d < documents_len && !resolved; d++) {
            const ItemsById *ib = &index[d];
            if (som_strlist_contains(&ib->ids, sec))
              resolved = 1;
            for (size_t k = 0; k < ib->paths.len && !resolved; k++) {
              const char *p = ib->paths.items[k];
              size_t pl = strlen(p);
              resolved =
                  strcmp(p, sec) == 0 ||
                  (sl > pl && strncmp(sec, p, pl) == 0 && sec[pl] == '/');
            }
          }
          for (size_t d = 0; d < documents_len && !resolved; d++)
            resolved =
                spec_document_has_values_under(documents[d].document, sec);
        }
        if (mapping == NULL || !resolved) {
          SomBuf b;
          som_buf_init(&b);
          som_buf_puts(&b, "the test ");
          som_buf_puts(&b, test);
          som_buf_puts(&b, " of ");
          som_buf_puts(&b, id);
          if (mapping == NULL) {
            som_buf_puts(&b, " is mapped to nothing any more");
          } else {
            char *j = som_strlist_join(&mapping->sections, ", ");
            som_buf_puts(&b, " is mapped to ");
            som_buf_puts(&b, j);
            som_buf_puts(&b, ", none of which the documents hold");
            free(j);
          }
          add_clar_finding(findings, SPEC_CLARIFICATION_TEST_UNMAPPED, name, id,
                           test, som_buf_take(&b));
        }
        free(test);
      }

      SpecClarificationOutcome outcome;
      SomBuf why;
      som_buf_init(&why);
      int has_why = 0;
      const char *at = ib_get(ids, id);
      if (strcmp(decision, "kept") == 0) {
        if (reason[0] == '\0') {
          outcome = SPEC_CLARIFICATION_OUTCOME_NOT_FOLDED;
          som_buf_puts(&why, id);
          som_buf_puts(&why, " is listed as kept without a reason");
          has_why = 1;
        } else {
          outcome = SPEC_CLARIFICATION_KEPT;
        }
      } else if (doc != NULL && at != NULL) {
        char *form = cat(at, "/content", NULL);
        char *now = trimmed(spec_document_form_field(doc, form, "origin"));
        free(form);
        if (strcmp(now, origin) != 0) {
          outcome = SPEC_CLARIFICATION_OUTCOME_NOT_FOLDED;
          som_buf_puts(&why, id);
          som_buf_puts(&why, " lost its origin ");
          som_buf_puts(&why, origin);
          som_buf_puts(&why, " (now ");
          som_buf_puts(&why, now[0] == '\0' ? "none" : now);
          som_buf_puts(&why, ")");
          has_why = 1;
        } else if (!rewritten) {
          outcome = SPEC_CLARIFICATION_OUTCOME_NOT_FOLDED;
          som_buf_puts(&why, "the main text of ");
          som_buf_puts(&why, item_id);
          som_buf_puts(&why, " is not rewritten around ");
          som_buf_puts(&why, id);
          som_buf_puts(&why, "; fold it, or list it as kept with a reason");
          has_why = 1;
        } else {
          outcome = SPEC_CLARIFICATION_FOLDED;
        }
        free(now);
      } else {
        int combined = 0;
        for (size_t g = 0; g < groups_len && !combined; g++) {
          if (!som_strlist_contains(&groups[g], id))
            continue;
          for (size_t k = 0; k < groups[g].len && !combined; k++) {
            const char *p = ib_get(ids, groups[g].items[k]);
            if (doc == NULL || p == NULL)
              continue;
            char *form = cat(p, "/content", NULL);
            combined = !is_blank(spec_document_form_field(doc, form, "origin"));
            free(form);
          }
        }
        if (combined) {
          outcome = SPEC_CLARIFICATION_COMBINED;
        } else {
          outcome = SPEC_CLARIFICATION_OUTCOME_NOT_FOLDED;
          som_buf_puts(&why, id);
          som_buf_puts(&why, " is gone, and no overlapping clarification it "
                             "was combined into is kept");
          has_why = 1;
        }
      }
      SomJson *oc = som_json_new_object();
      som_json_object_put(oc, "document", som_json_new_str(name));
      som_json_object_put(oc, "sectionId", som_json_new_str(id));
      som_json_object_put(
          oc, "outcome",
          som_json_new_str(spec_clarification_outcome_name(outcome)));
      som_json_array_push(outcomes, oc);
      if (has_why)
        add_clar_finding(findings, SPEC_CLARIFICATION_NOT_FOLDED, name, id,
                         NULL, som_buf_take(&why));
      else
        som_buf_free(&why);
      free(id);
      free(origin);
      free(decision);
      free(reason);
    }
    for (size_t g = 0; g < groups_len; g++)
      som_strlist_free(&groups[g]);
    free(groups);
    free(name);
    free(item_id);
  }
  for (size_t d = 0; d < documents_len; d++) {
    som_strlist_free(&index[d].ids);
    som_strlist_free(&index[d].paths);
  }
  free(index);
  SomJson *o = som_json_new_object();
  som_json_object_put(o, "clarifications", outcomes);
  som_json_object_put(o, "findings", findings);
  return o;
}
