package tom_som_runtime;

import java.io.ByteArrayOutputStream;
import java.net.URI;
import java.net.URISyntaxException;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import java.util.regex.PatternSyntaxException;

/**
 * Checks a JSON value against a JSON Schema — a port of the Dart {@code
 * SpecJsonSchemaChecker} (and its TypeScript port), so the conformance cases
 * decide all three. No dependency: the checker is hand-written and supports
 * exactly the keywords the bundled schemas use:
 *
 * <ul>
 *   <li>applicators and references: {@code $ref} (within a schema, {@code #/…}
 *       JSON Pointers, and to another schema by {@code $id} or path, with a
 *       fragment), {@code allOf}, {@code anyOf}, {@code oneOf}, {@code if} /
 *       {@code then} / {@code else}, {@code properties}, {@code
 *       additionalProperties} (boolean or schema), {@code propertyNames},
 *       {@code items} (a schema), {@code contains};
 *   <li>assertions: {@code type} (a name or a list; {@code integer} is a number
 *       without a fraction), {@code enum}, {@code const}, {@code minLength}
 *       (Unicode code points), {@code pattern} (searched anywhere in the
 *       string; a pattern {@link Pattern} cannot read is reported as
 *       unsupported), {@code format} ({@code date}: {@code YYYY-MM-DD}, a real
 *       calendar date; {@code uri}: a scheme, {@code :}, and no whitespace),
 *       {@code minimum}, {@code maximum}, {@code minItems}, {@code
 *       uniqueItems}, {@code minProperties}, {@code required};
 *   <li>annotations, ignored by design: {@code $schema}, {@code $id}, {@code
 *       title}, {@code description}, {@code $defs}, {@code default}, {@code
 *       examples}, {@code $comment}, {@code contentMediaType}.
 * </ul>
 *
 * Every other keyword is reported as unsupported ({@link
 * SpecJsonSchemaResult#unsupported}) where the check meets it, and so is
 * another {@code format} and the array form of {@code items}. A schema whose
 * {@code $schema} names draft-07 reads a {@code $ref} as replacing its
 * siblings; every other schema applies them beside it (2020-12).
 *
 * <p><b>The order of the errors</b> is part of the cross-runtime contract. At
 * one schema: {@code $ref}; {@code type}; {@code enum}; {@code const}; for a
 * string {@code minLength}, {@code pattern}, {@code format}; for a number
 * {@code minimum}, {@code maximum}; for an array {@code minItems}, {@code
 * uniqueItems}, {@code items} (item by item), {@code contains}; for an object
 * {@code required} (in the schema's order), {@code minProperties}, then each
 * of the value's keys in the value's order — its {@code properties} schema,
 * else {@code additionalProperties} — then {@code propertyNames} key by key;
 * then {@code allOf} member by member, {@code anyOf}, {@code oneOf}, {@code
 * if} / {@code then} / {@code else}. {@code anyOf} and {@code oneOf} report
 * one error of their own, never their branches' errors.
 */
public final class SpecJsonSchemaChecker {
  /** The keywords the checker evaluates. */
  public static final Set<String> SUPPORTED_KEYWORDS =
      Collections.unmodifiableSet(
          new LinkedHashSet<>(
              Arrays.asList(
                  "$ref", "type", "enum", "const", "minLength", "pattern", "format", "minimum",
                  "maximum", "minItems", "uniqueItems", "items", "contains", "required",
                  "minProperties", "properties", "additionalProperties", "propertyNames",
                  "allOf", "anyOf", "oneOf", "if", "then", "else")));

  /** The annotation keywords, ignored by design. */
  public static final Set<String> ANNOTATION_KEYWORDS =
      Collections.unmodifiableSet(
          new LinkedHashSet<>(
              Arrays.asList(
                  "$schema", "$id", "title", "description", "$defs", "default", "examples",
                  "$comment",
                  // The media type of a string's content: `text/markdown`
                  // marks a prose field (SOM §11.9.3).
                  "contentMediaType")));

  /** The formats {@code format} checks. */
  public static final Set<String> SUPPORTED_FORMATS =
      Collections.unmodifiableSet(new LinkedHashSet<>(Arrays.asList("date", "uri")));

  private static final Pattern DATE = Pattern.compile("^([0-9]{4})-([0-9]{2})-([0-9]{2})$");
  private static final Pattern URI_FORMAT = Pattern.compile("^[A-Za-z][A-Za-z0-9+.\\-]*:[^\\s]*$");
  private static final Pattern PLAIN_SEGMENT = Pattern.compile("^[A-Za-z_][A-Za-z0-9_\\-]*$");

  /** Where {@code $ref}s to other schemas are found. */
  public final SpecSchemaResolver resolver;

  private final Map<String, Resource> resources = new HashMap<>();
  private final List<SpecJsonSchemaUnsupported> unsupported = new ArrayList<>();
  private final Set<String> unsupportedSeen = new HashSet<>();

  /** A checker that follows {@code $ref}s through {@code resolver}. */
  public SpecJsonSchemaChecker(SpecSchemaResolver resolver) {
    this.resolver = resolver;
  }

  /** One schema document: its root, the URI its refs resolve against, its display name. */
  static final class Resource {
    final Object root;
    final String uri;
    final String display;
    final boolean draft07;

    Resource(Object root, String uri, String display) {
      this.root = root;
      this.uri = uri;
      this.display = display;
      this.draft07 =
          root instanceof Map
              && String.valueOf(((Map<?, ?>) root).get("$schema")).contains("draft-07");
    }
  }

  /** One schema as the checker walks it: its resource and the node at a JSON Pointer. */
  static final class Loc {
    final Resource res;
    final Object node;
    final String pointer;

    Loc(Resource res, Object node, String pointer) {
      this.res = res;
      this.node = node;
      this.pointer = pointer;
    }

    Loc at(String key, Object node) {
      return new Loc(res, node, pointer + "/" + escapePointer(key));
    }
  }

  /**
   * The first {@code $ref} reachable from {@code root} (transitively, through
   * the other schemas it names) that resolves to no schema, as a message
   * naming it; {@code null} when every one resolves. {@code name} is the
   * {@code schema} value {@code root} was found by.
   */
  public String missingReference(SpecResolvedSchema root, String name) {
    Resource start = resource(root, name);
    List<Resource> pending = new ArrayList<>();
    pending.add(start);
    Set<String> seen = new HashSet<>();
    seen.add(start.uri);
    while (!pending.isEmpty()) {
      Resource res = pending.remove(0);
      for (String ref : references(res.root)) {
        Loc target = resolveRef(res, ref);
        if (target == null) {
          return "the schema "
              + name
              + " refers to "
              + ref
              + ", which is neither a readable path nor a known $id";
        }
        if (seen.add(target.res.uri)) {
          pending.add(target.res);
        }
      }
    }
    return null;
  }

  /** Checks {@code instance} against {@code root} (found by the {@code schema} value {@code name}). */
  public SpecJsonSchemaResult check(Object instance, SpecResolvedSchema root, String name) {
    unsupported.clear();
    unsupportedSeen.clear();
    Resource res = resource(root, name);
    List<SpecJsonSchemaError> errors = new ArrayList<>();
    validate(new Loc(res, res.root, ""), instance, "", instance, errors);
    return new SpecJsonSchemaResult(errors, new ArrayList<>(unsupported));
  }

  Resource resource(SpecResolvedSchema schema, String name) {
    return resources.computeIfAbsent(
        "root:" + schema.uri, k -> new Resource(schema.schema, schema.uri, name));
  }

  /** The {@code $ref} strings of {@code node} at any depth ({@code enum} / {@code const} skipped). */
  private static List<String> references(Object node) {
    List<String> out = new ArrayList<>();
    walkReferences(node, out);
    return out;
  }

  private static void walkReferences(Object n, List<String> out) {
    if (n instanceof Map) {
      Map<?, ?> m = (Map<?, ?>) n;
      Object ref = m.get("$ref");
      if (ref instanceof String) {
        out.add((String) ref);
      }
      for (Map.Entry<?, ?> e : m.entrySet()) {
        if ("enum".equals(e.getKey()) || "const".equals(e.getKey())) {
          continue;
        }
        walkReferences(e.getValue(), out);
      }
    } else if (n instanceof List) {
      for (Object v : (List<?>) n) {
        walkReferences(v, out);
      }
    }
  }

  /** The schema a {@code $ref} in {@code from} names, or {@code null}. */
  Loc resolveRef(Resource from, String ref) {
    int hash = ref.indexOf('#');
    String docPart = hash < 0 ? ref : ref.substring(0, hash);
    String fragment = hash < 0 ? "" : ref.substring(hash + 1);
    Resource res;
    if (docPart.isEmpty()) {
      res = from;
    } else {
      String absolute;
      try {
        URI target = new URI(docPart);
        URI base;
        try {
          base = new URI(from.uri);
        } catch (URISyntaxException e) {
          base = null;
        }
        String resolved = (base == null ? target : base.resolve(target)).toString();
        if (resolved.startsWith("file:/") && !resolved.startsWith("file://")) {
          resolved = "file:///" + resolved.substring("file:/".length());
        }
        absolute = SpecSchemaResolver.withoutFragment(resolved);
      } catch (URISyntaxException e) {
        return null;
      }
      if (!resources.containsKey(absolute)) {
        String filePath = SpecSchemaResolver.filePath(absolute);
        SpecResolvedSchema found =
            filePath != null ? resolver.readFile(filePath) : resolver.lookupId(absolute);
        resources.put(
            absolute, found == null ? null : new Resource(found.schema, found.uri, absolute));
      }
      res = resources.get(absolute);
      if (res == null) {
        return null;
      }
    }
    if (fragment.isEmpty()) {
      return new Loc(res, res.root, "");
    }
    if (!fragment.startsWith("/")) {
      return null;
    }
    Object node = res.root;
    String pointer = "";
    for (String raw : fragment.substring(1).split("/", -1)) {
      String key = decodeComponent(raw.replace("~1", "/").replace("~0", "~"));
      if (key == null) {
        return null;
      }
      pointer = pointer + "/" + escapePointer(key);
      if (node instanceof Map && ((Map<?, ?>) node).containsKey(key)) {
        node = ((Map<?, ?>) node).get(key);
      } else if (node instanceof List && parseIndex(key) != null) {
        int i = parseIndex(key);
        List<?> list = (List<?>) node;
        if (i < 0 || i >= list.size()) {
          return null;
        }
        node = list.get(i);
      } else {
        return null;
      }
    }
    return new Loc(res, node, pointer);
  }

  private static Integer parseIndex(String key) {
    try {
      return Integer.parseInt(key);
    } catch (NumberFormatException e) {
      return null;
    }
  }

  /** Percent-decoding as Dart's {@code Uri.decodeComponent} ({@code +} stays a plus). */
  private static String decodeComponent(String s) {
    if (s.indexOf('%') < 0) {
      return s;
    }
    ByteArrayOutputStream out = new ByteArrayOutputStream();
    for (int i = 0; i < s.length(); ) {
      char c = s.charAt(i);
      if (c == '%') {
        if (i + 2 >= s.length()) {
          return null;
        }
        try {
          out.write(Integer.parseInt(s.substring(i + 1, i + 3), 16));
        } catch (RuntimeException e) {
          return null;
        }
        i += 3;
      } else {
        byte[] b = String.valueOf(c).getBytes(StandardCharsets.UTF_8);
        out.write(b, 0, b.length);
        i++;
      }
    }
    return new String(out.toByteArray(), StandardCharsets.UTF_8);
  }

  private void unsupportedAt(Loc loc, String keyword) {
    String location = loc.res.display + "#" + loc.pointer;
    if (unsupportedSeen.add(location + " " + keyword)) {
      unsupported.add(new SpecJsonSchemaUnsupported(keyword, location));
    }
  }

  private boolean passes(Loc loc, Object instance, String pointer, Object root) {
    List<SpecJsonSchemaError> errors = new ArrayList<>();
    validate(loc, instance, pointer, root, errors);
    return errors.isEmpty();
  }

  private static void error(
      List<SpecJsonSchemaError> errors, String pointer, Object root, String message) {
    errors.add(new SpecJsonSchemaError(pointer, specJsonPath(pointer, root), message));
  }

  @SuppressWarnings("unchecked")
  private void validate(
      Loc loc, Object instance, String pointer, Object root, List<SpecJsonSchemaError> errors) {
    Object node = loc.node;
    if (node instanceof Boolean) {
      if (!((Boolean) node)) {
        error(errors, pointer, root, "No value is allowed by this false schema.");
      }
      return;
    }
    if (!(node instanceof Map)) {
      return;
    }
    Map<String, Object> schema = (Map<String, Object>) node;

    Object ref = schema.get("$ref");
    boolean refOnly = ref instanceof String && loc.res.draft07;
    if (!refOnly) {
      for (String k : schema.keySet()) {
        if (!SUPPORTED_KEYWORDS.contains(k) && !ANNOTATION_KEYWORDS.contains(k)) {
          unsupportedAt(loc, k);
        }
      }
    }
    if (ref instanceof String) {
      Loc target = resolveRef(loc.res, (String) ref);
      if (target != null) {
        validate(target, instance, pointer, root, errors);
      }
      if (refOnly) {
        return;
      }
    }

    // type
    Object type = schema.get("type");
    if (type != null) {
      List<String> types = new ArrayList<>();
      if (type instanceof List) {
        for (Object t : (List<Object>) type) {
          types.add(String.valueOf(t));
        }
      } else {
        types.add(String.valueOf(type));
      }
      boolean any = false;
      for (String t : types) {
        if (isType(instance, t)) {
          any = true;
          break;
        }
      }
      if (!any) {
        error(errors, pointer, root,
            "Expected " + String.join(" or ", types) + "; received " + typeName(instance) + ".");
      }
    }
    // enum, const
    Object enumValues = schema.get("enum");
    if (enumValues instanceof List) {
      boolean any = false;
      for (Object e : (List<Object>) enumValues) {
        if (equal(e, instance)) {
          any = true;
          break;
        }
      }
      if (!any) {
        error(errors, pointer, root, "Value must be one of " + json(enumValues) + ".");
      }
    }
    if (schema.containsKey("const") && !equal(schema.get("const"), instance)) {
      error(errors, pointer, root, "Value must equal " + json(schema.get("const")) + ".");
    }
    // strings
    if (instance instanceof String) {
      String text = (String) instance;
      Object minLength = schema.get("minLength");
      if (minLength instanceof Number) {
        int length = text.codePointCount(0, text.length());
        if (length < ((Number) minLength).doubleValue()) {
          error(errors, pointer, root,
              "Text must contain at least "
                  + number((Number) minLength)
                  + " "
                  + (isOne(minLength) ? "Unicode character" : "Unicode characters")
                  + "; received "
                  + length
                  + ".");
        }
      }
      Object pattern = schema.get("pattern");
      if (pattern instanceof String) {
        Pattern re = null;
        try {
          re = Pattern.compile((String) pattern);
        } catch (PatternSyntaxException e) {
          unsupportedAt(loc.at("pattern", pattern), "pattern");
        }
        if (re != null && !re.matcher(text).find()) {
          error(errors, pointer, root, "Text must match the pattern " + json(pattern) + ".");
        }
      }
      Object format = schema.get("format");
      if (format instanceof String) {
        if (!SUPPORTED_FORMATS.contains(format)) {
          unsupportedAt(loc, "format: " + format);
        } else if (!formatHolds((String) format, text)) {
          error(errors, pointer, root, "Text must be a valid " + json(format) + " value.");
        }
      }
    } else if (schema.get("format") instanceof String
        && !SUPPORTED_FORMATS.contains(schema.get("format"))) {
      unsupportedAt(loc, "format: " + schema.get("format"));
    }
    // numbers
    if (isNumber(instance)) {
      double value = ((Number) instance).doubleValue();
      Object minimum = schema.get("minimum");
      if (minimum instanceof Number && value < ((Number) minimum).doubleValue()) {
        error(errors, pointer, root,
            "Number must be at least "
                + number((Number) minimum)
                + "; received "
                + number((Number) instance)
                + ".");
      }
      Object maximum = schema.get("maximum");
      if (maximum instanceof Number && value > ((Number) maximum).doubleValue()) {
        error(errors, pointer, root,
            "Number must be at most "
                + number((Number) maximum)
                + "; received "
                + number((Number) instance)
                + ".");
      }
    }
    // arrays
    if (instance instanceof List) {
      List<Object> list = (List<Object>) instance;
      Object minItems = schema.get("minItems");
      if (minItems instanceof Number && list.size() < ((Number) minItems).doubleValue()) {
        error(errors, pointer, root,
            "Array must contain at least "
                + number((Number) minItems)
                + " "
                + (isOne(minItems) ? "item" : "items")
                + "; received "
                + list.size()
                + ".");
      }
      if (Boolean.TRUE.equals(schema.get("uniqueItems"))) {
        outer:
        for (int i = 0; i < list.size(); i++) {
          for (int j = i + 1; j < list.size(); j++) {
            if (equal(list.get(i), list.get(j))) {
              error(errors, pointer, root,
                  "Array items must be unique; indexes " + i + " and " + j
                      + " contain equal values.");
              break outer;
            }
          }
        }
      }
      Object items = schema.get("items");
      if (items instanceof List) {
        unsupportedAt(loc, "items");
      } else if (items instanceof Map || items instanceof Boolean) {
        for (int i = 0; i < list.size(); i++) {
          validate(loc.at("items", items), list.get(i), pointer + "/" + i, root, errors);
        }
      }
      Object contains = schema.get("contains");
      if (contains instanceof Map || contains instanceof Boolean) {
        Loc at = loc.at("contains", contains);
        int matches = 0;
        for (int i = 0; i < list.size(); i++) {
          if (passes(at, list.get(i), pointer + "/" + i, root)) {
            matches++;
          }
        }
        if (matches == 0) {
          error(errors, pointer, root,
              "Array must contain at least 1 item matching the \"contains\" schema; 0 matched.");
        }
      }
    }
    // objects
    if (instance instanceof Map) {
      Map<String, Object> object = (Map<String, Object>) instance;
      Object required = schema.get("required");
      if (required instanceof List) {
        for (Object name : (List<Object>) required) {
          if (!object.containsKey(name)) {
            error(errors, pointer, root, "Property " + json(name) + " is required.");
          }
        }
      }
      Object minProperties = schema.get("minProperties");
      if (minProperties instanceof Number
          && object.size() < ((Number) minProperties).doubleValue()) {
        error(errors, pointer, root,
            "Object must contain at least "
                + number((Number) minProperties)
                + " "
                + (isOne(minProperties) ? "property" : "properties")
                + "; received "
                + object.size()
                + ".");
      }
      Object properties = schema.get("properties");
      Object additional = schema.get("additionalProperties");
      for (Map.Entry<String, Object> entry : object.entrySet()) {
        String key = entry.getKey();
        String childPointer = pointer + "/" + escapePointer(key);
        if (properties instanceof Map && ((Map<?, ?>) properties).containsKey(key)) {
          validate(
              loc.at("properties", properties).at(key, ((Map<?, ?>) properties).get(key)),
              entry.getValue(), childPointer, root, errors);
        } else if (Boolean.FALSE.equals(additional)) {
          error(errors, pointer, root, "Additional property " + json(key) + " is not allowed.");
        } else if (additional instanceof Map) {
          validate(loc.at("additionalProperties", additional), entry.getValue(), childPointer,
              root, errors);
        }
      }
      Object propertyNames = schema.get("propertyNames");
      if (propertyNames instanceof Map || propertyNames instanceof Boolean) {
        for (String key : object.keySet()) {
          List<SpecJsonSchemaError> nameErrors = new ArrayList<>();
          validate(loc.at("propertyNames", propertyNames), key, pointer, root, nameErrors);
          for (SpecJsonSchemaError e : nameErrors) {
            error(errors, pointer, root, "Property name " + json(key) + ": " + e.message);
          }
        }
      }
    }
    // combinators
    Object allOf = schema.get("allOf");
    if (allOf instanceof List) {
      List<Object> members = (List<Object>) allOf;
      Loc at = loc.at("allOf", allOf);
      for (int i = 0; i < members.size(); i++) {
        validate(at.at(String.valueOf(i), members.get(i)), instance, pointer, root, errors);
      }
    }
    Object anyOf = schema.get("anyOf");
    if (anyOf instanceof List) {
      List<Object> members = (List<Object>) anyOf;
      Loc at = loc.at("anyOf", anyOf);
      boolean any = false;
      for (int i = 0; i < members.size(); i++) {
        if (passes(at.at(String.valueOf(i), members.get(i)), instance, pointer, root)) {
          any = true;
        }
      }
      if (!any) {
        error(errors, pointer, root,
            "Value must match at least one of " + members.size() + " schemas; none matched.");
      }
    }
    Object oneOf = schema.get("oneOf");
    if (oneOf instanceof List) {
      List<Object> members = (List<Object>) oneOf;
      Loc at = loc.at("oneOf", oneOf);
      int matches = 0;
      for (int i = 0; i < members.size(); i++) {
        if (passes(at.at(String.valueOf(i), members.get(i)), instance, pointer, root)) {
          matches++;
        }
      }
      if (matches != 1) {
        error(errors, pointer, root,
            "Value must match exactly one of "
                + members.size()
                + " schemas; "
                + (matches == 0 ? "none matched" : "more than one matched")
                + ".");
      }
    }
    Object ifSchema = schema.get("if");
    if (ifSchema instanceof Map || ifSchema instanceof Boolean) {
      String branch = passes(loc.at("if", ifSchema), instance, pointer, root) ? "then" : "else";
      Object next = schema.get(branch);
      if (next instanceof Map || next instanceof Boolean) {
        validate(loc.at(branch, next), instance, pointer, root, errors);
      }
    }
  }

  private static boolean isNumber(Object v) {
    return v instanceof Number;
  }

  private static boolean isOne(Object n) {
    return ((Number) n).doubleValue() == 1;
  }

  private static boolean isType(Object v, String type) {
    switch (type) {
      case "null":
        return v == null;
      case "boolean":
        return v instanceof Boolean;
      case "string":
        return v instanceof String;
      case "array":
        return v instanceof List;
      case "object":
        return v instanceof Map;
      case "number":
        return isNumber(v);
      case "integer":
        return isInteger(v);
      default:
        return false;
    }
  }

  private static boolean isInteger(Object v) {
    if (v instanceof Integer || v instanceof Long || v instanceof Short || v instanceof Byte
        || v instanceof java.math.BigInteger) {
      return true;
    }
    if (v instanceof Double || v instanceof Float) {
      double d = ((Number) v).doubleValue();
      return !Double.isInfinite(d) && !Double.isNaN(d) && d == Math.floor(d);
    }
    return false;
  }

  /** The JSON type name of {@code v} ({@code integer} for a number without a fraction). */
  private static String typeName(Object v) {
    if (v == null) {
      return "null";
    }
    if (v instanceof Boolean) {
      return "boolean";
    }
    if (v instanceof String) {
      return "string";
    }
    if (v instanceof List) {
      return "array";
    }
    if (v instanceof Map) {
      return "object";
    }
    if (v instanceof Number) {
      return isInteger(v) ? "integer" : "number";
    }
    return "value";
  }

  private static boolean formatHolds(String format, String value) {
    switch (format) {
      case "date":
        Matcher m = DATE.matcher(value);
        if (!m.find()) {
          return false;
        }
        int year = Integer.parseInt(m.group(1));
        int month = Integer.parseInt(m.group(2));
        int day = Integer.parseInt(m.group(3));
        if (month < 1 || month > 12 || day < 1) {
          return false;
        }
        int[] days = {31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31};
        boolean leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;
        int max = month == 2 && leap ? 29 : days[month - 1];
        return day <= max;
      case "uri":
        return URI_FORMAT.matcher(value).find();
      default:
        return true;
    }
  }

  /** JSON equality: numbers by value, lists by item, objects by key set. */
  @SuppressWarnings("unchecked")
  static boolean equal(Object a, Object b) {
    if (a instanceof Number && b instanceof Number) {
      if (isInteger(a) && isInteger(b)
          && !(a instanceof Double) && !(b instanceof Double)) {
        return ((Number) a).longValue() == ((Number) b).longValue();
      }
      return ((Number) a).doubleValue() == ((Number) b).doubleValue();
    }
    if (a instanceof List && b instanceof List) {
      List<Object> x = (List<Object>) a;
      List<Object> y = (List<Object>) b;
      if (x.size() != y.size()) {
        return false;
      }
      for (int i = 0; i < x.size(); i++) {
        if (!equal(x.get(i), y.get(i))) {
          return false;
        }
      }
      return true;
    }
    if (a instanceof Map && b instanceof Map) {
      Map<Object, Object> x = (Map<Object, Object>) a;
      Map<Object, Object> y = (Map<Object, Object>) b;
      if (x.size() != y.size()) {
        return false;
      }
      for (Object k : x.keySet()) {
        if (!y.containsKey(k) || !equal(x.get(k), y.get(k))) {
          return false;
        }
      }
      return true;
    }
    return Objects.equals(a, b);
  }

  /**
   * {@code value} as compact JSON in its key order, as Dart's {@code
   * jsonEncode} writes it: a map as an object in its key order, a {@link
   * Double} as the review pass prints a float (a whole one with {@code .0}).
   */
  public static String jsonText(Object value) {
    return json(value);
  }

  /** {@code value} as compact JSON in its key order (Dart's {@code jsonEncode}). */
  @SuppressWarnings("unchecked")
  static String json(Object value) {
    StringBuilder sb = new StringBuilder();
    if (value == null) {
      sb.append("null");
    } else if (value instanceof Boolean) {
      sb.append(value);
    } else if (value instanceof Double || value instanceof Float) {
      sb.append(SpecDocumentYaml.formatFloat(((Number) value).doubleValue()));
    } else if (value instanceof Number) {
      sb.append(value);
    } else if (value instanceof String) {
      Json.writeString(sb, (String) value);
    } else if (value instanceof List) {
      sb.append('[');
      boolean first = true;
      for (Object v : (List<Object>) value) {
        if (!first) {
          sb.append(',');
        }
        first = false;
        sb.append(json(v));
      }
      sb.append(']');
    } else if (value instanceof Map) {
      sb.append('{');
      boolean first = true;
      for (Map.Entry<Object, Object> e : ((Map<Object, Object>) value).entrySet()) {
        if (!first) {
          sb.append(',');
        }
        first = false;
        Json.writeString(sb, String.valueOf(e.getKey()));
        sb.append(':').append(json(e.getValue()));
      }
      sb.append('}');
    } else {
      Json.writeString(sb, value.toString());
    }
    return sb.toString();
  }

  /** A number as the messages print it: an integral value as a whole number. */
  private static String number(Number n) {
    if (isInteger(n) && Math.abs(n.doubleValue()) < 1e15) {
      return String.valueOf(n.longValue());
    }
    if (n instanceof Double || n instanceof Float) {
      return SpecDocumentYaml.formatFloat(n.doubleValue());
    }
    return n.toString();
  }

  /**
   * The DocSpecs JSON path of the JSON Pointer {@code pointer} into {@code
   * value}: {@code $}, {@code $[0].provider}, {@code $['a key']} — a list index
   * in brackets, a key matching {@code [A-Za-z_][A-Za-z0-9_-]*} after a dot, any
   * other key quoted with {@code '} (a {@code '} in it escaped as {@code \'}).
   */
  public static String specJsonPath(String pointer, Object value) {
    if (pointer.isEmpty()) {
      return "$";
    }
    StringBuilder buffer = new StringBuilder("$");
    Object current = value;
    for (String raw : pointer.substring(1).split("/", -1)) {
      String segment = raw.replace("~1", "/").replace("~0", "~");
      if (current instanceof List) {
        buffer.append('[').append(segment).append(']');
        Integer index = parseIndex(segment);
        List<?> list = (List<?>) current;
        current = index != null && index >= 0 && index < list.size() ? list.get(index) : null;
      } else {
        if (PLAIN_SEGMENT.matcher(segment).find()) {
          buffer.append('.').append(segment);
        } else {
          buffer.append("['").append(segment.replace("'", "\\'")).append("']");
        }
        current = current instanceof Map ? ((Map<?, ?>) current).get(segment) : null;
      }
    }
    return buffer.toString();
  }

  static String escapePointer(String key) {
    return key.replace("~", "~0").replace("/", "~1");
  }
}
