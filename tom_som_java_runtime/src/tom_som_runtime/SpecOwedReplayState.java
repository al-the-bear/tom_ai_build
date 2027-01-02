package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** An owed replay and whether it is settled ({@link SpecReplay#owedReplayStates}). */
public final class SpecOwedReplayState {
  /** The entry recording the debt. */
  public final SpecOwedReplay owed;
  /**
   * The release documents of the product whose {@code replays} name the version (by their
   * names), in the order given; empty while it is open.
   */
  public final List<String> settledBy;

  /** A view of the given values. */
  public SpecOwedReplayState(SpecOwedReplay owed, List<String> settledBy) {
    this.owed = owed;
    this.settledBy = List.copyOf(settledBy);
  }

  /** Whether some release document of the product replays the version. */
  public boolean settled() {
    return !settledBy.isEmpty();
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("owed", owed.toJson());
    out.put("settled", settled());
    out.put("settledBy", new ArrayList<>(settledBy));
    return out;
  }
}
