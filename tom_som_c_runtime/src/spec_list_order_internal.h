/* spec_list_order — the positional numbering of a document's lists, shared by
 * the operations that remove, add or reorder list items
 * (`spec_derive_fields`, `spec_backfill`). Internal to the runtime: the
 * operations use it and report its renames. A port of the Dart
 * `spec_list_order.dart` (and the TypeScript `spec_list_order.ts`).
 *
 * A document of record is stored positionally: in its YAML a list item is
 * keyed by its section id, and reading it back numbers the items
 * `<list>-1 ... <list>-n` in their order (SOM §12). In memory an item keeps the
 * path it was created at, so after items are removed or added the document
 * holds gaps (`...-LST-7` after `-4`), fresh paths (`...-LST-12`) and a
 * sequence counter above the item count, and its YAML no longer reads back as
 * itself. An operation whose result is written ends with
 * `spec_list_renumber`, so the result is the document the file holds. */
#ifndef SPEC_LIST_ORDER_INTERNAL_H
#define SPEC_LIST_ORDER_INTERNAL_H

#include "som_util.h"
#include "spec_document.h"
#include "spec_model.h"
#include "spec_reflection.h"

/* The section id of the list item at `item`: its stored id, else the id its
 * position gives it under its list's `@SectionIdPattern`. Owned. */
char *spec_list_item_id(const SpecReflection *refl, const SpecDocument *doc,
                        const char *item);

/* `path` after `renamed` (old item path -> new item path): the longest old
 * item path it equals or lies beneath is replaced. Owned. */
char *spec_list_renamed_path(const SomMap *renamed, const char *path);

/* Numbers every list of `doc` positionally — `<list>-1 ... <list>-n`, its
 * sequence counter `n` — in one pass over the document's stores, every value
 * beneath an item travelling with it. A list named in `order_lists` (by its
 * path as `doc` holds it now; `orders[i]` the order of `order_lists->items[i]`,
 * naming each of its items once) takes the order given; an anonymous item
 * whose position changes keeps the id its old position gave it, stored (as
 * `spec_document_move_list_item` does). Inner lists go first, so an outer
 * rename carries their new paths. `order_lists` may be NULL (no orders).
 *
 * Writes every item path that changed, old -> new, composed over the nesting,
 * into `renamed` (initialised by the callee; release with `som_map_free`);
 * `spec_list_renamed_path` carries any path through it. Empty when `doc` was
 * positional already, and then `doc` is left as it is. */
void spec_list_renumber(const SpecModel *model, SpecDocument *doc,
                        const SomStrList *order_lists, const SomStrList *orders,
                        SomMap *renamed);

#endif /* SPEC_LIST_ORDER_INTERNAL_H */
