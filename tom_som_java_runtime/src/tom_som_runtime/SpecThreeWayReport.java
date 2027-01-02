package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** What {@link SpecThreeWayMerge#mergeThreeWay} did. */
public final class SpecThreeWayReport {
  /** The values changed on one side, or alike on both, and taken. */
  public final List<SpecThreeWayChange> merged = new ArrayList<>();

  /** The conflicts, in the order their blocks were written. */
  public final List<SpecThreeWayConflict> conflicts = new ArrayList<>();

  /** The items added (and taken). */
  public final List<SpecThreeWayChange> added = new ArrayList<>();

  /** The items removed (and taken). */
  public final List<SpecThreeWayChange> removed = new ArrayList<>();

  /** The items moved (and taken). */
  public final List<SpecThreeWayChange> moved = new ArrayList<>();

  /**
   * Their items taken under a new id: both sides added an item to one list under the same id, with
   * different content, so theirs is added beside ours, not merged into it.
   */
  public final List<SpecThreeWayRename> renamed = new ArrayList<>();

  /** An empty report. */
  public SpecThreeWayReport() {}

  private static List<Object> changes(List<SpecThreeWayChange> l) {
    List<Object> out = new ArrayList<>();
    for (SpecThreeWayChange x : l) {
      out.add(x.toJson());
    }
    return out;
  }

  /** The canonical JSON form ({@code renamed} only when there is one). */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("merged", changes(merged));
    List<Object> c = new ArrayList<>();
    for (SpecThreeWayConflict x : conflicts) {
      c.add(x.toJson());
    }
    out.put("conflicts", c);
    out.put("added", changes(added));
    out.put("removed", changes(removed));
    out.put("moved", changes(moved));
    if (!renamed.isEmpty()) {
      List<Object> r = new ArrayList<>();
      for (SpecThreeWayRename x : renamed) {
        r.add(x.toJson());
      }
      out.put("renamed", r);
    }
    return out;
  }
}
