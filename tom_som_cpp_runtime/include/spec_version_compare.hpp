/* spec_version_compare — two versions of one TomSpecs document compared value
 * by value (`tom_specs_release_cycles.md` §RCY-MRK-RND; the change report
 * format, `tom_specs_change_report.md`).
 *
 * compareSpecVersions works per document and per section, never on the whole
 * document's text: content values, form fields by name, headlines, `codeSpec`
 * and `units`, list items matched by their section id, and embedded values
 * (SOM §11.3 rule 7) by their entries' item key. Every change is `added`,
 * `removed` or `changed`. The round end and the semantic diff (spec_diff)
 * build on its result.
 *
 * A port of the Dart reference `release/spec_version_compare.dart`. */
#ifndef SPEC_VERSION_COMPARE_HPP
#define SPEC_VERSION_COMPARE_HPP

#include <map>
#include <optional>
#include <string>
#include <vector>

#include "som_json.hpp"
#include "spec_document.hpp"
#include "spec_json_schema.hpp"
#include "spec_model.hpp"

namespace som {

/* How compareSpecVersions reads a value before it compares it. */
enum class SpecCompareView {
  /* As the release has it: every release change mark accepted, every review
   * mark rejected, the comment, question and conflict blocks removed (SOM
   * §11.9.3, §11.9.5) — an annotation is review state, not a change. */
  Release,
  /* As written: marks and annotation blocks are part of the text. */
  Raw
};

/* `release` or `raw`. */
const char* specCompareViewName(SpecCompareView view);
/* The view named `name` (`release`, `raw`); nullopt for any other name. */
std::optional<SpecCompareView> specCompareViewByName(const std::string& name);

/* What happened to a value, an item or a list. */
enum class SpecVersionChangeKind {
  /* It is in the later version only. */
  Added,
  /* It is in the earlier version only. */
  Removed,
  /* It is in both, different. */
  Changed
};

/* `added`, `removed`, `changed`. */
const char* specVersionChangeKindName(SpecVersionChangeKind kind);

/* What a SpecVersionChange is about (declaration order is the sort order). */
enum class SpecVersionValueKind {
  /* A content or scalar leaf; an embedded value too. */
  Content,
  /* A form field, by its name (SpecVersionChange::field). */
  FormField,
  /* A stored headline. */
  Headline,
  /* A section's `codeSpec` routing marker. */
  CodeSpec,
  /* A section's generation units. */
  Units,
  /* A list item, added or removed with everything under it. */
  Item,
  /* A list item kept whose section id changed (a rename). */
  ItemId,
  /* A list whose items kept in both versions stand in another order. */
  Order
};

/* `content`, `formField`, `headline`, `codeSpec`, `units`, `item`, `itemId`,
 * `order`. */
const char* specVersionValueKindName(SpecVersionValueKind kind);

/* One change of an embedded value (SOM §11.3 rule 7), by the item key of its
 * entry: a whole entry added or removed, or one place in an entry (or in a
 * value that is no keyed list) changed, added or removed. */
struct SpecEmbeddedChange {
  SpecVersionChangeKind kind = SpecVersionChangeKind::Changed;
  /* The entry's item-key value (`DEP-2`), or nullopt when the value is no
   * list keyed by an item key. */
  std::optional<std::string> key;
  /* The JSON Pointer of the place inside the entry (or the value): "" for the
   * whole entry, `/spec/form`. */
  std::string pointer;
  /* The value before (the JSON data model), null when added. */
  JsonRef oldValue;
  /* The value after, null when removed. */
  JsonRef newValue;

  /* `{kind, key, pointer, old, new}`. */
  std::string toJson() const;
};

/* One change between two versions of a document. */
struct SpecVersionChange {
  SpecVersionChangeKind kind = SpecVersionChangeKind::Changed;
  SpecVersionValueKind what = SpecVersionValueKind::Content;
  /* The value's path in the later version (an item's path; a list's path for
   * Order); in the earlier version for a removal. */
  std::string path;
  /* The same place's path in the earlier version, nullopt when added. */
  std::optional<std::string> fromPath;
  /* A form field's name; `@headline`, `@codeSpec`, `@units` for those values;
   * nullopt otherwise. */
  std::optional<std::string> field;
  /* The section the change belongs to (SOM §11.2): a body's parent
   * (specChangeSectionOf), a headline's, `codeSpec`'s and `units`' own
   * section, an item's own path, a list's path for an order. */
  std::string section;
  /* For Item and ItemId: the item's section id (stored, else positional). */
  std::optional<std::string> sectionId;
  /* The text before as written (nullopt when added); for ItemId the old
   * section id, for Order the old order of the items' ids, comma-joined;
   * nullopt for an item. */
  std::optional<std::string> oldValue;
  /* The text after as written (nullopt when removed); as oldValue. */
  std::optional<std::string> newValue;
  /* For an embedded value: its changes by entry, in order; nullopt for any
   * other value and when either side does not read. */
  std::optional<std::vector<SpecEmbeddedChange>> embedded;

  /* `{kind, what, path, fromPath, field, section, sectionId, old, new,
   * embedded}`. */
  std::string toJson() const;
};

/* What compareSpecVersions answers. */
struct SpecVersionComparison {
  /* Every change, ordered by path, then the kind of value (the
   * SpecVersionValueKind order), then the field. */
  std::vector<SpecVersionChange> changes;
  /* The items matched in both versions whose path differs: earlier path →
   * later path (byte-sorted by the earlier path). */
  std::map<std::string, std::string> renamed;

  /* Whether the two versions are equal (as the view reads them). */
  bool isEmpty() const { return changes.empty(); }

  /* `{changes, renamed}`. */
  std::string toJson() const;
};

/* `value` read as `view` reads it (SpecCompareView). */
std::string specCompareViewText(const std::string& value, SpecCompareView view);

/* `value` as the round began: every inline mark rejected — the release's
 * change marks and the reviewers' proposals alike — and every comment,
 * question and conflict block removed. */
std::string specRoundOriginalText(const std::string& value);

/* `from` and `to`, two versions of one document, compared value by value:
 *
 * - list items are matched by their section id (stored, else the positional
 *   id their list's `@SectionIdPattern` gives them), then an unmatched item by
 *   its path. An item of one version only is one Item change; the values under
 *   it are not listed again. A matched item whose id differs is ItemId; a list
 *   whose matched items stand in another order is Order.
 * - values of the items both hold, and of every other section, are compared
 *   one by one: content values, form fields by name, headlines, `codeSpec`,
 *   `units`. An empty value is no value. Heading change ids are never a
 *   change.
 * - embedded values (`model` given): both sides read as YAML and compared as
 *   data; a changed one carries its changes by entry.
 *
 * `view` reads each text before it is compared; the change keeps both texts
 * as written. Without `model` items match by stored id and path only, and
 * embedded values compare as text. `schemas` is not needed to compare. */
SpecVersionComparison
compareSpecVersions(const SpecDocument& from, const SpecDocument& to,
                    const SpecModel* model = nullptr,
                    SpecCompareView view = SpecCompareView::Release,
                    const SpecSchemaResolver* schemas = nullptr);

/* Two embedded values (the JSON data model) compared as data: with `itemKey`,
 * two lists whose entries are matched by that key — an entry of one version
 * only is added or removed whole, a matched entry compared place by place —
 * else the two values compared place by place from the top. A place is a
 * mapping's key (keys of the later version first, in its order, then those of
 * the earlier only); a list that is no keyed list is compared whole. */
std::vector<SpecEmbeddedChange>
diffEmbeddedValues(const JsonRef& from, const JsonRef& to,
                   const std::optional<std::string>& itemKey = std::nullopt);

/* JSON equality of two embedded values: numbers by value, lists item by item,
 * mappings by key set and value (key order ignored). */
bool embeddedValuesEqual(const JsonRef& a, const JsonRef& b);

/* The section id of the list item `itemPath` of `doc` (a document of
 * `model`): its stored id, else the one its list's pattern gives its position;
 * nullopt when the path names no list item of the model. */
std::optional<std::string> specListItemSectionId(const SpecModel& model,
                                                 const SpecDocument& doc,
                                                 const std::string& itemPath);

/* The list an item path `<list>-<n>` belongs to, or nullopt. */
std::optional<std::string> specListOfItem(const std::string& itemPath);

} // namespace som

#endif // SPEC_VERSION_COMPARE_HPP
