/* `markChangeText` for a stretch inside a line (SOM §11.9.3) — a port of the
 * stretch group of the Dart runtime's `mark_change_text_test.dart`. The line's
 * text around the stretch is given: its marks are checked in the line, and it
 * is never marked with whole-line marks (track changes mark the reviewer's
 * stretch after another author's mark). Exit status 0 when every check
 * passes. */
#include <algorithm>
#include <cstdio>
#include <regex>
#include <string>
#include <vector>

#include "tom_som_cpp_runtime.hpp"

namespace {

const std::string kAlice = "{++ on kiosks ++}{@alice 2026-12-17T10:00+01:00}";

std::size_t g_passed = 0;
std::vector<std::string> g_failed;

void check(const std::string& name, bool cond) {
  if (cond) {
    g_passed++;
  } else {
    g_failed.push_back(name);
  }
}

std::string accept(const std::string& line) {
  return som::applyInlineMarksText(line, true);
}

std::string reject(const std::string& line) {
  return som::applyInlineMarksText(line, false);
}

void wordsAfterAnotherAuthorsMark() {
  const som::SpecMarkedChange r =
      som::markChangeText("…", " only…", "Shown " + kAlice, "");
  check("ellipsis.exact", r.exact);
  check("ellipsis.oneLine", r.text.find('\n') == std::string::npos);
  const std::string line = "Shown " + kAlice + r.text;
  check("ellipsis.accept", accept(line) == "Shown on kiosks only…");
  check("ellipsis.reject", reject(line) == "Shown …");
}

void wholeValueKeepsWholeLineMarks() {
  check("wholeValue",
        som::markChangeText("…", " only…").text == "{-- … --}\n {++ only… ++}");
}

/* Lines as an edit leaves them: single spaces, none at a line's ends or
 * before closing punctuation, words not glued together. */
bool odd(const std::string& l) {
  static const std::regex spaceBeforeClosing(" [.,;:!?)\\]]");
  static const std::regex glued("(only|more)[A-Za-z\"]|[A-Za-z\"](only|and)");
  const std::string ws = " \t\n\r\f\v";
  const bool untrimmed =
      !l.empty() && (ws.find(l.front()) != std::string::npos ||
                     ws.find(l.back()) != std::string::npos);
  return l.find("  ") != std::string::npos || untrimmed ||
         std::regex_search(l, spaceBeforeClosing) ||
         std::regex_search(l, glued);
}

/* Every embedded stretch round-trips in its line and adds no line. A stretch
 * at the start of a line (nothing before it) that gains white space in front
 * is left out: no mark inside a line can hold white space a line starts
 * with. */
void everyEmbeddedStretchRoundTrips() {
  const std::vector<std::string> befores = {"X ", "X", "Shown " + kAlice,
                                            "A {-- gone --} b ", ""};
  const std::vector<std::string> afters = {"", " next.", ".",
                                           " {++ more ++} end"};
  const std::vector<std::string> olds = {
      "…", "foo bar", "— so", "\"quoted\"", ". Next", "x", ""};
  int count = 0;
  for (const std::string& before : befores) {
    for (const std::string& after : afters) {
      if (before.empty() && after.empty())
        continue; // a whole line
      for (const std::string& oldValue : olds) {
        std::vector<std::string> news;
        for (const std::string& v :
             {" only" + oldValue, "only " + oldValue, oldValue + " only",
              oldValue + " and more", std::string("only"),
              " and more" + oldValue}) {
          if (std::find(news.begin(), news.end(), v) == news.end())
            news.push_back(v);
        }
        for (const std::string& newValue : news) {
          if (newValue == oldValue)
            continue;
          if (before.empty() && newValue[0] == ' ')
            continue;
          const std::string oldLine = before + oldValue + after;
          const std::string newLine = before + newValue + after;
          const std::string plainOld = reject(oldLine);
          const std::string plainNew = accept(newLine);
          if (odd(oldLine) || odd(newLine) || odd(plainOld) || odd(plainNew))
            continue;
          const som::SpecMarkedChange r =
              som::markChangeText(oldValue, newValue, before, after);
          const std::string what = "'" + before + "' + '" + oldValue +
                                   "' -> '" + newValue + "' + '" + after +
                                   "': '" + r.text + "'";
          check(what + " exact", r.exact);
          check(what + " one line", r.text.find('\n') == std::string::npos);
          const std::string line = before + r.text + after;
          check(what + " accept", accept(line) == plainNew);
          check(what + " reject", reject(line) == plainOld);
          count++;
        }
      }
    }
  }
  check("stretch cases: " + std::to_string(count) + " (want 438)",
        count == 438);
}

} // namespace

int main() {
  wordsAfterAnotherAuthorsMark();
  wholeValueKeepsWholeLineMarks();
  everyEmbeddedStretchRoundTrips();
  if (g_failed.empty()) {
    std::printf("mark_change_text_test: all %zu checks passed.\n", g_passed);
    return 0;
  }
  std::fprintf(stderr, "mark_change_text_test: %zu of %zu checks FAILED\n",
               g_failed.size(), g_passed + g_failed.size());
  for (const std::string& f : g_failed)
    std::fprintf(stderr, "  - %s\n", f.c_str());
  return 1;
}
