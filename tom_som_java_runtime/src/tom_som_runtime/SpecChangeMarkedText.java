package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/**
 * A value written as release change marks ({@link SpecReviewAnnotations#changeMarkText}, SOM
 * §11.9.3).
 */
public final class SpecChangeMarkedText {
  /** The value as written (the current value when nothing changed or the write was refused). */
  public final String text;

  /** Whether accepting the marks gives exactly the new text and rejecting them the round original. */
  public final boolean exact;

  /** Whether the value changed. */
  public final boolean changed;

  /**
   * The markup of the reviewer's proposal the write would have touched, when it was refused;
   * null otherwise.
   */
  public final String refusedMark;

  /** Creates a result that was not refused. */
  public SpecChangeMarkedText(String text, boolean exact, boolean changed) {
    this(text, exact, changed, null);
  }

  /** Creates a result; {@code refusedMark} null when the write was not refused. */
  public SpecChangeMarkedText(String text, boolean exact, boolean changed, String refusedMark) {
    this.text = text;
    this.exact = exact;
    this.changed = changed;
    this.refusedMark = refusedMark;
  }

  /** Whether the write was refused ({@link #refusedMark}). */
  public boolean refused() {
    return refusedMark != null;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("text", text);
    out.put("exact", exact);
    out.put("changed", changed);
    out.put("refusedMark", refusedMark);
    return out;
  }
}
