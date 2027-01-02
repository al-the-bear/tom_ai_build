package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** A section the round changed, as it stood and as it stands. */
public final class SpecRoundSection {
  /** Its number in the report ({@code CS-<n>}), from 1. */
  public final int number;

  /** The document. */
  public final String document;

  /** The section's path (in the later version; the earlier one for a removed item). */
  public final String path;

  /** Its section-id chain. */
  public final String chain;

  /**
   * The section's own part of the document's Markdown rendition at the round start, every marker
   * as written; null when the section did not exist then.
   */
  public final String start;

  /** The same, as the section stands now; null when it was removed. */
  public final String now;

  /** The changes of the section, by their index in {@link SpecRoundEnd#changes}. */
  public final List<Integer> changes;

  /** A section. */
  public SpecRoundSection(
      int number,
      String document,
      String path,
      String chain,
      String start,
      String now,
      List<Integer> changes) {
    this.number = number;
    this.document = document;
    this.path = path;
    this.chain = chain;
    this.start = start;
    this.now = now;
    this.changes = new ArrayList<>(changes);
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
    out.put("changes", new ArrayList<Object>(changes));
    return out;
  }
}
