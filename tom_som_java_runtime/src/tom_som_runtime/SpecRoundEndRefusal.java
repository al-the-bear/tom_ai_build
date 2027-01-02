package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** A round {@link SpecRoundEnd#roundEnd} does not end; nothing is answered. */
public final class SpecRoundEndRefusal extends RuntimeException {
  private static final long serialVersionUID = 1L;

  /** Why. */
  public final SpecRoundEndRefusalCode code;

  /** What it concerns, when one thing (a release's label). */
  public final String concerns;

  /** The refusal of a document set, for {@code fromDocuments} and {@code toDocuments}. */
  public final transient Map<String, Object> set;

  /** A refusal. */
  public SpecRoundEndRefusal(
      SpecRoundEndRefusalCode code, String message, String concerns, Map<String, Object> set) {
    super(message);
    this.code = code;
    this.concerns = concerns;
    this.set = set;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("code", code.value);
    out.put("concerns", concerns);
    out.put("set", set);
    out.put("message", getMessage());
    return out;
  }

  @Override
  public String toString() {
    return "SpecRoundEndRefusal(" + code.value + "): " + getMessage();
  }
}
