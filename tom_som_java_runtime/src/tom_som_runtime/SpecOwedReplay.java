package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/**
 * A release of another line this release owes a replay of ({@code OWEREP}).
 *
 * <p>A view {@link SpecRelease#read} answers: every value as written, {@code null}
 * when absent.
 */
public final class SpecOwedReplay {
  /** The item's path. */
  public final String path;
  /** The item's effective section id. */
  public final String id;
  /** The version of the release owed. */
  public final String version;
  /** The date the replay was owed from, as written. */
  public final String date;

  /** A view of the given values. */
  public SpecOwedReplay(String path, String id, String version, String date) {
    this.path = path;
    this.id = id;
    this.version = version;
    this.date = date;
  }

  /** The canonical JSON form the corpus compares (every key, {@code null} when absent). */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("path", path);
    out.put("id", id);
    out.put("version", version);
    out.put("date", date);
    return out;
  }
}
