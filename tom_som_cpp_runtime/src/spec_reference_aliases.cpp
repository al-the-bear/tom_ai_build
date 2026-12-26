/* See src/spec_reference_aliases_internal.hpp. A port of the Dart
 * `spec_reference_aliases.dart`. */
#include "spec_reference_aliases_internal.hpp"

#include <set>

namespace som {
namespace {

bool isSpace(char c) {
  return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f' ||
         c == '\v';
}

std::string trimmedText(const std::string& s) {
  std::size_t b = 0;
  std::size_t e = s.size();
  while (b < e && isSpace(s[b]))
    b++;
  while (e > b && isSpace(s[e - 1]))
    e--;
  return s.substr(b, e - b);
}

bool isLetter(char c) {
  return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z');
}

bool isDigit(char c) { return c >= '0' && c <= '9'; }

} // namespace

// `^\s*([A-Za-z][A-Za-z0-9]*-[0-9]+)(?=\s|$)`, group 1. The pattern needs no
// backtracking: the letters and digits stop at the one hyphen, the digits at
// the first other character.
std::optional<std::string> specHeadlineNumber(const std::string& headline) {
  const std::size_t n = headline.size();
  std::size_t p = 0;
  while (p < n && isSpace(headline[p]))
    p++;
  const std::size_t start = p;
  if (p >= n || !isLetter(headline[p]))
    return std::nullopt;
  p++;
  while (p < n && (isLetter(headline[p]) || isDigit(headline[p])))
    p++;
  if (p >= n || headline[p] != '-')
    return std::nullopt;
  p++;
  if (p >= n || !isDigit(headline[p]))
    return std::nullopt;
  while (p < n && isDigit(headline[p]))
    p++;
  if (p < n && !isSpace(headline[p]))
    return std::nullopt;
  return headline.substr(start, p - start);
}

std::map<std::string, std::string>
specReferenceAliases(const std::map<std::string, std::string>& headlines) {
  std::map<std::string, std::set<std::string>> owners;
  for (const auto& [id, headline] : headlines) {
    const std::string text = trimmedText(headline);
    if (text.empty())
      continue;
    owners[text].insert(id);
    const std::optional<std::string> number = specHeadlineNumber(text);
    if (number.has_value() && *number != text)
      owners[*number].insert(id);
  }
  std::map<std::string, std::string> out;
  for (const auto& [name, ids] : owners) {
    if (ids.size() == 1 && headlines.count(name) == 0)
      out[name] = *ids.begin();
  }
  return out;
}

} // namespace som
