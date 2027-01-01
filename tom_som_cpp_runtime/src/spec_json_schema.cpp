/* spec_json_schema — see include/spec_json_schema.hpp. A port of the Dart
 * reference `spec_json_schema.dart` (SpecSchemaResolver,
 * SpecJsonSchemaChecker, specJsonPath); the canonical writing's schema view is
 * not ported. */
#include "spec_json_schema.hpp"

#include <cctype>
#include <cmath>
#include <fstream>
#include <regex>
#include <sstream>
#include <unistd.h>

#include "som_util.hpp"
#include "spec_document_yaml.hpp"

namespace som {

namespace {

/* ---- small JSON helpers -------------------------------------------------- */

std::string trimWs(const std::string& s) {
  std::size_t a = 0, b = s.size();
  while (a < b && std::isspace(static_cast<unsigned char>(s[a])) != 0)
    a++;
  while (b > a && std::isspace(static_cast<unsigned char>(s[b - 1])) != 0)
    b--;
  return s.substr(a, b - a);
}

const JsonPtr* objFind(const Json& obj, const std::string& key) {
  if (obj.type != JsonType::Object)
    return nullptr;
  for (const auto& kv : obj.object) {
    if (kv.first == key)
      return &kv.second;
  }
  return nullptr;
}

JsonRef objGet(const JsonRef& obj, const std::string& key) {
  if (obj == nullptr)
    return nullptr;
  const JsonPtr* p = objFind(*obj, key);
  return p == nullptr ? nullptr : JsonRef(*p);
}

bool isNum(const JsonRef& v) {
  return v != nullptr &&
         (v->type == JsonType::Int || v->type == JsonType::Float);
}

double numValue(const Json& v) {
  return v.type == JsonType::Int ? static_cast<double>(v.integer) : v.real;
}

bool isMapOrBool(const JsonRef& v) {
  return v != nullptr &&
         (v->type == JsonType::Object || v->type == JsonType::Bool);
}

/* `'$v'` of a Dart value read from JSON: a string as itself, else its JSON. */
std::string interpolate(const JsonRef& v) {
  if (v == nullptr)
    return "null";
  if (v->type == JsonType::Str)
    return v->str;
  if (v->type == JsonType::Int || v->type == JsonType::Float)
    return specDartNumber(*v);
  return specJsonEncode(*v);
}

std::string replaceAll(std::string s, const std::string& from,
                       const std::string& to) {
  std::size_t at = 0;
  while ((at = s.find(from, at)) != std::string::npos) {
    s.replace(at, from.size(), to);
    at += to.size();
  }
  return s;
}

std::vector<std::string> splitOn(const std::string& s, char sep) {
  std::vector<std::string> out;
  std::size_t from = 0;
  for (;;) {
    std::size_t at = s.find(sep, from);
    out.push_back(s.substr(from, at == std::string::npos ? std::string::npos
                                                         : at - from));
    if (at == std::string::npos)
      break;
    from = at + 1;
  }
  return out;
}

int hexValue(char c) {
  if (c >= '0' && c <= '9')
    return c - '0';
  if (c >= 'a' && c <= 'f')
    return c - 'a' + 10;
  if (c >= 'A' && c <= 'F')
    return c - 'A' + 10;
  return -1;
}

std::string percentDecode(const std::string& s) {
  std::string out;
  for (std::size_t i = 0; i < s.size(); i++) {
    if (s[i] == '%' && i + 2 < s.size() && hexValue(s[i + 1]) >= 0 &&
        hexValue(s[i + 2]) >= 0) {
      out.push_back(
          static_cast<char>(hexValue(s[i + 1]) * 16 + hexValue(s[i + 2])));
      i += 2;
    } else {
      out.push_back(s[i]);
    }
  }
  return out;
}

/* ---- URIs (the RFC 3986 subset the resolver needs) ----------------------- */

struct Uri {
  std::string scheme; // lower case, "" when none
  bool hasAuthority = false;
  std::string authority;
  std::string path;
  bool hasQuery = false;
  std::string query;
  bool hasFragment = false;
  std::string fragment;

  static Uri parse(const std::string& s) {
    Uri u;
    std::size_t i = 0;
    std::size_t colon = s.find(':');
    if (colon != std::string::npos && colon > 0) {
      bool ok = std::isalpha(static_cast<unsigned char>(s[0])) != 0;
      for (std::size_t k = 1; ok && k < colon; k++) {
        char c = s[k];
        ok = std::isalnum(static_cast<unsigned char>(c)) != 0 || c == '+' ||
             c == '-' || c == '.';
      }
      if (ok) {
        for (std::size_t k = 0; k < colon; k++)
          u.scheme.push_back(static_cast<char>(
              std::tolower(static_cast<unsigned char>(s[k]))));
        i = colon + 1;
      }
    }
    if (s.compare(i, 2, "//") == 0) {
      u.hasAuthority = true;
      std::size_t end = s.find_first_of("/?#", i + 2);
      if (end == std::string::npos)
        end = s.size();
      u.authority = s.substr(i + 2, end - i - 2);
      i = end;
    }
    std::size_t end = s.find_first_of("?#", i);
    if (end == std::string::npos)
      end = s.size();
    u.path = s.substr(i, end - i);
    i = end;
    if (i < s.size() && s[i] == '?') {
      std::size_t f = s.find('#', i);
      if (f == std::string::npos)
        f = s.size();
      u.hasQuery = true;
      u.query = s.substr(i + 1, f - i - 1);
      i = f;
    }
    if (i < s.size() && s[i] == '#') {
      u.hasFragment = true;
      u.fragment = s.substr(i + 1);
    }
    if (!u.scheme.empty())
      u.path = removeDotSegments(u.path);
    return u;
  }

  static std::string removeDotSegments(const std::string& path) {
    if (path.find('.') == std::string::npos)
      return path;
    std::vector<std::string> out;
    std::vector<std::string> segs = splitOn(path, '/');
    bool absolute = !path.empty() && path[0] == '/';
    for (std::size_t k = absolute ? 1 : 0; k < segs.size(); k++) {
      const std::string& seg = segs[k];
      bool last = k + 1 == segs.size();
      if (seg == ".") {
        if (last)
          out.emplace_back("");
      } else if (seg == "..") {
        if (!out.empty())
          out.pop_back();
        if (last)
          out.emplace_back("");
      } else {
        out.push_back(seg);
      }
    }
    std::string r = absolute ? "/" : "";
    for (std::size_t k = 0; k < out.size(); k++) {
      if (k > 0)
        r += "/";
      r += out[k];
    }
    return r;
  }

  /* RFC 3986 §5.2.2: `ref` resolved against this base. */
  Uri resolve(const Uri& ref) const {
    Uri t;
    if (!ref.scheme.empty()) {
      t = ref;
      t.path = removeDotSegments(ref.path);
      return t;
    }
    t.scheme = scheme;
    if (ref.hasAuthority) {
      t.hasAuthority = true;
      t.authority = ref.authority;
      t.path = removeDotSegments(ref.path);
      t.hasQuery = ref.hasQuery;
      t.query = ref.query;
    } else {
      t.hasAuthority = hasAuthority;
      t.authority = authority;
      if (ref.path.empty()) {
        t.path = path;
        t.hasQuery = ref.hasQuery || hasQuery;
        t.query = ref.hasQuery ? ref.query : query;
      } else {
        if (ref.path[0] == '/') {
          t.path = removeDotSegments(ref.path);
        } else {
          std::string merged;
          if (hasAuthority && path.empty()) {
            merged = "/" + ref.path;
          } else {
            std::size_t slash = path.rfind('/');
            merged = (slash == std::string::npos ? std::string()
                                                 : path.substr(0, slash + 1)) +
                     ref.path;
          }
          t.path = removeDotSegments(merged);
        }
        t.hasQuery = ref.hasQuery;
        t.query = ref.query;
      }
    }
    t.hasFragment = ref.hasFragment;
    t.fragment = ref.fragment;
    return t;
  }

  std::string toString() const {
    std::string s;
    if (!scheme.empty())
      s += scheme + ":";
    if (hasAuthority)
      s += "//" + authority;
    s += path;
    if (hasQuery)
      s += "?" + query;
    if (hasFragment)
      s += "#" + fragment;
    return s;
  }

  std::string toFilePath() const { return percentDecode(path); }
};

/* `Uri.file(path).toString()` for an absolute POSIX path. */
std::string fileUri(const std::string& path) {
  static const std::string keep =
      "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
      "-._~!$&'()*+,;=:@/";
  std::string out = "file://";
  for (char ch : path) {
    unsigned char c = static_cast<unsigned char>(ch);
    if (keep.find(ch) != std::string::npos) {
      out.push_back(ch);
    } else {
      static const char* hex = "0123456789ABCDEF";
      out.push_back('%');
      out.push_back(hex[c >> 4]);
      out.push_back(hex[c & 15]);
    }
  }
  return out;
}

/* `File(path).absolute.path`: the current folder prefixed to a relative path
 * (no normalisation, as Dart's). */
std::string absolutePath(const std::string& path) {
  if (!path.empty() && path[0] == '/')
    return path;
  char buf[4096];
  if (getcwd(buf, sizeof buf) == nullptr)
    return path;
  return std::string(buf) + "/" + path;
}

bool readText(const std::string& path, std::string* out) {
  std::ifstream in(path, std::ios::binary);
  if (!in)
    return false;
  std::ostringstream ss;
  ss << in.rdbuf();
  if (in.bad())
    return false;
  *out = ss.str();
  return true;
}

JsonRef decodeSchema(const std::string& text) {
  std::string err;
  JsonPtr decoded = jsonParse(text, &err);
  if (decoded == nullptr)
    return nullptr;
  if (decoded->type == JsonType::Object || decoded->type == JsonType::Bool)
    return decoded;
  return nullptr;
}

/* The number of Unicode code points of UTF-8 `s`. */
std::size_t runeCount(const std::string& s) {
  std::size_t n = 0;
  for (char ch : s) {
    if ((static_cast<unsigned char>(ch) & 0xC0) != 0x80)
      n++;
  }
  return n;
}

bool isInteger(const Json& v) {
  if (v.type == JsonType::Int)
    return true;
  return v.type == JsonType::Float && std::isfinite(v.real) &&
         v.real == std::trunc(v.real);
}

bool isType(const JsonRef& v, const std::string& type) {
  JsonType t = v == nullptr ? JsonType::Null : v->type;
  if (type == "null")
    return t == JsonType::Null;
  if (type == "boolean")
    return t == JsonType::Bool;
  if (type == "string")
    return t == JsonType::Str;
  if (type == "array")
    return t == JsonType::Array;
  if (type == "object")
    return t == JsonType::Object;
  if (type == "number")
    return t == JsonType::Int || t == JsonType::Float;
  if (type == "integer")
    return v != nullptr && isInteger(*v);
  return false;
}

std::string typeName(const JsonRef& v) {
  if (v == nullptr)
    return "null";
  switch (v->type) {
  case JsonType::Null:
    return "null";
  case JsonType::Bool:
    return "boolean";
  case JsonType::Str:
    return "string";
  case JsonType::Array:
    return "array";
  case JsonType::Object:
    return "object";
  case JsonType::Int:
  case JsonType::Float:
    return isInteger(*v) ? "integer" : "number";
  }
  return "value";
}

bool jsonEqual(const JsonRef& a, const JsonRef& b) {
  JsonType ta = a == nullptr ? JsonType::Null : a->type;
  JsonType tb = b == nullptr ? JsonType::Null : b->type;
  bool na = ta == JsonType::Int || ta == JsonType::Float;
  bool nb = tb == JsonType::Int || tb == JsonType::Float;
  if (na && nb) {
    if (ta == JsonType::Int && tb == JsonType::Int)
      return a->integer == b->integer;
    return numValue(*a) == numValue(*b);
  }
  if (ta != tb)
    return false;
  switch (ta) {
  case JsonType::Null:
    return true;
  case JsonType::Bool:
    return a->boolean == b->boolean;
  case JsonType::Str:
    return a->str == b->str;
  case JsonType::Array:
    if (a->array.size() != b->array.size())
      return false;
    for (std::size_t i = 0; i < a->array.size(); i++) {
      if (!jsonEqual(a->array[i], b->array[i]))
        return false;
    }
    return true;
  case JsonType::Object:
    if (a->object.size() != b->object.size())
      return false;
    for (const auto& kv : a->object) {
      const JsonPtr* other = objFind(*b, kv.first);
      if (other == nullptr || !jsonEqual(kv.second, *other))
        return false;
    }
    return true;
  default:
    return false;
  }
}

/* A number as the messages print it: an integral value as a whole number. */
std::string numberText(const Json& n) {
  if (isInteger(n)) {
    if (n.type == JsonType::Int)
      return formatI64(n.integer);
    if (std::fabs(n.real) < 1e15)
      return formatI64(static_cast<long long>(n.real));
  }
  return specDartNumber(n);
}

bool formatHolds(const std::string& format, const std::string& value) {
  if (format == "date") {
    if (value.size() != 10 || value[4] != '-' || value[7] != '-')
      return false;
    for (std::size_t i : {0, 1, 2, 3, 5, 6, 8, 9}) {
      if (value[i] < '0' || value[i] > '9')
        return false;
    }
    int year = std::stoi(value.substr(0, 4));
    int month = std::stoi(value.substr(5, 2));
    int day = std::stoi(value.substr(8, 2));
    if (month < 1 || month > 12 || day < 1)
      return false;
    static const int days[] = {31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31};
    bool leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;
    int max = month == 2 && leap ? 29 : days[month - 1];
    return day <= max;
  }
  if (format == "uri") {
    // ^[A-Za-z][A-Za-z0-9+.\-]*:[^\s]*$
    if (value.empty() ||
        std::isalpha(static_cast<unsigned char>(value[0])) == 0)
      return false;
    std::size_t i = 1;
    while (i < value.size() &&
           (std::isalnum(static_cast<unsigned char>(value[i])) != 0 ||
            value[i] == '+' || value[i] == '.' || value[i] == '-'))
      i++;
    if (i >= value.size() || value[i] != ':')
      return false;
    for (i++; i < value.size(); i++) {
      char c = value[i];
      if (c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f' ||
          c == '\v')
        return false;
    }
    return true;
  }
  return true;
}

} // namespace

/* ---- public helpers ------------------------------------------------------ */

std::string specJsonPointerEscape(const std::string& key) {
  return replaceAll(replaceAll(key, "~", "~0"), "/", "~1");
}

std::string specDartNumber(const Json& number) {
  if (number.type == JsonType::Int)
    return formatI64(number.integer);
  double d = number.type == JsonType::Float ? number.real : 0.0;
  if (std::isnan(d))
    return "NaN";
  if (std::isinf(d))
    return d > 0 ? "Infinity" : "-Infinity";
  return specYamlFormatYamlFloat(d);
}

std::string specJsonEncode(const Json& v) {
  switch (v.type) {
  case JsonType::Null:
    return "null";
  case JsonType::Bool:
    return v.boolean ? "true" : "false";
  case JsonType::Int:
  case JsonType::Float:
    return specDartNumber(v);
  case JsonType::Str:
    return jsonEncodeStr(v.str);
  case JsonType::Array: {
    std::string out = "[";
    for (std::size_t i = 0; i < v.array.size(); i++) {
      if (i > 0)
        out += ",";
      out += v.array[i] == nullptr ? "null" : specJsonEncode(*v.array[i]);
    }
    return out + "]";
  }
  case JsonType::Object: {
    std::string out = "{";
    for (std::size_t i = 0; i < v.object.size(); i++) {
      if (i > 0)
        out += ",";
      out +=
          jsonEncodeStr(v.object[i].first) + ":" +
          (v.object[i].second == nullptr ? "null"
                                         : specJsonEncode(*v.object[i].second));
    }
    return out + "}";
  }
  }
  return "null";
}

std::string specJsonPath(const std::string& pointer, const JsonRef& value) {
  if (pointer.empty())
    return "$";
  std::string out = "$";
  JsonRef current = value;
  std::vector<std::string> raws = splitOn(pointer.substr(1), '/');
  for (const std::string& raw : raws) {
    std::string segment = replaceAll(replaceAll(raw, "~1", "/"), "~0", "~");
    if (current != nullptr && current->type == JsonType::Array) {
      out += "[" + segment + "]";
      std::optional<long long> index = parseI64(segment);
      current = index.has_value() && *index >= 0 &&
                        static_cast<std::size_t>(*index) < current->array.size()
                    ? JsonRef(current->array[static_cast<std::size_t>(*index)])
                    : nullptr;
    } else {
      bool plain = !segment.empty() &&
                   (std::isalpha(static_cast<unsigned char>(segment[0])) != 0 ||
                    segment[0] == '_');
      for (std::size_t i = 1; plain && i < segment.size(); i++) {
        char c = segment[i];
        plain = std::isalnum(static_cast<unsigned char>(c)) != 0 || c == '_' ||
                c == '-';
      }
      if (plain) {
        out += "." + segment;
      } else {
        out += "['" + replaceAll(segment, "'", "\\'") + "']";
      }
      current = objGet(current, segment);
    }
  }
  return out;
}

/* ---- resolver ------------------------------------------------------------ */

const std::map<std::string, std::string>& specBundledJsonSchemas() {
  static const std::map<std::string, std::string> map(
      specBundledJsonSchemaList().begin(), specBundledJsonSchemaList().end());
  return map;
}

SpecSchemaResolver::SpecSchemaResolver() : bundled(specBundledJsonSchemas()) {}

SpecSchemaResolver::SpecSchemaResolver(
    std::vector<std::string> overrideDirs, std::string baseDir,
    std::optional<std::map<std::string, std::string>> bundled)
    : overrideDirs(std::move(overrideDirs)), baseDir(std::move(baseDir)),
      bundled(bundled ? std::move(*bundled) : specBundledJsonSchemas()) {}

bool SpecSchemaResolver::isSchemaId(const std::string& value) {
  // ^[A-Za-z][A-Za-z0-9+.\-]+:
  if (value.empty() || std::isalpha(static_cast<unsigned char>(value[0])) == 0)
    return false;
  std::size_t i = 1;
  while (i < value.size() &&
         (std::isalnum(static_cast<unsigned char>(value[i])) != 0 ||
          value[i] == '+' || value[i] == '.' || value[i] == '-'))
    i++;
  return i >= 2 && i < value.size() && value[i] == ':';
}

std::string SpecSchemaResolver::withoutFragment(const std::string& uri) {
  std::size_t hash = uri.find('#');
  return hash == std::string::npos ? uri : uri.substr(0, hash);
}

std::optional<std::string>
SpecSchemaResolver::overrideRelativePath(const std::string& id) {
  Uri uri = Uri::parse(withoutFragment(id));
  std::vector<std::string> segments;
  for (const std::string& s : splitOn(uri.path, '/')) {
    if (!s.empty())
      segments.push_back(s);
  }
  if (segments.size() < 3)
    return std::nullopt;
  const std::string& a = segments[segments.size() - 3];
  const std::string& b = segments[segments.size() - 2];
  const std::string& c = segments[segments.size() - 1];
  if (c != a + ".schema.json")
    return std::nullopt;
  return a + "/" + b + "/" + c;
}

SpecResolvedSchemaRef
SpecSchemaResolver::resolve(const std::string& schemaValue) const {
  std::string value = trimWs(schemaValue);
  if (isSchemaId(value)) {
    Uri uri = Uri::parse(value);
    if (uri.scheme == "file")
      return readFile(uri.toFilePath(), "path");
    return lookupId(value);
  }
  std::string base = baseDir;
  if (base.empty())
    base = absolutePath(".");
  return readFile(
      !value.empty() && value[0] == '/' ? value : base + "/" + value, "path");
}

SpecResolvedSchemaRef
SpecSchemaResolver::lookupId(const std::string& id) const {
  std::string key = "id:" + withoutFragment(id);
  auto it = cache_.find(key);
  if (it != cache_.end())
    return it->second;
  SpecResolvedSchemaRef found = lookupIdUncached(withoutFragment(id));
  cache_[key] = found;
  return found;
}

SpecResolvedSchemaRef
SpecSchemaResolver::lookupIdUncached(const std::string& id) const {
  std::optional<std::string> relative = overrideRelativePath(id);
  if (relative.has_value()) {
    for (const std::string& dir : overrideDirs) {
      SpecResolvedSchemaRef found = readFile(dir + "/" + *relative, "override");
      if (found == nullptr || found->schema == nullptr ||
          found->schema->type != JsonType::Object)
        continue;
      JsonRef sid = objGet(found->schema, "$id");
      if (sid != nullptr && sid->type == JsonType::Str &&
          withoutFragment(sid->str) == id)
        return found;
    }
  }
  auto it = bundled.find(id);
  if (it == bundled.end())
    return nullptr;
  JsonRef decoded = decodeSchema(it->second);
  if (decoded == nullptr)
    return nullptr;
  auto r = std::make_shared<SpecResolvedSchema>();
  r->schema = decoded;
  r->uri = id;
  r->source = "bundled";
  return r;
}

SpecResolvedSchemaRef
SpecSchemaResolver::readFile(const std::string& path,
                             const std::string& source) const {
  std::string absolute = absolutePath(path);
  std::string key = "file:" + source + ":" + absolute;
  auto it = cache_.find(key);
  if (it != cache_.end())
    return it->second;
  SpecResolvedSchemaRef result;
  std::string text;
  if (readText(absolute, &text)) {
    JsonRef decoded = decodeSchema(text);
    if (decoded != nullptr) {
      auto r = std::make_shared<SpecResolvedSchema>();
      r->schema = decoded;
      JsonRef sid = objGet(decoded, "$id");
      r->uri = sid != nullptr && sid->type == JsonType::Str
                   ? withoutFragment(sid->str)
                   : fileUri(absolute);
      r->source = source;
      r->file = absolute;
      result = r;
    }
  }
  cache_[key] = result;
  return result;
}

/* ---- checker ------------------------------------------------------------- */

namespace {

/* One schema document: its root, the URI its `$ref`s resolve against, the name
 * it is shown by in a finding, and whether it is draft-07. */
struct Resource {
  JsonRef root;
  std::string uri;
  std::string display;
  bool draft07 = false;

  Resource(JsonRef r, std::string u, std::string d)
      : root(std::move(r)), uri(std::move(u)), display(std::move(d)) {
    if (root != nullptr && root->type == JsonType::Object) {
      draft07 = interpolate(objGet(root, "$schema")).find("draft-07") !=
                std::string::npos;
    }
  }
};

using ResourceRef = std::shared_ptr<Resource>;

/* One schema as the checker walks it. */
struct Loc {
  ResourceRef res;
  JsonRef node;
  std::string pointer;

  Loc at(const std::string& key, const JsonRef& child) const {
    return Loc{res, child, pointer + "/" + specJsonPointerEscape(key)};
  }
};

} // namespace

struct SpecJsonSchemaChecker::Impl {
  const SpecSchemaResolver& resolver;
  // A present key with a null value: a `$ref` document that resolved to none.
  std::map<std::string, ResourceRef> resources;
  std::vector<SpecJsonSchemaUnsupported> unsupported;
  std::set<std::string> unsupportedSeen;

  explicit Impl(const SpecSchemaResolver& r) : resolver(r) {}

  ResourceRef resource(const SpecResolvedSchema& schema,
                       const std::string& name) {
    std::string key = "root:" + schema.uri;
    auto it = resources.find(key);
    if (it != resources.end())
      return it->second;
    auto res = std::make_shared<Resource>(schema.schema, schema.uri, name);
    resources[key] = res;
    return res;
  }

  static void references(const JsonRef& n, std::vector<std::string>& out) {
    if (n == nullptr)
      return;
    if (n->type == JsonType::Object) {
      JsonRef ref = objGet(n, "$ref");
      if (ref != nullptr && ref->type == JsonType::Str)
        out.push_back(ref->str);
      for (const auto& kv : n->object) {
        if (kv.first == "enum" || kv.first == "const")
          continue;
        references(kv.second, out);
      }
    } else if (n->type == JsonType::Array) {
      for (const auto& e : n->array)
        references(e, out);
    }
  }

  std::optional<Loc> resolveRef(const ResourceRef& from,
                                const std::string& ref) {
    std::size_t hash = ref.find('#');
    std::string docPart = hash == std::string::npos ? ref : ref.substr(0, hash);
    std::string fragment =
        hash == std::string::npos ? std::string() : ref.substr(hash + 1);
    ResourceRef res;
    if (docPart.empty()) {
      res = from;
    } else {
      Uri base = Uri::parse(from->uri);
      Uri target = Uri::parse(docPart);
      std::string absolute =
          SpecSchemaResolver::withoutFragment(base.resolve(target).toString());
      auto it = resources.find(absolute);
      if (it != resources.end()) {
        res = it->second;
      } else {
        Uri uri = Uri::parse(absolute);
        SpecResolvedSchemaRef found = uri.scheme == "file"
                                          ? resolver.readFile(uri.toFilePath())
                                          : resolver.lookupId(absolute);
        if (found != nullptr)
          res = std::make_shared<Resource>(found->schema, found->uri, absolute);
        resources[absolute] = res;
      }
      if (res == nullptr)
        return std::nullopt;
    }
    if (fragment.empty())
      return Loc{res, res->root, ""};
    if (fragment[0] != '/')
      return std::nullopt;
    JsonRef node = res->root;
    std::string pointer;
    for (const std::string& raw : splitOn(fragment.substr(1), '/')) {
      std::string key =
          percentDecode(replaceAll(replaceAll(raw, "~1", "/"), "~0", "~"));
      pointer += "/" + specJsonPointerEscape(key);
      if (node != nullptr && node->type == JsonType::Object &&
          objFind(*node, key) != nullptr) {
        node = objGet(node, key);
      } else if (node != nullptr && node->type == JsonType::Array &&
                 parseI64(key).has_value()) {
        long long i = *parseI64(key);
        if (i < 0 || static_cast<std::size_t>(i) >= node->array.size())
          return std::nullopt;
        node = node->array[static_cast<std::size_t>(i)];
      } else {
        return std::nullopt;
      }
    }
    return Loc{res, node, pointer};
  }

  void unsupportedAt(const Loc& loc, const std::string& keyword) {
    std::string location = loc.res->display + "#" + loc.pointer;
    if (unsupportedSeen.insert(location + " " + keyword).second)
      unsupported.push_back(SpecJsonSchemaUnsupported{keyword, location});
  }

  bool passes(const Loc& loc, const JsonRef& instance,
              const std::string& pointer, const JsonRef& root) {
    std::vector<SpecJsonSchemaError> errors;
    validate(loc, instance, pointer, root, errors);
    return errors.empty();
  }

  void validate(const Loc& loc, const JsonRef& instance,
                const std::string& pointer, const JsonRef& root,
                std::vector<SpecJsonSchemaError>& errors) {
    const JsonRef& schema = loc.node;
    auto error = [&](const std::string& message) {
      errors.push_back(
          SpecJsonSchemaError{pointer, specJsonPath(pointer, root), message});
    };
    if (schema == nullptr)
      return;
    if (schema->type == JsonType::Bool) {
      if (!schema->boolean)
        error("No value is allowed by this false schema.");
      return;
    }
    if (schema->type != JsonType::Object)
      return;

    JsonRef ref = objGet(schema, "$ref");
    bool hasRef = ref != nullptr && ref->type == JsonType::Str;
    bool refOnly = hasRef && loc.res->draft07;
    if (!refOnly) {
      for (const auto& kv : schema->object) {
        if (supportedKeywords().count(kv.first) == 0 &&
            annotationKeywords().count(kv.first) == 0)
          unsupportedAt(loc, kv.first);
      }
    }
    if (hasRef) {
      std::optional<Loc> target = resolveRef(loc.res, ref->str);
      if (target.has_value())
        validate(*target, instance, pointer, root, errors);
      if (refOnly)
        return;
    }

    JsonType it = instance == nullptr ? JsonType::Null : instance->type;

    // type
    JsonRef type = objGet(schema, "type");
    if (type != nullptr && type->type != JsonType::Null) {
      std::vector<std::string> types;
      if (type->type == JsonType::Array) {
        for (const auto& t : type->array)
          types.push_back(interpolate(t));
      } else {
        types.push_back(interpolate(type));
      }
      bool any = false;
      for (const auto& t : types)
        any = any || isType(instance, t);
      if (!any) {
        std::string joined;
        for (std::size_t i = 0; i < types.size(); i++)
          joined += (i > 0 ? " or " : "") + types[i];
        error("Expected " + joined + "; received " + typeName(instance) + ".");
      }
    }
    // enum, const
    JsonRef enumValues = objGet(schema, "enum");
    if (enumValues != nullptr && enumValues->type == JsonType::Array) {
      bool any = false;
      for (const auto& e : enumValues->array)
        any = any || jsonEqual(e, instance);
      if (!any)
        error("Value must be one of " + specJsonEncode(*enumValues) + ".");
    }
    if (objFind(*schema, "const") != nullptr) {
      JsonRef c = objGet(schema, "const");
      if (!jsonEqual(c, instance))
        error("Value must equal " +
              (c == nullptr ? std::string("null") : specJsonEncode(*c)) + ".");
    }
    // strings
    JsonRef format = objGet(schema, "format");
    if (it == JsonType::Str) {
      JsonRef minLength = objGet(schema, "minLength");
      if (isNum(minLength)) {
        std::size_t length = runeCount(instance->str);
        if (static_cast<double>(length) < numValue(*minLength)) {
          error("Text must contain at least " + numberText(*minLength) + " " +
                (numValue(*minLength) == 1 ? "Unicode character"
                                           : "Unicode characters") +
                "; received " + std::to_string(length) + ".");
        }
      }
      JsonRef pattern = objGet(schema, "pattern");
      if (pattern != nullptr && pattern->type == JsonType::Str) {
        std::optional<std::regex> re;
        try {
          re.emplace(pattern->str, std::regex::ECMAScript);
        } catch (const std::regex_error&) {
          unsupportedAt(loc.at("pattern", pattern), "pattern");
        }
        if (re.has_value() && !std::regex_search(instance->str, *re))
          error("Text must match the pattern " + specJsonEncode(*pattern) +
                ".");
      }
      if (format != nullptr && format->type == JsonType::Str) {
        if (supportedFormats().count(format->str) == 0) {
          unsupportedAt(loc, "format: " + format->str);
        } else if (!formatHolds(format->str, instance->str)) {
          error("Text must be a valid " + specJsonEncode(*format) + " value.");
        }
      }
    } else if (format != nullptr && format->type == JsonType::Str &&
               supportedFormats().count(format->str) == 0) {
      unsupportedAt(loc, "format: " + format->str);
    }
    // numbers
    if (it == JsonType::Int || it == JsonType::Float) {
      double value = numValue(*instance);
      JsonRef minimum = objGet(schema, "minimum");
      if (isNum(minimum) && value < numValue(*minimum)) {
        error("Number must be at least " + numberText(*minimum) +
              "; received " + numberText(*instance) + ".");
      }
      JsonRef maximum = objGet(schema, "maximum");
      if (isNum(maximum) && value > numValue(*maximum)) {
        error("Number must be at most " + numberText(*maximum) + "; received " +
              numberText(*instance) + ".");
      }
    }
    // arrays
    if (it == JsonType::Array) {
      const auto& items = instance->array;
      JsonRef minItems = objGet(schema, "minItems");
      if (isNum(minItems) &&
          static_cast<double>(items.size()) < numValue(*minItems)) {
        error("Array must contain at least " + numberText(*minItems) + " " +
              (numValue(*minItems) == 1 ? "item" : "items") + "; received " +
              std::to_string(items.size()) + ".");
      }
      JsonRef unique = objGet(schema, "uniqueItems");
      if (unique != nullptr && unique->type == JsonType::Bool &&
          unique->boolean) {
        bool done = false;
        for (std::size_t i = 0; i < items.size() && !done; i++) {
          for (std::size_t j = i + 1; j < items.size(); j++) {
            if (jsonEqual(items[i], items[j])) {
              error("Array items must be unique; indexes " + std::to_string(i) +
                    " and " + std::to_string(j) + " contain equal values.");
              done = true;
              break;
            }
          }
        }
      }
      JsonRef itemsSchema = objGet(schema, "items");
      if (itemsSchema != nullptr && itemsSchema->type == JsonType::Array) {
        unsupportedAt(loc, "items");
      } else if (isMapOrBool(itemsSchema)) {
        Loc at = loc.at("items", itemsSchema);
        for (std::size_t i = 0; i < items.size(); i++)
          validate(at, items[i], pointer + "/" + std::to_string(i), root,
                   errors);
      }
      JsonRef contains = objGet(schema, "contains");
      if (isMapOrBool(contains)) {
        Loc at = loc.at("contains", contains);
        int matches = 0;
        for (std::size_t i = 0; i < items.size(); i++) {
          if (passes(at, items[i], pointer + "/" + std::to_string(i), root))
            matches++;
        }
        if (matches == 0) {
          error("Array must contain at least 1 item matching the \"contains\" "
                "schema; 0 matched.");
        }
      }
    }
    // objects
    if (it == JsonType::Object) {
      JsonRef required = objGet(schema, "required");
      if (required != nullptr && required->type == JsonType::Array) {
        for (const auto& name : required->array) {
          bool has = name != nullptr && name->type == JsonType::Str &&
                     objFind(*instance, name->str) != nullptr;
          if (!has)
            error("Property " +
                  (name == nullptr ? std::string("null")
                                   : specJsonEncode(*name)) +
                  " is required.");
        }
      }
      JsonRef minProperties = objGet(schema, "minProperties");
      if (isNum(minProperties) && static_cast<double>(instance->object.size()) <
                                      numValue(*minProperties)) {
        error("Object must contain at least " + numberText(*minProperties) +
              " " +
              (numValue(*minProperties) == 1 ? "property" : "properties") +
              "; received " + std::to_string(instance->object.size()) + ".");
      }
      JsonRef properties = objGet(schema, "properties");
      JsonRef additional = objGet(schema, "additionalProperties");
      for (const auto& entry : instance->object) {
        const std::string& key = entry.first;
        std::string childPointer = pointer + "/" + specJsonPointerEscape(key);
        if (properties != nullptr && properties->type == JsonType::Object &&
            objFind(*properties, key) != nullptr) {
          validate(
              loc.at("properties", properties).at(key, objGet(properties, key)),
              entry.second, childPointer, root, errors);
        } else if (additional != nullptr &&
                   additional->type == JsonType::Bool && !additional->boolean) {
          error("Additional property " + jsonEncodeStr(key) +
                " is not allowed.");
        } else if (additional != nullptr &&
                   additional->type == JsonType::Object) {
          validate(loc.at("additionalProperties", additional), entry.second,
                   childPointer, root, errors);
        }
      }
      JsonRef propertyNames = objGet(schema, "propertyNames");
      if (isMapOrBool(propertyNames)) {
        Loc at = loc.at("propertyNames", propertyNames);
        for (const auto& entry : instance->object) {
          auto keyValue = std::make_shared<Json>(JsonType::Str);
          keyValue->str = entry.first;
          std::vector<SpecJsonSchemaError> nameErrors;
          validate(at, keyValue, pointer, root, nameErrors);
          for (const auto& e : nameErrors)
            error("Property name " + jsonEncodeStr(entry.first) + ": " +
                  e.message);
        }
      }
    }
    // combinators
    JsonRef allOf = objGet(schema, "allOf");
    if (allOf != nullptr && allOf->type == JsonType::Array) {
      Loc at = loc.at("allOf", allOf);
      for (std::size_t i = 0; i < allOf->array.size(); i++)
        validate(at.at(std::to_string(i), allOf->array[i]), instance, pointer,
                 root, errors);
    }
    JsonRef anyOf = objGet(schema, "anyOf");
    if (anyOf != nullptr && anyOf->type == JsonType::Array) {
      Loc at = loc.at("anyOf", anyOf);
      bool any = false;
      for (std::size_t i = 0; i < anyOf->array.size(); i++) {
        if (passes(at.at(std::to_string(i), anyOf->array[i]), instance, pointer,
                   root))
          any = true;
      }
      if (!any)
        error("Value must match at least one of " +
              std::to_string(anyOf->array.size()) + " schemas; none matched.");
    }
    JsonRef oneOf = objGet(schema, "oneOf");
    if (oneOf != nullptr && oneOf->type == JsonType::Array) {
      Loc at = loc.at("oneOf", oneOf);
      int matches = 0;
      for (std::size_t i = 0; i < oneOf->array.size(); i++) {
        if (passes(at.at(std::to_string(i), oneOf->array[i]), instance, pointer,
                   root))
          matches++;
      }
      if (matches != 1)
        error("Value must match exactly one of " +
              std::to_string(oneOf->array.size()) + " schemas; " +
              (matches == 0 ? "none matched" : "more than one matched") + ".");
    }
    JsonRef ifSchema = objGet(schema, "if");
    if (isMapOrBool(ifSchema)) {
      std::string branch =
          passes(loc.at("if", ifSchema), instance, pointer, root) ? "then"
                                                                  : "else";
      JsonRef next = objGet(schema, branch);
      if (isMapOrBool(next))
        validate(loc.at(branch, next), instance, pointer, root, errors);
    }
  }
};

SpecJsonSchemaChecker::SpecJsonSchemaChecker(const SpecSchemaResolver& resolver)
    : impl_(std::make_unique<Impl>(resolver)) {}

SpecJsonSchemaChecker::~SpecJsonSchemaChecker() = default;

const std::set<std::string>& SpecJsonSchemaChecker::supportedKeywords() {
  static const std::set<std::string> k = {"$ref",
                                          "type",
                                          "enum",
                                          "const",
                                          "minLength",
                                          "pattern",
                                          "format",
                                          "minimum",
                                          "maximum",
                                          "minItems",
                                          "uniqueItems",
                                          "items",
                                          "contains",
                                          "required",
                                          "minProperties",
                                          "properties",
                                          "additionalProperties",
                                          "propertyNames",
                                          "allOf",
                                          "anyOf",
                                          "oneOf",
                                          "if",
                                          "then",
                                          "else"};
  return k;
}

const std::set<std::string>& SpecJsonSchemaChecker::annotationKeywords() {
  static const std::set<std::string> k = {
      "$schema", "$id",      "title",    "description",     "$defs",
      "default", "examples", "$comment", "contentMediaType"};
  return k;
}

const std::set<std::string>& SpecJsonSchemaChecker::supportedFormats() {
  static const std::set<std::string> k = {"date", "uri"};
  return k;
}

std::optional<std::string>
SpecJsonSchemaChecker::missingReference(const SpecResolvedSchema& root,
                                        const std::string& name) {
  ResourceRef start = impl_->resource(root, name);
  std::vector<ResourceRef> pending = {start};
  std::set<std::string> seen = {start->uri};
  while (!pending.empty()) {
    ResourceRef res = pending.front();
    pending.erase(pending.begin());
    std::vector<std::string> refs;
    Impl::references(res->root, refs);
    for (const std::string& ref : refs) {
      std::optional<Loc> target = impl_->resolveRef(res, ref);
      if (!target.has_value()) {
        return "the schema " + name + " refers to " + ref +
               ", which is neither a readable path nor a known $id";
      }
      if (seen.insert(target->res->uri).second)
        pending.push_back(target->res);
    }
  }
  return std::nullopt;
}

SpecJsonSchemaResult
SpecJsonSchemaChecker::check(const JsonRef& instance,
                             const SpecResolvedSchema& root,
                             const std::string& name) {
  impl_->unsupported.clear();
  impl_->unsupportedSeen.clear();
  ResourceRef res = impl_->resource(root, name);
  SpecJsonSchemaResult result;
  impl_->validate(Loc{res, res->root, ""}, instance, "", instance,
                  result.errors);
  result.unsupported = impl_->unsupported;
  return result;
}

/* ---- the schema view ----------------------------------------------------- */

struct SpecSchemaView::State {
  SpecSchemaResolver resolver;
  SpecJsonSchemaChecker::Impl impl;
  explicit State(const SpecSchemaResolver& r) : resolver(r), impl(resolver) {}
};

struct SpecSchemaView::Place {
  Loc loc;
};

SpecSchemaViewRef SpecSchemaView::of(const SpecSchemaResolver& resolver,
                                     const SpecResolvedSchema& root,
                                     const std::string& name) {
  auto view = std::make_shared<SpecSchemaView>();
  view->state_ = std::make_shared<State>(resolver);
  ResourceRef res = view->state_->impl.resource(root, name);
  view->places_.push_back(
      std::make_shared<const Place>(Place{Loc{res, res->root, ""}}));
  return view;
}

namespace {

void viewAdd(SpecJsonSchemaChecker::Impl& impl, const Loc& loc, int depth,
             std::vector<Loc>& out, std::set<std::string>& seen) {
  if (depth > 32 || loc.node == nullptr || loc.node->type != JsonType::Object)
    return;
  if (!seen.insert(loc.res->uri + "#" + loc.pointer).second)
    return;
  JsonRef ref = objGet(loc.node, "$ref");
  if (ref != nullptr && ref->type == JsonType::Str) {
    std::optional<Loc> target = impl.resolveRef(loc.res, ref->str);
    if (target)
      viewAdd(impl, *target, depth + 1, out, seen);
    if (loc.res->draft07)
      return;
  }
  JsonRef allOf = objGet(loc.node, "allOf");
  if (allOf != nullptr && allOf->type == JsonType::Array) {
    for (std::size_t i = 0; i < allOf->array.size(); i++)
      viewAdd(impl,
              loc.at("allOf", allOf).at(std::to_string(i), allOf->array[i]),
              depth + 1, out, seen);
  }
  out.push_back(loc);
}

} // namespace

std::vector<std::shared_ptr<const SpecSchemaView::Place>>
SpecSchemaView::expanded() const {
  std::vector<Loc> locs;
  std::set<std::string> seen;
  for (const auto& p : places_)
    viewAdd(state_->impl, p->loc, 0, locs, seen);
  std::vector<std::shared_ptr<const Place>> out;
  for (Loc& l : locs)
    out.push_back(std::make_shared<const Place>(Place{std::move(l)}));
  return out;
}

std::vector<std::string> SpecSchemaView::propertyOrder() const {
  std::vector<std::string> out;
  std::set<std::string> seen;
  for (const auto& p : expanded()) {
    JsonRef properties = objGet(p->loc.node, "properties");
    if (properties == nullptr || properties->type != JsonType::Object)
      continue;
    for (const auto& kv : properties->object)
      if (seen.insert(kv.first).second)
        out.push_back(kv.first);
  }
  return out;
}

SpecSchemaViewRef SpecSchemaView::child(const std::string& key) const {
  auto view = std::make_shared<SpecSchemaView>();
  view->state_ = state_;
  for (const auto& p : expanded()) {
    JsonRef properties = objGet(p->loc.node, "properties");
    if (properties == nullptr || properties->type != JsonType::Object)
      continue;
    JsonRef v = objGet(properties, key);
    const JsonPtr* raw = objFind(*properties, key);
    if (raw == nullptr)
      continue;
    view->places_.push_back(std::make_shared<const Place>(
        Place{p->loc.at("properties", properties).at(key, v)}));
  }
  return view->places_.empty() ? nullptr : view;
}

SpecSchemaViewRef SpecSchemaView::items() const {
  auto view = std::make_shared<SpecSchemaView>();
  view->state_ = state_;
  for (const auto& p : expanded()) {
    JsonRef items = objGet(p->loc.node, "items");
    if (items != nullptr && items->type == JsonType::Object)
      view->places_.push_back(
          std::make_shared<const Place>(Place{p->loc.at("items", items)}));
  }
  return view->places_.empty() ? nullptr : view;
}

std::string SpecSchemaView::contentMediaType() const {
  for (const auto& p : expanded()) {
    JsonRef v = objGet(p->loc.node, "contentMediaType");
    if (v != nullptr && v->type == JsonType::Str)
      return v->str;
  }
  return "";
}

} // namespace som
