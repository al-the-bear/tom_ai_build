package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** A refused take-in ({@link SpecTakeIn#takeIn}): nothing is written. */
public final class SpecTakeInRefusal extends RuntimeException {
  private static final long serialVersionUID = 1L;

  /** Why. */
  public final SpecTakeInRefusalCode code;

  /** Creates a refusal. */
  public SpecTakeInRefusal(SpecTakeInRefusalCode code, String message) {
    super(message);
    this.code = code;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("code", code.value);
    out.put("message", getMessage());
    return out;
  }

  @Override
  public String toString() {
    return code.value + ": " + getMessage();
  }
}
