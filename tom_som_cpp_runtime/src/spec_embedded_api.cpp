/* spec_embedded_api — the SOM document API of embedded members (SOM §11.3
 * rule 7, SOM §12.3 rule 8): see include/spec_embedded.hpp. A port of the Dart
 * reference `spec_embedded.dart` (by way of the Java runtime's SpecEmbedded
 * and SpecEmbeddedBinding): the definition of a member, the canonical writing,
 * the document API and the binding. */
#include "spec_embedded.hpp"

#include <cmath>
#include <cstdio>
#include <regex>
#include <set>

#include "spec_document.hpp"
#include "spec_document_yaml.hpp"
#include "spec_embedded_internal.hpp"
#include "spec_meta.hpp"
#include "spec_model.hpp"
#include "spec_reflection.hpp"
#include "spec_review_annotations.hpp"

namespace som {

namespace {

bool isCollection(const JsonRef& v) {
  return v != nullptr &&
         (v->type == JsonType::Array || v->type == JsonType::Object);
}

bool nonEmptyCollection(const JsonRef& v) {
  return v != nullptr && ((v->type == JsonType::Array && !v->array.empty()) ||
                          (v->type == JsonType::Object && !v->object.empty()));
}

std::string indentLine(const std::string& line) {
  return line.empty() ? std::string() : "  " + line;
}

std::vector<std::string> splitNl(const std::string& s) {
  std::vector<std::string> out;
  std::size_t from = 0;
  for (;;) {
    std::size_t nl = s.find('\n', from);
    out.push_back(s.substr(from, nl == std::string::npos ? std::string::npos
                                                         : nl - from));
    if (nl == std::string::npos)
      return out;
    from = nl + 1;
  }
}

/* The next code point of UTF-8 `s` at `i` (advancing `i`); a stray byte is
 * read as itself. */
unsigned long nextCodePoint(const std::string& s, std::size_t& i) {
  unsigned char c = static_cast<unsigned char>(s[i]);
  int n = c < 0x80         ? 0
          : (c >> 5) == 6  ? 1
          : (c >> 4) == 14 ? 2
          : (c >> 3) == 30 ? 3
                           : -1;
  if (n <= 0 || i + static_cast<std::size_t>(n) >= s.size()) {
    i++;
    return c;
  }
  unsigned long cp = c & (0x3f >> n);
  for (int k = 1; k <= n; k++)
    cp = (cp << 6) | (static_cast<unsigned char>(s[i + k]) & 0x3f);
  i += static_cast<std::size_t>(n) + 1;
  return cp;
}

/* Whether `cp` is white space as Dart's and JavaScript's `trim` read it. */
bool isTrimSpace(unsigned long c) {
  return (c >= 0x09 && c <= 0x0d) || c == 0x20 || c == 0x85 || c == 0xa0 ||
         c == 0x1680 || (c >= 0x2000 && c <= 0x200a) || c == 0x2028 ||
         c == 0x2029 || c == 0x202f || c == 0x205f || c == 0x3000 ||
         c == 0xfeff;
}

bool allWhiteSpace(const std::string& s) {
  std::size_t i = 0;
  while (i < s.size()) {
    if (!isTrimSpace(nextCodePoint(s, i)))
      return false;
  }
  return true;
}

const std::regex& coreNull() {
  static const std::regex r("^(~|null|Null|NULL)$");
  return r;
}
const std::regex& coreBool() {
  static const std::regex r("^(true|True|TRUE|false|False|FALSE)$");
  return r;
}
const std::regex& coreInt() {
  static const std::regex r("^([-+]?[0-9]+|0o[0-7]+|0x[0-9a-fA-F]+)$");
  return r;
}
const std::regex& coreFloat() {
  static const std::regex r("^([-+]?(\\.[0-9]+|[0-9]+(\\.[0-9]*)?)([eE][-+]?[0-"
                            "9]+)?|[-+]?\\.(inf|Inf|INF)|\\.(nan|NaN|NAN))$");
  return r;
}

/* Whether `s` is written plain: isPlainYamlScalar allows it and the YAML 1.2
 * core schema reads it as a string. */
bool isPlainString(const std::string& s) {
  return isPlainYamlScalar(s) && !std::regex_search(s, coreNull()) &&
         !std::regex_search(s, coreBool()) &&
         !std::regex_search(s, coreInt()) && !std::regex_search(s, coreFloat());
}

std::string keyText(const std::string& key) {
  return isPlainString(key) ? key : embeddedDoubleQuoted(key);
}

bool blockReadsBack(const std::vector<std::string>& lines,
                    const std::string& value) {
  std::string text = "_v: |-\n";
  for (const std::string& line : lines)
    text += indentLine(line) + "\n";
  SpecEmbeddedParse parsed = parseEmbeddedYaml(text);
  if (!parsed.ok() || parsed.value == nullptr ||
      parsed.value->type != JsonType::Object)
    return false;
  for (const auto& kv : parsed.value->object) {
    if (kv.first == "_v")
      return kv.second != nullptr && kv.second->type == JsonType::Str &&
             kv.second->str == value;
  }
  return false;
}

std::vector<std::string> scalarLines(const JsonRef& value) {
  if (value == nullptr || value->type == JsonType::Null)
    return {"null"};
  if (value->type == JsonType::Float &&
      (std::isnan(value->real) || std::isinf(value->real)))
    throw std::invalid_argument(specYamlReviewScalar(*value) +
                                ": not a finite number");
  if (value->type != JsonType::Str)
    return {specYamlReviewScalar(*value)};
  const std::string& s = value->str;
  if (isPlainString(s))
    return {s};
  if (isEmbeddedBlockString(s)) {
    std::vector<std::string> lines = splitNl(s);
    if (blockReadsBack(lines, s)) {
      std::vector<std::string> out = {"|-"};
      out.insert(out.end(), lines.begin(), lines.end());
      return out;
    }
  }
  return {embeddedDoubleQuoted(s)};
}

std::vector<SpecEmbeddedFinding> parseFindings(const SpecEmbeddedParse& p) {
  std::vector<SpecEmbeddedFinding> out;
  for (const auto& e : p.errors)
    out.push_back(SpecEmbeddedFinding{kSpecEmbeddedParse, e.first, e.second});
  return out;
}

/* `text` read as YAML for a write at `path`; SpecEmbeddedException
 * `embeddedParse` when it is rendition text or does not parse. */
SpecEmbeddedParse readOrThrow(const std::string& path,
                              const std::string& text) {
  if (isEmbeddedRenditionText(text))
    throw SpecEmbeddedException(kSpecEmbeddedParse, path,
                                "the value is a section body, not YAML");
  SpecEmbeddedParse parsed = parseEmbeddedYaml(text);
  if (!parsed.ok())
    throw SpecEmbeddedException(kSpecEmbeddedParse, path,
                                parsed.errors.front().first,
                                parseFindings(parsed));
  return parsed;
}

} // namespace

/* ---- the definition ------------------------------------------------------ */

std::optional<SpecEmbeddedContent>
specEmbeddedContentAt(const SpecModel& model, const std::string& path) {
  std::optional<SpecResolution> res = SpecReflection(model).resolve(path);
  if (!res || res->kind != kSpecNodeKindContent)
    return std::nullopt;
  return SpecEmbeddedContent::ofField(res->field);
}

std::string specEmbeddedSectionId(const SpecModel& model,
                                  const SpecDocument& doc,
                                  const std::string& path) {
  std::size_t slash = path.rfind('/');
  if (slash == std::string::npos || slash == 0)
    return path;
  std::string owner = path.substr(0, slash);
  if (const std::string* stored = doc.itemSectionIdOpt(owner))
    return *stored;
  std::optional<SpecResolution> res = SpecReflection(model).resolve(owner);
  if (res) {
    if (res->field != nullptr && !res->field->sectionId.empty())
      return res->field->sectionId;
    if (res->targetClass != nullptr && !res->targetClass->sectionId.empty())
      return res->targetClass->sectionId;
    if (res->field == nullptr && res->root != nullptr &&
        !res->root->sectionId.empty())
      return res->root->sectionId;
  }
  std::size_t last = owner.rfind('/');
  return last == std::string::npos ? owner : owner.substr(last + 1);
}

/* ---- the fenced block of a rendition ------------------------------------- */

bool isEmbeddedRenditionText(const std::string& text) {
  for (const std::string& line : splitNl(text)) {
    if (line.rfind("```", 0) == 0 || line.rfind("~~~", 0) == 0)
      return true;
  }
  return false;
}

std::string embeddedYamlFence(const std::string& text) {
  if (isEmbeddedRenditionText(text))
    return text;
  std::size_t longest = 0;
  for (const std::string& line : splitNl(text)) {
    std::size_t i = 0;
    while (i < line.size() &&
           (line[i] == ' ' || line[i] == '\t' || line[i] == '\n' ||
            line[i] == '\v' || line[i] == '\f' || line[i] == '\r'))
      i++;
    std::size_t n = 0;
    while (i + n < line.size() && line[i + n] == '`')
      n++;
    longest = std::max(longest, n);
  }
  std::string fence(longest + 1 < 3 ? 3 : longest + 1, '`');
  return fence + "yaml\n" + text + "\n" + fence;
}

std::string embeddedTextOfRendition(const std::string& value) {
  SpecEmbeddedBlock block = findEmbeddedYamlBlock(splitNl(value));
  return block.ok() ? block.content : value;
}

/* ---- canonical writing --------------------------------------------------- */

SpecSchemaViewRef
embeddedSchemaView(const std::optional<SpecEmbeddedContent>& content,
                   const SpecSchemaResolver& resolver) {
  if (!content || content->schema.empty())
    return nullptr;
  SpecResolvedSchemaRef found = resolver.resolve(content->schema);
  return found == nullptr
             ? nullptr
             : SpecSchemaView::of(resolver, *found, content->schema);
}

std::string writeEmbeddedYaml(const JsonRef& value,
                              const SpecSchemaViewRef& schema) {
  std::vector<std::string> lines = embeddedYamlLines(value, schema);
  std::string out;
  if (isCollection(value)) {
    for (std::size_t i = 0; i < lines.size(); i++)
      out += (i == 0 ? "" : "\n") + lines[i];
    return out;
  }
  out = lines.front();
  for (std::size_t i = 1; i < lines.size(); i++)
    out += "\n" + indentLine(lines[i]);
  return out;
}

std::vector<std::string> embeddedYamlLines(const JsonRef& value,
                                           const SpecSchemaViewRef& schema) {
  std::vector<std::string> out;
  if (value != nullptr && value->type == JsonType::Array) {
    if (value->array.empty())
      return {"[]"};
    SpecSchemaViewRef items = schema == nullptr ? nullptr : schema->items();
    for (const JsonPtr& item : value->array) {
      std::vector<std::string> lines = embeddedYamlLines(item, items);
      out.push_back("- " + lines.front());
      for (std::size_t i = 1; i < lines.size(); i++)
        out.push_back(indentLine(lines[i]));
    }
    return out;
  }
  if (value != nullptr && value->type == JsonType::Object) {
    if (value->object.empty())
      return {"{}"};
    std::vector<std::string> order = schema == nullptr
                                         ? std::vector<std::string>()
                                         : schema->propertyOrder();
    std::set<std::string> ordered(order.begin(), order.end());
    std::vector<const std::pair<std::string, JsonPtr>*> entries;
    for (const std::string& k : order) {
      for (const auto& kv : value->object) {
        if (kv.first == k) {
          entries.push_back(&kv);
          break;
        }
      }
    }
    for (const auto& kv : value->object) {
      if (ordered.count(kv.first) == 0)
        entries.push_back(&kv);
    }
    for (const auto* kv : entries) {
      std::vector<std::string> lines = embeddedYamlLines(
          kv->second, schema == nullptr ? nullptr : schema->child(kv->first));
      std::string rendered = keyText(kv->first);
      if (nonEmptyCollection(kv->second)) {
        out.push_back(rendered + ":");
        for (const std::string& line : lines)
          out.push_back(indentLine(line));
      } else {
        out.push_back(rendered + ": " + lines.front());
        for (std::size_t i = 1; i < lines.size(); i++)
          out.push_back(indentLine(lines[i]));
      }
    }
    return out;
  }
  return scalarLines(value);
}

bool isEmbeddedBlockString(const std::string& s) {
  if (s.find('\n') == std::string::npos || (!s.empty() && s.back() == '\n'))
    return false;
  std::size_t i = 0;
  while (i < s.size()) {
    unsigned long c = nextCodePoint(s, i);
    if (c == 0x0a || c == 0x09)
      continue;
    if (c < 0x20 || (c >= 0x7f && c <= 0x9f) || c == 0xfeff || c == 0x2028 ||
        c == 0x2029)
      return false;
  }
  std::vector<std::string> lines = splitNl(s);
  for (const std::string& line : lines) {
    if (!line.empty() && allWhiteSpace(line))
      return false;
  }
  for (const std::string& line : lines) {
    if (!line.empty())
      return line[0] != ' ';
  }
  return true;
}

std::string embeddedDoubleQuoted(const std::string& s) {
  std::string b = "\"";
  std::size_t i = 0;
  while (i < s.size()) {
    std::size_t at = i;
    unsigned long c = nextCodePoint(s, i);
    switch (c) {
    case '"':
      b += "\\\"";
      break;
    case '\\':
      b += "\\\\";
      break;
    case '\n':
      b += "\\n";
      break;
    case '\t':
      b += "\\t";
      break;
    case '\r':
      b += "\\r";
      break;
    case '\b':
      b += "\\b";
      break;
    case '\f':
      b += "\\f";
      break;
    default:
      if (c < 0x20 || (c >= 0x7f && c <= 0x9f) || c == 0xfeff || c == 0x2028 ||
          c == 0x2029) {
        char hex[8];
        std::snprintf(hex, sizeof hex, "\\u%04lx", c);
        b += hex;
      } else {
        b.append(s, at, i - at);
      }
    }
  }
  return b + "\"";
}

std::string embeddedKeyString(const JsonRef& v) {
  if (v == nullptr || v->type == JsonType::Null)
    return "null";
  if (v->type == JsonType::Str)
    return v->str;
  if (v->type == JsonType::Array) {
    std::string out = "[";
    for (std::size_t i = 0; i < v->array.size(); i++)
      out += (i == 0 ? "" : ", ") + embeddedKeyString(v->array[i]);
    return out + "]";
  }
  if (v->type == JsonType::Object) {
    std::string out = "{";
    for (std::size_t i = 0; i < v->object.size(); i++)
      out += (i == 0 ? "" : ", ") + v->object[i].first + ": " +
             embeddedKeyString(v->object[i].second);
    return out + "}";
  }
  return specYamlReviewScalar(*v);
}

/* ---- the API on SpecDocument --------------------------------------------- */

JsonRef specEmbedded(const SpecDocument& doc, const std::string& path) {
  std::string text = doc.content(path);
  if (text.empty())
    return nullptr;
  if (isEmbeddedRenditionText(text))
    throw SpecEmbeddedException(
        kSpecEmbeddedMissing, path,
        "the stored text is not YAML but a section body that is not one "
        "fenced yaml block");
  SpecEmbeddedParse parsed = parseEmbeddedYaml(text);
  if (!parsed.ok())
    throw SpecEmbeddedException(kSpecEmbeddedParse, path,
                                parsed.errors.front().first,
                                parseFindings(parsed));
  return parsed.value != nullptr
             ? parsed.value
             : JsonRef(std::make_shared<Json>(JsonType::Null));
}

std::vector<SpecEmbeddedFinding>
embeddedRefusing(const std::vector<SpecEmbeddedFinding>& findings) {
  std::vector<SpecEmbeddedFinding> out;
  for (const auto& f : findings) {
    if (f.code != kSpecEmbeddedSchemaUnsupported)
      out.push_back(f);
  }
  return out;
}

void specSetEmbedded(SpecDocument& doc, const std::string& path,
                     const JsonRef& value, const SpecModel& model,
                     const SpecSchemaResolver* schemas) {
  std::optional<SpecEmbeddedContent> def = specEmbeddedContentAt(model, path);
  if (!def)
    throw std::invalid_argument(path + ": is no embedded member");
  std::string existing = doc.content(path);
  if (!existing.empty()) {
    bool rendition = isEmbeddedRenditionText(existing);
    SpecEmbeddedParse parsed;
    if (!rendition)
      parsed = parseEmbeddedYaml(existing);
    if (rendition || !parsed.ok())
      throw SpecEmbeddedException(
          kSpecEmbeddedParse, path,
          "the stored block does not parse; it is not overwritten",
          rendition ? std::vector<SpecEmbeddedFinding>()
                    : parseFindings(parsed));
  }
  SpecSchemaResolver made;
  const SpecSchemaResolver& resolver = schemas != nullptr ? *schemas : made;
  JsonRef json = value != nullptr
                     ? value
                     : JsonRef(std::make_shared<Json>(JsonType::Null));
  std::vector<SpecEmbeddedFinding> refusing = embeddedRefusing(
      checkEmbeddedValue(json, *def, resolver,
                         specEmbeddedSectionId(model, doc, path), nullptr));
  if (!refusing.empty())
    throw SpecEmbeddedException(refusing.front().code, path,
                                refusing.front().message, refusing);
  doc.setContent(path,
                 writeEmbeddedYaml(json, embeddedSchemaView(def, resolver)));
}

JsonRef specEmbeddedEntry(const SpecDocument& doc, const std::string& path,
                          const std::string& key, const SpecModel& model) {
  std::optional<SpecEmbeddedContent> def = specEmbeddedContentAt(model, path);
  if (!def || def->itemKey.empty())
    throw std::invalid_argument(path + ": is no embedded list with a key");
  JsonRef value = specEmbedded(doc, path);
  if (value == nullptr || value->type != JsonType::Array)
    return nullptr;
  for (const JsonPtr& entry : value->array) {
    if (entry == nullptr || entry->type != JsonType::Object)
      continue;
    for (const auto& kv : entry->object) {
      if (kv.first == def->itemKey && embeddedKeyString(kv.second) == key)
        return entry;
    }
  }
  return nullptr;
}

/* ---- every writer through the canonical writing -------------------------- */

bool embeddedSameMarks(const std::string& a, const std::string& b) {
  if (a.find('{') == std::string::npos && b.find('{') == std::string::npos)
    return true;
  std::vector<review_internal::ReviewMark> ma = review_internal::reviewMarks(a);
  std::vector<review_internal::ReviewMark> mb = review_internal::reviewMarks(b);
  if (ma.size() != mb.size())
    return false;
  for (std::size_t i = 0; i < ma.size(); i++) {
    if (ma[i].markup != mb[i].markup)
      return false;
  }
  return true;
}

std::optional<std::string>
embeddedCanonicalText(const SpecModel& model, const std::string& path,
                      const std::string& text,
                      const SpecSchemaResolver* schemas) {
  std::optional<SpecEmbeddedContent> def = specEmbeddedContentAt(model, path);
  if (!def || text.empty() || isEmbeddedRenditionText(text))
    return std::nullopt;
  SpecEmbeddedParse parsed = parseEmbeddedYaml(text);
  if (!parsed.ok())
    return std::nullopt;
  SpecSchemaResolver made;
  const SpecSchemaResolver& resolver = schemas != nullptr ? *schemas : made;
  std::string out =
      writeEmbeddedYaml(parsed.value, embeddedSchemaView(def, resolver));
  if (!embeddedSameMarks(text, out))
    return std::nullopt;
  return out;
}

/* ---- the binding --------------------------------------------------------- */

SpecEmbeddedBinding::SpecEmbeddedBinding(const SpecModel& model,
                                         const SpecSchemaResolver* schemas)
    : SpecEmbeddedBinding(&model, nullptr, schemas) {}

SpecEmbeddedBinding::SpecEmbeddedBinding(const SpecModel* model,
                                         const SomMetaTree* tree,
                                         const SpecSchemaResolver* schemas)
    : model_(model), tree_(tree),
      schemas_(schemas != nullptr ? *schemas : SpecSchemaResolver()) {}

std::shared_ptr<SpecEmbeddedBinding>
SpecEmbeddedBinding::ofTree(const SomMetaTree& tree,
                            const SpecSchemaResolver* schemas) {
  return std::shared_ptr<SpecEmbeddedBinding>(
      new SpecEmbeddedBinding(nullptr, &tree, schemas));
}

namespace {

bool hasEmbedded(const SomMetaNode* n, std::set<const SomMetaNode*>& seen) {
  if (n == nullptr || !seen.insert(n).second)
    return false;
  if (n->contentType && n->contentType->isEmbedded())
    return true;
  for (const auto& c : n->children) {
    if (!c->recursive && hasEmbedded(c.get(), seen))
      return true;
  }
  return n->elementNode != nullptr && hasEmbedded(n->elementNode.get(), seen);
}

} // namespace

bool SpecEmbeddedBinding::treeHasEmbedded(const SomMetaTree& tree) {
  std::set<const SomMetaNode*> seen;
  return hasEmbedded(tree.root(), seen);
}

std::optional<SpecEmbeddedContent>
SpecEmbeddedBinding::contentAt(const std::string& path) const {
  auto it = defs_.find(path);
  if (it != defs_.end())
    return it->second;
  std::optional<SpecEmbeddedContent> def;
  if (model_ != nullptr) {
    def = specEmbeddedContentAt(*model_, path);
  } else {
    const SomMetaNode* node = tree_->byPath(path);
    if (node != nullptr && std::string(node->kind) == kSomMetaKindContent)
      def = SpecEmbeddedContent::ofMeta(node->contentType);
  }
  defs_[path] = def;
  return def;
}

std::string SpecEmbeddedBinding::sectionIdAt(const SpecDocument& doc,
                                             const std::string& path) const {
  if (model_ != nullptr)
    return specEmbeddedSectionId(*model_, doc, path);
  std::size_t slash = path.rfind('/');
  if (slash == std::string::npos || slash == 0)
    return path;
  std::string owner = path.substr(0, slash);
  if (const std::string* stored = doc.itemSectionIdOpt(owner))
    return *stored;
  const SomMetaNode* node = tree_->byPath(owner);
  if (node != nullptr && !node->sectionId.empty())
    return node->sectionId;
  if (node != nullptr && !node->classSectionId.empty())
    return node->classSectionId;
  std::size_t last = owner.rfind('/');
  return last == std::string::npos ? owner : owner.substr(last + 1);
}

std::string SpecEmbeddedBinding::canonical(const SpecDocument& doc,
                                           const std::string& path,
                                           const std::string& text) const {
  std::optional<SpecEmbeddedContent> def = contentAt(path);
  if (!def)
    return text;
  SpecEmbeddedParse parsed = readOrThrow(path, text);
  std::vector<SpecEmbeddedFinding> refusing = embeddedRefusing(
      checkEmbeddedValue(parsed.value, *def, schemas_, sectionIdAt(doc, path),
                         [&parsed](const std::string& pointer) {
                           return parsed.lineOf(pointer);
                         }));
  if (!refusing.empty())
    throw SpecEmbeddedException(refusing.front().code, path,
                                refusing.front().message, refusing);
  std::string out =
      writeEmbeddedYaml(parsed.value, embeddedSchemaView(def, schemas_));
  if (!embeddedSameMarks(text, out))
    throw SpecEmbeddedException(
        kSpecEmbeddedParse, path,
        "a review mark stands outside a text value of the YAML; the value "
        "cannot be written canonically");
  return out;
}

} // namespace som
