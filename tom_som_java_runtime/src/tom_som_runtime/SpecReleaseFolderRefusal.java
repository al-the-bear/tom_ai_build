package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** A release folder {@link SpecReleaseFolder#createReleaseFolder} does not create. */
public final class SpecReleaseFolderRefusal extends RuntimeException {
  private static final long serialVersionUID = 1L;

  /** Why. */
  public final SpecReleaseFolderRefusalCode code;
  /** What it concerns, when one thing: a version, a release document's name, a document's name. */
  public final String concerns;
  /** The refusal of the base's document set, for {@code baseDocuments}; else null. */
  public final transient Map<String, Object> set;

  /** A refusal with {@code concerns} and {@code set} (either may be null). */
  public SpecReleaseFolderRefusal(
      SpecReleaseFolderRefusalCode code, String message, String concerns, Map<String, Object> set) {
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
    return "SpecReleaseFolderRefusal(" + code.value + "): " + getMessage();
  }
}
