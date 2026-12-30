/* spec_document_set_internal — the comparison behind syncReport, read by
 * spec_backfill and spec_prefill too (private to the library). A port of the
 * `SpecSetCheck` / `SpecSetSide` internals of the Rust `spec_document_set.rs`
 * (the C `spec_document_set_internal.h`). */
#ifndef SPEC_DOCUMENT_SET_INTERNAL_HPP
#define SPEC_DOCUMENT_SET_INTERNAL_HPP

#include <cstddef>
#include <map>
#include <memory>
#include <optional>
#include <set>
#include <string>
#include <unordered_map>
#include <unordered_set>
#include <utility>
#include <vector>

#include "spec_document_set.hpp"
#include "spec_place.hpp"
#include "spec_reflection.hpp"

namespace som {
namespace setdetail {

/* ---- small string helpers shared by the set's sources -------------------- */

bool startsWith(const std::string& s, const std::string& prefix);
/* Whether `path` is `prefix` or beneath it. */
bool underPath(const std::string& path, const std::string& prefix);
std::vector<std::string> splitOn(const std::string& s, char sep);
std::string join(const std::vector<std::string>& v, const std::string& sep);
std::string trimmed(const std::string& s);
/* `item` without its `-<n>` suffix: the list it is in. */
std::string listOfItem(const std::string& item);
bool contains(const std::vector<std::string>& v, const std::string& s);

} // namespace setdetail

/* One value of a subtree, keyed for comparison. */
struct SpecSetValue {
  std::string path;
  /* The form field (kSpecHeadlineField for a headline), "" for content. */
  std::string field;
  std::string value;
  bool pending = false;
  /* Borrowed from the model, null for none. */
  const FormFieldSpec* spec = nullptr;
};

/* A document side of a pair: its subtree's values and items, keyed by the
 * path below the anchor with list items written by their section id. Shared
 * by the findings that name it. */
struct SpecSetSide {
  std::string name;
  std::string root;
  std::string anchor;
  /* The values by key (`c:` content, `f:` form field, `h:` headline). */
  std::map<std::string, SpecSetValue> values;
  /* Item key -> item path, and the anchor's own key "". */
  std::unordered_map<std::string, std::string> items;
  /* The keys of `items` in the order they were collected. */
  std::vector<std::string> itemKeys;

  void putItem(const std::string& key, const std::string& path);
  /* The item path of `key`, or null. */
  const std::string* item(const std::string& key) const;
  /* The value of `key`, or null. */
  const SpecSetValue* value(const std::string& key) const;
};

using SpecSetSidePtr = std::shared_ptr<const SpecSetSide>;

/* A finding with its sort keys (and, for a pair's finding, its two sides). */
struct SpecSetFound {
  std::size_t order = 0;
  std::string key;
  SpecSyncFinding finding;
  SpecSetSidePtr b;
  SpecSetSidePtr d;
};

/* The places a set of place texts stands for under an anchor. */
struct SpecSetPlaces {
  std::vector<std::string> prefixes;
  std::unordered_set<std::string> fields;
  std::unordered_set<std::string> headlines;
};

/* The comparison behind syncReport (and backfill, prefill): one per run, with
 * its caches. */
class SpecSetCheck {
public:
  explicit SpecSetCheck(const SpecDocumentSet& set);

  const SpecDocumentSet& set() const { return *set_; }
  const SpecReflection& refl() const { return refl_; }

  /* The findings collected so far. */
  std::vector<SpecSetFound> out;
  /* The pairs whose Phase 3 document exists but holds nothing beneath the
   * pair's anchor. */
  std::vector<std::string> notStartedPairs;

  /* Sorts `out` as the report lists it (by order, key, code, then value). */
  void sortOut();
  /* Sorts `out` by order, key and code only (what backfill applies in). */
  void sortOutByCode();

  /* The effective section id of the list item at `itemPath` in `doc` (cached
   * per document address). */
  std::string itemId(const SpecDocument& doc, const std::string& itemPath);
  /* Whether `path` is a list item (complex or scalar). */
  bool isItem(const std::string& path);
  /* The concrete paths a pattern (list items `<list>-*`) stands for in
   * `doc`. */
  std::vector<std::string> expand(const SpecDocument& doc,
                                  const std::string& pattern) const;
  /* The key of `path` below `anchor`: item segments as `LIST[id]`. */
  std::string key(const SpecDocument& doc, const std::string& anchor,
                  const std::string& path);
  /* The key of an anchor itself among its siblings: the ids of the list
   * items on its path. */
  std::string anchorKey(const SpecDocument& doc, const std::string& path);
  /* The values beneath `anchor` in `doc`, with what the pair does not compare
   * left out: `detailOnly` places, nested pairs, `@SameAs` copies and derived
   * places. Link rows (lists carrying `@ExtractsLinks`) are left out like
   * derived lists, items and all, unless `withLinkRows` (prefill, which writes
   * a pair whole). */
  SpecSetSide collect(const std::string& name, const SpecDocument& doc,
                      const std::string& root, const std::string& anchor,
                      const SpecSyncPair& pair,
                      const std::vector<std::string>& nested,
                      bool withLinkRows = false);
  /* Compares one pair, adding its findings at `order`. */
  void comparePair(const SpecSyncPair& pair, std::size_t order);
  /* Adds the findings of the link rows the Blueprint and each Phase 3
   * document hold, compared across the pairs of that document, at `order`;
   * `pairs` (non-null) keeps those of the pairs with those section ids. */
  void compareLinkRows(const std::set<std::string>* pairs, std::size_t order);
  /* Adds the findings of the links across two documents, summaries and
   * inverses, at `order`; `pairs` (non-null) keeps those of the classes with
   * those section ids. */
  void crossChecks(const std::set<std::string>* pairs, std::size_t order);
  /* Adds the findings of the section ids a value's prose names in another
   * document's registries (`crossProseReferenceDangling`), at `order`;
   * `pairs` (non-null) keeps those of the documents whose root is one. */
  void crossProse(const std::set<std::string>* pairs, std::size_t order);
  /* Adds the findings of the reference fields a document cannot check alone
   * (`crossReferenceDangling`), resolved against the declarations of every
   * document of the set, at `order`; `pairs` (non-null) keeps those of the
   * documents whose root is one. */
  void crossReferences(const std::set<std::string>* pairs, std::size_t order);
  /* Lists every value of every document that holds pending change marks. */
  void pendingScan(std::size_t order);
  /* What a marked dry run of deriveFields would do in each document: every
   * change it would write, resolved by running it
   * (SpecSyncCode::DerivedChangePending), and every change it cannot mark
   * exactly, left for the agent (SpecSyncCode::Unmarkable). */
  void derivedScan(std::size_t order);

private:
  struct Instance {
    std::string path;
    const SpecClass* cls;
  };
  struct Element {
    std::string item;
    std::string id;
  };
  struct ValueAt {
    std::string path;
    std::string value;
    std::string field;
  };
  struct CrossDetail {
    std::string name;
    const SpecDocument* doc;
    std::vector<Element> elements;
  };
  /* One link row of a document, for one id it names. */
  struct LinkRow {
    std::string document;
    std::string root;
    std::string pair;
    /* The element the row belongs to: its id and path. */
    std::string owner;
    std::string ownerPath;
    /* The list's path below the element. */
    std::string listRel;
    /* The row's path. */
    std::string path;
    /* The id it names. */
    std::string ref;
    /* The values of the `@ExtractsLinks` `set` places, ` | `-joined, and the
     * first of them. */
    std::string type;
    std::optional<std::string> typePath;
    std::optional<std::string> typeField;
    /* Its other values, by their place below the row (`/sub#field`), with
     * pending marks rejected (`text`, what the document says now) and
     * accepted (`proposed`, what it says once the review accepts them: the
     * text a Blueprint row is held to before it may go). */
    SpecStringPairs text;
    SpecStringPairs proposed;
  };

  std::vector<LinkRow> linkRows(const std::string& name,
                                const SpecDocument& doc,
                                const std::string& root,
                                const std::vector<const SpecSyncPair*>& pairs,
                                bool blueprintSide);
  void compareRows(const std::vector<LinkRow>& b, const std::vector<LinkRow>& d,
                   const std::set<std::string>* pairs, std::size_t order,
                   const SpecDocument& bp, const std::string& dtName,
                   const std::string& dtRoot);
  /* The path of the list item with section id `id` in `doc`, or unset. */
  std::optional<std::string> ownerIn(const SpecDocument& doc,
                                     const std::string& id);

  void add(std::size_t order, std::string key, SpecSyncFinding finding,
           SpecSetSidePtr b = nullptr, SpecSetSidePtr d = nullptr);
  std::string rootSeg(const std::string& typeName) const;
  SpecSetPlaces places(const SpecDocument& doc,
                       const std::vector<std::string>& places,
                       const std::string& anchor) const;
  static std::string pathOn(const SpecSetSide& side, const std::string& key);
  SpecSyncPlace sidePlace(const SpecSetSide& s, const std::string& key,
                          const std::string& fld,
                          const std::optional<std::string>& value) const;
  void emit(const SpecSyncPair& pair, std::size_t order,
            const SpecSetSidePtr& b, const SpecSetSidePtr& d, SpecSyncCode code,
            const std::string& key, std::string message, bool heldHere,
            const std::string& fld, const std::optional<std::string>& bValue,
            const std::optional<std::string>& dValue,
            std::optional<SpecSyncResolution> resolution);
  void compare(const SpecSyncPair& pair, std::size_t order, SpecSetSidePtr b,
               SpecSetSidePtr d, const SpecDocument& bp,
               const SpecDocument& dt);
  std::vector<std::string> ownValues(const SpecDocument& doc,
                                     const std::string& row,
                                     const std::string& fld);

  std::vector<Instance> instances(const SpecDocument& doc,
                                  const std::string& typeName) const;
  void walkInstances(const SpecDocument& doc, const SpecClass& cls,
                     const std::string& path,
                     const std::set<std::string>& onPath,
                     std::vector<Instance>& out) const;
  std::string registryDocument(const std::string& sectionId);
  std::string computeRegistryDocument(const std::string& sectionId);
  std::optional<std::string> identity(const SpecDocument& doc,
                                      const std::string& item,
                                      const std::string& target);
  std::optional<std::string> entry(const SpecDocument& doc,
                                   const std::vector<std::string>& refersTo,
                                   const std::string& id);
  std::optional<std::string> nearestItem(const std::string& path);
  std::optional<CrossDetail> crossDetail(const SpecSummaryOf& s);
  SpecSyncPlace placeOf(const std::string& name, const std::string& path,
                        const std::string& fld,
                        const std::optional<std::string>& value) const;
  void cross(std::size_t order, SpecSyncCode code, const std::string& pair,
             SpecSyncPlace here, SpecSyncPlace there, std::string message);
  void crossSummaryRows(std::size_t order, const std::string& pair,
                        const std::string& name, const SpecDocument& doc,
                        const std::string& lst, const SpecSummaryOf& s);
  std::vector<std::string> matchIds(const SpecDocument& doc,
                                    const std::string& place,
                                    const std::string& row);
  std::optional<ValueAt> valueAt(const SpecDocument& doc,
                                 const std::string& place,
                                 const std::string& anchor);
  void crossSummaryField(std::size_t order, const std::string& pair,
                         const std::string& name, const SpecDocument& doc,
                         const std::string& form, const FormFieldSpec& ff);
  std::string sidOf(const std::string& p) const;
  void crossInverse(std::size_t order, const std::string& pair,
                    const std::string& name, const SpecDocument& doc,
                    const std::string& form, const FormFieldSpec& ff);

  const SpecDocumentSet* set_;
  SpecReflection refl_;

  std::map<std::pair<const SpecDocument*, std::string>, std::string> itemIds_;
  std::unordered_map<std::string, bool> items_;
  std::map<const SpecDocument*,
           std::unordered_map<std::string, std::vector<std::string>>>
      forms_;
  std::unordered_map<std::string, std::string> registryDocs_;
  std::unordered_map<std::string, std::set<std::string>> reach_;
  std::map<const SpecDocument*,
           std::unordered_map<std::string,
                              std::unordered_map<std::string, std::string>>>
      entries_;
  std::unordered_map<std::string, std::vector<SpecSameAsBinding>> sameAs_;
};

/* The stored section id of the item at `itemPath`, else the one its position
 * and the list's pattern give it. */
std::string specSetEffectiveItemId(const SpecReflection& refl,
                                   const SpecDocument& doc,
                                   const std::string& itemPath);

/* The value at `path` / `field` of `doc` ("" content, kSpecHeadlineField a
 * headline), "" when unset. */
std::string specSetGetValue(const SpecDocument& doc, const std::string& path,
                            const std::string& field);
/* Writes `value` at `path` / `field` of `doc` ("" clears it). */
void specSetSetValue(SpecDocument& doc, const std::string& path,
                     const std::string& field, const std::string& value);
/* Appends an item to `lst` with the section id `id` (unset: none); a colliding
 * id throws SomSectionIdError (the reference runtimes raise). */
std::string specSetAddItem(SpecDocument& doc, const std::string& lst,
                           const std::optional<std::string>& id);
/* A set of pair section ids, unset for every pair. */
std::optional<std::set<std::string>>
specSetPairScope(const std::optional<std::vector<std::string>>& pairs);

} // namespace som

#endif // SPEC_DOCUMENT_SET_INTERNAL_HPP
