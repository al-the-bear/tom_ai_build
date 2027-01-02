package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** One item set up by a replay ({@link SpecReplay#replay}). */
public final class SpecReplayedItem {
  /** The new item's id in the replay's change set. */
  public final String item;
  /** The item it replays, {@code <version>:CHI-ITEM-<n>}. */
  public final String replaces;
  /** Its title, copied; or null. */
  public final String title;
  /** Its category, copied; or null. */
  public final String category;

  /** A view of the given values. */
  public SpecReplayedItem(String item, String replaces, String title, String category) {
    this.item = item;
    this.replaces = replaces;
    this.title = title;
    this.category = category;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("item", item);
    out.put("replaces", replaces);
    out.put("title", title);
    out.put("category", category);
    return out;
  }
}
