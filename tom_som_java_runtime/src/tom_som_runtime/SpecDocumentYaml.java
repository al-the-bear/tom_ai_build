package tom_som_runtime;

import java.util.ArrayList;
import java.util.Collections;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.regex.Pattern;

/**
 * Generic YAML codec for the native {@code *.tomspecs.yaml} document format —
 * <b>hierarchical format v2</b> (SOM §12); a faithful port of
 * {@code spec_document_yaml.dart} / {@code spec_document_yaml.ts}.
 *
 * <p>One nested YAML tree whose indentation mirrors the document structure:
 * every model node becomes a mapping key ({@code <section-id> <member-name>},
 * SOM §12.2), sections nest their children, list items appear under their
 * container keyed by their stored section id (or an anonymous positional
 * {@code <member>-<n>} key), a node's own body text uses the literal key
 * {@code content}, a node's own <b>stored headline</b> (YRD3) uses the literal
 * key {@code headline}, and form fields use their bare field names. A
 * {@code @Form} node's mapping carries its own preamble text — the free text
 * before the first field (SOM §11.4 rule 7) — under the same literal
 * {@code content} key, so a form section stores its body exactly as every
 * other section does. A
 * scalar-valued node (content/scalar/enum leaf or scalar list item) that
 * carries a stored headline is emitted as a {@code {headline: …, content: …}}
 * mapping. The former flat
 * two-level path-map format ({@code document: {content: {"A/b": …}}}) is
 * <b>retired</b>; readers reject {@code version: 1} files with a clear error
 * (no compatibility path).
 *
 * <p>Text values are written as literal block scalars ({@code |2-}), with the
 * SOM §12.4 escaping rules: the emitter is <b>self-verifying</b> (it re-parses
 * each scalar it produces via the hand-rolled {@link Yaml} reader — the runtime
 * ships no external YAML library — and falls back to a double-quoted
 * JSON-escaped flow scalar when the parse differs). Text is written as
 * stored: runs of empty lines are kept, so a value round-trips exactly.
 * Non-text values ({@code int}/{@code
 * double}/{@code bool}, enum member names) are plain scalars when
 * {@link #isPlainYamlScalar} allows it (SOM §12.5) — an explicit rule, not a
 * re-parse with the hand-rolled reader, so every runtime makes the same
 * decision. The JSON quoting ({@link Json#encodeString}) is
 * byte-for-byte identical to JavaScript's {@code JSON.stringify} so output is
 * stable across every language port.
 *
 * <p>Both {@link #encode} and {@link #decode} walk the {@link SomMetaTree} of
 * the document root: the file carries <b>no paths</b> — the runtime
 * reconstructs them by matching keys against the metadata tree, and a key that
 * matches nothing at its position is a structured load error
 * ({@link SpecYamlFormatException}; no silent skips). Symmetrically,
 * {@link #encode} throws when the document holds values the tree cannot place
 * (nothing is silently dropped).
 *
 * <p>The optional {@code review:} pass is carried by the runtime uninterpreted, read and written back
 * ({@link #decode} returns it as a raw mapping for the editor to interpret).
 *
 * <p>Divergences shared with the hand-rolled parser (documented in the JS/TS
 * ports too): a bare {@code key:} parses as an empty mapping (which counts as
 * an empty scalar at scalar positions), and the parser never yields booleans.
 */
public final class SpecDocumentYaml {
  private SpecDocumentYaml() {}

  /**
   * The on-disk format version (independent of the model-version stamp).
   * Version 2 is the hierarchical tree format; version-1 flat files are
   * rejected on read.
   */
  public static final int FORMAT_VERSION = 2;

  // --- Shared scalar machinery (public for the review-pass writer) -----

  /**
   * The mapping key a metadata node writes (SOM §12.2): its effective section
   * id, one space, then the exact member name (class name on the document
   * root); just the name when the node carries no id.
   *
   * <p>The id is the field-level {@link SomMetaNode#sectionId} when present;
   * for a section/complex node whose field carries none, the target
   * <b>class</b>'s id ({@link SomMetaNode#classSectionId}) — the id its generated
   * schema type is keyed by. This mirrors the markdown codec's heading rule
   * exactly. Content, scalar, enum, form and list keys keep only their
   * field-level id (no class fallback), and the path
   * {@link SomMetaNode#segment} is unaffected in every case.
   */
  public static String nodeKey(SomMetaNode node) {
    String name = node.memberName;
    if (name == null || name.isEmpty()) {
      name = node.className;
    }
    String id = node.sectionId;
    if ((id == null || id.isEmpty())
        && (SomMetaKind.SECTION.equals(node.kind)
            || SomMetaKind.COMPLEX.equals(node.kind))) {
      id = node.classSectionId;
    }
    if (id == null || id.isEmpty()) {
      return name;
    }
    return id + " " + name;
  }

  /**
   * A safely-quoted mapping key. JSON strings are valid YAML flow scalars, so
   * this both quotes and escapes any path/field name unambiguously.
   */
  public static String yamlKey(String key) {
    return Json.encodeString(key);
  }

  private static final Pattern PLAIN_KEY_PATTERN =
      Pattern.compile("^[A-Za-z0-9_][A-Za-z0-9_. -]*[A-Za-z0-9_.\\-]$|^[A-Za-z0-9_]$");

  /**
   * {@code key} as a plain key when it is YAML-safe by construction (section
   * ids, member names, {@code <id> <name>} pairs), else a JSON-quoted one.
   */
  public static String plainKey(String key) {
    if (PLAIN_KEY_PATTERN.matcher(key).matches()) {
      return key;
    }
    return yamlKey(key);
  }

  private static final Pattern BLANK_RUNS = Pattern.compile("\n{3,}");

  /**
   * Collapses runs of two or more consecutive empty lines to a single empty
   * line. A helper for callers that want that normalisation; the codec itself
   * writes text as stored (SOM §12.4), so a value round-trips exactly.
   */
  public static String dedupEmptyLines(String value) {
    return BLANK_RUNS.matcher(value).replaceAll("\n\n");
  }

  /**
   * The Dart-toString-compatible string of a parsed YAML scalar (the
   * hand-rolled parser yields String or Integer only, so no bool
   * canonicalisation is needed).
   */
  private static String parsedScalarStr(Object v) {
    if (v instanceof String) {
      return (String) v;
    }
    if (v instanceof Integer) {
      return String.valueOf(v);
    }
    if (v instanceof Boolean) {
      return ((Boolean) v) ? "true" : "false";
    }
    return "";
  }

  private static int trailingNewlines(String value) {
    int n = 0;
    int i = value.length();
    while (i > 0 && value.charAt(i - 1) == '\n') {
      n++;
      i--;
    }
    return n;
  }

  /**
   * Builds a literal block scalar ({@code |2<chomp>}) with body at relative
   * indent 2, or {@code null} when chomping can't reproduce the value's
   * trailing newlines (two or more) — those fall back to JSON quoting.
   */
  private static String literalBlock(String value) {
    int trailing = trailingNewlines(value);
    String chomp;
    String core;
    if (trailing == 0) {
      chomp = "-";
      core = value;
    } else if (trailing == 1) {
      chomp = "";
      core = value.substring(0, value.length() - 1);
    } else {
      return null;
    }
    StringBuilder parts = new StringBuilder("|2").append(chomp);
    for (String line : splitLines(core)) {
      parts.append('\n');
      if (!line.isEmpty()) {
        parts.append("  ").append(line);
      }
    }
    return parts.toString();
  }

  /**
   * Whether re-parsing {@code _v: <block>} yields exactly {@code value} (the
   * emitter's correctness guard).
   */
  private static boolean roundTrips(String block, String value) {
    try {
      Object parsed = Yaml.parse("_v: " + block + "\n");
      if (parsed instanceof Map) {
        Object v = ((Map<?, ?>) parsed).get("_v");
        return value.equals(v);
      }
      return false;
    } catch (RuntimeException e) {
      return false;
    }
  }

  /**
   * The scalar representation of {@code value}: a literal block at relative
   * indent 2 when that round-trips, else a JSON-quoted scalar.
   */
  private static String scalarRepr(String value) {
    String block = literalBlock(value);
    if (block != null && roundTrips(block, value)) {
      return block;
    }
    return Json.encodeString(value);
  }

  /**
   * A plain one-line scalar for a non-text value (int/double/bool/enum member
   * name, scalar list item; SOM §12.5) when {@link #isPlainYamlScalar} allows
   * it; {@code null} otherwise. The decision is the rule itself, never a
   * re-parse with this port's own reader, so every runtime writes the same
   * bytes and every plain scalar it writes is one a strict YAML 1.2 parser
   * reads back as exactly {@code value}.
   */
  private static String plainScalar(String value) {
    return isPlainYamlScalar(value) ? value : null;
  }

  /** The indicators a plain scalar may not start with ({@code -} is handled apart). */
  private static final String PLAIN_INDICATORS = "?:,[]{}#&*!|>'\"%@`";

  private static final Pattern YAML11_WORDS =
      Pattern.compile("^(y|Y|yes|Yes|YES|n|N|no|No|NO|on|On|ON|off|Off|OFF)$");
  private static final Pattern YAML11_SEXAGESIMAL_INT_RULE =
      Pattern.compile("^[-+]?[1-9][0-9_]*(:[0-5]?[0-9])+$");
  private static final Pattern YAML11_SEXAGESIMAL_FLOAT_RULE =
      Pattern.compile("^[-+]?[0-9][0-9_]*(:[0-5]?[0-9])+\\.[0-9_]*$");
  private static final Pattern RULE_CORE_NULL = Pattern.compile("^(~|null|Null|NULL)$");
  private static final Pattern RULE_CORE_BOOL =
      Pattern.compile("^(true|True|TRUE|false|False|FALSE)$");
  private static final Pattern RULE_CORE_INT =
      Pattern.compile("^([-+]?[0-9]+|0o[0-7]+|0x[0-9a-fA-F]+)$");
  private static final Pattern RULE_CORE_FLOAT =
      Pattern.compile(
          "^([-+]?(\\.[0-9]+|[0-9]+(\\.[0-9]*)?)([eE][-+]?[0-9]+)?"
              + "|[-+]?\\.(inf|Inf|INF)|\\.(nan|NaN|NAN))$");
  private static final Pattern CANONICAL_INT = Pattern.compile("^-?(0|[1-9][0-9]{0,14})$");
  private static final Pattern CANONICAL_FLOAT = Pattern.compile("^-?(0|[1-9][0-9]*)\\.([0-9]+)$");

  /**
   * Whether {@code value} may be written as a plain one-line YAML scalar (SOM
   * §12.5): a strict YAML 1.2 parser reads {@code _v: <value>} (and
   * {@code - <value>}) back as exactly {@code value}, and a YAML 1.1 parser
   * does too. The rule, every part needed by some reader:
   *
   * <ul>
   *   <li>not empty, no line break, no control character (below U+0020, U+007F
   *       to U+009F, U+FEFF, U+2028, U+2029), no space or tab at either end;
   *   <li>not starting with an indicator — {@code ? : , [ ] { } # & * ! | > ' "
   *       % @} and the backtick — nor with {@code -} followed by a space or
   *       alone, nor with {@code ---} or {@code ...};
   *   <li>no {@code ": "}, no {@code " #"}, not ending with {@code :};
   *   <li>not a YAML 1.1-only boolean word or sexagesimal number;
   *   <li>a value the YAML 1.2 core schema reads as null, a bool or a number
   *       only in a form every runtime prints back the same: {@code true},
   *       {@code false}, a decimal integer of up to 15 digits (not {@code -0}),
   *       or a decimal fraction with up to 15 significant digits, no trailing
   *       zero (but {@code x.0}), no exponent and not below 0.000001
   *       ({@code -0.0} excluded).
   * </ul>
   *
   * <p>Mirrors the Dart reference rule {@code isPlainYamlScalar} exactly; the
   * control-character test iterates code points.
   */
  public static boolean isPlainYamlScalar(String value) {
    if (value.isEmpty()) {
      return false;
    }
    for (int i = 0; i < value.length(); ) {
      int c = value.codePointAt(i);
      if (c < 0x20
          || (c >= 0x7f && c <= 0x9f)
          || c == 0xfeff
          || c == 0x2028
          || c == 0x2029) {
        return false;
      }
      i += Character.charCount(c);
    }
    char first = value.charAt(0);
    char last = value.charAt(value.length() - 1);
    if (first == ' ' || last == ' ') {
      return false;
    }
    if (value.startsWith("---") || value.startsWith("...")) {
      return false;
    }
    if (first == '-') {
      if (value.length() == 1 || value.charAt(1) == ' ') {
        return false;
      }
    } else if (PLAIN_INDICATORS.indexOf(first) >= 0) {
      return false;
    }
    if (value.contains(": ") || value.contains(" #") || last == ':') {
      return false;
    }
    if (YAML11_WORDS.matcher(value).matches()
        || YAML11_SEXAGESIMAL_INT_RULE.matcher(value).matches()
        || YAML11_SEXAGESIMAL_FLOAT_RULE.matcher(value).matches()) {
      return false;
    }
    if (RULE_CORE_NULL.matcher(value).matches()
        || RULE_CORE_BOOL.matcher(value).matches()
        || RULE_CORE_INT.matcher(value).matches()
        || RULE_CORE_FLOAT.matcher(value).matches()) {
      return isCanonicalCoreScalar(value);
    }
    return true;
  }

  /**
   * Whether a value the YAML 1.2 core schema types (null, bool, number) is in a
   * form every runtime prints back identically (see {@link #isPlainYamlScalar}).
   */
  private static boolean isCanonicalCoreScalar(String value) {
    if (value.equals("true") || value.equals("false")) {
      return true;
    }
    if (value.equals("-0") || value.equals("-0.0")) {
      return false;
    }
    if (CANONICAL_INT.matcher(value).matches()) {
      return true;
    }
    java.util.regex.Matcher m = CANONICAL_FLOAT.matcher(value);
    if (!m.matches()) {
      return false;
    }
    String whole = m.group(1);
    String fraction = m.group(2);
    if (fraction.length() > 1 && fraction.endsWith("0")) {
      return false;
    }
    if (whole.equals("0")) {
      if (fraction.equals("0")) {
        return true;
      }
      String significant = fraction.replaceFirst("^0+", "");
      int leadingZeros = fraction.length() - significant.length();
      return leadingZeros <= 5 && significant.length() <= 15;
    }
    int digits = whole.length() + (fraction.equals("0") ? 0 : fraction.length());
    return digits <= 15;
  }

  private static String pad(int n) {
    StringBuilder b = new StringBuilder(n);
    for (int i = 0; i < n; i++) {
      b.append(' ');
    }
    return b.toString();
  }

  private static void writeRendered(
      StringBuilder b, int keyIndent, String renderedKey, String repr) {
    String prefix = pad(keyIndent);
    String[] lines = repr.split("\n", -1);
    b.append(prefix).append(renderedKey).append(": ").append(lines[0]).append('\n');
    for (int i = 1; i < lines.length; i++) {
      if (lines[i].isEmpty()) {
        b.append('\n');
      } else {
        b.append(prefix).append(lines[i]).append('\n');
      }
    }
  }

  /**
   * Writes {@code <indent><key>: <scalar>} where the scalar is a self-verified
   * block scalar (or a JSON-quoted fallback). Block body lines, which the
   * builder emits at a relative indent of 2, are re-indented past
   * {@code keyIndent}. (Kept as the shared helper the review-pass writer
   * uses in the other ports.)
   */
  public static void writeScalar(StringBuilder b, int keyIndent, String key, String value) {
    writeRendered(b, keyIndent, yamlKey(key), scalarRepr(value));
  }

  /**
   * Writes the file header comment + {@code version:} line, and the optional
   * {@code modelVersion:} stamp when {@code modelVersion} is non-empty.
   */
  public static void writeHeader(StringBuilder b, String modelVersion) {
    b.append("# TomSpecs document (*.tomspecs.yaml). Hierarchical format v2.\n");
    b.append("version: ").append(FORMAT_VERSION).append('\n');
    if (modelVersion != null && !modelVersion.isEmpty()) {
      b.append("modelVersion: ").append(Json.encodeString(modelVersion)).append('\n');
    }
  }

  private static List<String> splitLines(String value) {
    List<String> out = new ArrayList<>();
    int start = 0;
    for (int i = 0; i < value.length(); i++) {
      if (value.charAt(i) == '\n') {
        out.add(value.substring(start, i));
        start = i + 1;
      }
    }
    out.add(value.substring(start));
    return out;
  }

  // --- Encode ---------------------------------------------------------------

  private static boolean isNumericOrBool(String typeName) {
    return "int".equals(typeName)
        || "double".equals(typeName)
        || "num".equals(typeName)
        || "bool".equals(typeName);
  }

  /**
   * Serializes {@code document} to a header + {@code version:} (+
   * {@code modelVersion:}) + hierarchical {@code document:} pass, walking
   * {@code tree} (the metadata tree of the document's root).
   *
   * <p>Sibling order is the tree's child order ({@code @SerializationOrder}),
   * list items follow their stored sequence; emission is sparse (only
   * populated subtrees appear). Throws {@link SpecYamlFormatException} when the
   * document holds values {@code tree} cannot place — nothing is silently
   * dropped. A document with no values still writes its root key, as
   * {@code document:} + {@code   <root key>: {}} (never {@code document: {}})
   * — the root key is the file's only record of which document root it is
   * (SOM §12.3 rule 4).
   */
  public static String encode(SpecDocument document, SomMetaTree tree, String modelVersion) {
    return encode(document, tree, modelVersion, null);
  }

  /**
   * As {@link #encode(SpecDocument, SomMetaTree, String)}, then writes
   * {@code review} back as the {@code review:} pass when non-null — typically
   * the raw map {@link #decode} returned, so that a load followed by a save
   * keeps a reviewed document's review state. The runtime does not interpret
   * it ({@link #writeReviewPass}); without it the file carries no
   * {@code review:} pass.
   */
  public static String encode(
      SpecDocument document, SomMetaTree tree, String modelVersion, Map<?, ?> review) {
    return encode(document, tree, modelVersion, review, null);
  }

  /**
   * As {@link #encode(SpecDocument, SomMetaTree, String, Map)}; an embedded
   * member (SOM §12.3 rule 8) is written as the YAML list or mapping itself,
   * canonically ({@link SpecEmbedded#embeddedYamlLines}, keys in the order of
   * the schema {@code schemas} finds — {@code null}: the bundled copies).
   * Stored text that does not parse as YAML cannot be written as structure and
   * throws {@link SpecYamlFormatException}.
   */
  public static String encode(
      SpecDocument document,
      SomMetaTree tree,
      String modelVersion,
      Map<?, ?> review,
      SpecSchemaResolver schemas) {
    StringBuilder b = new StringBuilder();
    writeHeader(b, modelVersion);
    new YamlEncoder(document, schemas).writeDocumentPass(b, tree);
    if (review != null) {
      writeReviewPass(b, review);
    }
    return b.toString();
  }

  /**
   * Writes {@code review} as the {@code review:} pass, passed through without
   * interpretation: entries sorted by path (JSON-quoted keys), each entry's
   * fields sorted by name. Sorting, rather than keeping the map's order, is
   * what makes the output the same in every port, and it keeps decode
   * followed by encode byte-identical. Null, booleans and numbers are written
   * plain in their canonical YAML 1.2 spelling ({@link #reviewScalar},
   * SOM §12.5) and identifier-like strings that are no YAML word plain too;
   * any other string as a self-verified block scalar ({@link #writeScalar}); a
   * nested map one level deeper; a list as a JSON flow sequence. An empty map
   * writes {@code review: {}}.
   */
  public static void writeReviewPass(StringBuilder b, Map<?, ?> review) {
    if (review.isEmpty()) {
      b.append("review: {}\n");
      return;
    }
    b.append("review:\n");
    Map<String, Object> byKey = stringKeyed(review);
    List<String> keys = new ArrayList<>(byKey.keySet());
    Collections.sort(keys);
    for (String key : keys) {
      writeReviewValue(b, 2, yamlKey(key), byKey.get(key));
    }
  }

  private static Map<String, Object> stringKeyed(Map<?, ?> map) {
    Map<String, Object> out = new LinkedHashMap<>();
    for (Map.Entry<?, ?> e : map.entrySet()) {
      out.put(String.valueOf(e.getKey()), e.getValue());
    }
    return out;
  }

  private static void writeReviewValue(
      StringBuilder b, int indent, String renderedKey, Object value) {
    String prefix = pad(indent);
    if (value instanceof Map) {
      Map<String, Object> fields = stringKeyed((Map<?, ?>) value);
      if (fields.isEmpty()) {
        b.append(prefix).append(renderedKey).append(": {}\n");
        return;
      }
      b.append(prefix).append(renderedKey).append(":\n");
      List<String> names = new ArrayList<>(fields.keySet());
      Collections.sort(names);
      for (String field : names) {
        writeReviewValue(b, indent + 2, plainKey(field), fields.get(field));
      }
    } else if (value == null) {
      b.append(prefix).append(renderedKey).append(": null\n");
    } else if (value instanceof Boolean || value instanceof Number) {
      b.append(prefix).append(renderedKey).append(": ").append(reviewScalar(value)).append('\n');
    } else if (value instanceof List) {
      b.append(prefix).append(renderedKey).append(": ").append(Json.write(value)).append('\n');
    } else {
      String text = String.valueOf(value);
      if (REVIEW_TOKEN_PATTERN.matcher(text).matches()
          && !YAML_WORDS.contains(text.toLowerCase(java.util.Locale.ROOT))) {
        b.append(prefix).append(renderedKey).append(": ").append(text).append('\n');
      } else {
        writeRendered(b, indent, renderedKey, scalarRepr(text));
      }
    }
  }

  /**
   * A decoded boolean or number as the review-pass writer prints it (SOM §12.5,
   * review scalars): the form that reads back as the same value. Booleans are
   * {@code true}/{@code false}; an integer ({@link Integer}, {@link Long},
   * {@link Short}, {@link Byte}, {@link java.math.BigInteger}) is written in
   * decimal; any other number is a float, written by {@link #formatFloat}.
   */
  public static String reviewScalar(Object value) {
    if (value instanceof Boolean) {
      return ((Boolean) value) ? "true" : "false";
    }
    if (value instanceof Integer
        || value instanceof Long
        || value instanceof Short
        || value instanceof Byte
        || value instanceof java.math.BigInteger) {
      return value.toString();
    }
    if (value instanceof Number) {
      return formatFloat(((Number) value).doubleValue());
    }
    return String.valueOf(value);
  }

  /**
   * A float in the canonical review-pass spelling (SOM §12.5): {@code .nan},
   * {@code .inf}, {@code -.inf}; otherwise the shortest digit string that
   * parses back to the same double, laid out like JavaScript's
   * {@code Number.prototype.toString} — fixed notation when {@code x == 0} or
   * {@code 1e-6 <= |x| < 1e21}, else exponent notation with an explicit sign
   * and no padding ({@code 1e+300}, {@code 1.5e-300}) — and in fixed notation
   * {@code .0} appended when there is no fraction ({@code 3.0}, {@code -0.0}).
   * The digits come from an exact {@link java.math.BigDecimal} search, not
   * {@link Double#toString}, whose digits are not always the shortest before
   * JDK 19 and whose layout differs ({@code 1.0E300}).
   */
  public static String formatFloat(double x) {
    if (Double.isNaN(x)) {
      return ".nan";
    }
    if (Double.isInfinite(x)) {
      return x > 0 ? ".inf" : "-.inf";
    }
    boolean negative = x < 0 || (x == 0 && 1 / x < 0);
    String sign = negative ? "-" : "";
    if (x == 0) {
      return sign + "0.0";
    }
    java.math.BigDecimal exact = new java.math.BigDecimal(Math.abs(x));
    java.math.BigDecimal shortest = exact;
    for (int p = 1; p <= 17; p++) {
      java.math.BigDecimal r =
          exact.round(new java.math.MathContext(p, java.math.RoundingMode.HALF_EVEN));
      if (r.doubleValue() == Math.abs(x)) {
        shortest = r;
        break;
      }
    }
    shortest = shortest.stripTrailingZeros();
    String digits = shortest.unscaledValue().toString();
    int k = digits.length();
    int n = k - shortest.scale(); // value = 0.<digits> × 10^n
    StringBuilder out = new StringBuilder(sign);
    if (k <= n && n <= 21) {
      out.append(digits);
      for (int i = k; i < n; i++) {
        out.append('0');
      }
      out.append(".0");
    } else if (0 < n && n <= 21) {
      out.append(digits, 0, n).append('.').append(digits, n, k);
    } else if (-6 < n && n <= 0) {
      out.append("0.");
      for (int i = n; i < 0; i++) {
        out.append('0');
      }
      out.append(digits);
    } else {
      int e = n - 1;
      out.append(digits.charAt(0));
      if (k > 1) {
        out.append('.').append(digits, 1, k);
      }
      out.append('e').append(e < 0 ? '-' : '+').append(Math.abs(e));
    }
    return out.toString();
  }

  private static final Pattern REVIEW_TOKEN_PATTERN = Pattern.compile("^[A-Za-z_][A-Za-z0-9_]*$");

  /** Words a YAML parser (1.1 or 1.2) reads as something other than a string. */
  private static final Set<String> YAML_WORDS =
      new HashSet<>(
          java.util.Arrays.asList("true", "false", "null", "yes", "no", "on", "off", "y", "n"));

  /**
   * {@code review} with every path {@code renamed} (old item path → new, as
   * {@link SpecDocument#moveListItem} returns it) re-keyed — the entry for an
   * item and every entry under it. Entries under no renamed path are kept as
   * they are. A new map; {@code review} is not changed.
   */
  public static Map<String, Object> rekeyReview(
      Map<?, ?> review, Map<String, String> renamed) {
    Map<String, Object> out = new LinkedHashMap<>();
    for (Map.Entry<?, ?> e : review.entrySet()) {
      out.put(SpecDocument.remapPath(String.valueOf(e.getKey()), renamed), e.getValue());
    }
    return out;
  }

  /**
   * The review paths in {@code review} that no longer resolve against
   * {@code document}: paths the model cannot resolve, and paths running
   * through a list item the document does not hold (an item that was
   * removed). Sorted. Reports only — it never edits {@code review} — so a
   * consumer that removed a list item can tell its user which review entries
   * it left behind.
   */
  public static List<String> staleReviewPaths(
      SpecModel model, SpecDocument document, Map<?, ?> review) {
    SpecReflection refl = new SpecReflection(model);
    List<String> out = new ArrayList<>();
    for (Object k : review.keySet()) {
      String key = String.valueOf(k);
      if (isStaleReviewPath(refl, document, key)) {
        out.add(key);
      }
    }
    Collections.sort(out);
    return out;
  }

  private static boolean isStaleReviewPath(
      SpecReflection refl, SpecDocument document, String path) {
    String[] segments = path.split("/", -1);
    for (int i = 1; i <= segments.length; i++) {
      String prefix = String.join("/", java.util.Arrays.asList(segments).subList(0, i));
      SpecResolution res = refl.resolve(prefix);
      if (res == null) {
        return true;
      }
      if (res.kind == SpecNodeKind.LIST_ITEM_COMPLEX || res.kind == SpecNodeKind.LIST_ITEM_SCALAR) {
        int dash = prefix.lastIndexOf('-');
        String listPath = prefix.substring(0, dash);
        if (!document.listItems(listPath).contains(prefix)) {
          return true;
        }
      }
    }
    return false;
  }

  /**
   * One encode run: walks the metadata tree, consuming values from snapshots of
   * the document's stores so anything left unconsumed at the end is a
   * structured error (nothing is silently dropped).
   */
  private static final class YamlEncoder {
    private final SpecDocument doc;
    private final Map<String, String> content = new LinkedHashMap<>();
    private final Map<String, Map<String, String>> forms = new LinkedHashMap<>();
    private final Set<String> lists = new HashSet<>();
    private final Map<String, String> headlines = new LinkedHashMap<>();
    private final Map<String, String> codeSpecs = new LinkedHashMap<>();
    private final Map<String, String> units = new LinkedHashMap<>();
    private final Map<String, List<String>> changes = new LinkedHashMap<>();
    private final SpecSchemaResolver schemasGiven;
    private SpecSchemaResolver schemasMade;

    YamlEncoder(SpecDocument doc, SpecSchemaResolver schemas) {
      this.doc = doc;
      this.schemasGiven = schemas;
      for (String p : doc.contentPaths()) {
        content.put(p, doc.content(p));
      }
      for (String p : doc.headlinePaths()) {
        String h = doc.headline(p);
        headlines.put(p, h != null ? h : "");
      }
      for (String p : doc.codeSpecPaths()) {
        String cs = doc.codeSpec(p);
        codeSpecs.put(p, cs != null ? cs : "");
      }
      for (String p : doc.unitsPaths()) {
        String u = doc.units(p);
        units.put(p, u != null ? u : "");
      }
      for (String p : doc.changesPaths()) {
        List<String> ch = doc.changes(p);
        changes.put(p, ch != null ? ch : List.of());
      }
      for (String p : doc.formPaths()) {
        Map<String, String> fields = new LinkedHashMap<>();
        for (String f : doc.formFieldNames(p)) {
          fields.put(f, doc.formField(p, f));
        }
        forms.put(p, fields);
      }
      for (String p : doc.listPaths()) {
        lists.add(p);
      }
    }

    /** The heading change ids at {@code path}, consumed; {@code null} when none. */
    private List<String> takeChanges(String path) {
      return changes.remove(path);
    }

    void writeDocumentPass(StringBuilder b, SomMetaTree tree) {
      SomMetaNode root = tree.root;
      String body = mappingBody(root, root.segment(), 4);
      assertNothingLeft();
      if (body.isEmpty()) {
        // The root key is the only record of which document root the file is,
        // so an empty document keeps it, with an empty body (SOM §12.3 rule 4).
        b.append("document:\n");
        b.append("  ").append(plainKey(nodeKey(root))).append(": {}\n");
        return;
      }
      b.append("document:\n");
      b.append("  ").append(plainKey(nodeKey(root))).append(":\n");
      b.append(body);
    }

    /**
     * The mapping body of {@code node} at {@code path} (root, a collapsed
     * section/complex field, or a list item's element), one line per populated
     * entry at {@code indent}. Empty when nothing under the node is populated.
     */
    private String mappingBody(SomMetaNode node, String path, int indent) {
      StringBuilder b = new StringBuilder();

      // The node's own stored headline — the literal `headline` key (YRD3).
      if (headlines.containsKey(path)) {
        String ownHeadline = headlines.remove(path);
        for (SomMetaNode c : node.children) {
          if (nodeKey(c).equals("headline")) {
            throw new SpecYamlFormatException(
                "cannot emit the stored headline at `" + path + "`: a child of "
                    + node.debugName() + " also serializes as key `headline`");
          }
        }
        writeText(b, indent, "headline", ownHeadline);
      }

      // The node's own codeSpec mapping — the literal `codeSpec` key
      // (codespecs_mapping.md §9.2).
      if (codeSpecs.containsKey(path)) {
        String ownCodeSpec = codeSpecs.remove(path);
        for (SomMetaNode c : node.children) {
          if (nodeKey(c).equals("codeSpec")) {
            throw new SpecYamlFormatException(
                "cannot emit the stored codeSpec at `" + path + "`: a child of "
                    + node.debugName() + " also serializes as key `codeSpec`");
          }
        }
        writeText(b, indent, "codeSpec", ownCodeSpec);
      }

      // The node's own generation units — the literal `units` key, right after
      // `codeSpec` (SOM §12.3 rule 6).
      if (units.containsKey(path)) {
        String ownUnits = units.remove(path);
        for (SomMetaNode c : node.children) {
          if (nodeKey(c).equals("units")) {
            throw new SpecYamlFormatException(
                "cannot emit the stored units at `" + path + "`: a child of "
                    + node.debugName() + " also serializes as key `units`");
          }
        }
        writeText(b, indent, "units", ownUnits);
      }

      // The node's own heading change ids — the literal `changes` key, a YAML
      // list right after `units` (SOM §12.3 rule 6).
      List<String> ownChanges = takeChanges(path);
      if (ownChanges != null) {
        for (SomMetaNode c : node.children) {
          if (nodeKey(c).equals("changes")) {
            throw new SpecYamlFormatException(
                "cannot emit the stored changes at `" + path + "`: a child of "
                    + node.debugName() + " also serializes as key `changes`");
          }
        }
        writeChanges(b, indent, ownChanges);
      }

      // The node's own body text — the literal `content` key (SOM §12.2).
      if (content.containsKey(path)) {
        String own = content.remove(path);
        for (SomMetaNode c : node.children) {
          if (nodeKey(c).equals("content")) {
            throw new SpecYamlFormatException(
                "cannot emit body text at `" + path + "`: a child of "
                    + node.debugName() + " also serializes as key `content`");
          }
        }
        writeText(b, indent, "content", own);
      }

      for (SomMetaNode child : node.children) {
        String childPath = SpecPaths.join(path, child.segment());
        String key = nodeKey(child);
        switch (child.kind) {
          case SomMetaKind.CONTENT: {
            boolean hasV = content.containsKey(childPath);
            String v = hasV ? content.remove(childPath) : null;
            boolean hasH = headlines.containsKey(childPath);
            String h = hasH ? headlines.remove(childPath) : null;
            boolean hasCs = codeSpecs.containsKey(childPath);
            String cs = hasCs ? codeSpecs.remove(childPath) : null;
            boolean hasU = units.containsKey(childPath);
            String u = hasU ? units.remove(childPath) : null;
            List<String> ch = takeChanges(childPath);
            SpecEmbeddedContent embedded = SpecEmbeddedContent.ofMeta(child.contentType);
            if (embedded != null) {
              writeEmbeddedNode(b, indent, key, h, cs, u, ch, v, embedded, childPath);
            } else if (hasH || hasCs || hasU || ch != null) {
              writeScalarWithMeta(b, indent, key, h, cs, u, ch, v, true);
            } else if (hasV) {
              writeText(b, indent, key, v);
            }
            break;
          }
          case SomMetaKind.SCALAR:
          case SomMetaKind.ENUM_VALUE: {
            boolean hasV = content.containsKey(childPath);
            String v = hasV ? content.remove(childPath) : null;
            boolean hasH = headlines.containsKey(childPath);
            String h = hasH ? headlines.remove(childPath) : null;
            boolean hasCs = codeSpecs.containsKey(childPath);
            String cs = hasCs ? codeSpecs.remove(childPath) : null;
            boolean hasU = units.containsKey(childPath);
            String u = hasU ? units.remove(childPath) : null;
            List<String> ch = takeChanges(childPath);
            if (hasH || hasCs || hasU || ch != null) {
              writeScalarWithMeta(b, indent, key, h, cs, u, ch, v, false);
            } else if (hasV) {
              writeValue(b, indent, key, v);
            }
            break;
          }
          case SomMetaKind.FORM:
            writeForm(b, indent, key, child, childPath);
            break;
          case SomMetaKind.SECTION:
          case SomMetaKind.COMPLEX:
            String sub = mappingBody(child, childPath, indent + 2);
            if (!sub.isEmpty()) {
              b.append(pad(indent)).append(plainKey(key)).append(":\n");
              b.append(sub);
            }
            break;
          case SomMetaKind.LIST:
            writeList(b, indent, key, child, childPath);
            break;
          default:
            break;
        }
      }
      return b.toString();
    }

    private SpecSchemaResolver schemas() {
      if (schemasMade == null) {
        schemasMade = schemasGiven != null ? schemasGiven : new SpecSchemaResolver();
      }
      return schemasMade;
    }

    /**
     * Emits an embedded member (SOM §12.3 rule 8): its value as YAML structure
     * under {@code key}, or — with a stored headline, codeSpec and/or units —
     * under the literal {@code content} key of the extended mapping.
     */
    private void writeEmbeddedNode(
        StringBuilder b,
        int indent,
        String key,
        String headline,
        String codeSpec,
        String units,
        List<String> changes,
        String value,
        SpecEmbeddedContent content,
        String path) {
      if (headline == null && codeSpec == null && units == null && changes == null) {
        if (value != null) {
          writeEmbedded(b, indent, key, value, content, path);
        }
        return;
      }
      b.append(pad(indent)).append(plainKey(key)).append(":\n");
      if (headline != null) {
        writeText(b, indent + 2, "headline", headline);
      }
      if (codeSpec != null) {
        writeText(b, indent + 2, "codeSpec", codeSpec);
      }
      if (units != null) {
        writeText(b, indent + 2, "units", units);
      }
      if (changes != null) {
        writeChanges(b, indent + 2, changes);
      }
      if (value != null) {
        writeEmbedded(b, indent + 2, "content", value, content, path);
      }
    }

    private void writeEmbedded(
        StringBuilder b,
        int indent,
        String key,
        String text,
        SpecEmbeddedContent content,
        String path) {
      SpecEmbeddedParse parsed =
          SpecEmbedded.isEmbeddedRenditionText(text) ? null : SpecEmbeddedParse.parse(text);
      if (parsed == null || !parsed.ok()) {
        throw new SpecYamlFormatException(
            "the embedded value at `"
                + path
                + "` does not parse as YAML"
                + (parsed == null
                    ? " (it is a section body, not one fenced yaml block)"
                    : ": " + parsed.errors.get(0).message)
                + "; it cannot be written as YAML structure");
      }
      Object value = parsed.value;
      List<String> lines =
          SpecEmbedded.embeddedYamlLines(value, SpecEmbedded.embeddedSchemaView(content, schemas()));
      String padding = pad(indent);
      String rendered = plainKey(key);
      boolean nonEmpty =
          (value instanceof List && !((List<?>) value).isEmpty())
              || (value instanceof Map && !((Map<?, ?>) value).isEmpty());
      if (nonEmpty) {
        b.append(padding).append(rendered).append(":\n");
        for (String line : lines) {
          b.append(line.isEmpty() ? "" : padding + "  " + line).append('\n');
        }
      } else {
        b.append(padding).append(rendered).append(": ").append(lines.get(0)).append('\n');
        for (int i = 1; i < lines.size(); i++) {
          String line = lines.get(i);
          b.append(line.isEmpty() ? "" : padding + "  " + line).append('\n');
        }
      }
    }

    /**
     * Emits a scalar-valued node (content/scalar/enum leaf or scalar list item)
     * that carries a stored headline, a codeSpec mapping and/or units as a
     * {@code {headline?: …, codeSpec?: …, units?: …, content?: …}} mapping
     * (YRD3 + codespecs_mapping.md §9.2 + SOM §12.3 rule 6). At least one of
     * {@code headline}/{@code codeSpec}/{@code units} is non-null at every call
     * site; {@code null} means "absent".
     * {@code value == null} means "no content".
     */
    private void writeScalarWithMeta(StringBuilder b, int indent, String key,
        String headline, String codeSpec, String units, List<String> changes, String value,
        boolean text) {
      b.append(pad(indent)).append(plainKey(key)).append(":\n");
      if (headline != null) {
        writeText(b, indent + 2, "headline", headline);
      }
      if (codeSpec != null) {
        writeText(b, indent + 2, "codeSpec", codeSpec);
      }
      if (units != null) {
        writeText(b, indent + 2, "units", units);
      }
      if (changes != null) {
        writeChanges(b, indent + 2, changes);
      }
      if (value != null) {
        if (text) {
          writeText(b, indent + 2, "content", value);
        } else {
          writeValue(b, indent + 2, "content", value);
        }
      }
    }

    private void writeForm(
        StringBuilder b, int indent, String key, SomMetaNode node, String path) {
      Map<String, String> fields = forms.remove(path);
      boolean hasHeadline = headlines.containsKey(path);
      String headline = hasHeadline ? headlines.remove(path) : null;
      boolean hasCodeSpec = codeSpecs.containsKey(path);
      String codeSpec = hasCodeSpec ? codeSpecs.remove(path) : null;
      boolean hasUnits = units.containsKey(path);
      String formUnits = hasUnits ? units.remove(path) : null;
      List<String> formChanges = takeChanges(path);
      // The form's preamble — the free text before its first field (SOM §11.4
      // rule 7, the DocSpecs `${text[]}` region) — rides in the same mapping
      // under the literal `content` key, exactly as a section's body does.
      boolean hasContent = content.containsKey(path);
      String ownContent = hasContent ? content.remove(path) : null;
      if ((fields == null || fields.isEmpty())
          && !hasHeadline
          && !hasCodeSpec
          && !hasUnits
          && formChanges == null
          && !hasContent) {
        return;
      }
      if (fields == null) {
        fields = new LinkedHashMap<>();
      }
      SomFormMeta meta = node.form != null ? node.form : new SomFormMeta(null);
      for (String name : fields.keySet()) {
        SomFormFieldMeta field = meta.fieldNamed(name);
        if (field == null) {
          throw new SpecYamlFormatException(
              "form `" + path + "` holds a field `" + name + "` unknown to the model");
        }
      }
      if (hasHeadline && meta.fieldNamed("headline") != null) {
        throw new SpecYamlFormatException(
            "cannot emit the stored headline at `" + path + "`: the form declares a "
                + "field literally named `headline`");
      }
      if (hasCodeSpec && meta.fieldNamed("codeSpec") != null) {
        throw new SpecYamlFormatException(
            "cannot emit the stored codeSpec at `" + path + "`: the form declares a "
                + "field literally named `codeSpec`");
      }
      if (hasUnits && meta.fieldNamed("units") != null) {
        throw new SpecYamlFormatException(
            "cannot emit the stored units at `" + path + "`: the form declares a "
                + "field literally named `units`");
      }
      if (formChanges != null && meta.fieldNamed("changes") != null) {
        throw new SpecYamlFormatException(
            "cannot emit the stored changes at `" + path + "`: the form declares a "
                + "field literally named `changes`");
      }
      if (hasContent && meta.fieldNamed("content") != null) {
        throw new SpecYamlFormatException(
            "cannot emit the preamble content at `" + path + "`: the form declares a "
                + "field literally named `content`");
      }
      b.append(pad(indent)).append(plainKey(key)).append(":\n");
      if (hasHeadline) {
        writeText(b, indent + 2, "headline", headline);
      }
      if (hasCodeSpec) {
        writeText(b, indent + 2, "codeSpec", codeSpec);
      }
      if (hasUnits) {
        writeText(b, indent + 2, "units", formUnits);
      }
      if (formChanges != null) {
        writeChanges(b, indent + 2, formChanges);
      }
      if (hasContent) {
        writeText(b, indent + 2, "content", ownContent);
      }
      for (SomFormFieldMeta f : meta.fields) {
        if (!fields.containsKey(f.name)) {
          continue;
        }
        String v = fields.get(f.name);
        if (isNumericOrBool(f.typeName)) {
          writeValue(b, indent + 2, f.name, v);
        } else {
          writeText(b, indent + 2, f.name, v);
        }
      }
    }

    private void writeList(
        StringBuilder b, int indent, String key, SomMetaNode node, String path) {
      lists.remove(path);
      boolean hasHeadline = headlines.containsKey(path);
      String headline = hasHeadline ? headlines.remove(path) : null;
      boolean hasCodeSpec = codeSpecs.containsKey(path);
      String codeSpec = hasCodeSpec ? codeSpecs.remove(path) : null;
      boolean hasUnits = units.containsKey(path);
      String listUnits = hasUnits ? units.remove(path) : null;
      List<String> listChanges = takeChanges(path);
      List<String> items = doc.listItems(path);
      if (items.isEmpty() && !hasHeadline && !hasCodeSpec && !hasUnits && listChanges == null) {
        return;
      }
      b.append(pad(indent)).append(plainKey(key)).append(":\n");
      if (hasHeadline) {
        writeText(b, indent + 2, "headline", headline);
      }
      if (hasCodeSpec) {
        writeText(b, indent + 2, "codeSpec", codeSpec);
      }
      if (hasUnits) {
        writeText(b, indent + 2, "units", listUnits);
      }
      if (listChanges != null) {
        writeChanges(b, indent + 2, listChanges);
      }
      Set<String> used = new HashSet<>();
      used.add("headline");
      used.add("codeSpec");
      used.add("units");
      used.add("changes");
      int pos = 0;
      for (String itemPath : items) {
        pos++;
        String storedId = doc.itemSectionId(itemPath);
        boolean hasStored = storedId != null;
        String itemKey = hasStored ? storedId : node.memberName + "-" + pos;
        if (hasStored) {
          if (used.contains(itemKey)) {
            throw new SpecYamlFormatException(
                "duplicate list item key `" + itemKey + "` at `" + path + "`");
          }
          used.add(itemKey);
        } else {
          int bump = pos;
          while (used.contains(itemKey)) {
            bump++;
            itemKey = node.memberName + "-" + bump;
          }
          used.add(itemKey);
        }
        SomMetaNode element = node.elementNode;
        if (element == null) {
          // Scalar list: the item is a direct value — unless it carries a
          // stored headline, codeSpec and/or units, in which case it becomes a
          // `{headline?: …, codeSpec?: …, units?: …, content: …}` mapping
          // (YRD3 + codespecs_mapping.md §9.2 + SOM §12.3 rule 6).
          boolean hasV = content.containsKey(itemPath);
          String v = hasV ? content.remove(itemPath) : null;
          boolean hasIh = headlines.containsKey(itemPath);
          String ih = hasIh ? headlines.remove(itemPath) : null;
          boolean hasIcs = codeSpecs.containsKey(itemPath);
          String ics = hasIcs ? codeSpecs.remove(itemPath) : null;
          boolean hasIu = units.containsKey(itemPath);
          String iu = hasIu ? units.remove(itemPath) : null;
          List<String> ich = takeChanges(itemPath);
          if (hasIh || hasIcs || hasIu || ich != null) {
            writeScalarWithMeta(b, indent + 2, itemKey, ih, ics, iu, ich, v, false);
          } else {
            writeValue(b, indent + 2, itemKey, hasV ? v : "");
          }
        } else {
          String sub = mappingBody(element, itemPath, indent + 4);
          if (sub.isEmpty()) {
            b.append(pad(indent + 2)).append(plainKey(itemKey)).append(": {}\n");
          } else {
            b.append(pad(indent + 2)).append(plainKey(itemKey)).append(":\n");
            b.append(sub);
          }
        }
      }
    }

    /**
     * The heading change ids as the literal {@code changes} key: a block YAML
     * list, one item per line, each a plain scalar when it self-verifies, else
     * JSON-quoted (SOM §12.3 rule 6).
     */
    private void writeChanges(StringBuilder b, int indent, List<String> items) {
      b.append(pad(indent)).append("changes:\n");
      for (String item : items) {
        String plain = plainScalar(item);
        b.append(pad(indent + 2))
            .append("- ")
            .append(plain != null ? plain : Json.encodeString(item))
            .append('\n');
      }
    }

    /**
     * Writes a text value as stored: a self-verified block scalar (or the
     * JSON-quoted fallback).
     */
    private void writeText(StringBuilder b, int indent, String key, String value) {
      writeRendered(b, indent, plainKey(key), scalarRepr(value));
    }

    /** Writes a non-text value (SOM §12.5): plain when {@link #isPlainYamlScalar} allows it, else the text path. */
    private void writeValue(StringBuilder b, int indent, String key, String value) {
      String plain = plainScalar(value);
      if (plain != null) {
        b.append(pad(indent)).append(plainKey(key)).append(": ").append(plain).append('\n');
      } else {
        writeText(b, indent, key, value);
      }
    }

    private void assertNothingLeft() {
      List<String> leftovers = new ArrayList<>();
      for (String p : content.keySet()) {
        leftovers.add("content at `" + p + "`");
      }
      for (String p : forms.keySet()) {
        leftovers.add("form values at `" + p + "`");
      }
      for (String p : lists) {
        leftovers.add("list items at `" + p + "`");
      }
      for (String p : headlines.keySet()) {
        leftovers.add("headline at `" + p + "`");
      }
      for (String p : codeSpecs.keySet()) {
        leftovers.add("codeSpec at `" + p + "`");
      }
      for (String p : units.keySet()) {
        leftovers.add("units at `" + p + "`");
      }
      for (String p : changes.keySet()) {
        leftovers.add("changes at `" + p + "`");
      }
      if (leftovers.isEmpty()) {
        return;
      }
      Collections.sort(leftovers);
      throw new SpecYamlFormatException(
          "document holds values the metadata tree cannot place: "
              + String.join("; ", leftovers));
    }
  }

  // --- Decode ---------------------------------------------------------------

  /**
   * Parses a {@code *.tomspecs.yaml} file into its passes, matching every
   * {@code document:} key against {@code tree}.
   *
   * <p>Throws a {@link SpecYamlFormatException} for a missing/unsupported
   * {@code version:} (version 1 is rejected explicitly — the flat format has
   * no compatibility path), for any key the metadata tree cannot place, and
   * for malformed value shapes. A missing/empty {@code document:} pass decodes
   * as an empty document.
   */
  public static SpecYamlContents decode(String yamlText, SomMetaTree tree) {
    return decode(yamlText, tree, null);
  }

  /**
   * As {@link #decode(String, SomMetaTree)}; an embedded member's node (SOM
   * §12.3 rule 8) is read as its value and stored as its canonical YAML text,
   * keys in the order of the schema {@code schemas} finds ({@code null}: the
   * bundled copies).
   */
  @SuppressWarnings("unchecked")
  public static SpecYamlContents decode(
      String yamlText, SomMetaTree tree, SpecSchemaResolver schemas) {
    Object root = yamlText.trim().isEmpty() ? null : Yaml.parse(yamlText);
    if (!(root instanceof Map)) {
      throw new SpecYamlFormatException(
          "not a *.tomspecs.yaml mapping (expected version/document keys)");
    }
    Map<String, Object> rootMap = (Map<String, Object>) root;
    boolean hasVersion = rootMap.containsKey("version");
    Object version = rootMap.get("version");
    if (!hasVersion || !parsedScalarStr(version).equals(String.valueOf(FORMAT_VERSION))) {
      if (!hasVersion) {
        throw new SpecYamlFormatException(
            "missing `version:` (expected version: " + FORMAT_VERSION + ")");
      }
      if (parsedScalarStr(version).equals("1")) {
        throw new SpecYamlFormatException(
            "format version 1 (flat path-map) is no longer supported; "
                + "re-save the document in the hierarchical v2 format");
      }
      throw new SpecYamlFormatException(
          "unsupported format version `" + versionRepr(version) + "` (expected "
              + FORMAT_VERSION + ")");
    }

    String stamp = null;
    if (rootMap.containsKey("modelVersion")) {
      String parsed = parsedScalarStr(rootMap.get("modelVersion"));
      stamp = parsed.isEmpty() ? null : parsed;
    }

    // The review pass is uninterpreted but typed: its plain scalars keep their
    // YAML 1.2 core-schema types (SOM §12.5 — null, Boolean, Integer/Long,
    // Double), so it is read from a typed parse; the document pass stays
    // untyped.
    Object rawReview = rootMap.get("review");
    if (rawReview instanceof Map && !((Map<?, ?>) rawReview).isEmpty()) {
      rawReview = ((Map<String, Object>) Yaml.parse(yamlText, true)).get("review");
    }
    // An absent key stays null so encode writes no pass; a present one —
    // `review: {}`, or a bare `review:` — is a pass, and is written back.
    Map<String, Object> review =
        rawReview instanceof Map
            ? (Map<String, Object>) rawReview
            : rootMap.containsKey("review") ? new LinkedHashMap<>() : null;

    SpecDocument document = new SpecDocument();
    document.setModelVersion(stamp);
    boolean hasDoc = rootMap.containsKey("document");
    Object docPass = rootMap.get("document");
    if (hasDoc && docPass != null && !(docPass instanceof Map)) {
      throw new SpecYamlFormatException("`document:` must be a mapping");
    }
    if (docPass instanceof Map && !((Map<?, ?>) docPass).isEmpty()) {
      Map<String, Object> docMap = (Map<String, Object>) docPass;
      String rootKey = nodeKey(tree.root);
      List<String> keys = new ArrayList<>(docMap.keySet());
      if (keys.size() != 1 || !keys.get(0).equals(rootKey)) {
        List<String> found = new ArrayList<>(keys.size());
        for (String k : keys) {
          found.add("`" + k + "`");
        }
        throw new SpecYamlFormatException(
            "expected the single document root key `" + rootKey + "`, found: "
                + String.join(", ", found));
      }
      Object body = docMap.get(keys.get(0));
      if (body != null) {
        if (!(body instanceof Map)) {
          throw new SpecYamlFormatException(
              "root `" + rootKey + "` must hold a mapping, not a scalar");
        }
        // An embedded member's node is any YAML (flow collections, anchors,
        // quoted and folded scalars), which the codec's own reader does not
        // cover: a document whose tree has one is also read by the full
        // reader, walked beside the first.
        YamlDecoder d = new YamlDecoder(document, schemas);
        SpecEmbeddedYamlReader.Node full = null;
        if (hasEmbedded(tree.root, new java.util.HashSet<>())) {
          try {
            SpecEmbeddedYamlReader.Node whole = SpecEmbeddedYamlReader.read(yamlText);
            full = YamlDecoder.fullChild(YamlDecoder.fullChild(whole, "document"), keys.get(0));
          } catch (RuntimeException e) {
            d.fullError = e.getMessage() == null ? e.toString() : e.getMessage();
          }
        }
        d.loadMapping(tree.root, tree.root.segment(), (Map<String, Object>) body, full);
      }
    }

    return new SpecYamlContents(document, review, stamp);
  }

  /**
   * The raw parsed {@code version:} value rendered for the
   * unsupported-version error message (mirroring JS/TS string interpolation,
   * where a non-scalar mapping renders as {@code "[object Object]"}).
   */
  private static String versionRepr(Object v) {
    if (v instanceof Map) {
      return "[object Object]";
    }
    return parsedScalarStr(v);
  }

  /** Whether the metadata tree under {@code node} holds an embedded member. */
  private static boolean hasEmbedded(SomMetaNode node, Set<SomMetaNode> seen) {
    if (!seen.add(node)) {
      return false;
    }
    if (node.contentType != null && node.contentType.isEmbedded()) {
      return true;
    }
    for (SomMetaNode c : node.children) {
      if (hasEmbedded(c, seen)) {
        return true;
      }
    }
    return node.elementNode != null && hasEmbedded(node.elementNode, seen);
  }

  /**
   * One decode run: walks a parsed YAML mapping alongside the metadata tree
   * and populates {@code doc}. Any key that matches nothing at its position is
   * an error.
   */
  private static final class YamlDecoder {
    private final SpecDocument doc;
    private final SpecSchemaResolver schemasGiven;
    private SpecSchemaResolver schemasMade;

    /** Why the full reader did not read the document, when it did not. */
    String fullError;

    YamlDecoder(SpecDocument doc, SpecSchemaResolver schemas) {
      this.doc = doc;
      this.schemasGiven = schemas;
    }

    private SpecSchemaResolver schemas() {
      if (schemasMade == null) {
        schemasMade = schemasGiven != null ? schemasGiven : new SpecSchemaResolver();
      }
      return schemasMade;
    }

    /** The full reader's node under {@code key} of the mapping node {@code full}. */
    static SpecEmbeddedYamlReader.Node fullChild(SpecEmbeddedYamlReader.Node full, String key) {
      if (full == null || full.kind != SpecEmbeddedYamlReader.Node.MAP) {
        return null;
      }
      for (int i = 0; i < full.keys.size(); i++) {
        SpecEmbeddedYamlReader.Node k = full.keys.get(i);
        if (k.kind == SpecEmbeddedYamlReader.Node.SCALAR && parsedScalarStr(k.value).equals(key)) {
          return full.values.get(i);
        }
      }
      return null;
    }

    void loadMapping(
        SomMetaNode node, String path, Map<String, Object> body, SpecEmbeddedYamlReader.Node full) {
      for (Map.Entry<String, Object> entry : body.entrySet()) {
        String key = entry.getKey();
        Object value = entry.getValue();
        SomMetaNode child = childByKey(node, key);
        if (child != null) {
          loadChild(child, SpecPaths.join(path, child.segment()), key, value, fullChild(full, key));
          continue;
        }
        if (key.equals("content")) {
          doc.setContent(path, scalarOf(value, path + "/content"));
          continue;
        }
        if (key.equals("headline")) {
          doc.setHeadline(path, scalarOf(value, path + " (headline)"));
          continue;
        }
        if (key.equals("codeSpec")) {
          doc.setCodeSpec(path, scalarOf(value, path + " (codeSpec)"));
          continue;
        }
        if (key.equals("units")) {
          doc.setUnits(path, scalarOf(value, path + " (units)"));
          continue;
        }
        if (key.equals("changes")) {
          doc.setChanges(path, changesOf(value, path));
          continue;
        }
        throw new SpecYamlFormatException(
            "key `" + key + "` under `" + path + "` matches no member of "
                + node.debugName() + " (expected one of: "
                + String.join(", ", expectedKeys(node)) + ")");
      }
    }

    private static SomMetaNode childByKey(SomMetaNode node, String key) {
      for (SomMetaNode c : node.children) {
        if (nodeKey(c).equals(key)) {
          return c;
        }
      }
      return null;
    }

    private static List<String> expectedKeys(SomMetaNode node) {
      List<String> out = new ArrayList<>(node.children.size() + 5);
      for (SomMetaNode c : node.children) {
        out.add("`" + nodeKey(c) + "`");
      }
      out.add("`content`");
      out.add("`headline`");
      out.add("`codeSpec`");
      out.add("`units`");
      out.add("`changes`");
      return out;
    }

    @SuppressWarnings("unchecked")
    private void loadChild(
        SomMetaNode child,
        String path,
        String key,
        Object value,
        SpecEmbeddedYamlReader.Node full) {
      SpecEmbeddedContent embedded =
          SomMetaKind.CONTENT.equals(child.kind)
              ? SpecEmbeddedContent.ofMeta(child.contentType)
              : null;
      if (embedded != null) {
        loadEmbedded(embedded, path, key, value, full);
        return;
      }
      switch (child.kind) {
        case SomMetaKind.CONTENT:
        case SomMetaKind.SCALAR:
        case SomMetaKind.ENUM_VALUE:
          // A populated mapping at a scalar position is the YRD3
          // `{headline: …, content: …}` extension (a bare `key:` parses as an
          // EMPTY mapping in the hand-rolled parser, which stays the empty
          // scalar).
          if (value instanceof Map && !((Map<?, ?>) value).isEmpty()) {
            loadScalarWithMeta(path, key, (Map<String, Object>) value);
            return;
          }
          doc.setContent(path, scalarOf(value, path));
          return;
        case SomMetaKind.FORM:
          if (!(value instanceof Map)) {
            throw new SpecYamlFormatException(
                "form `" + key + "` at `" + path + "` must hold a field mapping");
          }
          SomFormMeta meta = child.form != null ? child.form : new SomFormMeta(null);
          for (Map.Entry<String, Object> fe : ((Map<String, Object>) value).entrySet()) {
            String name = fe.getKey();
            SomFormFieldMeta field = meta.fieldNamed(name);
            if (field == null) {
              if (name.equals("headline")) {
                // The form's own stored headline (YRD3) — only reachable when
                // the model declares no field literally named `headline`.
                doc.setHeadline(path, scalarOf(fe.getValue(), path + " (headline)"));
                continue;
              }
              if (name.equals("codeSpec")) {
                // The form's own codeSpec mapping (codespecs_mapping.md §9.2) —
                // only reachable when the model declares no field literally
                // named `codeSpec`.
                doc.setCodeSpec(path, scalarOf(fe.getValue(), path + " (codeSpec)"));
                continue;
              }
              if (name.equals("units")) {
                // The form's own generation units (SOM §11.2) — only reachable
                // when the model declares no field literally named `units`.
                doc.setUnits(path, scalarOf(fe.getValue(), path + " (units)"));
                continue;
              }
              if (name.equals("changes")) {
                // The form's own heading change ids (SOM §11.2) — only
                // reachable when the model declares no field literally named
                // `changes`.
                doc.setChanges(path, changesOf(fe.getValue(), path));
                continue;
              }
              if (name.equals("content")) {
                // The form's preamble (SOM §11.4 rule 7 / §12.2) — only
                // reachable when the model declares no field literally named
                // `content`.
                doc.setContent(path, scalarOf(fe.getValue(), path + "/content"));
                continue;
              }
              throw new SpecYamlFormatException(
                  "form `" + path + "` has no field `" + name + "` in the model");
            }
            doc.setFormField(path, name, scalarOf(fe.getValue(), path + "." + name));
          }
          return;
        case SomMetaKind.SECTION:
        case SomMetaKind.COMPLEX:
          if (value == null) {
            return;
          }
          if (!(value instanceof Map)) {
            throw new SpecYamlFormatException(
                "section `" + key + "` at `" + path + "` must hold a mapping, "
                    + "not a scalar");
          }
          loadMapping(child, path, (Map<String, Object>) value, full);
          return;
        case SomMetaKind.LIST:
          if (value == null) {
            return;
          }
          if (!(value instanceof Map)) {
            throw new SpecYamlFormatException(
                "list `" + key + "` at `" + path + "` must hold an item mapping");
          }
          loadList(child, path, (Map<String, Object>) value, full);
          return;
        default:
          return;
      }
    }

    /**
     * Loads an embedded member (SOM §12.3 rule 8): the node is the value. A
     * mapping holding {@code content} and at least one of {@code headline},
     * {@code codeSpec}, {@code units}, and no other key, is the extended form of
     * a member that carries them; its {@code content} is the value. The value is
     * stored as its canonical YAML text ({@link SpecEmbedded#writeEmbeddedYaml},
     * keys in its schema's order).
     */
    @SuppressWarnings("unchecked")
    private void loadEmbedded(
        SpecEmbeddedContent content,
        String path,
        String key,
        Object value,
        SpecEmbeddedYamlReader.Node full) {
      if (fullError != null) {
        throw new SpecYamlFormatException(
            "embedded value `" + key + "` at `" + path
                + "`: the document does not read as YAML: " + fullError);
      }
      if (full == null) {
        throw new SpecYamlFormatException(
            "embedded value `" + key + "` at `" + path + "`: its node was not found");
      }
      Set<String> reserved =
          new HashSet<>(List.of("headline", "codeSpec", "units", "changes", "content"));
      SpecEmbeddedYamlReader.Node node = full;
      if (full.kind == SpecEmbeddedYamlReader.Node.MAP) {
        boolean allReserved = true;
        boolean hasContent = false;
        boolean hasOther = false;
        for (SpecEmbeddedYamlReader.Node k : full.keys) {
          boolean scalar = k.kind == SpecEmbeddedYamlReader.Node.SCALAR;
          if (!scalar || !reserved.contains(String.valueOf(k.value))) {
            allReserved = false;
          }
          if (scalar && "content".equals(k.value)) {
            hasContent = true;
          }
          if (scalar && !"content".equals(k.value)) {
            hasOther = true;
          }
        }
        if (allReserved && hasContent && hasOther) {
          Map<String, Object> map = value instanceof Map ? (Map<String, Object>) value : null;
          for (int i = 0; i < full.keys.size(); i++) {
            String k = String.valueOf(full.keys.get(i).value);
            Object v = map == null ? null : map.get(k);
            if (k.equals("headline")) {
              doc.setHeadline(path, scalarOf(v, path + " (headline)"));
            } else if (k.equals("codeSpec")) {
              doc.setCodeSpec(path, scalarOf(v, path + " (codeSpec)"));
            } else if (k.equals("units")) {
              doc.setUnits(path, scalarOf(v, path + " (units)"));
            } else if (k.equals("changes")) {
              doc.setChanges(path, changesOf(v, path));
            } else {
              node = full.values.get(i);
            }
          }
        }
      }
      Object json;
      try {
        json = SpecEmbedded.embeddedValueOfYamlNode(node);
      } catch (IllegalArgumentException e) {
        throw new SpecYamlFormatException(
            "embedded value `" + key + "` at `" + path + "`: " + e.getMessage());
      }
      doc.setContent(
          path,
          SpecEmbedded.writeEmbeddedYaml(json, SpecEmbedded.embeddedSchemaView(content, schemas())));
    }

    @SuppressWarnings("unchecked")
    private void loadList(
        SomMetaNode node,
        String path,
        Map<String, Object> items,
        SpecEmbeddedYamlReader.Node full) {
      Pattern anonymous =
          Pattern.compile("^" + Pattern.quote(node.memberName) + "-[0-9]+$");
      for (Map.Entry<String, Object> entry : items.entrySet()) {
        String key = entry.getKey();
        Object value = entry.getValue();
        if (key.equals("headline")) {
          // The list container's own stored headline (YRD3), not an item.
          doc.setHeadline(path, scalarOf(value, path + " (headline)"));
          continue;
        }
        if (key.equals("codeSpec")) {
          // The list container's own codeSpec mapping (codespecs_mapping.md
          // §9.2), not an item.
          doc.setCodeSpec(path, scalarOf(value, path + " (codeSpec)"));
          continue;
        }
        if (key.equals("units")) {
          // The list container's own generation units (SOM §11.2), not an item.
          doc.setUnits(path, scalarOf(value, path + " (units)"));
          continue;
        }
        if (key.equals("changes")) {
          // The list container's own heading change ids (SOM §11.2).
          doc.setChanges(path, changesOf(value, path));
          continue;
        }
        String itemPath =
            anonymous.matcher(key).matches()
                ? doc.addListItem(path)
                : doc.addListItem(path, key);
        SomMetaNode element = node.elementNode;
        if (element == null) {
          // Scalar list item: the value is the item itself. The hand-rolled
          // parser cannot distinguish a bare `key:` (null) from `key: {}`, so
          // an empty mapping counts as "no value" here (Python raises on an
          // explicit `{}`).
          if (value instanceof List) {
            throw new SpecYamlFormatException(
                "scalar list item `" + key + "` at `" + path + "` must hold a scalar");
          }
          if (value instanceof Map) {
            if (!((Map<?, ?>) value).isEmpty()) {
              // A populated mapping is the YRD3 + codespecs_mapping.md §9.2
              // `{headline?: …, codeSpec?: …, content?: …}` extension for
              // scalar list items.
              loadScalarWithMeta(itemPath, key, (Map<String, Object>) value);
              continue;
            }
            continue;
          }
          if (value != null) {
            doc.setContent(itemPath, parsedScalarStr(value));
          }
          continue;
        }
        if (value == null) {
          continue;
        }
        if (!(value instanceof Map)) {
          throw new SpecYamlFormatException(
              "list item `" + key + "` at `" + path + "` must hold a mapping "
                  + "(use `{}` for an empty item)");
        }
        loadMapping(element, itemPath, (Map<String, Object>) value, fullChild(full, key));
      }
    }

    /**
     * Loads a scalar-valued node written as the YRD3 + codespecs_mapping.md
     * §9.2 + SOM §12.3 rule 6 {@code {headline?: …, codeSpec?: …, units?: …,
     * content?: …}} mapping — only those four keys are legal.
     */
    private void loadScalarWithMeta(String path, String key, Map<String, Object> value) {
      for (Map.Entry<String, Object> entry : value.entrySet()) {
        String name = entry.getKey();
        Object v = entry.getValue();
        if (name.equals("headline")) {
          doc.setHeadline(path, scalarOf(v, path + " (headline)"));
          continue;
        }
        if (name.equals("codeSpec")) {
          doc.setCodeSpec(path, scalarOf(v, path + " (codeSpec)"));
          continue;
        }
        if (name.equals("units")) {
          doc.setUnits(path, scalarOf(v, path + " (units)"));
          continue;
        }
        if (name.equals("changes")) {
          doc.setChanges(path, changesOf(v, path));
          continue;
        }
        if (name.equals("content")) {
          doc.setContent(path, scalarOf(v, path + "/content"));
          continue;
        }
        throw new SpecYamlFormatException(
            "scalar node `" + key + "` at `" + path + "` may only hold "
                + "`headline`/`codeSpec`/`units`/`changes`/`content` keys when written as a "
                + "mapping, "
                + "found `"
                + name + "`");
      }
    }

    /**
     * The heading change ids of a {@code changes:} key (SOM §12.3 rule 6): a
     * YAML list of scalars, each kept as written; a scalar is read as the text
     * of a heading's {@code changes} value (the validator reports what is not a
     * list of change items, {@code changesMalformed}). A mapping, or a list item
     * that is not a scalar, does not read.
     */
    private static List<String> changesOf(Object value, String path) {
      if (value == null) {
        return List.of();
      }
      if (value instanceof List) {
        List<String> out = new ArrayList<>();
        for (Object item : (List<?>) value) {
          out.add(scalarOf(item, path + " (changes)"));
        }
        return out;
      }
      String text = scalarOf(value, path + " (changes)");
      return text.isEmpty() ? List.of() : List.of(text.split(",", -1));
    }

    /**
     * Coerces a parsed leaf value to the document's string store. The
     * hand-rolled parser yields an empty mapping for a bare {@code key:}
     * (where a real YAML parser yields null), so an <i>empty</i> mapping
     * counts as the empty string; a populated mapping or a sequence is still a
     * structural error.
     */
    private static String scalarOf(Object value, String where) {
      if (value == null) {
        return "";
      }
      if (value instanceof List) {
        throw new SpecYamlFormatException("expected a scalar value at `" + where + "`");
      }
      if (value instanceof Map) {
        if (((Map<?, ?>) value).isEmpty()) {
          return "";
        }
        throw new SpecYamlFormatException("expected a scalar value at `" + where + "`");
      }
      return parsedScalarStr(value);
    }
  }
}
