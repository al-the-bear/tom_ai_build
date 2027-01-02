package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** One finding of {@link SpecImpactSet#impactSet}: the set is not written while there is one. */
public final class SpecImpactFinding {
  /** What. */
  public final SpecImpactFindingCode code;

  /** The path it concerns, null for the file as a whole. */
  public final String path;

  /** The change items it concerns. */
  public final List<String> changeItems;

  /** What is wrong, in words. */
  public final String message;

  /** A finding. */
  public SpecImpactFinding(
      SpecImpactFindingCode code, String path, List<String> changeItems, String message) {
    this.code = code;
    this.path = path;
    this.changeItems = List.copyOf(changeItems);
    this.message = message;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("code", code.value);
    out.put("path", path);
    out.put("changeItems", changeItems);
    out.put("message", message);
    return out;
  }
}
