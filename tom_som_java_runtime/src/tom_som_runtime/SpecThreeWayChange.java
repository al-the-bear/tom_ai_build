package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/**
 * A value or item a three-way merge took: from which side ({@code ours}, {@code theirs}, or
 * {@code both} alike) and how ({@code added}, {@code removed}, {@code changed}, {@code moved}).
 */
public final class SpecThreeWayChange {
  /** Its path in the merged document (a removed item: in the base). */
  public final String path;

  /**
   * The form field, {@code headline}, {@code codeSpec}, {@code units} or {@code changes}, or null
   * for a content value or an item.
   */
  public final String field;

  /** {@code ours}, {@code theirs} or {@code both}. */
  public final String from;

  /** {@code added}, {@code removed}, {@code changed} or {@code moved}. */
  public final String kind;

  /** Creates an entry. */
  public SpecThreeWayChange(String path, String field, String from, String kind) {
    this.path = path;
    this.field = field;
    this.from = from;
    this.kind = kind;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("path", path);
    out.put("field", field);
    out.put("from", from);
    out.put("kind", kind);
    return out;
  }
}
