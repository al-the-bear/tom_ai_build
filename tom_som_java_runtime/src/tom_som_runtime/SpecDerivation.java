package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * {@code @DerivedFrom} on a member, or the {@code derivedFrom:} qualifier of a
 * form field: the value is derived from other places
 * ({@code tom_specs_model_rules.md} §9.7).
 */
public final class SpecDerivation {
  /** {@code copy}, {@code rows} or {@code lookup} (the {@code DerivationKind} constant name). */
  public final String kind;
  /** For copy, the place copied; for rows / lookup, the rows read. */
  public final String source;
  /** For rows, which rows count (the {@link SpecPlaceFilter} grammar); {@code null} for all. */
  public final String where;
  /** For rows / lookup, the row places collected. */
  public final List<String> take;
  /** For rows / lookup, the row field compared with this element's {@link #by}; {@code null}. */
  public final String key;
  /** For rows / lookup, this element's field holding the key; {@code null} for none. */
  public final String by;
  /** For a list member, target element place ← row place, in the meta's order. */
  public final Map<String, String> map;
  /**
   * For lookup, the row field ordering the rows, compared as a version ({@link
   * #compareVersions}); the row holding the highest wins. {@code null}: the
   * last row in list order.
   */
  public final String newest;
  /** The annotation's free-text note, {@code null} when it carries none. */
  public final String note;

  public SpecDerivation(
      String kind,
      String source,
      String where,
      List<String> take,
      String key,
      String by,
      Map<String, String> map,
      String note) {
    this(kind, source, where, take, key, by, map, null, note);
  }

  public SpecDerivation(
      String kind,
      String source,
      String where,
      List<String> take,
      String key,
      String by,
      Map<String, String> map,
      String newest,
      String note) {
    this.kind = kind;
    this.source = source;
    this.where = where;
    this.take = take;
    this.key = key;
    this.by = by;
    this.map = map;
    this.newest = newest;
    this.note = note;
  }

  static SpecDerivation from(LinkArguments a) {
    return new SpecDerivation(
        SpecAnnotations.stripEnumPrefix(a.str("kind", "copy")),
        a.str("source", ""),
        a.optString("where"),
        a.stringList("take"),
        a.optString("key"),
        a.optString("by"),
        a.stringMap("map"),
        a.optString("newest"),
        a.optString("note"));
  }

  /** Reads the arguments of a {@code DerivedFrom} (annotation or qualifier). */
  public static SpecDerivation fromArguments(Map<String, Object> arguments) {
    return from(new LinkArguments(arguments));
  }

  /** The canonical JSON form, absent parts left out. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("kind", kind);
    out.put("source", source);
    if (where != null) {
      out.put("where", where);
    }
    out.put("take", LinkArguments.stringsJson(take));
    if (key != null) {
      out.put("key", key);
    }
    if (by != null) {
      out.put("by", by);
    }
    out.put("map", LinkArguments.stringMapJson(map));
    if (newest != null) {
      out.put("newest", newest);
    }
    if (note != null) {
      out.put("note", note);
    }
    return out;
  }

  /**
   * Compares two version strings as {@code DerivedFrom.lookup(newest:)} orders
   * rows: split at {@code .}, {@code -} and {@code +}; two numeric parts
   * compare as numbers, any other pair as text; a version that is a prefix of
   * the other is the lower ({@code 1.2} before {@code 1.2.1}), and an empty
   * value is lower than any other. Answers a negative number, zero or a
   * positive number.
   */
  public static int compareVersions(String a, String b) {
    String x = a.strip();
    String y = b.strip();
    if (x.isEmpty() || y.isEmpty()) {
      return (x.isEmpty() ? 0 : 1) - (y.isEmpty() ? 0 : 1);
    }
    String[] pa = x.split("[.\\-+]", -1);
    String[] pb = y.split("[.\\-+]", -1);
    for (int i = 0; i < pa.length && i < pb.length; i++) {
      Long na = versionNumber(pa[i]);
      Long nb = versionNumber(pb[i]);
      int c = na != null && nb != null ? Long.compare(na, nb) : pa[i].compareTo(pb[i]);
      if (c != 0) {
        return c;
      }
    }
    return Integer.compare(pa.length, pb.length);
  }

  /**
   * A version part read as a decimal integer (surrounding blanks ignored, an
   * optional sign, ASCII digits, 64 bits), as Dart's {@code int.tryParse}
   * reads it; {@code null} otherwise.
   */
  private static Long versionNumber(String part) {
    String s = part.strip();
    int start = !s.isEmpty() && (s.charAt(0) == '+' || s.charAt(0) == '-') ? 1 : 0;
    if (start == s.length()) {
      return null;
    }
    for (int i = start; i < s.length(); i++) {
      char ch = s.charAt(i);
      if (ch < '0' || ch > '9') {
        return null;
      }
    }
    try {
      return Long.parseLong(s);
    } catch (NumberFormatException e) {
      return null;
    }
  }
}
