/* spec_change_items — the change items of a release as the documents name
 * them: `CHI-ITEM-<n>`, an item of the release's change set, or
 * `<version>:CHI-ITEM-<n>`, an item of a release taken in (SOM §11.2
 * `changes`, SOM §11.9.3 *Release change marks*;
 * `tom_specs_release_cycles.md` §RCY-MRK-HDG). A port of the Dart reference
 * `release/spec_change_items.dart` (by way of the C++ runtime). */
#ifndef SPEC_CHANGE_ITEMS_H
#define SPEC_CHANGE_ITEMS_H

#include "som_util.h"

/* A semantic version as a release is numbered: `major.minor.patch`, with an
 * optional pre-release and build part (`1.4.1`, `2.0.0-rc.1`), as a regular
 * expression source without anchors (the matchers below read it by hand). */
extern const char *const SPEC_RELEASE_VERSION_SOURCE;

/* Whether `version` is a release version, whole. */
int spec_is_release_version(const char *version);

/* Whether `id` is an item of the change set, `CHI-ITEM-<n>` (`n` from 1, no
 * leading zero). */
int spec_is_change_item_id(const char *id);

/* Whether `text` names a change item, `CHI-ITEM-<n>` or the qualified
 * `<version>:CHI-ITEM-<n>`. */
int spec_is_change_item(const char *text);

/* A change item split: its version ("" unqualified) and its id, both owned
 * (spec_change_item_name_free). */
typedef struct {
  char *version;
  char *id;
} SpecChangeItemName;

/* Splits `text` into `*out`; 0 (nothing written) when it names no item. */
int spec_parse_change_item(const char *text, SpecChangeItemName *out);
void spec_change_item_name_free(SpecChangeItemName *n);

/* Why `items` — a heading's change ids, as written — are not a list of
 * distinct change items (SOM §11.9.5 `changesMalformed`), owned, or NULL when
 * they are. The first problem in item order is named: an empty item, an item
 * holding a space, an item of neither form, an item named twice. */
char *spec_changes_problem(const SomStrList *items);

#endif /* SPEC_CHANGE_ITEMS_H */
