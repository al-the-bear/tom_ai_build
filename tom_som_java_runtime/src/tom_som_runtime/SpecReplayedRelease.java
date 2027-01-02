package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/**
 * A release whose change items this release replays ({@code REPREL}).
 *
 * <p>A view {@link SpecRelease#read} answers: every value as written, {@code null}
 * when absent.
 */
public final class SpecReplayedRelease {
  /** The item's path. */
  public final String path;
  /** The item's effective section id. */
  public final String id;
  /** The version of the replayed release. */
  public final String version;

  /** A view of the given values. */
  public SpecReplayedRelease(String path, String id, String version) {
    this.path = path;
    this.id = id;
    this.version = version;
  }

  /** The canonical JSON form the corpus compares (every key, {@code null} when absent). */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("path", path);
    out.put("id", id);
    out.put("version", version);
    return out;
  }
}
