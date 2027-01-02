package tom_som_runtime;

import java.math.BigInteger;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.regex.Pattern;

/**
 * Embedded members (SOM §11.3 rule 7, SOM §12.3 rule 8): a member annotated
 * {@code @ContentType('Embedded', …)} holds a YAML value checked against a
 * JSON Schema — the release document's dependency changes ({@code DEPCH}, a
 * list of todos keyed by {@code id}) are one. A port of {@code
 * tom_som_dart_runtime/lib/src/spec_embedded.dart} (by way of the TypeScript
 * runtime's {@code spec_embedded.ts}); the conformance corpus {@code
 * embedded_cases.json} holds the runtimes to the same bytes.
 *
 * <ul>
 *   <li><b>Stored as text.</b> A {@link SpecDocument} keeps the value as its
 *       YAML text in the content store, so {@code content(path)} answers the
 *       text and every text-level tool (review marks, diffs) keeps working;
 *       {@link #embedded} answers the parsed value. The {@code .tomspecs.yaml}
 *       codec writes it as the YAML list or mapping itself ({@link
 *       SpecDocumentYaml}), the Markdown rendition as one fenced {@code yaml}
 *       block ({@link #embeddedYamlFence}).
 *   <li><b>Written canonically.</b> {@link #setEmbedded} writes a value as
 *       canonical YAML ({@link #writeEmbeddedYaml}): the keys of a mapping in
 *       the order its schema declares them, two-space indent, block style only,
 *       strings quoted only where YAML needs it — so rewriting an unchanged
 *       value changes no byte. It refuses a value its schema does not accept and
 *       a stored block it cannot read. A document bound to its model ({@link
 *       SpecEmbeddedBinding}) writes every value of an embedded member this way.
 *   <li><b>Checked</b> as DocSpecs checks it ({@link SpecEmbeddedCheck}), under
 *       the same finding names.
 * </ul>
 *
 * <p><b>The data model.</b> A value is JSON with ordered mappings: {@code
 * null}, a {@link Boolean}, a {@link String}, a number ({@link Integer}, {@link
 * Long}, {@link BigInteger}; a {@link Double} for a float, {@code 1.0}
 * included), a {@link List}, or a {@link Map} with string keys kept in their
 * order ({@link LinkedHashMap}).
 */
public final class SpecEmbedded {
  private SpecEmbedded() {}

  // --- the definition -------------------------------------------------------

  /**
   * The definition of the embedded member at {@code path} of a document of
   * {@code model}; {@code null} when {@code path} is no embedded content leaf.
   */
  public static SpecEmbeddedContent specEmbeddedContentAt(SpecModel model, String path) {
    SpecResolution res = new SpecReflection(model).resolve(path);
    if (res == null || res.kind != SpecNodeKind.CONTENT) {
      return null;
    }
    return SpecEmbeddedContent.ofField(res.field);
  }

  /**
   * The section id an embedded value at {@code path} reports its entries under
   * ({@code DEPCH} in {@code DEPCH#DEP-3}): the stored id of the item it
   * belongs to, else the owner's section id, else the owner's path segment.
   */
  public static String specEmbeddedSectionId(SpecModel model, SpecDocument doc, String path) {
    int slash = path.lastIndexOf('/');
    if (slash <= 0) {
      return path;
    }
    String owner = path.substring(0, slash);
    String stored = doc.itemSectionId(owner);
    if (stored != null) {
      return stored;
    }
    SpecResolution res = new SpecReflection(model).resolve(owner);
    if (res != null) {
      if (res.field != null && res.field.sectionId != null) {
        return res.field.sectionId;
      }
      if (res.targetClass != null && res.targetClass.sectionId != null) {
        return res.targetClass.sectionId;
      }
      if (res.field == null && res.root != null && res.root.sectionId != null) {
        return res.root.sectionId;
      }
    }
    return owner.substring(owner.lastIndexOf('/') + 1);
  }

  // --- the fenced block of a rendition --------------------------------------

  private static final Pattern FENCE_AT_COLUMN_0 = Pattern.compile("^(```|~~~)", Pattern.MULTILINE);

  /**
   * Whether a stored embedded value is rendition text rather than YAML: it
   * holds a line opening a fence at column 0 ({@code ```} or {@code ~~~}),
   * which no YAML text of a value holds. Such text comes from a Markdown
   * section whose content was not one fenced {@code yaml} block; it is kept as
   * written.
   */
  public static boolean isEmbeddedRenditionText(String text) {
    return FENCE_AT_COLUMN_0.matcher(text).find();
  }

  /**
   * The fenced block the Markdown rendition writes for the stored YAML {@code
   * text}: a {@code yaml} fence of backticks one longer than the longest run
   * of backticks starting any line of {@code text} (at least three), so no
   * line of the value can close it. Rendition text ({@link
   * #isEmbeddedRenditionText}) is written as it is.
   */
  public static String embeddedYamlFence(String text) {
    if (isEmbeddedRenditionText(text)) {
      return text;
    }
    int longest = 0;
    for (String line : text.split("\n", -1)) {
      String stripped = line.replaceFirst("^\\s+", "");
      int n = 0;
      while (n < stripped.length() && stripped.charAt(n) == '`') {
        n++;
      }
      if (n > longest) {
        longest = n;
      }
    }
    String fence = "`".repeat(longest + 1 < 3 ? 3 : longest + 1);
    return fence + "yaml\n" + text + "\n" + fence;
  }

  /**
   * The stored text of a Markdown section's body {@code value} for an embedded
   * member: the inner text of its one fenced {@code yaml} block, else {@code
   * value} as written (reported by the validators as {@code embeddedMissing}).
   */
  public static String embeddedTextOfRendition(String value) {
    SpecEmbeddedBlock block = SpecEmbeddedBlock.find(java.util.Arrays.asList(value.split("\n", -1)));
    return block.problem == null ? block.content : value;
  }

  // --- the data model -------------------------------------------------------

  /**
   * {@code value} in the data model, checked: {@code null}, a boolean, a
   * string, a finite number, a list of such values, or a map with string keys
   * (a new {@link LinkedHashMap} in the given key order).
   *
   * @throws IllegalArgumentException for anything else
   */
  public static Object toEmbeddedJson(Object value) {
    if (value == null
        || value instanceof Boolean
        || value instanceof String
        || value instanceof Integer
        || value instanceof Long
        || value instanceof Short
        || value instanceof Byte
        || value instanceof BigInteger) {
      return value;
    }
    if (value instanceof Double || value instanceof Float) {
      double d = ((Number) value).doubleValue();
      if (Double.isNaN(d) || Double.isInfinite(d)) {
        throw new IllegalArgumentException(value + ": not a finite number");
      }
      return value instanceof Float ? Double.valueOf(d) : value;
    }
    if (value instanceof List) {
      List<Object> out = new ArrayList<>();
      for (Object v : (List<?>) value) {
        out.add(toEmbeddedJson(v));
      }
      return out;
    }
    if (value instanceof Map) {
      Map<String, Object> out = new LinkedHashMap<>();
      for (Map.Entry<?, ?> e : ((Map<?, ?>) value).entrySet()) {
        if (!(e.getKey() instanceof String)) {
          throw new IllegalArgumentException(e.getKey() + ": a map key is not a string");
        }
        out.put((String) e.getKey(), toEmbeddedJson(e.getValue()));
      }
      return out;
    }
    throw new IllegalArgumentException(
        value + ": not a JSON value (list, map, string, number, boolean or null)");
  }

  /**
   * The data-model value of a node of the full YAML reader (an alias is its
   * anchored node).
   *
   * @throws IllegalArgumentException for a map key that is not a string
   */
  static Object embeddedValueOfYamlNode(SpecEmbeddedYamlReader.Node node) {
    if (node.kind == SpecEmbeddedYamlReader.Node.MAP) {
      Map<String, Object> out = new LinkedHashMap<>();
      for (int i = 0; i < node.keys.size(); i++) {
        SpecEmbeddedYamlReader.Node key = node.keys.get(i);
        Object k = key.kind == SpecEmbeddedYamlReader.Node.SCALAR ? key.value : null;
        if (!(k instanceof String)) {
          throw new IllegalArgumentException("a map key is not a string");
        }
        out.put((String) k, embeddedValueOfYamlNode(node.values.get(i)));
      }
      return out;
    }
    if (node.kind == SpecEmbeddedYamlReader.Node.SEQ) {
      List<Object> out = new ArrayList<>();
      for (SpecEmbeddedYamlReader.Node item : node.items) {
        out.add(embeddedValueOfYamlNode(item));
      }
      return out;
    }
    return node.value;
  }

  // --- canonical writing ----------------------------------------------------

  /**
   * The view of {@code content}'s schema the canonical writing orders keys by;
   * {@code null} when the content names no schema or it is not found (keys
   * then keep their given order).
   */
  public static SpecSchemaView embeddedSchemaView(
      SpecEmbeddedContent content, SpecSchemaResolver resolver) {
    String name = content == null ? null : content.schema;
    if (name == null) {
      return null;
    }
    SpecResolvedSchema found = resolver.resolve(name);
    return found == null ? null : SpecSchemaView.of(resolver, found, name);
  }

  /**
   * {@code value} (the data model) as canonical YAML text, without a final line
   * break (SOM §11.3 rule 7):
   *
   * <ul>
   *   <li>the keys of a mapping in the order {@code schema} declares its {@code
   *       properties} ({@link SpecSchemaView#propertyOrder}; a {@code $ref}'d
   *       schema's first), then the keys it does not name in their given order;
   *   <li>block style, two-space indent: a nested mapping or list under its key
   *       indented by two, a list item {@code - } with the rest of its lines
   *       indented by two; an empty list {@code []}, an empty mapping {@code
   *       {}} — the only flow style written;
   *   <li>{@code null}, {@code true} / {@code false}, an integer in decimal, a
   *       float as the review pass prints it ({@link
   *       SpecDocumentYaml#reviewScalar});
   *   <li>a string plain when {@link SpecDocumentYaml#isPlainYamlScalar} allows
   *       it and the YAML 1.2 core schema reads it as a string; a string with
   *       line breaks as a {@code |-} block when {@link #isEmbeddedBlockString}
   *       allows it (verified by reading it back); every other string
   *       double-quoted ({@link #embeddedDoubleQuoted}). A mapping key is
   *       written the same way, never as a block.
   * </ul>
   *
   * @throws IllegalArgumentException when {@code value} is no JSON value
   */
  public static String writeEmbeddedYaml(Object value, SpecSchemaView schema) {
    List<String> lines = embeddedYamlLines(value, schema);
    if (isCollection(value)) {
      return String.join("\n", lines);
    }
    StringBuilder b = new StringBuilder(lines.get(0));
    for (int i = 1; i < lines.size(); i++) {
      b.append('\n').append(indent(lines.get(i)));
    }
    return b.toString();
  }

  /** {@link #writeEmbeddedYaml} with no schema: keys in their given order. */
  public static String writeEmbeddedYaml(Object value) {
    return writeEmbeddedYaml(value, null);
  }

  /**
   * The canonical lines of {@code value} as a mapping value or list item lays
   * them out: the first line follows {@code key: } or {@code - }; every further
   * line is indented by two by the caller (a block scalar's text lines come
   * unindented). A non-empty list or mapping starts on its own line under its
   * key.
   */
  public static List<String> embeddedYamlLines(Object value, SpecSchemaView schema) {
    List<String> out = new ArrayList<>();
    if (value instanceof List) {
      List<?> list = (List<?>) value;
      if (list.isEmpty()) {
        out.add("[]");
        return out;
      }
      SpecSchemaView items = schema == null ? null : schema.items();
      for (Object item : list) {
        List<String> lines = embeddedYamlLines(item, items);
        out.add("- " + lines.get(0));
        for (int i = 1; i < lines.size(); i++) {
          out.add(indent(lines.get(i)));
        }
      }
      return out;
    }
    if (value instanceof Map) {
      Map<?, ?> map = (Map<?, ?>) value;
      if (map.isEmpty()) {
        out.add("{}");
        return out;
      }
      List<String> order = schema == null ? new ArrayList<>() : schema.propertyOrder();
      List<String> keys = new ArrayList<>();
      for (String k : order) {
        if (map.containsKey(k)) {
          keys.add(k);
        }
      }
      for (Object k : map.keySet()) {
        if (!order.contains(String.valueOf(k))) {
          keys.add(String.valueOf(k));
        }
      }
      for (String key : keys) {
        Object child = map.get(key);
        List<String> lines = embeddedYamlLines(child, schema == null ? null : schema.child(key));
        String rendered = keyText(key);
        boolean nonEmpty =
            (child instanceof List && !((List<?>) child).isEmpty())
                || (child instanceof Map && !((Map<?, ?>) child).isEmpty());
        if (nonEmpty) {
          out.add(rendered + ":");
          for (String line : lines) {
            out.add(indent(line));
          }
        } else {
          out.add(rendered + ": " + lines.get(0));
          for (int i = 1; i < lines.size(); i++) {
            out.add(indent(lines.get(i)));
          }
        }
      }
      return out;
    }
    return scalarLines(value);
  }

  private static boolean isCollection(Object v) {
    return v instanceof List || v instanceof Map;
  }

  private static String indent(String line) {
    return line.isEmpty() ? "" : "  " + line;
  }

  private static String keyText(String key) {
    return isPlainString(key) ? key : embeddedDoubleQuoted(key);
  }

  private static List<String> scalarLines(Object value) {
    List<String> out = new ArrayList<>();
    if (value == null) {
      out.add("null");
      return out;
    }
    if (value instanceof Boolean || value instanceof Number) {
      out.add(SpecDocumentYaml.reviewScalar(value));
      return out;
    }
    if (value instanceof String) {
      String s = (String) value;
      if (isPlainString(s)) {
        out.add(s);
        return out;
      }
      if (isEmbeddedBlockString(s)) {
        String[] lines = s.split("\n", -1);
        if (blockReadsBack(lines, s)) {
          out.add("|-");
          for (String line : lines) {
            out.add(line);
          }
          return out;
        }
      }
      out.add(embeddedDoubleQuoted(s));
      return out;
    }
    throw new IllegalArgumentException(value + ": not a JSON value");
  }

  private static final Pattern CORE_NULL = Pattern.compile("^(~|null|Null|NULL)$");
  private static final Pattern CORE_BOOL =
      Pattern.compile("^(true|True|TRUE|false|False|FALSE)$");
  private static final Pattern CORE_INT =
      Pattern.compile("^([-+]?[0-9]+|0o[0-7]+|0x[0-9a-fA-F]+)$");
  private static final Pattern CORE_FLOAT =
      Pattern.compile(
          "^([-+]?(\\.[0-9]+|[0-9]+(\\.[0-9]*)?)([eE][-+]?[0-9]+)?|[-+]?\\.(inf|Inf|INF)|\\.(nan|NaN|NAN))$");

  /**
   * Whether {@code s} is written plain: {@link SpecDocumentYaml#isPlainYamlScalar}
   * allows it and the YAML 1.2 core schema reads it as a string (not {@code
   * true}, {@code 42}, {@code null}, …).
   */
  private static boolean isPlainString(String s) {
    return SpecDocumentYaml.isPlainYamlScalar(s)
        && !CORE_NULL.matcher(s).find()
        && !CORE_BOOL.matcher(s).find()
        && !CORE_INT.matcher(s).find()
        && !CORE_FLOAT.matcher(s).find();
  }

  /**
   * Whether the string {@code s} may be written as a {@code |-} block: it holds
   * a line break and does not end with one; it holds no control character but
   * the line break and tab (none below U+0020 otherwise, none from U+007F to
   * U+009F, no U+FEFF, U+2028, U+2029); its first non-empty line does not start
   * with a space; and no line is made of spaces and tabs alone.
   */
  public static boolean isEmbeddedBlockString(String s) {
    if (!s.contains("\n") || s.endsWith("\n")) {
      return false;
    }
    for (int i = 0; i < s.length(); ) {
      int c = s.codePointAt(i);
      i += Character.charCount(c);
      if (c == 0x0a || c == 0x09) {
        continue;
      }
      if (c < 0x20 || (c >= 0x7f && c <= 0x9f) || c == 0xfeff || c == 0x2028 || c == 0x2029) {
        return false;
      }
    }
    String[] lines = s.split("\n", -1);
    for (String line : lines) {
      if (!line.isEmpty() && allWhiteSpace(line)) {
        return false;
      }
    }
    String first = "";
    for (String line : lines) {
      if (!line.isEmpty()) {
        first = line;
        break;
      }
    }
    return !first.startsWith(" ");
  }

  /**
   * Whether {@code s} is made of white space alone, as Dart's and JavaScript's
   * {@code trim} read it (the Unicode space separators, U+FEFF and the line
   * terminators included).
   */
  private static boolean allWhiteSpace(String s) {
    for (int i = 0; i < s.length(); i++) {
      char c = s.charAt(i);
      boolean ws =
          (c >= 0x09 && c <= 0x0d)
              || c == 0x20
              || c == 0x85
              || c == 0xa0
              || c == 0x1680
              || (c >= 0x2000 && c <= 0x200a)
              || c == 0x2028
              || c == 0x2029
              || c == 0x202f
              || c == 0x205f
              || c == 0x3000
              || c == 0xfeff;
      if (!ws) {
        return false;
      }
    }
    return true;
  }

  private static boolean blockReadsBack(String[] lines, String value) {
    StringBuilder text = new StringBuilder("_v: |-\n");
    for (String line : lines) {
      text.append(indent(line)).append('\n');
    }
    try {
      SpecEmbeddedYamlReader.Node parsed = SpecEmbeddedYamlReader.read(text.toString());
      if (parsed.kind != SpecEmbeddedYamlReader.Node.MAP) {
        return false;
      }
      for (int i = 0; i < parsed.keys.size(); i++) {
        SpecEmbeddedYamlReader.Node key = parsed.keys.get(i);
        if (key.kind == SpecEmbeddedYamlReader.Node.SCALAR && "_v".equals(key.value)) {
          SpecEmbeddedYamlReader.Node v = parsed.values.get(i);
          return v.kind == SpecEmbeddedYamlReader.Node.SCALAR && value.equals(v.value);
        }
      }
      return false;
    } catch (RuntimeException e) {
      return false;
    }
  }

  private static void hex(StringBuilder b, int c) {
    b.append(String.format("\\u%04x", c));
  }

  /**
   * {@code s} as a double-quoted YAML scalar: {@code "} and {@code \} escaped
   * with a backslash; line feed, tab, carriage return, backspace and form feed
   * as {@code \n}, {@code \t}, {@code \r}, {@code \b}, {@code \f}; every other
   * character below U+0020, from U+007F to U+009F, U+FEFF, U+2028, U+2029 and
   * an unpaired surrogate as a backslash, {@code u} and four lower-case hex digits;
   * everything else as it is.
   */
  public static String embeddedDoubleQuoted(String s) {
    StringBuilder b = new StringBuilder("\"");
    for (int i = 0; i < s.length(); i++) {
      char c = s.charAt(i);
      if (Character.isHighSurrogate(c)) {
        if (i + 1 < s.length() && Character.isLowSurrogate(s.charAt(i + 1))) {
          b.append(c).append(s.charAt(i + 1));
          i++;
          continue;
        }
        hex(b, c);
        continue;
      }
      if (Character.isLowSurrogate(c)) {
        hex(b, c);
        continue;
      }
      switch (c) {
        case '"':
          b.append("\\\"");
          break;
        case '\\':
          b.append("\\\\");
          break;
        case '\n':
          b.append("\\n");
          break;
        case '\t':
          b.append("\\t");
          break;
        case '\r':
          b.append("\\r");
          break;
        case '\b':
          b.append("\\b");
          break;
        case '\f':
          b.append("\\f");
          break;
        default:
          if (c < 0x20 || (c >= 0x7f && c <= 0x9f) || c == 0xfeff || c == 0x2028 || c == 0x2029) {
            hex(b, c);
          } else {
            b.append(c);
          }
      }
    }
    return b.append('"').toString();
  }

  // --- the API on SpecDocument ----------------------------------------------

  private static List<SpecEmbeddedFinding> parseFindings(SpecEmbeddedParse parsed) {
    List<SpecEmbeddedFinding> out = new ArrayList<>();
    for (SpecEmbeddedParse.Problem p : parsed.errors) {
      out.add(new SpecEmbeddedFinding(DocSpecsViolation.RULE_EMBEDDED_PARSE, p.message, p.line));
    }
    return out;
  }

  /**
   * The parsed value at {@code path} (lists, maps, strings, numbers, booleans,
   * null); {@code null} when the path holds nothing.
   *
   * @throws SpecEmbeddedException {@code embeddedParse}, or {@code
   *     embeddedMissing} for rendition text, when the stored text does not read
   */
  public static Object embedded(SpecDocument doc, String path) {
    String text = doc.content(path);
    if (text == null || text.isEmpty()) {
      return null;
    }
    if (isEmbeddedRenditionText(text)) {
      throw new SpecEmbeddedException(
          DocSpecsViolation.RULE_EMBEDDED_MISSING,
          path,
          "the stored text is not YAML but a section body that is not one fenced yaml block");
    }
    SpecEmbeddedParse parsed = SpecEmbeddedParse.parse(text);
    if (!parsed.ok()) {
      throw new SpecEmbeddedException(
          DocSpecsViolation.RULE_EMBEDDED_PARSE,
          path,
          parsed.errors.get(0).message,
          parseFindings(parsed));
    }
    return parsed.value;
  }

  /**
   * Writes {@code value} (the data model, {@link #toEmbeddedJson}) at the
   * embedded member {@code path} of a document of {@code model} as canonical
   * YAML ({@link #writeEmbeddedYaml}, keys in its schema's order). Every
   * runtime writer of an embedded value goes through here.
   *
   * <p>Refused with a {@link SpecEmbeddedException}, nothing written: {@code
   * embeddedParse} when the text stored there does not read (it is never
   * rewritten unread); {@code embeddedSchema}, {@code embeddedDuplicateKey} or
   * {@code embeddedSchemaNotFound} when {@code value} does not pass {@link
   * SpecEmbeddedCheck#checkValue} (an unsupported keyword alone does not refuse
   * it). {@code schemas} finds the schema ({@code null}: the bundled copies).
   *
   * @throws IllegalArgumentException when {@code path} is no embedded member or
   *     {@code value} is no JSON value
   */
  public static void setEmbedded(
      SpecDocument doc, String path, Object value, SpecModel model, SpecSchemaResolver schemas) {
    SpecEmbeddedContent def = specEmbeddedContentAt(model, path);
    if (def == null) {
      throw new IllegalArgumentException(path + ": is no embedded member");
    }
    String existing = doc.content(path);
    if (existing != null && !existing.isEmpty()) {
      SpecEmbeddedParse parsed =
          isEmbeddedRenditionText(existing) ? null : SpecEmbeddedParse.parse(existing);
      if (parsed == null || !parsed.ok()) {
        throw new SpecEmbeddedException(
            DocSpecsViolation.RULE_EMBEDDED_PARSE,
            path,
            "the stored block does not parse; it is not overwritten",
            parsed == null ? null : parseFindings(parsed));
      }
    }
    Object json = toEmbeddedJson(value);
    SpecSchemaResolver resolver = schemas != null ? schemas : new SpecSchemaResolver();
    List<SpecEmbeddedFinding> refusing =
        refusing(
            SpecEmbeddedCheck.checkValue(
                json, def, resolver, specEmbeddedSectionId(model, doc, path), null));
    if (!refusing.isEmpty()) {
      throw new SpecEmbeddedException(
          refusing.get(0).code, path, refusing.get(0).message, refusing);
    }
    doc.setContent(path, writeEmbeddedYaml(json, embeddedSchemaView(def, resolver)));
  }

  /** The findings that refuse a write: every one but {@code embeddedSchemaUnsupported}. */
  static List<SpecEmbeddedFinding> refusing(List<SpecEmbeddedFinding> findings) {
    List<SpecEmbeddedFinding> out = new ArrayList<>();
    for (SpecEmbeddedFinding f : findings) {
      if (!DocSpecsViolation.RULE_EMBEDDED_SCHEMA_UNSUPPORTED.equals(f.code)) {
        out.add(f);
      }
    }
    return out;
  }

  /**
   * The entry of the list at the embedded member {@code path} whose item key
   * value is {@code key} (the {@code DEPCH#DEP-3} address); {@code null} when
   * none has it.
   *
   * @throws IllegalArgumentException when the member has no item key
   * @throws SpecEmbeddedException as {@link #embedded} throws it
   */
  @SuppressWarnings("unchecked")
  public static Map<String, Object> embeddedEntry(
      SpecDocument doc, String path, String key, SpecModel model) {
    SpecEmbeddedContent def = specEmbeddedContentAt(model, path);
    String itemKey = def == null ? null : def.itemKey;
    if (itemKey == null) {
      throw new IllegalArgumentException(path + ": is no embedded list with a key");
    }
    Object value = embedded(doc, path);
    if (!(value instanceof List)) {
      return null;
    }
    for (Object entry : (List<Object>) value) {
      if (entry instanceof Map
          && ((Map<String, Object>) entry).containsKey(itemKey)
          && SpecEmbeddedCheck.keyString(((Map<String, Object>) entry).get(itemKey)).equals(key)) {
        return (Map<String, Object>) entry;
      }
    }
    return null;
  }

  // --- every writer through the canonical writing ---------------------------

  /** Whether {@code a} and {@code b} hold the same review marks, markup for markup. */
  static boolean sameMarks(String a, String b) {
    if (!a.contains("{") && !b.contains("{")) {
      return true;
    }
    List<SpecReviewAnnotations.ReviewMark> ma = SpecReviewAnnotations.reviewMarks(a);
    List<SpecReviewAnnotations.ReviewMark> mb = SpecReviewAnnotations.reviewMarks(b);
    if (ma.size() != mb.size()) {
      return false;
    }
    for (int i = 0; i < ma.size(); i++) {
      if (!ma.get(i).markup.equals(mb.get(i).markup)) {
        return false;
      }
    }
    return true;
  }

  /**
   * {@code text} read as YAML for a write at {@code path}.
   *
   * @throws SpecEmbeddedException {@code embeddedParse} when it is rendition
   *     text or does not parse
   */
  static SpecEmbeddedParse readOrThrow(String path, String text) {
    if (isEmbeddedRenditionText(text)) {
      throw new SpecEmbeddedException(
          DocSpecsViolation.RULE_EMBEDDED_PARSE, path, "the value is a section body, not YAML");
    }
    SpecEmbeddedParse parsed = SpecEmbeddedParse.parse(text);
    if (!parsed.ok()) {
      throw new SpecEmbeddedException(
          DocSpecsViolation.RULE_EMBEDDED_PARSE,
          path,
          parsed.errors.get(0).message,
          parseFindings(parsed));
    }
    return parsed;
  }

  /**
   * The canonical text of {@code text} at {@code path} of a document of {@code
   * model}, for the writers that carry a value over as it is (a rename of an
   * id, a merge of review copies, a strip of the notation): the canonical
   * writing ({@link #writeEmbeddedYaml}, keys in the schema's order) when
   * {@code path} is an embedded member, {@code text} reads as YAML and every
   * review mark in it stays as written; {@code null} otherwise — the text is
   * then kept as written and the validators report it. The schema is not
   * checked here; {@code schemas} {@code null} is the bundled copies.
   */
  public static String embeddedCanonicalText(
      SpecModel model, String path, String text, SpecSchemaResolver schemas) {
    SpecEmbeddedContent def = specEmbeddedContentAt(model, path);
    if (def == null || text.isEmpty() || isEmbeddedRenditionText(text)) {
      return null;
    }
    SpecEmbeddedParse parsed = SpecEmbeddedParse.parse(text);
    if (!parsed.ok()) {
      return null;
    }
    String out =
        writeEmbeddedYaml(
            parsed.value,
            embeddedSchemaView(def, schemas != null ? schemas : new SpecSchemaResolver()));
    return sameMarks(text, out) ? out : null;
  }

  /** {@link #embeddedCanonicalText(SpecModel, String, String, SpecSchemaResolver)} with the bundled copies. */
  public static String embeddedCanonicalText(SpecModel model, String path, String text) {
    return embeddedCanonicalText(model, path, text, null);
  }
}
