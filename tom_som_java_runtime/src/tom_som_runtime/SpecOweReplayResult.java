package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** What {@link SpecReplay#oweReplay} records. */
public final class SpecOweReplayResult {
  /** The release document with the owed replay recorded; unchanged when it was owed already. */
  public final SpecDocument prm;
  /** The version owed a replay. */
  public final String version;
  /** The entry's id ({@code OWEREP-OWED-<n>}): the new one, or the one recording the debt already. */
  public final String entry;
  /** Whether the debt was recorded already: nothing new written. */
  public final boolean alreadyOwed;

  /** A view of the given values. */
  public SpecOweReplayResult(SpecDocument prm, String version, String entry, boolean alreadyOwed) {
    this.prm = prm;
    this.version = version;
    this.entry = entry;
    this.alreadyOwed = alreadyOwed;
  }

  /** The canonical JSON form (without the document). */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("version", version);
    out.put("entry", entry);
    out.put("alreadyOwed", alreadyOwed);
    return out;
  }
}
