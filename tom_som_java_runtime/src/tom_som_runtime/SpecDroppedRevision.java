package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** A revision entry {@link SpecMajorBaseline#majorBaseline} drops. */
public final class SpecDroppedRevision {
  /** The document's name (its file name). */
  public final String document;

  /** The entry's path. */
  public final String path;

  /** The entry's section id. */
  public final String id;

  /** Its version, as written; null when absent. */
  public final String version;

  /** Its date, as written; null when absent. */
  public final String date;

  /** Its revision ({@code changeId}), as written; null when absent. */
  public final String changeId;

  /** Whether its revision is reachable at the previous major's tag. */
  public final boolean reachable;

  /** An entry. */
  public SpecDroppedRevision(
      String document,
      String path,
      String id,
      String version,
      String date,
      String changeId,
      boolean reachable) {
    this.document = document;
    this.path = path;
    this.id = id;
    this.version = version;
    this.date = date;
    this.changeId = changeId;
    this.reachable = reachable;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("document", document);
    out.put("path", path);
    out.put("id", id);
    out.put("version", version);
    out.put("date", date);
    out.put("changeId", changeId);
    out.put("reachable", reachable);
    return out;
  }
}
