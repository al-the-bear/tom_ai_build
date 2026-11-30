/* The positional numbering of a document's lists, shared by the operations
 * that remove, add or reorder list items (deriveFields, backfill). Not
 * installed: the operations use it and report its renames. A port of
 * `tom_som_dart_runtime/lib/src/spec_list_order.dart` (and the TypeScript
 * `spec_list_order.ts`).
 *
 * A document of record is stored positionally: in its YAML a list item is
 * keyed by its section id, and reading it back numbers the items
 * `<list>-1 ... <list>-n` in their order (SOM §12). In memory an item keeps
 * the path it was created at, so after items are removed or added the
 * document holds gaps (`...-LST-7` after `-4`), fresh paths (`...-LST-12`)
 * and a sequence counter above the item count, and its YAML no longer reads
 * back as itself. An operation whose result is written ends with
 * specRenumberLists, so the result is the document the file holds. */
#ifndef SPEC_LIST_ORDER_INTERNAL_HPP
#define SPEC_LIST_ORDER_INTERNAL_HPP

#include <map>
#include <string>
#include <vector>

#include "spec_document.hpp"
#include "spec_model.hpp"
#include "spec_reflection.hpp"

namespace som {

/* The section id of the list item at `item`: its stored id, else the id its
 * position gives it under its list's `@SectionIdPattern`. */
std::string specItemId(const SpecReflection& refl, const SpecDocument& doc,
                       const std::string& item);

/* `path` after `renamed` (old item path -> new item path): the longest old
 * item path it equals or lies beneath is replaced. */
std::string specRenamedPath(const std::map<std::string, std::string>& renamed,
                            const std::string& path);

/* Numbers every list of `doc` positionally — `<list>-1 ... <list>-n`, its
 * sequence counter `n` — in one pass over the document's stores, every value
 * beneath an item travelling with it. A list named in `orders` (by its path
 * as `doc` holds it now) takes the order given, which must name each of its
 * items once; an anonymous item whose position changes keeps the id its old
 * position gave it, stored (as SpecDocument::moveListItem does). Inner lists
 * go first, so an outer rename carries their new paths.
 *
 * Answers every item path that changed, old -> new, composed over the
 * nesting; specRenamedPath carries any path through it. Empty when `doc` was
 * positional already, and then `doc` is left as it is. */
std::map<std::string, std::string> specRenumberLists(
    const SpecModel& model, SpecDocument& doc,
    const std::map<std::string, std::vector<std::string>>& orders = {});

}  // namespace som

#endif  // SPEC_LIST_ORDER_INTERNAL_HPP
