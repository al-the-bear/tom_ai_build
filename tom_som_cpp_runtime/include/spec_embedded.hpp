/* spec_embedded — embedded YAML sections (SOM §11.3 rule 7; the DocSpecs
 * specification, *Embedded YAML*), the DocSpecs side of the Dart reference
 * `spec_embedded` library: what a section's YAML must be
 * (SpecEmbeddedContent, the `content:` block of a section type with
 * `format: yaml`), its one fenced `yaml` block (findEmbeddedYamlBlock), the
 * YAML read into the JSON data model with the line of every node
 * (parseEmbeddedYaml), and the checks (checkEmbeddedYaml, checkEmbeddedValue)
 * under the DocSpecs finding names: `embeddedMissing`, `embeddedParse`,
 * `embeddedSchema`, `embeddedDuplicateKey`, `embeddedSchemaNotFound`,
 * `embeddedSchemaUnsupported`, and the warning `embeddedComments`.
 *
 * The value is read as DocSpecs reads it: YAML 1.2 with the core schema,
 * aliases expanded, a date kept as the string written, a map key that is not a
 * string a parse finding. The reader is this runtime's own (the codec's `yaml`
 * reader reads only the `*.tomspecs.yaml` subset): block and flow collections,
 * plain, quoted and block scalars, anchors, aliases, comments and the `!!str`
 * tag. A parse error's message is the reader's own; its line is the contract.
 *
 * The SOM document API of embedded members (SOM §11.3 rule 7, SOM §12.3
 * rule 8) — a member annotated `@ContentType('Embedded', …)` holds a YAML value
 * checked against a JSON Schema (the release document's dependency changes,
 * `DEPCH`, a list of todos keyed by `id`, are one):
 *
 * - **Stored as text.** A SpecDocument keeps the value as its YAML text in the
 *   content store, so `content(path)` answers the text and every text-level
 *   tool (review marks, diffs) keeps working; specEmbedded answers the parsed
 *   value. The `.tomspecs.yaml` codec writes it as the YAML list or mapping
 *   itself, the Markdown rendition as one fenced `yaml` block
 *   (embeddedYamlFence).
 * - **Written canonically.** specSetEmbedded writes a value as canonical YAML
 *   (writeEmbeddedYaml): the keys of a mapping in the order its schema declares
 *   them, two-space indent, block style only, strings quoted only where YAML
 *   needs it — so rewriting an unchanged value changes no byte. It refuses a
 *   value its schema does not accept and a stored block it cannot read. A
 *   document bound to its model (SpecEmbeddedBinding) writes every value of an
 *   embedded member this way.
 * - **Checked** as DocSpecs checks it, under the same finding names.
 */
#ifndef SPEC_EMBEDDED_HPP
#define SPEC_EMBEDDED_HPP

#include <functional>
#include <map>
#include <memory>
#include <optional>
#include <stdexcept>
#include <string>
#include <utility>
#include <vector>

#include "som_json.hpp"
#include "spec_json_schema.hpp"
#include "yaml.hpp"

namespace som {

class SpecDocument;
class SpecModel;
class SomMetaTree;
struct SpecField;
struct SomContentTypeMeta;

/* ---- finding codes (Dart-parity names) ----------------------------------- */

inline constexpr const char* kSpecEmbeddedMissing = "embeddedMissing";
inline constexpr const char* kSpecEmbeddedParse = "embeddedParse";
inline constexpr const char* kSpecEmbeddedSchema = "embeddedSchema";
inline constexpr const char* kSpecEmbeddedDuplicateKey = "embeddedDuplicateKey";
inline constexpr const char* kSpecEmbeddedSchemaNotFound =
    "embeddedSchemaNotFound";
inline constexpr const char* kSpecEmbeddedSchemaUnsupported =
    "embeddedSchemaUnsupported";
inline constexpr const char* kSpecEmbeddedComments = "embeddedComments";

/* The prefix of an `embeddedParse` message the YAML reader words; the text
 * after it differs between runtimes. */
inline constexpr const char* kSpecEmbeddedParserPrefix =
    "the YAML does not parse: ";

/* ---- content definition -------------------------------------------------- */

/* What the YAML of an embedded section must be: the `content:` block of a
 * DocSpecs section type with `format: yaml`. "" stands for an absent value. */
struct SpecEmbeddedContent {
  /* The content's media type, e.g.
   * `application/vnd.tom.tomspecs.dependency-changes+yaml`. */
  std::string mediaType;
  /* The JSON Schema the value satisfies: a `$id` or a path relative to the
   * DocSpecs schema file; "" when none is named. */
  std::string schema;
  /* The top level: `list`, `map` or `value` (any value, the default). */
  std::string shape = "value";
  /* With shape `list`: the key whose value identifies an entry; "" none. */
  std::string itemKey;

  /* The definition of a model member annotated `@ContentType('Embedded',
   * …)`; std::nullopt for any other member (and for null). */
  static std::optional<SpecEmbeddedContent> ofField(const SpecField* field);
  /* The definition carried by a metadata node's content type; std::nullopt
   * unless it is embedded. */
  static std::optional<SpecEmbeddedContent>
  ofMeta(const std::optional<SomContentTypeMeta>& meta);

  /* The shapes a value's top level may take: list, map, value. */
  static const std::vector<std::string>& shapes();
  /* The keys a DocSpecs `content:` block may hold, in order: media-type,
   * schema, shape, item-key. */
  static const std::vector<std::string>& docSpecsKeys();

  /* Reads the DocSpecs `content:` block `yaml` (a mapping) of section type
   * `typeName`. Refuses (std::nullopt, the message in `*err`) an unknown key,
   * a missing `media-type` or `schema`, a `shape` other than `list`, `map` or
   * `value`, and an `item-key` without `shape: list`. Values are typed by the
   * YAML 1.2 core schema (`schema: 42` is no string). */
  static std::optional<SpecEmbeddedContent>
  fromDocSpecs(const std::string& typeName, const YamlValue& yaml,
               std::string* err);

  /* The address of the list entry whose item key value is `keyValue` in the
   * section `sectionId`: `<SECTION-ID>#<key value>` (`DEPCH#DEP-3`). */
  static std::string entryAddress(const std::string& sectionId,
                                  const std::string& keyValue) {
    return sectionId + "#" + keyValue;
  }
};

/* ---- the fenced block ---------------------------------------------------- */

/* The fenced `yaml` block of an embedded section's text: its content and the
 * line of its first content line; or why the text holds no single block. */
struct SpecEmbeddedBlock {
  /* The YAML between the fences (lines joined by `\n`). */
  std::string content;
  /* The line (1-based, in the numbering the caller gave) of the content's
   * first line; 0 with a problem. */
  int contentLine = 0;
  /* Why there is no single block; "" when there is one. */
  std::string problem;

  bool ok() const { return problem.empty(); }
};

/* The one fenced `yaml` block of an embedded section's text `lines` (exactly
 * one block whose language is `yaml`, nothing beside it but blank lines), or
 * why there is none. `firstLine` is the line number of `lines[0]`. */
SpecEmbeddedBlock findEmbeddedYamlBlock(const std::vector<std::string>& lines,
                                        int firstLine = 1);

/* ---- parsing ------------------------------------------------------------- */

/* An embedded YAML text read into the JSON data model. */
struct SpecEmbeddedParse {
  /* The value: objects with string keys, arrays, strings, numbers, booleans
   * and null (a JSON null for an empty text). Null too when `errors` is not
   * empty. */
  JsonRef value;
  /* The line (1-based, in the text) of each node, by its JSON Pointer (""
   * the root, `/0/provider`), in the order the nodes were met. */
  std::vector<std::pair<std::string, int>> lines;
  /* Why the text does not read: (message, 1-based line or none), in order. */
  std::vector<std::pair<std::string, std::optional<int>>> errors;
  /* The line (1-based) of the first YAML comment, when there is one. */
  std::optional<int> commentLine;

  /* Whether the text reads. */
  bool ok() const { return errors.empty(); }

  /* The line of the node at `pointer`, else of its nearest ancestor that has
   * one. */
  std::optional<int> lineOf(const std::string& pointer) const;
};

/* Reads the YAML `text` of an embedded value (YAML 1.2 core schema, aliases
 * expanded, dates kept as the string written). A map key that is not a string
 * is an error at its line; a duplicate key, an undefined alias or a syntax
 * error is one error at its line. */
SpecEmbeddedParse parseEmbeddedYaml(const std::string& text);

/* ---- checking ------------------------------------------------------------ */

/* One finding of an embedded value: its code (a kSpecEmbedded… name), its
 * message and the line it concerns (in the numbering the check was given),
 * when known. */
struct SpecEmbeddedFinding {
  std::string code;
  std::string message;
  std::optional<int> line;

  /* Whether it is a warning: only `embeddedComments` is. */
  bool isWarning() const { return code == kSpecEmbeddedComments; }
};

/* The findings of an embedded YAML `text` (the content of its fenced block,
 * whose first line is line `firstLine`) of a section defined by `content` in
 * the section `sectionId` — in this order: the parse (`embeddedParse`, and
 * nothing else then), the comments (`embeddedComments`), then
 * checkEmbeddedValue. */
std::vector<SpecEmbeddedFinding>
checkEmbeddedYaml(const std::string& text, const SpecEmbeddedContent& content,
                  const SpecSchemaResolver& resolver,
                  const std::string& sectionId, int firstLine = 1);

/* The findings of a parsed embedded `value`, in this order: the shape (an
 * `embeddedSchema` at `$`), the item key (`embeddedDuplicateKey`: an entry
 * without the key, a key value that repeats — reported at the repeat), then
 * the schema — `embeddedSchemaNotFound` when it or a schema it `$ref`s is not
 * found, else each unsupported keyword met (`embeddedSchemaUnsupported`) and
 * each error (`embeddedSchema`, `<JSON path>: <message>`). `lineOf` maps a
 * JSON Pointer to its line (none: no lines). */
std::vector<SpecEmbeddedFinding> checkEmbeddedValue(
    const JsonRef& value, const SpecEmbeddedContent& content,
    const SpecSchemaResolver& resolver, const std::string& sectionId,
    const std::function<std::optional<int>(const std::string&)>& lineOf =
        nullptr);

/* The findings of a stored embedded value `text` of the member `content` in
 * the section `sectionId` (the instance tier, SOM §9 phase 11):
 * `embeddedMissing` for an empty value, and for rendition text
 * (isEmbeddedRenditionText) whose content is not one fenced `yaml` block (else
 * its block is checked, lines counted in `text`); otherwise checkEmbeddedYaml,
 * lines counted in the YAML text. */
std::vector<SpecEmbeddedFinding>
checkEmbeddedStored(const std::string& text, const SpecEmbeddedContent& content,
                    const SpecSchemaResolver& resolver,
                    const std::string& sectionId);

/* ---- the document API (SOM §11.3 rule 7) --------------------------------- */

/* An embedded value that was not read or not written; nothing was changed. */
class SpecEmbeddedException : public std::runtime_error {
public:
  SpecEmbeddedException(std::string code, std::string path,
                        const std::string& message,
                        std::vector<SpecEmbeddedFinding> findings = {})
      : std::runtime_error(message), code(std::move(code)),
        path(std::move(path)), findings(std::move(findings)) {}

  /* Why: `embeddedParse` (the stored text, or the text written, does not
   * read), `embeddedMissing` (rendition text), `embeddedSchema`,
   * `embeddedDuplicateKey` or `embeddedSchemaNotFound` (the value was not
   * written) — a kSpecEmbedded… name. */
  std::string code;
  /* The document path. */
  std::string path;
  /* The findings behind it, in order; may be empty. */
  std::vector<SpecEmbeddedFinding> findings;
};

/* The definition of the embedded member at `path` of a document of `model`;
 * std::nullopt when `path` is no embedded content leaf. */
std::optional<SpecEmbeddedContent>
specEmbeddedContentAt(const SpecModel& model, const std::string& path);

/* The section id an embedded value at `path` reports its entries under
 * (`DEPCH` in `DEPCH#DEP-3`): the stored id of the item it belongs to, else the
 * owner's section id, else the owner's path segment. */
std::string specEmbeddedSectionId(const SpecModel& model,
                                  const SpecDocument& doc,
                                  const std::string& path);

/* Whether a stored embedded value is rendition text rather than YAML: it holds
 * a line opening a fence at column 0 (three backticks or `~~~`), which no YAML
 * text of a value holds. Such text comes from a Markdown section whose content
 * was not one fenced `yaml` block; it is kept as written. */
bool isEmbeddedRenditionText(const std::string& text);

/* The fenced block the Markdown rendition writes for the stored YAML `text`:
 * a `yaml` fence of backticks one longer than the longest run of backticks
 * starting any line of `text` (at least three). Rendition text is written as
 * it is. */
std::string embeddedYamlFence(const std::string& text);

/* The stored text of a Markdown section's body `value` for an embedded member:
 * the inner text of its one fenced `yaml` block, else `value` as written. */
std::string embeddedTextOfRendition(const std::string& value);

/* The view of `content`'s schema the canonical writing orders keys by; null
 * when the content names no schema or it is not found (keys then keep their
 * given order). */
SpecSchemaViewRef
embeddedSchemaView(const std::optional<SpecEmbeddedContent>& content,
                   const SpecSchemaResolver& resolver);

/* `value` (the data model) as canonical YAML text, without a final line break
 * (SOM §11.3 rule 7): the keys of a mapping in the order `schema` declares its
 * `properties` (a `$ref`'d schema's first), then the keys it does not name in
 * their given order; block style, two-space indent; an empty list `[]`, an
 * empty mapping `{}`; `null`, `true` / `false`, an integer in decimal, a float
 * as the review pass prints it; a string plain when isPlainYamlScalar allows it
 * and the YAML 1.2 core schema reads it as a string, a string with line breaks
 * as a `|-` block when isEmbeddedBlockString allows it (verified by reading it
 * back), every other string double-quoted (embeddedDoubleQuoted). A mapping key
 * is written the same way, never as a block. std::invalid_argument for a
 * number that is not finite. */
std::string writeEmbeddedYaml(const JsonRef& value,
                              const SpecSchemaViewRef& schema = nullptr);

/* The canonical lines of `value` as a mapping value or list item lays them
 * out: the first line follows `key: ` or `- `; every further line is indented
 * by two by the caller. */
std::vector<std::string> embeddedYamlLines(const JsonRef& value,
                                           const SpecSchemaViewRef& schema);

/* Whether the string `s` may be written as a `|-` block: it holds a line break
 * and does not end with one; no control character but line break and tab; its
 * first non-empty line does not start with a space; no line is made of white
 * space alone. */
bool isEmbeddedBlockString(const std::string& s);

/* `s` as a double-quoted YAML scalar. */
std::string embeddedDoubleQuoted(const std::string& s);

/* The parsed value at `path` (lists, maps, strings, numbers, booleans, null);
 * null when the path holds nothing. SpecEmbeddedException `embeddedParse`, or
 * `embeddedMissing` for rendition text, when the stored text does not read. */
JsonRef specEmbedded(const SpecDocument& doc, const std::string& path);

/* Writes `value` at the embedded member `path` of a document of `model` as
 * canonical YAML (keys in its schema's order). Every runtime writer of an
 * embedded value goes through here. Refused with a SpecEmbeddedException,
 * nothing written: `embeddedParse` when the text stored there does not read;
 * `embeddedSchema`, `embeddedDuplicateKey` or `embeddedSchemaNotFound` when
 * `value` does not pass checkEmbeddedValue (an unsupported keyword alone does
 * not refuse it). `schemas` finds the schema (null: the bundled copies).
 * std::invalid_argument when `path` is no embedded member. */
void specSetEmbedded(SpecDocument& doc, const std::string& path,
                     const JsonRef& value, const SpecModel& model,
                     const SpecSchemaResolver* schemas = nullptr);

/* The entry of the list at the embedded member `path` whose item key value is
 * `key` (the `DEPCH#DEP-3` address); null when none has it.
 * std::invalid_argument when the member has no item key. */
JsonRef specEmbeddedEntry(const SpecDocument& doc, const std::string& path,
                          const std::string& key, const SpecModel& model);

/* An item key value as the address and the messages write it, as Dart's string
 * interpolation prints it. */
std::string embeddedKeyString(const JsonRef& v);

/* The canonical text of `text` at `path` of a document of `model`, for the
 * writers that carry a value over as it is (a rename of an id, a merge of
 * review copies, a strip of the notation): the canonical writing when `path` is
 * an embedded member, `text` reads as YAML and every review mark in it stays
 * as written; std::nullopt otherwise. `schemas` null: the bundled copies. */
std::optional<std::string>
embeddedCanonicalText(const SpecModel& model, const std::string& path,
                      const std::string& text,
                      const SpecSchemaResolver* schemas = nullptr);

/* The findings that refuse a write: every one but `embeddedSchemaUnsupported`.
 */
std::vector<SpecEmbeddedFinding>
embeddedRefusing(const std::vector<SpecEmbeddedFinding>& findings);

/* Whether `a` and `b` hold the same review marks, markup for markup. */
bool embeddedSameMarks(const std::string& a, const std::string& b);

/* ---- the binding --------------------------------------------------------- */

/* The embedded members of a document's model, bound to the document
 * (SpecDocument::setEmbeddedBinding) so that every write of one goes through
 * the canonical writing (SOM §11.3 rule 7). With a binding,
 * SpecDocument::setContent reads a non-empty value written at an embedded
 * member as YAML, checks it against the member's schema and stores it
 * canonically (canonical); a value that does not read or does not pass is
 * refused with a SpecEmbeddedException and nothing is written.
 * SpecDocument::fromYaml binds a document whose tree has an embedded member
 * (ofTree). The model or tree is borrowed and must outlive the binding. */
class SpecEmbeddedBinding {
public:
  /* Binds `model`'s embedded members; `schemas` null: the bundled copies. */
  explicit SpecEmbeddedBinding(const SpecModel& model,
                               const SpecSchemaResolver* schemas = nullptr);
  /* Binds the embedded members of the root `tree` describes. */
  static std::shared_ptr<SpecEmbeddedBinding>
  ofTree(const SomMetaTree& tree, const SpecSchemaResolver* schemas = nullptr);
  /* Whether `tree` holds an embedded member anywhere. */
  static bool treeHasEmbedded(const SomMetaTree& tree);

  /* The model whose members are bound; null for a binding of a tree. */
  const SpecModel* model() const { return model_; }
  /* The tree whose members are bound; null for a binding of a model. */
  const SomMetaTree* tree() const { return tree_; }
  /* Finds the members' JSON Schemas. */
  const SpecSchemaResolver& schemas() const { return schemas_; }

  /* The definition of the embedded member at `path`; std::nullopt for any
   * other path. */
  std::optional<SpecEmbeddedContent> contentAt(const std::string& path) const;
  /* The section id the entries of the member at `path` are addressed under. */
  std::string sectionIdAt(const SpecDocument& doc,
                          const std::string& path) const;
  /* The canonical text of `text` written at the embedded member `path` of
   * `doc`, checked as specSetEmbedded checks a value; `text` itself when
   * `path` is no embedded member. SpecEmbeddedException `embeddedParse` when
   * `text` is not YAML or a review mark in it stands outside a text value;
   * `embeddedSchema`, `embeddedDuplicateKey` or `embeddedSchemaNotFound` when
   * the value does not pass. */
  std::string canonical(const SpecDocument& doc, const std::string& path,
                        const std::string& text) const;

private:
  SpecEmbeddedBinding(const SpecModel* model, const SomMetaTree* tree,
                      const SpecSchemaResolver* schemas);
  const SpecModel* model_ = nullptr;
  const SomMetaTree* tree_ = nullptr;
  SpecSchemaResolver schemas_;
  mutable std::map<std::string, std::optional<SpecEmbeddedContent>> defs_;
};

} // namespace som

#endif // SPEC_EMBEDDED_HPP
