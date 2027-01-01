package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/**
 * Another place with the same gap as a defect ({@code GAPCLO}).
 *
 * <p>A view {@link SpecRelease#read} answers: every value as written, {@code null}
 * when absent.
 */
public final class SpecGapClosure {
  /** The item's path. */
  public final String path;
  /** The item's effective section id. */
  public final String id;
  /** The place with the gap. */
  public final String place;
  /** The change item that closes it. */
  public final String closedBy;

  /** A view of the given values. */
  public SpecGapClosure(String path, String id, String place, String closedBy) {
    this.path = path;
    this.id = id;
    this.place = place;
    this.closedBy = closedBy;
  }

  /** The canonical JSON form the corpus compares (every key, {@code null} when absent). */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("path", path);
    out.put("id", id);
    out.put("place", place);
    out.put("closedBy", closedBy);
    return out;
  }
}
