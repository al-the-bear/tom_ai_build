/* spec_diff — the semantic diff of two specification versions (RC-T1,
 * `tom_specs_release_cycles.md`): two document sets compared document by
 * document and section by section, built on compareSpecVersions.
 *
 * specDiff is pure: it takes both sides as documents (each a list of file name
 * and document; the files of one root are fragments of one document) and
 * answers every change by document path — `added`, `removed`, `moved` (list
 * items matched by section id; an item moved to another list keeping its
 * stored section id), `changed` — with the old and new value, a word diff for
 * text, embedded values by entry and the heading change ids of the changed
 * section beside it. specDiffMarkdown writes the report. Reading files,
 * folders and git versions is the caller's (`tomspecs :spec-diff`).
 *
 * A port of the Dart reference `release/spec_diff.dart`. */
#ifndef SPEC_DIFF_HPP
#define SPEC_DIFF_HPP

#include <map>
#include <optional>
#include <stdexcept>
#include <string>
#include <vector>

#include "som_json.hpp"
#include "spec_document.hpp"
#include "spec_document_set.hpp"
#include "spec_json_schema.hpp"
#include "spec_model.hpp"

namespace som {

/* How the inline marks of both sides are read before they are compared. */
enum class SpecDiffMarks {
  /* Every mark accepted and every comment, question and conflict block
   * removed: the clean new state of each side. */
  Accept,
  /* Every mark rejected and every block removed: the state before the marked
   * changes. */
  Reject,
  /* As written: marks and blocks are part of the text. */
  Keep
};

/* `accept`, `reject`, `keep`. */
const char* specDiffMarksName(SpecDiffMarks marks);
/* The marks mode named `name`; nullopt for any other name. */
std::optional<SpecDiffMarks> specDiffMarksByName(const std::string& name);

/* What happened at a place. */
enum class SpecDiffChangeKind {
  /* Only the later side holds it. */
  Added,
  /* Only the earlier side holds it. */
  Removed,
  /* A list item standing at another path (matched by its section id). */
  Moved,
  /* Both hold it, different. */
  Changed
};

/* `added`, `removed`, `moved`, `changed`. */
const char* specDiffChangeKindName(SpecDiffChangeKind kind);

/* Why two sides are not compared. */
enum class SpecDiffRefusalCode {
  /* The earlier side's documents do not form a document set. */
  FromDocuments,
  /* The later side's documents do not form a document set. */
  ToDocuments
};

/* `fromDocuments`, `toDocuments`. */
const char* specDiffRefusalCodeName(SpecDiffRefusalCode code);

/* Two sides specDiff does not compare. */
class SpecDiffRefusal : public std::runtime_error {
public:
  SpecDiffRefusal(SpecDiffRefusalCode code, const std::string& message,
                  std::optional<std::string> set = std::nullopt)
      : std::runtime_error(message), code(code), message(message),
        set(std::move(set)) {}

  SpecDiffRefusalCode code;
  /* What is wrong, in words. */
  std::string message;
  /* The refusal of the document set (SpecDocumentSetError::toJson), or
   * nullopt. */
  std::optional<std::string> set;

  /* `{code, set, message}`. */
  std::string toJson() const;
};

/* One change of the diff. */
struct SpecDiffChange {
  /* The place: a value's path, an item's path (its later one for a move). */
  std::string path;
  SpecDiffChangeKind kind = SpecDiffChangeKind::Changed;
  /* A form field's name; `@headline`, `@codeSpec`, `@units`, `@sectionId`
   * (an item's section id); for an embedded value `#<key><pointer>` (the
   * entry by its item key and the place inside it), or the pointer alone for
   * a value that is no keyed list; nullopt otherwise. */
  std::optional<std::string> field;
  /* For a move: the earlier path and the later one. */
  std::optional<std::string> from, to;
  /* The value before (null when added): a text as read (a JSON string), or
   * for an embedded value any JSON value. */
  JsonRef oldValue;
  /* The value after (null when removed). */
  JsonRef newValue;
  /* For a changed text: the later text with its differences marked as review
   * marks render them (markChangeText). */
  std::optional<std::string> textDiff;
  /* The heading change ids of the section the change belongs to, in the later
   * side (the earlier one for a removal); nullopt when it holds none. */
  std::optional<std::vector<std::string>> changeIds;
  /* The section the change belongs to (its group in the report). */
  std::string section;

  /* `path` and `kind`, then each other key that has a value: `field`,
   * `from`, `to`, `old`, `new`, `textDiff`, `changeIds`. */
  std::string toJson() const;
};

/* One document of the diff. */
struct SpecDiffDocument {
  /* Its name: the first fragment's file name (the later side's). */
  std::string document;
  /* Its root's section id (`SBP`). */
  std::string root;
  /* Its changes, by path. */
  std::vector<SpecDiffChange> changes;

  /* `{document, root, changes}`. */
  std::string toJson() const;
};

/* What specDiff answers. */
struct SpecDiff {
  /* The two sides, as named. */
  std::string from, to;
  /* Every document either side holds, the later side's first. */
  std::vector<SpecDiffDocument> documents;

  /* How many changes of each kind, and in all: added, removed, moved,
   * changed, total (in this order). */
  std::vector<std::pair<std::string, int>> counts() const;
  /* Whether the two sides are equal. */
  bool isEmpty() const;
  /* `{from, to, documents, counts}`. */
  std::string toJson() const;
};

/* The semantic diff of `from` and `to` (each a list of file name and
 * document; the files of one root are fragments of one document, assembled
 * first — refused `fromDocuments` / `toDocuments`), named `fromLabel` and
 * `toLabel`:
 *
 * - documents are matched by their root; a document of one side only is
 *   compared with nothing;
 * - each side's inline marks are read as `marks` says first;
 * - each pair is compared value by value (compareSpecVersions), changed texts
 *   with their word diff, embedded values as data by entry, list items by
 *   section id — an item of one side only `added` / `removed`; an item
 *   standing at another path `moved`; an item of one side only whose stored
 *   section id the other side holds in another list `moved` there; a renamed
 *   item's section id `changed` (`@sectionId`);
 * - `path` keeps the changes at or below a document path (a move by either of
 *   its paths);
 * - beside each change the heading change ids of its section.
 *
 * Throws SpecDiffRefusal. */
SpecDiff specDiff(const SpecModel& model,
                  const std::vector<SpecNamedDocument>& from,
                  const std::vector<SpecNamedDocument>& to,
                  const std::string& fromLabel = "from",
                  const std::string& toLabel = "to",
                  SpecDiffMarks marks = SpecDiffMarks::Accept,
                  const std::optional<std::string>& path = std::nullopt,
                  const SpecSchemaResolver* schemas = nullptr);

/* `diff` as a Markdown report: a header with the two sides and the counts,
 * then per document and per section its changes, each with its old and new
 * value and its text diff. */
std::string specDiffMarkdown(const SpecDiff& diff);

} // namespace som

#endif // SPEC_DIFF_HPP
