/* spec_json_schema — the JSON Schemas of embedded sections (SOM §11.3 rule 7),
 * an idiomatic-C++ port of the Dart `spec_json_schema` library: where a schema
 * is found (SpecSchemaResolver) and a checker of the keywords the bundled
 * schemas use (SpecJsonSchemaChecker).
 *
 * No dependency: the checker is hand-written and follows the Dart reference
 * line for line, so the conformance cases decide every runtime alike.
 *
 * **Versions.** A schema's version is part of its `$id`
 * (`…/schemas/<id>/<version>/<id>.schema.json`), so an older or newer version
 * of a schema is simply another `$id`: it is resolved like any other, and
 * found when an override folder or the bundled copies hold it.
 *
 * **Bundled copies.** The Dart and TypeScript runtimes ship copies of the
 * schemas the model names (the dependency changes, the todo record). This
 * runtime ships none: SpecSchemaResolver takes them as a map (`$id` → JSON
 * text), empty by default.
 *
 * C++ conventions (shared with the rest of the runtime): a schema or instance
 * is a `som::Json` tree; "not found" is a null `std::shared_ptr`.
 */
#ifndef SPEC_JSON_SCHEMA_HPP
#define SPEC_JSON_SCHEMA_HPP

#include <map>
#include <memory>
#include <optional>
#include <set>
#include <string>
#include <vector>

#include "som_json.hpp"

namespace som {

/* A JSON Schema SpecSchemaResolver found. */
struct SpecResolvedSchema {
  /* The decoded schema: a JSON object or a boolean schema. */
  JsonRef schema;
  /* The URI the schema is known by: its `$id` (without a fragment), else the
   * `file:` URI of the file it was read from. A `$ref` in it resolves against
   * this URI. */
  std::string uri;
  /* Where it was found: `override` (an override folder), `bundled` (the
   * bundled copies) or `path` (a file named by path). */
  std::string source;
  /* The absolute file it was read from; "" for a bundled copy. */
  std::string file;
};

using SpecResolvedSchemaRef = std::shared_ptr<const SpecResolvedSchema>;

/* Finds the JSON Schemas of embedded sections. It never reads from the
 * network.
 *
 * A `schema` value is resolved as follows:
 *
 * 1. **A `$id`** (a value with a URI scheme of two or more letters,
 *    isSchemaId) is looked up, the first match winning:
 *    1. in each of `overrideDirs`, in order, the published layout
 *       `<dir>/<id>/<version>/<id>.schema.json` — the `$id`'s last three path
 *       segments name the file (overrideRelativePath), and the file matches
 *       only when its own `$id` is the one asked for;
 *    2. in the bundled copies, by `$id`.
 *
 *    A `file:` URI is read from its file.
 * 2. **A path** is read relative to `baseDir` (the DocSpecs schema file's
 *    folder; the current folder when "").
 *
 * A `$ref` to another schema resolves through the same lookup. Lookups are
 * cached per resolver (the cache is not synchronised: one resolver per
 * thread). */
class SpecSchemaResolver {
public:
  /* The folders searched for a `$id` before the bundled copies, in order. */
  std::vector<std::string> overrideDirs;
  /* The folder a relative schema path is read from; "" reads it from the
   * current folder. */
  std::string baseDir;
  /* The bundled copies, `$id` → JSON text. Empty by default: this runtime
   * ships none. */
  std::map<std::string, std::string> bundled;

  SpecSchemaResolver() = default;
  SpecSchemaResolver(std::vector<std::string> overrideDirs, std::string baseDir,
                     std::map<std::string, std::string> bundled = {})
      : overrideDirs(std::move(overrideDirs)), baseDir(std::move(baseDir)),
        bundled(std::move(bundled)) {}

  /* Whether a `schema` value is a `$id`: a URI with a scheme of two or more
   * letters (so a Windows drive letter `C:` stays a path). */
  static bool isSchemaId(const std::string& value);

  /* The path below an override folder of the schema `id`: its last three path
   * segments, `<id>/<version>/<id>.schema.json`; std::nullopt when the `$id`
   * does not end that way. */
  static std::optional<std::string> overrideRelativePath(const std::string& id);

  /* `uri` without its fragment. */
  static std::string withoutFragment(const std::string& uri);

  /* Resolves a `schema` value: a `$id` by lookupId, a path by reading the
   * file. Null when it is neither a readable path nor a known `$id`. */
  SpecResolvedSchemaRef resolve(const std::string& schemaValue) const;

  /* The schema whose `$id` is `id` (a fragment is ignored), from the override
   * folders or the bundled copies; null when none holds it. */
  SpecResolvedSchemaRef lookupId(const std::string& id) const;

  /* The schema in the file `path`, known by its `$id` when it has one, else by
   * the file's URI; null when the file is missing or holds no JSON object or
   * boolean. */
  SpecResolvedSchemaRef readFile(const std::string& path,
                                 const std::string& source = "path") const;

private:
  SpecResolvedSchemaRef lookupIdUncached(const std::string& id) const;
  mutable std::map<std::string, SpecResolvedSchemaRef> cache_;
};

/* One schema error: the instance's JSON Pointer (`pointer`, "" the root,
 * `/0/provider`), its JSON path (`path`, `$`, `$[0].provider`) and the
 * message. */
struct SpecJsonSchemaError {
  std::string pointer;
  std::string path;
  std::string message;
};

/* A schema keyword the checker met but does not support. Reported, never
 * silently ignored (`embeddedSchemaUnsupported`). */
struct SpecJsonSchemaUnsupported {
  /* The keyword (`patternProperties`), or `format: <name>`, or `items` for the
   * array form of `items`, or `pattern` for a pattern the regular expression
   * engine cannot read. */
  std::string keyword;
  /* Where it stands: the schema it was reached by (the value named, else its
   * `$id`), `#`, and the JSON Pointer into that schema. */
  std::string location;

  /* The finding's message. */
  std::string message() const {
    return "the schema keyword \"" + keyword + "\" is not supported (at " +
           location + ")";
  }
};

/* The result of SpecJsonSchemaChecker::check. */
struct SpecJsonSchemaResult {
  /* The schema errors, in the checker's order. */
  std::vector<SpecJsonSchemaError> errors;
  /* The unsupported keywords met, in the order met, each once. */
  std::vector<SpecJsonSchemaUnsupported> unsupported;

  /* Whether the value passed (unsupported keywords aside). */
  bool passed() const { return errors.empty(); }
};

/* Checks a JSON value against a JSON Schema, supporting exactly the keywords
 * the bundled schemas use:
 *
 * - applicators and references: `$ref` (within a schema, `#/…` JSON Pointers,
 *   and to another schema by `$id` or path, with a fragment), `allOf`,
 *   `anyOf`, `oneOf`, `if` / `then` / `else`, `properties`,
 *   `additionalProperties` (boolean or schema), `propertyNames`, `items` (a
 *   schema), `contains`;
 * - assertions: `type` (a name or a list; `integer` is a number without a
 *   fraction), `enum`, `const`, `minLength` (Unicode code points), `pattern`
 *   (ECMAScript, searched anywhere in the string), `format` (`date`:
 *   `YYYY-MM-DD`, a real calendar date; `uri`: a scheme, `:`, and no
 *   whitespace), `minimum`, `maximum`, `minItems`, `uniqueItems`,
 *   `minProperties`, `required`;
 * - annotations, ignored by design: `$schema`, `$id`, `title`, `description`,
 *   `$defs`, `default`, `examples`, `$comment`, `contentMediaType`.
 *
 * Every other keyword is reported as unsupported where the check meets it, and
 * so is another `format` and the array form of `items`. A schema whose
 * `$schema` names draft-07 reads a `$ref` as replacing its siblings; every
 * other schema applies them beside it (2020-12).
 *
 * **The order of the errors** is part of the cross-runtime contract (the Dart
 * reference's `SpecJsonSchemaChecker` states it).
 *
 * **Patterns** are read by std::regex (ECMAScript, over UTF-8 bytes); a
 * pattern it refuses is reported as the unsupported keyword `pattern`. */
class SpecJsonSchemaChecker {
public:
  /* Creates a checker that follows `$ref`s through `resolver` (borrowed; must
   * outlive the checker). */
  explicit SpecJsonSchemaChecker(const SpecSchemaResolver& resolver);
  ~SpecJsonSchemaChecker();
  SpecJsonSchemaChecker(const SpecJsonSchemaChecker&) = delete;
  SpecJsonSchemaChecker& operator=(const SpecJsonSchemaChecker&) = delete;

  /* The keywords the checker evaluates. */
  static const std::set<std::string>& supportedKeywords();
  /* The annotation keywords, ignored by design. */
  static const std::set<std::string>& annotationKeywords();
  /* The formats `format` checks. */
  static const std::set<std::string>& supportedFormats();

  /* The first `$ref` reachable from `root` (transitively, through the other
   * schemas it names) that resolves to no schema, as a message naming it;
   * std::nullopt when every one resolves. `name` is the `schema` value `root`
   * was found by. */
  std::optional<std::string> missingReference(const SpecResolvedSchema& root,
                                              const std::string& name);

  /* Checks `instance` against `root` (found by the `schema` value `name`). */
  SpecJsonSchemaResult check(const JsonRef& instance,
                             const SpecResolvedSchema& root,
                             const std::string& name);

private:
  struct Impl;
  std::unique_ptr<Impl> impl_;
};

/* The DocSpecs JSON path of the JSON Pointer `pointer` into `value`: `$`,
 * `$[0].provider`, `$['a key']` — a list index in brackets, a key matching
 * `[A-Za-z_][A-Za-z0-9_-]*` after a dot, any other key quoted with `'` (a `'`
 * in it escaped as `\'`). */
std::string specJsonPath(const std::string& pointer, const JsonRef& value);

/* `key` escaped as a JSON Pointer segment (`~` → `~0`, `/` → `~1`). */
std::string specJsonPointerEscape(const std::string& key);

/* A JSON value encoded as Dart's `jsonEncode` writes it (compact, keys in
 * their order, a double in Dart's `toString` form). */
std::string specJsonEncode(const Json& value);

/* A number as Dart's `toString` writes it: an Int in decimal, a double in the
 * shortest round-tripping form (`1.0`, `0.25`, `1e+21`, `NaN`, `Infinity`). */
std::string specDartNumber(const Json& number);

} // namespace som

#endif // SPEC_JSON_SCHEMA_HPP
