/* yaml — a minimal, dependency-free YAML reader for the constrained
 * `*.tomspecs.yaml` subset the codec emits, an idiomatic-C++ port of the C
 * `yaml` module.
 *
 * It supports exactly what the encoder produces (and what the self-verify
 * round-trip probe needs): block mappings, block sequences (`- item`), literal
 * block scalars (`|`, `|-`, `|2`, `|2-` …), JSON-quoted flow scalars, plain
 * integers, and the empty flow collections `{}` / `[]`.
 *
 * The dynamic value model is `YamlValue`: mappings are **insertion-ordered**
 * maps (a mirror of the Go/Rust YamlMap — the hierarchical codec iterates list
 * items in source order, so anonymous keys like `requirements-2` and
 * `requirements-10` must keep declaration order, not lexical order), sequences
 * are arrays, scalars are strings or integers (Int only for a plain decimal
 * within the signed 64-bit range). JSON-quoted scalars are parsed
 * via the hand-rolled `som_json` parser.
 *
 * Ownership: a parsed value owns its whole subtree via std::shared_ptr; values
 * are passed by `YamlRef` (= shared_ptr<const YamlValue>) so accessors can
 * return borrowed nodes without lifetime juggling.
 */
#ifndef YAML_HPP
#define YAML_HPP

#include <memory>
#include <optional>
#include <stdexcept>
#include <string>
#include <utility>
#include <vector>

namespace som {

enum class YamlType { Map, Seq, Str, Int };

class YamlValue;
using YamlPtr = std::shared_ptr<YamlValue>;
using YamlRef = std::shared_ptr<const YamlValue>;

class YamlValue {
public:
  YamlType type;
  // Map entries kept in insertion order (vector of pairs, mirroring the
  // Go/Rust YamlMap): the hierarchical codec relies on source order.
  std::vector<std::pair<std::string, YamlPtr>> map;
  std::vector<YamlPtr> seq;
  std::string str;
  long long integer = 0;
  // A Str scalar that was written plain (unquoted, not a block scalar) —
  // including a decimal integer outside the signed 64-bit range, which the
  // parser never saturates into an Int — or the empty Map an empty value
  // (`key:`) parses to. The document codec reads every scalar as text and
  // ignores this; the review pass consults it to type plain scalars by the
  // YAML 1.2 core schema (SOM §12.5: `true` a bool, `~` and an empty value
  // null, `2.5` a float), while quoted and block scalars stay strings. Set it
  // on a constructed Str to mean the same.
  bool plain = false;

  explicit YamlValue(YamlType t) : type(t) {}

  /* Sets `key` to `value`, overwriting an existing entry in place (first
   * match) or appending when absent — mirrors the C `map_set`. */
  void mapSet(const std::string& key, YamlPtr value) {
    for (auto& kv : map) {
      if (kv.first == key) {
        kv.second = std::move(value);
        return;
      }
    }
    map.emplace_back(key, std::move(value));
  }
};

/* A text the reader cannot read: the reason and its 1-based line. The reader
 * reads every line of a text or refuses it — a line of a mapping without a
 * key, or a line left after the top-level node (a dedent back past it), is
 * refused, never skipped: skipping it read a shorter document than the file
 * holds, and a save dropped the rest. `what()` is the message,
 * `line <n> cannot be read: <why>: <the line's text>`. */
class YamlSyntaxError : public std::runtime_error {
public:
  YamlSyntaxError(const std::string& message, int line)
      : std::runtime_error(message), line_(line) {}

  /* The 1-based line the reader could not read. */
  int line() const { return line_; }

private:
  int line_;
};

/* Parses `text` into the value model (a map or sequence). Owned result.
 * Throws YamlSyntaxError for a line it cannot read. */
YamlPtr yamlParse(const std::string& text);

/* Parses `text`, returning a map (an empty map when not a mapping). Throws
 * YamlSyntaxError as yamlParse does. */
YamlPtr yamlParseMap(const std::string& text);

/* Returns the value at `key` when `v` is a map, else null. */
YamlRef yamlGet(const YamlRef& v, const std::string& key);

/* Returns the string when `v` is a string scalar, else nullptr. */
const std::string* yamlAsStr(const YamlRef& v);

/* Returns the integer when `v` is an integer scalar. */
std::optional<long long> yamlAsInt(const YamlRef& v);

/* Returns the scalar rendered as a string (string verbatim, integer formatted),
 * or "" for non-scalars. */
std::string yamlScalarString(const YamlRef& v);

} // namespace som

#endif // YAML_HPP
