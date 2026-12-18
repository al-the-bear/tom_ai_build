import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Set;
import java.util.regex.Pattern;

import tom_som_runtime.SpecMarkedChange;
import tom_som_runtime.SpecReviewAnnotations;

/**
 * {@code markChangeText} for a stretch inside a line (SOM §11.9.3) — a port of the stretch group
 * of the Dart runtime's {@code mark_change_text_test.dart}. The line's text around the stretch is
 * given: its marks are checked in the line, and it is never marked with whole-line marks (track
 * changes mark the reviewer's stretch after another author's mark). A plain {@code main()} that
 * exits 0 on success and 1 on failure.
 */
public final class MarkChangeTextTest {
  private static int passed = 0;
  private static final List<String> failed = new ArrayList<>();

  private static final String ALICE = "{++ on kiosks ++}{@alice 2026-12-17T10:00+01:00}";

  private static final Pattern SPACE_BEFORE_CLOSING = Pattern.compile(" [.,;:!?)\\]]");
  private static final Pattern GLUED =
      Pattern.compile("(only|more)[A-Za-z\"]|[A-Za-z\"](only|and)");

  private static void check(String name, boolean condition) {
    if (condition) {
      passed++;
    } else {
      failed.add(name);
    }
  }

  private static String accept(String line) {
    return SpecReviewAnnotations.applyInlineMarksText(line, true);
  }

  private static String reject(String line) {
    return SpecReviewAnnotations.applyInlineMarksText(line, false);
  }

  private static String show(String v) {
    return "'" + v.replace("\t", "\\t").replace("\n", "\\n") + "'";
  }

  private static void wordsAfterAnotherAuthorsMark() {
    SpecMarkedChange r =
        SpecReviewAnnotations.markChangeText("…", " only…", "Shown " + ALICE, "");
    check("ellipsis.exact", r.exact);
    check("ellipsis.oneLine", !r.text.contains("\n"));
    String line = "Shown " + ALICE + r.text;
    check("ellipsis.accept", accept(line).equals("Shown on kiosks only…"));
    check("ellipsis.reject", reject(line).equals("Shown …"));
  }

  private static void wholeValueKeepsWholeLineMarks() {
    check(
        "wholeValue",
        SpecReviewAnnotations.markChangeText("…", " only…").text.equals("{-- … --}\n {++ only… ++}"));
  }

  /**
   * Lines as an edit leaves them: single spaces, none at a line's ends or before closing
   * punctuation, words not glued together. A stretch at the start of a line (nothing before it)
   * that gains white space in front is left out: no mark inside a line can hold white space a line
   * starts with.
   */
  private static boolean odd(String l) {
    return l.contains("  ")
        || !l.equals(l.strip())
        || SPACE_BEFORE_CLOSING.matcher(l).find()
        || GLUED.matcher(l).find();
  }

  private static void everyEmbeddedStretchRoundTrips() {
    String[] befores = {"X ", "X", "Shown " + ALICE, "A {-- gone --} b ", ""};
    String[] afters = {"", " next.", ".", " {++ more ++} end"};
    String[] olds = {"…", "foo bar", "— so", "\"quoted\"", ". Next", "x", ""};
    int count = 0;
    for (String before : befores) {
      for (String after : afters) {
        if (before.isEmpty() && after.isEmpty()) {
          continue; // a whole line
        }
        for (String oldValue : olds) {
          Set<String> news = new LinkedHashSet<>();
          news.add(" only" + oldValue);
          news.add("only " + oldValue);
          news.add(oldValue + " only");
          news.add(oldValue + " and more");
          news.add("only");
          news.add(" and more" + oldValue);
          for (String newValue : news) {
            if (newValue.equals(oldValue)) {
              continue;
            }
            if (before.isEmpty() && newValue.startsWith(" ")) {
              continue;
            }
            String oldLine = before + oldValue + after;
            String newLine = before + newValue + after;
            String plainOld = reject(oldLine);
            String plainNew = accept(newLine);
            if (odd(oldLine) || odd(newLine) || odd(plainOld) || odd(plainNew)) {
              continue;
            }
            SpecMarkedChange r =
                SpecReviewAnnotations.markChangeText(oldValue, newValue, before, after);
            String what =
                show(before) + " + " + show(oldValue) + " -> " + show(newValue) + " + "
                    + show(after) + ": " + show(r.text);
            check(what + " exact", r.exact);
            check(what + " one line", !r.text.contains("\n"));
            String line = before + r.text + after;
            check(what + " accept", accept(line).equals(plainNew));
            check(what + " reject", reject(line).equals(plainOld));
            count++;
          }
        }
      }
    }
    check("stretch cases: " + count + " (want 438)", count == 438);
  }

  public static void main(String[] args) {
    wordsAfterAnotherAuthorsMark();
    wholeValueKeepsWholeLineMarks();
    everyEmbeddedStretchRoundTrips();
    if (failed.isEmpty()) {
      System.out.println("MarkChangeTextTest: all " + passed + " checks passed.");
      System.exit(0);
    }
    System.err.println(
        "MarkChangeTextTest: " + failed.size() + " FAILED (of " + (passed + failed.size()) + "):");
    for (String f : failed) {
      System.err.println("  - " + f);
    }
    System.exit(1);
  }
}
