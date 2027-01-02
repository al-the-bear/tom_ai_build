package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** Reports {@link SpecChangeReport#read} or {@link SpecSectionHistory#sectionHistory} does not take. */
public final class SpecSectionHistoryRefusal extends RuntimeException {
  private static final long serialVersionUID = 1L;

  /** Why. */
  public final SpecSectionHistoryRefusalCode code;

  /** The report it concerns (its name), when one. */
  public final String concerns;

  /** A refusal. */
  public SpecSectionHistoryRefusal(
      SpecSectionHistoryRefusalCode code, String message, String concerns) {
    super(message);
    this.code = code;
    this.concerns = concerns;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("code", code.value);
    out.put("concerns", concerns);
    out.put("message", getMessage());
    return out;
  }

  @Override
  public String toString() {
    return "SpecSectionHistoryRefusal(" + code.value + "): " + getMessage();
  }
}
