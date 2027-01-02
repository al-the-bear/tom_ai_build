package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** Their item taken under a new id ({@link SpecThreeWayReport#renamed}). */
public final class SpecThreeWayRename {
  /** The id both sides gave their (different) items. */
  public final String from;

  /** The id their item has in the merged document. */
  public final String to;

  /** Its path in the merged document. */
  public final String path;

  /** Creates a rename. */
  public SpecThreeWayRename(String from, String to, String path) {
    this.from = from;
    this.to = to;
    this.path = path;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("from", from);
    out.put("to", to);
    out.put("path", path);
    return out;
  }
}
