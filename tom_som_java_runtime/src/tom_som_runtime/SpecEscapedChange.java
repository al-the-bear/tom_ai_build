package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** One change from the base that no round report covers ({@code escapedChange}). */
public final class SpecEscapedChange {
  /** The change, as the base-to-release report lists it. */
  public final SpecRoundChange change;

  /** A finding. */
  public SpecEscapedChange(SpecRoundChange change) {
    this.change = change;
  }

  /** The finding's message. */
  public String message() {
    SpecVersionChange c = change.change;
    return "the "
        + c.kind.value
        + " "
        + c.what.value
        + " at "
        + c.path
        + (c.field == null ? "" : " (" + c.field + ")")
        + " in "
        + change.document
        + " is in no round report";
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    SpecVersionChange c = change.change;
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("code", "escapedChange");
    out.put("document", change.document);
    out.put("path", c.path);
    out.put("field", c.field);
    out.put("kind", c.kind.value);
    out.put("what", c.what.value);
    out.put("message", message());
    return out;
  }
}
