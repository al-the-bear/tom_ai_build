package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** What a major planned and did not deliver. */
public final class SpecNotDelivered {
  /**
   * Change items {@code taken} or later whose delivery record does not say delivered: {@code
   * {item, title, status, recorded}}.
   */
  public final List<Map<String, Object>> items;
  /** Features switched off and delivered by no release: {@code {feature, release, dependency}}. */
  public final List<Map<String, Object>> switchedOff;
  /** Stages planned and delivered by no release. */
  public final List<String> stages;

  /** A view of the given values. */
  public SpecNotDelivered(
      List<Map<String, Object>> items, List<Map<String, Object>> switchedOff, List<String> stages) {
    this.items = List.copyOf(items);
    this.switchedOff = List.copyOf(switchedOff);
    this.stages = List.copyOf(stages);
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("items", new ArrayList<>(items));
    out.put("switchedOff", new ArrayList<>(switchedOff));
    out.put("stages", new ArrayList<>(stages));
    return out;
  }
}
