package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** Two sides {@link SpecDiff#specDiff} does not compare. */
public final class SpecDiffRefusal extends RuntimeException {
  private static final long serialVersionUID = 1L;

  /** Why. */
  public final SpecDiffRefusalCode code;

  /** The refusal of the document set ({@link SpecDocumentSetError#toJson}), or null. */
  public final transient Map<String, Object> set;

  /** Creates a refusal. */
  public SpecDiffRefusal(SpecDiffRefusalCode code, String message, Map<String, Object> set) {
    super(message);
    this.code = code;
    this.set = set;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("code", code.value);
    out.put("set", set);
    out.put("message", getMessage());
    return out;
  }

  @Override
  public String toString() {
    return "SpecDiffRefusal(" + code.value + "): " + getMessage();
  }
}
