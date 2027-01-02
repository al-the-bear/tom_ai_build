package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** A refused baseline ({@link SpecMajorBaseline#majorBaseline}): nothing is written. */
public final class SpecMajorBaselineRefusal extends RuntimeException {
  private static final long serialVersionUID = 1L;

  /** Why. */
  public final SpecMajorBaselineRefusalCode code;

  /** What it concerns, when one thing: a version; null otherwise. */
  public final String concerns;

  /** With {@code unreachableRevision}: every entry that is not reachable. */
  public final transient List<SpecDroppedRevision> entries;

  /** A refusal; {@code concerns} may be null, {@code entries} empty. */
  public SpecMajorBaselineRefusal(
      SpecMajorBaselineRefusalCode code,
      String message,
      String concerns,
      List<SpecDroppedRevision> entries) {
    super(message);
    this.code = code;
    this.concerns = concerns;
    this.entries = List.copyOf(entries);
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("code", code.value);
    out.put("concerns", concerns);
    out.put("message", getMessage());
    List<Object> es = new ArrayList<>();
    for (SpecDroppedRevision e : entries) {
      es.add(e.toJson());
    }
    out.put("entries", es);
    return out;
  }

  @Override
  public String toString() {
    return code.value + ": " + getMessage();
  }
}
