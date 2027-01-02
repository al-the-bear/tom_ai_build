package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** A refused replay: nothing is written. */
public final class SpecReplayRefusal extends RuntimeException {
  private static final long serialVersionUID = 1L;

  /** Why. */
  public final SpecReplayRefusalCode code;
  /** What it concerns, when one thing: a version, a change item; else null. */
  public final String concerns;

  /** A refusal with {@code concerns} (may be null). */
  public SpecReplayRefusal(SpecReplayRefusalCode code, String message, String concerns) {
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
    return code.value + ": " + getMessage();
  }
}
