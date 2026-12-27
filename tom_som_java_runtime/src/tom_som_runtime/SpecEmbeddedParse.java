package tom_som_runtime;

import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * An embedded YAML text read into the JSON data model (SOM §11.3 rule 7) — a
 * port of the Dart {@code SpecEmbeddedParse} / {@code parseEmbeddedYaml}.
 *
 * <p>The text is read as DocSpecs reads it: YAML 1.2 with the core schema,
 * aliases expanded, a date kept as the string written, a map key that is not
 * a string an error at its line ({@link SpecEmbeddedYamlReader} reads it; no
 * external library). The value model: {@link LinkedHashMap}{@code <String,
 * Object>} (key order kept), {@link ArrayList}, {@link String}, {@link Integer}
 * / {@link Long} / {@link Double}, {@link Boolean} and {@code null}.
 */
public final class SpecEmbeddedParse {
  /** Why the text does not read: the message and the 1-based line, or {@code null}. */
  public static final class Problem {
    /**
     * What is wrong. A message from the YAML reader itself is its own and
     * differs between runtimes; the line is the contract.
     */
    public final String message;

    /** The 1-based line (in the text), or {@code null}. */
    public final Integer line;

    public Problem(String message, Integer line) {
      this.message = message;
      this.line = line;
    }
  }

  /** The prefix of an {@code embeddedParse} message the YAML reader words. */
  public static final String PARSER_PREFIX = "the YAML does not parse: ";

  /** The value; {@code null} too when {@link #errors} is not empty. */
  public final Object value;

  /** The line (1-based, in the text) of each node, by its JSON Pointer ({@code ""} the root). */
  public final Map<String, Integer> lines;

  /** Why the text does not read, in order. */
  public final List<Problem> errors;

  /** The line (1-based) of the first YAML comment, or {@code null}. */
  public final Integer commentLine;

  private SpecEmbeddedParse(
      Object value, Map<String, Integer> lines, List<Problem> errors, Integer commentLine) {
    this.value = value;
    this.lines = Collections.unmodifiableMap(lines);
    this.errors = Collections.unmodifiableList(errors);
    this.commentLine = commentLine;
  }

  /** Whether the text reads. */
  public boolean ok() {
    return errors.isEmpty();
  }

  /** The line of the node at {@code pointer}, else of its nearest ancestor that has one. */
  public Integer lineOf(String pointer) {
    String current = pointer;
    while (true) {
      Integer line = lines.get(current);
      if (line != null) {
        return line;
      }
      if (current.isEmpty()) {
        return null;
      }
      current = current.substring(0, current.lastIndexOf('/'));
    }
  }

  /**
   * Reads the YAML {@code text} of an embedded value (YAML 1.2 core schema,
   * aliases expanded, dates kept as the string written). A map key that is
   * not a string is an error at its line.
   */
  public static SpecEmbeddedParse parse(String text) {
    SpecEmbeddedYamlReader.Node root;
    try {
      root = SpecEmbeddedYamlReader.read(text);
    } catch (SpecEmbeddedYamlReader.YamlError e) {
      List<Problem> errors = new ArrayList<>();
      errors.add(new Problem(PARSER_PREFIX + e.getMessage(), e.line));
      return new SpecEmbeddedParse(null, new LinkedHashMap<>(), errors, null);
    } catch (RuntimeException e) {
      List<Problem> errors = new ArrayList<>();
      errors.add(new Problem(PARSER_PREFIX + e, null));
      return new SpecEmbeddedParse(null, new LinkedHashMap<>(), errors, null);
    }
    Converter c = new Converter();
    Object value = c.convert(root, "");
    if (!c.errors.isEmpty()) {
      return new SpecEmbeddedParse(null, c.lines, c.errors, null);
    }
    return new SpecEmbeddedParse(
        value, c.lines, new ArrayList<>(), firstCommentLine(text, c.scalarSpans));
  }

  private static final class Converter {
    final List<int[]> scalarSpans = new ArrayList<>();
    final List<Problem> errors = new ArrayList<>();
    final Map<String, Integer> lines = new LinkedHashMap<>();

    Object convert(SpecEmbeddedYamlReader.Node node, String pointer) {
      lines.put(pointer, node.line);
      if (node.kind == SpecEmbeddedYamlReader.Node.MAP) {
        Map<String, Object> result = new LinkedHashMap<>();
        for (int i = 0; i < node.keys.size(); i++) {
          SpecEmbeddedYamlReader.Node keyNode = node.keys.get(i);
          if (keyNode.kind == SpecEmbeddedYamlReader.Node.SCALAR) {
            scalarSpans.add(new int[] {keyNode.start, keyNode.end});
          }
          Object key =
              keyNode.kind == SpecEmbeddedYamlReader.Node.SCALAR ? keyNode.value : null;
          if (!(key instanceof String)) {
            String keyText = keyNode.text == null ? "" : keyNode.text.trim();
            errors.add(new Problem("map key " + keyText + " is not a string", keyNode.line));
            continue;
          }
          String k = (String) key;
          result.put(k, convert(node.values.get(i), pointer + "/" + escapePointer(k)));
        }
        return result;
      }
      if (node.kind == SpecEmbeddedYamlReader.Node.SEQ) {
        List<Object> out = new ArrayList<>();
        for (int i = 0; i < node.items.size(); i++) {
          out.add(convert(node.items.get(i), pointer + "/" + i));
        }
        return out;
      }
      scalarSpans.add(new int[] {node.start, node.end});
      return node.value;
    }
  }

  /**
   * The 1-based line of the first comment in {@code content}: a {@code #} at
   * the start of a line or after a space or tab that lies inside no scalar.
   */
  private static Integer firstCommentLine(String content, List<int[]> scalarSpans) {
    int offset = 0;
    String[] lines = content.split("\n", -1);
    for (int line = 0; line < lines.length; line++) {
      String text = lines[line];
      for (int c = 0; c < text.length(); c++) {
        if (text.charAt(c) != '#') {
          continue;
        }
        if (c > 0 && text.charAt(c - 1) != ' ' && text.charAt(c - 1) != '\t') {
          continue;
        }
        int at = offset + c;
        boolean inside = false;
        for (int[] s : scalarSpans) {
          if (at >= s[0] && at < s[1]) {
            inside = true;
            break;
          }
        }
        if (!inside) {
          return line + 1;
        }
      }
      offset += text.length() + 1;
    }
    return null;
  }

  static String escapePointer(String key) {
    return key.replace("~", "~0").replace("/", "~1");
  }
}
