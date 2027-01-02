/* Helpers shared by the round end, the section history and the release
 * report (spec_round_end.cpp, spec_section_history.cpp,
 * spec_release_report.cpp): building JSON values, reading them, and the
 * string operations of the Dart reference (UTF-8 code points, Dart's white
 * space). Internal to the runtime. */
#ifndef SPEC_ROUND_END_INTERNAL_HPP
#define SPEC_ROUND_END_INTERNAL_HPP

#include <optional>
#include <string>
#include <utility>
#include <vector>

#include "som_json.hpp"
#include "spec_json_schema.hpp"

namespace som {
namespace rj {

inline JsonPtr null() { return std::make_shared<Json>(JsonType::Null); }

inline JsonPtr str(const std::string& s) {
  JsonPtr v = std::make_shared<Json>(JsonType::Str);
  v->str = s;
  return v;
}

inline JsonPtr optStr(const std::optional<std::string>& s) {
  return s ? str(*s) : null();
}

inline JsonPtr integer(long long n) {
  JsonPtr v = std::make_shared<Json>(JsonType::Int);
  v->integer = n;
  return v;
}

inline JsonPtr boolean(bool b) {
  JsonPtr v = std::make_shared<Json>(JsonType::Bool);
  v->boolean = b;
  return v;
}

inline JsonPtr arr() { return std::make_shared<Json>(JsonType::Array); }

inline JsonPtr obj() { return std::make_shared<Json>(JsonType::Object); }

inline JsonPtr strs(const std::vector<std::string>& v) {
  JsonPtr a = arr();
  for (const std::string& s : v)
    a->array.push_back(str(s));
  return a;
}

/* A mutable copy handle of a shared value (the values are never changed
 * once built, so sharing is safe). */
inline JsonPtr share(const JsonRef& v) {
  return v == nullptr ? null() : std::const_pointer_cast<Json>(v);
}

inline void put(const JsonPtr& o, const std::string& k, const JsonRef& v) {
  o->object.emplace_back(k, share(v));
}

inline std::string encode(const JsonRef& v) {
  return v == nullptr ? "null" : specJsonEncode(*v);
}

inline bool isNull(const JsonRef& v) {
  return v == nullptr || v->type == JsonType::Null;
}

/* The string at `key`, or nullopt when it is no string. */
inline std::optional<std::string> optStrAt(const JsonRef& v,
                                           const std::string& key) {
  const std::string* s = jsonAsStr(jsonGet(v, key));
  return s ? std::optional<std::string>(*s) : std::nullopt;
}

/* Whether `v` has the key `key` (null or not). */
inline bool has(const JsonRef& v, const std::string& key) {
  if (v == nullptr || v->type != JsonType::Object)
    return false;
  for (const auto& m : v->object) {
    if (m.first == key)
      return true;
  }
  return false;
}

/* Dart's `'$v'` of a JSON value: a string as it is, null `null`, anything
 * else its JSON form. */
inline std::string interp(const JsonRef& v) {
  if (v == nullptr)
    return "null";
  if (v->type == JsonType::Str)
    return v->str;
  return specJsonEncode(*v);
}

/* ---- strings as Dart reads them ----------------------------------------- */

/* The code point at `i` of the UTF-8 text `s` and its length in bytes. */
inline std::pair<unsigned, std::size_t> codePointAt(const std::string& s,
                                                    std::size_t i) {
  const unsigned char c = static_cast<unsigned char>(s[i]);
  std::size_t n = c < 0x80 ? 1 : (c >> 5) == 6 ? 2 : (c >> 4) == 14 ? 3 : 4;
  if (i + n > s.size())
    n = 1;
  unsigned cp = n == 1   ? c
                : n == 2 ? (c & 0x1F)
                : n == 3 ? (c & 0x0F)
                         : (c & 0x07);
  for (std::size_t k = 1; k < n; k++)
    cp = (cp << 6) | (static_cast<unsigned char>(s[i + k]) & 0x3F);
  return {cp, n};
}

/* Whether `cp` is white space as Dart's `trim` and `\s` read it. */
inline bool isDartSpace(unsigned cp) {
  return cp == 0x09 || cp == 0x0A || cp == 0x0B || cp == 0x0C || cp == 0x0D ||
         cp == 0x20 || cp == 0x85 || cp == 0xA0 || cp == 0x1680 ||
         (cp >= 0x2000 && cp <= 0x200A) || cp == 0x2028 || cp == 0x2029 ||
         cp == 0x202F || cp == 0x205F || cp == 0x3000 || cp == 0xFEFF;
}

/* `s` without the white space at its end (Dart's
 * `trimRight`). */
inline std::string trimRight(const std::string& s) {
  std::size_t end = 0, i = 0;
  while (i < s.size()) {
    auto cp = codePointAt(s, i);
    i += cp.second;
    if (!isDartSpace(cp.first))
      end = i;
  }
  return s.substr(0, end);
}

inline std::string trimLeft(const std::string& s) {
  std::size_t i = 0;
  while (i < s.size()) {
    auto cp = codePointAt(s, i);
    if (!isDartSpace(cp.first))
      break;
    i += cp.second;
  }
  return s.substr(i);
}

inline std::string trim(const std::string& s) { return trimLeft(trimRight(s)); }

/* Whether `s` is empty or white space alone (`s.trim().isEmpty`). */
inline bool isBlank(const std::string& s) { return trimRight(s).empty(); }

inline std::vector<std::string> split(const std::string& s, char sep) {
  std::vector<std::string> out;
  std::size_t start = 0;
  for (;;) {
    std::size_t at = s.find(sep, start);
    if (at == std::string::npos) {
      out.push_back(s.substr(start));
      return out;
    }
    out.push_back(s.substr(start, at - start));
    start = at + 1;
  }
}

inline std::string join(const std::vector<std::string>& v,
                        const std::string& sep) {
  std::string out;
  for (std::size_t i = 0; i < v.size(); i++)
    out += (i == 0 ? "" : sep) + v[i];
  return out;
}

inline bool startsWith(const std::string& s, const std::string& p) {
  return s.size() >= p.size() && s.compare(0, p.size(), p) == 0;
}

} // namespace rj
} // namespace som

#endif // SPEC_ROUND_END_INTERNAL_HPP
