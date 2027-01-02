package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.function.Function;

/**
 * The checks of an embedded YAML value (SOM §11.3 rule 7; DocSpecs
 * specification, <i>Embedded YAML</i>) under the DocSpecs finding names — a
 * port of the Dart {@code checkEmbeddedYaml} / {@code checkEmbeddedValue}:
 * {@code embeddedParse}, {@code embeddedComments} (a warning), {@code
 * embeddedSchema}, {@code embeddedDuplicateKey}, {@code
 * embeddedSchemaNotFound} and {@code embeddedSchemaUnsupported}.
 */
public final class SpecEmbeddedCheck {
  private SpecEmbeddedCheck() {}

  /**
   * The findings of an embedded YAML {@code text} (the content of its fenced
   * block, whose first line is line {@code firstLine}) of a member defined by
   * {@code content} in the section {@code sectionId}, in this order: the parse
   * ({@code embeddedParse}, and nothing else then), the comments ({@code
   * embeddedComments}), then {@link #checkValue}.
   */
  public static List<SpecEmbeddedFinding> checkYaml(
      String text,
      SpecEmbeddedContent content,
      SpecSchemaResolver resolver,
      String sectionId,
      int firstLine) {
    SpecEmbeddedParse parsed = SpecEmbeddedParse.parse(text);
    List<SpecEmbeddedFinding> findings = new ArrayList<>();
    if (!parsed.ok()) {
      for (SpecEmbeddedParse.Problem p : parsed.errors) {
        findings.add(
            new SpecEmbeddedFinding(
                DocSpecsViolation.RULE_EMBEDDED_PARSE, p.message, doc(firstLine, p.line)));
      }
      return findings;
    }
    if (parsed.commentLine != null) {
      findings.add(
          new SpecEmbeddedFinding(
              DocSpecsViolation.RULE_EMBEDDED_COMMENTS,
              "the YAML block holds comments, which a canonical write drops; a remark belongs"
                  + " in a notes field",
              doc(firstLine, parsed.commentLine)));
    }
    findings.addAll(
        checkValue(
            parsed.value,
            content,
            resolver,
            sectionId,
            pointer -> doc(firstLine, parsed.lineOf(pointer))));
    return findings;
  }

  /**
   * The findings of a stored embedded value {@code text} of the member {@code
   * content} in the section {@code sectionId} (the instance tier, SOM §9
   * phase 11): {@code embeddedMissing} for an empty value, and for rendition
   * text ({@link SpecEmbedded#isEmbeddedRenditionText}) whose content is not
   * one fenced {@code yaml} block (else its block is checked, lines counted in
   * {@code text}); otherwise {@link #checkYaml}, lines counted in the YAML
   * text.
   */
  public static List<SpecEmbeddedFinding> checkStored(
      String text, SpecEmbeddedContent content, SpecSchemaResolver resolver, String sectionId) {
    List<SpecEmbeddedFinding> out = new ArrayList<>();
    if (text.trim().isEmpty()) {
      out.add(
          new SpecEmbeddedFinding(
              DocSpecsViolation.RULE_EMBEDDED_MISSING, "the member holds no value", null));
      return out;
    }
    if (SpecEmbedded.isEmbeddedRenditionText(text)) {
      SpecEmbeddedBlock block = SpecEmbeddedBlock.find(java.util.Arrays.asList(text.split("\n", -1)));
      if (block.problem != null) {
        out.add(new SpecEmbeddedFinding(DocSpecsViolation.RULE_EMBEDDED_MISSING, block.problem, null));
        return out;
      }
      return checkYaml(block.content, content, resolver, sectionId, block.contentLine);
    }
    return checkYaml(text, content, resolver, sectionId, 1);
  }

  private static Integer doc(int firstLine, Integer yamlLine) {
    return yamlLine == null ? null : firstLine + yamlLine - 1;
  }

  /**
   * The findings of a parsed embedded {@code value}, in this order: the shape
   * (an {@code embeddedSchema} at {@code $}), the item key ({@code
   * embeddedDuplicateKey}: an entry without the key, a key value that repeats —
   * reported at the repeat), then the schema — {@code embeddedSchemaNotFound}
   * when it or a schema it {@code $ref}s is not found, else each unsupported
   * keyword met ({@code embeddedSchemaUnsupported}) and each error ({@code
   * embeddedSchema}, {@code <JSON path>: <message>}). {@code lineOf} maps a
   * JSON Pointer to its line; {@code null} names none.
   */
  public static List<SpecEmbeddedFinding> checkValue(
      Object value,
      SpecEmbeddedContent content,
      SpecSchemaResolver resolver,
      String sectionId,
      Function<String, Integer> lineOf) {
    Function<String, Integer> line = p -> lineOf == null ? null : lineOf.apply(p);
    List<SpecEmbeddedFinding> findings = new ArrayList<>();

    boolean fits;
    switch (content.shape) {
      case "list":
        fits = value instanceof List;
        break;
      case "map":
        fits = value instanceof Map;
        break;
      default:
        fits = true;
    }
    if (!fits) {
      findings.add(
          new SpecEmbeddedFinding(
              DocSpecsViolation.RULE_EMBEDDED_SCHEMA,
              "$: the value must be a "
                  + content.shape
                  + " (shape: "
                  + content.shape
                  + "), not "
                  + jsonTypeArticle(value),
              line.apply("")));
    }

    String itemKey = content.itemKey;
    if (itemKey != null && value instanceof List) {
      List<?> list = (List<?>) value;
      Map<String, Integer> seen = new LinkedHashMap<>();
      for (int i = 0; i < list.size(); i++) {
        Object entry = list.get(i);
        Integer entryLine = line.apply("/" + i);
        if (!(entry instanceof Map) || !((Map<?, ?>) entry).containsKey(itemKey)) {
          findings.add(
              new SpecEmbeddedFinding(
                  DocSpecsViolation.RULE_EMBEDDED_DUPLICATE_KEY,
                  "$[" + i + "]: the entry has no " + itemKey,
                  entryLine));
          continue;
        }
        String keyValue = keyString(((Map<?, ?>) entry).get(itemKey));
        if (seen.containsKey(keyValue)) {
          findings.add(
              new SpecEmbeddedFinding(
                  DocSpecsViolation.RULE_EMBEDDED_DUPLICATE_KEY,
                  SpecEmbeddedContent.entryAddress(sectionId, keyValue)
                      + ": "
                      + itemKey
                      + " "
                      + keyValue
                      + " repeats"
                      + lines(seen.get(keyValue), entryLine),
                  entryLine));
        } else {
          seen.put(keyValue, entryLine);
        }
      }
    }

    String name = content.schema;
    if (name == null) {
      findings.add(
          new SpecEmbeddedFinding(
              DocSpecsViolation.RULE_EMBEDDED_SCHEMA_NOT_FOUND, "the member names no schema", null));
      return findings;
    }
    SpecResolvedSchema root = resolver.resolve(name);
    if (root == null) {
      findings.add(
          new SpecEmbeddedFinding(
              DocSpecsViolation.RULE_EMBEDDED_SCHEMA_NOT_FOUND,
              "the schema " + name + " is neither a readable path nor a known $id",
              null));
      return findings;
    }
    SpecJsonSchemaChecker checker = new SpecJsonSchemaChecker(resolver);
    String missing = checker.missingReference(root, name);
    if (missing != null) {
      findings.add(
          new SpecEmbeddedFinding(DocSpecsViolation.RULE_EMBEDDED_SCHEMA_NOT_FOUND, missing, null));
      return findings;
    }
    SpecJsonSchemaResult result = checker.check(value, root, name);
    for (SpecJsonSchemaUnsupported u : result.unsupported) {
      findings.add(
          new SpecEmbeddedFinding(
              DocSpecsViolation.RULE_EMBEDDED_SCHEMA_UNSUPPORTED, u.message(), null));
    }
    for (SpecJsonSchemaError e : result.errors) {
      findings.add(
          new SpecEmbeddedFinding(
              DocSpecsViolation.RULE_EMBEDDED_SCHEMA,
              e.path + ": " + e.message,
              line.apply(e.pointer)));
    }
    return findings;
  }

  /** {@code " (lines A and B)"} naming the lines of a repeated key; empty when neither is known. */
  private static String lines(Integer first, Integer second) {
    if (first == null && second == null) {
      return "";
    }
    return " (lines "
        + (first == null ? "?" : first.toString())
        + " and "
        + (second == null ? "?" : second.toString())
        + ")";
  }

  /**
   * An item key value as the address and the messages write it, as Dart's
   * string interpolation prints it: a string as it is, a boolean or number as
   * canonical YAML, a list or map in Dart's {@code [a, b]} / {@code {k: v}}
   * form.
   */
  static String keyString(Object v) {
    if (v == null) {
      return "null";
    }
    if (v instanceof String) {
      return (String) v;
    }
    if (v instanceof Boolean || v instanceof Number) {
      return SpecDocumentYaml.reviewScalar(v);
    }
    if (v instanceof List) {
      List<String> parts = new ArrayList<>();
      for (Object x : (List<?>) v) {
        parts.add(keyString(x));
      }
      return "[" + String.join(", ", parts) + "]";
    }
    if (v instanceof Map) {
      List<String> parts = new ArrayList<>();
      for (Map.Entry<?, ?> e : ((Map<?, ?>) v).entrySet()) {
        parts.add(e.getKey() + ": " + keyString(e.getValue()));
      }
      return "{" + String.join(", ", parts) + "}";
    }
    return String.valueOf(v);
  }

  private static String jsonTypeArticle(Object value) {
    if (value == null) {
      return "null";
    }
    if (value instanceof List) {
      return "a list";
    }
    if (value instanceof Map) {
      return "a map";
    }
    if (value instanceof String) {
      return "a string";
    }
    if (value instanceof Boolean) {
      return "a boolean";
    }
    if (value instanceof Number) {
      return "a number";
    }
    return "a value";
  }
}
