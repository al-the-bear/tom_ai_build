package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** Input {@link SpecImpactVerdicts#read} or {@link SpecImpactSet#readImpactTestsMap} does not take. */
public final class SpecImpactSetRefusal extends RuntimeException {
  private static final long serialVersionUID = 1L;

  /** Why. */
  public final SpecImpactSetRefusalCode code;

  /** A refusal for {@code code} with {@code message}. */
  public SpecImpactSetRefusal(SpecImpactSetRefusalCode code, String message) {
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
    return "SpecImpactSetRefusal(" + code.value + "): " + getMessage();
  }
}
