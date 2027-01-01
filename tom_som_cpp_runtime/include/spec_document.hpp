/* spec_document — a sparse, live instance of a TomSpecs document, an idiomatic
 * C++ port of the C `spec_document` module.
 *
 * Three sparse stores cover the writable field kinds, all byte-sorted by key
 * (std::map<std::string,...> iterates in byte order for std::string keys, which
 * is exactly the strcmp ordering the C SomMap kept — the byte-stable codecs
 * rely on it):
 *   - content     — content/scalar leaves: path -> string value;
 *   - forms       — `@Form` sections: path -> (form-field name -> value);
 *   - listItems   — lists: list path -> ordered item paths.
 *
 * List item paths are `<listPath>-<seq>` where seq is a per-list monotonic
 * counter that never reuses a number.
 */
#ifndef SPEC_DOCUMENT_HPP
#define SPEC_DOCUMENT_HPP

#include <cstddef>
#include <map>
#include <memory>
#include <optional>
#include <string>
#include <unordered_set>
#include <utility>
#include <vector>

#include "som_json.hpp"

namespace som {

class SpecModel;   // fwd (spec_model.hpp), used by SpecDocument::toMarkdown
class SomMetaTree; // fwd (spec_meta.hpp), used by SpecDocument::fromYaml
struct SpecMarkdownResult;    // fwd (spec_document_markdown.hpp)
struct SpecMarkdownImport;    // fwd (spec_document_markdown.hpp)
struct SpecMarkdownRendition; // fwd (spec_document_markdown.hpp)
struct SpecDocumentAssembly;  // fwd (spec_document_assembly.hpp)
class SpecDocument;
class SpecSchemaResolver; // fwd (spec_json_schema.hpp)

/* ---- DocumentJson — plain-data view for persistence --------------------- */

struct DocListEntry {
  long long seq = 0;
  std::vector<std::string> items;
  /* item path -> its assigned document section id (criteria 3–6). Emitted in
   * canonical JSON only when non-empty; not carried through YAML. */
  std::map<std::string, std::string> ids;
};

/* The byte-sorted std::maps give the deterministic iteration order the C port
 * achieved with sorted dynamic arrays. */
struct DocumentJson {
  std::map<std::string, std::string> content; // path -> value
  std::map<std::string, std::map<std::string, std::string>>
      forms;                                 // path -> fields
  std::map<std::string, DocListEntry> lists; // listPath -> entry
  /* path -> stored headline (YRD3). Emitted in canonical JSON only when
   * non-empty, after `lists`. */
  std::map<std::string, std::string> headlines;
  /* path -> stored codeSpec mapping (codespecs_mapping.md §9.2), the
   * comma-joined list of code locations. Byte-for-byte structural mirror of
   * `headlines`: emitted in canonical JSON only when non-empty, after
   * `headlines`. */
  std::map<std::string, std::string> codeSpecs;
  /* path -> stored generation units (SOM §11.2 `units`), the comma-joined list
   * of generation-unit ids. Emitted in canonical JSON only when non-empty,
   * after `codeSpecs`. */
  std::map<std::string, std::string> units;
  /* path -> heading change ids (SOM §11.2 `changes`), the change items in
   * first-written order. Emitted in canonical JSON only when non-empty, after
   * `units`, as a list per path. */
  std::map<std::string, std::vector<std::string>> changes;

  bool empty() const {
    return content.empty() && forms.empty() && lists.empty() &&
           headlines.empty() && codeSpecs.empty() && units.empty() &&
           changes.empty();
  }
};

/* Builds a DocumentJson from a parsed `{content,forms,lists}` JSON value. */
DocumentJson documentJsonFromJson(const JsonRef& v);

/* Renders a deterministic canonical JSON string (byte-sorted keys, fixed field
 * order content/forms/lists, omitting empty stores). */
std::string documentJsonToCanonicalJson(const DocumentJson& d);

/* ---- SpecDocument — the live sparse document ---------------------------- */

/* An ordered old -> new path mapping (or new path -> id), kept in the order a
 * move produced it — the order specRekeyPath matches old paths in. */
using SpecPathPairs = std::vector<std::pair<std::string, std::string>>;

/* The result of SpecDocument::moveListItem (vsctsa44). */
struct SpecListItemMove {
  /* The moved item's path after the move. */
  std::string path;
  /* Every item path the move changed, old -> new: the moved item and each
   * sibling whose position moved. Values under a renamed item moved with it. */
  SpecPathPairs renamed;
  /* The items (by new path) that were anonymous and now store the id they had
   * by position, so their identity did not change with their position. */
  SpecPathPairs pinnedIds;
};

/* `key` re-keyed by a move's `renamed` pairs: a key equal to an old path, or
 * under it (`old/...`, `old-...`), takes the new path in its place; the first
 * old path that matches wins. Any other key is returned unchanged. */
std::string specRekeyPath(const std::string& key, const SpecPathPairs& renamed);

/* Fragments for SpecDocument::assemble: an ordered sequence of name/document
 * pairs (spec_document_assembly.hpp). */
using SpecAssemblyFragments = std::vector<std::pair<std::string, SpecDocument>>;

class SpecEmbeddedBinding; // fwd (spec_embedded.hpp)

/* A heading's change ids as stored (comma-joined) read back into its items:
 * split on `,`, empty items kept (SOM §11.2 `changes`). */
std::vector<std::string> splitChanges(const std::string& text);
/* The change items joined by `,`, as a heading's `changes` stores them. */
std::string joinChanges(const std::vector<std::string>& items);

class SpecDocument {
public:
  SpecDocument() = default;

  /* The authoring object-model version (major.minor) this document was loaded
   * from, or "" for a brand-new / unstamped document. Retained here by fromYaml
   * so a consumer need not thread decodeYaml(...).modelVersion to the typed
   * facade by hand; the generated loadYaml / loadFile statics apply it
   * automatically. */
  std::string modelVersion;

  /* Loads a `*.tomspecs.yaml` document in one call: decode the hierarchical v2
   * YAML against `tree` (the metadata tree of the document's root), populate
   * the sparse stores, and retain the parsed model version on the document (SOM
   * §21). Returns std::nullopt on a format error and, when `err` is
   * non-null, writes a message — nothing is silently dropped.
   *
   * When `tree` holds an embedded member (SOM §11.3 rule 7), the document
   * comes bound (embeddedBinding, SpecEmbeddedBinding::ofTree): every later
   * write of an embedded member — a typed facade setter included — is written
   * canonically or refused. The binding borrows `tree`, which must then
   * outlive the document's writes (or unbind it, setEmbeddedBinding(nullptr)).
   */
  static std::optional<SpecDocument>
  fromYaml(const std::string& yaml, const SomMetaTree& tree, std::string* err);

  /* Loads a `*.tomspecs.yaml` document from the file at `path` — the file
   * companion to fromYaml the generated loadFile static delegates to. Returns
   * std::nullopt (writing `*err`) when the file cannot be read or fails to
   * decode. */
  static std::optional<SpecDocument>
  fromFile(const std::string& path, const SomMetaTree& tree, std::string* err);

  /* Renders this document to Markdown in one call (SOM §21).
   *
   * One call for the markdownExportRoot(model, doc,
   * model.rootByType(...)) sequence. When `rootType` is non-empty, that root is
   * exported (via SpecModel::rootByType); when empty, the document's single
   * populated root is used — a root is populated when it has any value beneath
   * its segment (sectionId if present else type). Throws std::runtime_error
   * when the default is ambiguous — zero populated roots, or more than one —
   * so the caller names `rootType` explicitly. */
  std::string toMarkdown(const SpecModel& model,
                         const std::string& rootType = "") const;

  /* toMarkdown, plus the document path behind every heading
   * (markdownExportRootWithMap). Same root selection and failures. */
  SpecMarkdownRendition
  toMarkdownWithMap(const SpecModel& model,
                    const std::string& rootType = "") const;

  /* Loads a SOM-rendered Markdown document (SOM §11.7) into a fresh document
   * in one call: parse, then applyMarkdownResult (rejections allowed).
   *
   * Blocks the parser rejects are not loaded, and are returned with the
   * document, so a caller can show them or refuse to save: re-exporting a
   * document whose source had rejections drops those blocks for good. The
   * return type is defined in spec_document_markdown.hpp. */
  static SpecMarkdownImport fromMarkdown(const std::string& text,
                                         const SpecModel& model);

  /* Applies a parsed Markdown import as a **full overwrite** of the roots it
   * covers (SOM §11.7): every value under each of result.rootPrefixes is
   * removed, then the parsed content, forms, lists, headlines, codeSpecs and
   * units are written. Other roots are left as they are.
   *
   * A result with rejections is refused with std::runtime_error (naming the
   * rejection count and the first rejection's line and message) unless
   * `allowRejections` is true: the blocks it rejected would otherwise vanish
   * from a document the caller believes it imported whole. A refused apply
   * changes nothing.
   *
   * Store-agnostic on both halves: the purge goes through removeValuesUnder,
   * which clears every store, and the carry-over is whatever toJson emits;
   * the merged view is written back through loadJson. This port has no path
   * normalizer, so parsed keys are written as-is. */
  void applyMarkdownResult(const SpecMarkdownResult& result,
                           bool allowRejections = false);

  /* Assembles one document from `fragments` — an ordered sequence of
   * name/document pairs — refusing any place two fragments both write. The
   * return type is defined in spec_document_assembly.hpp; see there. */
  static SpecDocumentAssembly assemble(const SpecAssemblyFragments& fragments);

  // content leaves
  std::string content(const std::string& path) const; // "" when unset
  /* Sets the content string at `path`; an empty value clears it. An embedded
   * member of a bound document (embeddedBinding) is written canonically, or
   * refused with a SpecEmbeddedException and nothing written. */
  void setContent(const std::string& path,
                  const std::string& value); // empty clears

  // embedded values (SOM §11.3 rule 7)
  /* The embedded members bound to this document, or null (the default): with
   * a binding, every write of a non-empty value at an embedded member through
   * setContent — a typed facade setter, the review operations, any other
   * writer — is read as YAML, checked against the member's schema and stored
   * canonically (SpecEmbeddedBinding::canonical); a value that does not read or
   * does not pass is refused with a SpecEmbeddedException and nothing is
   * written. Without one, setContent stores text as given. The codecs' loads
   * (loadJson, the YAML and Markdown readers into a fresh document) are not
   * writes in this sense. A copy of the document shares the binding. */
  const std::shared_ptr<SpecEmbeddedBinding>& embeddedBinding() const {
    return embeddedBinding_;
  }
  /* Binds this document's embedded members (null unbinds them). */
  void setEmbeddedBinding(std::shared_ptr<SpecEmbeddedBinding> binding) {
    embeddedBinding_ = std::move(binding);
  }
  /* The parsed embedded value at `path`; null when the path holds nothing
   * (specEmbedded). */
  JsonRef embedded(const std::string& path) const;
  /* Writes `value` at the embedded member `path` of a document of `model` as
   * canonical YAML, checked against its schema (`schemas` null: the bundled
   * copies) — specSetEmbedded. */
  void setEmbedded(const std::string& path, const JsonRef& value,
                   const SpecModel& model,
                   const SpecSchemaResolver* schemas = nullptr);
  /* The entry of the embedded list at `path` whose item key value is `key`;
   * null when none has it (specEmbeddedEntry). */
  JsonRef embeddedEntry(const std::string& path, const std::string& key,
                        const SpecModel& model) const;

  /* Distinguish "unset" from "set to empty": the C API returned a NULL pointer
   * for unset. The conformance harness needs that distinction (op[].content
   * checks val == NULL). content() returns "" for both; contentOpt() is the
   * NULL-aware accessor. */
  const std::string* contentOpt(const std::string& path) const;

  /* True iff a non-empty content leaf exists at EXACTLY `path` (leaf-exact; a
   * value nested beneath `path` does NOT count). Null-free companion to
   * content() — aligns the typed facade's fill check with the generic API
   * (SOM §21). */
  bool hasContent(const std::string& path) const;

  // form fields
  std::string formField(const std::string& path,
                        const std::string& fieldName) const; // "" unset
  const std::string* formFieldOpt(const std::string& path,
                                  const std::string& fieldName) const;
  void setFormField(const std::string& path, const std::string& fieldName,
                    const std::string& value);

  // lists
  std::vector<std::string> listItems(const std::string& listPath) const;
  /* Borrowed pointer to the live item vector, or nullptr when none. */
  const std::vector<std::string>*
  listItemsPtr(const std::string& listPath) const;
  std::size_t listItemCount(const std::string& listPath) const;
  std::string addListItem(const std::string& listPath); // returns new item path
  bool removeListItem(const std::string& itemPath);

  /* Moves the list item at `itemPath` to position `toIndex` (0-based) of its
   * list, or of `toList`, another list of the same element class (vsctsa44).
   *
   * A path is a position, the section id is the identity. Every affected list
   * is renumbered to `<list>-1 … <list>-n` in its new order (its seq becomes
   * n; a list left empty is dropped), and every value under each item —
   * content, forms, nested lists, headline, codeSpec, stored id — travels with
   * it. An anonymous item whose positional id (effectiveListItemSectionId)
   * would change has its old id stored, so its identity survives the
   * renumbering; the moved item itself is not pinned when it crosses lists (it
   * takes the destination's positional id). A caller holding anything else
   * keyed by path (the `review:` pass) re-keys it with specYamlRekeyReview.
   *
   * Refusals change nothing: std::invalid_argument when `itemPath` is not a
   * live list item, `toList` is not a list of the model or holds another
   * element class, or the item's stored id does not fit the destination's
   * `@SectionIdPattern` (`xxx` standing for one or more characters);
   * SomSectionIdError (Collision) when that id is already used in the
   * destination; std::out_of_range when `toIndex` lies outside 0..n, n being
   * the destination's length once the item has left it. */
  SpecListItemMove
  moveListItem(const SpecModel& model, const std::string& itemPath,
               long long toIndex,
               const std::optional<std::string>& toList = std::nullopt);

  // section ids (criteria 3–6)
  /* Appends a new item to `listPath` carrying `sectionId`. Throws
   * SomSectionIdError (Collision) when `sectionId` is already used by another
   * item of the same list. Returns the new item's stable path. */
  std::string addListItemWithSectionId(const std::string& listPath,
                                       const std::string& sectionId);
  /* The document section id assigned to `itemPath`, or "" when none. */
  std::string itemSectionId(const std::string& itemPath) const;
  const std::string* itemSectionIdOpt(const std::string& itemPath) const;
  /* Sets `itemPath`'s section id. Throws SomSectionIdError: NotLiveItem when
   * the path is not a live list item; Collision when `id` is used by a sibling.
   */
  void setItemSectionId(const std::string& itemPath, const std::string& id);
  /* The section ids assigned to `listPath`'s items, in item order (items with
   * no assigned id are skipped). */
  std::vector<std::string>
  listItemSectionIds(const std::string& listPath) const;

  // stored headlines (YRD3)
  /* The stored headline at `path`, or "" when unset. */
  std::string headline(const std::string& path) const;
  /* NULL-aware companion: nullptr when no headline is stored at `path`. */
  const std::string* headlineOpt(const std::string& path) const;
  /* Stores a headline override at `path`; an empty value clears it. */
  void setHeadline(const std::string& path, const std::string& value);
  /* All paths carrying a stored headline, byte-sorted. */
  std::vector<std::string> headlinePaths() const;

  // stored codeSpec mappings (codespecs_mapping.md §9.2) — structural mirror of
  // stored headlines
  /* The stored codeSpec mapping at `path`, or "" when unset. */
  std::string codeSpec(const std::string& path) const;
  /* NULL-aware companion: nullptr when no codeSpec is stored at `path`. */
  const std::string* codeSpecOpt(const std::string& path) const;
  /* Stores a codeSpec mapping at `path`; an empty value clears it. */
  void setCodeSpec(const std::string& path, const std::string& value);
  /* All paths carrying a stored codeSpec mapping, byte-sorted. */
  std::vector<std::string> codeSpecPaths() const;

  // stored generation units (SOM §11.2 `units`) — sparse exactly like codeSpec;
  // absent means the default (every unit with a mapping for the section's area)
  /* The stored units at `path` (comma-joined unit ids), or "" when unset. */
  std::string units(const std::string& path) const;
  /* NULL-aware companion: nullptr when no units are stored at `path`. */
  const std::string* unitsOpt(const std::string& path) const;
  /* Stores the units at `path`; an empty value clears them. */
  void setUnits(const std::string& path, const std::string& value);
  /* All paths carrying stored units, byte-sorted. */
  std::vector<std::string> unitsPaths() const;

  // heading change ids (SOM §11.2 `changes`)
  /* The heading change ids at `path`: the change items as written, in
   * first-written order, or nullopt when the section carries none. A
   * qualified item (`1.4.1:CHI-ITEM-2`) is kept as it is. */
  std::optional<std::vector<std::string>>
  changes(const std::string& path) const;
  /* Sets the heading change ids at `path` to `value`, the change items in
   * order (an item holds no comma). An empty list clears them. */
  void setChanges(const std::string& path,
                  const std::vector<std::string>& value);
  /* Every section path carrying heading change ids, byte-sorted. */
  std::vector<std::string> changesPaths() const;

  bool isEmpty() const;
  /* True iff a stored key of any store (content, forms, list containers,
   * headlines, codeSpecs, units) is `prefix` itself or continues it after a `/`
   * or a `-`. Answered from a lazily built prefix index (one set lookup), not
   * a scan: the markdown emitter, the validator and the query engine ask it
   * once per model node. Building the index on the first query mutates a cache,
   * so concurrent const calls on one document need external synchronisation. */
  bool hasValuesUnder(const std::string& prefix) const;

  /* Removes every value at `prefix` and beneath it — content leaves, form
   * entries, list items (with their nested values, assigned section ids and
   * sequence counters) and stored headlines — for every key that is `prefix`
   * itself or nested under it (`prefix/...` or `prefix-...`).
   *
   * The public face of the purge the removal paths already use internally; the
   * generic SpecEditor::clearSection is built on it, so "clear this subtree"
   * is one operation rather than a store-by-store walk at the call site. The
   * structure itself is untouched: it lives in the model, not the document, so
   * the node stays addressable and simply holds no value again (D4). */
  void removeValuesUnder(const std::string& prefix);

  // enumerations (all byte-sorted)
  std::vector<std::string> contentPaths() const;
  std::vector<std::string> formPaths() const;
  std::vector<std::string> listPaths() const;
  std::vector<std::string> formFieldNames(const std::string& path) const;

  // persistence
  DocumentJson toJson() const;
  void loadJson(const DocumentJson& j);

private:
  std::map<std::string, std::string> content_;
  std::map<std::string, std::map<std::string, std::string>> forms_;
  std::map<std::string, std::vector<std::string>> listItems_;
  std::map<std::string, long long> listSeq_;
  std::map<std::string, std::string> itemSectionId_; // item path -> section id
  std::map<std::string, std::string> headline_;      // path -> stored headline
  std::map<std::string, std::string> codeSpec_;      // path -> stored codeSpec
  std::map<std::string, std::string> units_;         // path -> stored units
  // path -> heading change ids, comma-joined as written
  std::map<std::string, std::string> changes_;
  std::shared_ptr<SpecEmbeddedBinding> embeddedBinding_;

  /* The hasValuesUnder index: every stored key of every store plus every
   * prefix of one that ends right before a `/` or a `-`. Built on the first
   * query, dropped (dropValueIndex) by every method that changes a store's key
   * set. Copying or moving a document never carries an index along — the
   * copy, and both sides of a move, rebuild on their next query — so no
   * document can answer from an index built for other stores. */
  struct ValueIndexCache {
    std::optional<std::unordered_set<std::string>> keys;
    ValueIndexCache() = default;
    ValueIndexCache(const ValueIndexCache&) {}
    ValueIndexCache(ValueIndexCache&& other) noexcept { other.keys.reset(); }
    ValueIndexCache& operator=(const ValueIndexCache&) {
      keys.reset();
      return *this;
    }
    ValueIndexCache& operator=(ValueIndexCache&& other) noexcept {
      keys.reset();
      other.keys.reset();
      return *this;
    }
  };
  mutable ValueIndexCache valueIndex_;

  /* Called first by every method that changes a store's key set. */
  void dropValueIndex() { valueIndex_.keys.reset(); }
  const std::unordered_set<std::string>& valueIndex() const;

  void purgeUnder(const std::string& prefix);
  /* setContent without the embedded binding. */
  void setContentRaw(const std::string& path, const std::string& value);

  /* Returns the listItems_ key that owns `itemPath`, or "" when none does. */
  std::string owningListOf(const std::string& itemPath) const;
  /* Throws SomSectionIdError(Collision) when `id` is already used by an item of
   * `listPath` other than `exceptItemPath` (empty for none). */
  void assertSectionIdFree(const std::string& listPath, const std::string& id,
                           const std::string& exceptItemPath) const;
};

} // namespace som

#endif // SPEC_DOCUMENT_HPP
