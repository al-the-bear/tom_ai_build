/* spec_document_markdown_internal — the Markdown codec's object and the
 * helpers its navigation (`spec_document_markdown_linked.cpp`, SOM §11.2,
 * §11.11) and generated parts (`spec_document_markdown_generated.cpp`, SOM
 * §11.12) read (private to the library). The split follows the C runtime's
 * `spec_document_markdown_internal.h` (the Rust runtime's
 * `spec_document_markdown_linked.rs` / `spec_document_markdown_generated.rs`
 * child modules). */
#ifndef SPEC_DOCUMENT_MARKDOWN_INTERNAL_HPP
#define SPEC_DOCUMENT_MARKDOWN_INTERNAL_HPP

#include <map>
#include <memory>
#include <optional>
#include <set>
#include <string>
#include <utility>
#include <vector>

#include "spec_document.hpp"
#include "spec_document_markdown.hpp"
#include "spec_document_set.hpp"
#include "spec_meta.hpp"
#include "spec_meta_bridge.hpp"
#include "spec_model.hpp"
#include "spec_model_links.hpp"
#include "spec_place.hpp"
#include "spec_reflection.hpp"

namespace som {
namespace mdi {

class MdNav;
class MdGen;

/* A meta node with its path relative to the node it was collected from. */
struct NodeRel {
  const SomMetaNode* node;
  std::string rel;
};

/* How a heading's anchor is qualified (SOM §11.2): a plain heading, a list
 * container, a list item, a `@SameAs` copy. */
enum class AnchorKind { kPlain, kContainer, kItem, kCopy };

/* The codec: the model, the document being written (null while parsing), the
 * metadata trees per root type, and the state of the export in progress. */
class MdCodec {
public:
  MdCodec(const SpecModel& model, const SpecDocument* document);
  ~MdCodec();
  MdCodec(const MdCodec&) = delete;
  MdCodec& operator=(const MdCodec&) = delete;

  const SpecModel& model() const { return model_; }
  const SpecDocument* document() const { return document_; }
  /* The codec's document, an empty one while parsing. */
  const SpecDocument& doc();

  /* Returns the cached / newly-built tree for `rootType`, or nullptr writing
   * `*err`. Ownership stays with the codec. */
  SomMetaTree* treeFor(const std::string& rootType, std::string* err);

  const SpecClass* classNamed(const std::string& name) const {
    return model_.classNamed(name);
  }

  /* The model's anchor pairs, from a set of no documents: the Blueprint's
   * root class name ("" when the model's synced positions cannot be paired)
   * and the pairs. Built once. */
  const std::pair<std::string, std::vector<SpecSyncPair>>& syncPairs();

  /* When non-null, every heading written appends the document path it renders,
   * in emission order (markdownExportRootWithMap). Borrowed. */
  std::vector<std::string>* headingPaths = nullptr;

  /* The export's options (markdownExportRootWithOptions): sections deeper
   * than level 6 as styled-div headings, and the readable header written
   * after the docspec line. */
  bool headingDivs = false;
  std::optional<std::string> readableHeader;
  /* The files a link to another document root names. */
  std::string fileStem;
  std::map<std::string, std::string> documentFiles;
  /* The anchors of each document of the set (borrowed from the export's
   * options); null writes every link the model implies. */
  const std::map<std::string, std::set<std::string>>* linkTargets = nullptr;
  /* Whether the `linked` markers (SOM §11.11) and the generated parts (SOM
   * §11.12) are written. */
  bool linkedMarkers = true;
  bool generatedParts = true;

  /* The root the current export renders (the target of same-document links)
   * and its metadata tree; null outside an export. */
  const SpecRoot* currentRoot = nullptr;
  SomMetaTree* currentTree = nullptr;
  /* The navigation and the generated parts of the export in progress (null
   * outside an export, `gen` null without generated parts). */
  std::unique_ptr<MdNav> nav;
  std::unique_ptr<MdGen> gen;
  /* The document's keys of one kind, byte-sorted, once per export. */
  std::map<std::string, std::vector<std::string>> sortedKeys;
  /* The class names each root reaches, for reference links. */
  std::map<std::string, std::set<std::string>> reach;

  /* Whether the value at `path` is an embedded member (SOM §11.3 rule 7);
   * cached per path. */
  bool isEmbedded(const std::string& path);
  /* The codec of the export or parse in progress on this thread (the
   * innermost), or null. */
  static MdCodec* active();

private:
  const SpecModel& model_;
  const SpecDocument* document_;
  std::map<std::string, std::unique_ptr<SomMetaTree>> trees_;
  std::optional<std::pair<std::string, std::vector<SpecSyncPair>>> sync_;
  std::unique_ptr<SpecDocument> empty_;
  std::map<std::string, bool> embeddedPaths_;
  MdCodec* previousActive_ = nullptr;
};

/* ---- the codec's helpers (spec_document_markdown.cpp) -------------------- */

/* The heading id of `node`. */
std::string mdHeadingIdOf(MdCodec& c, const SomMetaNode& node);
bool mdIsTransparentSection(MdCodec& c, const SomMetaNode& n);
bool mdIsTransparentValue(const SomMetaNode& n);
bool mdIsCopyNode(const MdCodec& c, const SomMetaNode& n);
/* The anchor of heading `id` below a scope / section, and the new scope. */
std::pair<std::string, std::optional<std::vector<std::string>>>
mdQualifyAnchor(const std::optional<std::vector<std::string>>& scope,
                const std::optional<std::string>& section,
                const std::string& id, AnchorKind kind);
/* The transparent body slots / the heading children of `node`. */
std::vector<NodeRel> mdBodySlots(MdCodec& c, const SomMetaNode& node);
std::vector<NodeRel> mdEffectiveChildren(MdCodec& c, const SomMetaNode& node);
/* `value` as a table cell, reference ids written as links. */
std::string mdLinkedCellText(MdCodec& c, const SomFormFieldMeta& f,
                             const std::string& value);
/* The rendition file of `root` (file stem, document files). */
std::string mdFileOfRoot(MdCodec& c, const SpecRoot& root);
/* Whether a link into `root` at `anchor` is written: always without the
 * codec's link targets, else only when they hold the root and its anchor. */
bool mdHasTarget(const MdCodec& c, const SpecRoot& root,
                 const std::string& anchor);
/* Whether the codec's link targets hold `root` but not its `anchor`: the
 * element is not in the other document's rendition. */
bool mdLacksTarget(const MdCodec& c, const SpecRoot& root,
                   const std::string& anchor);

/* ---- the navigation (spec_document_markdown_linked.cpp) ------------------ */

/* Written by the emitter where a markable place has no entry: replaced by
 * `[]{.linked}` when the value written after it begins with a `linked` span,
 * else removed with its blank line (SOM §11.11). */
inline constexpr const char* kLinkedPlaceholder = "\x1f"
                                                  "linked"
                                                  "\x1f";

/* A path walked through a tree: the anchor and id of the heading it ends at,
 * that heading's path, the path as a pattern (items `<list>-*`), the items'
 * ids on the way and the node reached (null: not reached). */
struct MdWalk {
  std::string anchor;
  std::string headingId;
  std::string headingPath;
  std::string pattern;
  std::vector<std::string> itemIds;
  const SomMetaNode* node = nullptr;
};

/* One root's navigation: anchors, markable places and marker entries. Both
 * are written from the model and the document's own values, and nothing of
 * either is stored: the parser removes the anchors and the marker. */
class MdNav {
public:
  MdNav(const SpecModel& model, const SpecRoot& root, const SomMetaTree& tree);

  const SomMetaTree& tree() const { return *tree_; }
  SpecReflection refl() const { return SpecReflection(*model_); }
  std::string rootSeg() const { return SpecReflection::rootSegment(*root_); }

  /* `path` (concrete, or a pattern whose `<list>-*` segments take `ids` in
   * order) walked through `other` (null: this root's tree, the items' ids
   * read from the codec's document; else no document). */
  std::shared_ptr<const MdWalk> walk(MdCodec& c, const std::string& path,
                                     const SomMetaTree* other = nullptr,
                                     const std::vector<std::string>& ids = {});
  /* The anchor of the heading `path` names in this document. */
  std::string anchorOf(MdCodec& c, const std::string& path);
  /* Whether the heading at `path` carries one of the links of SOM §11.11. */
  bool markable(MdCodec& c, const std::string& path);
  /* The marker's entries at the heading `path`, in the order of SOM §11.11;
   * empty when `path` is not markable or carries no link this time.
   * `sectionTable`: the heading's children are written as a section table. */
  std::vector<std::string> entries(MdCodec& c, const std::string& path,
                                   bool sectionTable);
  /* For an item path, its list's path; unset otherwise. */
  std::optional<std::string> itemListPath(const std::string& path) const;
  /* The `Id` cell of a records row standing for summary element `item` of
   * `listPath` whose `@SummaryOf` has no `match` (SOM §11.5, §11.11); unset
   * when the list is no such summary. */
  std::optional<std::string> summaryIdCell(MdCodec& c, const std::string& item,
                                           const std::string& listPath,
                                           const std::string& id);

private:
  /* One side of a `@SyncedWith` pair: its anchor here, the other root, the
   * anchor there, whether this side holds the values, the sync. */
  struct Side {
    std::string mine;
    const SpecRoot* other;
    std::string theirs;
    bool holder;
    SpecSync sync;
  };
  /* One derived value at a heading: a link to a source ("": none) and the
   * derived field's name ("": a derived section). */
  struct DerivedSource {
    std::string link;
    std::string field;
  };
  /* A detail element a summary element names: its id, its anchor and the
   * other root it is in (null: this document). */
  struct SummaryTarget {
    std::string id;
    std::string anchor;
    const SpecRoot* other;
  };

  std::string itemId(const SpecDocument* d, const SomMetaNode& listNode,
                     const std::string& itemPath) const;
  const SpecRoot* rootOfType(const std::string& type) const;
  const std::vector<Side>& allSides(MdCodec& c);
  const std::vector<SpecSameAsBinding>& sameAsBindings();
  bool underCopy(const std::string& pattern);
  const Side* sharedListSide(MdCodec& c, const std::string& listPattern,
                             const std::string& concreteList);
  std::optional<SpecSummaryOf> summaryOfList(const std::string& listPath) const;
  bool sameDocument(const SpecSummaryOf& s) const;
  void loadDetailLists(MdCodec& c);
  bool computeMarkable(MdCodec& c, const std::string& path);
  std::string link(MdCodec& c, const std::string& id, const std::string& anchor,
                   const SpecRoot* other) const;
  const std::map<std::string, std::vector<std::string>>&
  summaryLinks(MdCodec& c);
  std::vector<std::string> summaryIds(MdCodec& c, const std::string& element,
                                      const SpecSummaryOf& s,
                                      const std::string& ownId);
  std::vector<SummaryTarget> summaryTargets(MdCodec& c,
                                            const std::string& element,
                                            const std::string& listPath,
                                            const std::string& ownId,
                                            const SpecSummaryOf& s);
  std::string linkTo(MdCodec& c, const std::string& target);
  std::string sourceLink(MdCodec& c, const std::string& place,
                         const std::string& owner, bool probe);
  void derivedForm(MdCodec& c, const std::string& formPath,
                   const std::string& prefix, bool probe,
                   std::vector<DerivedSource>& out);
  void derivedMember(MdCodec& c, const std::string& memberPath,
                     const std::string& name, bool probe,
                     std::vector<DerivedSource>& out);
  std::vector<DerivedSource> derivedSources(MdCodec& c, const std::string& path,
                                            const SomMetaNode& node, bool probe,
                                            bool sectionTable);
  std::vector<std::string> extractFrom(MdCodec& c, const std::string& path);

  const SpecModel* model_;
  const SpecRoot* root_;
  const SomMetaTree* tree_;
  std::map<std::string, std::shared_ptr<const MdWalk>> walks_;
  std::optional<std::vector<Side>> sides_;
  std::optional<std::vector<SpecSameAsBinding>> sameAs_;
  /* Detail-list pattern -> the summary lists (patterns) of this document
   * naming its elements, and the patterns in insertion order. */
  bool detailLoaded_ = false;
  std::map<std::string, std::vector<std::string>> detailLists_;
  std::vector<std::string> detailKeys_;
  std::map<std::string, bool> markables_;
  std::optional<std::map<std::string, std::vector<std::string>>> summaryMap_;
};

/* Whether `paragraph` is exactly one span of kind `linked`. */
bool isLinkedParagraph(const std::string& paragraph);
/* `markdown` with every linked placeholder resolved: `[]{.linked}` where the
 * paragraph after it is a `linked` span, else removed with its blank line. */
std::string resolveLinkedPlaceholders(const std::string& markdown);

/* A link to a heading of the document being rendered, written while the
 * rendition's anchors are not yet known: `<open><anchor><sep><id><end>` (the
 * Dart runtime's `\u0000ref:<anchor>\u0001<id>\u0000`, with the control bytes
 * the C runtime uses), resolved by `resolveReferenceLinks` once the whole
 * rendition (and so every anchor) is written. */
inline constexpr const char* kRefOpen = "\x1e"
                                        "ref:";
inline constexpr const char* kRefSep = "\x1d";
inline constexpr const char* kRefEnd = "\x1e";

/* The reference placeholder of `id`, linking `anchor`. */
std::string referencePlaceholder(const std::string& id,
                                 const std::string& anchor);
/* The reference placeholder of `id`, linking `id`. */
std::string referencePlaceholder(const std::string& id);
/* The anchor a link to the heading `id` takes among `anchors`: `id` when it
 * is one, else the one anchor ending in `/<id>` (a heading below a list item
 * has a qualified anchor, SOM §11.2); unset when there is none, or more than
 * one. */
std::optional<std::string> resolveAnchor(const std::set<std::string>& anchors,
                                         const std::string& id);
/* `markdown` with every reference placeholder written as a link: to its
 * anchor when the rendition has it, else to the one anchor ending in
 * `/<id>`; as the id alone when there is neither, or several. */
std::string resolveReferenceLinks(const std::string& markdown);
/* Every anchor `<a id="..."></a>` of `markdown`. */
std::set<std::string> renditionAnchors(const std::string& markdown);

/* ---- the generated parts (spec_document_markdown_generated.cpp) ---------- */

/* Written by the emitter at a generated place without a table: replaced by an
 * empty `derived` block when the value written after it begins with a
 * `derived` block, else removed with its blank line (SOM §11.12). */
inline constexpr const char* kDerivedPlaceholder = "\x1f"
                                                   "derived"
                                                   "\x1f";

/* Whether the heading at `path` is a generated place (structural: its section
 * id opens a generated table). */
bool isGeneratedPlace(MdNav& nav, MdCodec& c, const std::string& path);

/* One root's generated parts (SOM §11.12): tables the rendition derives
 * completely from the links of a document, written at the start of the
 * section they belong to as a `derived` block and read back as nothing. */
class MdGen {
public:
  /* A generated table (defined in spec_document_markdown_generated.cpp). */
  struct Table;

  explicit MdGen(MdNav& nav) : nav_(&nav) {}

  /* The block written at the generated place `path` (its lines joined by
   * '\n'), null when its table has no row. */
  const std::string* block(MdCodec& c, const std::string& path);
  /* Whether a generated block stands at or beneath `path`, so the heading is
   * written even when the document holds no value there. */
  bool forces(MdCodec& c, const std::string& path);

private:
  const std::map<std::string, std::string>& blocks(MdCodec& c);
  const std::vector<std::string>& items(MdCodec& c);
  void collectItems(MdCodec& c, const SomMetaNode& node,
                    const std::string& path, std::vector<std::string>& out);
  std::string classId(const std::string& item) const;
  std::optional<std::string> tableBlock(MdCodec& c, const Table& table);
  std::string rowOwner(const std::string& item, const Table& table) const;
  std::string idCell(MdCodec& c, const std::string& item);

  MdNav* nav_;
  std::optional<std::map<std::string, std::string>> blocks_;
  std::optional<std::vector<std::string>> items_;
};

/* Whether `line` opens a `derived` block (`^ {0,3}:{3,}[
 * \t]*\{\.derived[\s}]`). */
bool opensDerived(const std::string& line);
/* Whether `line` closes the `derived` block `open` opens. */
bool closesDerived(const std::string& open, const std::string& line);
/* `markdown` with every derived placeholder resolved: an empty `derived`
 * block where the block after it opens a `derived` block, else removed with
 * its blank line. */
std::string resolveDerivedPlaceholders(const std::string& markdown);

} // namespace mdi
} // namespace som

#endif // SPEC_DOCUMENT_MARKDOWN_INTERNAL_HPP
