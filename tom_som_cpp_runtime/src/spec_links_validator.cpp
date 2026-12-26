#include "spec_links_validator.hpp"

#include <algorithm>
#include <cmath>
#include <cstdlib>
#include <limits>
#include <utility>

#include "som_json.hpp"
#include "spec_reference_aliases_internal.hpp"
#include "spec_review_annotations.hpp"
#include "spec_section_id.hpp"

namespace som {

namespace {

bool isSpace(char c) {
  return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\v' ||
         c == '\f';
}

std::string trimmed(const std::string& s) {
  std::size_t b = 0, e = s.size();
  while (b < e && isSpace(s[b]))
    b++;
  while (e > b && isSpace(s[e - 1]))
    e--;
  return s.substr(b, e - b);
}

std::string trimmedEnd(const std::string& s) {
  std::size_t e = s.size();
  while (e > 0 && isSpace(s[e - 1]))
    e--;
  return s.substr(0, e);
}

bool startsWith(const std::string& s, const std::string& prefix) {
  return s.size() >= prefix.size() && s.compare(0, prefix.size(), prefix) == 0;
}

std::vector<std::string> splitOn(const std::string& s, char sep) {
  std::vector<std::string> out;
  std::size_t start = 0;
  while (true) {
    const std::size_t at = s.find(sep, start);
    if (at == std::string::npos) {
      out.push_back(s.substr(start));
      return out;
    }
    out.push_back(s.substr(start, at - start));
    start = at + 1;
  }
}

std::string join(const std::vector<std::string>& v, const std::string& sep) {
  std::string out;
  for (std::size_t i = 0; i < v.size(); i++) {
    if (i > 0)
      out += sep;
    out += v[i];
  }
  return out;
}

/* The non-empty values joined with `sep`. */
std::string joinNonEmpty(const std::vector<std::string>& v,
                         const std::string& sep) {
  std::string out;
  bool first = true;
  for (const std::string& s : v) {
    if (s.empty())
      continue;
    if (!first)
      out += sep;
    out += s;
    first = false;
  }
  return out;
}

/* `s` from byte `n` on, "" when `s` is shorter. */
std::string tailFrom(const std::string& s, std::size_t n) {
  return n <= s.size() ? s.substr(n) : std::string();
}

std::string parentOf(const std::string& p) {
  const std::size_t s = p.rfind('/');
  return s == std::string::npos ? std::string() : p.substr(0, s);
}

bool isDigit(char c) { return c >= '0' && c <= '9'; }

bool isAlnum(char c) {
  return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || isDigit(c);
}

bool isHexDigit(char c) {
  return isDigit(c) || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F');
}

/* `^[+-]?[0-9]+$`. */
bool isIntText(const std::string& t) {
  std::size_t i = 0;
  if (i < t.size() && (t[i] == '+' || t[i] == '-'))
    i++;
  if (i == t.size())
    return false;
  for (; i < t.size(); i++) {
    if (!isDigit(t[i]))
      return false;
  }
  return true;
}

/* `[+-]?(digits(.digits?)?|.digits)([eE][+-]?digits)?`. */
bool isFloatText(const std::string& s) {
  std::size_t i = 0;
  const std::size_t n = s.size();
  if (i < n && (s[i] == '+' || s[i] == '-'))
    i++;
  std::size_t digits = 0;
  while (i < n && isDigit(s[i])) {
    i++;
    digits++;
  }
  if (i < n && s[i] == '.') {
    i++;
    while (i < n && isDigit(s[i])) {
      i++;
      digits++;
    }
  }
  if (digits == 0)
    return false;
  if (i < n && (s[i] == 'e' || s[i] == 'E')) {
    i++;
    if (i < n && (s[i] == '+' || s[i] == '-'))
      i++;
    if (i == n || !isDigit(s[i]))
      return false;
    while (i < n && isDigit(s[i]))
      i++;
  }
  return i == n;
}

/* `^0[xX][0-9a-fA-F]+$`. */
bool isHexText(const std::string& t) {
  if (t.size() <= 2 || t[0] != '0' || (t[1] != 'x' && t[1] != 'X'))
    return false;
  for (std::size_t i = 2; i < t.size(); i++) {
    if (!isHexDigit(t[i]))
      return false;
  }
  return true;
}

/* Dart's `num.tryParse` (decimal forms; surrounding whitespace allowed). */
std::optional<double> linkNumTryParse(const std::string& text) {
  const std::string t = trimmed(text);
  if (isIntText(t) || isFloatText(t))
    return std::strtod(t.c_str(), nullptr);
  if (isHexText(t)) {
    if (t.size() - 2 > 15)
      return std::nullopt;
    return static_cast<double>(std::strtoll(t.c_str() + 2, nullptr, 16));
  }
  if (t == "NaN")
    return std::numeric_limits<double>::quiet_NaN();
  if (t == "Infinity")
    return std::numeric_limits<double>::infinity();
  if (t == "-Infinity")
    return -std::numeric_limits<double>::infinity();
  return std::nullopt;
}

/* The ids as text names them
 * (`[A-Za-z0-9][A-Za-z0-9-]*[A-Za-z0-9]|[A-Za-z0-9]`, leftmost first): letters,
 * digits and inner hyphens. */
std::vector<std::string> linkIdTokens(const std::string& text) {
  std::vector<std::string> out;
  std::size_t i = 0;
  while (i < text.size()) {
    if (!isAlnum(text[i])) {
      i++;
      continue;
    }
    std::size_t j = i;
    std::size_t last = i;
    while (j < text.size() && (isAlnum(text[j]) || text[j] == '-')) {
      if (isAlnum(text[j]))
        last = j;
      j++;
    }
    out.push_back(text.substr(i, last + 1 - i));
    i = last + 1;
  }
  return out;
}

/* The ids named in `text` — by id or by number (`aliases`: word -> id), each
 * matched as a whole word (not as a part of a longer id) — in order of first
 * appearance. */
std::vector<std::string>
linkIdsIn(const std::string& text,
          const std::map<std::string, std::string>& aliases) {
  std::vector<std::string> out;
  for (const std::string& word : linkIdTokens(text)) {
    auto hit = aliases.find(word);
    if (hit != aliases.end() &&
        std::find(out.begin(), out.end(), hit->second) == out.end()) {
      out.push_back(hit->second);
    }
  }
  return out;
}

/* The words of `text` shaped as a number of a registry (a prefix of
 * `prefixes`, a hyphen, digits) that `ids` does not hold, in order of first
 * appearance. */
std::vector<std::string>
linkUnknownNumbersIn(const std::string& text,
                     const std::map<std::string, std::string>& ids,
                     const std::set<std::string>& prefixes) {
  std::vector<std::string> out;
  if (prefixes.empty())
    return out;
  for (const std::string& word : linkIdTokens(text)) {
    const std::size_t dash = word.rfind('-');
    if (dash == std::string::npos || dash == 0 || ids.count(word) != 0)
      continue;
    if (prefixes.count(word.substr(0, dash)) == 0)
      continue;
    const std::string digits = word.substr(dash + 1);
    if (digits.empty() ||
        !std::all_of(digits.begin(), digits.end(),
                     [](char c) { return c >= '0' && c <= '9'; })) {
      continue;
    }
    if (std::find(out.begin(), out.end(), word) == out.end())
      out.push_back(word);
  }
  return out;
}

/* The length of the white-space character (`\s` as Dart reads it: ASCII and
 * Unicode white space, UTF-8 encoded) at `text[i]`; 0 when there is none. */
std::size_t linkWhitespaceAt(const std::string& text, std::size_t i) {
  const auto b = [&text](std::size_t k) -> unsigned {
    return k < text.size() ? static_cast<unsigned char>(text[k]) : 0u;
  };
  const unsigned c0 = b(i);
  if (c0 == ' ' || (c0 >= 0x09 && c0 <= 0x0D))
    return 1;
  if (c0 == 0xC2 && b(i + 1) == 0xA0)
    return 2; // U+00A0
  if (c0 == 0xE1 && b(i + 1) == 0x9A && b(i + 2) == 0x80)
    return 3; // U+1680
  if (c0 == 0xE2 && b(i + 1) == 0x80) {
    const unsigned c2 = b(i + 2);
    // U+2000..U+200A, U+2028, U+2029, U+202F
    if ((c2 >= 0x80 && c2 <= 0x8A) || c2 == 0xA8 || c2 == 0xA9 || c2 == 0xAF)
      return 3;
  }
  if (c0 == 0xE2 && b(i + 1) == 0x81 && b(i + 2) == 0x9F)
    return 3; // U+205F
  if (c0 == 0xE3 && b(i + 1) == 0x80 && b(i + 2) == 0x80)
    return 3; // U+3000
  if (c0 == 0xEF && b(i + 1) == 0xBB && b(i + 2) == 0xBF)
    return 3; // U+FEFF
  return 0;
}

/* The number at the start of an entry's headline (`FR-74 — Item sharing` ->
 * `FR-74`): optional white space, a letter, letters and digits, a hyphen and
 * digits, then white space or the end
 * (`^\s*([A-Za-z][A-Za-z0-9]*-[0-9]+)(?=\s|$)`); unset when the headline
 * starts with none. */
std::optional<std::string> linkHeadlineNumber(const std::string& headline) {
  std::size_t i = 0;
  for (std::size_t w = linkWhitespaceAt(headline, i); w != 0;
       w = linkWhitespaceAt(headline, i)) {
    i += w;
  }
  const std::size_t start = i;
  const auto isLetter = [](char c) {
    return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z');
  };
  const auto isDigit = [](char c) { return c >= '0' && c <= '9'; };
  if (i >= headline.size() || !isLetter(headline[i]))
    return std::nullopt;
  i++;
  while (i < headline.size() && (isLetter(headline[i]) || isDigit(headline[i])))
    i++;
  if (i >= headline.size() || headline[i] != '-')
    return std::nullopt;
  i++;
  const std::size_t digits = i;
  while (i < headline.size() && isDigit(headline[i]))
    i++;
  if (i == digits)
    return std::nullopt;
  if (i < headline.size() && linkWhitespaceAt(headline, i) == 0)
    return std::nullopt;
  return headline.substr(start, i - start);
}

std::set<std::string>
linkRegistryClasses(const std::vector<std::string>& refersTo) {
  std::set<std::string> out;
  for (const std::string& t : refersTo) {
    const std::size_t dot = t.find('.');
    out.insert(dot == std::string::npos ? t : t.substr(0, dot));
  }
  return out;
}

/* Whether two values agree: as id sets for a multi-valued reference, as
 * numbers for a numeric field, else as text with trailing whitespace
 * ignored. */
bool linkSameValue(const std::string& a, const std::string& b,
                   const FormFieldSpec* spec) {
  if (spec != nullptr) {
    if (spec->multiple && !spec->refersTo.empty()) {
      const std::vector<std::string> xa = specLinkIds(a);
      const std::vector<std::string> xb = specLinkIds(b);
      return std::set<std::string>(xa.begin(), xa.end()) ==
             std::set<std::string>(xb.begin(), xb.end());
    }
    if (spec->type == "int" || spec->type == "double" || spec->type == "num") {
      const std::optional<double> x = linkNumTryParse(a);
      const std::optional<double> y = linkNumTryParse(b);
      if (x && y)
        return *x == *y;
    }
  }
  auto norm = [](const std::string& s) {
    std::vector<std::string> lines = splitOn(s, '\n');
    for (std::string& l : lines)
      l = trimmedEnd(l);
    return trimmed(join(lines, "\n"));
  };
  return norm(a) == norm(b);
}

std::string jsonMap(const std::map<std::string, std::string>& m) {
  std::string out = "{";
  bool first = true;
  for (const auto& [k, v] : m) {
    if (!first)
      out += ",";
    first = false;
    out += jsonEncodeStr(k) + ":" + jsonEncodeStr(v);
  }
  return out + "}";
}

// [pattern] (a place resolved from the root, `<list>-*` for every item) with
// each `<list>-*` segment that [anchor]'s concrete path also passes bound to
// [anchor]'s item, from the root down as long as the two agree: the place as
// seen from [anchor]'s own instances. A segment [anchor] does not pass stays
// `-*`.
std::string bindToInstance(const std::string& pattern,
                           const std::string& anchor) {
  std::vector<std::string> segs = splitOn(pattern, '/');
  const std::vector<std::string> at = splitOn(anchor, '/');
  for (std::size_t k = 0; k < segs.size() && k < at.size(); k++) {
    if (segs[k] == at[k])
      continue;
    const std::string& seg = segs[k];
    if (seg.size() < 2 || seg.compare(seg.size() - 2, 2, "-*") != 0)
      break;
    const std::string stem = seg.substr(0, seg.size() - 1);
    if (!startsWith(at[k], stem))
      break;
    const std::string rest = at[k].substr(stem.size());
    if (rest.empty())
      break;
    bool digits = true;
    for (char c : rest) {
      if (c < '0' || c > '9') {
        digits = false;
        break;
      }
    }
    if (!digits)
      break;
    segs[k] = at[k];
  }
  std::string out;
  for (std::size_t k = 0; k < segs.size(); k++) {
    if (k > 0)
      out += '/';
    out += segs[k];
  }
  return out;
}

} // namespace

/* ---- the free functions -------------------------------------------------- */

std::vector<SpecValidationError> validateLinks(const SpecModel& model,
                                               const SpecDocument& doc) {
  SpecLinkValidator v(model, doc, false);
  v.run();
  std::vector<SpecValidationError> errors = std::move(v.errors);
  std::stable_sort(
      errors.begin(), errors.end(),
      [](const SpecValidationError& a, const SpecValidationError& b) {
        if (a.path != b.path)
          return a.path < b.path;
        const int ia = specValidationCodeIndex(a.code);
        const int ib = specValidationCodeIndex(b.code);
        if (ia != ib)
          return ia < ib;
        return a.message < b.message;
      });
  return errors;
}

std::vector<std::string> specExpandPattern(const SpecDocument& doc,
                                           const std::string& pattern) {
  std::vector<std::string> paths{std::string()};
  for (const std::string& seg : splitOn(pattern, '/')) {
    std::vector<std::string> next;
    for (const std::string& p : paths) {
      const std::string base = p.empty() ? seg : p + "/" + seg;
      if (seg.size() >= 2 && seg.compare(seg.size() - 2, 2, "-*") == 0) {
        for (std::string& item :
             doc.listItems(base.substr(0, base.size() - 2))) {
          next.push_back(std::move(item));
        }
      } else {
        next.push_back(base);
      }
    }
    paths = std::move(next);
  }
  return paths;
}

std::optional<SpecPlaceResolution>
specResolvePlaceAt(const SpecReflection& refl, const std::string& place,
                   const std::string& anchor) {
  const std::optional<SpecPlace> p = SpecPlace::tryParse(place);
  if (!p)
    return std::nullopt;
  return p->tryResolve(refl, anchor);
}

std::optional<SpecPlaceResolution>
specResolveLinkPlace(const SpecReflection& refl, const SpecDocument* doc,
                     const std::string& place, const std::string& root,
                     const std::string& anchor) {
  if (startsWith(place, "./"))
    return specResolvePlaceAt(refl, place, anchor);
  // The grammar's own scope first: the subtree of the annotated section.
  if (anchor != root) {
    std::optional<SpecPlaceResolution> local =
        specResolvePlaceAt(refl, place, anchor);
    if (local)
      return local;
  }
  const std::size_t slash = place.find('/');
  if (slash == std::string::npos)
    return specResolvePlaceAt(refl, place, root);
  const std::optional<SpecPlaceResolution> head =
      specResolvePlaceAt(refl, place.substr(0, slash), root);
  if (!head)
    return std::nullopt;
  const std::string scope =
      head->kind == kSpecPlaceKindList ? head->path + "-*" : head->path;
  // A pattern anchor resolves through its first concrete instance; the rest of
  // the place is relative, so the pattern is rebuilt below.
  std::vector<std::string> concrete;
  if (doc != nullptr) {
    concrete = specExpandPattern(*doc, scope);
  } else if (scope.find("-*") == std::string::npos) {
    concrete.push_back(scope);
  }
  if (concrete.empty())
    return std::nullopt;
  const std::string& first = concrete.front();
  std::optional<SpecPlaceResolution> rest =
      specResolvePlaceAt(refl, place.substr(slash + 1), first);
  if (!rest)
    return std::nullopt;
  rest->path = scope + tailFrom(rest->path, first.size());
  return rest;
}

std::vector<std::string> specLinkIds(const std::string& value) {
  std::vector<std::string> out;
  for (const std::string& part : splitOn(value, ',')) {
    std::string id = trimmed(part);
    if (!id.empty())
      out.push_back(std::move(id));
  }
  return out;
}

std::string specLinkFieldOf(const SpecPlaceResolution& r) {
  if (r.kind == kSpecPlaceKindFormField)
    return r.field();
  if (r.kind == kSpecPlaceKindHeadline)
    return kSpecHeadlineField;
  return "";
}

/* ---- SpecLinkFix --------------------------------------------------------- */

SpecLinkFix SpecLinkFix::set(long long step, const std::string& path,
                             const std::string& field,
                             const std::string& value) {
  SpecLinkFix f;
  f.step = step;
  f.kind = kSpecLinkFixSet;
  f.path = path;
  f.field = field;
  f.value = value;
  return f;
}

SpecLinkFix SpecLinkFix::append(const std::string& path,
                                const std::string& field,
                                const std::string& value) {
  SpecLinkFix f;
  f.step = 1;
  f.kind = kSpecLinkFixAppend;
  f.path = path;
  f.field = field;
  f.value = value;
  return f;
}

SpecLinkFix SpecLinkFix::addRow(long long step, const std::string& path,
                                std::map<std::string, std::string> values) {
  SpecLinkFix f;
  f.step = step;
  f.kind = kSpecLinkFixAddRow;
  f.path = path;
  f.values = std::move(values);
  return f;
}

SpecLinkFix SpecLinkFix::removeRow(const std::string& path, bool empty) {
  SpecLinkFix f;
  f.step = 1;
  f.kind = kSpecLinkFixRemoveRow;
  f.path = path;
  f.empty = empty;
  return f;
}

SpecLinkFix
SpecLinkFix::list(const std::string& path,
                  std::vector<std::map<std::string, std::string>> tuples) {
  SpecLinkFix f;
  f.step = 2;
  f.kind = kSpecLinkFixList;
  f.path = path;
  f.tuples = std::move(tuples);
  return f;
}

SpecLinkFix SpecLinkFix::copy(const std::string& path,
                              const std::string& holder) {
  SpecLinkFix f;
  f.step = 2;
  f.kind = kSpecLinkFixCopy;
  f.path = path;
  f.holder = holder;
  return f;
}

void SpecLinkFix::putValue(const std::string& key, const std::string& v) {
  if (values.find(key) == values.end())
    valueKeys.push_back(key);
  values[key] = v;
}

std::vector<std::string> SpecLinkFix::orderedValueKeys() const {
  if (!valueKeys.empty())
    return valueKeys;
  std::vector<std::string> out;
  for (const auto& kv : values)
    out.push_back(kv.first);
  return out;
}

std::vector<std::string> SpecLinkFix::orderedTupleKeys() const {
  if (!tupleKeys.empty() || tuples.empty())
    return tupleKeys;
  std::vector<std::string> out;
  for (const auto& kv : tuples.front())
    out.push_back(kv.first);
  return out;
}

std::string SpecLinkFix::toJson() const {
  std::string out = "{\"step\":" + std::to_string(step) +
                    ",\"kind\":" + jsonEncodeStr(kind) +
                    ",\"path\":" + jsonEncodeStr(path);
  if (kind == kSpecLinkFixSet || kind == kSpecLinkFixAppend) {
    out += ",\"field\":" +
           (field.empty() ? std::string("null") : jsonEncodeStr(field)) +
           ",\"value\":" + jsonEncodeStr(value);
  } else if (kind == kSpecLinkFixAddRow) {
    out += ",\"values\":" + jsonMap(values);
  } else if (kind == kSpecLinkFixRemoveRow) {
    out += std::string(",\"empty\":") + (empty ? "true" : "false");
  } else if (kind == kSpecLinkFixList) {
    out += ",\"tuples\":[";
    for (std::size_t i = 0; i < tuples.size(); i++) {
      if (i > 0)
        out += ",";
      out += jsonMap(tuples[i]);
    }
    out += "]";
  } else if (kind == kSpecLinkFixCopy) {
    out += ",\"holder\":" + jsonEncodeStr(holder);
  }
  return out + "}";
}

/* ---- SpecLinkValidator --------------------------------------------------- */

/* One section instance of the document. */
struct SpecLinkValidator::Instance {
  std::string path;
  const SpecClass* cls = nullptr;
  std::string root;
};

/* One scalar derivation: a content member or a form field. */
struct SpecLinkValidator::Scalar {
  std::string path;
  std::string field; // "" for content
  SpecDerivation d;
  std::string anchor;
  std::string root;
  const FormFieldSpec* spec = nullptr;
};

SpecLinkValidator::SpecLinkValidator(const SpecModel& model,
                                     const SpecDocument& doc, bool readProposed,
                                     bool proposeUnbackedRows)
    : readProposed(readProposed), proposeUnbackedRows(proposeUnbackedRows),
      model_(&model), doc_(&doc), refl_(model) {}

void SpecLinkValidator::report(const std::string& code, const std::string& path,
                               const std::string& message) {
  if (!reported_.insert(code + " " + path + " " + message).second)
    return;
  errors.push_back(SpecValidationError{path, code, message});
}

/* ---- the document's instances -------------------------------------------- */

SpecLinkValidator& SpecLinkValidator::run() {
  std::vector<Instance> instances;
  for (const SpecRoot& root : model_->roots) {
    const std::string seg = SpecReflection::rootSegment(root);
    if (!populated(seg))
      continue;
    if (const SpecClass* cls = model_->classNamed(root.type)) {
      walk(*cls, seg, seg, instances, {});
    }
  }
  checkDerivations(instances);
  for (const Instance& i : instances) {
    for (const SpecField& f : i.cls->fields) {
      checkSummary(i, f);
      checkExtracts(i, f);
      for (const FormFieldSpec& ff : f.formFields) {
        const std::string form = memberPath(i, f);
        if (ff.inverseOf)
          checkInverse(form, ff, *ff.inverseOf);
        if (ff.summaryOf)
          checkFieldSummary(i, form, ff, *ff.summaryOf);
      }
    }
  }
  for (const SpecRoot& root : model_->roots) {
    if (populated(SpecReflection::rootSegment(root)))
      checkSameAs(root.type);
  }
  return *this;
}

bool SpecLinkValidator::populated(const std::string& seg) const {
  const std::string prefix = seg + "/";
  auto under = [&](const std::vector<std::string>& paths) {
    for (const std::string& p : paths) {
      if (p == seg || startsWith(p, prefix))
        return true;
    }
    return false;
  };
  return under(doc_->contentPaths()) || under(doc_->formPaths()) ||
         under(doc_->listPaths()) || under(doc_->headlinePaths());
}

void SpecLinkValidator::walk(const SpecClass& cls, const std::string& path,
                             const std::string& root,
                             std::vector<Instance>& out,
                             const std::set<std::string>& onPath) const {
  out.push_back(Instance{path, &cls, root});
  for (const SpecField& f : cls.fields) {
    const std::string member = path + "/" + SpecReflection::fieldSegment(f);
    if (specHasAnnotation(f.annotations, "Reference"))
      continue;
    if (f.kind == kSpecFieldKindList && f.elementIsComplex) {
      const SpecClass* el = model_->classNamed(f.elementType);
      if (el == nullptr)
        continue;
      for (const std::string& item : doc_->listItems(member)) {
        walk(*el, item, root, out, {});
      }
    } else if (f.kind == kSpecFieldKindComplex ||
               f.kind == kSpecFieldKindSection) {
      const SpecClass* child = specPlaceClassOf(refl_, f);
      if (child == nullptr || onPath.count(child->name) != 0)
        continue;
      std::set<std::string> next = onPath;
      next.insert(cls.name);
      walk(*child, member, root, out, next);
    }
  }
}

std::string SpecLinkValidator::memberPath(const Instance& i,
                                          const SpecField& f) const {
  return i.path + "/" + SpecReflection::fieldSegment(f);
}

/* ---- reading values ------------------------------------------------------ */

std::string SpecLinkValidator::reviewed(const std::string* raw,
                                        const std::string& path,
                                        const std::string& what) {
  if (raw == nullptr)
    return "";
  if (raw->find('{') == std::string::npos)
    return trimmed(*raw);
  if (readProposed)
    return trimmed(applyInlineMarksText(*raw, true));
  const std::string rejected = applyInlineMarksText(*raw, false);
  const std::string key = path + " " + what;
  if (applyInlineMarksText(*raw, true) != rejected &&
      pending_.count(key) == 0) {
    pending_.insert(key);
    report(kSpecValidationCodeLinkValuePending, path,
           what + " holds pending change marks; it is read with every mark "
                  "rejected");
  }
  return trimmed(rejected);
}

std::string SpecLinkValidator::formValue(const std::string& path,
                                         const std::string& field) {
  auto d = derived_.find(path + "#" + field);
  if (d != derived_.end())
    return d->second;
  return reviewed(doc_->formFieldOpt(path, field), path,
                  "form field \"" + field + "\"");
}

std::string SpecLinkValidator::contentValue(const std::string& path) {
  auto d = derived_.find(path + "#");
  if (d != derived_.end())
    return d->second;
  return reviewed(doc_->contentOpt(path), path, "the content");
}

std::string SpecLinkValidator::headlineValue(const std::string& path) {
  return reviewed(doc_->headlineOpt(path), path, "the headline");
}

std::string SpecLinkValidator::itemId(const std::string& itemPath) {
  auto it = itemIds.find(itemPath);
  if (it != itemIds.end())
    return it->second;
  std::string id = computeItemId(itemPath);
  itemIds[itemPath] = id;
  return id;
}

std::string
SpecLinkValidator::computeItemId(const std::string& itemPath) const {
  if (const std::string* stored = doc_->itemSectionIdOpt(itemPath))
    return *stored;
  const std::size_t dash = itemPath.rfind('-');
  const std::string lst =
      dash == std::string::npos ? itemPath : itemPath.substr(0, dash);
  const std::vector<std::string> items = doc_->listItems(lst);
  long long position = 0;
  for (std::size_t k = 0; k < items.size(); k++) {
    if (items[k] == itemPath) {
      position = static_cast<long long>(k) + 1;
      break;
    }
  }
  std::string pattern;
  const std::size_t slash = lst.rfind('/');
  std::string stem = slash == std::string::npos ? lst : lst.substr(slash + 1);
  const std::optional<SpecResolution> r = refl_.resolve(lst);
  if (r && r->field != nullptr) {
    pattern = r->field->sectionIdPattern;
    stem = r->field->name;
  }
  return effectiveListItemSectionId(nullptr, pattern, position, stem);
}

bool SpecLinkValidator::isItem(const std::string& path) {
  auto it = items_.find(path);
  if (it != items_.end())
    return it->second;
  const std::optional<SpecResolution> r = refl_.resolve(path);
  const bool hit = r && r->kind == kSpecNodeKindListItemComplex;
  items_[path] = hit;
  return hit;
}

std::string SpecLinkValidator::value(const SpecPlaceResolution& r,
                                     const std::string& path) {
  if (r.kind == kSpecPlaceKindFormField)
    return formValue(path, r.field());
  if (r.kind == kSpecPlaceKindContent)
    return contentValue(path);
  if (r.kind == kSpecPlaceKindHeadline)
    return headlineValue(path);
  if (r.kind == kSpecPlaceKindSectionId && isItem(path))
    return itemId(path);
  return "";
}

std::vector<std::string>
SpecLinkValidator::expand(const std::string& pattern) const {
  return specExpandPattern(*doc_, pattern);
}

std::optional<SpecPlaceResolution>
SpecLinkValidator::at(const std::string& place,
                      const std::string& anchor) const {
  return specResolvePlaceAt(refl_, place, anchor);
}

std::optional<SpecPlaceResolution>
SpecLinkValidator::global(const std::string& place, const std::string& root,
                          const std::string& anchor) const {
  return specResolveLinkPlace(refl_, doc_, place, root, anchor);
}

std::vector<std::string>
SpecLinkValidator::ownValues(const std::string& row, const std::string& field) {
  if (!formsByOwner_) {
    std::unordered_map<std::string, std::vector<std::string>> byOwner;
    for (const std::string& p : doc_->formPaths()) {
      const std::size_t slash = p.rfind('/');
      if (slash == std::string::npos || slash == 0)
        continue;
      byOwner[p.substr(0, slash)].push_back(p);
    }
    formsByOwner_ = std::move(byOwner);
  }
  std::vector<std::string> forms;
  auto it = formsByOwner_->find(row);
  if (it != formsByOwner_->end())
    forms = it->second;
  std::vector<std::string> out;
  for (const std::string& p : forms) {
    if (doc_->formFieldOpt(p, field) != nullptr)
      out.push_back(formValue(p, field));
  }
  return out;
}

bool SpecLinkValidator::passes(const std::optional<std::string>& where,
                               const std::string& row) {
  if (!where || where->empty())
    return true;
  const std::optional<SpecPlaceFilter> f = SpecPlaceFilter::tryParse(*where);
  if (!f || f->field.empty())
    return true;
  return f->matches(ownValues(row, f->field));
}

std::optional<std::string>
SpecLinkValidator::nearestItem(const std::string& path) {
  std::string p = path;
  while (true) {
    if (isItem(p))
      return p;
    const std::size_t slash = p.rfind('/');
    if (slash == std::string::npos)
      return std::nullopt;
    p.resize(slash);
  }
}

/* ---- @DerivedFrom and derivedFrom: --------------------------------------- */

void SpecLinkValidator::checkDerivations(
    const std::vector<Instance>& instances) {
  std::vector<Scalar> scalar;
  for (const Instance& i : instances) {
    for (const SpecField& f : i.cls->fields) {
      const std::string member = memberPath(i, f);
      if (std::optional<SpecDerivation> d = f.derivedFrom()) {
        if (f.kind == kSpecFieldKindList) {
          checkDerivedList(i, member, *d);
        } else if (f.kind == kSpecFieldKindContent) {
          scalar.push_back(
              Scalar{member, "", std::move(*d), i.path, i.root, nullptr});
        }
      }
      for (const FormFieldSpec& ff : f.formFields) {
        if (ff.derivedFrom) {
          scalar.push_back(
              Scalar{member, ff.name, *ff.derivedFrom, i.path, i.root, &ff});
        }
      }
    }
  }
  // Dependency order: every derivation is recomputed from the values the ones
  // before it gave, until nothing moves. DERIVE-ACYCLIC bounds the rounds by
  // the number of derivations.
  std::vector<std::optional<std::string>> expected(scalar.size());
  for (std::size_t round = 0; round <= scalar.size(); round++) {
    bool moved = false;
    for (std::size_t k = 0; k < scalar.size(); k++) {
      const Scalar& t = scalar[k];
      std::optional<std::string> v =
          derive(t.d, t.anchor, t.root, t.spec, t.path);
      // Dart's `expected[k] != value`: an absent key reads as null.
      if (expected[k] != v) {
        if (v)
          derived_[t.path + "#" + t.field] = *v;
        expected[k] = std::move(v);
        moved = true;
      }
    }
    if (!moved)
      break;
  }
  derived_.clear();
  for (std::size_t k = 0; k < scalar.size(); k++) {
    const Scalar& t = scalar[k];
    if (!expected[k])
      continue;
    const std::string& want = *expected[k];
    derivedValues[t.path + "#" + t.field] = want;
    if (t.d.kind == "lookup" && t.d.newest && !t.d.newest->empty())
      historyPlaces.insert(t.path + "#" + t.field);
    const std::string have =
        t.field.empty() ? contentValue(t.path) : formValue(t.path, t.field);
    if (checkUnbacked(t.d, t.anchor, t.root, t.spec, t.path, t.field, have,
                      want)) {
      continue;
    }
    const bool same = linkSameValue(have, want, t.spec);
    if (!same)
      fixes.push_back(SpecLinkFix::set(2, t.path, t.field, want));
    if (have.empty())
      continue; // not derived yet: derive-fields writes it
    if (!same) {
      const std::string what =
          t.field.empty() ? "the content" : "form field \"" + t.field + "\"";
      report(kSpecValidationCodeDerivedValueMismatch, t.path,
             what + " is derived (" + t.d.kind + " of " + t.d.source +
                 ") as \"" + want + "\", but holds \"" + have + "\"");
    }
  }
}

/* A stored reference list derived by `@DerivedFrom.rows` naming ids no source
 * row gives: reported as derivedValueUnbacked, the value left as it is, and
 * one source row proposed per id the registry knows — the derivation's
 * `where` value as its type, the id in the `take` place that refers to the
 * registry. Answers whether it was. */
bool SpecLinkValidator::checkUnbacked(
    const SpecDerivation& d, const std::string& anchor, const std::string& root,
    const FormFieldSpec* spec, const std::string& path,
    const std::string& field, const std::string& have,
    const std::string& want) {
  if (d.kind != "rows" || spec == nullptr || !spec->multiple)
    return false;
  if (spec->refersTo.empty())
    return false;
  // Ids the field's registry knows: prose or a dangling id is a plain
  // mismatch, which deriving replaces.
  const std::map<std::string, std::string> known = aliases(spec->refersTo).ids;
  const std::vector<std::string> wantIds = specLinkIds(want);
  const std::set<std::string> given(wantIds.begin(), wantIds.end());
  std::vector<std::string> unbacked;
  for (const std::string& id : specLinkIds(have)) {
    auto hit = known.find(id);
    if (hit != known.end() && hit->second == id && given.count(id) == 0) {
      unbacked.push_back(id);
    }
  }
  if (unbacked.empty())
    return false;
  if (!proposeUnbackedRows) {
    // An id a row of the baseline gave lost its row to the caller: it
    // follows the rows. Any other is kept, reported, no row proposed.
    std::set<std::string> released;
    if (baselineValues != nullptr) {
      auto before = baselineValues->find(path + "#" + field);
      if (before != baselineValues->end()) {
        for (const std::string& id : specLinkIds(before->second))
          released.insert(id);
      }
    }
    std::vector<std::string> kept;
    for (const std::string& id : unbacked) {
      if (released.count(id) == 0)
        kept.push_back(id);
    }
    if (kept.empty())
      return false;
    // The value as written, less the released ids, plus the ids a row gives
    // that it lacks.
    std::set<std::string> drop;
    for (const std::string& id : unbacked) {
      if (std::find(kept.begin(), kept.end(), id) == kept.end())
        drop.insert(id);
    }
    const std::vector<std::string> haveIds = specLinkIds(have);
    std::vector<std::string> valueIds;
    for (const std::string& id : haveIds) {
      if (drop.count(id) == 0)
        valueIds.push_back(id);
    }
    for (const std::string& id : wantIds) {
      if (std::find(haveIds.begin(), haveIds.end(), id) == haveIds.end()) {
        valueIds.push_back(id);
      }
    }
    const std::string value = join(valueIds, ", ");
    if (!linkSameValue(have, value, spec)) {
      fixes.push_back(SpecLinkFix::set(2, path, field, value));
    }
    report(
        kSpecValidationCodeDerivedValueUnbacked, path,
        (field.empty() ? std::string("the content")
                       : "form field \"" + field + "\"") +
            " is derived (rows of " + d.source +
            (d.where ? " where " + *d.where : std::string()) + "), but names " +
            join(kept, ", ") +
            ", which no row gives: add a row for each, or remove the id from "
            "the value");
    return true;
  }
  const std::optional<SpecPlaceFilter> where =
      d.where ? SpecPlaceFilter::tryParse(*d.where) : std::nullopt;
  report(kSpecValidationCodeDerivedValueUnbacked, path,
         (field.empty() ? std::string("the content")
                        : "form field \"" + field + "\"") +
             " is derived (rows of " + d.source +
             (d.where ? " where " + *d.where : std::string()) +
             "), but names " + join(unbacked, ", ") +
             ", which no row gives: add a row for each, or remove the id from "
             "the value");
  // The list the rows are items of, when the source is one list.
  const std::optional<SpecPlaceResolution> src = global(d.source, root, anchor);
  if (!src || src->path.size() < 2 ||
      src->path.compare(src->path.size() - 2, 2, "-*") != 0) {
    return true;
  }
  const std::string list = src->path.substr(0, src->path.size() - 2);
  if (list.find("-*") != std::string::npos)
    return true;
  const std::string probe = list + "-0";
  auto key = [&](const std::string& place) -> std::optional<std::string> {
    const std::optional<SpecPlaceResolution> r = at(place, probe);
    if (!r || !r->formField || r->path.rfind(probe + "/", 0) != 0) {
      return std::nullopt;
    }
    return r->path.substr(probe.size() + 1) + "#" + r->field();
  };
  std::optional<std::string> idKey;
  std::vector<std::string> registry;
  for (const std::string& t : d.take) {
    const std::optional<SpecPlaceResolution> r = at(t, probe);
    if (!r || !r->formField || r->formField->refersTo.empty())
      continue;
    idKey = key(t);
    registry = r->formField->refersTo;
    break;
  }
  if (!idKey)
    return true;
  std::optional<std::string> typeKey;
  if (where && !where->field.empty()) {
    typeKey = key(where->sectionId + "." + where->field);
    if (!typeKey)
      return true;
  }
  // With `key` and `by`, the rows belong to this element by their key field:
  // a proposed row carries this element's `by` value there, or it would back
  // nothing.
  const bool keyed = d.key.has_value() && d.by.has_value();
  const std::optional<std::string> byKey =
      keyed ? key(*d.key) : std::optional<std::string>();
  const std::string byValue = byKey ? placeValue(*d.by, anchor) : std::string();
  if (keyed && (!byKey || byValue.empty()))
    return true;
  const std::map<std::string, std::string> rowIds = aliases(registry).ids;
  for (const std::string& id : unbacked) {
    auto hit = rowIds.find(id);
    // not an id the row's field takes
    if (hit == rowIds.end() || hit->second != id)
      continue;
    SpecLinkFix fix = SpecLinkFix::addRow(1, list, {});
    fix.putValue(*idKey, id);
    if (typeKey)
      fix.putValue(*typeKey, where->values.front());
    if (byKey)
      fix.putValue(*byKey, byValue);
    // The row's signature: the list, then `key=value` in key order (fix.values
    // is a sorted map).
    std::string signature = list;
    for (const auto& [k, val] : fix.values) {
      signature += '\0';
      signature += k + "=" + val;
    }
    if (!proposedRows_.insert(signature).second)
      continue;
    fixes.push_back(std::move(fix));
  }
  return true;
}

std::optional<std::vector<std::string>>
SpecLinkValidator::rows(const SpecDerivation& d, const std::string& anchor,
                        const std::string& root) {
  const std::optional<SpecPlaceResolution> src = global(d.source, root, anchor);
  if (!src)
    return std::nullopt;
  const bool keyBy = d.key && !d.key->empty() && d.by && !d.by->empty();
  const std::string byValue = keyBy ? placeValue(*d.by, anchor) : std::string();
  std::vector<std::string> out;
  for (const std::string& row : expand(src->path)) {
    if (!passes(d.where, row))
      continue;
    if (keyBy && placeValue(*d.key, row) != byValue)
      continue;
    out.push_back(row);
  }
  return out;
}

std::string SpecLinkValidator::placeValue(const std::string& place,
                                          const std::string& anchor) {
  const std::optional<SpecPlaceResolution> r = at(place, anchor);
  if (!r)
    return "";
  const std::vector<std::string> paths = expand(r->path);
  if (paths.size() != 1)
    return "";
  return value(*r, paths[0]);
}

std::optional<std::string>
SpecLinkValidator::derive(const SpecDerivation& d, const std::string& anchor,
                          const std::string& root, const FormFieldSpec* spec,
                          const std::string& targetPath) {
  if (d.kind == "copy") {
    const std::optional<SpecPlaceResolution> src =
        global(d.source, root, anchor);
    if (!src)
      return std::nullopt;
    const std::vector<std::string> paths = expand(src->path);
    if (paths.size() != 1)
      return std::nullopt;
    return value(*src, paths[0]);
  }
  if (d.kind == "rows") {
    const std::optional<std::vector<std::string>> rs = rows(d, anchor, root);
    if (!rs)
      return std::nullopt;
    if (spec != nullptr && spec->multiple) {
      std::vector<std::string> out;
      for (const std::string& row : *rs) {
        for (const std::string& t : d.take) {
          for (std::string& id : specLinkIds(placeValue(t, row))) {
            out.push_back(std::move(id));
          }
        }
      }
      return join(out, ", ");
    }
    std::vector<std::string> lines;
    for (const std::string& row : *rs) {
      std::vector<std::string> vals;
      for (const std::string& t : d.take)
        vals.push_back(placeValue(t, row));
      std::string line = joinNonEmpty(vals, " — ");
      if (!line.empty())
        lines.push_back(std::move(line));
    }
    return join(lines, "\n");
  }
  if (d.kind == "lookup") {
    const std::optional<std::vector<std::string>> rs = rows(d, anchor, root);
    if (!rs)
      return std::nullopt;
    const bool keyBy = d.key && !d.key->empty() && d.by && !d.by->empty();
    const bool newest = d.newest && !d.newest->empty();
    if (keyBy && (newest ? rs->empty() : rs->size() != 1)) {
      const std::string by = placeValue(*d.by, anchor);
      report(kSpecValidationCodeDerivedLookupMiss, targetPath,
             "the lookup in " + d.source + " by " + *d.key + " = \"" + by +
                 "\" finds " + std::to_string(rs->size()) + " rows, not one");
      return std::nullopt;
    }
    if (rs->empty())
      return std::string();
    // With `newest`, the row holding the highest version (a tie: the later
    // one); else the last row.
    std::string row = rs->back();
    if (newest) {
      std::string best = placeValue(*d.newest, row);
      for (auto r = rs->rbegin(); r != rs->rend(); ++r) {
        std::string v = placeValue(*d.newest, *r);
        if (specCompareVersions(v, best) > 0) {
          row = *r;
          best = std::move(v);
        }
      }
    }
    std::vector<std::string> vals;
    for (const std::string& t : d.take)
      vals.push_back(placeValue(t, row));
    return joinNonEmpty(vals, " — ");
  }
  return std::nullopt;
}

void SpecLinkValidator::checkDerivedList(const Instance& i,
                                         const std::string& listPath,
                                         const SpecDerivation& d) {
  if (d.kind != "rows" || d.map.empty())
    return;
  const std::vector<std::string> elements = doc_->listItems(listPath);
  const std::optional<std::vector<std::string>> rs = rows(d, i.path, i.root);
  if (!rs)
    return; // the source is not in this document
  auto tuple = [&](const std::string& at, bool byValue) {
    std::map<std::string, std::string> t;
    for (const auto& [k, val] : d.map) {
      t[k] = placeValue(byValue ? val : k, at);
    }
    return t;
  };
  std::vector<std::map<std::string, std::string>> wanted;
  for (const std::string& row : *rs)
    wanted.push_back(tuple(row, true));
  std::vector<std::map<std::string, std::string>> current;
  for (const std::string& el : elements)
    current.push_back(tuple(el, false));
  auto key = [&](const std::map<std::string, std::string>& t) {
    std::vector<std::string> parts;
    for (const auto& kv : d.map) {
      auto it = t.find(kv.first);
      parts.push_back(it == t.end() ? std::string("null") : it->second);
    }
    return join(parts, " | ");
  };
  auto sortedKeys =
      [&](const std::vector<std::map<std::string, std::string>>& ts) {
        std::vector<std::string> out;
        for (const auto& t : ts)
          out.push_back(key(t));
        std::sort(out.begin(), out.end());
        return out;
      };
  const std::vector<std::string> want = sortedKeys(wanted);
  const std::vector<std::string> have = sortedKeys(current);
  if (want != have) {
    SpecLinkFix fix = SpecLinkFix::list(listPath, wanted);
    for (const auto& kv : d.map) {
      if (std::find(fix.tupleKeys.begin(), fix.tupleKeys.end(), kv.first) ==
          fix.tupleKeys.end()) {
        fix.tupleKeys.push_back(kv.first);
      }
    }
    fixes.push_back(std::move(fix));
  }
  if (elements.empty())
    return; // not derived yet
  // Item by item: each row's item, each item's row; an element stays with its
  // own subsections whatever the derivation does to the others.
  auto show = [&](const std::map<std::string, std::string>& t) {
    std::vector<std::string> parts;
    for (const auto& kv : d.map) {
      auto it = t.find(kv.first);
      parts.push_back(kv.first + " = \"" +
                      (it == t.end() ? std::string() : it->second) + "\"");
    }
    return join(parts, ", ");
  };
  const std::string where = d.where ? " where " + *d.where : std::string();
  std::vector<std::string> currentKeys;
  for (const auto& t : current)
    currentKeys.push_back(key(t));
  std::vector<bool> taken(elements.size(), false);
  for (std::size_t r = 0; r < rs->size(); r++) {
    const std::string k = key(wanted[r]);
    std::size_t hit = elements.size();
    for (std::size_t e = 0; e < elements.size(); e++) {
      if (!taken[e] && currentKeys[e] == k) {
        hit = e;
        break;
      }
    }
    if (hit < elements.size()) {
      taken[hit] = true;
      continue;
    }
    report(kSpecValidationCodeDerivedItemMissing, listPath,
           "the list is derived (rows of " + d.source + where + "), and " +
               (*rs)[r] + " gives an item [" + show(wanted[r]) +
               "] it does not hold");
  }
  for (std::size_t e = 0; e < elements.size(); e++) {
    if (taken[e])
      continue;
    // An item holding none of the mapped values is not derived yet (an item
    // proposed under review reads empty until it is accepted).
    bool allEmpty = true;
    for (const auto& kv : current[e]) {
      if (!kv.second.empty())
        allEmpty = false;
    }
    if (allEmpty)
      continue;
    report(kSpecValidationCodeDerivedItemUnbacked, elements[e],
           "the list is derived (rows of " + d.source + where +
               "), but no row gives this item [" + show(current[e]) +
               "]: add the row it stands for, or remove the item");
  }
}

/* ---- @SummaryOf and summaryOf: ------------------------------------------- */

// The detail elements of a summary at [anchor] (its list or form): item path
// and id. The detail list is the one of the summary's own instance: every list
// item the detail's place shares with [anchor]'s path is bound to [anchor]'s
// item, so a summary inside a repeated parent is held to that parent's details
// alone, not to every instance in the document.
std::optional<std::vector<std::pair<std::string, std::string>>>
SpecLinkValidator::detailElements(const SpecSummaryOf& s,
                                  const std::string& root,
                                  const std::string& anchor) {
  const std::optional<SpecPlaceResolution> r = global(s.detail, root, root);
  if (!r || r->kind != kSpecPlaceKindList)
    return std::nullopt;
  std::vector<std::pair<std::string, std::string>> out;
  std::set<std::string> seen;
  for (const std::string& lst : expand(bindToInstance(r->path, anchor))) {
    for (const std::string& item : doc_->listItems(lst)) {
      if (!seen.insert(item).second)
        continue;
      out.emplace_back(item, itemId(item));
    }
  }
  return out;
}

void SpecLinkValidator::checkSummary(const Instance& i, const SpecField& f) {
  const std::optional<SpecSummaryOf> s = f.summaryOf();
  if (!s || s->document || f.kind != kSpecFieldKindList)
    return;
  const auto detail = detailElements(*s, i.root, memberPath(i, f));
  if (!detail)
    return;
  std::unordered_map<std::string, std::string> byId;
  for (const auto& [item, id] : *detail)
    byId[id] = item;
  std::unordered_map<std::string, std::string> named;
  for (const std::string& el : doc_->listItems(memberPath(i, f))) {
    const std::vector<std::string> ids =
        s->match ? specLinkIds(placeValue(*s->match, el))
                 : std::vector<std::string>{itemId(el)};
    for (const std::string& id : ids) {
      auto target = byId.find(id);
      if (target == byId.end()) {
        report(kSpecValidationCodeSummaryNotInDetail, el,
               "the summary row names " + id + ", which is no element of " +
                   s->detail);
        continue;
      }
      auto first = named.find(id);
      if (first != named.end()) {
        report(kSpecValidationCodeSummaryDuplicate, el,
               "the summary row names " + id + ", which " + first->second +
                   " names already");
        continue;
      }
      named[id] = el;
      checkRepeats(*s, el, target->second);
    }
  }
  if (s->relation == "equal") {
    for (const auto& [item, id] : *detail) {
      if (named.count(id) == 0) {
        report(kSpecValidationCodeDetailNotInSummary, item,
               "the detail element " + id +
                   " is named by no row of the summary " + memberPath(i, f) +
                   " (relation: equal)");
      }
    }
  }
}

void SpecLinkValidator::checkRepeats(const SpecSummaryOf& s,
                                     const std::string& row,
                                     const std::string& detail) {
  for (const auto& [mineAt, theirsAt] : s.repeats) {
    const std::optional<SpecPlaceResolution> mine = at(mineAt, row);
    const std::optional<SpecPlaceResolution> theirs = at(theirsAt, detail);
    if (!mine || !theirs)
      continue;
    const std::vector<std::string> mp = expand(mine->path);
    const std::vector<std::string> tp = expand(theirs->path);
    if (mp.size() != 1 || tp.size() != 1)
      continue;
    const std::string have = value(*mine, mp[0]);
    const std::string want = value(*theirs, tp[0]);
    if (have != want) {
      fixes.push_back(SpecLinkFix::set(2, mp[0], specLinkFieldOf(*mine), want));
    }
    if (have.empty())
      continue; // not repeated yet: derive-fields writes it
    if (have != want) {
      report(kSpecValidationCodeDerivedValueMismatch, mp[0],
             mineAt + " repeats " + theirsAt + " of " + detail + " as \"" +
                 have + "\", but the detail element holds \"" + want + "\"");
    }
  }
}

void SpecLinkValidator::checkFieldSummary(const Instance& i,
                                          const std::string& form,
                                          const FormFieldSpec& ff,
                                          const SpecSummaryOf& s) {
  if (s.document || doc_->formFieldOpt(form, ff.name) == nullptr)
    return;
  const auto detail = detailElements(s, i.root, form);
  if (!detail)
    return;
  std::set<std::string> known;
  for (const auto& kv : *detail)
    known.insert(kv.second);
  std::set<std::string> seen;
  for (const std::string& id : specLinkIds(formValue(form, ff.name))) {
    if (known.count(id) == 0) {
      report(kSpecValidationCodeSummaryNotInDetail, form,
             "form field \"" + ff.name + "\" names " + id +
                 ", which is no element of " + s.detail);
    } else if (seen.count(id) != 0) {
      report(kSpecValidationCodeSummaryDuplicate, form,
             "form field \"" + ff.name + "\" names " + id + " twice");
    } else {
      seen.insert(id);
    }
  }
  if (s.relation == "equal") {
    for (const auto& [item, id] : *detail) {
      if (seen.count(id) == 0) {
        report(kSpecValidationCodeDetailNotInSummary, item,
               "the detail element " + id + " is not named in \"" + ff.name +
                   "\" of " + form + " (relation: equal)");
      }
    }
  }
}

/* ---- inverseOf: ---------------------------------------------------------- */

std::map<std::string, std::string>
SpecLinkValidator::entries(const std::vector<std::string>& refersTo) {
  const std::string key = join(refersTo, ",");
  auto hit = entriesCache_.find(key);
  if (hit != entriesCache_.end())
    return hit->second;
  std::map<std::string, std::string> out;
  for (const std::string& lst : doc_->listPaths()) {
    for (const std::string& item : doc_->listItems(lst)) {
      const std::optional<SpecResolution> r = refl_.resolve(item);
      if (!r || r->targetClass == nullptr)
        continue;
      const std::string id = r->targetClass->sectionId;
      for (const std::string& t : refersTo) {
        const std::size_t dot = t.find('.');
        if ((dot == std::string::npos ? t : t.substr(0, dot)) != id)
          continue;
        const std::optional<std::string> name = identity(item, t);
        if (name && !name->empty() && out.find(*name) == out.end()) {
          out[*name] = item;
        }
      }
    }
  }
  entriesCache_[key] = out;
  return out;
}

const SpecLinkValidator::Aliases&
SpecLinkValidator::aliases(const std::vector<std::string>& refersTo) {
  const std::string key = join(refersTo, ",");
  auto hit = aliasesCache_.find(key);
  if (hit != aliasesCache_.end())
    return hit->second;
  const std::map<std::string, std::string> all = entries(refersTo);
  Aliases out;
  for (const auto& kv : all)
    out.ids[kv.first] = kv.first;
  std::map<std::string, std::set<std::string>> byNumber;
  for (const auto& [id, item] : all) {
    const std::optional<std::string> number =
        linkHeadlineNumber(headlineValue(item));
    if (!number)
      continue;
    byNumber[*number].insert(id);
    out.prefixes.insert(number->substr(0, number->rfind('-')));
  }
  for (const auto& [number, owners] : byNumber) {
    if (owners.size() == 1 && out.ids.count(number) == 0) {
      out.ids[number] = *owners.begin();
    }
  }
  return aliasesCache_.emplace(key, std::move(out)).first->second;
}

const std::map<std::string, std::string>&
SpecLinkValidator::refEntries(const std::vector<std::string>& refersTo) {
  const std::string key = join(refersTo, ",");
  auto hit = refEntriesCache_.find(key);
  if (hit != refEntriesCache_.end())
    return hit->second;
  std::map<std::string, std::string> out = entries(refersTo);
  std::vector<std::string> bySectionId;
  const std::string slot = std::string(".") + kSectionIdSlot;
  for (const std::string& t : refersTo) {
    if (t.size() >= slot.size() &&
        t.compare(t.size() - slot.size(), slot.size(), slot) == 0) {
      bySectionId.push_back(t);
    }
  }
  if (!bySectionId.empty()) {
    const std::map<std::string, std::string> idEntries = entries(bySectionId);
    std::map<std::string, std::string> headlines;
    for (const auto& [id, item] : idEntries) {
      // Read as the other values are, without reporting a pending mark: the
      // headline is only a name here.
      const std::string* raw = doc_->headlineOpt(item);
      headlines[id] = trimmed(
          applyInlineMarksText(raw != nullptr ? *raw : "", readProposed));
    }
    std::map<std::string, std::string> named;
    for (const auto& [name, id] : specReferenceAliases(headlines)) {
      auto entry = idEntries.find(id);
      if (out.count(name) == 0 && entry != idEntries.end())
        named[name] = entry->second;
    }
    out.insert(named.begin(), named.end());
  }
  return refEntriesCache_.emplace(key, std::move(out)).first->second;
}

bool SpecLinkValidator::namesEntry(const std::string& value,
                                   const std::vector<std::string>& refersTo,
                                   const std::string& item,
                                   const std::string& id) {
  const std::map<std::string, std::string>& ents = refEntries(refersTo);
  for (const std::string& x : specLinkIds(value)) {
    if (x == id)
      return true;
    auto it = ents.find(x);
    if (it != ents.end() && it->second == item)
      return true;
  }
  return false;
}

std::optional<std::string>
SpecLinkValidator::identity(const std::string& item,
                            const std::string& target) {
  const std::size_t dot = target.find('.');
  const std::string name =
      dot == std::string::npos ? target : target.substr(dot + 1);
  if (name == kSectionIdSlot)
    return itemId(item);
  const std::vector<std::string> values = ownValues(item, name);
  if (values.empty())
    return std::nullopt;
  return values.front();
}

std::optional<std::string>
SpecLinkValidator::owner(const std::string& path,
                         const std::set<std::string>& classes) {
  std::optional<std::string> p = nearestItem(path);
  while (p) {
    const std::string cur = *p;
    const std::optional<SpecResolution> r = refl_.resolve(cur);
    if (r && r->targetClass != nullptr &&
        classes.count(r->targetClass->sectionId) != 0) {
      return cur;
    }
    const std::size_t slash = cur.rfind('/');
    if (slash == std::string::npos)
      return std::nullopt;
    p = nearestItem(cur.substr(0, slash));
  }
  return std::nullopt;
}

std::optional<std::string>
SpecLinkValidator::firstIdentity(const std::string& owner,
                                 const std::vector<std::string>& refersTo) {
  for (const std::string& t : refersTo) {
    std::optional<std::string> id = identity(owner, t);
    if (id)
      return id;
  }
  return std::nullopt;
}

void SpecLinkValidator::checkInverse(const std::string& form,
                                     const FormFieldSpec& ff,
                                     const SpecInverseOf& inv) {
  if (doc_->formFieldOpt(form, ff.name) == nullptr)
    return;
  const std::string val = formValue(form, ff.name);
  if (val.empty())
    return;
  const std::map<std::string, std::string> ents = refEntries(ff.refersTo);
  if (inv.symmetric()) {
    checkSymmetric(form, ff, inv, val, ents);
    return;
  }
  // The entry this field belongs to, as the other ends name it.
  for (const std::string& b : specLinkIds(val)) {
    auto bIt = ents.find(b);
    if (bIt == ents.end())
      continue; // a registry this document does not hold
    const std::string bPath = bIt->second;
    bool resolved = false;
    bool namesBack = false;
    std::optional<std::string> aId;
    std::optional<std::pair<std::string, std::string>> writable;
    for (const std::string& end : inv.fields) {
      const std::optional<SpecPlaceResolution> r = at(end, bPath);
      if (!r || !r->formField)
        continue;
      const std::vector<std::string> endRefers = r->formField->refersTo;
      const std::optional<std::string> own =
          owner(form, linkRegistryClasses(endRefers));
      if (!own)
        continue;
      if (inv.where && !inv.where->empty() && !passes(inv.where, *own))
        return;
      aId = firstIdentity(*own, endRefers);
      if (!aId)
        continue;
      resolved = true;
      const std::vector<std::string> ends = expand(r->path);
      // A single-reference end holding another id already is not written: a
      // second id would break it (`multipleReferences`); the missing inverse
      // is left for the agent.
      if (!writable && !ends.empty() &&
          (r->formField->multiple ||
           formValue(ends.front(), r->field()).empty())) {
        writable.emplace(ends.front(), r->field());
      }
      for (const std::string& p : ends) {
        if (namesEntry(formValue(p, r->field()), endRefers, *own, *aId))
          namesBack = true;
      }
    }
    if (resolved && !namesBack) {
      if (writable && aId) {
        fixes.push_back(
            SpecLinkFix::append(writable->first, writable->second, *aId));
      }
      report(kSpecValidationCodeInverseMissing, form,
             "form field \"" + ff.name + "\" names " + b + ", but " + b +
                 " does not name " + aId.value_or("") + " back (" +
                 join(inv.fields, ", ") + ")");
    }
  }
}

void SpecLinkValidator::checkSymmetric(
    const std::string& form, const FormFieldSpec& ff, const SpecInverseOf& inv,
    const std::string& val, const std::map<std::string, std::string>& ents) {
  const std::optional<std::string> row = nearestItem(form);
  if (!row)
    return;
  if (!passes(inv.where, *row))
    return;
  const std::optional<std::string> a =
      owner(parentOf(*row), linkRegistryClasses(ff.refersTo));
  if (!a)
    return;
  const std::optional<std::string> aId = firstIdentity(*a, ff.refersTo);
  if (!aId)
    return;
  std::string filterField;
  if (inv.where && !inv.where->empty()) {
    if (std::optional<SpecPlaceFilter> f =
            SpecPlaceFilter::tryParse(*inv.where)) {
      filterField = f->field;
    }
  }
  std::set<std::string> whereValues;
  if (!filterField.empty()) {
    for (std::string& v : ownValues(*row, filterField))
      whereValues.insert(std::move(v));
  }

  // The same place beneath the named entry, every row of it.
  auto generalise = [](const std::string& s) {
    const std::size_t dash = s.rfind('-');
    if (dash != std::string::npos && dash > 0 &&
        isIntText(trimmed(s.substr(dash + 1)))) {
      return s.substr(0, dash) + "-*";
    }
    return s;
  };
  std::vector<std::string> relSegs = splitOn(tailFrom(form, a->size()), '/');
  for (std::string& seg : relSegs)
    seg = generalise(seg);
  const std::string rel = join(relSegs, "/");
  for (const std::string& b : specLinkIds(val)) {
    auto bIt = ents.find(b);
    if (bIt == ents.end() || bIt->second == *a)
      continue;
    const std::string bPath = bIt->second;
    bool counterpart = false;
    for (const std::string& p : expand(bPath + rel)) {
      if (isCounterpart(p, ff, inv, filterField, whereValues, *a, *aId)) {
        counterpart = true;
        break;
      }
    }
    if (counterpart)
      continue;
    const std::size_t star = rel.find("-*");
    if (star != std::string::npos && star > 0) {
      const std::string lst = bPath + rel.substr(0, star);
      const std::string below =
          star + 3 <= rel.size() ? rel.substr(star + 3) : "";
      SpecLinkFix fix = SpecLinkFix::addRow(1, lst, {});
      fix.putValue(below + "#" + ff.name, *aId);
      if (!filterField.empty()) {
        for (const std::string& p : ownForms(*row)) {
          if (doc_->formFieldOpt(p, filterField) != nullptr) {
            const std::string v = formValue(p, filterField);
            fix.putValue(p.substr(row->size() + 1) + "#" + filterField, v);
          }
        }
      }
      fixes.push_back(std::move(fix));
    }
    const std::string suffix =
        inv.where && !inv.where->empty() ? " (" + *inv.where + ")" : "";
    report(kSpecValidationCodeInverseMissing, form,
           "the row names " + b + ", but " + b + " holds no row naming " +
               *aId + " back" + suffix);
  }
}

bool SpecLinkValidator::isCounterpart(
    const std::string& p, const FormFieldSpec& ff, const SpecInverseOf& inv,
    const std::string& filterField, const std::set<std::string>& whereValues,
    const std::string& a, const std::string& aId) {
  const std::optional<std::string> r = nearestItem(p);
  if (!r)
    return false;
  if (!passes(inv.where, *r))
    return false;
  if (!filterField.empty()) {
    const std::vector<std::string> ownList = ownValues(*r, filterField);
    const std::set<std::string> own(ownList.begin(), ownList.end());
    for (const std::string& x : whereValues) {
      if (own.count(x) == 0)
        return false;
    }
  }
  return namesEntry(formValue(p, ff.name), ff.refersTo, a, aId);
}

/* ---- @ExtractsLinks and the link rows ------------------------------------ */

void SpecLinkValidator::checkExtracts(const Instance& i, const SpecField& f) {
  const std::vector<SpecExtractsLinks> all = f.extractsLinks();
  if (all.empty() || f.kind != kSpecFieldKindList)
    return;
  const std::string listPath = memberPath(i, f);
  const std::vector<std::string> rws = doc_->listItems(listPath);
  std::optional<std::string> own;
  if (const std::optional<std::string> element = nearestItem(i.path)) {
    own = itemId(*element);
  }

  // A link row holding no value at all (what accepting the marked removal of a
  // row leaves) is removed.
  for (const std::string& row : rws) {
    if (!holdsValue(row))
      fixes.push_back(SpecLinkFix::removeRow(row, true));
  }

  // The ids each row names, and its type (the values `set` writes).
  std::set<std::string> setKeySet;
  for (const SpecExtractsLinks& e : all) {
    for (const auto& kv : e.set)
      setKeySet.insert(kv.first);
  }
  const std::vector<std::string> setKeys(setKeySet.begin(), setKeySet.end());
  std::unordered_map<std::string, std::vector<std::string>> named;
  std::unordered_map<std::string, std::string> seen;
  std::set<std::string> rowed;
  for (const std::string& row : rws) {
    std::vector<std::string> unique;
    for (const SpecExtractsLinks& e : all) {
      const std::optional<SpecPlaceResolution> r = at(e.ref, row);
      if (!r)
        continue;
      for (const std::string& p : expand(r->path)) {
        for (std::string& id : specLinkIds(value(*r, p))) {
          if (std::find(unique.begin(), unique.end(), id) == unique.end()) {
            unique.push_back(std::move(id));
          }
        }
      }
    }
    std::vector<std::string> types;
    for (const std::string& k : setKeys)
      types.push_back(placeValue(k, row));
    const std::string type = join(types, " | ");
    for (const std::string& id : unique) {
      rowed.insert(id);
      const std::string key = id + " // " + type;
      auto first = seen.find(key);
      if (first != seen.end()) {
        report(kSpecValidationCodeDuplicateLinkRow, row,
               "the row names " + id + " with the type \"" + type + "\", as " +
                   first->second + " does");
      } else {
        seen[key] = row;
      }
    }
    named[row] = std::move(unique);
  }

  auto withScope = [](const std::string& place) {
    return startsWith(place, "./") ? place : "./" + place;
  };
  for (const SpecExtractsLinks& e : all) {
    std::optional<std::vector<std::string>> refRefers;
    if (rws.empty()) {
      if (const FormFieldSpec* ff = refSpecFromModel(f, e.ref))
        refRefers = ff->refersTo;
    } else {
      const std::optional<SpecPlaceResolution> r = at(e.ref, rws.front());
      if (r && r->formField)
        refRefers = r->formField->refersTo;
    }
    if (!refRefers)
      continue;
    const Aliases& names = aliases(*refRefers);
    std::vector<std::string> found;
    for (const std::string& place : e.from) {
      const std::optional<SpecPlaceResolution> r = at(withScope(place), i.path);
      if (!r)
        continue;
      for (const std::string& path : expand(r->path)) {
        const std::string text = value(*r, path);
        for (std::string& id : linkIdsIn(text, names.ids)) {
          if ((!own || *own != id) &&
              std::find(found.begin(), found.end(), id) == found.end()) {
            found.push_back(std::move(id));
          }
        }
        for (const std::string& number :
             linkUnknownNumbersIn(text, names.ids, names.prefixes)) {
          report(kSpecValidationCodeDanglingReference, path,
                 number + " is named in " + place +
                     " as the number of an entry of " +
                     join(*refRefers, " / ") + ", but no entry carries it");
        }
      }
    }
    for (const std::string& id : found) {
      if (rowed.count(id) != 0)
        continue;
      if (e.mode == "generate") {
        SpecLinkFix fix = SpecLinkFix::addRow(1, listPath, {});
        const std::string anchor = listPath + "-0";
        SpecStringPairs writes{{e.ref, id}};
        writes.insert(writes.end(), e.set.begin(), e.set.end());
        for (const auto& [place, v] : writes) {
          const std::optional<SpecPlaceResolution> r = at(place, anchor);
          if (!r || !r->formField)
            continue;
          fix.putValue(tailFrom(r->path, anchor.size() + 1) + "#" + r->field(),
                       v);
        }
        fixes.push_back(std::move(fix));
      }
      const std::string warn =
          e.mode == "warn" ? " (warn: the agent adds it)" : "";
      report(kSpecValidationCodeExtractedLinkMissing, listPath,
             id + " is named in " + join(e.from, " / ") + " but has no row" +
                 warn);
    }
  }
  // A generated row: every `set` value of a generate-mode use matches.
  for (const SpecExtractsLinks& e : all) {
    if (e.mode != "generate")
      continue;
    std::set<std::string> mine;
    for (const std::string& place : e.from) {
      const std::optional<SpecPlaceResolution> r = at(withScope(place), i.path);
      if (!r)
        continue;
      std::map<std::string, std::string> ids;
      if (!rws.empty()) {
        const std::optional<SpecPlaceResolution> rr = at(e.ref, rws.front());
        if (rr && rr->formField)
          ids = aliases(rr->formField->refersTo).ids;
      }
      for (const std::string& path : expand(r->path)) {
        for (std::string& id : linkIdsIn(value(*r, path), ids)) {
          mine.insert(std::move(id));
        }
      }
    }
    for (const std::string& row : rws) {
      bool generated = true;
      for (const auto& [k, v] : e.set) {
        if (placeValue(k, row) != v) {
          generated = false;
          break;
        }
      }
      if (!generated)
        continue;
      auto ids = named.find(row);
      if (ids == named.end())
        continue;
      for (const std::string& id : ids->second) {
        if (mine.count(id) != 0)
          continue;
        fixes.push_back(SpecLinkFix::removeRow(row, false));
        report(kSpecValidationCodeExtractedLinkStale, row,
               "the generated row names " + id + ", which " +
                   join(e.from, " / ") + " no longer names");
      }
    }
  }
}

const FormFieldSpec*
SpecLinkValidator::refSpecFromModel(const SpecField& list,
                                    const std::string& ref) const {
  const SpecClass* el = model_->classNamed(list.elementType);
  if (el == nullptr)
    return nullptr;
  const std::size_t dot = ref.find('.');
  if (dot == std::string::npos)
    return nullptr;
  const std::string id = ref.substr(0, dot);
  const std::string name = ref.substr(dot + 1);
  for (const SpecField& f : el->fields) {
    const std::string& fid = f.name == "content" ? el->sectionId : f.sectionId;
    if (fid != id)
      continue;
    for (const FormFieldSpec& ff : f.formFields) {
      if (ff.name == name)
        return &ff;
    }
  }
  return nullptr;
}

/* ---- @SameAs ------------------------------------------------------------- */

std::vector<std::pair<std::string, std::string>>
SpecLinkValidator::sameAsPairs() const {
  std::vector<std::pair<std::string, std::string>> out;
  for (const SpecRoot& root : model_->roots) {
    if (!populated(SpecReflection::rootSegment(root)))
      continue;
    for (const SpecSameAsBinding& b : specSameAsBindings(refl_, root.type)) {
      if (b.holderPath.empty())
        continue;
      const std::vector<std::string> copies = expand(b.copyPath);
      const std::vector<std::string> holders = expand(b.holderPath);
      if (copies.size() != holders.size())
        continue;
      for (std::size_t k = 0; k < copies.size(); k++) {
        out.emplace_back(copies[k], holders[k]);
      }
    }
  }
  return out;
}

void SpecLinkValidator::checkSameAs(const std::string& rootType) {
  for (const SpecSameAsBinding& b : specSameAsBindings(refl_, rootType)) {
    if (b.holderPath.empty())
      continue;
    const std::vector<std::string> copies = expand(b.copyPath);
    const std::vector<std::string> holders = expand(b.holderPath);
    if (copies.size() != holders.size())
      continue;
    for (std::size_t k = 0; k < copies.size(); k++) {
      if (compareSubtrees(copies[k], holders[k])) {
        fixes.push_back(SpecLinkFix::copy(copies[k], holders[k]));
      }
    }
  }
}

std::map<std::string, SpecSubtreeValue>
SpecLinkValidator::subtree(const std::string& root) {
  const std::string prefix = root + "/";
  auto under = [&](const std::string& p) {
    return p == root || startsWith(p, prefix);
  };
  std::map<std::string, SpecSubtreeValue> out;
  auto put = [&](const std::string& k, const std::string& path, std::string v) {
    if (v.empty()) {
      out.erase(k);
    } else {
      out[k] = SpecSubtreeValue{path, std::move(v)};
    }
  };
  for (const std::string& p : doc_->contentPaths()) {
    if (!under(p))
      continue;
    const std::string k = "c:" + subtreeKey(root, p);
    put(k, p, contentValue(p));
  }
  for (const std::string& p : doc_->formPaths()) {
    if (!under(p))
      continue;
    for (const std::string& name : doc_->formFieldNames(p)) {
      const std::string k = "f:" + subtreeKey(root, p) + "#" + name;
      put(k, p, formValue(p, name));
    }
  }
  for (const std::string& p : doc_->headlinePaths()) {
    if (!under(p))
      continue;
    const std::string k = "h:" + subtreeKey(root, p);
    put(k, p, headlineValue(p));
  }
  for (const std::string& lst : doc_->listPaths()) {
    if (!under(lst))
      continue;
    for (const std::string& item : doc_->listItems(lst)) {
      const std::string k = "i:" + subtreeKey(root, item);
      put(k, item, itemId(item));
    }
  }
  return out;
}

std::string SpecLinkValidator::subtreeKey(const std::string& root,
                                          const std::string& path) {
  if (path == root)
    return "";
  const std::string rel = tailFrom(path, root.size() + 1);
  if (rel.empty())
    return "";
  std::vector<std::string> out;
  std::string at = root;
  for (const std::string& seg : splitOn(rel, '/')) {
    at += "/" + seg;
    if (isItem(at)) {
      const std::size_t dash = seg.rfind('-');
      const std::string base =
          dash == std::string::npos ? seg : seg.substr(0, dash);
      out.push_back(base + "[" + itemId(at) + "]");
    } else {
      out.push_back(seg);
    }
  }
  return join(out, "/");
}

bool SpecLinkValidator::compareSubtrees(const std::string& copy,
                                        const std::string& holder) {
  const std::map<std::string, SpecSubtreeValue> mine = subtree(copy);
  const std::map<std::string, SpecSubtreeValue> theirs = subtree(holder);
  std::set<std::string> keys;
  for (const auto& kv : mine)
    keys.insert(kv.first);
  for (const auto& kv : theirs)
    keys.insert(kv.first);
  // An element on one side only is one finding; its values are not compared.
  std::vector<std::string> oneSided;
  for (const std::string& k : keys) {
    if (startsWith(k, "i:") && (mine.count(k) != 0) != (theirs.count(k) != 0)) {
      oneSided.push_back(k.substr(2));
    }
  }
  auto beneath = [&](const std::string& k) {
    if (startsWith(k, "i:"))
      return false;
    const std::string body = k.substr(2);
    const std::string rel = body.substr(0, body.find('#'));
    for (const std::string& o : oneSided) {
      if (rel == o || startsWith(rel, o + "/"))
        return true;
    }
    return false;
  };
  bool differs = false;
  std::vector<std::pair<std::string, std::string>> findings;
  for (const std::string& k : keys) {
    auto ai = mine.find(k);
    auto bi = theirs.find(k);
    const SpecSubtreeValue* a = ai == mine.end() ? nullptr : &ai->second;
    const SpecSubtreeValue* b = bi == theirs.end() ? nullptr : &bi->second;
    const bool same = (a != nullptr && b != nullptr)
                          ? a->value == b->value
                          : (a == nullptr && b == nullptr);
    if (same || beneath(k))
      continue;
    differs = true;
    std::string what;
    if (startsWith(k, "i:")) {
      what = "element " + (a != nullptr   ? a->value
                           : b != nullptr ? b->value
                                          : "");
    } else if (startsWith(k, "h:")) {
      what = "the headline";
    } else if (startsWith(k, "c:")) {
      what = "the content";
    } else {
      const std::size_t hash = k.find('#');
      what = "form field \"" +
             (hash == std::string::npos ? k : k.substr(hash + 1)) + "\"";
    }
    findings.emplace_back(
        a != nullptr ? a->path : copy,
        "the copy of " + holder + " differs in " + what +
            ": the copy holds \"" + (a != nullptr ? a->value : "") +
            "\", the holder \"" + (b != nullptr ? b->value : "") + "\"" +
            (a == nullptr ? std::string()
                          : std::string("; deriveFields does not overwrite the "
                                        "copy, which may be ahead of its "
                                        "holder: carry the newer one over")));
  }
  for (const auto& [atPath, message] : findings) {
    report(kSpecValidationCodeSameAsMismatch, atPath, message);
  }
  return differs;
}

/* ---- helpers of the fixes ------------------------------------------------ */

std::vector<std::string>
SpecLinkValidator::ownForms(const std::string& row) const {
  const std::string prefix = row + "/";
  std::vector<std::string> out;
  for (const std::string& p : doc_->formPaths()) {
    if (startsWith(p, prefix) &&
        p.find('/', prefix.size()) == std::string::npos) {
      out.push_back(p);
    }
  }
  return out;
}

bool SpecLinkValidator::holdsValue(const std::string& path) {
  if (!valued_) {
    std::unordered_set<std::string> valued;
    auto up = [&](const std::string& p, bool own) {
      std::string cur = own ? p : parentOf(p);
      while (!cur.empty() && valued.count(cur) == 0) {
        valued.insert(cur);
        cur = parentOf(cur);
      }
    };
    for (const std::string& p : doc_->contentPaths()) {
      if (!trimmed(doc_->content(p)).empty())
        up(p, true);
    }
    for (const std::string& p : doc_->formPaths()) {
      for (const std::string& n : doc_->formFieldNames(p)) {
        if (!trimmed(doc_->formField(p, n)).empty()) {
          up(p, true);
          break;
        }
      }
    }
    for (const std::string& p : doc_->headlinePaths()) {
      if (!doc_->headline(p).empty())
        up(p, false);
    }
    for (const std::string& lst : doc_->listPaths()) {
      if (doc_->listItemCount(lst) != 0)
        up(lst, true);
    }
    valued_ = std::move(valued);
  }
  return valued_->count(path) != 0;
}

} // namespace som
