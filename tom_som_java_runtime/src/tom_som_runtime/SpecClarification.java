package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** One clarification: a criterion or example with an {@code origin}. */
public final class SpecClarification {
  /** Its path. */
  public final String path;

  /** Its section id. */
  public final String sectionId;

  /** What it is: {@code criterion}, {@code example}, else its list's stem. */
  public final String kind;

  /** Its origin, {@code <version>:CHI-ITEM-<n>}. */
  public final String origin;

  /** Its form's values, by field (origin included). */
  public final Map<String, String> fields;

  /** The tests mapped to it. */
  public final List<String> tests;

  /** A clarification. */
  public SpecClarification(
      String path,
      String sectionId,
      String kind,
      String origin,
      Map<String, String> fields,
      List<String> tests) {
    this.path = path;
    this.sectionId = sectionId;
    this.kind = kind;
    this.origin = origin;
    this.fields = fields;
    this.tests = List.copyOf(tests);
  }

  /** The canonical JSON form, as the worklist holds it. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("sectionId", sectionId);
    out.put("path", path);
    out.put("kind", kind);
    out.put("origin", origin);
    out.put("fields", new LinkedHashMap<String, Object>(fields));
    out.put("tests", tests);
    out.put("decision", "fold");
    out.put("reason", "");
    return out;
  }
}
