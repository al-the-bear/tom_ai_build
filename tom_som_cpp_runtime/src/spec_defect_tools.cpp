/* spec_defect_tools — see include/spec_defect_tools.hpp: the criteria and
 * examples of a document set. */
#include "spec_defect_tools.hpp"

#include <algorithm>

#include "som_json.hpp"
#include "spec_major_baseline.hpp"

namespace som {

namespace {

std::vector<std::string> split(const std::string& s, char sep) {
  std::vector<std::string> out;
  std::size_t from = 0;
  for (;;) {
    const std::size_t at = s.find(sep, from);
    out.push_back(s.substr(from, at == std::string::npos ? std::string::npos
                                                         : at - from));
    if (at == std::string::npos)
      return out;
    from = at + 1;
  }
}

bool allDigits(const std::string& s) {
  if (s.empty())
    return false;
  for (char c : s) {
    if (c < '0' || c > '9')
      return false;
  }
  return true;
}

/* `^(.*)-(\d+)$`: the stem and the number. */
std::optional<std::pair<std::string, std::string>>
numbered(const std::string& s) {
  const std::size_t at = s.rfind('-');
  if (at == std::string::npos || !allDigits(s.substr(at + 1)))
    return std::nullopt;
  return std::make_pair(s.substr(0, at), s.substr(at + 1));
}

int compareNumbers(const std::string& a, const std::string& b) {
  std::size_t i = 0, j = 0;
  while (i + 1 < a.size() && a[i] == '0')
    i++;
  while (j + 1 < b.size() && b[j] == '0')
    j++;
  const std::string x = a.substr(i), y = b.substr(j);
  if (x.size() != y.size())
    return x.size() < y.size() ? -1 : 1;
  return x.compare(y) < 0 ? -1 : (x == y ? 0 : 1);
}

/* Paths compared segment by segment, a list item's number numerically. */
int byOrder(const std::string& a, const std::string& b) {
  const std::vector<std::string> x = split(a, '/'), y = split(b, '/');
  for (std::size_t i = 0; i < x.size() && i < y.size(); i++) {
    if (x[i] == y[i])
      continue;
    const auto mx = numbered(x[i]);
    const auto my = numbered(y[i]);
    if (mx && my && mx->first == my->first)
      return compareNumbers(mx->second, my->second);
    return x[i].compare(y[i]) < 0 ? -1 : 1;
  }
  return x.size() == y.size() ? 0 : (x.size() < y.size() ? -1 : 1);
}

std::string trim(const std::string& s) {
  auto space = [](char c) {
    return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f' ||
           c == '\v';
  };
  std::size_t a = 0, b = s.size();
  while (a < b && space(s[a]))
    a++;
  while (b > a && space(s[b - 1]))
    b--;
  return s.substr(a, b - a);
}

const std::string* kindOfList(const std::string& listId) {
  for (const auto& kv : specCriterionLists()) {
    if (kv.first == listId)
      return &kv.second;
  }
  return nullptr;
}

} // namespace

const std::vector<std::pair<std::string, std::string>>& specCriterionLists() {
  static const std::vector<std::pair<std::string, std::string>> lists = {
      {"FACRIT-CRIT-LST", "criterion"}, {"FAEXM-EXAM-LST", "example"},
      {"ACE-CRIT-LST", "criterion"},    {"RQTSC-TEST-LST", "testCase"},
      {"RULEXM-EXAM-LST", "example"},   {"INTESC-TEST-LST", "scenario"}};
  return lists;
}

std::string SpecCriterion::toJson() const {
  return "{\"document\":" + jsonEncodeStr(document) +
         ",\"path\":" + jsonEncodeStr(path) +
         ",\"sectionId\":" + jsonEncodeStr(sectionId) +
         ",\"kind\":" + jsonEncodeStr(kind) +
         ",\"item\":" + jsonEncodeStr(item) +
         ",\"itemId\":" + jsonEncodeStr(itemId) +
         ",\"origin\":" + (origin ? jsonEncodeStr(*origin) : "null") + "}";
}

std::vector<SpecCriterion>
specCriteria(const std::map<std::string, SpecDocument>& documents) {
  std::vector<SpecCriterion> out;
  for (const auto& kv : documents) {
    const std::string& name = kv.first;
    const SpecDocument& doc = kv.second;
    std::vector<std::string> lists;
    for (const std::string& l : doc.listPaths()) {
      if (kindOfList(split(l, '/').back()) != nullptr)
        lists.push_back(l);
    }
    std::stable_sort(lists.begin(), lists.end(),
                     [](const std::string& a, const std::string& b) {
                       return byOrder(a, b) < 0;
                     });
    for (const std::string& list : lists) {
      const std::string kind = *kindOfList(split(list, '/').back());
      const std::vector<std::string> segments = split(list, '/');
      std::string item = segments.front();
      for (std::size_t i = segments.size() >= 2 ? segments.size() - 2 : 0;
           i > 0; i--) {
        if (numbered(segments[i])) {
          item.clear();
          for (std::size_t k = 0; k <= i; k++)
            item += (k == 0 ? "" : "/") + segments[k];
          break;
        }
      }
      for (const std::string& entry : doc.listItems(list)) {
        const std::string origin =
            trim(doc.formField(entry + "/content", "origin"));
        SpecCriterion c;
        c.document = name;
        c.path = entry;
        c.sectionId = specItemIdOf(doc, entry);
        c.kind = kind;
        c.item = item;
        c.itemId = item.find('/') != std::string::npos ? specItemIdOf(doc, item)
                                                       : item;
        if (!origin.empty())
          c.origin = origin;
        out.push_back(c);
      }
    }
  }
  return out;
}

} // namespace som
