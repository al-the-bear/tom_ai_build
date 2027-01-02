/* spec_defect_tools — the document side of the defect tools. A port of the
 * Dart `spec_defect_tools.dart`; see include/spec_defect_tools.h. */
#include "spec_defect_tools.h"

#include <ctype.h>
#include <stdlib.h>
#include <string.h>

#include "spec_major_baseline.h"

const char *const SPEC_CRITERION_LISTS[][2] = {
    {"FACRIT-CRIT-LST", "criterion"}, {"FAEXM-EXAM-LST", "example"},
    {"ACE-CRIT-LST", "criterion"},    {"RQTSC-TEST-LST", "testCase"},
    {"RULEXM-EXAM-LST", "example"},   {"INTESC-TEST-LST", "scenario"},
};

const char *spec_criterion_list_kind(const char *list) {
  for (size_t i = 0; i < SPEC_CRITERION_LISTS_LEN; i++) {
    if (strcmp(SPEC_CRITERION_LISTS[i][0], list) == 0)
      return SPEC_CRITERION_LISTS[i][1];
  }
  return NULL;
}

int spec_criterion_is_clarification(const SpecCriterion *c) {
  return c->origin != NULL;
}

SomJson *spec_criterion_to_json(const SpecCriterion *c) {
  SomJson *o = som_json_new_object();
  som_json_object_put(o, "document", som_json_new_str(c->document));
  som_json_object_put(o, "path", som_json_new_str(c->path));
  som_json_object_put(o, "sectionId", som_json_new_str(c->section_id));
  som_json_object_put(o, "kind", som_json_new_str(c->kind));
  som_json_object_put(o, "item", som_json_new_str(c->item));
  som_json_object_put(o, "itemId", som_json_new_str(c->item_id));
  som_json_object_put(o, "origin",
                      c->origin == NULL ? som_json_new_null()
                                        : som_json_new_str(c->origin));
  return o;
}

void spec_criterion_list_free(SpecCriterionList *l) {
  if (l == NULL)
    return;
  for (size_t i = 0; i < l->len; i++) {
    SpecCriterion *c = &l->items[i];
    free(c->document);
    free(c->path);
    free(c->section_id);
    free(c->kind);
    free(c->item);
    free(c->item_id);
    free(c->origin);
  }
  free(l->items);
  l->items = NULL;
  l->len = 0;
}

/* `seg` reads `^(.*)-(\d+)$`: 1 with the stem length and number. */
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

static const char *last_segment(const char *p) {
  const char *s = strrchr(p, '/');
  return s ? s + 1 : p;
}

static char *trimmed(const char *s) {
  if (s == NULL)
    return som_strdup("");
  while (*s && isspace((unsigned char)*s))
    s++;
  size_t n = strlen(s);
  while (n > 0 && isspace((unsigned char)s[n - 1]))
    n--;
  return som_strdup_n(s, n);
}

/* The item of the list at `list`: the nearest segment above it (not the
 * root's) ending in `-<n>`, with everything before it; else the root's
 * segment. Owned. */
static char *item_of(const char *list) {
  SomStrList segs;
  som_strlist_init(&segs);
  const char *s = list;
  while (1) {
    const char *slash = strchr(s, '/');
    som_strlist_push(&segs,
                     som_strdup_n(s, slash ? (size_t)(slash - s) : strlen(s)));
    if (slash == NULL)
      break;
    s = slash + 1;
  }
  char *out = NULL;
  for (size_t i = segs.len >= 2 ? segs.len - 2 : 0; i > 0 && out == NULL; i--) {
    size_t sl;
    long long n;
    if (!item_segment(segs.items[i], &sl, &n))
      continue;
    SomBuf b;
    som_buf_init(&b);
    for (size_t k = 0; k <= i; k++) {
      if (k > 0)
        som_buf_putc(&b, '/');
      som_buf_puts(&b, segs.items[k]);
    }
    out = som_buf_take(&b);
  }
  if (out == NULL)
    out = som_strdup(segs.items[0]);
  som_strlist_free(&segs);
  return out;
}

void spec_criteria(const SpecNamedDocument *documents, size_t documents_len,
                   SpecCriterionList *out) {
  out->items = NULL;
  out->len = 0;
  size_t cap = 0;
  size_t *idx = malloc((documents_len + 1) * sizeof(size_t));
  for (size_t i = 0; i < documents_len; i++) {
    size_t j = i;
    while (j > 0 && strcmp(documents[idx[j - 1]].name, documents[i].name) > 0) {
      idx[j] = idx[j - 1];
      j--;
    }
    idx[j] = i;
  }
  for (size_t di = 0; di < documents_len; di++) {
    const char *name = documents[idx[di]].name;
    const SpecDocument *doc = documents[idx[di]].document;
    SomStrList all, lists;
    spec_document_list_paths(doc, &all);
    som_strlist_init(&lists);
    for (size_t i = 0; i < all.len; i++) {
      if (spec_criterion_list_kind(last_segment(all.items[i])) != NULL)
        som_strlist_push_copy(&lists, all.items[i]);
    }
    som_strlist_free(&all);
    for (size_t i = 1; i < lists.len; i++) {
      char *x = lists.items[i];
      size_t j = i;
      while (j > 0 && by_order(lists.items[j - 1], x) > 0) {
        lists.items[j] = lists.items[j - 1];
        j--;
      }
      lists.items[j] = x;
    }
    for (size_t li = 0; li < lists.len; li++) {
      const char *list = lists.items[li];
      const char *kind = spec_criterion_list_kind(last_segment(list));
      char *item = item_of(list);
      char *item_id = strchr(item, '/') != NULL ? spec_item_id_of(doc, item)
                                                : som_strdup(item);
      const SomStrList *entries = spec_document_list_items(doc, list);
      for (size_t e = 0; entries != NULL && e < entries->len; e++) {
        const char *entry = entries->items[e];
        SomBuf fb;
        som_buf_init(&fb);
        som_buf_puts(&fb, entry);
        som_buf_puts(&fb, "/content");
        char *form = som_buf_take(&fb);
        char *origin = trimmed(spec_document_form_field(doc, form, "origin"));
        free(form);
        if (out->len == cap) {
          cap = cap ? cap * 2 : 16;
          out->items = realloc(out->items, cap * sizeof(SpecCriterion));
        }
        SpecCriterion *c = &out->items[out->len++];
        c->document = som_strdup(name);
        c->path = som_strdup(entry);
        c->section_id = spec_item_id_of(doc, entry);
        c->kind = som_strdup(kind);
        c->item = som_strdup(item);
        c->item_id = som_strdup(item_id);
        if (origin[0] == '\0') {
          free(origin);
          c->origin = NULL;
        } else {
          c->origin = origin;
        }
      }
      free(item);
      free(item_id);
    }
    som_strlist_free(&lists);
  }
  free(idx);
}
