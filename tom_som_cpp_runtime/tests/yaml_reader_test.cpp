/* The document codec's YAML reader refuses text it cannot read instead of
 * dropping it (src/yaml.cpp `yamlParse`), as the TypeScript reader's
 * tests/yaml_test.ts pins it.
 *
 * A script wrote a mark with a line break into a block scalar and left the
 * next line unindented (`DQ-219 (a) — …` at column 0). A reader that skipped
 * that line as "not a mapping entry", and returned once the dedent after it
 * ended the top-level mapping, left every line after it out: the form field
 * after it read empty and a save dropped the rest.
 *
 *   YR-1 a line of a mapping without a key is refused, naming its 1-based line
 *   YR-2 text left after the top-level node (a dedent back into nowhere) is
 *        refused, naming the line
 *   YR-3 the case of the finding: a block scalar ended by an unindented line,
 *        refused, not truncated
 *   YR-4 decodeYaml of a document holding such a line fails, so no tool reads
 *        it as a shorter document
 *   YR-5 well-formed YAML reads as before: block scalars with blank lines,
 *        comments, sequences of mappings, an empty text
 */
#include <cstdio>
#include <memory>
#include <optional>
#include <string>

#include "spec_document_yaml.hpp"
#include "spec_meta.hpp"
#include "spec_meta_bridge.hpp"
#include "spec_model.hpp"
#include "yaml.hpp"

namespace {

int g_checks = 0;
int g_failures = 0;

void check(const std::string& name, bool cond, const std::string& detail = "") {
  ++g_checks;
  if (cond) {
    return;
  }
  ++g_failures;
  std::fprintf(stderr, "FAIL %s%s%s\n", name.c_str(),
               detail.empty() ? "" : ": ", detail.c_str());
}

/* The YamlSyntaxError `yamlParse(text)` throws, or nothing when it throws
 * none. */
std::optional<som::YamlSyntaxError> syntaxError(const std::string& text) {
  try {
    som::yamlParse(text);
  } catch (const som::YamlSyntaxError& e) {
    return e;
  }
  return std::nullopt;
}

std::string lineOf(const std::optional<som::YamlSyntaxError>& e) {
  return e ? std::to_string(e->line()) : "(not refused)";
}

/* A value as compact JSON, every scalar a string (an Int formatted). */
std::string asJson(const som::YamlRef& v) {
  if (v == nullptr) {
    return "null";
  }
  switch (v->type) {
  case som::YamlType::Map: {
    std::string b = "{";
    for (std::size_t i = 0; i < v->map.size(); i++) {
      b += (i == 0 ? "\"" : ",\"") + v->map[i].first +
           "\":" + asJson(v->map[i].second);
    }
    return b + "}";
  }
  case som::YamlType::Seq: {
    std::string b = "[";
    for (std::size_t i = 0; i < v->seq.size(); i++) {
      b += (i == 0 ? "" : ",") + asJson(v->seq[i]);
    }
    return b + "]";
  }
  default: {
    std::string b = "\"";
    for (char c : som::yamlScalarString(v)) {
      b += c == '\n' ? std::string("\\n") : std::string(1, c);
    }
    return b + "\"";
  }
  }
}

void testKeylessLine() {
  auto e = syntaxError("a: 1\nno key here\nb: 2\n");
  check("YR-1 refused", e.has_value());
  check("YR-1 line", e && e->line() == 2, lineOf(e));
  check("YR-1 message",
        e && std::string(e->what()) == "line 2 cannot be read: a mapping "
                                       "entry needs a key: no key here",
        e ? e->what() : "");
}

void testTextLeftOver() {
  auto e = syntaxError("  a: 1\nb: 2\n");
  check("YR-2 refused", e.has_value());
  check("YR-2 line", e && e->line() == 2, lineOf(e));
  check("YR-2 message",
        e && std::string(e->what()) ==
                 "line 2 cannot be read: it is not inside the document's "
                 "top-level node: b: 2",
        e ? e->what() : "");
}

void testTheFinding() {
  auto e = syntaxError("a:\n"
                       "  b:\n"
                       "    source: |2-\n"
                       "      first\n"
                       "      BQ-421{++;\n"
                       "DQ-219 (a) \xE2\x80\x94 x++}\n"
                       "    rationale: |2-\n"
                       "      r\n"
                       "  c: |2-\n"
                       "    Proposed\n");
  check("YR-3 refused, not truncated", e.has_value());
  check("YR-3 the unindented line", e && e->line() == 6, lineOf(e));
}

void testLongLineCut() {
  // The line's text is cut at 80 characters: 79 of them, then `…`.
  const std::string longLine(100, 'x');
  auto e = syntaxError("a: 1\n" + longLine + "\n");
  check("YR-1 long line cut",
        e && std::string(e->what()) ==
                 "line 2 cannot be read: a mapping entry needs a key: " +
                     std::string(79, 'x') + "\xE2\x80\xA6",
        e ? e->what() : "");
}

void testDecode() {
  // The text is read before the tree is used.
  std::string err;
  auto model = som::SpecModel::fromJsonStr(
      R"({"modelVersion": 1,
          "roots": [{"type": "X", "title": "X", "sectionId": "X00"}],
          "classes": {"X": {"name": "X", "sectionId": "X00", "fields": []}}})",
      &err);
  if (model == nullptr) {
    check("YR-4 model", false, err);
    return;
  }
  auto tree = som::somBuildMetaTree(*model, "", &err);
  if (tree == nullptr) {
    check("YR-4 tree", false, err);
    return;
  }
  som::SpecYamlContents contents;
  std::string decodeErr;
  bool decoded = som::decodeYaml(
      "version: 2\ndocument:\n  X00 x:\n    a: |2-\n      one\nstray\n", *tree,
      &contents, &decodeErr);
  check("YR-4 decodeYaml refuses", !decoded);
  check("YR-4 names the line",
        decodeErr.rfind("line 6 cannot be read: ", 0) == 0, decodeErr);
}

void testWellFormed() {
  const std::string text = "# a comment\n"
                           "a:\n"
                           "  b: |2-\n"
                           "    one\n"
                           "\n"
                           "    two\n"
                           "  # inside\n"
                           "  c: plain\n"
                           "list:\n"
                           "  - x: 1\n"
                           "    y: 2\n"
                           "  - z\n"
                           "d: |2-\n"
                           "  last\n";
  std::string got;
  try {
    got = asJson(som::yamlParse(text));
  } catch (const som::YamlSyntaxError& e) {
    got = std::string("refused: ") + e.what();
  }
  check("YR-5 reads",
        got == "{\"a\":{\"b\":\"one\\n\\ntwo\",\"c\":\"plain\"},"
               "\"list\":[{\"x\":\"1\",\"y\":\"2\"},\"z\"],\"d\":\"last\"}",
        got);
  std::string empty;
  try {
    empty = asJson(som::yamlParse(""));
  } catch (const som::YamlSyntaxError& e) {
    empty = std::string("refused: ") + e.what();
  }
  check("YR-5 empty text", empty == "{}", empty);
}

} // namespace

int main() {
  testKeylessLine();
  testTextLeftOver();
  testTheFinding();
  testLongLineCut();
  testDecode();
  testWellFormed();

  if (g_failures == 0) {
    std::printf("yaml_reader_test: %d checks passed\n", g_checks);
    return 0;
  }
  std::fprintf(stderr, "yaml_reader_test: %d/%d checks FAILED\n", g_failures,
               g_checks);
  return 1;
}
