package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/**
 * One red-green run of a defect's evidence ({@code EVIRUN}).
 *
 * <p>A view {@link SpecRelease#read} answers: every value as written, {@code null}
 * when absent.
 */
public final class SpecEvidenceRun {
  /** The item's path. */
  public final String path;
  /** The item's effective section id. */
  public final String id;
  /** The side it ran on ({@code base} or {@code release}), as written. */
  public final String side;
  /** The commit it ran at. */
  public final String commit;
  /** The date of the run, as written. */
  public final String date;
  /** The result ({@code fail} or {@code pass}), as written. */
  public final String result;
  /** The path of the run's record (the form's {@code path} field). */
  public final String record;

  /** A view of the given values. */
  public SpecEvidenceRun(String path, String id, String side, String commit, String date, String result, String record) {
    this.path = path;
    this.id = id;
    this.side = side;
    this.commit = commit;
    this.date = date;
    this.result = result;
    this.record = record;
  }

  /** The canonical JSON form the corpus compares (every key, {@code null} when absent). */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("path", path);
    out.put("id", id);
    out.put("side", side);
    out.put("commit", commit);
    out.put("date", date);
    out.put("result", result);
    out.put("record", record);
    return out;
  }
}
