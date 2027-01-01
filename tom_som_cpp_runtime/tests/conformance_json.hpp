/* Shared helpers of the case runners that write a golden log (embedded,
 * release, release marks, change write), included by tests/conformance.cpp:
 * JSON text built in order and re-read, the comparisons of an outcome with a
 * case's `expect` (key order aside, or compact JSON with its key order), the
 * log escapes, and reading / writing the golden files.
 *
 * Uses the helpers of conformance.cpp (g_corpus_dir). */

#include <sys/stat.h>

namespace cj {

/* ---- building JSON text ---------------------------------------------------
 */

inline std::string str(const std::string& s) { return som::jsonEncodeStr(s); }
inline std::string optStr(const std::optional<std::string>& s) {
  return s ? som::jsonEncodeStr(*s) : std::string("null");
}
inline std::string optStr(const std::string* s) {
  return s ? som::jsonEncodeStr(*s) : std::string("null");
}
inline std::string boolean(bool b) { return b ? "true" : "false"; }
inline std::string integer(long long n) { return std::to_string(n); }
inline std::string optInt(const std::optional<int>& n) {
  return n ? std::to_string(*n) : std::string("null");
}

/* A JSON array of already-encoded values. */
inline std::string arr(const std::vector<std::string>& items) {
  std::string out = "[";
  for (std::size_t i = 0; i < items.size(); i++)
    out += (i == 0 ? "" : ",") + items[i];
  return out + "]";
}

/* A JSON array of strings. */
inline std::string strs(const std::vector<std::string>& items) {
  std::vector<std::string> enc;
  for (const std::string& s : items)
    enc.push_back(str(s));
  return arr(enc);
}

/* A JSON object of (key, encoded value) pairs, in order. */
using Obj = std::vector<std::pair<std::string, std::string>>;
inline std::string obj(const Obj& kv) {
  std::string out = "{";
  for (std::size_t i = 0; i < kv.size(); i++)
    out += (i == 0 ? "" : ",") + str(kv[i].first) + ":" + kv[i].second;
  return out + "}";
}

/* Sets `key` in `o` (replacing a value in place, else appending). */
inline void put(Obj& o, const std::string& key, const std::string& value) {
  for (auto& kv : o) {
    if (kv.first == key) {
      kv.second = value;
      return;
    }
  }
  o.emplace_back(key, value);
}

/* ---- reading ------------------------------------------------------------- */

inline som::JsonRef parse(const std::string& text) {
  std::string err;
  som::JsonPtr v = som::jsonParse(text, &err);
  if (v == nullptr)
    throw std::runtime_error("internal JSON does not parse: " + err + ": " +
                             text.substr(0, 200));
  return v;
}

/* Compact JSON in its key order, as Dart's `jsonEncode` writes it. */
inline std::string text(const som::JsonRef& v) {
  return v == nullptr ? "null" : som::specJsonEncode(*v);
}

inline const std::string* strAt(const som::JsonRef& o, const std::string& k) {
  return som::jsonAsStr(som::jsonGet(o, k));
}

inline std::optional<std::string> optStrAt(const som::JsonRef& o,
                                           const std::string& k) {
  const std::string* s = strAt(o, k);
  return s ? std::optional<std::string>(*s) : std::nullopt;
}

inline std::vector<std::string> strList(const som::JsonRef& v) {
  std::vector<std::string> out;
  for (std::size_t i = 0; i < som::jsonArrayLen(v); i++) {
    som::JsonRef x = som::jsonArrayAt(v, i);
    const std::string* s = som::jsonAsStr(x);
    out.push_back(s ? *s : text(x));
  }
  return out;
}

inline bool isNull(const som::JsonRef& v) {
  return v == nullptr || v->type == som::JsonType::Null;
}

/* JSON equality, key order aside; numbers by value. */
inline bool same(const som::JsonRef& a, const som::JsonRef& b) {
  if (isNull(a) || isNull(b))
    return isNull(a) && isNull(b);
  const bool an =
      a->type == som::JsonType::Int || a->type == som::JsonType::Float;
  const bool bn =
      b->type == som::JsonType::Int || b->type == som::JsonType::Float;
  if (an || bn) {
    if (!(an && bn))
      return false;
    const double x =
        a->type == som::JsonType::Int ? double(a->integer) : a->real;
    const double y =
        b->type == som::JsonType::Int ? double(b->integer) : b->real;
    return x == y;
  }
  if (a->type != b->type)
    return false;
  switch (a->type) {
  case som::JsonType::Bool:
    return a->boolean == b->boolean;
  case som::JsonType::Str:
    return a->str == b->str;
  case som::JsonType::Array:
    if (a->array.size() != b->array.size())
      return false;
    for (std::size_t i = 0; i < a->array.size(); i++) {
      if (!same(a->array[i], b->array[i]))
        return false;
    }
    return true;
  case som::JsonType::Object:
    if (a->object.size() != b->object.size())
      return false;
    for (const auto& kv : a->object) {
      bool found = false;
      for (const auto& kw : b->object) {
        if (kw.first == kv.first) {
          found = true;
          if (!same(kv.second, kw.second))
            return false;
          break;
        }
      }
      if (!found)
        return false;
    }
    return true;
  default:
    return true;
  }
}

/* ---- the log ------------------------------------------------------------- */

/* `s` with `\`, line feed, carriage return and tab escaped. */
inline std::string esc(const std::string& s) {
  std::string out;
  for (char c : s) {
    switch (c) {
    case '\\':
      out += "\\\\";
      break;
    case '\n':
      out += "\\n";
      break;
    case '\r':
      out += "\\r";
      break;
    case '\t':
      out += "\\t";
      break;
    default:
      out += c;
    }
  }
  return out;
}

/* A value as Dart's string interpolation prints it: a string as it is, a
 * number as JSON, `true` / `false`, `null`. */
inline std::string dart(const som::JsonRef& v) {
  if (isNull(v))
    return "null";
  switch (v->type) {
  case som::JsonType::Str:
    return v->str;
  case som::JsonType::Bool:
    return v->boolean ? "true" : "false";
  default:
    return text(v);
  }
}

/* `-` for null, else the escaped Dart text. */
inline std::string opt(const som::JsonRef& v) {
  return isNull(v) ? std::string("-") : esc(dart(v));
}

/* The first line where two texts differ, JSON-quoted. */
inline std::string firstDiff(const std::string& actual,
                             const std::string& expected) {
  std::vector<std::string> a, e;
  auto split = [](const std::string& s, std::vector<std::string>& out) {
    std::size_t from = 0;
    for (;;) {
      std::size_t nl = s.find('\n', from);
      out.push_back(s.substr(from, nl == std::string::npos ? std::string::npos
                                                           : nl - from));
      if (nl == std::string::npos)
        return;
      from = nl + 1;
    }
  };
  split(actual, a);
  split(expected, e);
  for (std::size_t i = 0; i < std::max(a.size(), e.size()); i++) {
    const std::string x = i < a.size() ? a[i] : "<EOF>";
    const std::string y = i < e.size() ? e[i] : "<EOF>";
    if (x != y)
      return "first diff at line " + std::to_string(i + 1) + ": got " + str(x) +
             " want " + str(y);
  }
  return "";
}

/* ---- files --------------------------------------------------------------- */

inline std::optional<std::string> readFile(const std::string& path) {
  std::ifstream f(path, std::ios::binary);
  if (!f)
    return std::nullopt;
  std::ostringstream ss;
  ss << f.rdbuf();
  return ss.str();
}

inline void writeFile(const std::string& path, const std::string& content) {
  std::ofstream f(path, std::ios::binary | std::ios::trunc);
  f << content;
}

/* The golden folder `golden/<name>` beside the corpus folder. */
inline std::string goldenDir(const std::string& name) {
  return g_corpus_dir + "/../golden/" + name;
}

/* Checks `log` against `golden/<dir>/cpp.log` (rewritten first when the
 * environment variable `update` is `1`) and byte for byte against
 * `golden/<dir>/dart.log`. */
inline void checkLog(Checker& c, const std::string& prefix,
                     const std::string& dir, const std::string& log,
                     const char* update) {
  const std::string golden = goldenDir(dir);
  const std::string own = golden + "/cpp.log";
  const char* flag = std::getenv(update);
  if (flag != nullptr && std::string(flag) == "1") {
    ::mkdir(golden.c_str(), 0755);
    writeFile(own, log);
  }
  std::optional<std::string> mine = readFile(own);
  c.check(prefix + ".log == golden/" + dir + "/cpp.log", mine && *mine == log,
          mine
              ? firstDiff(log, *mine)
              : std::string("cpp.log is missing (") + update + "=1 writes it)");
  std::optional<std::string> dartLog = readFile(golden + "/dart.log");
  c.check(prefix + ".log == golden/" + dir + "/dart.log",
          dartLog && *dartLog == log,
          dartLog ? firstDiff(log, *dartLog) : std::string("dart.log missing"));
}

/* The model of the corpus file `name`. */
inline std::unique_ptr<som::SpecModel> loadModel(const std::string& name) {
  std::string err;
  std::unique_ptr<som::SpecModel> m =
      som::SpecModel::fromJsonStr(read_corpus(name), &err);
  if (m == nullptr)
    throw std::runtime_error("load model " + name + ": " + err);
  return m;
}

} // namespace cj
