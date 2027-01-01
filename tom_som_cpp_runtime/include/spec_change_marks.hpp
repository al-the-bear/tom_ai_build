/* spec_change_marks — the write path of a release in work (SOM §11.9.3,
 * *Release change marks*; SOM §11.2, the heading change ids `changes`):
 * whether a write is marked at all (specChangeMode), the release a `PRM`
 * records (specReleaseOfPrm), the section a changed value belongs to
 * (specChangeSectionOf), and the one writer every writer of a release goes
 * through (SpecChangeWriter).
 *
 * Every value SpecChangeWriter writes is marked against the value's round
 * original with the context's change items (changeMarkText), and every
 * section it changes accumulates the items in its heading change ids — the
 * section a value belongs to and no parent. Structural writes: a new list item
 * gets the items in its own heading's change ids and its values are written
 * plain; a removed list item puts them on the heading of its list; a moved or
 * renamed item keeps its ids and gets the items. The document-set operations
 * run plain on the release's view of a document (specReleaseView) and hand the
 * result to SpecChangeWriter::adopt.
 *
 * A port of the Dart reference `release/spec_change_marks.dart` (by way of the
 * Java runtime's SpecChangeWriter, SpecChangeMarks and SpecChangeContext). */
#ifndef SPEC_CHANGE_MARKS_HPP
#define SPEC_CHANGE_MARKS_HPP

#include <functional>
#include <map>
#include <optional>
#include <set>
#include <stdexcept>
#include <string>
#include <utility>
#include <vector>

#include "spec_document.hpp"
#include "spec_document_set.hpp"
#include "spec_json_schema.hpp"
#include "spec_model.hpp"
#include "spec_release.hpp"
#include "spec_review_annotations.hpp"

namespace som {

/* What a release write is attributed to: the active change items, and the
 * author and time of its attribution tokens (SOM §11.9.3). */
struct SpecChangeContext {
  /* The change items the write serves, as named. */
  std::vector<std::string> changeItems;
  /* The review member the marks are attributed to, or nullopt. */
  std::optional<std::string> author;
  /* The change time the marks record, or nullopt (the writer's clock). */
  std::optional<std::string> at;

  /* `{changeItems, author, at}`. */
  std::string toJson() const;
};

/* Whether the writes of a release are marked (specChangeMode). */
enum class SpecChangeMode {
  /* Values are written as given: no release, a release not in work, the
   * initial development, a release without a change set, or a released one
   * written with `allowReleased`. */
  Plain,
  /* Values are written as release change marks naming the context's change
   * items, and the sections changed accumulate them in their heading change
   * ids. */
  Marked
};

/* `plain` or `marked`. */
const char* specChangeModeName(SpecChangeMode mode);

/* Why a write of a release is refused (SpecChangeRefusal). */
enum class SpecChangeRefusalCode {
  /* The release is `released` or `withdrawn`: its folder is closed to writes
   * unless the caller passes `allowReleased`. */
  ReleasedFolder,
  /* The release is in work and marks its changes, but the write names no
   * change item. */
  NoActiveChangeItems,
  /* A change item of the write is neither `CHI-ITEM-<n>` nor
   * `<version>:CHI-ITEM-<n>`, or is named twice. */
  ChangeItemInvalid,
  /* The write would change a passage a reviewer's proposal holds. */
  ReviewMarkInTheWay
};

/* `releasedFolder`, `noActiveChangeItems`, `changeItemInvalid`,
 * `reviewMarkInTheWay`. */
const char* specChangeRefusalCodeName(SpecChangeRefusalCode code);

/* A write of a release refused; nothing was written (SOM §11.9.3). */
class SpecChangeRefusal : public std::runtime_error {
public:
  SpecChangeRefusal(SpecChangeRefusalCode code, const std::string& message,
                    std::optional<std::string> path = std::nullopt,
                    std::optional<std::string> field = std::nullopt)
      : std::runtime_error(message), code(code), path(std::move(path)),
        field(std::move(field)) {}

  SpecChangeRefusalCode code;
  /* The value's document path, or nullopt. */
  std::optional<std::string> path;
  /* The value's field (a form field or the headline), or nullopt. */
  std::optional<std::string> field;

  /* `{code, path, field, message}`. */
  std::string toJson() const;
};

/* Whether the writes in `release` are marked: no release → plain; status
 * `released` or `withdrawn` → refused (`releasedFolder`) unless
 * `allowReleased`, then plain; status `inWork`, kind not `initial`, and a
 * change set with an item → marked; anything else → plain. */
SpecChangeMode specChangeMode(const SpecRelease* release,
                              bool allowReleased = false);

/* The release the release document `prm` of `model` records, read on its own
 * (SpecRelease::read of a set holding only it); nullopt when `prm` is no
 * `PRM`. */
std::optional<SpecRelease> specReleaseOfPrm(const SpecModel& model,
                                            const SpecDocument& prm);

/* The section the value at `valuePath` belongs to (SOM §11.2): a body
 * (`…/content`) belongs to its parent; any other value is a section of its
 * own. */
std::string specChangeSectionOf(const std::string& valuePath);

/* A copy of `document` as the release has it so far: every release change
 * mark accepted, in content, form fields and headlines; the review marks left
 * as written. An embedded member of `model` (when given) is written
 * canonically again. What an operation that does not know release change
 * marks runs on before its result is adopted. The copy is unbound. */
SpecDocument specReleaseView(const SpecDocument& document,
                             const SpecModel* model = nullptr,
                             const SpecSchemaResolver* schemas = nullptr);
inline SpecDocument specReleaseView(const SpecDocument& document,
                                    const SpecModel& model,
                                    const SpecSchemaResolver* schemas) {
  return specReleaseView(document, &model, schemas);
}

/* The release's view of every document of a set, as it is before an
 * operation runs (`befores`, by name), and a set of copies of them the
 * operation runs on (`views`). */
struct SpecReleaseViews {
  std::vector<std::pair<std::string, SpecDocument>> befores;
  SpecDocumentSet views;
};
SpecReleaseViews specReleaseViews(const SpecDocumentSet& set);

/* The one write path of a release in work. Borrows the document (and the
 * model and schemas, when given), which must outlive it. */
class SpecChangeWriter {
public:
  using Clock = std::function<std::string()>;

  /* A writer for `document` attributing its writes to `context`; `model`,
   * `schemas` and `clock` may be null (`clock`: the time when the context
   * names none; null the system clock). Throws SpecChangeRefusal
   * (`noActiveChangeItems` when the context names no change item,
   * `changeItemInvalid` when an item is not one or is named twice) and
   * std::invalid_argument when the author is not a member id. */
  SpecChangeWriter(SpecDocument& document, SpecChangeContext context,
                   const SpecModel* model = nullptr,
                   const SpecSchemaResolver* schemas = nullptr,
                   Clock clock = nullptr);

  /* The writer for `document` in `release`: nullopt when its writes are plain
   * (specChangeMode), else a writer for `context`. Throws SpecChangeRefusal
   * (`releasedFolder`, and `noActiveChangeItems` when the release marks its
   * writes and `context` is nullopt). */
  static std::optional<SpecChangeWriter>
  forRelease(SpecDocument& document, const SpecRelease* release,
             const std::optional<SpecChangeContext>& context,
             bool allowReleased, const SpecModel* model = nullptr,
             const SpecSchemaResolver* schemas = nullptr);

  SpecDocument& document() const { return *document_; }
  const SpecChangeContext& context() const { return context_; }
  const SpecModel* model() const { return model_; }
  /* The change time the marks record. */
  const std::string& changedAt() const { return changedAt_; }

  /* Adds the context's change items to the heading change ids of the section
   * `sectionPath` (SOM §11.2): first-written order, no item twice. */
  void recordChange(const std::string& sectionPath);

  /* The section a value at `path` / `field` belongs to: a headline's is its
   * own. */
  static std::string sectionOf(const std::string& path,
                               const std::optional<std::string>& field);

  /* Writes `text` at `path` / `field` (nullopt: content; `@headline`: the
   * headline) as release change marks against the value's round original,
   * and adds the items to its section's heading change ids when it changed. A
   * value under a list item this writer added is written plain. An embedded
   * member (with the model) is read as YAML and written through setEmbedded.
   * Throws SpecChangeRefusal (`reviewMarkInTheWay`). */
  SpecChangeMarkedText setValue(const std::string& path,
                                const std::optional<std::string>& field,
                                const std::string& text);
  SpecChangeMarkedText setContent(const std::string& path,
                                  const std::string& text) {
    return setValue(path, std::nullopt, text);
  }
  SpecChangeMarkedText setFormField(const std::string& path,
                                    const std::string& field,
                                    const std::string& text) {
    return setValue(path, field, text);
  }
  SpecChangeMarkedText setHeadline(const std::string& path,
                                   const std::string& text) {
    return setValue(path, std::string(kSpecHeadlineField), text);
  }

  /* Marks the value at `path` / `field`, already written, as a change against
   * `earlier` (its round original). */
  SpecChangeMarkedText markAgainst(const std::string& path,
                                   const std::optional<std::string>& field,
                                   const std::string& earlier);

  /* Writes `value` (the JSON data model) at the embedded member `path` as
   * specSetEmbedded does, with the changes to its prose strings (a string
   * whose schema declares `contentMediaType: text/markdown`) written as
   * release change marks inside the string; every other changed key is
   * written as given and recorded only through the heading change ids of the
   * member's section. Needs the model (std::logic_error without). */
  void setEmbedded(const std::string& path, const JsonRef& value);

  /* Adds an item to the list at `listPath` (with `sectionId` when given): the
   * item gets the change items in its own heading's change ids, and the
   * values written under it afterwards are plain. */
  std::string addListItem(const std::string& listPath,
                          const std::optional<std::string>& sectionId =
                              std::nullopt);
  /* Removes the list item at `itemPath`: its list's heading gets the change
   * items, unless the list itself lies under an item this writer added. */
  bool removeListItem(const std::string& itemPath);
  /* Moves the list item (SpecDocument::moveListItem): it keeps its heading
   * change ids and gets the change items. */
  SpecListItemMove
  moveListItem(const SpecModel& model, const std::string& itemPath,
               long long toIndex,
               const std::optional<std::string>& toList = std::nullopt);
  /* Renames the list item at `itemPath` to `sectionId`: it keeps its heading
   * change ids and gets the change items. */
  void setItemSectionId(const std::string& itemPath,
                        const std::string& sectionId);
  /* Clears the section at `path`: every list item beneath it removed, every
   * value beneath it written empty as a deletion, its `codeSpec` and `units`
   * cleared with the change items on their sections. The heading change ids
   * stay. All or nothing (SpecChangeRefusal, nothing cleared). */
  void clearSection(const std::string& path);

  /* Writes `after` — what an operation made of `view`, this document's
   * release view as it was before the operation — into the document as
   * release change marks. `renamed` maps the item paths the operation
   * renumbered, old → new. All or nothing (SpecChangeRefusal
   * `reviewMarkInTheWay`; the document is left as it was). */
  void adopt(const SpecDocument& after, const SpecDocument& view,
             const std::vector<std::pair<std::string, std::string>>& renamed =
                 {});

private:
  SpecDocument* document_;
  SpecChangeContext context_;
  const SpecModel* model_;
  const SpecSchemaResolver* schemas_;
  std::string changedAt_;
  std::vector<std::string> added_;

  bool isNew(const std::string& path) const;
  bool isEmbedded(const std::string& path,
                  const std::optional<std::string>& field) const;
  bool isMarkdown(const std::string& path,
                  const std::optional<std::string>& field) const;
  std::string get(const std::string& path,
                  const std::optional<std::string>& field) const;
  void set(const std::string& path, const std::optional<std::string>& field,
           const std::string& value);
  SpecChangeMarkedText mark(const std::string& path,
                            const std::optional<std::string>& field,
                            const std::string& current,
                            const std::string& text);
  JsonPtr mergeEmbedded(const std::string& path, const JsonRef& old,
                        const JsonRef& neu, const SpecSchemaViewRef& view,
                        const std::string& itemKey);
  void doClearSection(const std::string& path);
  void adoptValue(const std::string& p, const std::optional<std::string>& field,
                  const std::string& a, const std::string& v,
                  const std::string& o, bool newHere,
                  std::vector<std::string>& changedSections);
};

/* renameId (spec_document_set.hpp) in a release in work (`context`, SOM
 * §11.9.3 *Release change marks*; null: plainly): the rename runs on the
 * release's view of each document and every value it changes is written as
 * release change marks of the context's items; the renamed element keeps its
 * heading change ids and gets the items. */
std::vector<SpecRenameChange> renameId(SpecDocumentSet& set,
                                       const std::string& from,
                                       const std::string& to,
                                       const SpecChangeContext* context);

} // namespace som

#endif // SPEC_CHANGE_MARKS_HPP
