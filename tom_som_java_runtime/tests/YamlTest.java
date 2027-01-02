import java.util.ArrayList;
import java.util.List;

import tom_som_runtime.Json;
import tom_som_runtime.SpecDocumentYaml;
import tom_som_runtime.SpecYamlFormatException;
import tom_som_runtime.Yaml;
import tom_som_runtime.YamlSyntaxException;

/**
 * The document codec's YAML reader refuses text it cannot read instead of
 * dropping it ({@link Yaml#parse}), as {@code yaml_test.ts} of the TypeScript
 * runtime pins it:
 *
 * <ul>
 *   <li>YR-1 a line of a mapping without a key is refused, naming its 1-based line
 *   <li>YR-2 text left after the top-level node (a dedent back into nowhere) is refused, naming the line
 *   <li>YR-3 a block scalar ended by an unindented line is refused, not truncated
 *   <li>YR-4 the document decoder refuses a document holding such a line
 *   <li>YR-5 well-formed YAML reads as before, and an empty text reads as an empty mapping
 * </ul>
 *
 * A plain {@code main()} that exits 0 on success and 1 on failure — the same
 * shape as the other tests here.
 */
public final class YamlTest {
  private static int passed = 0;
  private static final List<String> failed = new ArrayList<>();

  private static void check(String name, boolean condition, String detail) {
    if (condition) {
      passed++;
    } else {
      failed.add(name + (detail.isEmpty() ? "" : ": " + detail));
    }
  }

  /** The {@link YamlSyntaxException} parsing {@code text} throws, or null. */
  private static YamlSyntaxException syntaxError(String text) {
    try {
      Yaml.parse(text);
      return null;
    } catch (YamlSyntaxException e) {
      return e;
    }
  }

  private static String lines(String... l) {
    return String.join("\n", l);
  }

  private static void testKeylessLine() {
    YamlSyntaxException e = syntaxError(lines("a: 1", "no key here", "b: 2", ""));
    check("YR-1 refused", e != null, "");
    check("YR-1 line", e != null && e.line == 2, e == null ? "" : String.valueOf(e.line));
    check(
        "YR-1 message",
        e != null
            && e.getMessage().equals("line 2 cannot be read: a mapping entry needs a key: no key here"),
        e == null ? "" : e.getMessage());
  }

  private static void testTextLeftOver() {
    YamlSyntaxException e = syntaxError(lines("  a: 1", "b: 2", ""));
    check("YR-2 refused", e != null, "");
    check("YR-2 line", e != null && e.line == 2, e == null ? "" : String.valueOf(e.line));
    check(
        "YR-2 message",
        e != null
            && e.getMessage()
                .equals("line 2 cannot be read: it is not inside the document's top-level node: b: 2"),
        e == null ? "" : e.getMessage());
  }

  private static void testTheFinding() {
    YamlSyntaxException e =
        syntaxError(
            lines(
                "a:",
                "  b:",
                "    source: |2-",
                "      first",
                "      BQ-421{++;",
                "DQ-219 (a) — x++}",
                "    rationale: |2-",
                "      r",
                "  c: |2-",
                "    Proposed",
                ""));
    check("YR-3 refused, not truncated", e != null, "");
    check("YR-3 the unindented line", e != null && e.line == 6, e == null ? "" : String.valueOf(e.line));
  }

  private static void testLongLineCut() {
    String text = "x".repeat(100);
    YamlSyntaxException e = syntaxError(lines("a: 1", text, ""));
    check(
        "YR-1 long line cut at 80",
        e != null && e.getMessage().endsWith(": " + "x".repeat(79) + "…"),
        e == null ? "" : e.getMessage());
  }

  private static void testDecode() {
    // The text is read before the tree is used: no tree is needed.
    boolean threw = false;
    try {
      SpecDocumentYaml.decode(
          lines("version: 2", "document:", "  X x:", "    a: |2-", "      one", "stray", ""), null);
    } catch (YamlSyntaxException | SpecYamlFormatException e) {
      threw = true;
    }
    check("YR-4 decode throws", threw, "");
  }

  private static void testWellFormed() {
    String text =
        lines(
            "# a comment",
            "a:",
            "  b: |2-",
            "    one",
            "",
            "    two",
            "  # inside",
            "  c: plain",
            "list:",
            "  - x: 1",
            "    y: 2",
            "  - z",
            "d: |2-",
            "  last",
            "");
    String got;
    try {
      got = Json.write(Yaml.parse(text));
    } catch (RuntimeException e) {
      got = e.toString();
    }
    String want =
        Json.write(
            Json.parse(
                "{\"a\":{\"b\":\"one\\n\\ntwo\",\"c\":\"plain\"},"
                    + "\"list\":[{\"x\":1,\"y\":2},\"z\"],\"d\":\"last\"}"));
    check("YR-5 reads", got.equals(want), got);
    check("YR-5 empty text", Json.write(Yaml.parse("")).equals("{}"), "");
  }

  public static void main(String[] args) {
    testKeylessLine();
    testTextLeftOver();
    testTheFinding();
    testLongLineCut();
    testDecode();
    testWellFormed();

    int total = passed + failed.size();
    if (!failed.isEmpty()) {
      System.out.println("FAIL: " + failed.size() + "/" + total + " checks failed");
      for (String f : failed) {
        System.out.println("  - " + f);
      }
      System.exit(1);
    }
    System.out.println("OK: " + total + " checks passed");
  }
}
