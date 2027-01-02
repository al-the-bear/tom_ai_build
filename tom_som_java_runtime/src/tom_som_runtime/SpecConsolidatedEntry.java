package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** What delivered one feature, requirement or stage. */
public final class SpecConsolidatedEntry {
  /** Its id ({@code FPE-ITEM-1}, {@code FRE-REQU-2}, {@code STAGE-STAG-1}). */
  public final String id;
  /** The version of the release that delivered it first, or null. */
  public final String deliveredBy;
  /** Every release that delivered it, in version order. */
  public final List<String> deliveredIn;
  /** The releases that switched it off (features only), in version order. */
  public final List<String> switchedOffIn;
  /** Whether the major plans it: declared by the newest Blueprint or named by a change item. */
  public final boolean planned;

  /** A view of the given values ({@code null} lists: none). */
  public SpecConsolidatedEntry(
      String id,
      String deliveredBy,
      List<String> deliveredIn,
      List<String> switchedOffIn,
      boolean planned) {
    this.id = id;
    this.deliveredBy = deliveredBy;
    this.deliveredIn = deliveredIn == null ? List.of() : List.copyOf(deliveredIn);
    this.switchedOffIn = switchedOffIn == null ? List.of() : List.copyOf(switchedOffIn);
    this.planned = planned;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("id", id);
    out.put("deliveredBy", deliveredBy);
    out.put("deliveredIn", new ArrayList<>(deliveredIn));
    out.put("switchedOffIn", new ArrayList<>(switchedOffIn));
    out.put("planned", planned);
    return out;
  }
}
