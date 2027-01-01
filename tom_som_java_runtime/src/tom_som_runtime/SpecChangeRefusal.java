package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** A write of a release refused; nothing was written (SOM §11.9.3). */
public final class SpecChangeRefusal extends RuntimeException {
  private static final long serialVersionUID = 1L;

  /** Why. */
  public final SpecChangeRefusalCode code;

  /** The value's document path, or null. */
  public final String path;

  /** The value's field (a form field or the headline), or null. */
  public final String field;

  /** A refusal without a place. */
  public SpecChangeRefusal(SpecChangeRefusalCode code, String message) {
    this(code, message, null, null);
  }

  /** A refusal at {@code path} / {@code field} (either may be null). */
  public SpecChangeRefusal(SpecChangeRefusalCode code, String message, String path, String field) {
    super(message);
    this.code = code;
    this.path = path;
    this.field = field;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("code", code.value);
    out.put("path", path);
    out.put("field", field);
    out.put("message", getMessage());
    return out;
  }

  @Override
  public String toString() {
    return "SpecChangeRefusal(" + code.value + "): " + getMessage();
  }
}
