package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/**
 * The decisions on one value refused: an embedded member whose decided text
 * does not read or does not pass its schema ({@link SpecEmbeddedBinding}); the
 * value is left as it was.
 */
public final class SpecMarkRefusal {
  /** The value's document path. */
  public final String path;

  /** Why: the {@link SpecEmbeddedException#code} of the refused write. */
  public final String code;

  /** The refused write's message. */
  public final String message;

  public SpecMarkRefusal(String path, String code, String message) {
    this.path = path;
    this.code = code;
    this.message = message;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("path", path);
    out.put("code", code);
    out.put("message", message);
    return out;
  }
}
