/* spec_document_set_check — the comparison behind syncReport (SpecSetCheck):
 * one pair's two sides, the links across two documents, pending marks and
 * the changes deriveFields would write or could not mark. A port of the
 * `SpecSetCheck` of the Rust `spec_document_set.rs` (the C
 * `spec_document_set_check.c`). */
#include <algorithm>
#include <map>
#include <set>
#include <unordered_map>
#include <unordered_set>

#include "spec_derive_fields.hpp"
#include "spec_document_set_internal.hpp"
#include "spec_links_validator.hpp"
#include "spec_prose_references_internal.hpp"
#include "spec_reference_aliases_internal.hpp"
#include "spec_reference_declarations_internal.hpp"
#include "spec_review_annotations.hpp"
#include "spec_section_id.hpp"

namespace som {

using namespace setdetail;

namespace {

/* Whether `path` is one of `prefixes` or beneath one. */
bool underAny(const std::string& path,
              const std::vector<std::string>& prefixes) {
  for (const std::string& p : prefixes) {
    if (underPath(path, p))
      return true;
  }
  return false;
}

/* The key with every item id dropped (`LIST[X]` -> `LIST[]`). */
std::string shapeOf(const std::string& key) {
  std::string out;
  std::size_t at = 0;
  while (true) {
    const std::size_t open = key.find('[', at);
    if (open == std::string::npos)
      break;
    const std::size_t close = key.find(']', open);
    if (close == std::string::npos)
      break;
    out += key.substr(at, open - at);
    out += "[]";
    at = close + 1;
  }
  out += key.substr(at);
  return out;
}

/* The distinct entries of `a` not in `b`, sorted. */
std::vector<std::string> sortedMinus(const std::vector<std::string>& a,
                                     const std::vector<std::string>& b) {
  std::set<std::string> out;
  for (const std::string& x : a) {
    if (!contains(b, x))
      out.insert(x);
  }
  return std::vector<std::string>(out.begin(), out.end());
}

std::string firstSegment(const std::string& t) {
  const std::size_t dot = t.find('.');
  return dot == std::string::npos ? t : t.substr(0, dot);
}

std::optional<std::string> nonEmpty(const std::string& s) {
  if (s.empty())
    return std::nullopt;
  return s;
}

// ---- how two values differ (tom_specs_model_rules.md §9.7) -----------------

/* The ASCII whitespace the comparison knows: space, tab, line feed, carriage
 * return, form feed, vertical tab. Every runtime reads the same six. */
bool valueIsAsciiSpace(char c) {
  return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f' ||
         c == '\v';
}

/* `s` with every run of ASCII whitespace one space and none at either end. */
std::string valueCollapsedWhitespace(const std::string& s) {
  std::string out;
  bool pending = false;
  for (char c : s) {
    if (valueIsAsciiSpace(c)) {
      pending = !out.empty();
    } else {
      if (pending)
        out.push_back(' ');
      pending = false;
      out.push_back(c);
    }
  }
  return out;
}

/* The paragraphs of `s`: the text between blank lines, a blank line being a
 * line feed, then only spaces, tabs, carriage returns, form feeds and vertical
 * tabs, then a line feed. */
std::vector<std::string> valueParagraphs(const std::string& s) {
  std::vector<std::string> out;
  std::size_t start = 0;
  std::size_t i = 0;
  while (i < s.size()) {
    if (s[i] == '\n') {
      std::size_t j = i + 1;
      while (j < s.size() && valueIsAsciiSpace(s[j]) && s[j] != '\n')
        j++;
      if (j < s.size() && s[j] == '\n') {
        out.push_back(s.substr(start, i - start));
        start = j + 1;
        i = j + 1;
        continue;
      }
    }
    i++;
  }
  out.push_back(s.substr(start));
  return out;
}

const std::string kValueLegacyPrefix = "_Extrapolated \xE2\x80\x94 see ";
const std::string kValueLegacySuffix = "._";

/* `s` with every Markdown link [text](target) replaced by its text. */
std::string valueLinkTexts(const std::string& s) {
  std::string out;
  std::size_t i = 0;
  while (i < s.size()) {
    if (s[i] == '[') {
      const std::size_t close = s.find(']', i + 1);
      if (close != std::string::npos && close + 1 < s.size() &&
          s[close + 1] == '(') {
        std::size_t k = close + 2;
        while (k < s.size() && s[k] != ')' && !valueIsAsciiSpace(s[k]))
          k++;
        if (k < s.size() && s[k] == ')') {
          out += s.substr(i + 1, close - (i + 1));
          i = k + 1;
          continue;
        }
      }
    }
    out.push_back(s[i]);
    i++;
  }
  return out;
}

/* `inner` split at every " > ", left to right, empty parts kept. */
std::vector<std::string> valueSplitPath(const std::string& inner) {
  std::vector<std::string> parts;
  std::size_t start = 0;
  for (;;) {
    const std::size_t at = inner.find(" > ", start);
    if (at == std::string::npos) {
      parts.push_back(inner.substr(start));
      return parts;
    }
    parts.push_back(inner.substr(start, at - start));
    start = at + 3;
  }
}

/* `s` with every code span whose content is a section path (two or more
 * non-empty parts without whitespace joined by " > ") replaced by the path's
 * last part; any other code span keeps its content. */
std::string valueSectionPathsToLast(const std::string& s) {
  std::string out;
  std::size_t i = 0;
  while (i < s.size()) {
    if (s[i] == '`') {
      const std::size_t close = s.find('`', i + 1);
      if (close != std::string::npos) {
        const std::string inner = s.substr(i + 1, close - (i + 1));
        const std::vector<std::string> parts = valueSplitPath(inner);
        bool isPath = parts.size() >= 2;
        for (const std::string& p : parts) {
          if (p.empty())
            isPath = false;
          for (char c : p) {
            if (valueIsAsciiSpace(c))
              isPath = false;
          }
        }
        out += isPath ? parts.back() : inner;
        i = close + 1;
        continue;
      }
    }
    out.push_back(s[i]);
    i++;
  }
  return out;
}

/* The words a value holds, in order, as the notation-only comparison reads
 * them (tom_specs_model_rules.md §9.7): the legacy provenance paragraph read as
 * its target, a link as its text, a section path as its last part, and a word
 * a maximal run of ASCII letters and digits and of bytes above 0x7F (the
 * characters above U+007F in UTF-8). */
std::vector<std::string> valueWords(const std::string& value) {
  std::string joined;
  bool first = true;
  for (const std::string& p : valueParagraphs(value)) {
    if (!first)
      joined += "\n\n";
    first = false;
    const std::string c = valueCollapsedWhitespace(p);
    if (c.size() > kValueLegacyPrefix.size() + kValueLegacySuffix.size() &&
        c.compare(0, kValueLegacyPrefix.size(), kValueLegacyPrefix) == 0 &&
        c.compare(c.size() - kValueLegacySuffix.size(),
                  kValueLegacySuffix.size(), kValueLegacySuffix) == 0) {
      joined += c.substr(kValueLegacyPrefix.size(),
                         c.size() - kValueLegacyPrefix.size() -
                             kValueLegacySuffix.size());
    } else {
      joined += p;
    }
  }
  const std::string text = valueSectionPathsToLast(valueLinkTexts(joined));
  std::vector<std::string> words;
  std::string current;
  for (char ch : text) {
    const unsigned char u = static_cast<unsigned char>(ch);
    const bool isWord = (u >= '0' && u <= '9') || (u >= 'A' && u <= 'Z') ||
                        (u >= 'a' && u <= 'z') || u > 0x7F;
    if (isWord) {
      current.push_back(ch);
    } else if (!current.empty()) {
      words.push_back(current);
      current.clear();
    }
  }
  if (!current.empty())
    words.push_back(current);
  return words;
}

/* How two differing values of a shared place differ: in whitespace only, in
 * notation only (the same words in the same order), or in content. */
/* Whether a value of `spec` is text: a content value or headline (no spec),
 * or a form field that is neither a number, a boolean nor an enum. */
bool valueIsText(const FormFieldSpec* spec) {
  if (spec == nullptr)
    return true;
  const std::string& t = spec->type;
  return spec->enumValues.empty() && t != "int" && t != "double" &&
         t != "num" && t != "bool";
}

SpecSyncCode valueDifference(const std::string& a, const std::string& b) {
  if (valueCollapsedWhitespace(a) == valueCollapsedWhitespace(b)) {
    return SpecSyncCode::SharedValueDiffersInWhitespace;
  }
  if (valueWords(a) == valueWords(b))
    return SpecSyncCode::SharedValueDiffersInNotation;
  return SpecSyncCode::SharedValueDiffers;
}

} // namespace

/* ---- SpecSetSide --------------------------------------------------------- */

void SpecSetSide::putItem(const std::string& key, const std::string& path) {
  if (items.count(key) == 0)
    itemKeys.push_back(key);
  items[key] = path;
}

const std::string* SpecSetSide::item(const std::string& key) const {
  auto it = items.find(key);
  return it == items.end() ? nullptr : &it->second;
}

const SpecSetValue* SpecSetSide::value(const std::string& key) const {
  auto it = values.find(key);
  return it == values.end() ? nullptr : &it->second;
}

/* ---- SpecSetCheck -------------------------------------------------------- */

SpecSetCheck::SpecSetCheck(const SpecDocumentSet& set)
    : set_(&set), refl_(set.model()) {}

void SpecSetCheck::add(std::size_t order, std::string key,
                       SpecSyncFinding finding, SpecSetSidePtr b,
                       SpecSetSidePtr d) {
  SpecSetFound f;
  f.order = order;
  f.key = std::move(key);
  f.finding = std::move(finding);
  f.b = std::move(b);
  f.d = std::move(d);
  out.push_back(std::move(f));
}

void SpecSetCheck::sortOut() {
  auto value = [](const SpecSyncFinding& f) {
    return f.blueprint.value ? *f.blueprint.value : f.detail.valueOr();
  };
  std::stable_sort(out.begin(), out.end(),
                   [&](const SpecSetFound& a, const SpecSetFound& b) {
                     if (a.order != b.order)
                       return a.order < b.order;
                     if (a.key != b.key)
                       return a.key < b.key;
                     if (a.finding.code != b.finding.code) {
                       return a.finding.code < b.finding.code;
                     }
                     return value(a.finding) < value(b.finding);
                   });
}

void SpecSetCheck::sortOutByCode() {
  std::stable_sort(out.begin(), out.end(),
                   [](const SpecSetFound& a, const SpecSetFound& b) {
                     if (a.order != b.order)
                       return a.order < b.order;
                     if (a.key != b.key)
                       return a.key < b.key;
                     return a.finding.code < b.finding.code;
                   });
}

std::string SpecSetCheck::rootSeg(const std::string& typeName) const {
  for (const SpecRoot& r : refl_.roots()) {
    if (r.type == typeName)
      return SpecReflection::rootSegment(r);
  }
  return "";
}

std::string SpecSetCheck::itemId(const SpecDocument& doc,
                                 const std::string& itemPath) {
  const auto key = std::make_pair(&doc, itemPath);
  auto it = itemIds_.find(key);
  if (it != itemIds_.end())
    return it->second;
  std::string hit = specSetEffectiveItemId(refl_, doc, itemPath);
  itemIds_[key] = hit;
  return hit;
}

bool SpecSetCheck::isItem(const std::string& path) {
  auto it = items_.find(path);
  if (it != items_.end())
    return it->second;
  // A scalar list's items are elements too, keyed by their effective id like a
  // complex list's (`LIST[ID]`).
  const std::optional<SpecResolution> r = refl_.resolve(path);
  const bool hit = r && (r->kind == kSpecNodeKindListItemComplex ||
                         r->kind == kSpecNodeKindListItemScalar);
  items_[path] = hit;
  return hit;
}

std::vector<std::string>
SpecSetCheck::expand(const SpecDocument& doc,
                     const std::string& pattern) const {
  return specExpandPattern(doc, pattern);
}

std::string SpecSetCheck::key(const SpecDocument& doc,
                              const std::string& anchor,
                              const std::string& path) {
  if (path == anchor)
    return "";
  std::vector<std::string> parts;
  std::string at = anchor;
  for (const std::string& seg : splitOn(path.substr(anchor.size() + 1), '/')) {
    at += "/" + seg;
    if (isItem(at)) {
      parts.push_back(listOfItem(seg) + "[" + itemId(doc, at) + "]");
    } else {
      parts.push_back(seg);
    }
  }
  return join(parts, "/");
}

std::string SpecSetCheck::anchorKey(const SpecDocument& doc,
                                    const std::string& path) {
  std::vector<std::string> parts;
  std::string at;
  for (const std::string& seg : splitOn(path, '/')) {
    at = at.empty() ? seg : at + "/" + seg;
    if (isItem(at))
      parts.push_back(itemId(doc, at));
  }
  return join(parts, "/");
}

SpecSetPlaces SpecSetCheck::places(const SpecDocument& doc,
                                   const std::vector<std::string>& texts,
                                   const std::string& anchor) const {
  SpecSetPlaces out;
  for (const std::string& text : texts) {
    const std::optional<SpecPlaceResolution> r =
        specResolvePlaceAt(refl_, text, anchor);
    if (!r)
      continue;
    for (const std::string& p : expand(doc, r->path)) {
      if (r->kind == kSpecPlaceKindFormField) {
        out.fields.insert(p + "#" + r->field());
      } else if (r->kind == kSpecPlaceKindHeadline) {
        out.headlines.insert(p);
      } else if (r->kind == kSpecPlaceKindSectionId) {
        // an id is no value of the pair
      } else {
        out.prefixes.push_back(p);
      }
    }
  }
  return out;
}

SpecSetSide SpecSetCheck::collect(
    const std::string& name, const SpecDocument& doc, const std::string& root,
    const std::string& anchor, const SpecSyncPair& pair,
    const std::vector<std::string>& nested, bool withLinkRows) {
  SpecSetSide side;
  side.name = name;
  side.root = root;
  side.anchor = anchor;
  const std::vector<std::string> detailOnly =
      pair.sync ? pair.sync->detailOnly : std::vector<std::string>();
  SpecSetPlaces skip = places(doc, detailOnly, anchor);
  if (sameAs_.count(root) == 0)
    sameAs_[root] = specSameAsBindings(refl_, root);
  std::vector<std::string> excluded = skip.prefixes;
  excluded.insert(excluded.end(), nested.begin(), nested.end());
  for (const SpecSameAsBinding& b : sameAs_[root]) {
    for (const std::string& p : expand(doc, b.copyPath))
      excluded.push_back(p);
  }
  auto under = [&](const std::string& p) { return underPath(p, anchor); };
  auto outside = [&](const std::string& p) {
    return p != anchor && underAny(p, excluded);
  };

  const std::vector<std::string> lists = doc.listPaths();
  // The values a summary row repeats are derived from its detail element
  // (`@SummaryOf` repeats): never shared, like every derived place.
  for (const std::string& lst : lists) {
    if (!under(lst))
      continue;
    const std::optional<SpecResolution> r = refl_.resolve(lst);
    if (!r || r->field == nullptr)
      continue;
    const std::optional<SpecSummaryOf> s = r->field->summaryOf();
    if (!s || s->repeats.empty())
      continue;
    std::vector<std::string> repeats;
    for (const SpecStringPair& rp : s->repeats)
      repeats.push_back(rp.first);
    for (const std::string& item : doc.listItems(lst)) {
      SpecSetPlaces rr = places(doc, repeats, item);
      excluded.insert(excluded.end(), rr.prefixes.begin(), rr.prefixes.end());
      skip.fields.insert(rr.fields.begin(), rr.fields.end());
      skip.headlines.insert(rr.headlines.begin(), rr.headlines.end());
    }
  }

  side.putItem("", anchor);
  for (const std::string& lst : lists) {
    if (!under(lst) || outside(lst))
      continue;
    const std::optional<SpecResolution> r = refl_.resolve(lst);
    // Derived lists are never shared; link rows are compared by the element
    // they name, across the pairs (compareLinkRows), and copied like any list
    // only where a pair is written whole (`withLinkRows`).
    if (r && r->field != nullptr &&
        (r->field->derivedFrom() ||
         (!withLinkRows && !r->field->extractsLinks().empty()))) {
      // A list's items are its siblings in the path (`<list>-<n>`), not
      // beneath it: each is left out with everything beneath it.
      excluded.push_back(lst);
      for (const std::string& item : doc.listItems(lst))
        excluded.push_back(item);
      continue;
    }
    for (const std::string& item : doc.listItems(lst)) {
      side.putItem(key(doc, anchor, item), item);
    }
  }
  for (const std::string& p : doc.contentPaths()) {
    if (!under(p) || outside(p))
      continue;
    const std::optional<SpecResolution> r = refl_.resolve(p);
    if (r && r->field != nullptr && r->field->derivedFrom())
      continue;
    const std::string raw = doc.content(p);
    SpecSetValue v;
    v.path = p;
    v.value = specSetReviewed(raw);
    v.pending = specSetIsPending(raw);
    side.values["c:" + key(doc, anchor, p)] = std::move(v);
  }
  for (const std::string& p : doc.formPaths()) {
    if (!under(p) || outside(p))
      continue;
    const std::optional<SpecResolution> r = refl_.resolve(p);
    const std::vector<FormFieldSpec>* specs =
        r && r->field != nullptr ? &r->field->formFields : nullptr;
    for (const std::string& fname : doc.formFieldNames(p)) {
      if (skip.fields.count(p + "#" + fname) != 0)
        continue;
      const FormFieldSpec* spec = nullptr;
      if (specs != nullptr) {
        for (const FormFieldSpec& ff : *specs) {
          if (ff.name == fname) {
            spec = &ff;
            break;
          }
        }
      }
      if (spec != nullptr && (spec->derivedFrom || !spec->countOf.empty() ||
                              !spec->productOf.empty() ||
                              (spec->rankOf && !spec->rankOf->empty()))) {
        continue;
      }
      const std::string raw = doc.formField(p, fname);
      SpecSetValue v;
      v.path = p;
      v.field = fname;
      v.value = specSetReviewed(raw);
      v.pending = specSetIsPending(raw);
      v.spec = spec;
      side.values["f:" + key(doc, anchor, p) + "#" + fname] = std::move(v);
    }
  }
  for (const std::string& p : doc.headlinePaths()) {
    if (!under(p) || outside(p) || skip.headlines.count(p) != 0)
      continue;
    const std::string raw = doc.headline(p);
    SpecSetValue v;
    v.path = p;
    v.field = kSpecHeadlineField;
    v.value = specSetReviewed(raw);
    v.pending = specSetIsPending(raw);
    side.values["h:" + key(doc, anchor, p)] = std::move(v);
  }
  return side;
}

std::string SpecSetCheck::pathOn(const SpecSetSide& side,
                                 const std::string& key) {
  if (key.empty())
    return side.anchor;
  std::string path = side.anchor;
  std::string prefix;
  for (const std::string& s : splitOn(key, '/')) {
    prefix = prefix.empty() ? s : prefix + "/" + s;
    const std::size_t bracket = s.find('[');
    if (bracket != std::string::npos && bracket > 0) {
      const std::string* item = side.item(prefix);
      if (item == nullptr)
        return path + "/" + s.substr(0, bracket);
      path = *item;
    } else {
      path += "/" + s;
    }
  }
  return path;
}

/* ---- link rows ------------------------------------------------------------
 */

namespace {

/* The byte length of the white space `s` starts with at `i` (the characters a
 * Dart `\s` matches), or 0. */
std::size_t wsLen(const std::string& s, std::size_t i) {
  auto u = [&](std::size_t k) -> unsigned char {
    return k < s.size() ? static_cast<unsigned char>(s[k]) : 0;
  };
  const unsigned char c0 = u(i);
  if (c0 == ' ' || (c0 >= 0x09 && c0 <= 0x0D))
    return 1;
  if (c0 == 0xC2 && u(i + 1) == 0xA0)
    return 2; // U+00A0
  if (c0 == 0xE1 && u(i + 1) == 0x9A && u(i + 2) == 0x80)
    return 3; // U+1680
  if (c0 == 0xE2 && u(i + 1) == 0x80) {
    const unsigned char c2 = u(i + 2);
    // U+2000-200A, U+2028, U+2029, U+202F
    if ((c2 >= 0x80 && c2 <= 0x8A) || c2 == 0xA8 || c2 == 0xA9 || c2 == 0xAF) {
      return 3;
    }
  }
  if (c0 == 0xE2 && u(i + 1) == 0x81 && u(i + 2) == 0x9F)
    return 3; // U+205F
  if (c0 == 0xE3 && u(i + 1) == 0x80 && u(i + 2) == 0x80)
    return 3; // U+3000
  if (c0 == 0xEF && u(i + 1) == 0xBB && u(i + 2) == 0xBF)
    return 3; // U+FEFF
  return 0;
}

/* `s` with every run of white space one space, trimmed. */
std::string normWs(const std::string& s) {
  std::string out;
  bool gap = false;
  std::size_t i = 0;
  while (i < s.size()) {
    const std::size_t n = wsLen(s, i);
    if (n > 0) {
      gap = true;
      i += n;
      continue;
    }
    if (gap && !out.empty())
      out += ' ';
    gap = false;
    out += s[i++];
  }
  return out;
}

/* The length of `s` in UTF-16 code units (a Dart string's length). */
std::size_t utf16Len(const std::string& s) {
  std::size_t n = 0;
  for (unsigned char c : s) {
    if ((c & 0xC0) != 0x80)
      n += c >= 0xF0 ? 2 : 1;
  }
  return n;
}

/* Whether the Blueprint's text `b` may give way to the Phase 3 text `d`
 * without losing detail: it is empty, `d` contains it, or it is no longer
 * than `d`. A leading label up to the first ` — ` (a row type written out in
 * prose, `Depends on — …`, which the Phase 3 row states as its type) is not
 * detail: the text after it is held to the same test. */
bool coveredBy(const std::string& b, const std::string& d) {
  const std::string x = normWs(b), y = normWs(d);
  auto covers = [&](const std::string& t) {
    return t.empty() || y.find(t) != std::string::npos ||
           utf16Len(t) <= utf16Len(y);
  };
  if (covers(x))
    return true;
  static const std::string kDash = " \xE2\x80\x94 ";
  const std::size_t dash = x.find(kDash);
  return dash != std::string::npos &&
         covers(normWs(x.substr(dash + kDash.size())));
}

/* The values of `p`, joined with '\n'. */
std::string valuesJoined(const SpecStringPairs& p) {
  std::string out;
  for (std::size_t i = 0; i < p.size(); i++) {
    if (i > 0)
      out += '\n';
    out += p[i].second;
  }
  return out;
}

const std::string* pairsGet(const SpecStringPairs& p, const std::string& key) {
  for (const SpecStringPair& kv : p) {
    if (kv.first == key)
      return &kv.second;
  }
  return nullptr;
}

void pairsPut(SpecStringPairs& p, const std::string& key,
              const std::string& value) {
  for (SpecStringPair& kv : p) {
    if (kv.first == key) {
      kv.second = value;
      return;
    }
  }
  p.emplace_back(key, value);
}

const char* const kArrow = " \xE2\x86\x92 ";

} // namespace

std::vector<SpecSetCheck::LinkRow> SpecSetCheck::linkRows(
    const std::string& name, const SpecDocument& doc, const std::string& root,
    const std::vector<const SpecSyncPair*>& pairs, bool blueprintSide) {
  std::vector<LinkRow> rows;
  for (const SpecSyncPair* pair : pairs) {
    const std::string& pattern =
        blueprintSide ? pair->blueprintAnchor : pair->detailAnchor;
    for (const std::string& anchor : expand(doc, pattern)) {
      const SpecSetPlaces skip = places(
          doc, pair->sync ? pair->sync->detailOnly : std::vector<std::string>(),
          anchor);
      for (const std::string& lst : doc.listPaths()) {
        if (!startsWith(lst, anchor + "/"))
          continue;
        if (underAny(lst, skip.prefixes))
          continue;
        const std::optional<SpecResolution> res = refl_.resolve(lst);
        if (!res || res->field == nullptr)
          continue;
        const std::vector<SpecExtractsLinks> uses = res->field->extractsLinks();
        if (uses.empty())
          continue;
        // The element the rows belong to: the nearest list item above.
        std::string owner = lst.substr(0, lst.rfind('/'));
        while (owner.find('/') != std::string::npos && !isItem(owner)) {
          owner = owner.substr(0, owner.rfind('/'));
        }
        if (!isItem(owner))
          continue;
        const std::string ownerId = itemId(doc, owner);
        std::vector<std::string> setKeys;
        for (const SpecExtractsLinks& e : uses) {
          for (const SpecStringPair& kv : e.set) {
            if (!contains(setKeys, kv.first))
              setKeys.push_back(kv.first);
          }
        }
        std::sort(setKeys.begin(), setKeys.end());
        for (const std::string& row : doc.listItems(lst)) {
          std::vector<std::string> refs;
          std::set<std::string> skipFields;
          for (const SpecExtractsLinks& e : uses) {
            const std::optional<SpecPlaceResolution> r =
                specResolvePlaceAt(refl_, e.ref, row);
            if (!r)
              continue;
            for (const std::string& p : expand(doc, r->path)) {
              skipFields.insert(p + "#" + r->field());
              for (std::string& id :
                   specLinkIds(specSetReviewed(doc.formField(p, r->field())))) {
                refs.push_back(std::move(id));
              }
            }
          }
          std::optional<std::string> typePath, typeField;
          std::vector<std::string> types;
          for (const std::string& k : setKeys) {
            const std::optional<SpecPlaceResolution> r =
                specResolvePlaceAt(refl_, k, row);
            if (!r)
              continue;
            if (!typePath)
              typePath = r->path;
            if (!typeField && r->formField)
              typeField = r->field();
            skipFields.insert(r->path + "#" + r->field());
            types.push_back(
                specSetReviewed(doc.formField(r->path, r->field())));
          }
          SpecStringPairs text, proposed;
          auto keep = [&](const std::string& key, const std::string& raw) {
            const std::string v = specSetReviewed(raw);
            if (!v.empty())
              pairsPut(text, key, v);
            const std::string w = trimmed(applyInlineMarksText(raw, true));
            if (!w.empty())
              pairsPut(proposed, key, w);
          };
          for (const std::string& p : doc.formPaths()) {
            if (p != row && !startsWith(p, row + "/"))
              continue;
            for (const std::string& f : doc.formFieldNames(p)) {
              if (skipFields.count(p + "#" + f) != 0)
                continue;
              keep(p.substr(row.size()) + "#" + f, doc.formField(p, f));
            }
          }
          for (const std::string& p : doc.contentPaths()) {
            if (p != row && !startsWith(p, row + "/"))
              continue;
            keep(p.substr(row.size()), doc.content(p));
          }
          std::vector<std::string> seen;
          for (const std::string& ref : refs) {
            if (contains(seen, ref))
              continue;
            seen.push_back(ref);
            LinkRow lr;
            lr.document = name;
            lr.root = root;
            lr.pair = pair->sectionId;
            lr.owner = ownerId;
            lr.ownerPath = owner;
            lr.listRel = lst.substr(owner.size() + 1);
            lr.path = row;
            lr.ref = ref;
            lr.type = join(types, " | ");
            lr.typePath = typePath;
            lr.typeField = typeField;
            lr.text = text;
            lr.proposed = proposed;
            rows.push_back(std::move(lr));
          }
        }
      }
    }
  }
  return rows;
}

std::optional<std::string> SpecSetCheck::ownerIn(const SpecDocument& doc,
                                                 const std::string& id) {
  for (const std::string& lst : doc.listPaths()) {
    for (const std::string& item : doc.listItems(lst)) {
      if (itemId(doc, item) == id)
        return item;
    }
  }
  return std::nullopt;
}

void SpecSetCheck::compareLinkRows(const std::set<std::string>* pairs,
                                   std::size_t order) {
  const SpecDocumentSet& set = *set_;
  const std::string& bpRoot = set.blueprintRoot();
  if (bpRoot.empty())
    return;
  const std::optional<std::string> bpName = set.nameOf(bpRoot);
  if (!bpName)
    return;
  const SpecDocument& bp = *set.get(*bpName);
  std::vector<std::string> detailRoots;
  for (const SpecSyncPair& p : set.pairs()) {
    if (!contains(detailRoots, p.detailRoot))
      detailRoots.push_back(p.detailRoot);
  }
  for (const std::string& dtRoot : detailRoots) {
    const std::optional<std::string> dtName = set.nameOf(dtRoot);
    if (!dtName)
      continue;
    const SpecDocument& dt = *set.get(*dtName);
    // A pair the Phase 3 document has not written is not compared.
    std::vector<const SpecSyncPair*> started;
    for (const SpecSyncPair& p : set.pairs()) {
      if (p.detailRoot != dtRoot)
        continue;
      for (const std::string& a : expand(dt, p.detailAnchor)) {
        if (dt.hasValuesUnder(a)) {
          started.push_back(&p);
          break;
        }
      }
    }
    const std::vector<LinkRow> b = linkRows(*bpName, bp, bpRoot, started, true);
    const std::vector<LinkRow> d =
        linkRows(*dtName, dt, dtRoot, started, false);
    if (b.empty() && d.empty())
      continue;
    compareRows(b, d, pairs, order, bp, *dtName, dtRoot);
  }
}

void SpecSetCheck::compareRows(const std::vector<LinkRow>& b,
                               const std::vector<LinkRow>& d,
                               const std::set<std::string>* pairs,
                               std::size_t order, const SpecDocument& bp,
                               const std::string& dtName,
                               const std::string& dtRoot) {
  auto end = [](const LinkRow& r) { return r.owner + '\x01' + r.ref; };
  auto converse = [](const LinkRow& r) { return r.ref + '\x01' + r.owner; };
  std::map<std::string, std::vector<const LinkRow*>> bAt, dAt;
  for (const LinkRow& r : b)
    bAt[end(r)].push_back(&r);
  for (const LinkRow& r : d)
    dAt[end(r)].push_back(&r);
  // Owner id -> its element path in the Blueprint, for a row to be added.
  std::unordered_map<std::string, std::string> bOwners;
  for (const LinkRow& r : b)
    bOwners[r.owner] = r.ownerPath;

  auto placeOf = [&](const LinkRow& r, const std::optional<std::string>& path,
                     const std::optional<std::string>& field,
                     const std::optional<std::string>& value) {
    SpecSyncPlace p;
    p.document = r.document;
    p.root = rootSeg(r.root);
    p.path = path ? *path : r.path;
    p.field = field ? *field : std::string();
    p.value = value;
    return p;
  };
  auto emitRow = [&](SpecSyncCode code, const std::string& pair,
                     std::string key, SpecSyncPlace blueprint,
                     SpecSyncPlace detail, SpecSyncResolution resolution,
                     std::string message) {
    if (pairs != nullptr && pairs->count(pair) == 0)
      return;
    SpecSyncFinding f;
    f.code = code;
    f.pair = pair;
    f.blueprint = std::move(blueprint);
    f.detail = std::move(detail);
    f.holder = SpecSyncHolder::Detail;
    f.resolution = resolution;
    f.message = std::move(message);
    add(order, std::move(key), std::move(f));
  };
  auto rowsAt = [](const std::map<std::string, std::vector<const LinkRow*>>& m,
                   const std::string& k) {
    auto it = m.find(k);
    return it == m.end() ? std::vector<const LinkRow*>() : it->second;
  };

  std::vector<const LinkRow*> unmatchedB, unmatchedD;
  std::set<std::string> ends;
  for (const auto& kv : bAt)
    ends.insert(kv.first);
  for (const auto& kv : dAt)
    ends.insert(kv.first);
  for (const std::string& k : ends) {
    std::vector<const LinkRow*> bl = rowsAt(bAt, k), dl = rowsAt(dAt, k);
    std::vector<std::pair<const LinkRow*, const LinkRow*>> matched;
    // The same type first, then the rest in order.
    for (const LinkRow* x : std::vector<const LinkRow*>(bl)) {
      auto y = std::find_if(dl.begin(), dl.end(), [&](const LinkRow* r) {
        return r->type == x->type;
      });
      if (y == dl.end())
        continue;
      matched.emplace_back(x, *y);
      bl.erase(std::find(bl.begin(), bl.end(), x));
      dl.erase(y);
    }
    // A row the Phase 3 document holds at the other end with its own type is
    // that converse, not a row of another type here.
    for (const LinkRow* x : std::vector<const LinkRow*>(bl)) {
      const std::vector<const LinkRow*> there = rowsAt(dAt, converse(*x));
      if (std::any_of(there.begin(), there.end(),
                      [&](const LinkRow* r) { return r->type == x->type; })) {
        bl.erase(std::find(bl.begin(), bl.end(), x));
        unmatchedB.push_back(x);
      }
    }
    while (!bl.empty() && !dl.empty()) {
      matched.emplace_back(bl.front(), dl.front());
      bl.erase(bl.begin());
      dl.erase(dl.begin());
    }
    unmatchedB.insert(unmatchedB.end(), bl.begin(), bl.end());
    unmatchedD.insert(unmatchedD.end(), dl.begin(), dl.end());
    for (const auto& [x, y] : matched) {
      const std::string who = x->owner + kArrow + x->ref;
      if (x->type != y->type && x->typePath) {
        emitRow(SpecSyncCode::SharedLinkRowDiffers, x->pair,
                "r:" + x->owner + "/" + x->ref + "/" + x->type + "#type",
                placeOf(*x, x->typePath, x->typeField, x->type),
                placeOf(*y, y->typePath, y->typeField, y->type),
                SpecSyncResolution::Backfill,
                "the row " + who + " is typed \"" + x->type + "\" in " +
                    x->document + " and \"" + y->type + "\" in " + y->document);
      }
      std::set<std::string> keys;
      for (const SpecStringPair& kv : x->text)
        keys.insert(kv.first);
      for (const SpecStringPair& kv : y->text)
        keys.insert(kv.first);
      for (const std::string& t : keys) {
        const std::string* xp = pairsGet(x->text, t);
        const std::string* yp = pairsGet(y->text, t);
        const std::string xv = xp ? *xp : "", yv = yp ? *yp : "";
        if (xv == yv)
          continue;
        const std::size_t hash = t.find('#');
        const std::string rel =
            hash == std::string::npos ? t : t.substr(0, hash);
        const std::optional<std::string> field =
            hash == std::string::npos
                ? std::nullopt
                : std::optional<std::string>(t.substr(hash + 1));
        const std::string* proposed = pairsGet(y->proposed, t);
        const bool covered = coveredBy(xv, proposed ? *proposed : yv);
        emitRow(
            SpecSyncCode::SharedLinkRowDiffers, x->pair,
            "r:" + x->owner + "/" + x->ref + "/" + x->type + t,
            placeOf(*x, x->path + rel, field, xv),
            placeOf(*y, y->path + rel, field, yv),
            covered ? SpecSyncResolution::Backfill : SpecSyncResolution::Agent,
            covered ? "the row " + who + " says \"" + yv + "\" in " +
                          y->document + " and \"" + xv + "\" in " + x->document
                    : "the row " + who + " says more in " + x->document +
                          " (\"" + xv + "\") than in " + y->document + " (\"" +
                          yv + "\"): carry it over by hand");
      }
    }
  }
  for (const LinkRow* x : unmatchedB) {
    const std::string who = x->owner + kArrow + x->ref;
    const std::string key = "r:" + x->owner + "/" + x->ref + "/" + x->type;
    const std::string xt = valuesJoined(x->text);
    const std::vector<const LinkRow*> there = rowsAt(dAt, converse(*x));
    // The row it stands for, matched by type first: the converse of its own
    // type at the other end, else a row of another type at this end (a second
    // row), else any converse; its text is judged against that row.
    auto asConverse = [&](const std::vector<const LinkRow*>& rows) {
      const LinkRow& y = *rows.front();
      bool covered = false;
      for (const LinkRow* r : rows) {
        if (coveredBy(xt, valuesJoined(r->proposed)))
          covered = true;
      }
      emitRow(
          SpecSyncCode::SharedLinkRowConverse, x->pair, key,
          placeOf(*x, std::nullopt, std::nullopt, x->ref),
          placeOf(y, std::nullopt, std::nullopt, y.ref),
          covered ? SpecSyncResolution::Backfill : SpecSyncResolution::Agent,
          covered ? "the row " + who + " is held in " + y.document +
                        " at the other end (" + y.owner + kArrow + y.ref +
                        "); " + x->document + " keeps it once"
                  : "the row " + who + " is held in " + y.document +
                        " at the other end (" + y.owner + kArrow + y.ref +
                        "), but says more here: carry its text over by hand "
                        "before it goes");
    };
    std::vector<const LinkRow*> sameType;
    for (const LinkRow* r : there) {
      if (r->type == x->type)
        sameType.push_back(r);
    }
    if (!sameType.empty()) {
      asConverse(sameType);
      continue;
    }
    // A second row at an end the Phase 3 document holds once (another type,
    // or two rows it merged): it goes when that row says as much.
    const std::vector<const LinkRow*> same = rowsAt(dAt, end(*x));
    if (!same.empty()) {
      bool covered = false;
      for (const LinkRow* y : same) {
        if (coveredBy(xt, valuesJoined(y->proposed)))
          covered = true;
      }
      const LinkRow& first = *same.front();
      emitRow(SpecSyncCode::SharedLinkRowOnlyInBlueprint, x->pair, key,
              placeOf(*x, std::nullopt, std::nullopt, x->ref),
              placeOf(first, std::nullopt, std::nullopt, first.ref),
              covered ? SpecSyncResolution::Backfill
                      : SpecSyncResolution::Agent,
              covered ? "the row " + who + " (\"" + x->type +
                            "\") is a second row at an end " + first.document +
                            " holds once; " + x->document + " keeps it once"
                      : "the row " + who + " (\"" + x->type +
                            "\") is a second row at an end " + first.document +
                            " holds once, and says more: carry its text over "
                            "by hand before it goes");
      continue;
    }
    if (there.empty()) {
      SpecSyncPlace none;
      none.document = dtName;
      none.root = rootSeg(dtRoot);
      emitRow(SpecSyncCode::SharedLinkRowOnlyInBlueprint, x->pair, key,
              placeOf(*x, std::nullopt, std::nullopt, x->ref), std::move(none),
              SpecSyncResolution::Agent,
              "the row " + who + " (\"" + x->type + "\") is only in " +
                  x->document +
                  ", at neither end of the other document: add it there or "
                  "remove it here");
      continue;
    }
    asConverse(there);
  }
  const std::string& bpRoot = set_->blueprintRoot();
  for (const LinkRow* y : unmatchedD) {
    const std::string who = y->owner + kArrow + y->ref;
    const bool converseInB = !rowsAt(bAt, converse(*y)).empty();
    auto known = bOwners.find(y->owner);
    const std::optional<std::string> ownerB =
        known != bOwners.end() ? std::optional<std::string>(known->second)
                               : ownerIn(bp, y->owner);
    SpecSyncPlace here;
    here.document = set_->nameOf(bpRoot);
    here.root = rootSeg(bpRoot);
    here.path = ownerB ? *ownerB + "/" + y->listRel : std::string();
    here.value = y->ref;
    emitRow(SpecSyncCode::SharedLinkRowMissing, y->pair,
            "r:" + y->owner + "/" + y->ref + "/" + y->type, std::move(here),
            placeOf(*y, std::nullopt, std::nullopt, y->ref),
            converseInB && ownerB ? SpecSyncResolution::Backfill
                                  : SpecSyncResolution::Agent,
            converseInB
                ? "the row " + who + " (\"" + y->type + "\") is in " +
                      y->document +
                      " and held in the Blueprint only at the other end"
                : "the row " + who + " (\"" + y->type + "\") is only in " +
                      y->document +
                      ", at neither end of the Blueprint: add it there or "
                      "remove it here");
  }
}

/* ---- one pair ------------------------------------------------------------ */

void SpecSetCheck::comparePair(const SpecSyncPair& pair, std::size_t order) {
  const SpecDocumentSet& set = *set_;
  const std::optional<std::string> bpName = set.nameOf(set.blueprintRoot());
  const std::optional<std::string> dtName = set.nameOf(pair.detailRoot);
  if (!bpName || !dtName)
    return; // not started
  const SpecDocument& bp = *set.get(*bpName);
  const SpecDocument& dt = *set.get(*dtName);
  const std::string bpRoot = set.blueprintRoot();

  std::unordered_map<std::string, std::string> bpAnchors;
  std::vector<std::string> keyOrder;
  for (const std::string& a : expand(bp, pair.blueprintAnchor)) {
    const std::string k = anchorKey(bp, a);
    if (bpAnchors.count(k) == 0)
      keyOrder.push_back(k);
    bpAnchors[k] = a;
  }
  std::unordered_map<std::string, std::string> dtAnchors;
  for (const std::string& a : expand(dt, pair.detailAnchor)) {
    dtAnchors[anchorKey(dt, a)] = a;
  }
  // A pair the Phase 3 document has not written yet is not started, never
  // findings: it is what `prefill` fills, and `backfill` must not take its
  // emptiness for removals.
  bool started = false;
  for (const auto& kv : dtAnchors) {
    if (dt.hasValuesUnder(kv.second))
      started = true;
  }
  if (!started) {
    notStartedPairs.push_back(pair.sectionId);
    return;
  }
  // Nested pairs are compared on their own.
  auto nestedOf = [&](const SpecDocument& doc, bool blueprintSide) {
    std::vector<std::string> outp;
    for (const SpecSyncPair& other : set.pairs()) {
      if (other != pair &&
          (blueprintSide || other.detailRoot == pair.detailRoot)) {
        const std::string& anchor =
            blueprintSide ? other.blueprintAnchor : other.detailAnchor;
        for (const std::string& p : expand(doc, anchor))
          outp.push_back(p);
      }
    }
    return outp;
  };
  auto beneath = [](const std::vector<std::string>& all,
                    const std::string& anchor) {
    std::vector<std::string> outp;
    const std::string prefix = anchor + "/";
    for (const std::string& p : all) {
      if (startsWith(p, prefix))
        outp.push_back(p);
    }
    return outp;
  };
  std::optional<std::pair<std::vector<std::string>, std::vector<std::string>>>
      nestedDone;
  for (const std::string& k : keyOrder) {
    const std::string ba = bpAnchors[k];
    auto dit = dtAnchors.find(k);
    if (dit == dtAnchors.end())
      continue; // the outer list reports it
    const std::string da = dit->second;
    if (!nestedDone)
      nestedDone.emplace(nestedOf(bp, true), nestedOf(dt, false));
    const std::vector<std::string> bpNested = beneath(nestedDone->first, ba);
    const std::vector<std::string> dtNested = beneath(nestedDone->second, da);
    auto b = std::make_shared<SpecSetSide>(
        collect(*bpName, bp, bpRoot, ba, pair, bpNested));
    auto d = std::make_shared<SpecSetSide>(
        collect(*dtName, dt, pair.detailRoot, da, pair, dtNested));
    compare(pair, order, b, d, bp, dt);
  }
}

SpecSyncPlace
SpecSetCheck::sidePlace(const SpecSetSide& s, const std::string& key,
                        const std::string& fld,
                        const std::optional<std::string>& value) const {
  SpecSyncPlace out;
  out.document = s.name;
  out.root = rootSeg(s.root);
  out.field = fld;
  out.value = value;
  if (const SpecSetValue* v = s.value(key)) {
    out.path = v->path;
    if (fld.empty())
      out.field = v->field;
    if (!value)
      out.value = v->value;
    out.pendingMarks = v->pending;
  } else if (startsWith(key, "i:")) {
    out.path = pathOn(s, key.substr(2));
  } else {
    out.path = pathOn(s, specSetStripKind(key));
  }
  return out;
}

void SpecSetCheck::emit(const SpecSyncPair& pair, std::size_t order,
                        const SpecSetSidePtr& b, const SpecSetSidePtr& d,
                        SpecSyncCode code, const std::string& key,
                        std::string message, bool heldHere,
                        const std::string& fld,
                        const std::optional<std::string>& bValue,
                        const std::optional<std::string>& dValue,
                        std::optional<SpecSyncResolution> resolution) {
  SpecSyncFinding f;
  f.code = code;
  f.pair = pair.sectionId;
  f.blueprint = sidePlace(*b, key, fld, bValue);
  f.detail = sidePlace(*d, key, fld, dValue);
  f.holder = heldHere ? SpecSyncHolder::Blueprint : SpecSyncHolder::Detail;
  f.resolution = resolution ? *resolution
                            : (heldHere ? SpecSyncResolution::Agent
                                        : SpecSyncResolution::Backfill);
  f.message = std::move(message);
  add(order, key, std::move(f), b, d);
}

void SpecSetCheck::compare(const SpecSyncPair& pair, std::size_t order,
                           SpecSetSidePtr b, SpecSetSidePtr d,
                           const SpecDocument& bp, const SpecDocument& dt) {
  // Relations: list key -> (relation, where); field key -> relation.
  std::unordered_map<std::string, std::pair<std::string, std::string>> listRel;
  std::map<std::string, std::string> fieldRel;
  const std::vector<SpecListRelation> relations =
      pair.sync ? pair.sync->relations : std::vector<SpecListRelation>();
  const std::vector<std::string> heldHerePlaces =
      pair.sync ? pair.sync->heldHere : std::vector<std::string>();
  for (const SpecListRelation& r : relations) {
    const std::optional<SpecPlaceResolution> res =
        specResolvePlaceAt(refl_, r.place, b->anchor);
    if (!res)
      continue;
    for (const std::string& p : expand(bp, res->path)) {
      const std::string k = key(bp, b->anchor, p);
      if (res->kind == kSpecPlaceKindList) {
        listRel[k] = {r.relation, r.where ? *r.where : std::string()};
      } else if (res->kind == kSpecPlaceKindFormField) {
        fieldRel[k + "#" + res->field()] = r.relation;
      }
    }
  }
  // A relation stated for a form field is the same for every element: match
  // it by its key with item ids dropped.
  std::unordered_map<std::string, std::string> fieldRelByShape;
  for (const auto& kv : fieldRel)
    fieldRelByShape[shapeOf(kv.first)] = kv.second;
  const SpecSetPlaces held = places(bp, heldHerePlaces, b->anchor);
  auto isHeld = [&](const std::string& bpPath, const std::string& fld) {
    return underAny(bpPath, held.prefixes) ||
           (!fld.empty() && held.fields.count(bpPath + "#" + fld) != 0);
  };

  // Elements.
  std::vector<std::string> oneSided;
  std::set<std::string> itemKeys;
  for (const auto& kv : b->items)
    itemKeys.insert(kv.first);
  for (const auto& kv : d->items)
    itemKeys.insert(kv.first);
  for (const std::string& k : itemKeys) {
    if (k.empty())
      continue;
    const bool inB = b->item(k) != nullptr;
    const bool inD = d->item(k) != nullptr;
    if (inB == inD)
      continue;
    bool beneathOne = false;
    for (const std::string& o : oneSided) {
      if (startsWith(k, o + "/"))
        beneathOne = true;
    }
    if (beneathOne)
      continue;
    oneSided.push_back(k);
    // `LIST[ID]` (every item key, `key`); a key without the brackets names its
    // element by its last segment.
    const std::size_t bracket = k.rfind('[');
    std::string parentList;
    if (bracket != std::string::npos) {
      parentList = k.substr(0, bracket);
    } else {
      const std::size_t s = k.rfind('/');
      parentList = s == std::string::npos ? std::string() : k.substr(0, s);
    }
    auto rel = listRel.find(parentList);
    std::string relation = rel == listRel.end() ? "equal" : rel->second.first;
    const std::string itemPath = inB ? *b->item(k) : *d->item(k);
    const SpecDocument& doc = inB ? bp : dt;
    if (rel != listRel.end() && !rel->second.second.empty()) {
      const std::optional<SpecPlaceFilter> flt =
          SpecPlaceFilter::tryParse(rel->second.second);
      if (flt && !flt->field.empty()) {
        if (!flt->matches(ownValues(doc, itemPath, flt->field)))
          relation = "equal";
      }
    }
    std::string id;
    if (bracket != std::string::npos) {
      id = k.substr(bracket + 1, k.size() - bracket - 2);
    } else {
      const std::size_t s = k.rfind('/');
      id = s == std::string::npos ? k : k.substr(s + 1);
    }
    const std::string heldPath = inB ? itemPath : pathOn(*b, k);
    const bool heldHere = isHeld(heldPath, "");
    const std::string fkey = "i:" + k;
    if (inD && relation == "subset") {
      emit(pair, order, b, d, SpecSyncCode::SharedElementMayBeAdded, fkey,
           id + " is only in " + d->name +
               "; under subset it may be added to " + b->name,
           heldHere, "", std::nullopt, id, SpecSyncResolution::Info);
    } else if (inD) {
      emit(pair, order, b, d, SpecSyncCode::SharedElementMissing, fkey,
           id + " is in " + d->name + " and missing in " + b->name, heldHere,
           "", std::nullopt, id, std::nullopt);
    } else if (relation != "superset") {
      emit(pair, order, b, d, SpecSyncCode::SharedElementOnlyInBlueprint, fkey,
           id + " is only in " + b->name + "; " + d->name + " does not hold it",
           heldHere, "", id, std::nullopt, SpecSyncResolution::Agent);
    }
  }

  auto beneathOneSided = [&](const std::string& k) {
    const std::string rel = specSetStripKind(k);
    for (const std::string& o : oneSided) {
      if (rel == o || startsWith(rel, o + "/"))
        return true;
    }
    return false;
  };

  // Values.
  std::set<std::string> valueKeys;
  for (const auto& kv : b->values)
    valueKeys.insert(kv.first);
  for (const auto& kv : d->values)
    valueKeys.insert(kv.first);
  for (const std::string& k : valueKeys) {
    if (beneathOneSided(k))
      continue;
    const SpecSetValue* vb = b->value(k);
    const SpecSetValue* vd = d->value(k);
    const FormFieldSpec* spec = nullptr;
    std::string fld, bValue, dValue;
    if (vb != nullptr) {
      spec = vb->spec;
      fld = vb->field;
      bValue = vb->value;
    }
    if (vd != nullptr) {
      if (spec == nullptr)
        spec = vd->spec;
      if (fld.empty())
        fld = vd->field;
      dValue = vd->value;
    }
    const std::string heldPath =
        vb != nullptr ? vb->path : pathOn(*b, specSetStripKind(k));
    const bool heldHere = isHeld(heldPath, fld);
    if (spec != nullptr && spec->multiple && !spec->refersTo.empty()) {
      auto fr = fieldRelByShape.find(shapeOf(k.substr(2)));
      const std::string relation =
          fr == fieldRelByShape.end() ? "equal" : fr->second;
      const std::vector<std::string> ib = specLinkIds(bValue);
      const std::vector<std::string> idd = specLinkIds(dValue);
      for (const std::string& x : sortedMinus(idd, ib)) {
        const bool subset = relation == "subset";
        emit(pair, order, b, d,
             subset ? SpecSyncCode::SharedElementMayBeAdded
                    : SpecSyncCode::SharedElementMissing,
             k, x + " is named in " + d->name + " and not in " + b->name,
             heldHere, fld, nonEmpty(bValue), x,
             subset
                 ? std::optional<SpecSyncResolution>(SpecSyncResolution::Info)
                 : std::nullopt);
      }
      if (relation != "superset") {
        for (const std::string& x : sortedMinus(ib, idd)) {
          emit(pair, order, b, d, SpecSyncCode::SharedElementOnlyInBlueprint, k,
               x + " is named only in " + b->name, heldHere, fld, x,
               nonEmpty(dValue), SpecSyncResolution::Agent);
        }
      }
      continue;
    }
    if (bValue.empty() && dValue.empty())
      continue;
    if (specSetSameTyped(bValue, dValue, spec))
      continue;
    const std::string what =
        fld.empty() ? std::string("the value") : "form field \"" + fld + "\"";
    SpecSyncCode code;
    std::string message;
    std::optional<SpecSyncResolution> resolution;
    if (bValue.empty()) {
      code = SpecSyncCode::SharedValueMissing;
      message = what + " is filled in " + d->name + " and empty in " + b->name;
    } else if (dValue.empty()) {
      code = SpecSyncCode::SharedValueOnlyInBlueprint;
      message = what + " is filled only in " + b->name + "; " + d->name +
                " leaves it empty";
      resolution = SpecSyncResolution::Agent;
    } else {
      code = valueDifference(bValue, dValue);
      // Only where backfill would overwrite the Blueprint: a value the
      // Blueprint holds (heldHere) is the agent's already.
      if (code == SpecSyncCode::SharedValueDiffers && !heldHere &&
          valueIsText(spec) && !coveredBy(bValue, dValue)) {
        code = SpecSyncCode::SharedValueBlueprintSaysMore;
        resolution = SpecSyncResolution::Agent;
      }
      const std::string how =
          code == SpecSyncCode::SharedValueDiffersInWhitespace
              ? " in whitespace only"
          : code == SpecSyncCode::SharedValueDiffersInNotation
              ? " in notation only"
          : code == SpecSyncCode::SharedValueBlueprintSaysMore
              ? ", and the text in " + b->name + " says more"
              : "";
      message = what + " differs" + how + ": \"" + bValue + "\" in " + b->name +
                ", \"" + dValue + "\" in " + d->name;
      if (heldHere)
        message += " (held in " + b->name + ")";
    }
    emit(pair, order, b, d, code, k, std::move(message), heldHere, fld,
         std::nullopt, std::nullopt, resolution);
  }
}

std::vector<std::string> SpecSetCheck::ownValues(const SpecDocument& doc,
                                                 const std::string& row,
                                                 const std::string& fld) {
  auto fit = forms_.find(&doc);
  if (fit == forms_.end()) {
    std::unordered_map<std::string, std::vector<std::string>> index;
    for (const std::string& p : doc.formPaths()) {
      const std::size_t slash = p.rfind('/');
      if (slash != std::string::npos && slash > 0) {
        index[p.substr(0, slash)].push_back(p);
      }
    }
    fit = forms_.emplace(&doc, std::move(index)).first;
  }
  std::vector<std::string> outv;
  auto it = fit->second.find(row);
  if (it == fit->second.end())
    return outv;
  for (const std::string& p : it->second) {
    if (const std::string* v = doc.formFieldOpt(p, fld)) {
      outv.push_back(specSetReviewed(*v));
    }
  }
  return outv;
}

/* ---- derived changes ----------------------------------------------------- */

/* What a marked dry run of `deriveFields` would do in each document: every
 * change it would write, resolved by running it
 * (SpecSyncCode::DerivedChangePending), and every change it cannot mark
 * exactly, left for the agent (SpecSyncCode::Unmarkable). The finding names
 * the step, the kind and the place; the marked new value carries the run's
 * time, so it is not part of the report. */
void SpecSetCheck::derivedScan(std::size_t order) {
  const SpecDocumentSet& set = *set_;
  for (const std::string& name : set.names()) {
    const SpecDocument& doc = *set.get(name);
    const std::string root = rootSeg(set.rootOf(name));
    SpecDeriveOptions options;
    options.marked = true;
    const SpecDeriveResult derived =
        deriveFieldsDryRun(set.model(), doc, options);
    for (const SpecDeriveChange& ch : derived.changes) {
      SpecSyncPlace p;
      p.document = name;
      p.root = root;
      p.path = ch.path;
      p.field = ch.field;
      std::string what;
      if (ch.kind == SpecDeriveChangeKind::RowAdded) {
        what = "add a row";
      } else if (ch.kind == SpecDeriveChangeKind::RowRemoved) {
        what = "remove a row";
      } else if (ch.field.empty()) {
        what = "write the value";
      } else {
        what = "write form field \"" + ch.field + "\"";
      }
      SpecSyncFinding f;
      f.code = SpecSyncCode::DerivedChangePending;
      f.blueprint = p;
      f.detail = p;
      f.holder = SpecSyncHolder::Detail;
      f.resolution = SpecSyncResolution::DeriveFields;
      f.message = "deriveFields would " + what + " at " + ch.path + " in " +
                  name + " (step " + std::to_string(ch.step) + ")";
      add(order,
          name + " " + ch.path + " " + ch.field + " " +
              specDeriveChangeKindName(ch.kind),
          std::move(f));
    }
    for (const SpecValidationError& u : derived.unresolved) {
      if (u.code != kSpecValidationCodeUnmarkable)
        continue;
      SpecSyncPlace p;
      p.document = name;
      p.root = root;
      p.path = u.path;
      SpecSyncFinding f;
      f.code = SpecSyncCode::Unmarkable;
      f.blueprint = p;
      f.detail = p;
      f.holder = SpecSyncHolder::Detail;
      f.resolution = SpecSyncResolution::Agent;
      f.message = u.message + " (in " + name + ")";
      add(order, name + " " + u.path, std::move(f));
    }
  }
}

/* ---- pending marks ------------------------------------------------------- */

void SpecSetCheck::pendingScan(std::size_t order) {
  const SpecDocumentSet& set = *set_;
  for (const std::string& name : set.names()) {
    const SpecDocument& doc = *set.get(name);
    const std::string root = rootSeg(set.rootOf(name));
    struct Raw {
      std::string path, field, raw;
    };
    std::vector<Raw> values;
    for (const std::string& p : doc.contentPaths())
      values.push_back({p, "", doc.content(p)});
    for (const std::string& p : doc.formPaths()) {
      for (const std::string& f : doc.formFieldNames(p)) {
        values.push_back({p, f, doc.formField(p, f)});
      }
    }
    for (const std::string& p : doc.headlinePaths()) {
      values.push_back({p, "", doc.headline(p)});
    }
    for (const Raw& v : values) {
      if (!specSetIsPending(v.raw))
        continue;
      SpecSyncPlace p;
      p.document = name;
      p.root = root;
      p.path = v.path;
      p.field = v.field;
      p.value = specSetReviewed(v.raw);
      p.pendingMarks = true;
      const std::string what = v.field.empty()
                                   ? std::string("the value")
                                   : "form field \"" + v.field + "\"";
      SpecSyncFinding f;
      f.code = SpecSyncCode::PendingReview;
      f.blueprint = p;
      f.detail = p;
      f.holder = SpecSyncHolder::Detail;
      f.resolution = SpecSyncResolution::Info;
      f.message = what + " at " + v.path + " in " + name +
                  " holds pending change marks";
      add(order, name + " " + v.path + " " + v.field, std::move(f));
    }
  }
}

/* ---- links across two documents ------------------------------------------ */

std::vector<SpecSetCheck::Instance>
SpecSetCheck::instances(const SpecDocument& doc,
                        const std::string& typeName) const {
  std::vector<Instance> outv;
  if (const SpecClass* cls = set_->model().classNamed(typeName)) {
    walkInstances(doc, *cls, rootSeg(typeName), {}, outv);
  }
  return outv;
}

void SpecSetCheck::walkInstances(const SpecDocument& doc, const SpecClass& cls,
                                 const std::string& path,
                                 const std::set<std::string>& onPath,
                                 std::vector<Instance>& outv) const {
  outv.push_back({path, &cls});
  for (const SpecField& f : cls.fields) {
    if (specHasAnnotation(f.annotations, "Reference"))
      continue;
    const std::string member = path + "/" + SpecReflection::fieldSegment(f);
    if (f.kind == kSpecFieldKindList && f.elementIsComplex) {
      const SpecClass* el = set_->model().classNamed(f.elementType);
      if (el == nullptr)
        continue;
      for (const std::string& item : doc.listItems(member)) {
        walkInstances(doc, *el, item, {}, outv);
      }
    } else if (f.kind == kSpecFieldKindComplex ||
               f.kind == kSpecFieldKindSection) {
      std::string type = f.type;
      type.erase(std::remove(type.begin(), type.end(), '?'), type.end());
      const SpecClass* child = set_->model().classNamed(type);
      if (child == nullptr || onPath.count(child->name) != 0)
        continue;
      std::set<std::string> next = onPath;
      next.insert(cls.name);
      walkInstances(doc, *child, member, next, outv);
    }
  }
}

std::string SpecSetCheck::registryDocument(const std::string& sectionId) {
  auto it = registryDocs_.find(sectionId);
  if (it != registryDocs_.end())
    return it->second;
  std::string hit = computeRegistryDocument(sectionId);
  registryDocs_[sectionId] = hit;
  return hit;
}

std::string
SpecSetCheck::computeRegistryDocument(const std::string& sectionId) {
  std::unordered_set<std::string> classes;
  for (const SpecClass* c : set_->model().classesInOrder()) {
    if (c->sectionId == sectionId)
      classes.insert(c->name);
  }
  std::string blueprint;
  for (const std::string& name : set_->names()) {
    const std::string root = set_->rootOf(name);
    if (reach_.count(root) == 0)
      reach_[root] = refl_.reachableClassNames(root);
    bool reaches = false;
    for (const std::string& r : reach_[root]) {
      if (classes.count(r) != 0)
        reaches = true;
    }
    if (!reaches)
      continue;
    if (root == set_->blueprintRoot()) {
      blueprint = name;
    } else {
      return name;
    }
  }
  return blueprint;
}

std::optional<std::string> SpecSetCheck::identity(const SpecDocument& doc,
                                                  const std::string& item,
                                                  const std::string& target) {
  const std::size_t dot = target.find('.');
  const std::string fld =
      dot == std::string::npos ? target : target.substr(dot + 1);
  if (fld == kSectionIdSlot)
    return itemId(doc, item);
  const std::vector<std::string> values = ownValues(doc, item, fld);
  if (values.empty())
    return std::nullopt;
  return values[0];
}

std::optional<std::string>
SpecSetCheck::entry(const SpecDocument& doc,
                    const std::vector<std::string>& refersTo,
                    const std::string& id) {
  for (const std::string& t : refersTo) {
    auto& byTarget = entries_[&doc];
    if (byTarget.count(t) == 0) {
      std::unordered_map<std::string, std::string> index;
      const std::string sid = firstSegment(t);
      for (const std::string& lst : doc.listPaths()) {
        for (const std::string& item : doc.listItems(lst)) {
          const std::optional<SpecResolution> r = refl_.resolve(item);
          if (!r || r->targetClass == nullptr ||
              r->targetClass->sectionId != sid) {
            continue;
          }
          if (const std::optional<std::string> name = identity(doc, item, t)) {
            index.emplace(*name, item);
          }
        }
      }
      entries_[&doc][t] = std::move(index);
    }
    const auto& index = entries_[&doc][t];
    auto hit = index.find(id);
    if (hit != index.end())
      return hit->second;
  }
  return std::nullopt;
}

std::optional<std::string> SpecSetCheck::nearestItem(const std::string& path) {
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

void SpecSetCheck::crossChecks(const std::set<std::string>* pairs,
                               std::size_t order) {
  const SpecDocumentSet& set = *set_;
  for (const std::string& name : set.names()) {
    const SpecDocument& doc = *set.get(name);
    const std::string root = set.rootOf(name);
    for (const Instance& inst : instances(doc, root)) {
      const std::string pairId =
          inst.cls->sectionId.empty() ? inst.cls->name : inst.cls->sectionId;
      if (pairs != nullptr && pairs->count(pairId) == 0)
        continue;
      for (const SpecField& f : inst.cls->fields) {
        const std::string member =
            inst.path + "/" + SpecReflection::fieldSegment(f);
        if (const std::optional<SpecSummaryOf> s = f.summaryOf()) {
          if (s->document && !s->document->empty() &&
              f.kind == kSpecFieldKindList) {
            crossSummaryRows(order, pairId, name, doc, member, *s);
          }
        }
        for (const FormFieldSpec& ff : f.formFields) {
          if (ff.summaryOf && ff.summaryOf->document &&
              !ff.summaryOf->document->empty()) {
            crossSummaryField(order, pairId, name, doc, member, ff);
          }
          if (ff.inverseOf && !ff.inverseOf->symmetric()) {
            crossInverse(order, pairId, name, doc, member, ff);
          }
        }
      }
    }
  }
  crossProse(pairs, order);
  crossReferences(pairs, order);
}

/* The section ids a value's prose names in another document's registries
 * (crossProseReferenceDangling): a bare id whose stem the document's own roots
 * do not reach, and a link into another document, resolved against every
 * document of the set. Decidable only for an id of a registry some document of
 * the set reaches; others are left alone. */
void SpecSetCheck::crossProse(const std::set<std::string>* pairs,
                              std::size_t order) {
  const SpecDocumentSet& set = *set_;
  const std::vector<std::string> names = set.names();
  std::map<std::string, SpecSectionIdNames> own;
  std::set<std::string> allRoots;
  for (const std::string& name : names) {
    own.emplace(name, specSectionIdNames(refl_, {set.rootOf(name)}));
    allRoots.insert(set.rootOf(name));
  }
  const SpecSectionIdNames setNames = specSectionIdNames(refl_, allRoots);
  std::set<std::string> known = setNames.fixed;
  for (const std::string& name : names) {
    for (const std::string& id : specItemSectionIds(refl_, *set.get(name)))
      known.insert(id);
  }
  for (const std::string& name : names) {
    const SpecDocument& doc = *set.get(name);
    std::string pair = name;
    for (const SpecRoot& r : refl_.model().roots) {
      if (r.type == set.rootOf(name)) {
        if (!r.sectionId.empty())
          pair = r.sectionId;
        break;
      }
    }
    if (pairs != nullptr && pairs->count(pair) == 0)
      continue;
    const SpecSectionIdNames& mine = own.at(name);
    for (const SpecProseValue& v : specProseValues(refl_, doc)) {
      if (v.text.find('-') == std::string::npos)
        continue;
      const SpecProseReferences refs = specProseReferences(v.text);
      std::vector<std::string> candidates;
      for (const std::string& id : refs.bare) {
        if (!mine.inScopeStem(id))
          candidates.push_back(id);
      }
      for (const auto& link : refs.links)
        candidates.push_back(link.first);
      std::set<std::string> seen;
      for (const std::string& id : candidates) {
        if (known.count(id) != 0 || !setNames.inScopeStem(id))
          continue;
        if (!seen.insert(id).second)
          continue;
        const std::string where =
            v.field ? "form field \"" + *v.field + "\"" : "the text";
        cross(order, SpecSyncCode::CrossProseReferenceDangling, pair,
              placeOf(name, v.path, v.field.value_or(""), id),
              placeOf("", "", "", id),
              where + " in " + name + " names " + id +
                  ", which no document of the set declares");
      }
    }
  }
}

/* The reference fields a document cannot check alone (crossReferenceDangling):
 * a `refersTo` field whose target registries are not all in the document's
 * scope (its instance tier skips it), resolved against the declarations of
 * every document of the set, ids and headlines alike. Decidable only when
 * every target registry is in the scope of some document of the set; others
 * are left alone, and so is a place a pair gives the document alone
 * (`detailOnly`). */
void SpecSetCheck::crossReferences(const std::set<std::string>* pairs,
                                   std::size_t order) {
  const SpecDocumentSet& set = *set_;
  const std::vector<std::string> names = set.names();
  std::map<std::string, std::set<std::string>> scopes;
  std::set<std::string> setScope;
  std::map<std::string, std::set<std::string>> declared;
  std::map<std::string, std::map<std::string, std::string>> headlines;
  for (const std::string& name : names) {
    const SpecDocument& doc = *set.get(name);
    std::set<std::string> scope = specRegistryScope(refl_, doc);
    setScope.insert(scope.begin(), scope.end());
    scopes.emplace(name, std::move(scope));
    const SpecReferenceDeclarations d = specReferenceDeclarations(refl_, doc);
    for (const auto& [k, v] : d.declared)
      declared[k].insert(v.begin(), v.end());
    for (const auto& [k, v] : d.headlines) {
      for (const auto& [id, headline] : v)
        headlines[k][id] = headline;
    }
  }
  std::map<std::string, std::map<std::string, std::string>> aliasCache;
  for (const std::string& name : names) {
    const SpecDocument& doc = *set.get(name);
    std::string pair = name;
    for (const SpecRoot& r : refl_.model().roots) {
      if (r.type == set.rootOf(name)) {
        if (!r.sectionId.empty())
          pair = r.sectionId;
        break;
      }
    }
    if (pairs != nullptr && pairs->count(pair) == 0)
      continue;
    const std::set<std::string>& own = scopes.at(name);
    // A place the model gives the document alone (`@SyncedWith` detailOnly)
    // is the document's own, not a value of the Blueprint's registries.
    std::vector<std::string> local;
    std::unordered_set<std::string> localFields;
    for (const SpecSyncPair& p : set.pairs()) {
      if (p.detailRoot != set.rootOf(name))
        continue;
      for (const std::string& anchor : expand(doc, p.detailAnchor)) {
        const SpecSetPlaces skip = places(
            doc, p.sync ? p.sync->detailOnly : std::vector<std::string>(),
            anchor);
        local.insert(local.end(), skip.prefixes.begin(), skip.prefixes.end());
        localFields.insert(skip.fields.begin(), skip.fields.end());
      }
    }
    for (const SpecReferenceValue& r : specReferenceValues(refl_, doc)) {
      if (localFields.count(r.path + "#" + r.field->name) != 0 ||
          underAny(r.path, local)) {
        continue;
      }
      const std::vector<std::string>& targets = r.field->refersTo;
      bool allOwn = true;
      bool allInSet = true;
      for (const std::string& t : targets) {
        const std::string registry = specRegistrySectionId(t);
        if (own.count(registry) == 0)
          allOwn = false;
        if (setScope.count(registry) == 0)
          allInSet = false;
      }
      if (allOwn)
        continue; // its own tier decides
      if (!allInSet)
        continue; // undecidable
      const std::string targetKey = join(targets, ",");
      auto hit = aliasCache.find(targetKey);
      if (hit == aliasCache.end()) {
        std::map<std::string, std::string> all;
        for (const std::string& t : targets) {
          const auto h = headlines.find(t);
          if (h == headlines.end())
            continue;
          for (const auto& [id, headline] : h->second)
            all[id] = headline;
        }
        hit = aliasCache.emplace(targetKey, specReferenceAliases(all)).first;
      }
      const std::map<std::string, std::string>& aliases = hit->second;
      std::set<std::string> seen;
      for (const std::string& segment : splitOn(r.value, ',')) {
        const std::string id = trimmed(segment);
        if (id.empty() || !seen.insert(id).second)
          continue;
        bool found = aliases.count(id) != 0;
        for (const std::string& t : targets) {
          if (found)
            break;
          const auto d = declared.find(t);
          found = d != declared.end() && d->second.count(id) != 0;
        }
        if (found)
          continue;
        cross(order, SpecSyncCode::CrossReferenceDangling, pair,
              placeOf(name, r.path, r.field->name, id), placeOf("", "", "", id),
              "form field \"" + r.field->name + "\" in " + name +
                  " references \"" + id +
                  "\", which no document of the set declares in " +
                  join(targets, ", "));
      }
    }
  }
}

std::optional<SpecSetCheck::CrossDetail>
SpecSetCheck::crossDetail(const SpecSummaryOf& s) {
  const SpecDocumentSet& set = *set_;
  const std::optional<std::string> name =
      set.nameOf(s.document ? *s.document : "");
  if (!name)
    return std::nullopt; // not started
  const SpecDocument& doc = *set.get(*name);
  const std::string seg = rootSeg(set.rootOf(*name));
  std::optional<SpecPlaceResolution> r;
  const std::size_t slash = s.detail.find('/');
  if (slash == std::string::npos) {
    r = specResolvePlaceAt(refl_, s.detail, seg);
  } else {
    const std::optional<SpecPlaceResolution> head =
        specResolvePlaceAt(refl_, s.detail.substr(0, slash), seg);
    if (!head)
      return std::nullopt;
    const std::string scope =
        head->kind == kSpecPlaceKindList ? head->path + "-*" : head->path;
    const std::vector<std::string> concrete = expand(doc, scope);
    if (!concrete.empty()) {
      const std::optional<SpecPlace> p =
          SpecPlace::tryParse(s.detail.substr(slash + 1));
      if (!p)
        return std::nullopt;
      r = p->tryResolve(refl_, concrete[0]);
      if (!r)
        return std::nullopt;
    }
  }
  if (!r || r->kind != kSpecPlaceKindList)
    return std::nullopt;
  CrossDetail outd;
  outd.name = *name;
  outd.doc = &doc;
  std::unordered_map<std::string, std::size_t> seen;
  for (const std::string& lst : expand(doc, r->path)) {
    for (const std::string& item : doc.listItems(lst)) {
      const std::string id = itemId(doc, item);
      auto at = seen.find(item);
      if (at != seen.end()) {
        outd.elements[at->second] = {item, id};
        continue;
      }
      seen[item] = outd.elements.size();
      outd.elements.push_back({item, id});
    }
  }
  return outd;
}

SpecSyncPlace
SpecSetCheck::placeOf(const std::string& name, const std::string& path,
                      const std::string& fld,
                      const std::optional<std::string>& value) const {
  SpecSyncPlace p;
  if (!name.empty()) {
    p.document = name;
    p.root = rootSeg(set_->rootOf(name));
  }
  p.path = path;
  p.field = fld;
  p.value = value;
  return p;
}

void SpecSetCheck::cross(std::size_t order, SpecSyncCode code,
                         const std::string& pair, SpecSyncPlace here,
                         SpecSyncPlace there, std::string message) {
  const std::string document = here.document ? *here.document : "None";
  std::string k =
      document + " " + here.path + " " + here.field + " " + there.valueOr();
  SpecSyncFinding f;
  f.code = code;
  f.pair = pair;
  f.blueprint = std::move(here);
  f.detail = std::move(there);
  f.holder = SpecSyncHolder::Detail;
  f.resolution = SpecSyncResolution::Agent;
  f.message = std::move(message);
  add(order, std::move(k), std::move(f));
}

namespace {

std::string listOfElements(const std::vector<std::string>& items) {
  return items.empty() ? std::string() : listOfItem(items[0]);
}

} // namespace

void SpecSetCheck::crossSummaryRows(std::size_t order, const std::string& pair,
                                    const std::string& name,
                                    const SpecDocument& doc,
                                    const std::string& lst,
                                    const SpecSummaryOf& s) {
  const std::optional<CrossDetail> det = crossDetail(s);
  if (!det)
    return;
  std::unordered_map<std::string, std::string> byId;
  std::vector<std::string> itemsOf;
  for (const Element& e : det->elements) {
    byId[e.id] = e.item;
    itemsOf.push_back(e.item);
  }
  const std::string listOf = listOfElements(itemsOf);
  std::unordered_map<std::string, std::string> named;
  const std::string match = s.match ? *s.match : std::string();
  for (const std::string& row : doc.listItems(lst)) {
    const std::vector<std::string> ids =
        match.empty() ? std::vector<std::string>{itemId(doc, row)}
                      : matchIds(doc, match, row);
    for (const std::string& id : ids) {
      auto t = byId.find(id);
      if (t == byId.end()) {
        cross(order, SpecSyncCode::CrossSummaryMismatch, pair,
              placeOf(name, row, "", id), placeOf(det->name, listOf, "", id),
              "the summary row names " + id + ", which is no element of " +
                  s.detail + " in " + det->name);
        continue;
      }
      const std::string target = t->second;
      auto prev = named.find(id);
      if (prev != named.end()) {
        cross(order, SpecSyncCode::CrossSummaryMismatch, pair,
              placeOf(name, row, "", id), placeOf(det->name, target, "", id),
              "the summary row names " + id + ", which " + prev->second +
                  " names already");
        continue;
      }
      named[id] = row;
      for (const SpecStringPair& rp : s.repeats) {
        const std::optional<ValueAt> mine = valueAt(doc, rp.first, row);
        const std::optional<ValueAt> theirs =
            valueAt(*det->doc, rp.second, target);
        if (!mine || !theirs || mine->value.empty())
          continue;
        if (mine->value != theirs->value) {
          cross(order, SpecSyncCode::CrossSummaryMismatch, pair,
                placeOf(name, mine->path, mine->field, mine->value),
                placeOf(det->name, theirs->path, theirs->field, theirs->value),
                rp.first + " repeats " + rp.second + " of " + id + " as \"" +
                    mine->value + "\", but " + det->name + " holds \"" +
                    theirs->value + "\"");
        }
      }
    }
  }
  if (s.relation == "equal") {
    for (const Element& e : det->elements) {
      if (named.count(e.id) != 0)
        continue;
      cross(order, SpecSyncCode::CrossSummaryMismatch, pair,
            placeOf(name, lst, "", std::nullopt),
            placeOf(det->name, e.item, "", e.id),
            "the detail element " + e.id + " of " + det->name +
                " is named by no row of " + lst + " (relation: equal)");
    }
  }
}

std::vector<std::string> SpecSetCheck::matchIds(const SpecDocument& doc,
                                                const std::string& place,
                                                const std::string& row) {
  const std::optional<ValueAt> v = valueAt(doc, place, row);
  return v ? specLinkIds(v->value) : std::vector<std::string>();
}

std::optional<SpecSetCheck::ValueAt>
SpecSetCheck::valueAt(const SpecDocument& doc, const std::string& place,
                      const std::string& anchor) {
  const std::optional<SpecPlaceResolution> r =
      specResolvePlaceAt(refl_, place, anchor);
  if (!r)
    return std::nullopt;
  const std::vector<std::string> paths = expand(doc, r->path);
  if (paths.size() != 1)
    return std::nullopt;
  const std::string& p = paths[0];
  std::string raw;
  if (r->kind == kSpecPlaceKindFormField) {
    raw = doc.formField(p, r->field());
  } else if (r->kind == kSpecPlaceKindContent) {
    raw = doc.content(p);
  } else if (r->kind == kSpecPlaceKindHeadline) {
    raw = doc.headline(p);
  } else if (r->kind == kSpecPlaceKindSectionId && isItem(p)) {
    raw = itemId(doc, p);
  }
  return ValueAt{p, specSetReviewed(raw), r->field()};
}

void SpecSetCheck::crossSummaryField(std::size_t order, const std::string& pair,
                                     const std::string& name,
                                     const SpecDocument& doc,
                                     const std::string& form,
                                     const FormFieldSpec& ff) {
  const std::string* raw = doc.formFieldOpt(form, ff.name);
  if (raw == nullptr || !ff.summaryOf)
    return;
  const SpecSummaryOf& s = *ff.summaryOf;
  const std::optional<CrossDetail> det = crossDetail(s);
  if (!det)
    return;
  std::unordered_set<std::string> known;
  std::vector<std::string> itemsOf;
  for (const Element& e : det->elements) {
    known.insert(e.id);
    itemsOf.push_back(e.item);
  }
  const std::string listOf = listOfElements(itemsOf);
  std::unordered_set<std::string> seen;
  for (const std::string& id : specLinkIds(specSetReviewed(*raw))) {
    const bool fresh = seen.insert(id).second;
    const bool isKnown = known.count(id) != 0;
    if (!isKnown || !fresh) {
      const std::string message =
          isKnown
              ? "form field \"" + ff.name + "\" names " + id + " twice"
              : "form field \"" + ff.name + "\" names " + id +
                    ", which is no element of " + s.detail + " in " + det->name;
      cross(order, SpecSyncCode::CrossSummaryMismatch, pair,
            placeOf(name, form, ff.name, id),
            placeOf(det->name, listOf, "", id), message);
    }
  }
  if (s.relation == "equal") {
    for (const Element& e : det->elements) {
      if (seen.count(e.id) != 0)
        continue;
      cross(order, SpecSyncCode::CrossSummaryMismatch, pair,
            placeOf(name, form, ff.name, std::nullopt),
            placeOf(det->name, e.item, "", e.id),
            "the detail element " + e.id + " of " + det->name +
                " is not named in \"" + ff.name + "\" (relation: equal)");
    }
  }
}

std::string SpecSetCheck::sidOf(const std::string& p) const {
  const std::optional<SpecResolution> r = refl_.resolve(p);
  return r && r->targetClass != nullptr ? r->targetClass->sectionId
                                        : std::string();
}

void SpecSetCheck::crossInverse(std::size_t order, const std::string& pair,
                                const std::string& name,
                                const SpecDocument& doc,
                                const std::string& form,
                                const FormFieldSpec& ff) {
  const std::string* raw = doc.formFieldOpt(form, ff.name);
  if (raw == nullptr)
    return;
  const std::string value = specSetReviewed(*raw);
  if (value.empty() || !ff.inverseOf)
    return;
  const SpecInverseOf& inv = *ff.inverseOf;
  const SpecDocumentSet& set = *set_;
  for (const std::string& b : specLinkIds(value)) {
    // The document the named entry is read in.
    std::vector<std::string> registries;
    for (const std::string& t : ff.refersTo) {
      const std::string r = firstSegment(t);
      if (!contains(registries, r))
        registries.push_back(r);
    }
    for (const std::string& registry : registries) {
      const std::string other = registryDocument(registry);
      if (other.empty() || other == name)
        continue;
      const SpecDocument& oDoc = *set.get(other);
      std::vector<std::string> targets;
      for (const std::string& t : ff.refersTo) {
        if (firstSegment(t) == registry)
          targets.push_back(t);
      }
      const std::optional<std::string> bPath = entry(oDoc, targets, b);
      if (!bPath)
        continue;
      for (const std::string& end : inv.fields) {
        const std::optional<SpecPlaceResolution> r =
            specResolvePlaceAt(refl_, end, *bPath);
        if (!r || !r->formField)
          continue;
        const FormFieldSpec endFf = *r->formField;
        // This field's entry, named as the other end names it, and read in its
        // own registry document only.
        std::unordered_set<std::string> aClasses;
        for (const std::string& t : endFf.refersTo)
          aClasses.insert(firstSegment(t));
        std::optional<std::string> a = nearestItem(form);
        while (a) {
          if (aClasses.count(sidOf(*a)) != 0)
            break;
          const std::size_t slash = a->rfind('/');
          a = slash == std::string::npos ? std::nullopt
                                         : nearestItem(a->substr(0, slash));
        }
        if (!a)
          continue;
        if (registryDocument(sidOf(*a)) != name)
          continue;
        std::optional<std::string> aId;
        for (const std::string& t : endFf.refersTo) {
          aId = identity(doc, *a, t);
          if (aId)
            break;
        }
        if (!aId)
          continue;
        const std::vector<std::string> ends = expand(oDoc, r->path);
        const std::string fld = r->field();
        bool namesBack = false;
        for (const std::string& p : ends) {
          if (contains(specLinkIds(specSetReviewed(oDoc.formField(p, fld))),
                       *aId)) {
            namesBack = true;
          }
        }
        if (!namesBack) {
          const std::string endPath = ends.empty() ? *bPath : ends[0];
          cross(order, SpecSyncCode::CrossInverseMissing, pair,
                placeOf(name, form, ff.name, b),
                placeOf(other, endPath, fld, *aId),
                "form field \"" + ff.name + "\" in " + name + " names " + b +
                    ", but " + b + " in " + other + " does not name " + *aId +
                    " back (" + join(inv.fields, ", ") + ")");
        }
      }
    }
  }
}

} // namespace som
