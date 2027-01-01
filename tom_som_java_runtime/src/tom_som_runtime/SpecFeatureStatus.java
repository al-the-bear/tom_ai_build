package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/**
 * A feature's delivery status in the release ({@code FEDLST}).
 *
 * <p>A view {@link SpecRelease#read} answers: every value as written, {@code null}
 * when absent.
 */
public final class SpecFeatureStatus {
  /** The item's path. */
  public final String path;
  /** The item's effective section id. */
  public final String id;
  /** The feature. */
  public final String feature;
  /** Its delivery status, as written. */
  public final String status;

  /** A view of the given values. */
  public SpecFeatureStatus(String path, String id, String feature, String status) {
    this.path = path;
    this.id = id;
    this.feature = feature;
    this.status = status;
  }

  /** The canonical JSON form the corpus compares (every key, {@code null} when absent). */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("path", path);
    out.put("id", id);
    out.put("feature", feature);
    out.put("status", status);
    return out;
  }
}
