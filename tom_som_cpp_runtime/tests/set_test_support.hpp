/* What the document-set unit tests share (spec_document_set_test.cpp,
 * spec_derive_fields_test.cpp, spec_prefill_backfill_test.cpp): the checker,
 * the corpus tables, their models and their documents. Reads the corpus from
 * `../tom_som_conformance/corpus/` (run from the package root). A port of the
 * C `tests/set_test_support.h` (the Rust `tests/set_support/mod.rs`). */
#ifndef SET_TEST_SUPPORT_HPP
#define SET_TEST_SUPPORT_HPP

#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <memory>
#include <sstream>
#include <string>
#include <utility>
#include <vector>

#include "tom_som_cpp_runtime.hpp"

namespace settest {

inline int g_checks = 0;
inline int g_failures = 0;

inline void check(const std::string& name, bool cond, const std::string& detail = "") {
  ++g_checks;
  if (cond) return;
  ++g_failures;
  std::fprintf(stderr, "FAIL %s%s%s\n", name.c_str(), detail.empty() ? "" : ": ",
               detail.c_str());
}

/* Runs `fn` and checks that it throws `E`; returns the exception (or unset). */
template <typename E, typename Fn>
std::optional<E> expectThrow(const std::string& name, Fn fn) {
  try {
    fn();
  } catch (const E& e) {
    check(name, true);
    return e;
  } catch (const std::exception& e) {
    check(name, false, std::string("threw another error: ") + e.what());
    return std::nullopt;
  }
  check(name, false, "did not throw");
  return std::nullopt;
}

inline int reportDone(const char* test) {
  if (g_failures == 0) {
    std::printf("%s: all %d checks passed\n", test, g_checks);
  } else {
    std::fprintf(stderr, "%s: %d of %d checks failed\n", test, g_failures, g_checks);
  }
  return g_failures == 0 ? 0 : 1;
}

inline std::string readFile(const std::string& path) {
  std::ifstream f(path, std::ios::binary);
  if (!f) {
    std::fprintf(stderr, "fatal: cannot read %s\n", path.c_str());
    std::exit(2);
  }
  std::ostringstream ss;
  ss << f.rdbuf();
  return ss.str();
}

/* A corpus table. */
inline som::JsonPtr table(const std::string& name) {
  std::string err;
  som::JsonPtr v = som::jsonParse(readFile("../tom_som_conformance/corpus/" + name), &err);
  if (v == nullptr) {
    std::fprintf(stderr, "fatal: parse %s: %s\n", name.c_str(), err.c_str());
    std::exit(2);
  }
  return v;
}

/* The fixture model a table names (`links.meta.json` by default). */
inline std::unique_ptr<som::SpecModel> tableModel(const som::JsonRef& t) {
  std::string name = som::jsonStrOr(t, "model");
  if (name.empty()) name = "links.meta.json";
  return som::SpecModel::fromJson(table(name));
}

/* The case of `group` whose name starts with `prefix`. */
inline som::JsonRef caseNamed(const som::JsonRef& t, const std::string& group,
                              const std::string& prefix) {
  const som::JsonRef cases = som::jsonGet(t, group);
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    const som::JsonRef c = som::jsonArrayAt(cases, i);
    if (som::jsonStrOr(c, "name").rfind(prefix, 0) == 0) return c;
  }
  std::fprintf(stderr, "fatal: no %s case \"%s\"\n", group.c_str(), prefix.c_str());
  std::exit(2);
}

/* The document a generic state decodes to. */
inline som::SpecDocument stateDocument(const som::JsonRef& state) {
  som::SpecDocument doc;
  doc.loadJson(som::documentJsonFromJson(state));
  return doc;
}

/* The documents of a case, `[[name, state], ...]`. */
inline std::vector<som::SpecNamedDocument> documents(const som::JsonRef& c) {
  std::vector<som::SpecNamedDocument> out;
  const som::JsonRef entries = som::jsonGet(c, "documents");
  for (std::size_t i = 0; i < som::jsonArrayLen(entries); i++) {
    const som::JsonRef pair = som::jsonArrayAt(entries, i);
    const std::string* name = som::jsonAsStr(som::jsonArrayAt(pair, 0));
    out.emplace_back(name != nullptr ? *name : "", stateDocument(som::jsonArrayAt(pair, 1)));
  }
  return out;
}

/* The set of a case's documents. */
inline som::SpecDocumentSet caseSet(const som::SpecModel& model, const som::JsonRef& c) {
  return som::SpecDocumentSet(model, documents(c));
}

/* The canonical stores of a document, for comparing two. */
inline std::string stores(const som::SpecDocument& d) {
  return som::specDocumentStoresJson(d);
}

/* `v` as JSON text with every object's keys byte-sorted. */
inline std::string canon(const som::JsonRef& v) {
  if (v == nullptr) return "null";
  switch (v->type) {
    case som::JsonType::Null:
      return "null";
    case som::JsonType::Bool:
      return v->boolean ? "true" : "false";
    case som::JsonType::Int:
      return std::to_string(v->integer);
    case som::JsonType::Float: {
      char num[64];
      std::snprintf(num, sizeof(num), "%.17g", v->real);
      return num;
    }
    case som::JsonType::Str:
      return som::jsonEncodeStr(v->str);
    case som::JsonType::Array: {
      std::string b = "[";
      for (std::size_t i = 0; i < v->array.size(); i++) {
        if (i > 0) b += ",";
        b += canon(v->array[i]);
      }
      return b + "]";
    }
    case som::JsonType::Object: {
      auto members = v->object;
      std::stable_sort(members.begin(), members.end(),
                       [](const auto& a, const auto& b) { return a.first < b.first; });
      std::string b = "{";
      for (std::size_t i = 0; i < members.size(); i++) {
        if (i > 0) b += ",";
        b += som::jsonEncodeStr(members[i].first) + ":" + canon(members[i].second);
      }
      return b + "}";
    }
  }
  return "null";
}

/* Whether JSON `text` equals `want` structurally. */
inline bool jsonEq(const std::string& text, const som::JsonRef& want) {
  std::string err;
  const som::JsonPtr got = som::jsonParse(text, &err);
  return got != nullptr && canon(got) == canon(want);
}

/* Whether JSON `a` and `b` (texts) are equal structurally. */
inline bool jsonTextEq(const std::string& a, const std::string& b) {
  std::string err;
  return jsonEq(a, som::jsonParse(b, &err));
}

inline std::string joined(const std::vector<std::string>& v) {
  std::string out;
  for (std::size_t i = 0; i < v.size(); i++) {
    if (i > 0) out += ",";
    out += v[i];
  }
  return out;
}

}  // namespace settest

#endif  // SET_TEST_SUPPORT_HPP
