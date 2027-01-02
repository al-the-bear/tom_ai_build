package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/**
 * A feature switched off after a late slip ({@code SWOFEA}).
 *
 * <p>A view {@link SpecRelease#read} answers: every value as written, {@code null}
 * when absent.
 */
public final class SpecSwitchedOffFeature {
  /** The item's path. */
  public final String path;
  /** The item's effective section id. */
  public final String id;
  /** The feature switched off. */
  public final String feature;
  /** The dependency change that slipped. */
  public final String dependency;

  /** A view of the given values. */
  public SpecSwitchedOffFeature(String path, String id, String feature, String dependency) {
    this.path = path;
    this.id = id;
    this.feature = feature;
    this.dependency = dependency;
  }

  /** The canonical JSON form the corpus compares (every key, {@code null} when absent). */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("path", path);
    out.put("id", id);
    out.put("feature", feature);
    out.put("dependency", dependency);
    return out;
  }
}
