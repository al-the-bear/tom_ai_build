package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** One change item of the major: {@code <version>:CHI-ITEM-<n>}, at its original release. */
public final class SpecConsolidatedItem {
  /** {@code <version>:CHI-ITEM-<n>}. */
  public final String item;
  /** The version of the release whose change set holds it. */
  public final String release;
  /** Its title as that change set holds it (null when its release was not given). */
  public final String title;
  /** Its status as that change set holds it (null when its release was not given). */
  public final String status;
  /** Whether a delivery record says it was delivered, itself or by a replay. */
  public final boolean delivered;
  /** The releases that delivered it, in version order. */
  public final List<String> deliveredIn;
  /** The lines ({@code <major>.<minor>}) it was delivered on, in version order. */
  public final List<String> lines;
  /** The items replaying it, in version order. */
  public final List<String> replayedBy;
  /** The item it replays, for a replay; else null. */
  public final String replaces;

  /** A view of the given values. */
  public SpecConsolidatedItem(
      String item,
      String release,
      String title,
      String status,
      boolean delivered,
      List<String> deliveredIn,
      List<String> lines,
      List<String> replayedBy,
      String replaces) {
    this.item = item;
    this.release = release;
    this.title = title;
    this.status = status;
    this.delivered = delivered;
    this.deliveredIn = List.copyOf(deliveredIn);
    this.lines = List.copyOf(lines);
    this.replayedBy = List.copyOf(replayedBy);
    this.replaces = replaces;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("item", item);
    out.put("release", release);
    out.put("title", title);
    out.put("status", status);
    out.put("replaces", replaces);
    out.put("delivered", delivered);
    out.put("deliveredIn", new ArrayList<>(deliveredIn));
    out.put("lines", new ArrayList<>(lines));
    out.put("replayedBy", new ArrayList<>(replayedBy));
    return out;
  }
}
