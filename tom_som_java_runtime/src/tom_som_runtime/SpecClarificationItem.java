package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** An item that holds clarifications ({@link SpecMajorBaseline#clarificationWorklist}). */
public final class SpecClarificationItem {
  /** The document's name. */
  public final String document;

  /** The item's path (the root's segment for a facet directly under the root). */
  public final String path;

  /** The item's section id. */
  public final String sectionId;

  /** Its headline, null when it has none. */
  public final String headline;

  /** Its main text: its own form's values, or {@code content} for a text. */
  public final Map<String, String> mainText;

  /** Its clarifications, in document order. */
  public final List<SpecClarification> clarifications;

  /**
   * The clarifications that overlap (same item, same {@code when}), by section id; each group
   * has two or more.
   */
  public final List<List<String>> overlaps;

  /** An item. */
  public SpecClarificationItem(
      String document,
      String path,
      String sectionId,
      String headline,
      Map<String, String> mainText,
      List<SpecClarification> clarifications,
      List<List<String>> overlaps) {
    this.document = document;
    this.path = path;
    this.sectionId = sectionId;
    this.headline = headline;
    this.mainText = mainText;
    this.clarifications = List.copyOf(clarifications);
    this.overlaps = List.copyOf(overlaps);
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("document", document);
    out.put("path", path);
    out.put("sectionId", sectionId);
    out.put("headline", headline);
    out.put("mainText", new LinkedHashMap<String, Object>(mainText));
    List<Object> cs = new ArrayList<>();
    for (SpecClarification c : clarifications) {
      cs.add(c.toJson());
    }
    out.put("clarifications", cs);
    List<Object> os = new ArrayList<>();
    for (List<String> g : overlaps) {
      os.add(new ArrayList<Object>(g));
    }
    out.put("overlaps", os);
    return out;
  }
}
