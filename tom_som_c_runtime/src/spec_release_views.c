/* spec_release_views — release views, notes and traces. A port of the Dart
 * `spec_release_views.dart`; see include/spec_release_views.h. */
#include "spec_release_views.h"

#include <ctype.h>
#include <stdlib.h>
#include <string.h>

#include "spec_major_baseline.h"

/* ---- shared helpers --------------------------------------------------------
 */

const char *const SPEC_RELEASE_VIEW_EXCLUDED_STATUSES[] = {"dropped", "moved"};

const char *const SPEC_TRACE_STRIP_COLUMNS[] = {
    "specified", "codeSpecs", "test", "implemented", "verified"};

static const char *const kLaterNames[] = {"marked", "omitted"};
static const char *const kViewStateNames[] = {"release", "later", "deferred"};
static const char *const kTraceStateNames[] = {"yes", "no", "notApplicable",
                                               "notAvailable"};

const char *spec_release_view_later_name(SpecReleaseViewLater l) {
  return kLaterNames[l];
}

int spec_release_view_later_from_name(const char *name,
                                      SpecReleaseViewLater *out) {
  for (int i = 0; i < 2; i++) {
    if (name != NULL && strcmp(kLaterNames[i], name) == 0) {
      *out = (SpecReleaseViewLater)i;
      return 1;
    }
  }
  return 0;
}

const char *spec_release_view_state_name(SpecReleaseViewState s) {
  return kViewStateNames[s];
}

const char *spec_trace_state_name(SpecTraceState s) {
  return kTraceStateNames[s];
}

static SomJson *js_str_or_null(const char *s) {
  return s == NULL ? som_json_new_null() : som_json_new_str(s);
}

static SomJson *js_strs(const SomStrList *l) {
  SomJson *a = som_json_new_array();
  for (size_t i = 0; i < l->len; i++)
    som_json_array_push(a, som_json_new_str(l->items[i]));
  return a;
}

/* Whether `path` is `at` or below it; below a list are its items. */
static int at_or_below(const char *path, const char *at) {
  size_t n = strlen(at);
  if (strncmp(path, at, n) != 0)
    return 0;
  if (path[n] == '\0' || path[n] == '/')
    return 1;
  if (path[n] != '-')
    return 0;
  const char *p = path + n + 1;
  if (!isdigit((unsigned char)*p))
    return 0;
  while (isdigit((unsigned char)*p))
    p++;
  return *p == '\0' || *p == '/';
}

/* `v` split at commas, each trimmed, empty ones dropped. */
static void split_list(const char *v, SomStrList *out) {
  som_strlist_init(out);
  if (v == NULL)
    return;
  const char *s = v;
  while (1) {
    const char *comma = strchr(s, ',');
    size_t n = comma ? (size_t)(comma - s) : strlen(s);
    const char *a = s;
    while (n > 0 && isspace((unsigned char)*a)) {
      a++;
      n--;
    }
    while (n > 0 && isspace((unsigned char)a[n - 1]))
      n--;
    if (n > 0)
      som_strlist_push(out, som_strdup_n(a, n));
    if (comma == NULL)
      break;
    s = comma + 1;
  }
}

static int item_segment(const char *seg, size_t *stem_len, long long *n) {
  const char *dash = strrchr(seg, '-');
  if (dash == NULL || dash[1] == '\0' || !som_is_all_digits(dash + 1))
    return 0;
  *stem_len = (size_t)(dash - seg);
  *n = strtoll(dash + 1, NULL, 10);
  return 1;
}

/* Paths compared segment by segment, a list item's number numerically. */
static int by_order(const char *a, const char *b) {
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

static void sort_by_order(SomStrList *l) {
  for (size_t i = 1; i < l->len; i++) {
    char *x = l->items[i];
    size_t j = i;
    while (j > 0 && by_order(l->items[j - 1], x) > 0) {
      l->items[j] = l->items[j - 1];
      j--;
    }
    l->items[j] = x;
  }
}

static void sort_bytes(SomStrList *l) {
  for (size_t i = 1; i < l->len; i++) {
    char *x = l->items[i];
    size_t j = i;
    while (j > 0 && strcmp(l->items[j - 1], x) > 0) {
      l->items[j] = l->items[j - 1];
      j--;
    }
    l->items[j] = x;
  }
}

/* Every list item of `doc` with its id (`ids[i]`), in path order. */
typedef struct {
  SomStrList paths, ids;
} Items;

static void items_of(const SpecDocument *doc, Items *out) {
  som_strlist_init(&out->paths);
  som_strlist_init(&out->ids);
  SomStrList lists;
  spec_document_list_paths(doc, &lists);
  sort_by_order(&lists);
  for (size_t l = 0; l < lists.len; l++) {
    const SomStrList *items = spec_document_list_items(doc, lists.items[l]);
    for (size_t i = 0; items != NULL && i < items->len; i++)
      som_strlist_push_copy(&out->paths, items->items[i]);
  }
  som_strlist_free(&lists);
  sort_by_order(&out->paths);
  for (size_t i = 0; i < out->paths.len; i++)
    som_strlist_push(&out->ids, spec_item_id_of(doc, out->paths.items[i]));
}

static void items_free(Items *it) {
  som_strlist_free(&it->paths);
  som_strlist_free(&it->ids);
}

static size_t *sorted_names(const SpecNamedDocument *docs, size_t n) {
  size_t *idx = malloc((n + 1) * sizeof(size_t));
  for (size_t i = 0; i < n; i++) {
    size_t j = i;
    while (j > 0 && strcmp(docs[idx[j - 1]].name, docs[i].name) > 0) {
      idx[j] = idx[j - 1];
      j--;
    }
    idx[j] = i;
  }
  return idx;
}

static const char *last_segment(const char *p) {
  const char *s = strrchr(p, '/');
  return s ? s + 1 : p;
}

static void add_unique(SomStrList *l, const char *s) {
  if (!som_strlist_contains(l, s))
    som_strlist_push_copy(l, s);
}

/* ---- the release view ------------------------------------------------------
 */

void spec_release_view_features(const SpecRelease *release, SomStrList *out) {
  som_strlist_init(out);
  SomStrList stages;
  som_strlist_init(&stages);
  for (size_t i = 0; i < release->change_items_len; i++) {
    const SpecChangeItem *ci = &release->change_items[i];
    int excluded = 0;
    for (size_t k = 0; k < SPEC_RELEASE_VIEW_EXCLUDED_STATUSES_LEN; k++) {
      if (ci->status != NULL &&
          strcmp(ci->status, SPEC_RELEASE_VIEW_EXCLUDED_STATUSES[k]) == 0)
        excluded = 1;
    }
    if (excluded)
      continue;
    for (size_t k = 0; k < ci->features.len; k++)
      add_unique(out, ci->features.items[k]);
    for (size_t k = 0; k < ci->stages.len; k++)
      add_unique(&stages, ci->stages.items[k]);
  }
  const SpecDocument *blueprint = spec_release_blueprint(release);
  if (release->release.kind != NULL &&
      strcmp(release->release.kind, "initial") == 0 && blueprint != NULL) {
    Items it;
    items_of(blueprint, &it);
    SomStrList forms;
    spec_document_form_paths(blueprint, &forms);
    for (size_t i = 0; i < it.paths.len; i++) {
      if (!som_strlist_contains(&stages, it.ids.items[i]))
        continue;
      for (size_t f = 0; f < forms.len; f++) {
        if (!at_or_below(forms.items[f], it.paths.items[i]))
          continue;
        SomStrList fs;
        split_list(spec_document_form_field(blueprint, forms.items[f],
                                            "includedFeatures"),
                   &fs);
        for (size_t k = 0; k < fs.len; k++)
          add_unique(out, fs.items[k]);
        som_strlist_free(&fs);
      }
    }
    som_strlist_free(&forms);
    items_free(&it);
  }
  som_strlist_free(&stages);
  sort_bytes(out);
}

/* The features an item belongs to. */
static void features_of(const SpecDocument *doc, const char *item,
                        const char *id, SomStrList *out) {
  if (strncmp(last_segment(item), "FPE-", 4) == 0) {
    som_strlist_init(out);
    som_strlist_push_copy(out, id);
    return;
  }
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, item);
  som_buf_puts(&b, "/content");
  char *form = som_buf_take(&b);
  split_list(spec_document_form_field(doc, form, "featureId"), out);
  free(form);
}

/* The deferred features of the documents. */
static void deferred_features(const SpecNamedDocument *docs, size_t n,
                              SomStrList *out) {
  som_strlist_init(out);
  for (size_t d = 0; d < n; d++) {
    const SpecDocument *doc = docs[d].document;
    Items it;
    items_of(doc, &it);
    SomStrList forms;
    spec_document_form_paths(doc, &forms);
    for (size_t i = 0; i < it.paths.len; i++) {
      if (strncmp(last_segment(it.paths.items[i]), "FPE-", 4) != 0)
        continue;
      for (size_t f = 0; f < forms.len; f++) {
        if (!at_or_below(forms.items[f], it.paths.items[i]))
          continue;
        const char *v = spec_document_form_field(doc, forms.items[f],
                                                 "prioritizationStatus");
        if (v == NULL)
          continue;
        while (isspace((unsigned char)*v))
          v++;
        size_t vl = strlen(v);
        while (vl > 0 && isspace((unsigned char)v[vl - 1]))
          vl--;
        if (vl == 8 && strncmp(v, "Deferred", 8) == 0)
          add_unique(out, it.ids.items[i]);
      }
    }
    som_strlist_free(&forms);
    items_free(&it);
  }
}

static void copy_map_filtered(SomMap *dst, const SomMap *src,
                              const char *path) {
  for (size_t i = 0; i < src->len; i++) {
    if (at_or_below(src->entries[i].key, path))
      som_map_set(dst, src->entries[i].key, src->entries[i].val);
  }
}

/* `doc` cut to the values at or below `path` (and the lists on the way,
 * holding only the item on it). Heap, owned. */
static SpecDocument *restrict_to(const SpecDocument *doc, const char *path) {
  DocumentJson j, o;
  document_json_init(&j);
  spec_document_to_json(doc, &j);
  document_json_init(&o);
  copy_map_filtered(&o.content, &j.content, path);
  copy_map_filtered(&o.headlines, &j.headlines, path);
  copy_map_filtered(&o.code_specs, &j.code_specs, path);
  copy_map_filtered(&o.units, &j.units, path);
  copy_map_filtered(&o.changes, &j.changes, path);
  for (size_t i = 0; i < j.forms_len; i++) {
    if (!at_or_below(j.forms[i].key, path))
      continue;
    SomMap *f = document_json_form_fields(&o, j.forms[i].key);
    for (size_t k = 0; k < j.forms[i].fields.len; k++)
      som_map_set(f, j.forms[i].fields.entries[k].key,
                  j.forms[i].fields.entries[k].val);
  }
  for (size_t i = 0; i < j.lists_len; i++) {
    const DocListEntry *le = &j.lists[i];
    size_t kl = strlen(le->key);
    if (at_or_below(le->key, path)) {
      DocListEntry *n = document_json_list_entry(&o, le->key);
      n->seq = le->seq;
      som_strlist_copy(&n->items, &le->items);
      for (size_t k = 0; k < le->ids.len; k++)
        som_map_set(&n->ids, le->ids.entries[k].key, le->ids.entries[k].val);
    } else if (strncmp(path, le->key, kl) == 0 && path[kl] == '-') {
      SomStrList items;
      som_strlist_init(&items);
      for (size_t k = 0; k < le->items.len; k++) {
        if (at_or_below(path, le->items.items[k]))
          som_strlist_push_copy(&items, le->items.items[k]);
      }
      if (items.len == 0) {
        som_strlist_free(&items);
        continue;
      }
      DocListEntry *n = document_json_list_entry(&o, le->key);
      n->seq = le->seq;
      for (size_t k = 0; k < le->ids.len; k++) {
        if (som_strlist_contains(&items, le->ids.entries[k].key))
          som_map_set(&n->ids, le->ids.entries[k].key, le->ids.entries[k].val);
      }
      som_strlist_free(&n->items);
      n->items = items;
    }
  }
  SpecDocument *d = calloc(1, sizeof(SpecDocument));
  spec_document_init(d);
  spec_document_load_json(d, &o);
  document_json_free(&j);
  document_json_free(&o);
  return d;
}

void spec_release_view_free(SpecReleaseView *v) {
  if (v == NULL)
    return;
  som_strlist_free(&v->features);
  som_strlist_free(&v->deferred);
  free(v->path);
  for (size_t i = 0; i < v->items_len; i++) {
    free(v->items[i].document);
    free(v->items[i].path);
    free(v->items[i].id);
    som_strlist_free(&v->items[i].features);
  }
  free(v->items);
  for (size_t i = 0; i < v->names.len; i++) {
    spec_document_free(v->documents[i]);
    free(v->documents[i]);
  }
  free(v->documents);
  som_strlist_free(&v->names);
  memset(v, 0, sizeof *v);
}

SomJson *spec_release_view_to_json(const SpecReleaseView *v) {
  SomJson *o = som_json_new_object();
  som_json_object_put(o, "features", js_strs(&v->features));
  som_json_object_put(o, "deferred", js_strs(&v->deferred));
  som_json_object_put(o, "later",
                      som_json_new_str(spec_release_view_later_name(v->later)));
  som_json_object_put(o, "path", js_str_or_null(v->path));
  SomJson *a = som_json_new_array();
  for (size_t i = 0; i < v->items_len; i++) {
    const SpecReleaseViewItem *it = &v->items[i];
    SomJson *x = som_json_new_object();
    som_json_object_put(x, "document", som_json_new_str(it->document));
    som_json_object_put(x, "path", som_json_new_str(it->path));
    som_json_object_put(x, "id", som_json_new_str(it->id));
    som_json_object_put(x, "features", js_strs(&it->features));
    som_json_object_put(
        x, "state", som_json_new_str(spec_release_view_state_name(it->state)));
    som_json_array_push(a, x);
  }
  som_json_object_put(o, "items", a);
  return o;
}

/* `item` without its trailing `-<n>`. Owned. */
static char *list_of(const char *item) {
  size_t stem;
  long long n;
  if (item_segment(item, &stem, &n))
    return som_strdup_n(item, stem);
  return som_strdup(item);
}

void spec_release_view_build(const SpecNamedDocument *documents,
                             size_t documents_len, const SomStrList *features,
                             SpecReleaseViewLater later, const char *path,
                             SpecReleaseView *out) {
  memset(out, 0, sizeof *out);
  som_strlist_init(&out->features);
  for (size_t i = 0; i < features->len; i++)
    add_unique(&out->features, features->items[i]);
  sort_bytes(&out->features);
  deferred_features(documents, documents_len, &out->deferred);
  out->later = later;
  out->path = path == NULL ? NULL : som_strdup(path);
  som_strlist_init(&out->names);
  out->documents = calloc(documents_len + 1, sizeof(SpecDocument *));
  size_t items_cap = 0;
  size_t *idx = sorted_names(documents, documents_len);
  for (size_t di = 0; di < documents_len; di++) {
    const SpecNamedDocument *nd = &documents[idx[di]];
    SpecDocument *doc;
    if (path != NULL) {
      if (!spec_document_has_values_under(nd->document, path))
        continue;
      doc = restrict_to(nd->document, path);
    } else {
      doc = calloc(1, sizeof(SpecDocument));
      spec_document_copy(doc, nd->document);
    }
    Items it;
    items_of(doc, &it);
    size_t first = out->items_len;
    for (size_t i = 0; i < it.paths.len; i++) {
      SomStrList fs;
      features_of(doc, it.paths.items[i], it.ids.items[i], &fs);
      if (fs.len == 0) {
        som_strlist_free(&fs);
        continue;
      }
      int any = 0, every = 1;
      for (size_t k = 0; k < fs.len; k++) {
        if (som_strlist_contains(features, fs.items[k]))
          any = 1;
        if (!som_strlist_contains(&out->deferred, fs.items[k]))
          every = 0;
      }
      SpecReleaseViewState state = any     ? SPEC_RELEASE_VIEW_STATE_RELEASE
                                   : every ? SPEC_RELEASE_VIEW_STATE_DEFERRED
                                           : SPEC_RELEASE_VIEW_STATE_LATER;
      if (out->items_len == items_cap) {
        items_cap = items_cap ? items_cap * 2 : 16;
        out->items =
            realloc(out->items, items_cap * sizeof(SpecReleaseViewItem));
      }
      SpecReleaseViewItem *x = &out->items[out->items_len++];
      x->document = som_strdup(nd->name);
      x->path = som_strdup(it.paths.items[i]);
      x->id = som_strdup(it.ids.items[i]);
      x->features = fs;
      x->state = state;
    }
    /* Deepest first, so a removed outer item does not take an inner one's
     * path with it before it is judged. */
    for (size_t k = out->items_len; k > first; k--) {
      const SpecReleaseViewItem *x = &out->items[k - 1];
      if (x->state == SPEC_RELEASE_VIEW_STATE_RELEASE)
        continue;
      if (later == SPEC_RELEASE_VIEW_LATER_OMITTED) {
        char *list = list_of(x->path);
        const SomStrList *items = spec_document_list_items(doc, list);
        if (items != NULL && som_strlist_contains(items, x->path))
          spec_document_remove_list_item(doc, x->path);
        free(list);
      } else {
        const char *h = spec_document_headline(doc, x->path);
        char *id = NULL;
        SomBuf b;
        som_buf_init(&b);
        if (h == NULL || h[0] == '\0') {
          id = spec_item_id_of(doc, x->path);
          som_buf_puts(&b, id);
        } else {
          som_buf_puts(&b, h);
        }
        som_buf_puts(&b, " (");
        som_buf_puts(&b, spec_release_view_state_name(x->state));
        som_buf_putc(&b, ')');
        char *headline = som_buf_take(&b);
        spec_document_set_headline(doc, x->path, headline);
        free(headline);
        free(id);
      }
    }
    items_free(&it);
    out->documents[out->names.len] = doc;
    som_strlist_push_copy(&out->names, nd->name);
  }
  free(idx);
}

/* ---- the release notes
 * ------------------------------------------------------- */

SomJson *spec_release_notes(const SpecRelease *release, const SpecDiff *diff) {
  const SpecReleasePart *part = &release->release;
  int released = part->status != NULL && strcmp(part->status, "released") == 0;
  SomJson *o = som_json_new_object();
  som_json_object_put(o, "product", js_str_or_null(part->product));
  som_json_object_put(o, "version", js_str_or_null(part->version));
  som_json_object_put(o, "kind", js_str_or_null(part->kind));
  som_json_object_put(o, "status", js_str_or_null(part->status));
  som_json_object_put(o, "base", js_str_or_null(part->base));
  som_json_object_put(o, "released", som_json_new_bool(released));
  SomJson *items = som_json_new_array();
  SomJson *delivered = som_json_new_array();
  SomJson *not_delivered = som_json_new_array();
  const SpecDeliveryRecord *rec = &release->delivery_record;
  for (size_t i = 0; i < release->change_items_len; i++) {
    const SpecChangeItem *ci = &release->change_items[i];
    int d = -1; /* null */
    if (released) {
      d = 0;
      /* The record's last entry for the item wins (a map). */
      for (size_t k = 0; k < rec->items_len; k++) {
        if (rec->items[k].change_item != NULL &&
            strcmp(rec->items[k].change_item, ci->id) == 0)
          d = rec->items[k].delivered == 1 ? 1 : 0;
      }
    }
    SomJson *x = som_json_new_object();
    som_json_object_put(x, "id", som_json_new_str(ci->id));
    som_json_object_put(x, "title", js_str_or_null(ci->title));
    som_json_object_put(x, "category", js_str_or_null(ci->category));
    som_json_object_put(x, "status", js_str_or_null(ci->status));
    som_json_object_put(x, "delivered",
                        d < 0 ? som_json_new_null() : som_json_new_bool(d));
    som_json_array_push(items, x);
    if (d == 1)
      som_json_array_push(delivered, som_json_new_str(ci->id));
    if (released && d != 1)
      som_json_array_push(not_delivered, som_json_new_str(ci->id));
  }
  som_json_object_put(o, "items", items);
  som_json_object_put(o, "delivered", delivered);
  som_json_object_put(o, "notDelivered", not_delivered);
  if (diff == NULL ||
      (part->kind != NULL && strcmp(part->kind, "initial") == 0)) {
    som_json_object_put(o, "diff", som_json_new_null());
    return o;
  }
  SomJson *docs = som_json_new_array();
  for (size_t i = 0; i < diff->len; i++) {
    const SpecDiffDocument *d = &diff->documents[i];
    SomJson *x = som_json_new_object();
    som_json_object_put(x, "document", som_json_new_str(d->document));
    som_json_object_put(x, "root", som_json_new_str(d->root));
    SomJson *counts = som_json_new_object();
    for (int k = 0; k < SPEC_DIFF_CHANGE_KIND_COUNT; k++) {
      long long n = 0;
      for (size_t c = 0; c < d->len; c++) {
        if ((int)d->changes[c].kind == k)
          n++;
      }
      som_json_object_put(counts,
                          spec_diff_change_kind_name((SpecDiffChangeKind)k),
                          som_json_new_int(n));
    }
    som_json_object_put(x, "counts", counts);
    SomStrList sections;
    som_strlist_init(&sections);
    for (size_t c = 0; c < d->len; c++)
      add_unique(&sections, d->changes[c].section);
    som_json_object_put(x, "sections", js_strs(&sections));
    som_strlist_free(&sections);
    som_json_array_push(docs, x);
  }
  som_json_object_put(o, "diff", docs);
  return o;
}

/* ---- the trace
 * ----------------------------------------------------------------- */

/* Whether `p` is at or below one of the sections' paths. */
static int reached(const SomStrList *at, const char *p) {
  for (size_t i = 0; i < at->len; i++) {
    if (at_or_below(p, at->items[i]))
      return 1;
  }
  return 0;
}

static SomJson *section_json(const SpecDocument *doc, const char *name,
                             const char *path, const SomStrList *ids,
                             SomStrList *at) {
  SomJson *o = som_json_new_object();
  som_json_object_put(o, "document", som_json_new_str(name));
  som_json_object_put(o, "path", som_json_new_str(path));
  size_t sl;
  long long n;
  char *sid = item_segment(last_segment(path), &sl, &n)
                  ? spec_item_id_of(doc, path)
                  : som_strdup(last_segment(path));
  som_json_object_put(o, "sectionId", som_json_new_str(sid));
  free(sid);
  som_json_object_put(o, "headline",
                      js_str_or_null(spec_document_headline(doc, path)));
  som_json_object_put(o, "changeItems", js_strs(ids));
  SomJson *h = som_json_new_object();
  som_json_object_put(h, "section", som_json_new_str(path));
  som_json_object_put(h, "document", som_json_new_str(name));
  som_json_object_put(o, "history", h);
  som_strlist_push_copy(at, path);
  return o;
}

SomJson *spec_trace(const SpecNamedDocument *documents, size_t documents_len,
                    const SpecTraceInput *in, char **err) {
  if ((in->item == NULL) == (in->section == NULL)) {
    if (err != NULL)
      *err = som_strdup("give either item or section");
    return NULL;
  }
  SomJson *sections = som_json_new_array();
  SomStrList at, items, sec_docs;
  som_strlist_init(&at);
  som_strlist_init(&items);
  som_strlist_init(&sec_docs);
  size_t *idx = sorted_names(documents, documents_len);
  for (size_t di = 0; di < documents_len; di++) {
    const char *name = documents[idx[di]].name;
    const SpecDocument *doc = documents[idx[di]].document;
    SomStrList paths;
    spec_document_changes_paths(doc, &paths);
    sort_by_order(&paths);
    if (in->item != NULL) {
      for (size_t p = 0; p < paths.len; p++) {
        SomStrList ids;
        spec_document_changes(doc, paths.items[p], &ids);
        if (som_strlist_contains(&ids, in->item)) {
          som_json_array_push(
              sections, section_json(doc, name, paths.items[p], &ids, &at));
          som_strlist_push_copy(&sec_docs, name);
          add_unique(&items, in->item);
        }
        som_strlist_free(&ids);
      }
    } else {
      int any = spec_document_has_values_under(doc, in->section);
      for (size_t p = 0; p < paths.len && !any; p++)
        any = at_or_below(paths.items[p], in->section);
      if (any) {
        SomStrList own;
        spec_document_changes(doc, in->section, &own);
        som_json_array_push(sections,
                            section_json(doc, name, in->section, &own, &at));
        som_strlist_push_copy(&sec_docs, name);
        som_strlist_free(&own);
        for (size_t p = 0; p < paths.len; p++) {
          if (!at_or_below(paths.items[p], in->section))
            continue;
          SomStrList ids;
          spec_document_changes(doc, paths.items[p], &ids);
          for (size_t k = 0; k < ids.len; k++)
            add_unique(&items, ids.items[k]);
          som_strlist_free(&ids);
        }
      }
    }
    som_strlist_free(&paths);
  }
  free(idx);

  /* The ids at or below the sections: their own, their items', extracts'. */
  SomStrList ids;
  som_strlist_init(&ids);
  for (size_t s = 0; s < sections->as.array.len; s++)
    add_unique(&ids, som_json_str_or(sections->as.array.items[s], "sectionId"));
  for (size_t s = 0; s < sections->as.array.len; s++) {
    const SpecDocument *doc = NULL;
    for (size_t d = 0; d < documents_len; d++) {
      if (strcmp(documents[d].name, sec_docs.items[s]) == 0)
        doc = documents[d].document;
    }
    Items it;
    items_of(doc, &it);
    for (size_t i = 0; i < it.paths.len; i++) {
      if (at_or_below(it.paths.items[i], at.items[s]))
        add_unique(&ids, it.ids.items[i]);
    }
    items_free(&it);
  }
  int has_entries = in->extracts != NULL;
  size_t n_entries = 0;
  SomStrList extract_areas;
  som_strlist_init(&extract_areas);
  for (size_t e = 0; has_entries && e < in->extracts_len; e++) {
    if (!reached(&at, in->extracts[e].path))
      continue;
    n_entries++;
    add_unique(&ids, in->extracts[e].section_id);
    add_unique(&extract_areas, in->extracts[e].area);
  }
  sort_bytes(&extract_areas);

  SomJson *areas = NULL;
  if (in->routes != NULL) {
    const SpecTraceRoute **kept =
        calloc(in->routes_len + 1, sizeof(SpecTraceRoute *));
    size_t nk = 0;
    SomStrList seen;
    som_strlist_init(&seen);
    for (size_t r = 0; r < in->routes_len; r++) {
      const SpecTraceRoute *route = &in->routes[r];
      if (!reached(&at, route->path))
        continue;
      SomBuf b;
      som_buf_init(&b);
      som_buf_puts(&b, route->area);
      som_buf_putc(&b, ' ');
      som_buf_puts(&b, route->ir_document);
      char *key = som_buf_take(&b);
      if (som_strlist_contains(&seen, key)) {
        free(key);
        continue;
      }
      som_strlist_push(&seen, key);
      size_t j = nk++;
      while (j > 0 && strcmp(kept[j - 1]->area, route->area) > 0) {
        kept[j] = kept[j - 1];
        j--;
      }
      kept[j] = route;
    }
    som_strlist_free(&seen);
    areas = som_json_new_array();
    for (size_t k = 0; k < nk; k++) {
      SomJson *x = som_json_new_object();
      som_json_object_put(x, "path", som_json_new_str(kept[k]->path));
      som_json_object_put(x, "area", som_json_new_str(kept[k]->area));
      som_json_object_put(x, "irDocument",
                          som_json_new_str(kept[k]->ir_document));
      som_json_array_push(areas, x);
    }
    free(kept);
  }
  SomStrList code, mapped;
  som_strlist_init(&code);
  som_strlist_init(&mapped);
  if (in->backlinks != NULL) {
    SpecImpactTestMappingList ms;
    spec_test_mappings_of_backlinks(in->backlinks, &ms);
    for (size_t m = 0; m < ms.len; m++) {
      int any = 0;
      for (size_t k = 0; k < ms.items[m].sections.len && !any; k++)
        any = som_strlist_contains(&ids, ms.items[m].sections.items[k]);
      if (any)
        som_strlist_push_copy(&code, ms.items[m].test);
    }
    spec_impact_test_mapping_list_free(&ms);
  }
  if (in->tests != NULL) {
    for (size_t t = 0; t < in->tests->len; t++) {
      const SpecImpactTestMapping *tm = &in->tests->items[t];
      int any = 0;
      for (size_t k = 0; k < tm->sections.len && !any; k++)
        any = som_strlist_contains(&ids, tm->sections.items[k]) ||
              reached(&at, tm->sections.items[k]);
      if (any)
        som_strlist_push_copy(&mapped, tm->test);
    }
  }

  /* The strip. */
  SpecTraceState strip[SPEC_TRACE_STRIP_COLUMNS_LEN];
  strip[0] = sections->as.array.len > 0 ? SPEC_TRACE_YES : SPEC_TRACE_NO;
  struct {
    long long from;
    int given;
    int holds;
  } gated[3] = {{4, has_entries, n_entries > 0},
                {5, in->tests != NULL, mapped.len > 0},
                {6, in->backlinks != NULL, code.len > 0}};
  for (int g = 0; g < 3; g++) {
    if (in->has_phase && in->phase < gated[g].from)
      strip[1 + g] = SPEC_TRACE_NOT_APPLICABLE;
    else if (!gated[g].given)
      strip[1 + g] = SPEC_TRACE_NOT_AVAILABLE;
    else
      strip[1 + g] = gated[g].holds ? SPEC_TRACE_YES : SPEC_TRACE_NO;
  }
  const SpecChangeItem *change_item = NULL;
  if (in->item != NULL) {
    SpecChangeItemRef own;
    if (spec_change_item_ref_parse(in->item, &own)) {
      if (own.version == NULL) {
        for (size_t i = 0; i < in->change_items_len && change_item == NULL;
             i++) {
          if (in->change_items[i].id != NULL &&
              strcmp(in->change_items[i].id, own.id) == 0)
            change_item = &in->change_items[i];
        }
      }
      spec_change_item_ref_free(&own);
    }
  }
  int defect = change_item != NULL && change_item->category != NULL &&
               strcmp(change_item->category, "fDefect") == 0;
  int base_fail = 0, release_pass = 0;
  if (defect && change_item->defect != NULL) {
    for (size_t e = 0; e < change_item->defect->evidence_len; e++) {
      const SpecEvidenceRun *r = &change_item->defect->evidence[e];
      if (r->side != NULL && r->result != NULL) {
        if (strcmp(r->side, "base") == 0 && strcmp(r->result, "fail") == 0)
          base_fail = 1;
        if (strcmp(r->side, "release") == 0 && strcmp(r->result, "pass") == 0)
          release_pass = 1;
      }
    }
  }
  int red_green = defect && base_fail && release_pass;
  if (in->has_phase && in->phase < 6) {
    strip[4] = SPEC_TRACE_NOT_APPLICABLE;
  } else if (red_green) {
    strip[4] = SPEC_TRACE_YES;
  } else if (in->runs == NULL || in->tests == NULL) {
    strip[4] = defect ? SPEC_TRACE_NO : SPEC_TRACE_NOT_AVAILABLE;
  } else if (mapped.len == 0) {
    strip[4] = SPEC_TRACE_NO;
  } else {
    int all = 1;
    for (size_t t = 0; t < mapped.len && all; t++) {
      const char *result = NULL;
      for (size_t r = 0; r < in->runs_len; r++) {
        if (strcmp(in->runs[r].test, mapped.items[t]) == 0)
          result = in->runs[r].result;
      }
      all = result != NULL && strcmp(result, "pass") == 0;
    }
    strip[4] = all ? SPEC_TRACE_YES : SPEC_TRACE_NO;
  }

  sort_bytes(&items);
  SomJson *o = som_json_new_object();
  som_json_object_put(o, "item", js_str_or_null(in->item));
  som_json_object_put(o, "section", js_str_or_null(in->section));
  som_json_object_put(o, "sections", sections);
  som_json_object_put(o, "items", js_strs(&items));
  som_json_object_put(o, "areas",
                      areas ? areas : som_json_new_str("notAvailable"));
  som_json_object_put(o, "extractAreas",
                      has_entries ? js_strs(&extract_areas)
                                  : som_json_new_str("notAvailable"));
  som_json_object_put(o, "code",
                      in->backlinks != NULL ? js_strs(&code)
                                            : som_json_new_str("notAvailable"));
  som_json_object_put(o, "tests",
                      in->tests != NULL ? js_strs(&mapped)
                                        : som_json_new_str("notAvailable"));
  SomJson *sj = som_json_new_object();
  for (int k = 0; k < SPEC_TRACE_STRIP_COLUMNS_LEN; k++)
    som_json_object_put(sj, SPEC_TRACE_STRIP_COLUMNS[k],
                        som_json_new_str(spec_trace_state_name(strip[k])));
  som_json_object_put(o, "strip", sj);
  som_strlist_free(&at);
  som_strlist_free(&items);
  som_strlist_free(&sec_docs);
  som_strlist_free(&ids);
  som_strlist_free(&extract_areas);
  som_strlist_free(&code);
  som_strlist_free(&mapped);
  return o;
}
