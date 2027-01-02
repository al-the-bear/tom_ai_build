package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** A whole {@link SpecChangeSet#applyChangeSetOps} call refused: no release ({@code prmInvalid}). */
public final class SpecChangeSetError extends RuntimeException {
  private static final long serialVersionUID = 1L;

  /** The code of the refusal, always {@code prmInvalid}. */
  public final String code = "prmInvalid";

  /** The refusal with {@code message}. */
  public SpecChangeSetError(String message) {
    super(message);
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("code", code);
    out.put("message", getMessage());
    return out;
  }

  @Override
  public String toString() {
    return "prmInvalid: " + getMessage();
  }
}
