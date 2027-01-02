package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** One finding of the dependency double check ({@link SpecDepCheck#checkDependencies}). */
public final class SpecDepCheckFinding {
  /** What. */
  public final SpecDepCheckCode code;
  /** In words. */
  public final String detail;
  /** The dependency change ({@code DEP-<n>}) or interface path it concerns, or null. */
  public final String entry;
  /** The change item ({@code CHI-ITEM-<n>}) it concerns, or null. */
  public final String item;
  /** The todo (or todo file) it concerns, or null. */
  public final String todo;
  /** For {@code depBodyDrift}: who changed it ({@code ours}, {@code theirs}, {@code both}, {@code unknown}); else null. */
  public final String side;

  /** A finding; every part but {@code code} and {@code detail} may be null. */
  public SpecDepCheckFinding(
      SpecDepCheckCode code, String detail, String entry, String item, String todo, String side) {
    this.code = code;
    this.detail = detail;
    this.entry = entry;
    this.item = item;
    this.todo = todo;
    this.side = side;
  }

  /** The canonical JSON form (absent parts left out). */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("code", code.value);
    if (entry != null) {
      out.put("entry", entry);
    }
    if (item != null) {
      out.put("item", item);
    }
    if (todo != null) {
      out.put("todo", todo);
    }
    if (side != null) {
      out.put("side", side);
    }
    out.put("detail", detail);
    return out;
  }
}
