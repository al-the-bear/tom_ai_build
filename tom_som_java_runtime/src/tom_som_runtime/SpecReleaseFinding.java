package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** One finding of the release checks ({@link SpecReleaseChecks}). */
public final class SpecReleaseFinding {
  /** Which check found it. */
  public final SpecReleaseFindingCode code;
  /** The name of the document it is in (the {@code PRM}'s). */
  public final String document;
  /** The path it is at. */
  public final String path;
  /** What is wrong. */
  public final String message;
  /** How much it weighs. */
  public final SpecReleaseSeverity severity;
  /** The form field it is at; {@code null} when none. */
  public final String field;
  /** What it concerns (an id, a path, another document); {@code null} when nothing. */
  public final String concerns;

  /** A finding; {@code severity} {@code null} reads {@link SpecReleaseSeverity#FINDING}. */
  public SpecReleaseFinding(
      SpecReleaseFindingCode code,
      String document,
      String path,
      String message,
      SpecReleaseSeverity severity,
      String field,
      String concerns) {
    this.code = code;
    this.document = document;
    this.path = path;
    this.message = message;
    this.severity = severity == null ? SpecReleaseSeverity.FINDING : severity;
    this.field = field;
    this.concerns = concerns;
  }

  /** Whether it is an info entry. */
  public boolean isInfo() {
    return severity == SpecReleaseSeverity.INFO;
  }

  /** The canonical JSON form the corpus compares. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("code", code.value);
    out.put("severity", severity.value);
    out.put("document", document);
    out.put("path", path);
    out.put("field", field);
    out.put("concerns", concerns);
    out.put("message", message);
    return out;
  }

  @Override
  public String toString() {
    return "["
        + code.value
        + (isInfo() ? " info" : "")
        + "] "
        + path
        + (field == null ? "" : " " + field)
        + (concerns == null ? "" : " (" + concerns + ")")
        + ": "
        + message;
  }
}
