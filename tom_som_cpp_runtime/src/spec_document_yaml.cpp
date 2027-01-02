/* spec_document_yaml — implementation. See spec_document_yaml.hpp; an
 * idiomatic-C++ port of the C `spec_document_yaml.c` (hierarchical format v2).
 */
#include "spec_document_yaml.hpp"
#include "spec_embedded.hpp"
#include "spec_embedded_internal.hpp"
#include "spec_json_schema.hpp"

#include <algorithm>
#include <cerrno>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <limits>
#include <map>
#include <vector>

#include "som_json.hpp"
#include "som_util.hpp"
#include "spec_paths.hpp"
#include "spec_reflection.hpp"
#include "spec_section_id.hpp"
#include "spec_typed_values.hpp"

namespace som {

/* ---- small helpers ------------------------------------------------------- */

static void setErr(std::string* err, std::string msg) {
  if (err != nullptr) {
    *err = std::move(msg);
  }
}

/* Removes the first occurrence of `s` from `v`; true when it was present. */
static bool removeValue(std::vector<std::string>& v, const std::string& s) {
  for (auto it = v.begin(); it != v.end(); ++it) {
    if (*it == s) {
      v.erase(it);
      return true;
    }
  }
  return false;
}

static bool contains(const std::vector<std::string>& v, const std::string& s) {
  return std::find(v.begin(), v.end(), s) != v.end();
}

/* ---- shared scalar machinery --------------------------------------------- */

static std::string jsJsonString(const std::string& s) {
  return jsonEncodeStr(s);
}

std::string specYamlKey(const std::string& key) { return jsJsonString(key); }

std::string specYamlNodeKey(const SomMetaNode& node) {
  const std::string& name =
      !node.memberName.empty() ? node.memberName : node.className;
  // Section/complex keys carry the full section id: the field-level @SectionId
  // when present, else the target class's own @SectionId (classSectionId, the
  // SOM §12.2 class fallback), mirroring the markdown codec's heading rule.
  // Content/scalar/enum/form/list-item keys keep only their field-level id; the
  // path segment is never affected (see SomMetaNode::segment).
  // Compare kinds by content, never by pointer: the constants are string
  // literals, and two translation units need not share one copy of a literal
  // (an AddressSanitizer build does not, and then every key lost its id).
  const std::string kind = node.kind;
  const std::string& id =
      (node.sectionId.empty() &&
       (kind == kSomMetaKindSection || kind == kSomMetaKindComplex))
          ? node.classSectionId
          : node.sectionId;
  if (id.empty()) {
    return name;
  }
  return id + " " + name;
}

/* plainKeyPattern: ^[A-Za-z0-9_][A-Za-z0-9_. -]*[A-Za-z0-9_.\-]$|^[A-Za-z0-9_]$
 */
static bool keyFirst(char c) {
  return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') ||
         (c >= '0' && c <= '9') || c == '_';
}
static bool keyLast(char c) { return keyFirst(c) || c == '.' || c == '-'; }
static bool keyMid(char c) { return keyLast(c) || c == ' '; }

std::string specYamlPlainKey(const std::string& key) {
  std::size_t n = key.size();
  bool plain = n > 0 && keyFirst(key[0]);
  if (plain && n > 1) {
    plain = keyLast(key[n - 1]);
    for (std::size_t i = 1; plain && i + 1 < n; i++) {
      plain = keyMid(key[i]);
    }
  }
  return plain ? key : jsJsonString(key);
}

std::string specYamlDedupEmptyLines(const std::string& value) {
  std::string b;
  std::size_t i = 0;
  while (i < value.size()) {
    if (value[i] == '\n') {
      std::size_t run = 0;
      while (i + run < value.size() && value[i + run] == '\n') {
        run++;
      }
      std::size_t emit = run >= 3 ? 2 : run;
      b.append(emit, '\n');
      i += run;
    } else {
      b.push_back(value[i]);
      i++;
    }
  }
  return b;
}

static std::size_t trailingNewlines(const std::string& value) {
  std::size_t n = value.size();
  std::size_t count = 0;
  while (count < n && value[n - 1 - count] == '\n') {
    count++;
  }
  return count;
}

/* Builds a `|2<chomp>` literal block with body at relative indent 2, or
 * std::nullopt when chomping can't reproduce two-or-more trailing newlines. */
static std::optional<std::string> literalBlock(const std::string& value) {
  std::size_t trailing = trailingNewlines(value);
  std::string chomp;
  std::size_t coreLen;
  std::size_t vlen = value.size();
  if (trailing == 0) {
    chomp = "-";
    coreLen = vlen;
  } else if (trailing == 1) {
    chomp = "";
    coreLen = vlen - 1;
  } else {
    return std::nullopt;
  }
  std::string b = "|2";
  b += chomp;
  std::size_t start = 0;
  for (std::size_t i = 0;; i++) {
    if (i == coreLen || value[i] == '\n') {
      b.push_back('\n');
      if (i > start) {
        b += "  ";
        b += value.substr(start, i - start);
      }
      if (i == coreLen) {
        break;
      }
      start = i + 1;
    }
  }
  return b;
}

/* Reports whether re-parsing `_v: <block>` yields exactly `value`. */
static bool roundTrips(const std::string& block, const std::string& value) {
  std::string probe = "_v: " + block + "\n";
  YamlPtr parsed;
  try {
    parsed = yamlParse(probe);
  } catch (const YamlSyntaxError&) {
    return false;
  }
  YamlRef v = yamlGet(parsed, "_v");
  const std::string* s = yamlAsStr(v);
  return s != nullptr && *s == value;
}

/* Literal block at relative indent 2 when it round-trips, else JSON quoting. */
static std::string scalarRepr(const std::string& value) {
  auto block = literalBlock(value);
  if (block.has_value() && roundTrips(*block, value)) {
    return *block;
  }
  return jsJsonString(value);
}

/* Whether `value` is a YAML 1.1 boolean word that YAML 1.2 treats as a plain
 * string. */
static bool isYaml11Bool(const std::string& value) {
  static const char* const words[] = {"y",  "Y",   "yes", "Yes", "YES", "n",
                                      "N",  "no",  "No",  "NO",  "on",  "On",
                                      "ON", "off", "Off", "OFF"};
  for (const char* w : words) {
    if (value == w) {
      return true;
    }
  }
  return false;
}

/* Whether `value` is a YAML 1.1 sexagesimal literal — an int
 * (^[-+]?[1-9][0-9_]*(:[0-5]?[0-9])+$) when isFloat is false, or a float
 * (^[-+]?[0-9][0-9_]*(:[0-5]?[0-9])+\.[0-9_]*$) when true. A dependency-free
 * stand-in for the other ports' regexes. */
static bool isYaml11Sexagesimal(const std::string& value, bool isFloat) {
  auto isDigit = [](char c) { return c >= '0' && c <= '9'; };
  std::size_t n = value.size();
  std::size_t i = 0;
  if (n == 0) {
    return false;
  }
  if (value[i] == '+' || value[i] == '-') {
    i++;
  }
  if (i >= n) {
    return false;
  }
  if (isFloat) {
    if (!isDigit(value[i])) {
      return false;
    }
  } else if (!(value[i] >= '1' && value[i] <= '9')) {
    return false;
  }
  i++;
  while (i < n && (isDigit(value[i]) || value[i] == '_')) {
    i++;
  }
  std::size_t groups = 0;
  while (i < n && value[i] == ':') {
    i++;
    if (i >= n || !isDigit(value[i])) {
      return false;
    }
    if (value[i] >= '0' && value[i] <= '5' && i + 1 < n &&
        isDigit(value[i + 1])) {
      i += 2;
    } else {
      i++;
    }
    groups++;
  }
  if (groups == 0) {
    return false;
  }
  if (isFloat) {
    if (i >= n || value[i] != '.') {
      return false;
    }
    i++;
    while (i < n && (isDigit(value[i]) || value[i] == '_')) {
      i++;
    }
  }
  return i == n;
}

/* Whether `value`'s text is a YAML 1.1 special that a 1.1 parser would resolve
 * to a non-string, so it must never be emitted as a plain scalar (one arm of
 * isPlainYamlScalar, SOM §12.5). */
static bool isYaml11Special(const std::string& value) {
  return isYaml11Bool(value) || isYaml11Sexagesimal(value, false) ||
         isYaml11Sexagesimal(value, true);
}

/* ---- the plain-scalar rule (SOM §12.5) ----------------------------------- */

/* Decodes the UTF-8 code point at `s[*i]` and advances `*i` past it; a
 * malformed sequence yields its first byte and advances by one. */
static unsigned long utf8Next(const std::string& s, std::size_t* i) {
  const std::size_t n = s.size();
  const unsigned char c = static_cast<unsigned char>(s[*i]);
  std::size_t len;
  unsigned long cp;
  if (c < 0x80) {
    (*i)++;
    return c;
  } else if ((c & 0xE0) == 0xC0) {
    len = 2;
    cp = c & 0x1F;
  } else if ((c & 0xF0) == 0xE0) {
    len = 3;
    cp = c & 0x0F;
  } else if ((c & 0xF8) == 0xF0) {
    len = 4;
    cp = c & 0x07;
  } else {
    (*i)++;
    return c;
  }
  if (*i + len > n) {
    (*i)++;
    return c;
  }
  for (std::size_t k = 1; k < len; k++) {
    const unsigned char cc = static_cast<unsigned char>(s[*i + k]);
    if ((cc & 0xC0) != 0x80) {
      (*i)++;
      return c;
    }
    cp = (cp << 6) | (cc & 0x3F);
  }
  *i += len;
  return cp;
}

static bool ruleDigit(char c) { return c >= '0' && c <= '9'; }
static bool ruleOctal(char c) { return c >= '0' && c <= '7'; }
static bool ruleHex(char c) {
  return ruleDigit(c) || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F');
}

/* Whether `s[from..)` is non-empty and every byte satisfies `pred`. */
static bool ruleRun(const std::string& s, std::size_t from,
                    bool (*pred)(char)) {
  if (from >= s.size()) {
    return false;
  }
  for (std::size_t i = from; i < s.size(); i++) {
    if (!pred(s[i])) {
      return false;
    }
  }
  return true;
}

/* Whether `s` equals one of `words`. */
template <std::size_t N>
static bool ruleOneOf(const std::string& s, const char* const (&words)[N]) {
  for (const char* w : words) {
    if (s == w) {
      return true;
    }
  }
  return false;
}

/* ^(~|null|Null|NULL)$ and ^(true|True|TRUE|false|False|FALSE)$ */
static bool ruleCoreNullOrBool(const std::string& v) {
  static const char* const words[] = {"~",     "null", "Null", "NULL",
                                      "true",  "True", "TRUE", "false",
                                      "False", "FALSE"};
  return ruleOneOf(v, words);
}

/* ^([-+]?[0-9]+|0o[0-7]+|0x[0-9a-fA-F]+)$ */
static bool ruleCoreInt(const std::string& v) {
  const std::size_t n = v.size();
  if (n >= 2 && v[0] == '0' && v[1] == 'o' && ruleRun(v, 2, ruleOctal)) {
    return true;
  }
  if (n >= 2 && v[0] == '0' && v[1] == 'x' && ruleRun(v, 2, ruleHex)) {
    return true;
  }
  const std::size_t i = (n > 0 && (v[0] == '-' || v[0] == '+')) ? 1 : 0;
  return ruleRun(v, i, ruleDigit);
}

/* ^([-+]?(\.[0-9]+|[0-9]+(\.[0-9]*)?)([eE][-+]?[0-9]+)?|[-+]?\.(inf|Inf|INF)
 *  |\.(nan|NaN|NAN))$ */
static bool ruleCoreFloat(const std::string& v) {
  static const char* const nans[] = {".nan", ".NaN", ".NAN"};
  static const char* const infs[] = {".inf", ".Inf", ".INF"};
  const std::size_t n = v.size();
  if (ruleOneOf(v, nans)) {
    return true;
  }
  std::size_t i = (n > 0 && (v[0] == '-' || v[0] == '+')) ? 1 : 0;
  if (ruleOneOf(v.substr(i), infs)) {
    return true;
  }
  if (i < n && v[i] == '.') {
    i++;
    if (i >= n || !ruleDigit(v[i])) {
      return false;
    }
    while (i < n && ruleDigit(v[i])) {
      i++;
    }
  } else {
    if (i >= n || !ruleDigit(v[i])) {
      return false;
    }
    while (i < n && ruleDigit(v[i])) {
      i++;
    }
    if (i < n && v[i] == '.') {
      i++;
      while (i < n && ruleDigit(v[i])) {
        i++;
      }
    }
  }
  if (i < n && (v[i] == 'e' || v[i] == 'E')) {
    i++;
    if (i < n && (v[i] == '-' || v[i] == '+')) {
      i++;
    }
    if (i >= n || !ruleDigit(v[i])) {
      return false;
    }
    while (i < n && ruleDigit(v[i])) {
      i++;
    }
  }
  return i == n;
}

/* Whether a value the YAML 1.2 core schema types (null, bool, number) is in a
 * form every runtime prints back identically (see isPlainYamlScalar): `true`,
 * `false`, ^-?(0|[1-9][0-9]{0,14})$ (not `-0`), or
 * ^-?(0|[1-9][0-9]*)\.([0-9]+)$ within the digit bounds (not `-0.0`). */
static bool ruleCanonicalCoreScalar(const std::string& v) {
  if (v == "true" || v == "false") {
    return true;
  }
  if (v == "-0" || v == "-0.0") {
    return false;
  }
  const std::size_t n = v.size();
  const std::size_t i = (n > 0 && v[0] == '-') ? 1 : 0;
  // canonical int
  if (ruleRun(v, i, ruleDigit) && n - i <= 15 && (n - i == 1 || v[i] != '0')) {
    return true;
  }
  // canonical float: whole part, '.', fraction
  std::size_t w = i;
  while (w < n && ruleDigit(v[w])) {
    w++;
  }
  const std::size_t wholeLen = w - i;
  if (wholeLen == 0 || (wholeLen > 1 && v[i] == '0')) {
    return false;
  }
  if (w >= n || v[w] != '.' || !ruleRun(v, w + 1, ruleDigit)) {
    return false;
  }
  const std::string fraction = v.substr(w + 1);
  if (fraction.size() > 1 && fraction.back() == '0') {
    return false;
  }
  const bool fractionZero = fraction == "0";
  if (wholeLen == 1 && v[i] == '0') {
    if (fractionZero) {
      return true;
    }
    std::size_t leadingZeros = 0;
    while (leadingZeros < fraction.size() && fraction[leadingZeros] == '0') {
      leadingZeros++;
    }
    return leadingZeros <= 5 && fraction.size() - leadingZeros <= 15;
  }
  const std::size_t digits = wholeLen + (fractionZero ? 0 : fraction.size());
  return digits <= 15;
}

bool isPlainYamlScalar(const std::string& value) {
  if (value.empty()) {
    return false;
  }
  for (std::size_t i = 0; i < value.size();) {
    const unsigned long c = utf8Next(value, &i);
    if (c < 0x20 || (c >= 0x7f && c <= 0x9f) || c == 0xfeff || c == 0x2028 ||
        c == 0x2029) {
      return false;
    }
  }
  const char first = value.front();
  const char last = value.back();
  if (first == ' ' || last == ' ') {
    return false;
  }
  if (value.compare(0, 3, "---") == 0 || value.compare(0, 3, "...") == 0) {
    return false;
  }
  if (first == '-') {
    if (value.size() == 1 || value[1] == ' ') {
      return false;
    }
  } else if (std::string("?:,[]{}#&*!|>'\"%@`").find(first) !=
             std::string::npos) {
    return false;
  }
  if (value.find(": ") != std::string::npos ||
      value.find(" #") != std::string::npos || last == ':') {
    return false;
  }
  if (isYaml11Special(value)) {
    return false;
  }
  if (ruleCoreNullOrBool(value) || ruleCoreInt(value) || ruleCoreFloat(value)) {
    return ruleCanonicalCoreScalar(value);
  }
  return true;
}

/* `<pad><renderedKey>: <first line>` then the remaining repr lines re-indented
 * past keyIndent (empty lines stay empty). */
static void writeRendered(std::string& out, std::size_t keyIndent,
                          const std::string& renderedKey,
                          const std::string& repr) {
  out.append(keyIndent, ' ');
  out += renderedKey;
  out += ": ";
  std::size_t start = 0;
  bool first = true;
  std::size_t rlen = repr.size();
  for (std::size_t i = 0;; i++) {
    if (i == rlen || repr[i] == '\n') {
      std::size_t llen = i - start;
      if (first) {
        out += repr.substr(start, llen);
        out.push_back('\n');
        first = false;
      } else if (llen == 0) {
        out.push_back('\n');
      } else {
        out.append(keyIndent, ' ');
        out += repr.substr(start, llen);
        out.push_back('\n');
      }
      if (i == rlen) {
        break;
      }
      start = i + 1;
    }
  }
}

void specYamlWriteScalar(std::string& out, std::size_t keyIndent,
                         const std::string& key, const std::string& value) {
  writeRendered(out, keyIndent, jsJsonString(key), scalarRepr(value));
}

/* The file header comment + `version:` line, and the optional `modelVersion:`
 * stamp when non-empty. */
void specYamlWriteHeader(std::string& out, const std::string& modelVersion) {
  out += "# TomSpecs document (*.tomspecs.yaml). Hierarchical format v2.\n";
  out += "version: ";
  out += formatI64(kSpecYamlFormatVersion);
  out.push_back('\n');
  if (!modelVersion.empty()) {
    out += "modelVersion: ";
    out += jsJsonString(modelVersion);
    out.push_back('\n');
  }
}

/* ---- encode -------------------------------------------------------------- */

static bool isNumericOrBool(const std::string& typeName) {
  return typeName == "int" || typeName == "double" || typeName == "num" ||
         typeName == "bool";
}

namespace {

/* One encode run: it walks the metadata tree, consuming values from snapshots
 * of the document's stores so anything left unconsumed at the end is a
 * structured error (nothing is silently dropped). */
class YamlEncoder {
public:
  const SpecDocument* doc = nullptr;
  std::map<std::string, std::string> content;   // consumed as the walk places
  std::vector<std::string> formPaths;           // remaining unconsumed
  std::vector<std::string> listPaths;           // remaining unconsumed
  std::map<std::string, std::string> headlines; // consumed as the walk places
  std::map<std::string, std::string> codeSpecs; // consumed as the walk places
  std::map<std::string, std::string> units;     // consumed as the walk places
  // consumed as the walk places
  std::map<std::string, std::vector<std::string>> changes;
  const SpecSchemaResolver* schemasGiven = nullptr;
  std::unique_ptr<SpecSchemaResolver> schemasMade;

  const SpecSchemaResolver& schemas() {
    if (schemasGiven != nullptr)
      return *schemasGiven;
    if (!schemasMade)
      schemasMade = std::make_unique<SpecSchemaResolver>();
    return *schemasMade;
  }

  void init(const SpecDocument* d) {
    doc = d;
    for (const std::string& path : d->changesPaths()) {
      changes[path] = d->changes(path).value_or(std::vector<std::string>());
    }
    for (const std::string& path : d->contentPaths()) {
      const std::string* v = d->contentOpt(path);
      content[path] = v != nullptr ? *v : "";
    }
    formPaths = d->formPaths();
    listPaths = d->listPaths();
    for (const std::string& path : d->headlinePaths()) {
      headlines[path] = d->headline(path);
    }
    for (const std::string& path : d->codeSpecPaths()) {
      codeSpecs[path] = d->codeSpec(path);
    }
    for (const std::string& path : d->unitsPaths()) {
      units[path] = d->units(path);
    }
  }

  /* Consumes the content snapshot entry at `path`; true when present. */
  bool takeContent(const std::string& path, std::string* out) {
    auto it = content.find(path);
    if (it == content.end()) {
      return false;
    }
    *out = it->second;
    content.erase(it);
    return true;
  }

  /* Consumes the headline snapshot entry at `path`; true when present. */
  bool takeHeadline(const std::string& path, std::string* out) {
    auto it = headlines.find(path);
    if (it == headlines.end()) {
      return false;
    }
    *out = it->second;
    headlines.erase(it);
    return true;
  }

  /* Consumes the codeSpec snapshot entry at `path`; true when present. */
  bool takeCodeSpec(const std::string& path, std::string* out) {
    auto it = codeSpecs.find(path);
    if (it == codeSpecs.end()) {
      return false;
    }
    *out = it->second;
    codeSpecs.erase(it);
    return true;
  }

  /* Consumes the units snapshot entry at `path`; true when present. */
  bool takeUnits(const std::string& path, std::string* out) {
    auto it = units.find(path);
    if (it == units.end()) {
      return false;
    }
    *out = it->second;
    units.erase(it);
    return true;
  }

  /* Consumes the heading change ids at `path`; true when present. */
  bool takeChanges(const std::string& path, std::vector<std::string>* out) {
    auto it = changes.find(path);
    if (it == changes.end()) {
      return false;
    }
    *out = it->second;
    changes.erase(it);
    return true;
  }

  /* The heading change ids as the literal `changes` key: a block YAML list,
   * one item per line, each a plain scalar when it self-verifies, else
   * JSON-quoted (SOM §12.3 rule 6). */
  void writeChanges(std::string& b, std::size_t indent,
                    const std::vector<std::string>& items) {
    b.append(indent, ' ');
    b += "changes:\n";
    for (const std::string& item : items) {
      b.append(indent + 2, ' ');
      b += "- ";
      b += isPlainYamlScalar(item) ? item : jsonEncodeStr(item);
      b.push_back('\n');
    }
  }

  /* Writes the embedded value `text` under `key` as YAML structure (SOM §12.3
   * rule 8); false (with `*err`) when it does not parse. */
  bool writeEmbedded(std::string& b, std::size_t indent, const std::string& key,
                     const std::string& text,
                     const SpecEmbeddedContent& content,
                     const std::string& path, std::string* err) {
    bool rendition = isEmbeddedRenditionText(text);
    SpecEmbeddedParse parsed;
    if (!rendition)
      parsed = parseEmbeddedYaml(text);
    if (rendition || !parsed.ok()) {
      setErr(err, "the embedded value at `" + path +
                      "` does not parse as YAML" +
                      (rendition ? std::string(" (it is a section body, not "
                                               "one fenced yaml block)")
                                 : ": " + parsed.errors.front().first) +
                      "; it cannot be written as YAML structure");
      return false;
    }
    JsonRef value = parsed.value;
    std::vector<std::string> lines =
        embeddedYamlLines(value, embeddedSchemaView(content, schemas()));
    std::string rendered = specYamlPlainKey(key);
    bool nonEmpty =
        value != nullptr &&
        ((value->type == JsonType::Array && !value->array.empty()) ||
         (value->type == JsonType::Object && !value->object.empty()));
    std::string padding(indent, ' ');
    if (nonEmpty) {
      b += padding + rendered + ":\n";
      for (const std::string& line : lines)
        b += (line.empty() ? std::string() : padding + "  " + line) + "\n";
    } else {
      b += padding + rendered + ": " + lines.front() + "\n";
      for (std::size_t i = 1; i < lines.size(); i++)
        b += (lines[i].empty() ? std::string() : padding + "  " + lines[i]) +
             "\n";
    }
    return true;
  }

  /* Emits an embedded member (SOM §12.3 rule 8): its value as YAML structure
   * under `key`, or — with a stored headline, codeSpec, units and/or change
   * ids — under the literal `content` key of the extended mapping. */
  bool writeEmbeddedNode(std::string& b, std::size_t indent,
                         const std::string& key, bool hasHeadline,
                         const std::string& headline, bool hasCodeSpec,
                         const std::string& codeSpec, bool hasUnits,
                         const std::string& unitIds, bool hasChanges,
                         const std::vector<std::string>& changeIds,
                         const std::string& value, bool hasValue,
                         const SpecEmbeddedContent& content,
                         const std::string& path, std::string* err) {
    if (!hasHeadline && !hasCodeSpec && !hasUnits && !hasChanges) {
      return !hasValue ||
             writeEmbedded(b, indent, key, value, content, path, err);
    }
    b.append(indent, ' ');
    b += specYamlPlainKey(key);
    b += ":\n";
    if (hasHeadline) {
      writeText(b, indent + 2, "headline", headline);
    }
    if (hasCodeSpec) {
      writeText(b, indent + 2, "codeSpec", codeSpec);
    }
    if (hasUnits) {
      writeText(b, indent + 2, "units", unitIds);
    }
    if (hasChanges) {
      writeChanges(b, indent + 2, changeIds);
    }
    return !hasValue ||
           writeEmbedded(b, indent + 2, "content", value, content, path, err);
  }

  void writeText(std::string& b, std::size_t indent, const std::string& key,
                 const std::string& value) {
    std::string repr = scalarRepr(value); // text as stored (SOM §12.4)
    writeRendered(b, indent, specYamlPlainKey(key), repr);
  }

  void writeValue(std::string& b, std::size_t indent, const std::string& key,
                  const std::string& value) {
    if (isPlainYamlScalar(value)) {
      b.append(indent, ' ');
      b += specYamlPlainKey(key);
      b += ": ";
      b += value;
      b.push_back('\n');
    } else {
      writeText(b, indent, key, value);
    }
  }

  /* Emits a scalar-valued node (content/scalar/enum leaf or scalar list item)
   * that carries a stored headline, a codeSpec mapping and/or units as a
   * `{headline?: …, codeSpec?: …, units?: …, content?: …}` mapping (YRD3 +
   * codespecs_mapping.md §9.2 + SOM §12.3 rule 6). At least one of
   * headline/codeSpec/units is present at every call site. The
   * content entry is
   * omitted when hasValue is false. */
  void writeScalarWithMeta(std::string& b, std::size_t indent,
                           const std::string& key, bool hasHeadline,
                           const std::string& headline, bool hasCodeSpec,
                           const std::string& codeSpec, bool hasUnits,
                           const std::string& unitIds, bool hasChanges,
                           const std::vector<std::string>& changeIds,
                           const std::string& value, bool hasValue, bool text) {
    b.append(indent, ' ');
    b += specYamlPlainKey(key);
    b += ":\n";
    if (hasHeadline) {
      writeText(b, indent + 2, "headline", headline);
    }
    if (hasCodeSpec) {
      writeText(b, indent + 2, "codeSpec", codeSpec);
    }
    if (hasUnits) {
      writeText(b, indent + 2, "units", unitIds);
    }
    if (hasChanges) {
      writeChanges(b, indent + 2, changeIds);
    }
    if (hasValue) {
      if (text) {
        writeText(b, indent + 2, "content", value);
      } else {
        writeValue(b, indent + 2, "content", value);
      }
    }
  }

  bool writeForm(std::string& b, std::size_t indent, const std::string& key,
                 const SomMetaNode& node, const std::string& path,
                 std::string* err) {
    bool present = removeValue(formPaths, path);
    std::vector<std::string> names = doc->formFieldNames(path);
    std::string headline;
    bool hasHeadline = takeHeadline(path, &headline);
    std::string codeSpec;
    bool hasCodeSpec = takeCodeSpec(path, &codeSpec);
    std::string unitIds;
    bool hasUnits = takeUnits(path, &unitIds);
    std::vector<std::string> formChanges;
    bool hasChanges = takeChanges(path, &formChanges);
    /* The form's preamble — the free text before its first field (SOM §11.4
     * rule 7, the DocSpecs `${text[]}` region) — rides in the same mapping
     * under the literal `content` key, exactly as a section's body does. */
    std::string content;
    bool hasContent = takeContent(path, &content);
    if ((!present || names.empty()) && !hasHeadline && !hasCodeSpec &&
        !hasUnits && !hasChanges && !hasContent) {
      return true;
    }
    for (const std::string& name : names) {
      const SomFormFieldMeta* field =
          node.form.has_value() ? node.form->fieldNamed(name) : nullptr;
      if (field == nullptr) {
        setErr(err, "form `" + path + "` holds a field `" + name +
                        "` unknown to the model");
        return false;
      }
    }
    if (hasHeadline && node.form.has_value() &&
        node.form->fieldNamed("headline") != nullptr) {
      setErr(err, "cannot emit the stored headline at `" + path +
                      "`: the form declares a field literally named "
                      "`headline`");
      return false;
    }
    if (hasCodeSpec && node.form.has_value() &&
        node.form->fieldNamed("codeSpec") != nullptr) {
      setErr(err, "cannot emit the stored codeSpec at `" + path +
                      "`: the form declares a field literally named "
                      "`codeSpec`");
      return false;
    }
    if (hasUnits && node.form.has_value() &&
        node.form->fieldNamed("units") != nullptr) {
      setErr(err, "cannot emit the stored units at `" + path +
                      "`: the form declares a field literally named "
                      "`units`");
      return false;
    }
    if (hasChanges && node.form.has_value() &&
        node.form->fieldNamed("changes") != nullptr) {
      setErr(err, "cannot emit the stored changes at `" + path +
                      "`: the form declares a field literally named "
                      "`changes`");
      return false;
    }
    if (hasContent && node.form.has_value() &&
        node.form->fieldNamed("content") != nullptr) {
      setErr(err, "cannot emit the preamble content at `" + path +
                      "`: the form declares a field literally named "
                      "`content`");
      return false;
    }
    b.append(indent, ' ');
    b += specYamlPlainKey(key);
    b += ":\n";
    if (hasHeadline) {
      writeText(b, indent + 2, "headline", headline);
    }
    if (hasCodeSpec) {
      writeText(b, indent + 2, "codeSpec", codeSpec);
    }
    if (hasUnits) {
      writeText(b, indent + 2, "units", unitIds);
    }
    if (hasChanges) {
      writeChanges(b, indent + 2, formChanges);
    }
    if (hasContent) {
      writeText(b, indent + 2, "content", content);
    }
    if (node.form.has_value()) {
      for (const SomFormFieldMeta& f : node.form->fields) {
        const std::string* v = doc->formFieldOpt(path, f.name);
        if (v == nullptr) {
          continue;
        }
        if (isNumericOrBool(f.typeName)) {
          writeValue(b, indent + 2, f.name, *v);
        } else {
          writeText(b, indent + 2, f.name, *v);
        }
      }
    }
    return true;
  }

  bool writeList(std::string& b, std::size_t indent, const std::string& key,
                 const SomMetaNode& node, const std::string& path,
                 std::string* err) {
    removeValue(listPaths, path);
    std::string headline;
    bool hasHeadline = takeHeadline(path, &headline);
    std::string codeSpec;
    bool hasCodeSpec = takeCodeSpec(path, &codeSpec);
    std::string unitIds;
    bool hasUnits = takeUnits(path, &unitIds);
    std::vector<std::string> listChanges;
    bool hasChanges = takeChanges(path, &listChanges);
    const std::vector<std::string>* items = doc->listItemsPtr(path);
    if ((items == nullptr || items->empty()) && !hasHeadline && !hasCodeSpec &&
        !hasUnits && !hasChanges) {
      return true;
    }
    b.append(indent, ' ');
    b += specYamlPlainKey(key);
    b += ":\n";
    if (hasHeadline) {
      writeText(b, indent + 2, "headline", headline);
    }
    if (hasCodeSpec) {
      writeText(b, indent + 2, "codeSpec", codeSpec);
    }
    if (hasUnits) {
      writeText(b, indent + 2, "units", unitIds);
    }
    if (hasChanges) {
      writeChanges(b, indent + 2, listChanges);
    }
    std::vector<std::string> used;
    used.push_back("headline");
    used.push_back("codeSpec");
    used.push_back("units");
    used.push_back("changes");
    long long pos = 0;
    static const std::vector<std::string> kNoItems;
    for (const std::string& itemPath : (items != nullptr ? *items : kNoItems)) {
      pos++;
      const std::string* storedId = doc->itemSectionIdOpt(itemPath);
      std::string itemKey;
      if (storedId != nullptr) {
        itemKey = *storedId;
        if (contains(used, itemKey)) {
          setErr(err,
                 "duplicate list item key `" + itemKey + "` at `" + path + "`");
          return false;
        }
        used.push_back(itemKey);
      } else {
        long long bump = pos;
        itemKey = node.memberName + "-" + formatI64(bump);
        while (contains(used, itemKey)) {
          bump++;
          itemKey = node.memberName + "-" + formatI64(bump);
        }
        used.push_back(itemKey);
      }
      if (!node.elementNode) {
        // Scalar list: the item is a direct value — unless it carries a stored
        // headline, codeSpec and/or units, in which case it becomes a
        // `{headline?: …, codeSpec?: …, units?: …, content: …}` mapping (YRD3 +
        // codespecs_mapping.md §9.2 + SOM §12.3 rule 6).
        std::string v;
        bool hasV = takeContent(itemPath, &v);
        if (!hasV) {
          v = "";
        }
        std::string ih;
        bool hasIh = takeHeadline(itemPath, &ih);
        std::string ics;
        bool hasIcs = takeCodeSpec(itemPath, &ics);
        std::string iu;
        bool hasIu = takeUnits(itemPath, &iu);
        std::vector<std::string> ich;
        bool hasIch = takeChanges(itemPath, &ich);
        if (hasIh || hasIcs || hasIu || hasIch) {
          writeScalarWithMeta(b, indent + 2, itemKey, hasIh, ih, hasIcs, ics,
                              hasIu, iu, hasIch, ich, v, hasV, false);
        } else {
          writeValue(b, indent + 2, itemKey, v);
        }
      } else {
        std::string sub;
        if (!mappingBody(*node.elementNode, itemPath, indent + 4, sub, err)) {
          return false;
        }
        std::string ik = specYamlPlainKey(itemKey);
        if (sub.empty()) {
          b.append(indent + 2, ' ');
          b += ik;
          b += ": {}\n";
        } else {
          b.append(indent + 2, ' ');
          b += ik;
          b += ":\n";
          b += sub;
        }
      }
    }
    return true;
  }

  /* Renders the mapping body of `node` at `path`, one line per populated entry
   * at `indent`. Empty when nothing under the node is populated. */
  bool mappingBody(const SomMetaNode& node, const std::string& path,
                   std::size_t indent, std::string& out, std::string* err) {
    std::string b;

    // The node's own stored headline — the literal `headline` key (YRD3).
    std::string ownHeadline;
    if (takeHeadline(path, &ownHeadline)) {
      for (const auto& child : node.children) {
        if (specYamlNodeKey(*child) == "headline") {
          setErr(err, "cannot emit the stored headline at `" + path +
                          "`: a child of " + node.debugName() +
                          " also serializes as key `headline`");
          return false;
        }
      }
      writeText(b, indent, "headline", ownHeadline);
    }

    // The node's own codeSpec mapping — the literal `codeSpec` key
    // (codespecs_mapping.md §9.2).
    std::string ownCodeSpec;
    if (takeCodeSpec(path, &ownCodeSpec)) {
      for (const auto& child : node.children) {
        if (specYamlNodeKey(*child) == "codeSpec") {
          setErr(err, "cannot emit the stored codeSpec at `" + path +
                          "`: a child of " + node.debugName() +
                          " also serializes as key `codeSpec`");
          return false;
        }
      }
      writeText(b, indent, "codeSpec", ownCodeSpec);
    }

    // The node's own generation units — the literal `units` key, right after
    // `codeSpec` (SOM §12.3 rule 6).
    std::string ownUnits;
    if (takeUnits(path, &ownUnits)) {
      for (const auto& child : node.children) {
        if (specYamlNodeKey(*child) == "units") {
          setErr(err, "cannot emit the stored units at `" + path +
                          "`: a child of " + node.debugName() +
                          " also serializes as key `units`");
          return false;
        }
      }
      writeText(b, indent, "units", ownUnits);
    }

    // The node's own heading change ids — the literal `changes` key, a YAML
    // list right after `units` (SOM §12.3 rule 6).
    std::vector<std::string> ownChanges;
    if (takeChanges(path, &ownChanges)) {
      for (const auto& child : node.children) {
        if (specYamlNodeKey(*child) == "changes") {
          setErr(err, "cannot emit the stored changes at `" + path +
                          "`: a child of " + node.debugName() +
                          " also serializes as key `changes`");
          return false;
        }
      }
      writeChanges(b, indent, ownChanges);
    }

    // The node's own body text — the literal `content` key (SOM §12.2).
    std::string own;
    if (takeContent(path, &own)) {
      for (const auto& child : node.children) {
        if (specYamlNodeKey(*child) == "content") {
          setErr(err, "cannot emit body text at `" + path + "`: a child of " +
                          node.debugName() +
                          " also serializes as key `content`");
          return false;
        }
      }
      writeText(b, indent, "content", own);
    }

    for (const auto& childPtr : node.children) {
      const SomMetaNode& child = *childPtr;
      std::string childPath = specPathJoin(path, child.segment());
      std::string key = specYamlNodeKey(child);
      std::string kind = child.kind;
      bool ok = true;
      if (kind == kSomMetaKindContent) {
        std::string v;
        bool hasV = takeContent(childPath, &v);
        std::string h;
        bool hasH = takeHeadline(childPath, &h);
        std::string cs;
        bool hasCs = takeCodeSpec(childPath, &cs);
        std::string u;
        bool hasU = takeUnits(childPath, &u);
        std::vector<std::string> ch;
        bool hasCh = takeChanges(childPath, &ch);
        std::optional<SpecEmbeddedContent> embedded =
            SpecEmbeddedContent::ofMeta(child.contentType);
        if (embedded) {
          ok = writeEmbeddedNode(b, indent, key, hasH, h, hasCs, cs, hasU, u,
                                 hasCh, ch, v, hasV, *embedded, childPath, err);
        } else if (hasH || hasCs || hasU || hasCh) {
          writeScalarWithMeta(b, indent, key, hasH, h, hasCs, cs, hasU, u,
                              hasCh, ch, v, hasV, true);
        } else if (hasV) {
          writeText(b, indent, key, v);
        }
      } else if (kind == kSomMetaKindScalar || kind == kSomMetaKindEnumValue) {
        std::string v;
        bool hasV = takeContent(childPath, &v);
        std::string h;
        bool hasH = takeHeadline(childPath, &h);
        std::string cs;
        bool hasCs = takeCodeSpec(childPath, &cs);
        std::string u;
        bool hasU = takeUnits(childPath, &u);
        std::vector<std::string> ch;
        bool hasCh = takeChanges(childPath, &ch);
        if (hasH || hasCs || hasU || hasCh) {
          writeScalarWithMeta(b, indent, key, hasH, h, hasCs, cs, hasU, u,
                              hasCh, ch, v, hasV, false);
        } else if (hasV) {
          writeValue(b, indent, key, v);
        }
      } else if (kind == kSomMetaKindForm) {
        ok = writeForm(b, indent, key, child, childPath, err);
      } else if (kind == kSomMetaKindSection || kind == kSomMetaKindComplex) {
        std::string sub;
        ok = mappingBody(child, childPath, indent + 2, sub, err);
        if (ok && !sub.empty()) {
          b.append(indent, ' ');
          b += specYamlPlainKey(key);
          b += ":\n";
          b += sub;
        }
      } else if (kind == kSomMetaKindList) {
        ok = writeList(b, indent, key, child, childPath, err);
      }
      if (!ok) {
        return false;
      }
    }
    out = std::move(b);
    return true;
  }

  bool assertNothingLeft(std::string* err) {
    std::vector<std::string> leftovers;
    for (const auto& kv : content) {
      leftovers.push_back("content at `" + kv.first + "`");
    }
    for (const std::string& p : formPaths) {
      leftovers.push_back("form values at `" + p + "`");
    }
    for (const std::string& p : listPaths) {
      leftovers.push_back("list items at `" + p + "`");
    }
    for (const auto& kv : headlines) {
      leftovers.push_back("headline at `" + kv.first + "`");
    }
    for (const auto& kv : codeSpecs) {
      leftovers.push_back("codeSpec at `" + kv.first + "`");
    }
    for (const auto& kv : units) {
      leftovers.push_back("units at `" + kv.first + "`");
    }
    for (const auto& kv : changes) {
      leftovers.push_back("changes at `" + kv.first + "`");
    }
    if (leftovers.empty()) {
      return true;
    }
    std::sort(leftovers.begin(), leftovers.end());
    std::string joined;
    for (std::size_t i = 0; i < leftovers.size(); i++) {
      if (i > 0) {
        joined += "; ";
      }
      joined += leftovers[i];
    }
    setErr(err,
           "document holds values the metadata tree cannot place: " + joined);
    return false;
  }
};

} // namespace

std::optional<std::string> encodeYaml(const SpecDocument& document,
                                      const SomMetaTree& tree,
                                      const std::string& modelVersion,
                                      std::string* err, const YamlValue* review,
                                      const SpecSchemaResolver* schemas) {
  std::string out;
  specYamlWriteHeader(out, modelVersion);
  YamlEncoder e;
  e.schemasGiven = schemas;
  e.init(&document);
  std::string body;
  if (!e.mappingBody(*tree.root(), tree.root()->segment(), 4, body, err)) {
    return std::nullopt;
  }
  if (!e.assertNothingLeft(err)) {
    return std::nullopt;
  }
  // The root key is the only record of which document root the file is, so
  // an empty document keeps it, with an empty body (SOM §12.3 rule 4).
  out += "document:\n";
  out += "  ";
  out += specYamlPlainKey(specYamlNodeKey(*tree.root()));
  if (body.empty()) {
    out += ": {}\n";
  } else {
    out += ":\n";
    out += body;
  }
  if (review != nullptr) {
    specYamlWriteReviewPass(out, *review);
  }
  return out;
}

/* ---- review pass --------------------------------------------------------- */

namespace {

/* `value` as Dart's double.toString prints it: the shortest digit string that
 * parses back to the same double (`%.{p}e` for growing p until strtod agrees),
 * laid out like JavaScript's Number.prototype.toString — fixed notation when
 * value == 0 or 1e-6 <= |value| < 1e21, with `.0` appended when there is no
 * fractional part (`3.0`, `-0.0`, `100000000000000000000.0`), exponent
 * notation otherwise with an explicit sign and no padding (`1e+21`,
 * `1.5e-300`, `1e-7`); `NaN` / `Infinity` / `-Infinity`. */
std::string dartDouble(double value) { return somFormatDouble(value); }

JsonPtr jsonOf(JsonType t) { return std::make_shared<Json>(t); }

JsonPtr jsonStrValue(const std::string& s) {
  JsonPtr j = jsonOf(JsonType::Str);
  j->str = s;
  return j;
}

JsonPtr jsonFloat(double d) {
  JsonPtr j = jsonOf(JsonType::Float);
  j->real = d;
  return j;
}

/* Whether `t[from..]` is one or more characters of `set`. */
bool allOf(const std::string& t, std::size_t from, const char* set) {
  return from < t.size() && t.find_first_not_of(set, from) == std::string::npos;
}

/* Whether `t` matches the YAML 1.2 core-schema float spelling
 * [-+]?(\.[0-9]+|[0-9]+(\.[0-9]*)?)([eE][-+]?[0-9]+)? (a decimal integer
 * matches too; the caller tries the int forms first). */
bool isCoreFloat(const std::string& t) {
  auto digit = [&t](std::size_t i) {
    return i < t.size() && t[i] >= '0' && t[i] <= '9';
  };
  std::size_t i = 0;
  if (i < t.size() && (t[i] == '-' || t[i] == '+')) {
    i++;
  }
  std::size_t intDigits = 0;
  while (digit(i)) {
    i++;
    intDigits++;
  }
  std::size_t fracDigits = 0;
  if (i < t.size() && t[i] == '.') {
    i++;
    while (digit(i)) {
      i++;
      fracDigits++;
    }
  }
  if (intDigits == 0 && fracDigits == 0) {
    return false;
  }
  if (i < t.size() && (t[i] == 'e' || t[i] == 'E')) {
    i++;
    if (i < t.size() && (t[i] == '-' || t[i] == '+')) {
      i++;
    }
    if (!digit(i)) {
      return false;
    }
    while (digit(i)) {
      i++;
    }
  }
  return i == t.size();
}

/* The value the YAML 1.2 core schema (package:yaml's, the Dart reference's
 * reader) gives the plain scalar `t` (SOM §12.5): `~` / `null` / `Null` /
 * `NULL` and an empty value → null; `true|True|TRUE|false|False|FALSE` →
 * bool; `[-+]?[0-9]+`, `0o[0-7]+`, `0x[0-9a-fA-F]+` → int, but a value
 * outside the signed 64-bit range → float (never saturated); the float
 * spelling, `[-+]?.inf` and `.nan` (each in its three case forms) → float;
 * a JSON flow collection (what the writer emits for a list) → its value;
 * anything else the string. Int and Float stay distinct, so `3.0` is written
 * back as `3.0` and `3` as `3`. */
JsonPtr typedPlain(const std::string& t) {
  if (t.empty() || t == "null" || t == "Null" || t == "NULL" || t == "~") {
    return jsonOf(JsonType::Null);
  }
  if (t == "true" || t == "True" || t == "TRUE" || t == "false" ||
      t == "False" || t == "FALSE") {
    JsonPtr j = jsonOf(JsonType::Bool);
    j->boolean = t[0] == 't' || t[0] == 'T';
    return j;
  }
  if (t[0] == '[' || t[0] == '{') {
    std::string err;
    JsonPtr j = jsonParse(t, &err);
    return j != nullptr ? j : jsonStrValue(t);
  }
  int base = 0;
  std::size_t from = 0;
  if (allOf(t, 2, "01234567") && t.compare(0, 2, "0o") == 0) {
    base = 8;
    from = 2;
  } else if (allOf(t, 2, "0123456789abcdefABCDEF") &&
             t.compare(0, 2, "0x") == 0) {
    base = 16;
    from = 2;
  } else if (allOf(t, (t[0] == '-' || t[0] == '+') ? 1 : 0, "0123456789")) {
    base = 10;
  }
  if (base != 0) {
    errno = 0;
    char* end = nullptr;
    long long n = std::strtoll(t.c_str() + from, &end, base);
    if (errno != ERANGE) {
      JsonPtr j = jsonOf(JsonType::Int);
      j->integer = n;
      return j;
    }
    if (base == 10) {
      return jsonFloat(std::strtod(t.c_str(), nullptr));
    }
    double d = 0;
    for (std::size_t i = from; i < t.size(); i++) {
      char c = t[i];
      int digit = c <= '9' ? c - '0' : (c | 0x20) - 'a' + 10;
      d = d * base + digit;
    }
    return jsonFloat(d);
  }
  std::string unsignedT = (t[0] == '-' || t[0] == '+') ? t.substr(1) : t;
  if (unsignedT == ".inf" || unsignedT == ".Inf" || unsignedT == ".INF") {
    double inf = std::numeric_limits<double>::infinity();
    return jsonFloat(t[0] == '-' ? -inf : inf);
  }
  if (t == ".nan" || t == ".NaN" || t == ".NAN") {
    return jsonFloat(std::numeric_limits<double>::quiet_NaN());
  }
  if (isCoreFloat(t)) {
    return jsonFloat(std::strtod(t.c_str(), nullptr));
  }
  return jsonStrValue(t);
}

/* The review value `v` typed as YAML types it. */
JsonPtr reviewJson(const YamlValue& v) {
  switch (v.type) {
  case YamlType::Map: {
    if (v.plain && v.map.empty()) {
      return jsonOf(JsonType::Null); // an empty value (`key:`)
    }
    JsonPtr j = jsonOf(JsonType::Object);
    for (const auto& kv : v.map) {
      j->object.emplace_back(kv.first, kv.second != nullptr
                                           ? reviewJson(*kv.second)
                                           : jsonOf(JsonType::Null));
    }
    return j;
  }
  case YamlType::Seq: {
    JsonPtr j = jsonOf(JsonType::Array);
    for (const auto& item : v.seq) {
      j->array.push_back(item != nullptr ? reviewJson(*item)
                                         : jsonOf(JsonType::Null));
    }
    return j;
  }
  case YamlType::Int: {
    JsonPtr j = jsonOf(JsonType::Int);
    j->integer = v.integer;
    return j;
  }
  case YamlType::Str:
    break;
  }
  return v.plain ? typedPlain(v.str) : jsonStrValue(v.str);
}

/* Compact JSON text of `v`, as Dart's jsonEncode writes it. */
void jsonFlow(std::string& out, const Json& v) {
  switch (v.type) {
  case JsonType::Null:
    out += "null";
    return;
  case JsonType::Bool:
    out += v.boolean ? "true" : "false";
    return;
  case JsonType::Int:
    out += formatI64(v.integer);
    return;
  case JsonType::Float:
    out += dartDouble(v.real);
    return;
  case JsonType::Str:
    out += jsJsonString(v.str);
    return;
  case JsonType::Array:
    out.push_back('[');
    for (std::size_t i = 0; i < v.array.size(); i++) {
      if (i > 0) {
        out.push_back(',');
      }
      jsonFlow(out, *v.array[i]);
    }
    out.push_back(']');
    return;
  case JsonType::Object:
    out.push_back('{');
    for (std::size_t i = 0; i < v.object.size(); i++) {
      if (i > 0) {
        out.push_back(',');
      }
      out += jsJsonString(v.object[i].first);
      out.push_back(':');
      jsonFlow(out, *v.object[i].second);
    }
    out.push_back('}');
    return;
  }
}

/* A review float in the canonical form that reads back as the same value
 * (SOM §12.5): `.nan`, `.inf`, `-.inf` for the non-finite values (`Infinity`
 * would read back as a string), else `dartDouble` — the shortest
 * round-tripping digits in JavaScript's Number toString layout, with `.0`
 * appended to a whole fixed-notation value (`3.0`, `1e+300`, `1e-7`). */
std::string reviewFloat(double d) {
  if (std::isnan(d)) {
    return ".nan";
  }
  if (std::isinf(d)) {
    return d > 0 ? ".inf" : "-.inf";
  }
  return dartDouble(d);
}

bool reviewToken(const std::string& s) {
  if (s.empty()) {
    return false;
  }
  auto first = [](char c) {
    return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || c == '_';
  };
  if (!first(s[0])) {
    return false;
  }
  for (char c : s) {
    if (!first(c) && !(c >= '0' && c <= '9')) {
      return false;
    }
  }
  std::string lower = s;
  for (char& c : lower) {
    if (c >= 'A' && c <= 'Z') {
      c = static_cast<char>(c - 'A' + 'a');
    }
  }
  static const char* const kYamlWords[] = {"true", "false", "null", "yes", "no",
                                           "on",   "off",   "y",    "n"};
  for (const char* w : kYamlWords) {
    if (lower == w) {
      return false;
    }
  }
  return true;
}

/* Object members of `v` sorted by name (byte order). */
std::vector<std::pair<std::string, JsonPtr>> sortedMembers(const Json& v) {
  auto members = v.object;
  std::stable_sort(members.begin(), members.end(),
                   [](const std::pair<std::string, JsonPtr>& a,
                      const std::pair<std::string, JsonPtr>& b) {
                     return a.first < b.first;
                   });
  return members;
}

void writeReviewValue(std::string& out, std::size_t indent,
                      const std::string& renderedKey, const Json& value) {
  std::string pad(indent, ' ');
  switch (value.type) {
  case JsonType::Object:
    if (value.object.empty()) {
      out += pad + renderedKey + ": {}\n";
      return;
    }
    out += pad + renderedKey + ":\n";
    for (const auto& kv : sortedMembers(value)) {
      writeReviewValue(out, indent + 2, specYamlPlainKey(kv.first), *kv.second);
    }
    return;
  case JsonType::Float:
    out += pad + renderedKey + ": " + reviewFloat(value.real) + "\n";
    return;
  case JsonType::Null:
  case JsonType::Bool:
  case JsonType::Int:
  case JsonType::Array: {
    std::string flow;
    jsonFlow(flow, value);
    out += pad + renderedKey + ": " + flow + "\n";
    return;
  }
  case JsonType::Str:
    if (reviewToken(value.str)) {
      out += pad + renderedKey + ": " + value.str + "\n";
    } else {
      writeRendered(out, indent, renderedKey, scalarRepr(value.str));
    }
    return;
  }
}

} // namespace

void specYamlWriteReviewPass(std::string& out, const YamlValue& review) {
  specYamlWriteTypedReviewPass(out, *reviewJson(review));
}

void specYamlWriteTypedReviewPass(std::string& out, const Json& review) {
  if (review.type != JsonType::Object || review.object.empty()) {
    out += "review: {}\n";
    return;
  }
  out += "review:\n";
  for (const auto& kv : sortedMembers(review)) {
    writeReviewValue(out, 2, jsJsonString(kv.first), *kv.second);
  }
}

JsonPtr specYamlTypedReview(const YamlValue& review) {
  return reviewJson(review);
}

std::string specYamlFormatYamlFloat(double value) { return reviewFloat(value); }

std::string specYamlReviewScalar(const Json& value) {
  switch (value.type) {
  case JsonType::Float:
    return reviewFloat(value.real);
  case JsonType::Str:
    return value.str;
  default: {
    std::string flow;
    jsonFlow(flow, value);
    return flow;
  }
  }
}

std::vector<std::string> specYamlStaleReviewPaths(const SpecModel& model,
                                                  const SpecDocument& document,
                                                  const YamlValue& review) {
  SpecReflection refl(model);
  auto isStale = [&](const std::string& path) {
    std::vector<std::string> segments;
    std::size_t start = 0;
    for (;;) {
      std::size_t slash = path.find('/', start);
      segments.push_back(path.substr(start, slash - start));
      if (slash == std::string::npos) {
        break;
      }
      start = slash + 1;
    }
    std::string prefix;
    for (std::size_t i = 0; i < segments.size(); i++) {
      prefix += (i == 0 ? "" : "/") + segments[i];
      auto res = refl.resolve(prefix);
      if (!res.has_value()) {
        return true;
      }
      if (res->kind == kSpecNodeKindListItemComplex ||
          res->kind == kSpecNodeKindListItemScalar) {
        std::size_t dash = prefix.rfind('-');
        std::string listPath =
            dash == std::string::npos ? prefix : prefix.substr(0, dash);
        if (!contains(document.listItems(listPath), prefix)) {
          return true;
        }
      }
    }
    return false;
  };
  std::vector<std::string> stale;
  if (review.type == YamlType::Map) {
    for (const auto& kv : review.map) {
      if (isStale(kv.first)) {
        stale.push_back(kv.first);
      }
    }
  }
  std::sort(stale.begin(), stale.end());
  return stale;
}

/* ---- decode -------------------------------------------------------------- */

static YamlPtr newEmptyMap() {
  return std::make_shared<YamlValue>(YamlType::Map);
}

/* The raw parsed `version:` value for the unsupported-version error message (a
 * non-scalar mapping renders as "[object Object]", mirroring JS/TS string
 * interpolation). */
static std::string versionRepr(const YamlRef& v) {
  if (v != nullptr && v->type == YamlType::Map) {
    return "[object Object]";
  }
  return yamlScalarString(v);
}

/* Coerces a parsed leaf value to the document's string store. The hand-rolled
 * parser yields an empty mapping for a bare `key:`, so an *empty* mapping
 * counts as the empty string; a populated mapping or a sequence is a structural
 * error. */
static bool decoderScalarOf(const YamlRef& value, const std::string& where,
                            std::string* out, std::string* err) {
  if (value == nullptr) {
    *out = "";
    return true;
  }
  if (value->type == YamlType::Seq ||
      (value->type == YamlType::Map && !value->map.empty())) {
    setErr(err, "expected a scalar value at `" + where + "`");
    return false;
  }
  if (value->type == YamlType::Map) {
    *out = "";
    return true;
  }
  *out = yamlScalarString(value);
  return true;
}

namespace {

class YamlDecoder {
public:
  SpecDocument* doc = nullptr;
  const SomMetaTree* tree = nullptr;
  const SpecSchemaResolver* schemasGiven = nullptr;
  std::unique_ptr<SpecSchemaResolver> schemasMade;
  // Why the full reader did not read the document, when it did not.
  std::string fullError;
  bool fullFailed = false;

  const SpecSchemaResolver& schemas() {
    if (schemasGiven != nullptr)
      return *schemasGiven;
    if (!schemasMade)
      schemasMade = std::make_unique<SpecSchemaResolver>();
    return *schemasMade;
  }

  /* The text of a full-reader key scalar. */
  static std::string fullKeyText(const detail::YNodeP& k) {
    if (k->scalar != nullptr && k->scalar->type == JsonType::Str)
      return k->scalar->str;
    return k->scalar != nullptr ? specYamlReviewScalar(*k->scalar) : k->source;
  }

  /* The full reader's node under `key` of the mapping node `full`. */
  static detail::YNodeP fullChild(const detail::YNodeP& full,
                                  const std::string& key) {
    if (full == nullptr || full->kind != detail::YNode::Kind::Map)
      return nullptr;
    for (const auto& e : full->entries) {
      if (e.first->kind == detail::YNode::Kind::Scalar &&
          fullKeyText(e.first) == key)
        return e.second;
    }
    return nullptr;
  }

  /* The heading change ids of a `changes:` key (SOM §12.3 rule 6): a YAML
   * list of scalars, each kept as written; a scalar is read as the text of a
   * heading's `changes` value. A mapping, or a list item that is not a scalar,
   * does not read. */
  bool changesOf(const YamlRef& value, const std::string& path,
                 std::vector<std::string>* out, std::string* err) {
    out->clear();
    if (value == nullptr)
      return true;
    if (value->type == YamlType::Seq) {
      for (const auto& item : value->seq) {
        std::string s;
        if (!decoderScalarOf(std::const_pointer_cast<const YamlValue>(item),
                             path + " (changes)", &s, err))
          return false;
        out->push_back(s);
      }
      return true;
    }
    std::string text;
    if (!decoderScalarOf(value, path + " (changes)", &text, err))
      return false;
    if (!text.empty())
      *out = splitChanges(text);
    return true;
  }

  bool loadChanges(const YamlRef& value, const std::string& path,
                   std::string* err) {
    std::vector<std::string> items;
    if (!changesOf(value, path, &items, err))
      return false;
    doc->setChanges(path, items);
    return true;
  }

  /* Loads an embedded member (SOM §12.3 rule 8): the node is the value. A
   * mapping holding `content` and at least one of `headline`, `codeSpec`,
   * `units`, `changes`, and no other key, is the extended form of a member
   * that carries them; its `content` is the value. The value is stored as its
   * canonical YAML text (keys in its schema's order). */
  bool loadEmbedded(const SpecEmbeddedContent& content, const std::string& path,
                    const std::string& key, const YamlRef& value,
                    const detail::YNodeP& full, std::string* err) {
    if (fullFailed) {
      setErr(err, "embedded value `" + key + "` at `" + path +
                      "`: the document does not read as YAML: " + fullError);
      return false;
    }
    if (full == nullptr) {
      setErr(err, "embedded value `" + key + "` at `" + path +
                      "`: its node was not found");
      return false;
    }
    static const std::set<std::string> reserved = {
        "headline", "codeSpec", "units", "changes", "content"};
    detail::YNodeP node = full;
    if (full->kind == detail::YNode::Kind::Map) {
      bool allReserved = true, hasContent = false, hasOther = false;
      for (const auto& e : full->entries) {
        bool scalar = e.first->kind == detail::YNode::Kind::Scalar;
        std::string k = scalar ? fullKeyText(e.first) : std::string();
        if (!scalar || reserved.count(k) == 0)
          allReserved = false;
        if (scalar && k == "content")
          hasContent = true;
        if (scalar && k != "content")
          hasOther = true;
      }
      if (allReserved && hasContent && hasOther) {
        for (const auto& e : full->entries) {
          std::string k = fullKeyText(e.first);
          YamlRef v = value != nullptr && value->type == YamlType::Map
                          ? yamlGet(value, k)
                          : nullptr;
          std::string text;
          if (k == "headline") {
            if (!decoderScalarOf(v, path + " (headline)", &text, err))
              return false;
            doc->setHeadline(path, text);
          } else if (k == "codeSpec") {
            if (!decoderScalarOf(v, path + " (codeSpec)", &text, err))
              return false;
            doc->setCodeSpec(path, text);
          } else if (k == "units") {
            if (!decoderScalarOf(v, path + " (units)", &text, err))
              return false;
            doc->setUnits(path, text);
          } else if (k == "changes") {
            if (!loadChanges(v, path, err))
              return false;
          } else {
            node = e.second;
          }
        }
      }
    }
    JsonPtr json;
    try {
      json = detail::embeddedValueOfYamlNode(node);
    } catch (const std::invalid_argument& e) {
      setErr(err,
             "embedded value `" + key + "` at `" + path + "`: " + e.what());
      return false;
    }
    doc->setContent(
        path, writeEmbeddedYaml(json, embeddedSchemaView(content, schemas())));
    return true;
  }

  const SomMetaNode* childByKey(const SomMetaNode& node,
                                const std::string& key) {
    for (const auto& child : node.children) {
      if (specYamlNodeKey(*child) == key) {
        return child.get();
      }
    }
    return nullptr;
  }

  std::string expectedKeys(const SomMetaNode& node) {
    std::string joined;
    for (const auto& child : node.children) {
      if (!joined.empty()) {
        joined += ", ";
      }
      joined += "`" + specYamlNodeKey(*child) + "`";
    }
    if (!joined.empty()) {
      joined += ", ";
    }
    joined += "`content`, `headline`, `codeSpec`, `units`, `changes`";
    return joined;
  }

  /* Loads a headline-/codeSpec-/units-extended scalar node (YRD3 +
   * codespecs_mapping.md §9.2 + SOM §12.3 rule 6): a mapping holding only the
   * literal keys `headline`, `codeSpec`, `units` and `content`. */
  bool loadScalarWithMeta(const std::string& path, const std::string& key,
                          const YamlRef& value, std::string* err) {
    for (const auto& kv : value->map) {
      const std::string& name = kv.first;
      YamlRef v = std::const_pointer_cast<const YamlValue>(kv.second);
      if (name == "headline") {
        std::string s;
        if (!decoderScalarOf(v, path + " (headline)", &s, err)) {
          return false;
        }
        doc->setHeadline(path, s);
      } else if (name == "codeSpec") {
        std::string s;
        if (!decoderScalarOf(v, path + " (codeSpec)", &s, err)) {
          return false;
        }
        doc->setCodeSpec(path, s);
      } else if (name == "units") {
        std::string s;
        if (!decoderScalarOf(v, path + " (units)", &s, err)) {
          return false;
        }
        doc->setUnits(path, s);
      } else if (name == "changes") {
        if (!loadChanges(v, path, err)) {
          return false;
        }
      } else if (name == "content") {
        std::string s;
        if (!decoderScalarOf(v, path + "/content", &s, err)) {
          return false;
        }
        doc->setContent(path, s);
      } else {
        setErr(err, "scalar node `" + key + "` at `" + path +
                        "` may only hold "
                        "`headline`/`codeSpec`/`units`/`changes`/`content` "
                        "keys when written as a mapping, found `" +
                        name + "`");
        return false;
      }
    }
    return true;
  }

  bool loadList(const SomMetaNode& node, const std::string& path,
                const YamlRef& items, const detail::YNodeP& full,
                std::string* err) {
    const std::string& member = node.memberName;
    for (const auto& kv : items->map) {
      const std::string& key = kv.first;
      YamlRef value = std::const_pointer_cast<const YamlValue>(kv.second);
      if (key == "headline") {
        // The list container's own stored headline (YRD3), not an item.
        std::string v;
        if (!decoderScalarOf(value, path + " (headline)", &v, err)) {
          return false;
        }
        doc->setHeadline(path, v);
        continue;
      }
      if (key == "codeSpec") {
        // The list container's own codeSpec mapping (codespecs_mapping.md
        // §9.2), not an item.
        std::string v;
        if (!decoderScalarOf(value, path + " (codeSpec)", &v, err)) {
          return false;
        }
        doc->setCodeSpec(path, v);
        continue;
      }
      if (key == "units") {
        // The list container's own generation units (SOM §11.2), not an item.
        std::string v;
        if (!decoderScalarOf(value, path + " (units)", &v, err)) {
          return false;
        }
        doc->setUnits(path, v);
        continue;
      }
      if (key == "changes") {
        // The list container's own heading change ids (SOM §11.2).
        if (!loadChanges(value, path, err)) {
          return false;
        }
        continue;
      }
      // anonymous: ^<memberName>-[0-9]+$
      bool anonymous = key.size() > member.size() + 1 &&
                       key.compare(0, member.size(), member) == 0 &&
                       key[member.size()] == '-' &&
                       isAllDigits(key.substr(member.size() + 1));
      std::string itemPath;
      if (anonymous) {
        itemPath = doc->addListItem(path);
      } else {
        try {
          itemPath = doc->addListItemWithSectionId(path, key);
        } catch (const SomSectionIdError&) {
          setErr(err, "SpecSectionIdCollision: section id \"" + key +
                          "\" is already used in list \"" + path +
                          "\"; section ids within a list must be unique.");
          return false;
        }
      }
      if (!node.elementNode) {
        // Scalar list item: the value is the item itself — or a `{headline?: …,
        // codeSpec?: …, content: …}` mapping when it carries a stored headline
        // and/or codeSpec (YRD3 + codespecs_mapping.md §9.2). The hand-rolled
        // parser cannot distinguish a bare `key:` (null) from `key: {}`, so an
        // empty mapping counts as "no value" here.
        if (value != nullptr && value->type == YamlType::Seq) {
          setErr(err, "scalar list item `" + key + "` at `" + path +
                          "` must hold a scalar");
          return false;
        }
        if (value != nullptr && value->type == YamlType::Map) {
          if (!value->map.empty() &&
              !loadScalarWithMeta(itemPath, key, value, err)) {
            return false;
          }
          continue;
        }
        if (value != nullptr) {
          doc->setContent(itemPath, yamlScalarString(value));
        }
        continue;
      }
      if (value == nullptr || value->type != YamlType::Map) {
        setErr(err, "list item `" + key + "` at `" + path +
                        "` must hold a mapping (use `{}` for an empty item)");
        return false;
      }
      if (!loadMapping(*node.elementNode, itemPath, value, fullChild(full, key),
                       err)) {
        return false;
      }
    }
    return true;
  }

  bool loadChild(const SomMetaNode& child, const std::string& path,
                 const std::string& key, const YamlRef& value,
                 const detail::YNodeP& full, std::string* err) {
    const std::string& kind = child.kind;
    if (kind == kSomMetaKindContent) {
      std::optional<SpecEmbeddedContent> embedded =
          SpecEmbeddedContent::ofMeta(child.contentType);
      if (embedded)
        return loadEmbedded(*embedded, path, key, value, full, err);
    }
    if (kind == kSomMetaKindContent || kind == kSomMetaKindScalar ||
        kind == kSomMetaKindEnumValue) {
      // A populated mapping is a headline-/codeSpec-extended scalar node (YRD3
      // + codespecs_mapping.md §9.2): `{headline?: …, codeSpec?: …, content:
      // …}`. An empty mapping is the hand-rolled parser's spelling of a bare
      // `key:` and stays the empty scalar.
      if (value != nullptr && value->type == YamlType::Map &&
          !value->map.empty()) {
        return loadScalarWithMeta(path, key, value, err);
      }
      std::string v;
      if (!decoderScalarOf(value, path, &v, err)) {
        return false;
      }
      doc->setContent(path, v);
      return true;
    }
    if (kind == kSomMetaKindForm) {
      if (value == nullptr || value->type != YamlType::Map) {
        setErr(err, "form `" + key + "` at `" + path +
                        "` must hold a field mapping");
        return false;
      }
      for (const auto& fv : value->map) {
        const std::string& name = fv.first;
        const SomFormFieldMeta* field =
            child.form.has_value() ? child.form->fieldNamed(name) : nullptr;
        if (field == nullptr) {
          if (name == "headline") {
            std::string v;
            if (!decoderScalarOf(
                    std::const_pointer_cast<const YamlValue>(fv.second),
                    path + " (headline)", &v, err)) {
              return false;
            }
            doc->setHeadline(path, v);
            continue;
          }
          if (name == "codeSpec") {
            std::string v;
            if (!decoderScalarOf(
                    std::const_pointer_cast<const YamlValue>(fv.second),
                    path + " (codeSpec)", &v, err)) {
              return false;
            }
            doc->setCodeSpec(path, v);
            continue;
          }
          if (name == "units") {
            std::string v;
            if (!decoderScalarOf(
                    std::const_pointer_cast<const YamlValue>(fv.second),
                    path + " (units)", &v, err)) {
              return false;
            }
            doc->setUnits(path, v);
            continue;
          }
          if (name == "changes") {
            // The form's own heading change ids (SOM §11.2) — only reachable
            // when the model declares no field literally named `changes`.
            if (!loadChanges(
                    std::const_pointer_cast<const YamlValue>(fv.second), path,
                    err)) {
              return false;
            }
            continue;
          }
          if (name == "content") {
            /* The form's preamble (SOM §11.4 rule 7 / §12.2). */
            std::string v;
            if (!decoderScalarOf(
                    std::const_pointer_cast<const YamlValue>(fv.second),
                    path + "/content", &v, err)) {
              return false;
            }
            doc->setContent(path, v);
            continue;
          }
          setErr(err, "form `" + path + "` has no field `" + name +
                          "` in the model");
          return false;
        }
        std::string where = path + "." + name;
        std::string v;
        if (!decoderScalarOf(
                std::const_pointer_cast<const YamlValue>(fv.second), where, &v,
                err)) {
          return false;
        }
        doc->setFormField(path, name, v);
      }
      return true;
    }
    if (kind == kSomMetaKindSection || kind == kSomMetaKindComplex) {
      if (value == nullptr || value->type != YamlType::Map) {
        setErr(err, "section `" + key + "` at `" + path +
                        "` must hold a mapping, not a scalar");
        return false;
      }
      return loadMapping(child, path, value, full, err);
    }
    if (kind == kSomMetaKindList) {
      if (value == nullptr || value->type != YamlType::Map) {
        setErr(err, "list `" + key + "` at `" + path +
                        "` must hold an item mapping");
        return false;
      }
      return loadList(child, path, value, full, err);
    }
    return true;
  }

  bool loadMapping(const SomMetaNode& node, const std::string& path,
                   const YamlRef& body, const detail::YNodeP& full,
                   std::string* err) {
    for (const auto& kv : body->map) {
      const std::string& key = kv.first;
      YamlRef value = std::const_pointer_cast<const YamlValue>(kv.second);
      const SomMetaNode* child = childByKey(node, key);
      if (child != nullptr) {
        std::string childPath = specPathJoin(path, child->segment());
        if (!loadChild(*child, childPath, key, value, fullChild(full, key),
                       err)) {
          return false;
        }
        continue;
      }
      if (key == "content") {
        std::string where = path + "/content";
        std::string v;
        if (!decoderScalarOf(value, where, &v, err)) {
          return false;
        }
        doc->setContent(path, v);
        continue;
      }
      if (key == "headline") {
        std::string v;
        if (!decoderScalarOf(value, path + " (headline)", &v, err)) {
          return false;
        }
        doc->setHeadline(path, v);
        continue;
      }
      if (key == "codeSpec") {
        std::string v;
        if (!decoderScalarOf(value, path + " (codeSpec)", &v, err)) {
          return false;
        }
        doc->setCodeSpec(path, v);
        continue;
      }
      if (key == "units") {
        std::string v;
        if (!decoderScalarOf(value, path + " (units)", &v, err)) {
          return false;
        }
        doc->setUnits(path, v);
        continue;
      }
      if (key == "changes") {
        if (!loadChanges(value, path, err)) {
          return false;
        }
        continue;
      }
      setErr(err, "key `" + key + "` under `" + path +
                      "` matches no member of " + node.debugName() +
                      " (expected one of: " + expectedKeys(node) + ")");
      return false;
    }
    return true;
  }
};

} // namespace

bool decodeYaml(const std::string& yamlText, const SomMetaTree& tree,
                SpecYamlContents* out, std::string* err,
                const SpecSchemaResolver* schemas) {
  // Blank input is not a mapping.
  std::size_t p = 0;
  while (p < yamlText.size() && (yamlText[p] == ' ' || yamlText[p] == '\t' ||
                                 yamlText[p] == '\r' || yamlText[p] == '\n')) {
    p++;
  }
  YamlPtr root;
  if (p < yamlText.size()) {
    // A text the reader cannot read is refused, never read shorter.
    try {
      root = yamlParse(yamlText);
    } catch (const YamlSyntaxError& e) {
      setErr(err, e.what());
      return false;
    }
  }
  if (root == nullptr || root->type != YamlType::Map) {
    setErr(err,
           "not a *.tomspecs.yaml mapping (expected version/document keys)");
    return false;
  }

  YamlRef version = yamlGet(root, "version");
  std::string vstr = yamlScalarString(version);
  if (version == nullptr || vstr != "2") {
    std::string msg;
    if (version == nullptr) {
      msg = "missing `version:` (expected version: 2)";
    } else if (vstr == "1") {
      msg = "format version 1 (flat path-map) is no longer supported; re-save "
            "the document in the hierarchical v2 format";
    } else {
      msg = "unsupported format version `" + versionRepr(version) +
            "` (expected 2)";
    }
    setErr(err, msg);
    return false;
  }

  std::string stamp = yamlScalarString(yamlGet(root, "modelVersion"));

  // An absent key stays null so encode writes no pass; a present one —
  // `review: {}`, or a bare `review:` — is a pass (an empty map), written back.
  YamlRef rev = yamlGet(root, "review");
  YamlRef review =
      rev == nullptr ? nullptr
      : (rev->type == YamlType::Map && !rev->map.empty())
          ? rev
          : std::const_pointer_cast<const YamlValue>(newEmptyMap());

  SpecDocument document;
  document.modelVersion = stamp;

  YamlRef docPass = yamlGet(root, "document");
  if (docPass != nullptr && docPass->type != YamlType::Map) {
    setErr(err, "`document:` must be a mapping");
    return false;
  }
  if (docPass != nullptr && !docPass->map.empty()) {
    std::string rootKey = specYamlNodeKey(*tree.root());
    if (docPass->map.size() != 1 || docPass->map[0].first != rootKey) {
      std::string joined;
      for (std::size_t i = 0; i < docPass->map.size(); i++) {
        if (i > 0) {
          joined += ", ";
        }
        joined += "`" + docPass->map[i].first + "`";
      }
      setErr(err, "expected the single document root key `" + rootKey +
                      "`, found: " + joined);
      return false;
    }
    YamlRef body =
        std::const_pointer_cast<const YamlValue>(docPass->map[0].second);
    if (body == nullptr || body->type != YamlType::Map) {
      setErr(err, "root `" + rootKey + "` must hold a mapping, not a scalar");
      return false;
    }
    YamlDecoder d;
    d.doc = &document;
    d.tree = &tree;
    d.schemasGiven = schemas;
    // An embedded member's node is any YAML (flow collections, anchors, quoted
    // and folded scalars), which the codec's own reader does not cover: a
    // document whose tree has one is also read by the full reader, walked
    // beside the first.
    detail::YNodeP full;
    if (SpecEmbeddedBinding::treeHasEmbedded(tree)) {
      try {
        detail::YNodeP whole = detail::readFullYaml(yamlText);
        full = YamlDecoder::fullChild(YamlDecoder::fullChild(whole, "document"),
                                      docPass->map[0].first);
      } catch (const std::exception& e) {
        d.fullFailed = true;
        d.fullError = e.what();
      }
    }
    if (!d.loadMapping(*tree.root(), tree.root()->segment(), body, full, err)) {
      return false;
    }
  }

  out->document = std::move(document);
  out->review = review;
  out->modelVersion = stamp;
  return true;
}

YamlPtr specYamlRekeyReview(const YamlValue& review,
                            const SpecPathPairs& renamed) {
  auto out = std::make_shared<YamlValue>(YamlType::Map);
  if (review.type != YamlType::Map) {
    return out;
  }
  for (const auto& kv : review.map) {
    out->mapSet(specRekeyPath(kv.first, renamed), kv.second);
  }
  return out;
}

} // namespace som
