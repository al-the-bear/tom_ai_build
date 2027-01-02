package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * What {@link SpecReplay#replay} sets up: the new patch release folder, its {@code PRM} holding
 * the replayed items and the version in its {@code replays}.
 */
public final class SpecReplayResult {
  /** The new release folder; its {@code prm} holds the change set and the {@code replays} entry. */
  public final SpecReleaseFolder folder;
  /** The version replayed. */
  public final String replayed;
  /** The items set up, in the replayed release's order. */
  public final List<SpecReplayedItem> items;

  /** A view of the given values. */
  public SpecReplayResult(SpecReleaseFolder folder, String replayed, List<SpecReplayedItem> items) {
    this.folder = folder;
    this.replayed = replayed;
    this.items = List.copyOf(items);
  }

  /** The canonical JSON form (without the documents). */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("folder", folder.toJson());
    out.put("replayed", replayed);
    List<Object> is = new ArrayList<>();
    for (SpecReplayedItem i : items) {
      is.add(i.toJson());
    }
    out.put("items", is);
    return out;
  }
}
