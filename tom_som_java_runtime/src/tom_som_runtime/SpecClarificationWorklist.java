package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** The worklist of the clarification merge ({@link SpecMajorBaseline#clarificationWorklist}). */
public final class SpecClarificationWorklist {
  /** The change item of the major the merge is written under, null when not named. */
  public final String changeItem;

  /** The items, by document then document order. */
  public final List<SpecClarificationItem> items;

  /** A worklist; {@code changeItem} may be null. */
  public SpecClarificationWorklist(List<SpecClarificationItem> items, String changeItem) {
    this.items = List.copyOf(items);
    this.changeItem = changeItem;
  }

  /** The clarifications over every item. */
  public int clarificationCount() {
    int n = 0;
    for (SpecClarificationItem i : items) {
      n += i.clarifications.size();
    }
    return n;
  }

  /** The canonical JSON form: the worklist's data. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("format", SpecMajorBaseline.CLARIFICATION_WORKLIST_FORMAT);
    out.put("formatVersion", SpecMajorBaseline.CLARIFICATION_WORKLIST_FORMAT_VERSION);
    out.put("changeItem", changeItem);
    List<Object> is = new ArrayList<>();
    for (SpecClarificationItem i : items) {
      is.add(i.toJson());
    }
    out.put("items", is);
    return out;
  }
}
