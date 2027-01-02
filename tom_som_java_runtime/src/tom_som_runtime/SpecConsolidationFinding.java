package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** One finding of a consolidation. */
public final class SpecConsolidationFinding {
  /** Why. */
  public final SpecConsolidationFindingCode code;
  /** The release it concerns ({@code <product>@<version>}). */
  public final String release;
  /** Its release document's name. */
  public final String document;
  /** What it concerns: an item, a feature, a version; or null. */
  public final String concerns;
  /** In words. */
  public final String message;

  /** A finding of the given values ({@code concerns} may be null). */
  public SpecConsolidationFinding(
      SpecConsolidationFindingCode code,
      String release,
      String document,
      String message,
      String concerns) {
    this.code = code;
    this.release = release;
    this.document = document;
    this.message = message;
    this.concerns = concerns;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("code", code.value);
    out.put("release", release);
    out.put("document", document);
    out.put("concerns", concerns);
    out.put("message", message);
    return out;
  }
}
