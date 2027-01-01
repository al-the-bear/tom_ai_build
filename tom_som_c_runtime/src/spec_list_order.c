/* spec_list_order — see src/spec_list_order_internal.h. A port of the Dart
 * `spec_list_order.dart`. */
#include "spec_list_order_internal.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "spec_document_set_internal.h"

char *spec_list_item_id(const SpecReflection *refl, const SpecDocument *doc,
                        const char *item) {
  return spec_set_effective_item_id(refl, doc, item);
}

char *spec_list_renamed_path(const SomMap *renamed, const char *path) {
  const SomMapEntry *best = NULL;
  size_t best_len = 0;
  for (size_t i = 0; renamed != NULL && i < renamed->len; i++) {
    const char *old = renamed->entries[i].key;
    size_t n = strlen(old);
    if (strncmp(path, old, n) != 0 || (path[n] != '\0' && path[n] != '/'))
      continue;
    if (best == NULL || n > best_len) {
      best = &renamed->entries[i];
      best_len = n;
    }
  }
  if (best == NULL)
    return som_strdup(path);
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, best->val);
  som_buf_puts(&b, path + best_len);
  return som_buf_take(&b);
}

/* `key` after one step's `map` (item path -> new item path): itself, or the
 * item it lies beneath (one of its prefixes ending at a '/') renamed. Owned. */
static char *rename_key(const char *key, const SomMap *map) {
  if (map->len == 0)
    return som_strdup(key);
  const char *hit = som_map_get(map, key);
  if (hit != NULL)
    return som_strdup(hit);
  for (const char *at = strchr(key, '/'); at != NULL && at > key;
       at = strchr(at + 1, '/')) {
    char *prefix = som_strdup_n(key, (size_t)(at - key));
    const char *to = som_map_get(map, prefix);
    free(prefix);
    if (to != NULL) {
      SomBuf b;
      som_buf_init(&b);
      som_buf_puts(&b, to);
      som_buf_puts(&b, at);
      return som_buf_take(&b);
    }
  }
  return som_strdup(key);
}

static void rename_store(SomMap *store, const SomMap *map) {
  SomMap next;
  som_map_init(&next);
  for (size_t i = 0; i < store->len; i++) {
    char *k = rename_key(store->entries[i].key, map);
    som_map_set(&next, k, store->entries[i].val);
    free(k);
  }
  som_map_free(store);
  *store = next;
}

static size_t segments(const char *path) {
  size_t n = 1;
  for (const char *p = path; *p; p++)
    n += *p == '/';
  return n;
}

/* Deepest path first; the key breaks ties, so the pass is the same in every
 * runtime. */
static int deeper_first(const void *a, const void *b) {
  const char *x = *(const char *const *)a;
  const char *y = *(const char *const *)b;
  size_t sx = segments(x), sy = segments(y);
  if (sx != sy)
    return sx > sy ? -1 : 1;
  return strcmp(x, y);
}

/* The order given for `list`, or NULL. */
static const SomStrList *order_of(const SomStrList *order_lists,
                                  const SomStrList *orders, const char *list) {
  for (size_t i = 0; order_lists != NULL && i < order_lists->len; i++) {
    if (strcmp(order_lists->items[i], list) == 0)
      return &orders[i];
  }
  return NULL;
}

static char *item_at(const char *list, size_t position) {
  char num[32];
  snprintf(num, sizeof(num), "%zu", position);
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, list);
  som_buf_putc(&b, '-');
  som_buf_puts(&b, num);
  return som_buf_take(&b);
}

/* Lists already positional, in their order, with an exact counter. */
static int positional(const DocListEntry *e, const SomStrList *order) {
  const SomStrList *items = &e->items;
  if (order != NULL) {
    for (size_t i = 0; i < order->len; i++) {
      if (i >= items->len || strcmp(order->items[i], items->items[i]) != 0)
        return 0;
    }
  }
  for (size_t i = 0; i < items->len; i++) {
    char *want = item_at(e->key, i + 1);
    int same = strcmp(items->items[i], want) == 0;
    free(want);
    if (!same)
      return 0;
  }
  return e->seq == (long long)items->len;
}

void spec_list_renumber(const SpecModel *model, SpecDocument *doc,
                        const SomStrList *order_lists, const SomStrList *orders,
                        SomMap *renamed) {
  som_map_init(renamed);
  DocumentJson j;
  spec_document_to_json(doc, &j);
  if (j.lists_len == 0) {
    document_json_free(&j);
    return;
  }

  /* The lists to number, and every item path as it is now. */
  size_t n_keys = 0;
  char **keys = (char **)malloc(j.lists_len * sizeof(char *));
  SomStrList before;
  som_strlist_init(&before);
  for (size_t i = 0; i < j.lists_len; i++) {
    const DocListEntry *e = &j.lists[i];
    for (size_t k = 0; k < e->items.len; k++)
      som_strlist_push_copy(&before, e->items.items[k]);
    if (!positional(e, order_of(order_lists, orders, e->key))) {
      keys[n_keys++] = som_strdup(e->key);
    }
  }
  if (n_keys == 0) {
    free(keys);
    som_strlist_free(&before);
    document_json_free(&j);
    return;
  }

  /* The ids an anonymous item must keep when its position changes, read
   * before anything moves. */
  SpecReflection refl = spec_reflection_make(model);
  SomMap pins;
  som_map_init(&pins);
  for (size_t l = 0; order_lists != NULL && l < order_lists->len; l++) {
    const SomStrList *order = &orders[l];
    const SomStrList *items =
        spec_document_list_items(doc, order_lists->items[l]);
    for (size_t i = 0; i < order->len; i++) {
      const char *item = order->items[i];
      if (spec_document_item_section_id(doc, item) != NULL)
        continue;
      long pos = -1;
      for (size_t k = 0; items != NULL && k < items->len; k++) {
        if (strcmp(items->items[k], item) == 0) {
          pos = (long)k;
          break;
        }
      }
      if (pos != (long)i) {
        char *id = spec_list_item_id(&refl, doc, item);
        som_map_set(&pins, item, id);
        free(id);
      }
    }
  }

  /* Inner lists first. */
  qsort(keys, n_keys, sizeof(char *), deeper_first);
  SomMap *steps = (SomMap *)calloc(n_keys, sizeof(SomMap));
  size_t n_steps = 0;
  for (size_t li = 0; li < n_keys; li++) {
    const char *list = keys[li];
    DocListEntry *spec = document_json_list_entry(&j, list);
    SomStrList order;
    const SomStrList *given = order_of(order_lists, orders, list);
    som_strlist_copy(&order, given != NULL ? given : &spec->items);
    SomMap map;
    som_map_init(&map);
    for (size_t i = 0; i < order.len; i++) {
      char *to = item_at(list, i + 1);
      if (strcmp(order.items[i], to) != 0)
        som_map_set(&map, order.items[i], to);
      free(to);
    }
    SomMap stored_ids;
    som_map_init(&stored_ids);
    for (size_t k = 0; k < spec->ids.len; k++) {
      som_map_set(&stored_ids, spec->ids.entries[k].key,
                  spec->ids.entries[k].val);
    }
    for (size_t i = 0; i < order.len; i++) {
      const char *pin = som_map_get(&pins, order.items[i]);
      if (pin != NULL && som_map_get(&stored_ids, order.items[i]) == NULL) {
        som_map_set(&stored_ids, order.items[i], pin);
      }
    }
    if (map.len > 0) {
      rename_store(&j.content, &map);
      rename_store(&j.headlines, &map);
      rename_store(&j.code_specs, &map);
      rename_store(&j.units, &map);
      rename_store(&j.changes, &map);
    }
    /* The forms and lists, renamed, into a new view. */
    DocumentJson next;
    document_json_init(&next);
    for (size_t i = 0; i < j.forms_len; i++) {
      char *k = rename_key(j.forms[i].key, &map);
      SomMap *fields = document_json_form_fields(&next, k);
      for (size_t f = 0; f < j.forms[i].fields.len; f++) {
        som_map_set(fields, j.forms[i].fields.entries[f].key,
                    j.forms[i].fields.entries[f].val);
      }
      free(k);
    }
    for (size_t i = 0; i < j.lists_len; i++) {
      const DocListEntry *value = &j.lists[i];
      char *k = rename_key(value->key, &map);
      DocListEntry *e = document_json_list_entry(&next, k);
      free(k);
      e->seq = value->seq;
      if (strcmp(value->key, list) == 0) {
        e->seq = (long long)order.len;
        for (size_t o = 0; o < order.len; o++) {
          char *rk = rename_key(order.items[o], &map);
          const char *id = som_map_get(&stored_ids, order.items[o]);
          if (id != NULL)
            som_map_set(&e->ids, rk, id);
          som_strlist_push(&e->items, rk);
        }
      } else {
        for (size_t o = 0; o < value->items.len; o++) {
          som_strlist_push(&e->items, rename_key(value->items.items[o], &map));
        }
        for (size_t o = 0; o < value->ids.len; o++) {
          char *rk = rename_key(value->ids.entries[o].key, &map);
          som_map_set(&e->ids, rk, value->ids.entries[o].val);
          free(rk);
        }
      }
    }
    /* The renamed forms and lists replace the old ones; the maps move over. */
    SomMap content = j.content, headlines = j.headlines,
           code_specs = j.code_specs, units = j.units, changes = j.changes;
    som_map_init(&j.content);
    som_map_init(&j.headlines);
    som_map_init(&j.code_specs);
    som_map_init(&j.units);
    som_map_init(&j.changes);
    document_json_free(&j);
    j = next;
    som_map_free(&j.content);
    som_map_free(&j.headlines);
    som_map_free(&j.code_specs);
    som_map_free(&j.units);
    som_map_free(&j.changes);
    j.content = content;
    j.headlines = headlines;
    j.code_specs = code_specs;
    j.units = units;
    j.changes = changes;
    som_map_free(&stored_ids);
    som_strlist_free(&order);
    if (map.len > 0) {
      steps[n_steps++] = map;
    } else {
      som_map_free(&map);
    }
  }
  spec_document_load_json(doc, &j);
  document_json_free(&j);

  /* Every item path that moved, composed over the steps. */
  for (size_t i = 0; i < before.len; i++) {
    char *now = som_strdup(before.items[i]);
    for (size_t s = 0; s < n_steps; s++) {
      char *next = rename_key(now, &steps[s]);
      free(now);
      now = next;
    }
    if (strcmp(now, before.items[i]) != 0)
      som_map_set(renamed, before.items[i], now);
    free(now);
  }

  for (size_t s = 0; s < n_steps; s++)
    som_map_free(&steps[s]);
  free(steps);
  for (size_t i = 0; i < n_keys; i++)
    free(keys[i]);
  free(keys);
  som_map_free(&pins);
  som_strlist_free(&before);
}
