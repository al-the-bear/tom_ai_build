#include "spec_document.h"
#include "spec_embedded_api.h"

#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "spec_document_yaml.h"
#include "spec_paths.h"
#include "spec_reflection.h"

/* ---- is_under ----------------------------------------------------------- */

/* Reports whether `key` is `prefix` itself or nested beneath it (`prefix/...`
 * or `prefix-...`). Mirrors the Rust `is_under`. */
static int is_under(const char *key, const char *prefix) {
  size_t pn = strlen(prefix);
  if (strcmp(key, prefix) == 0) {
    return 1;
  }
  if (strncmp(key, prefix, pn) != 0) {
    return 0;
  }
  return key[pn] == '/' || key[pn] == '-';
}

/* ---- value index (hasValuesUnder) --------------------------------------- */

/* Every stored key of the five value stores plus every prefix of one that
 * ends right before a '/' or a '-' — exactly the paths for which "a key
 * equals it, or continues it after '/' or '-'" holds, so
 * `spec_document_has_values_under` is one set lookup.
 *
 * Why: the markdown emitter, the validator and the query engine ask once per
 * model node, and a scan of every stored key per question made rendering a
 * large specification quadratic. Built on the first question and dropped by
 * every mutator (`drop_value_index`). An open-addressing hash set of owned
 * strings (FNV-1a, power-of-two capacity, load <= 1/2). */
struct SpecValueIndex {
  char **slots;
  size_t *hashes;
  size_t cap;
  size_t len;
};

static size_t vi_hash(const char *s, size_t n) {
  size_t h = (size_t)1469598103934665603ULL;
  for (size_t i = 0; i < n; i++) {
    h ^= (unsigned char)s[i];
    h *= (size_t)1099511628211ULL;
  }
  return h;
}

static void vi_free(SpecValueIndex *ix) {
  if (ix == NULL) {
    return;
  }
  for (size_t i = 0; i < ix->cap; i++) {
    free(ix->slots[i]);
  }
  free(ix->slots);
  free(ix->hashes);
  free(ix);
}

static void vi_place(SpecValueIndex *ix, char *owned, size_t h) {
  size_t mask = ix->cap - 1;
  size_t i = h & mask;
  while (ix->slots[i] != NULL) {
    i = (i + 1) & mask;
  }
  ix->slots[i] = owned;
  ix->hashes[i] = h;
}

static void vi_grow(SpecValueIndex *ix) {
  size_t old_cap = ix->cap;
  char **old_slots = ix->slots;
  size_t *old_hashes = ix->hashes;
  ix->cap = old_cap ? old_cap * 2 : 16;
  ix->slots = (char **)calloc(ix->cap, sizeof(char *));
  ix->hashes = (size_t *)calloc(ix->cap, sizeof(size_t));
  for (size_t i = 0; i < old_cap; i++) {
    if (old_slots[i] != NULL) {
      vi_place(ix, old_slots[i], old_hashes[i]);
    }
  }
  free(old_slots);
  free(old_hashes);
}

/* Index of the slot holding the first `n` bytes of `s`, or (size_t)-1. */
static size_t vi_find(const SpecValueIndex *ix, const char *s, size_t n,
                      size_t h) {
  if (ix->cap == 0) {
    return (size_t)-1;
  }
  size_t mask = ix->cap - 1;
  size_t i = h & mask;
  while (ix->slots[i] != NULL) {
    if (ix->hashes[i] == h && strncmp(ix->slots[i], s, n) == 0 &&
        ix->slots[i][n] == '\0') {
      return i;
    }
    i = (i + 1) & mask;
  }
  return (size_t)-1;
}

/* Adds the first `n` bytes of `s` (copied) unless already present. */
static void vi_add(SpecValueIndex *ix, const char *s, size_t n) {
  size_t h = vi_hash(s, n);
  if (vi_find(ix, s, n, h) != (size_t)-1) {
    return;
  }
  if ((ix->len + 1) * 2 > ix->cap) {
    vi_grow(ix);
  }
  char *owned = (char *)malloc(n + 1);
  memcpy(owned, s, n);
  owned[n] = '\0';
  vi_place(ix, owned, h);
  ix->len++;
}

/* Adds `key` and every prefix of it that ends right before a '/' or '-'. */
static void vi_add_key(SpecValueIndex *ix, const char *key) {
  size_t n = strlen(key);
  for (size_t i = 0; i < n; i++) {
    if (key[i] == '/' || key[i] == '-') {
      vi_add(ix, key, i);
    }
  }
  vi_add(ix, key, n);
}

static SpecValueIndex *build_value_index(const SpecDocument *d) {
  SpecValueIndex *ix = (SpecValueIndex *)calloc(1, sizeof(SpecValueIndex));
  for (size_t i = 0; i < d->content.len; i++) {
    vi_add_key(ix, d->content.entries[i].key);
  }
  for (size_t i = 0; i < d->forms_len; i++) {
    vi_add_key(ix, d->forms[i].key);
  }
  for (size_t i = 0; i < d->list_items_len; i++) {
    vi_add_key(ix, d->list_items[i].key);
  }
  for (size_t i = 0; i < d->headline.len; i++) {
    vi_add_key(ix, d->headline.entries[i].key);
  }
  for (size_t i = 0; i < d->code_spec.len; i++) {
    vi_add_key(ix, d->code_spec.entries[i].key);
  }
  for (size_t i = 0; i < d->units.len; i++) {
    vi_add_key(ix, d->units.entries[i].key);
  }
  for (size_t i = 0; i < d->changes.len; i++) {
    vi_add_key(ix, d->changes.entries[i].key);
  }
  return ix;
}

/* Called first by every function that changes a store's key set. */
static void drop_value_index(SpecDocument *d) {
  vi_free(d->value_index);
  d->value_index = NULL;
}

/* ---- form store (byte-sorted array of DocFormEntry) --------------------- */

/* Binary search; returns 1 and writes `*pos` to the index when found, else 0
 * and writes the insertion point. */
static int form_search(const DocFormEntry *arr, size_t len, const char *key,
                       size_t *pos) {
  size_t lo = 0, hi = len;
  while (lo < hi) {
    size_t mid = lo + (hi - lo) / 2;
    int cmp = strcmp(arr[mid].key, key);
    if (cmp == 0) {
      *pos = mid;
      return 1;
    }
    if (cmp < 0) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }
  *pos = lo;
  return 0;
}

static DocFormEntry *form_get_or_create(DocFormEntry **arr, size_t *len,
                                        size_t *cap, const char *key) {
  size_t pos;
  if (form_search(*arr, *len, key, &pos)) {
    return &(*arr)[pos];
  }
  if (*len == *cap) {
    *cap = *cap ? *cap * 2 : 4;
    *arr = (DocFormEntry *)realloc(*arr, *cap * sizeof(DocFormEntry));
  }
  memmove(&(*arr)[pos + 1], &(*arr)[pos], (*len - pos) * sizeof(DocFormEntry));
  (*arr)[pos].key = som_strdup(key);
  som_map_init(&(*arr)[pos].fields);
  (*len)++;
  return &(*arr)[pos];
}

static DocFormEntry *form_get(DocFormEntry *arr, size_t len, const char *key) {
  size_t pos;
  if (form_search(arr, len, key, &pos)) {
    return &arr[pos];
  }
  return NULL;
}

static void form_remove(DocFormEntry **arr, size_t *len, const char *key) {
  size_t pos;
  if (!form_search(*arr, *len, key, &pos)) {
    return;
  }
  free((*arr)[pos].key);
  som_map_free(&(*arr)[pos].fields);
  memmove(&(*arr)[pos], &(*arr)[pos + 1],
          (*len - pos - 1) * sizeof(DocFormEntry));
  (*len)--;
}

/* ---- list-items store (byte-sorted array of DocListItems) --------------- */

static int li_search(const DocListItems *arr, size_t len, const char *key,
                     size_t *pos) {
  size_t lo = 0, hi = len;
  while (lo < hi) {
    size_t mid = lo + (hi - lo) / 2;
    int cmp = strcmp(arr[mid].key, key);
    if (cmp == 0) {
      *pos = mid;
      return 1;
    }
    if (cmp < 0) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }
  *pos = lo;
  return 0;
}

static DocListItems *li_get_or_create(DocListItems **arr, size_t *len,
                                      size_t *cap, const char *key) {
  size_t pos;
  if (li_search(*arr, *len, key, &pos)) {
    return &(*arr)[pos];
  }
  if (*len == *cap) {
    *cap = *cap ? *cap * 2 : 4;
    *arr = (DocListItems *)realloc(*arr, *cap * sizeof(DocListItems));
  }
  memmove(&(*arr)[pos + 1], &(*arr)[pos], (*len - pos) * sizeof(DocListItems));
  (*arr)[pos].key = som_strdup(key);
  som_strlist_init(&(*arr)[pos].items);
  (*len)++;
  return &(*arr)[pos];
}

static DocListItems *li_get(DocListItems *arr, size_t len, const char *key) {
  size_t pos;
  if (li_search(arr, len, key, &pos)) {
    return &arr[pos];
  }
  return NULL;
}

static void li_remove_at(DocListItems **arr, size_t *len, size_t pos) {
  free((*arr)[pos].key);
  som_strlist_free(&(*arr)[pos].items);
  memmove(&(*arr)[pos], &(*arr)[pos + 1],
          (*len - pos - 1) * sizeof(DocListItems));
  (*len)--;
}

/* ---- DocListEntry store (byte-sorted, for DocumentJson) ----------------- */

static int le_search(const DocListEntry *arr, size_t len, const char *key,
                     size_t *pos) {
  size_t lo = 0, hi = len;
  while (lo < hi) {
    size_t mid = lo + (hi - lo) / 2;
    int cmp = strcmp(arr[mid].key, key);
    if (cmp == 0) {
      *pos = mid;
      return 1;
    }
    if (cmp < 0) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }
  *pos = lo;
  return 0;
}

static DocListEntry *le_insert(DocListEntry **arr, size_t *len, size_t *cap,
                               const char *key) {
  size_t pos;
  if (le_search(*arr, *len, key, &pos)) {
    return &(*arr)[pos];
  }
  if (*len == *cap) {
    *cap = *cap ? *cap * 2 : 4;
    *arr = (DocListEntry *)realloc(*arr, *cap * sizeof(DocListEntry));
  }
  memmove(&(*arr)[pos + 1], &(*arr)[pos], (*len - pos) * sizeof(DocListEntry));
  (*arr)[pos].key = som_strdup(key);
  (*arr)[pos].seq = 0;
  som_strlist_init(&(*arr)[pos].items);
  som_map_init(&(*arr)[pos].ids);
  (*len)++;
  return &(*arr)[pos];
}

/* ======================================================================== */
/* DocumentJson                                                              */
/* ======================================================================== */

void document_json_init(DocumentJson *d) {
  som_map_init(&d->content);
  d->forms = NULL;
  d->forms_len = 0;
  d->forms_cap = 0;
  d->lists = NULL;
  d->lists_len = 0;
  d->lists_cap = 0;
  som_map_init(&d->headlines);
  som_map_init(&d->code_specs);
  som_map_init(&d->units);
  som_map_init(&d->changes);
}

void document_json_free(DocumentJson *d) {
  som_map_free(&d->content);
  for (size_t i = 0; i < d->forms_len; i++) {
    free(d->forms[i].key);
    som_map_free(&d->forms[i].fields);
  }
  free(d->forms);
  for (size_t i = 0; i < d->lists_len; i++) {
    free(d->lists[i].key);
    som_strlist_free(&d->lists[i].items);
    som_map_free(&d->lists[i].ids);
  }
  free(d->lists);
  som_map_free(&d->headlines);
  som_map_free(&d->code_specs);
  som_map_free(&d->units);
  som_map_free(&d->changes);
  document_json_init(d);
}

void document_json_from_json(const SomJson *v, DocumentJson *out) {
  document_json_init(out);

  const SomJson *content = som_json_get(v, "content");
  if (content != NULL && content->type == SOM_JSON_OBJECT) {
    for (size_t i = 0; i < content->as.object.len; i++) {
      const SomJsonMember *m = &content->as.object.members[i];
      const char *s = som_json_as_str(m->value);
      if (s != NULL) {
        som_map_set(&out->content, m->key, s);
      }
    }
  }

  const SomJson *forms = som_json_get(v, "forms");
  if (forms != NULL && forms->type == SOM_JSON_OBJECT) {
    for (size_t i = 0; i < forms->as.object.len; i++) {
      const SomJsonMember *m = &forms->as.object.members[i];
      if (m->value->type != SOM_JSON_OBJECT) {
        continue;
      }
      DocFormEntry *e = form_get_or_create(&out->forms, &out->forms_len,
                                           &out->forms_cap, m->key);
      for (size_t j = 0; j < m->value->as.object.len; j++) {
        const SomJsonMember *fm = &m->value->as.object.members[j];
        const char *s = som_json_as_str(fm->value);
        if (s != NULL) {
          som_map_set(&e->fields, fm->key, s);
        }
      }
    }
  }

  const SomJson *lists = som_json_get(v, "lists");
  if (lists != NULL && lists->type == SOM_JSON_OBJECT) {
    for (size_t i = 0; i < lists->as.object.len; i++) {
      const SomJsonMember *m = &lists->as.object.members[i];
      DocListEntry *e =
          le_insert(&out->lists, &out->lists_len, &out->lists_cap, m->key);
      long long seq = 0;
      som_json_as_i64(som_json_get(m->value, "seq"), &seq);
      e->seq = seq;
      const SomJson *items = som_json_get(m->value, "items");
      size_t n = som_json_array_len(items);
      for (size_t j = 0; j < n; j++) {
        const char *s = som_json_as_str(som_json_array_at(items, j));
        if (s != NULL) {
          som_strlist_push_copy(&e->items, s);
        }
      }
      const SomJson *ids = som_json_get(m->value, "ids");
      if (ids != NULL && ids->type == SOM_JSON_OBJECT) {
        for (size_t j = 0; j < ids->as.object.len; j++) {
          const SomJsonMember *im = &ids->as.object.members[j];
          const char *s = som_json_as_str(im->value);
          if (s != NULL) {
            som_map_set(&e->ids, im->key, s);
          }
        }
      }
    }
  }

  const SomJson *headlines = som_json_get(v, "headlines");
  if (headlines != NULL && headlines->type == SOM_JSON_OBJECT) {
    for (size_t i = 0; i < headlines->as.object.len; i++) {
      const SomJsonMember *m = &headlines->as.object.members[i];
      const char *s = som_json_as_str(m->value);
      if (s != NULL) {
        som_map_set(&out->headlines, m->key, s);
      }
    }
  }

  const SomJson *code_specs = som_json_get(v, "codeSpecs");
  if (code_specs != NULL && code_specs->type == SOM_JSON_OBJECT) {
    for (size_t i = 0; i < code_specs->as.object.len; i++) {
      const SomJsonMember *m = &code_specs->as.object.members[i];
      const char *s = som_json_as_str(m->value);
      if (s != NULL) {
        som_map_set(&out->code_specs, m->key, s);
      }
    }
  }

  const SomJson *units = som_json_get(v, "units");
  if (units != NULL && units->type == SOM_JSON_OBJECT) {
    for (size_t i = 0; i < units->as.object.len; i++) {
      const SomJsonMember *m = &units->as.object.members[i];
      const char *s = som_json_as_str(m->value);
      if (s != NULL) {
        som_map_set(&out->units, m->key, s);
      }
    }
  }

  const SomJson *changes = som_json_get(v, "changes");
  if (changes != NULL && changes->type == SOM_JSON_OBJECT) {
    for (size_t i = 0; i < changes->as.object.len; i++) {
      const SomJsonMember *m = &changes->as.object.members[i];
      if (m->value != NULL && m->value->type == SOM_JSON_ARRAY) {
        if (m->value->as.array.len == 0)
          continue;
        SomStrList items;
        som_strlist_init(&items);
        for (size_t k = 0; k < m->value->as.array.len; k++) {
          const char *x = som_json_as_str(m->value->as.array.items[k]);
          som_strlist_push_copy(&items, x != NULL ? x : "");
        }
        char *joined = spec_join_changes(&items);
        som_map_set(&out->changes, m->key, joined);
        free(joined);
        som_strlist_free(&items);
      } else {
        const char *x = som_json_as_str(m->value);
        if (x != NULL && x[0] != '\0')
          som_map_set(&out->changes, m->key, x);
      }
    }
  }
}

SomMap *document_json_form_fields(DocumentJson *d, const char *key) {
  DocFormEntry *e =
      form_get_or_create(&d->forms, &d->forms_len, &d->forms_cap, key);
  return &e->fields;
}

DocListEntry *document_json_list_entry(DocumentJson *d, const char *key) {
  return le_insert(&d->lists, &d->lists_len, &d->lists_cap, key);
}

char *document_json_to_canonical_json(const DocumentJson *d) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_putc(&b, '{');
  int first = 1;

  if (d->content.len > 0) {
    first = 0;
    som_buf_puts(&b, "\"content\":{");
    for (size_t i = 0; i < d->content.len; i++) {
      if (i > 0) {
        som_buf_putc(&b, ',');
      }
      char *k = som_json_encode_str(d->content.entries[i].key);
      char *val = som_json_encode_str(d->content.entries[i].val);
      som_buf_puts(&b, k);
      som_buf_putc(&b, ':');
      som_buf_puts(&b, val);
      free(k);
      free(val);
    }
    som_buf_putc(&b, '}');
  }

  if (d->forms_len > 0) {
    if (!first) {
      som_buf_putc(&b, ',');
    }
    first = 0;
    som_buf_puts(&b, "\"forms\":{");
    for (size_t i = 0; i < d->forms_len; i++) {
      if (i > 0) {
        som_buf_putc(&b, ',');
      }
      char *k = som_json_encode_str(d->forms[i].key);
      som_buf_puts(&b, k);
      free(k);
      som_buf_puts(&b, ":{");
      const SomMap *fields = &d->forms[i].fields;
      for (size_t j = 0; j < fields->len; j++) {
        if (j > 0) {
          som_buf_putc(&b, ',');
        }
        char *fk = som_json_encode_str(fields->entries[j].key);
        char *fv = som_json_encode_str(fields->entries[j].val);
        som_buf_puts(&b, fk);
        som_buf_putc(&b, ':');
        som_buf_puts(&b, fv);
        free(fk);
        free(fv);
      }
      som_buf_putc(&b, '}');
    }
    som_buf_putc(&b, '}');
  }

  if (d->lists_len > 0) {
    if (!first) {
      som_buf_putc(&b, ',');
    }
    first = 0;
    som_buf_puts(&b, "\"lists\":{");
    for (size_t i = 0; i < d->lists_len; i++) {
      if (i > 0) {
        som_buf_putc(&b, ',');
      }
      char *k = som_json_encode_str(d->lists[i].key);
      som_buf_puts(&b, k);
      free(k);
      som_buf_puts(&b, ":{\"seq\":");
      som_buf_puti(&b, d->lists[i].seq);
      som_buf_puts(&b, ",\"items\":[");
      const SomStrList *items = &d->lists[i].items;
      for (size_t j = 0; j < items->len; j++) {
        if (j > 0) {
          som_buf_putc(&b, ',');
        }
        char *it = som_json_encode_str(items->items[j]);
        som_buf_puts(&b, it);
        free(it);
      }
      som_buf_putc(&b, ']');
      const SomMap *ids = &d->lists[i].ids;
      if (ids->len > 0) {
        som_buf_puts(&b, ",\"ids\":{");
        for (size_t j = 0; j < ids->len; j++) {
          if (j > 0) {
            som_buf_putc(&b, ',');
          }
          char *ik = som_json_encode_str(ids->entries[j].key);
          char *iv = som_json_encode_str(ids->entries[j].val);
          som_buf_puts(&b, ik);
          som_buf_putc(&b, ':');
          som_buf_puts(&b, iv);
          free(ik);
          free(iv);
        }
        som_buf_putc(&b, '}');
      }
      som_buf_putc(&b, '}');
    }
    som_buf_putc(&b, '}');
  }

  if (d->headlines.len > 0) {
    if (!first) {
      som_buf_putc(&b, ',');
    }
    first = 0;
    som_buf_puts(&b, "\"headlines\":{");
    for (size_t i = 0; i < d->headlines.len; i++) {
      if (i > 0) {
        som_buf_putc(&b, ',');
      }
      char *k = som_json_encode_str(d->headlines.entries[i].key);
      char *val = som_json_encode_str(d->headlines.entries[i].val);
      som_buf_puts(&b, k);
      som_buf_putc(&b, ':');
      som_buf_puts(&b, val);
      free(k);
      free(val);
    }
    som_buf_putc(&b, '}');
  }

  if (d->code_specs.len > 0) {
    if (!first) {
      som_buf_putc(&b, ',');
    }
    first = 0;
    som_buf_puts(&b, "\"codeSpecs\":{");
    for (size_t i = 0; i < d->code_specs.len; i++) {
      if (i > 0) {
        som_buf_putc(&b, ',');
      }
      char *k = som_json_encode_str(d->code_specs.entries[i].key);
      char *val = som_json_encode_str(d->code_specs.entries[i].val);
      som_buf_puts(&b, k);
      som_buf_putc(&b, ':');
      som_buf_puts(&b, val);
      free(k);
      free(val);
    }
    som_buf_putc(&b, '}');
  }

  if (d->units.len > 0) {
    if (!first) {
      som_buf_putc(&b, ',');
    }
    first = 0;
    som_buf_puts(&b, "\"units\":{");
    for (size_t i = 0; i < d->units.len; i++) {
      if (i > 0) {
        som_buf_putc(&b, ',');
      }
      char *k = som_json_encode_str(d->units.entries[i].key);
      char *val = som_json_encode_str(d->units.entries[i].val);
      som_buf_puts(&b, k);
      som_buf_putc(&b, ':');
      som_buf_puts(&b, val);
      free(k);
      free(val);
    }
    som_buf_putc(&b, '}');
  }

  if (d->changes.len > 0) {
    if (!first) {
      som_buf_putc(&b, ',');
    }
    som_buf_puts(&b, "\"changes\":{");
    for (size_t i = 0; i < d->changes.len; i++) {
      if (i > 0) {
        som_buf_putc(&b, ',');
      }
      char *k = som_json_encode_str(d->changes.entries[i].key);
      som_buf_puts(&b, k);
      som_buf_puts(&b, ":[");
      free(k);
      SomStrList items;
      spec_split_changes(d->changes.entries[i].val, &items);
      for (size_t x = 0; x < items.len; x++) {
        if (x > 0)
          som_buf_putc(&b, ',');
        char *val = som_json_encode_str(items.items[x]);
        som_buf_puts(&b, val);
        free(val);
      }
      som_strlist_free(&items);
      som_buf_putc(&b, ']');
    }
    som_buf_putc(&b, '}');
  }

  som_buf_putc(&b, '}');
  return som_buf_take(&b);
}

/* ======================================================================== */
/* SpecDocument                                                             */
/* ======================================================================== */

void spec_document_init(SpecDocument *d) {
  som_map_init(&d->content);
  d->forms = NULL;
  d->forms_len = 0;
  d->forms_cap = 0;
  d->list_items = NULL;
  d->list_items_len = 0;
  d->list_items_cap = 0;
  som_map_init(&d->list_seq);
  som_map_init(&d->item_section_id);
  som_map_init(&d->headline);
  som_map_init(&d->code_spec);
  som_map_init(&d->units);
  som_map_init(&d->changes);
  d->embedded_binding = NULL;
  d->model_version = NULL;
  d->value_index = NULL;
}

void spec_document_free(SpecDocument *d) {
  drop_value_index(d);
  som_map_free(&d->content);
  for (size_t i = 0; i < d->forms_len; i++) {
    free(d->forms[i].key);
    som_map_free(&d->forms[i].fields);
  }
  free(d->forms);
  for (size_t i = 0; i < d->list_items_len; i++) {
    free(d->list_items[i].key);
    som_strlist_free(&d->list_items[i].items);
  }
  free(d->list_items);
  som_map_free(&d->list_seq);
  som_map_free(&d->item_section_id);
  som_map_free(&d->headline);
  som_map_free(&d->code_spec);
  som_map_free(&d->units);
  som_map_free(&d->changes);
  spec_embedded_binding_release(d->embedded_binding);
  free(d->model_version);
  spec_document_init(d);
}

/* --- content --- */

const char *spec_document_content(const SpecDocument *d, const char *path) {
  return som_map_get(&d->content, path);
}

/* Leaf-exact non-empty check; empty leaves are never stored (set_content
 * clears on ""), so a present value is always non-empty (SOM §21). */
int spec_document_has_content(const SpecDocument *d, const char *path) {
  const char *v = spec_document_content(d, path);
  return v != NULL && v[0] != '\0';
}

void spec_document_set_content(SpecDocument *d, const char *path,
                               const char *value) {
  (void)spec_document_try_set_content(d, path, value, NULL);
}

int spec_document_try_set_content(SpecDocument *d, const char *path,
                                  const char *value, SpecEmbeddedError *err) {
  if (value != NULL && value[0] != '\0' && d->embedded_binding != NULL &&
      spec_embedded_binding_has_content_at(d->embedded_binding, path)) {
    char *canonical = spec_embedded_binding_canonical(d->embedded_binding, d,
                                                      path, value, err);
    if (canonical == NULL)
      return 0;
    spec_document_set_content_raw(d, path, canonical);
    free(canonical);
    return 1;
  }
  spec_document_set_content_raw(d, path, value);
  return 1;
}

SpecEmbeddedBinding *spec_document_embedded_binding(const SpecDocument *d) {
  return d->embedded_binding;
}

void spec_document_set_embedded_binding(SpecDocument *d,
                                        SpecEmbeddedBinding *binding) {
  if (binding != NULL)
    spec_embedded_binding_retain(binding);
  spec_embedded_binding_release(d->embedded_binding);
  d->embedded_binding = binding;
}

/* --- heading change ids (SOM §11.2 `changes`) --- */

void spec_split_changes(const char *text, SomStrList *out) {
  som_strlist_init(out);
  const char *from = text;
  for (;;) {
    const char *comma = strchr(from, ',');
    if (comma == NULL) {
      som_strlist_push_copy(out, from);
      return;
    }
    som_strlist_push(out, som_strdup_n(from, (size_t)(comma - from)));
    from = comma + 1;
  }
}

char *spec_join_changes(const SomStrList *items) {
  return som_strlist_join(items, ",");
}

int spec_document_changes(const SpecDocument *d, const char *path,
                          SomStrList *out) {
  const char *text = som_map_get(&d->changes, path);
  if (text == NULL) {
    som_strlist_init(out);
    return 0;
  }
  spec_split_changes(text, out);
  return 1;
}

const char *spec_document_changes_text(const SpecDocument *d,
                                       const char *path) {
  return som_map_get(&d->changes, path);
}

void spec_document_set_changes(SpecDocument *d, const char *path,
                               const SomStrList *items) {
  drop_value_index(d);
  if (items == NULL || items->len == 0) {
    som_map_remove(&d->changes, path);
    return;
  }
  char *joined = spec_join_changes(items);
  som_map_set(&d->changes, path, joined);
  free(joined);
}

void spec_document_changes_paths(const SpecDocument *d, SomStrList *out) {
  som_strlist_init(out);
  for (size_t i = 0; i < d->changes.len; i++)
    som_strlist_push_copy(out, d->changes.entries[i].key);
}

void spec_document_set_content_raw(SpecDocument *d, const char *path,
                                   const char *value) {
  drop_value_index(d);
  if (value == NULL || value[0] == '\0') {
    som_map_remove(&d->content, path);
  } else {
    som_map_set(&d->content, path, value);
  }
}

/* --- forms --- */

const char *spec_document_form_field(const SpecDocument *d, const char *path,
                                     const char *field_name) {
  DocFormEntry *e = form_get(d->forms, d->forms_len, path);
  if (e == NULL) {
    return NULL;
  }
  return som_map_get(&e->fields, field_name);
}

void spec_document_set_form_field(SpecDocument *d, const char *path,
                                  const char *field_name, const char *value) {
  drop_value_index(d);
  if (value == NULL || value[0] == '\0') {
    DocFormEntry *e = form_get(d->forms, d->forms_len, path);
    if (e != NULL) {
      som_map_remove(&e->fields, field_name);
      if (e->fields.len == 0) {
        form_remove(&d->forms, &d->forms_len, path);
      }
    }
    return;
  }
  DocFormEntry *e =
      form_get_or_create(&d->forms, &d->forms_len, &d->forms_cap, path);
  som_map_set(&e->fields, field_name, value);
}

/* --- lists --- */

const SomStrList *spec_document_list_items(const SpecDocument *d,
                                           const char *list_path) {
  DocListItems *e = li_get(d->list_items, d->list_items_len, list_path);
  return e != NULL ? &e->items : NULL;
}

char *spec_document_add_list_item(SpecDocument *d, const char *list_path) {
  drop_value_index(d);
  long long seq = 0;
  const char *cur = som_map_get(&d->list_seq, list_path);
  if (cur != NULL) {
    som_parse_i64(cur, &seq);
  }
  seq += 1;
  char *seq_str = som_format_i64(seq);
  som_map_set(&d->list_seq, list_path, seq_str);
  free(seq_str);

  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, list_path);
  som_buf_putc(&b, '-');
  som_buf_puti(&b, seq);
  char *item_path = som_buf_take(&b);

  DocListItems *e = li_get_or_create(&d->list_items, &d->list_items_len,
                                     &d->list_items_cap, list_path);
  som_strlist_push_copy(&e->items, item_path);
  return item_path;
}

/* --- section ids --- */

/* Returns the list_items key that owns `item_path`, or NULL when none does. */
static const char *owning_list_of(const SpecDocument *d,
                                  const char *item_path) {
  for (size_t i = 0; i < d->list_items_len; i++) {
    if (som_strlist_contains(&d->list_items[i].items, item_path)) {
      return d->list_items[i].key;
    }
  }
  return NULL;
}

/* Writes `*err` (COLLISION) and returns 0 when `id` is already used by an item
 * of `list_path` other than `except_item_path` (NULL for none); else returns 1.
 * `err` may be NULL. */
static int assert_section_id_free(const SpecDocument *d, const char *list_path,
                                  const char *id, const char *except_item_path,
                                  SpecSectionIdError *err) {
  DocListItems *e = li_get(d->list_items, d->list_items_len, list_path);
  if (e != NULL) {
    for (size_t i = 0; i < e->items.len; i++) {
      const char *item_path = e->items.items[i];
      if (except_item_path != NULL &&
          strcmp(item_path, except_item_path) == 0) {
        continue;
      }
      const char *cur = som_map_get(&d->item_section_id, item_path);
      if (cur != NULL && strcmp(cur, id) == 0) {
        if (err != NULL) {
          err->kind = SPEC_SECTION_ID_COLLISION;
          err->id = som_strdup(id);
          err->list_path = som_strdup(list_path);
        }
        return 0;
      }
    }
  }
  return 1;
}

char *spec_document_add_list_item_with_section_id(SpecDocument *d,
                                                  const char *list_path,
                                                  const char *section_id,
                                                  SpecSectionIdError *err) {
  drop_value_index(d);
  if (!assert_section_id_free(d, list_path, section_id, NULL, err)) {
    return NULL;
  }
  char *item_path = spec_document_add_list_item(d, list_path);
  som_map_set(&d->item_section_id, item_path, section_id);
  return item_path;
}

const char *spec_document_item_section_id(const SpecDocument *d,
                                          const char *item_path) {
  return som_map_get(&d->item_section_id, item_path);
}

int spec_document_set_item_section_id(SpecDocument *d, const char *item_path,
                                      const char *id, SpecSectionIdError *err) {
  drop_value_index(d);
  const char *owning = owning_list_of(d, item_path);
  if (owning == NULL) {
    if (err != NULL) {
      err->kind = SPEC_SECTION_ID_NOT_LIVE_ITEM;
      err->item_path = som_strdup(item_path);
    }
    return 0;
  }
  const char *cur = som_map_get(&d->item_section_id, item_path);
  if (cur != NULL && strcmp(cur, id) == 0) {
    return 1;
  }
  /* `owning` points into the store, which assert_section_id_free only reads;
   * copy defensively is unnecessary since no mutation happens before the set.
   */
  if (!assert_section_id_free(d, owning, id, item_path, err)) {
    return 0;
  }
  som_map_set(&d->item_section_id, item_path, id);
  return 1;
}

void spec_document_list_item_section_ids(const SpecDocument *d,
                                         const char *list_path,
                                         SomStrList *out) {
  som_strlist_init(out);
  DocListItems *e = li_get(d->list_items, d->list_items_len, list_path);
  if (e == NULL) {
    return;
  }
  for (size_t i = 0; i < e->items.len; i++) {
    const char *id = som_map_get(&d->item_section_id, e->items.items[i]);
    if (id != NULL) {
      som_strlist_push_copy(out, id);
    }
  }
}

static void purge_under(SpecDocument *d, const char *prefix) {
  drop_value_index(d);
  for (size_t i = 0; i < d->content.len;) {
    if (is_under(d->content.entries[i].key, prefix)) {
      free(d->content.entries[i].key);
      free(d->content.entries[i].val);
      memmove(&d->content.entries[i], &d->content.entries[i + 1],
              (d->content.len - i - 1) * sizeof(SomMapEntry));
      d->content.len--;
    } else {
      i++;
    }
  }
  for (size_t i = 0; i < d->forms_len;) {
    if (is_under(d->forms[i].key, prefix)) {
      free(d->forms[i].key);
      som_map_free(&d->forms[i].fields);
      memmove(&d->forms[i], &d->forms[i + 1],
              (d->forms_len - i - 1) * sizeof(DocFormEntry));
      d->forms_len--;
    } else {
      i++;
    }
  }
  for (size_t i = 0; i < d->list_items_len;) {
    if (is_under(d->list_items[i].key, prefix)) {
      li_remove_at(&d->list_items, &d->list_items_len, i);
    } else {
      i++;
    }
  }
  for (size_t i = 0; i < d->list_seq.len;) {
    if (is_under(d->list_seq.entries[i].key, prefix)) {
      free(d->list_seq.entries[i].key);
      free(d->list_seq.entries[i].val);
      memmove(&d->list_seq.entries[i], &d->list_seq.entries[i + 1],
              (d->list_seq.len - i - 1) * sizeof(SomMapEntry));
      d->list_seq.len--;
    } else {
      i++;
    }
  }
  for (size_t i = 0; i < d->item_section_id.len;) {
    if (is_under(d->item_section_id.entries[i].key, prefix)) {
      free(d->item_section_id.entries[i].key);
      free(d->item_section_id.entries[i].val);
      memmove(&d->item_section_id.entries[i],
              &d->item_section_id.entries[i + 1],
              (d->item_section_id.len - i - 1) * sizeof(SomMapEntry));
      d->item_section_id.len--;
    } else {
      i++;
    }
  }
  for (size_t i = 0; i < d->headline.len;) {
    if (is_under(d->headline.entries[i].key, prefix)) {
      free(d->headline.entries[i].key);
      free(d->headline.entries[i].val);
      memmove(&d->headline.entries[i], &d->headline.entries[i + 1],
              (d->headline.len - i - 1) * sizeof(SomMapEntry));
      d->headline.len--;
    } else {
      i++;
    }
  }
  for (size_t i = 0; i < d->code_spec.len;) {
    if (is_under(d->code_spec.entries[i].key, prefix)) {
      free(d->code_spec.entries[i].key);
      free(d->code_spec.entries[i].val);
      memmove(&d->code_spec.entries[i], &d->code_spec.entries[i + 1],
              (d->code_spec.len - i - 1) * sizeof(SomMapEntry));
      d->code_spec.len--;
    } else {
      i++;
    }
  }
  for (size_t i = 0; i < d->units.len;) {
    if (is_under(d->units.entries[i].key, prefix)) {
      free(d->units.entries[i].key);
      free(d->units.entries[i].val);
      memmove(&d->units.entries[i], &d->units.entries[i + 1],
              (d->units.len - i - 1) * sizeof(SomMapEntry));
      d->units.len--;
    } else {
      i++;
    }
  }
  for (size_t i = 0; i < d->changes.len;) {
    if (is_under(d->changes.entries[i].key, prefix)) {
      free(d->changes.entries[i].key);
      free(d->changes.entries[i].val);
      memmove(&d->changes.entries[i], &d->changes.entries[i + 1],
              (d->changes.len - i - 1) * sizeof(SomMapEntry));
      d->changes.len--;
    } else {
      i++;
    }
  }
}

void spec_document_remove_values_under(SpecDocument *d, const char *prefix) {
  drop_value_index(d);
  purge_under(d, prefix);
}

int spec_document_remove_list_item(SpecDocument *d, const char *item_path) {
  drop_value_index(d);
  size_t owning = d->list_items_len;
  for (size_t i = 0; i < d->list_items_len && owning == d->list_items_len;
       i++) {
    if (som_strlist_contains(&d->list_items[i].items, item_path)) {
      owning = i;
    }
  }
  if (owning == d->list_items_len) {
    return 0;
  }
  SomStrList *items = &d->list_items[owning].items;
  for (size_t j = 0; j < items->len; j++) {
    if (strcmp(items->items[j], item_path) == 0) {
      som_strlist_remove_at(items, j);
      break;
    }
  }
  if (items->len == 0) {
    li_remove_at(&d->list_items, &d->list_items_len, owning);
  }
  purge_under(d, item_path);
  return 1;
}

/* --- headlines (YRD3) --- */

const char *spec_document_headline(const SpecDocument *d, const char *path) {
  return som_map_get(&d->headline, path);
}

void spec_document_set_headline(SpecDocument *d, const char *path,
                                const char *value) {
  drop_value_index(d);
  if (value == NULL || value[0] == '\0') {
    som_map_remove(&d->headline, path);
  } else {
    som_map_set(&d->headline, path, value);
  }
}

void spec_document_headline_paths(const SpecDocument *d, SomStrList *out) {
  som_strlist_init(out);
  for (size_t i = 0; i < d->headline.len; i++) {
    som_strlist_push_copy(out, d->headline.entries[i].key);
  }
}

/* --- codeSpec (codespecs_mapping.md §9.2) --- */

const char *spec_document_code_spec(const SpecDocument *d, const char *path) {
  return som_map_get(&d->code_spec, path);
}

void spec_document_set_code_spec(SpecDocument *d, const char *path,
                                 const char *value) {
  drop_value_index(d);
  if (value == NULL || value[0] == '\0') {
    som_map_remove(&d->code_spec, path);
  } else {
    som_map_set(&d->code_spec, path, value);
  }
}

void spec_document_code_spec_paths(const SpecDocument *d, SomStrList *out) {
  som_strlist_init(out);
  for (size_t i = 0; i < d->code_spec.len; i++) {
    som_strlist_push_copy(out, d->code_spec.entries[i].key);
  }
}

/* --- units (SOM §11.2) --- */

const char *spec_document_units(const SpecDocument *d, const char *path) {
  return som_map_get(&d->units, path);
}

void spec_document_set_units(SpecDocument *d, const char *path,
                             const char *value) {
  drop_value_index(d);
  if (value == NULL || value[0] == '\0') {
    som_map_remove(&d->units, path);
  } else {
    som_map_set(&d->units, path, value);
  }
}

void spec_document_units_paths(const SpecDocument *d, SomStrList *out) {
  som_strlist_init(out);
  for (size_t i = 0; i < d->units.len; i++) {
    som_strlist_push_copy(out, d->units.entries[i].key);
  }
}

/* --- queries --- */

int spec_document_is_empty(const SpecDocument *d) {
  return d->content.len == 0 && d->forms_len == 0 && d->list_items_len == 0 &&
         d->headline.len == 0 && d->code_spec.len == 0 && d->units.len == 0 &&
         d->changes.len == 0;
}

int spec_document_has_values_under(const SpecDocument *d, const char *prefix) {
  if (d->value_index == NULL) {
    /* A lazily built cache: logically const, so the query may fill it. */
    ((SpecDocument *)d)->value_index = build_value_index(d);
  }
  size_t n = strlen(prefix);
  return vi_find(d->value_index, prefix, n, vi_hash(prefix, n)) != (size_t)-1;
}

void spec_document_content_paths(const SpecDocument *d, SomStrList *out) {
  som_strlist_init(out);
  for (size_t i = 0; i < d->content.len; i++) {
    som_strlist_push_copy(out, d->content.entries[i].key);
  }
}

void spec_document_form_paths(const SpecDocument *d, SomStrList *out) {
  som_strlist_init(out);
  for (size_t i = 0; i < d->forms_len; i++) {
    som_strlist_push_copy(out, d->forms[i].key);
  }
}

void spec_document_list_paths(const SpecDocument *d, SomStrList *out) {
  som_strlist_init(out);
  for (size_t i = 0; i < d->list_items_len; i++) {
    som_strlist_push_copy(out, d->list_items[i].key);
  }
}

void spec_document_form_field_names(const SpecDocument *d, const char *path,
                                    SomStrList *out) {
  som_strlist_init(out);
  DocFormEntry *e = form_get(d->forms, d->forms_len, path);
  if (e == NULL) {
    return;
  }
  for (size_t i = 0; i < e->fields.len; i++) {
    som_strlist_push_copy(out, e->fields.entries[i].key);
  }
}

size_t spec_document_list_item_count(const SpecDocument *d,
                                     const char *list_path) {
  DocListItems *e = li_get(d->list_items, d->list_items_len, list_path);
  return e != NULL ? e->items.len : 0;
}

/* --- persistence --- */

void spec_document_to_json(const SpecDocument *d, DocumentJson *out) {
  document_json_init(out);
  for (size_t i = 0; i < d->content.len; i++) {
    som_map_set(&out->content, d->content.entries[i].key,
                d->content.entries[i].val);
  }
  for (size_t i = 0; i < d->forms_len; i++) {
    DocFormEntry *e = form_get_or_create(&out->forms, &out->forms_len,
                                         &out->forms_cap, d->forms[i].key);
    for (size_t j = 0; j < d->forms[i].fields.len; j++) {
      som_map_set(&e->fields, d->forms[i].fields.entries[j].key,
                  d->forms[i].fields.entries[j].val);
    }
  }
  for (size_t i = 0; i < d->list_items_len; i++) {
    DocListEntry *e = le_insert(&out->lists, &out->lists_len, &out->lists_cap,
                                d->list_items[i].key);
    long long seq = 0;
    const char *cur = som_map_get(&d->list_seq, d->list_items[i].key);
    if (cur != NULL) {
      som_parse_i64(cur, &seq);
    } else {
      seq = (long long)d->list_items[i].items.len;
    }
    e->seq = seq;
    som_strlist_copy(&e->items, &d->list_items[i].items);
    for (size_t j = 0; j < d->list_items[i].items.len; j++) {
      const char *item_path = d->list_items[i].items.items[j];
      const char *id = som_map_get(&d->item_section_id, item_path);
      if (id != NULL) {
        som_map_set(&e->ids, item_path, id);
      }
    }
  }
  for (size_t i = 0; i < d->headline.len; i++) {
    som_map_set(&out->headlines, d->headline.entries[i].key,
                d->headline.entries[i].val);
  }
  for (size_t i = 0; i < d->code_spec.len; i++) {
    som_map_set(&out->code_specs, d->code_spec.entries[i].key,
                d->code_spec.entries[i].val);
  }
  for (size_t i = 0; i < d->units.len; i++) {
    som_map_set(&out->units, d->units.entries[i].key, d->units.entries[i].val);
  }
  for (size_t i = 0; i < d->changes.len; i++) {
    som_map_set(&out->changes, d->changes.entries[i].key,
                d->changes.entries[i].val);
  }
}

void spec_document_load_json(SpecDocument *d, const DocumentJson *j) {
  drop_value_index(d);
  /* clear all stores */
  som_map_clear(&d->content);
  for (size_t i = 0; i < d->forms_len; i++) {
    free(d->forms[i].key);
    som_map_free(&d->forms[i].fields);
  }
  d->forms_len = 0;
  for (size_t i = 0; i < d->list_items_len; i++) {
    free(d->list_items[i].key);
    som_strlist_free(&d->list_items[i].items);
  }
  d->list_items_len = 0;
  som_map_clear(&d->list_seq);
  som_map_clear(&d->item_section_id);
  som_map_clear(&d->headline);
  som_map_clear(&d->code_spec);
  som_map_clear(&d->units);
  som_map_clear(&d->changes);

  for (size_t i = 0; i < j->content.len; i++) {
    som_map_set(&d->content, j->content.entries[i].key,
                j->content.entries[i].val);
  }
  for (size_t i = 0; i < j->forms_len; i++) {
    if (j->forms[i].fields.len == 0) {
      continue;
    }
    DocFormEntry *e = form_get_or_create(&d->forms, &d->forms_len,
                                         &d->forms_cap, j->forms[i].key);
    for (size_t k = 0; k < j->forms[i].fields.len; k++) {
      som_map_set(&e->fields, j->forms[i].fields.entries[k].key,
                  j->forms[i].fields.entries[k].val);
    }
  }
  for (size_t i = 0; i < j->lists_len; i++) {
    if (j->lists[i].items.len == 0) {
      continue;
    }
    DocListItems *e = li_get_or_create(&d->list_items, &d->list_items_len,
                                       &d->list_items_cap, j->lists[i].key);
    som_strlist_copy(&e->items, &j->lists[i].items);
    long long seq = j->lists[i].seq != 0 ? j->lists[i].seq
                                         : (long long)j->lists[i].items.len;
    char *seq_str = som_format_i64(seq);
    som_map_set(&d->list_seq, j->lists[i].key, seq_str);
    free(seq_str);
    for (size_t k = 0; k < j->lists[i].ids.len; k++) {
      som_map_set(&d->item_section_id, j->lists[i].ids.entries[k].key,
                  j->lists[i].ids.entries[k].val);
    }
  }
  for (size_t i = 0; i < j->headlines.len; i++) {
    if (j->headlines.entries[i].val[0] == '\0') {
      continue; /* skip empty values (YRD3) */
    }
    som_map_set(&d->headline, j->headlines.entries[i].key,
                j->headlines.entries[i].val);
  }
  for (size_t i = 0; i < j->code_specs.len; i++) {
    if (j->code_specs.entries[i].val[0] == '\0') {
      continue; /* skip empty values (codespecs_mapping.md §9.2) */
    }
    som_map_set(&d->code_spec, j->code_specs.entries[i].key,
                j->code_specs.entries[i].val);
  }
  for (size_t i = 0; i < j->units.len; i++) {
    if (j->units.entries[i].val[0] == '\0') {
      continue; /* skip empty values (SOM §11.2) */
    }
    som_map_set(&d->units, j->units.entries[i].key, j->units.entries[i].val);
  }
  for (size_t i = 0; i < j->changes.len; i++) {
    if (j->changes.entries[i].val[0] == '\0') {
      continue;
    }
    som_map_set(&d->changes, j->changes.entries[i].key,
                j->changes.entries[i].val);
  }
}

/* --- moving a list item (vsctsa44) --- */

void spec_list_move_error_init(SpecListMoveError *err) {
  err->kind = SPEC_LIST_MOVE_OK;
  err->message = NULL;
}

void spec_list_move_error_free(SpecListMoveError *err) {
  free(err->message);
  spec_list_move_error_init(err);
}

const char *spec_list_move_error_name(SpecListMoveErrorKind kind) {
  switch (kind) {
  case SPEC_LIST_MOVE_ARGUMENT:
    return "argument";
  case SPEC_LIST_MOVE_RANGE:
    return "range";
  case SPEC_LIST_MOVE_COLLISION:
    return "collision";
  case SPEC_LIST_MOVE_OK:
    break;
  }
  return "";
}

void spec_list_item_move_init(SpecListItemMove *m) {
  m->path = NULL;
  som_strlist_init(&m->renamed_from);
  som_strlist_init(&m->renamed_to);
  som_strlist_init(&m->pinned_paths);
  som_strlist_init(&m->pinned_ids);
}

void spec_list_item_move_free(SpecListItemMove *m) {
  free(m->path);
  som_strlist_free(&m->renamed_from);
  som_strlist_free(&m->renamed_to);
  som_strlist_free(&m->pinned_paths);
  som_strlist_free(&m->pinned_ids);
  spec_list_item_move_init(m);
}

/* Writes a refusal into `*err` (when non-NULL) with a formatted message. */
static void set_move_err(SpecListMoveError *err, SpecListMoveErrorKind kind,
                         const char *fmt, ...) {
  if (err == NULL) {
    return;
  }
  va_list ap;
  va_start(ap, fmt);
  int n = vsnprintf(NULL, 0, fmt, ap);
  va_end(ap);
  char *msg = (char *)malloc(n > 0 ? (size_t)n + 1 : 1);
  msg[0] = '\0';
  if (n > 0) {
    va_start(ap, fmt);
    vsnprintf(msg, (size_t)n + 1, fmt, ap);
    va_end(ap);
  }
  free(err->message);
  err->kind = kind;
  err->message = msg;
}

char *spec_rekey_path(const char *key, const SomStrList *renamed_from,
                      const SomStrList *renamed_to) {
  for (size_t i = 0; i < renamed_from->len && i < renamed_to->len; i++) {
    const char *old = renamed_from->items[i];
    if (is_under(key, old)) {
      size_t n = strlen(old);
      SomBuf b;
      som_buf_init(&b);
      som_buf_puts(&b, renamed_to->items[i]);
      som_buf_puts(&b, key + n);
      return som_buf_take(&b);
    }
  }
  return som_strdup(key);
}

/* Whether `s` (from its start) matches `.+<segs[i]>.+<segs[i+1]>…` to its
 * end — the tail of the anchored pattern regex, `.` excluding line breaks as
 * a Dart RegExp's does. */
static int pattern_tail_matches(const SomStrList *segs, size_t i,
                                const char *s) {
  if (i == segs->len) {
    return *s == '\0';
  }
  const char *seg = segs->items[i];
  size_t n = strlen(seg);
  for (size_t k = 1; s[k - 1] != '\0'; k++) {
    if (s[k - 1] == '\n' || s[k - 1] == '\r') {
      return 0;
    }
    if (strncmp(s + k, seg, n) == 0 &&
        pattern_tail_matches(segs, i + 1, s + k + n)) {
      return 1;
    }
  }
  return 0;
}

/* Whether `id` fits the `@SectionIdPattern` `pattern`: each `xxx` stands for
 * one or more characters, everything else is literal, the whole id must match
 * (the Dart `_sectionIdFitsPattern`). */
static int section_id_fits_pattern(const char *pattern, const char *id) {
  SomStrList segs;
  som_strlist_init(&segs);
  const char *p = pattern;
  const char *xxx;
  while ((xxx = strstr(p, "xxx")) != NULL) {
    som_strlist_push(&segs, som_strdup_n(p, (size_t)(xxx - p)));
    p = xxx + 3;
  }
  som_strlist_push_copy(&segs, p);
  size_t n0 = strlen(segs.items[0]);
  int fits = strncmp(id, segs.items[0], n0) == 0 &&
             pattern_tail_matches(&segs, 1, id + n0);
  som_strlist_free(&segs);
  return fits;
}

/* The id an item of `list` (described by `field`, NULL when unresolved) is
 * identified by at 1-based `position`. Owned result. */
static char *move_effective_id(const char *stored_id, const SpecField *field,
                               const char *list, long long position) {
  const char *pattern = field != NULL ? field->section_id_pattern : NULL;
  const char *stem;
  if (field != NULL && field->name != NULL) {
    stem = field->name;
  } else {
    const char *slash = strrchr(list, '/');
    stem = slash != NULL ? slash + 1 : list;
  }
  return spec_effective_list_item_section_id(stored_id, pattern, position,
                                             stem);
}

/* Inserts `owned` at `index` (0 ≤ index ≤ len) of `l`. */
static void strlist_insert(SomStrList *l, size_t index, char *owned) {
  som_strlist_push(l, owned);
  memmove(&l->items[index + 1], &l->items[index],
          (l->len - 1 - index) * sizeof(char *));
  l->items[index] = owned;
}

/* Renumbers `items` (the new order of `list`) into `m`'s renames and pins:
 * the Dart `renumber`. `before` maps every affected item to its effective id
 * before the move; `crossing_item` is the moved item when it crossed lists,
 * else NULL. */
static void move_renumber(const SpecDocument *d, const char *list,
                          const SomStrList *items, const SpecField *field,
                          const SomMap *before, const char *crossing_item,
                          SpecListItemMove *m) {
  for (size_t i = 0; i < items->len; i++) {
    const char *old = items->items[i];
    char *now = spec_list_item_path(list, (long long)i + 1);
    if (strcmp(old, now) != 0) {
      som_strlist_push_copy(&m->renamed_from, old);
      som_strlist_push(&m->renamed_to, now);
    } else {
      free(now);
    }
    if (som_map_get(&d->item_section_id, old) != NULL ||
        (crossing_item != NULL && strcmp(old, crossing_item) == 0)) {
      continue;
    }
    char *positional = move_effective_id(NULL, field, list, (long long)i + 1);
    const char *was = som_map_get(before, old);
    if (was != NULL && strcmp(positional, was) != 0) {
      som_strlist_push_copy(&m->pinned_paths, old);
      som_strlist_push_copy(&m->pinned_ids, was);
    }
    free(positional);
  }
}

/* Replaces `*m` with a copy whose every key is re-keyed by the renames
 * (a later entry wins a key two entries re-key to, as in a Dart map). */
static void rekey_map(SomMap *m, const SomStrList *from, const SomStrList *to) {
  SomMap out;
  som_map_init(&out);
  for (size_t i = 0; i < m->len; i++) {
    char *k = spec_rekey_path(m->entries[i].key, from, to);
    som_map_set(&out, k, m->entries[i].val);
    free(k);
  }
  som_map_free(m);
  *m = out;
}

/* Sets the items of list `key` in `arr` to `items` re-keyed (created when
 * absent). */
static void set_rekeyed_items(DocListItems **arr, size_t *len, size_t *cap,
                              const char *key, const SomStrList *items,
                              const SomStrList *from, const SomStrList *to) {
  DocListItems *e = li_get_or_create(arr, len, cap, key);
  som_strlist_free(&e->items);
  som_strlist_init(&e->items);
  for (size_t i = 0; i < items->len; i++) {
    som_strlist_push(&e->items, spec_rekey_path(items->items[i], from, to));
  }
}

int spec_document_move_list_item(SpecDocument *d, const SpecModel *model,
                                 const char *item_path, long long to_index,
                                 const char *to_list, SpecListItemMove *out,
                                 SpecListMoveError *err) {
  drop_value_index(d);
  spec_list_item_move_init(out);
  const char *owning = owning_list_of(d, item_path);
  if (owning == NULL) {
    set_move_err(err, SPEC_LIST_MOVE_ARGUMENT,
                 "itemPath \"%s\": not a live list item", item_path);
    return 0;
  }
  /* Copies: `item_path` and `to_list` may be borrowed from the stores the
   * move replaces. */
  char *item = som_strdup(item_path);
  char *from = som_strdup(owning);
  char *to = som_strdup(to_list != NULL ? to_list : from);
  int cross = strcmp(to, from) != 0;

  SpecReflection refl = spec_reflection_make(model);
  SpecResolution from_res, to_res;
  int has_from = spec_reflection_resolve(&refl, from, &from_res);
  int has_to = spec_reflection_resolve(&refl, to, &to_res);
  const SpecField *from_field = has_from ? from_res.field : NULL;
  const SpecField *to_field = has_to ? to_res.field : NULL;

  int ok = 0;
  SomStrList from_items, to_own;
  som_strlist_init(&from_items);
  som_strlist_init(&to_own);
  SomMap before;
  som_map_init(&before);

  if (to_field == NULL || strcmp(to_field->kind, SPEC_FIELD_KIND_LIST) != 0) {
    set_move_err(err, SPEC_LIST_MOVE_ARGUMENT,
                 "toList \"%s\": not a list of the model", to);
    goto done;
  }
  if (cross && (from_field == NULL || strcmp(to_field->element_type,
                                             from_field->element_type) != 0)) {
    set_move_err(err, SPEC_LIST_MOVE_ARGUMENT,
                 "toList \"%s\": holds %s, but the item is a %s — an item "
                 "moves only between lists of its own element class",
                 to, to_field->element_type,
                 from_field != NULL ? from_field->element_type : "null");
    goto done;
  }
  const char *stored_id = som_map_get(&d->item_section_id, item);
  if (cross && stored_id != NULL) {
    const char *pattern = to_field->section_id_pattern;
    if (pattern != NULL && pattern[0] != '\0' &&
        !section_id_fits_pattern(pattern, stored_id)) {
      set_move_err(err, SPEC_LIST_MOVE_ARGUMENT,
                   "itemPath \"%s\": section id \"%s\" does not fit the "
                   "destination pattern %s — set an id that does before "
                   "moving the item",
                   item, stored_id, pattern);
      goto done;
    }
    if (!assert_section_id_free(d, to, stored_id, NULL, NULL)) {
      set_move_err(err, SPEC_LIST_MOVE_COLLISION,
                   "section id \"%s\" is already used in list \"%s\"",
                   stored_id, to);
      goto done;
    }
  }

  /* The new orders. */
  const SomStrList *from_old = spec_document_list_items(d, from);
  for (size_t i = 0; i < from_old->len; i++) {
    if (strcmp(from_old->items[i], item) != 0) {
      som_strlist_push_copy(&from_items, from_old->items[i]);
    }
  }
  const SomStrList *to_old = cross ? spec_document_list_items(d, to) : NULL;
  if (to_old != NULL) {
    som_strlist_copy(&to_own, to_old);
  }
  SomStrList *to_items = cross ? &to_own : &from_items;
  if (to_index < 0 || to_index > (long long)to_items->len) {
    set_move_err(err, SPEC_LIST_MOVE_RANGE, "toIndex %lld: not in range 0..%zu",
                 to_index, to_items->len);
    goto done;
  }
  strlist_insert(to_items, (size_t)to_index, som_strdup(item));

  /* Each affected item's effective id before the move, so an anonymous item
   * keeps its identity when its position changes. */
  for (size_t i = 0; i < from_old->len; i++) {
    const char *p = from_old->items[i];
    char *id = move_effective_id(som_map_get(&d->item_section_id, p),
                                 from_field, from, (long long)i + 1);
    som_map_set(&before, p, id);
    free(id);
  }
  for (size_t i = 0; to_old != NULL && i < to_old->len; i++) {
    const char *p = to_old->items[i];
    char *id = move_effective_id(som_map_get(&d->item_section_id, p), to_field,
                                 to, (long long)i + 1);
    som_map_set(&before, p, id);
    free(id);
  }

  /* Old → new item paths, and the ids anonymous items must now store. */
  move_renumber(d, from, &from_items, from_field, &before, NULL, out);
  if (cross) {
    move_renumber(d, to, &to_own, to_field, &before, item, out);
  }
  const SomStrList *rf = &out->renamed_from;
  const SomStrList *rt = &out->renamed_to;

  rekey_map(&d->content, rf, rt);
  rekey_map(&d->headline, rf, rt);
  rekey_map(&d->code_spec, rf, rt);
  rekey_map(&d->units, rf, rt);
  rekey_map(&d->changes, rf, rt);
  rekey_map(&d->item_section_id, rf, rt);
  for (size_t i = 0; i < out->pinned_paths.len; i++) {
    char *k = spec_rekey_path(out->pinned_paths.items[i], rf, rt);
    som_map_set(&d->item_section_id, k, out->pinned_ids.items[i]);
    free(k);
  }
  rekey_map(&d->list_seq, rf, rt);

  DocFormEntry *forms = NULL;
  size_t forms_len = 0, forms_cap = 0;
  for (size_t i = 0; i < d->forms_len; i++) {
    char *k = spec_rekey_path(d->forms[i].key, rf, rt);
    DocFormEntry *e = form_get_or_create(&forms, &forms_len, &forms_cap, k);
    free(k);
    som_map_free(&e->fields);
    e->fields = d->forms[i].fields; /* move */
    free(d->forms[i].key);
  }
  free(d->forms);
  d->forms = forms;
  d->forms_len = forms_len;
  d->forms_cap = forms_cap;

  DocListItems *lists = NULL;
  size_t lists_len = 0, lists_cap = 0;
  for (size_t i = 0; i < d->list_items_len; i++) {
    char *k = spec_rekey_path(d->list_items[i].key, rf, rt);
    set_rekeyed_items(&lists, &lists_len, &lists_cap, k,
                      &d->list_items[i].items, rf, rt);
    free(k);
  }
  char *new_from = spec_rekey_path(from, rf, rt);
  set_rekeyed_items(&lists, &lists_len, &lists_cap, new_from, &from_items, rf,
                    rt);
  char *seq = som_format_i64((long long)from_items.len);
  som_map_set(&d->list_seq, new_from, seq);
  free(seq);
  free(new_from);
  if (cross) {
    char *new_to = spec_rekey_path(to, rf, rt);
    set_rekeyed_items(&lists, &lists_len, &lists_cap, new_to, &to_own, rf, rt);
    seq = som_format_i64((long long)to_own.len);
    som_map_set(&d->list_seq, new_to, seq);
    free(seq);
    free(new_to);
  }
  for (size_t i = 0; i < lists_len;) {
    if (lists[i].items.len == 0) {
      li_remove_at(&lists, &lists_len, i);
    } else {
      i++;
    }
  }
  for (size_t i = 0; i < d->list_items_len; i++) {
    free(d->list_items[i].key);
    som_strlist_free(&d->list_items[i].items);
  }
  free(d->list_items);
  d->list_items = lists;
  d->list_items_len = lists_len;
  d->list_items_cap = lists_cap;

  out->path = spec_rekey_path(item, rf, rt);
  for (size_t i = 0; i < out->pinned_paths.len; i++) {
    char *k = spec_rekey_path(out->pinned_paths.items[i], rf, rt);
    free(out->pinned_paths.items[i]);
    out->pinned_paths.items[i] = k;
  }
  ok = 1;

done:
  som_map_free(&before);
  som_strlist_free(&from_items);
  som_strlist_free(&to_own);
  if (has_from) {
    spec_resolution_free(&from_res);
  }
  if (has_to) {
    spec_resolution_free(&to_res);
  }
  free(from);
  free(to);
  free(item);
  if (!ok) {
    spec_list_item_move_free(out);
  }
  return ok;
}

/* --- one-call loading (SOM §21) --- */

SpecDocument *spec_document_from_yaml(const char *yaml, const SomMetaTree *tree,
                                      char **err) {
  SpecYamlContents decoded;
  if (!decode_yaml(yaml, tree, &decoded, err)) {
    return NULL;
  }
  SpecDocument *d = (SpecDocument *)malloc(sizeof(SpecDocument));
  *d = decoded.document; /* move the decoded document (model version stamped) */
  if (spec_tree_has_embedded(tree)) {
    SpecEmbeddedBinding *b = spec_embedded_binding_of_tree(tree, NULL);
    spec_document_set_embedded_binding(d, b);
    spec_embedded_binding_release(b);
  }
  yaml_value_free(decoded.review);
  free(decoded.model_version);
  return d;
}

SpecDocument *spec_document_from_file(const char *path, const SomMetaTree *tree,
                                      char **err) {
  FILE *f = fopen(path, "rb");
  if (f == NULL) {
    if (err != NULL) {
      SomBuf b;
      som_buf_init(&b);
      som_buf_puts(&b, "cannot read file: ");
      som_buf_puts(&b, path);
      *err = som_buf_take(&b);
    }
    return NULL;
  }
  SomBuf b;
  som_buf_init(&b);
  char chunk[4096];
  size_t n;
  while ((n = fread(chunk, 1, sizeof(chunk), f)) > 0) {
    som_buf_putn(&b, chunk, n);
  }
  fclose(f);
  char *text = som_buf_take(&b);
  SpecDocument *d = spec_document_from_yaml(text, tree, err);
  free(text);
  return d;
}
