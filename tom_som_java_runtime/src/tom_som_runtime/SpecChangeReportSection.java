package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** One changed section of a change report ({@code CS-<n>}). */
public final class SpecChangeReportSection {
  /** Its number in the report. */
  public final int number;

  /** The document. */
  public final String document;

  /** The section's path (the earlier one for a removed item). */
  public final String path;

  /** Its section-id chain. */
  public final String chain;

  /** Its part of the rendition at the round start; null when it did not exist then. */
  public final String start;

  /** The same as it stood at the round's end; null when it was removed. */
  public final String now;

  /** A section. */
  public SpecChangeReportSection(
      int number, String document, String path, String chain, String start, String now) {
    this.number = number;
    this.document = document;
    this.path = path;
    this.chain = chain;
    this.start = start;
    this.now = now;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("number", number);
    out.put("document", document);
    out.put("path", path);
    out.put("chain", chain);
    out.put("start", start);
    out.put("now", now);
    return out;
  }
}
