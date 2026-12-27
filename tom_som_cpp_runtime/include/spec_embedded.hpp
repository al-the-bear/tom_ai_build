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
 * The SOM document API of embedded members (setEmbedded, the canonical
 * writing, the bound document) is not part of this runtime.
 */
#ifndef SPEC_EMBEDDED_HPP
#define SPEC_EMBEDDED_HPP

#include <functional>
#include <optional>
#include <string>
#include <utility>
#include <vector>

#include "som_json.hpp"
#include "spec_json_schema.hpp"
#include "yaml.hpp"

namespace som {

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

} // namespace som

#endif // SPEC_EMBEDDED_HPP
