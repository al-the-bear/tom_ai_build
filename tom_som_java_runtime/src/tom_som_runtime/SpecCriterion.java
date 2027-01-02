package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** One criterion or example of a document set ({@link SpecDefectTools#specCriteria}). */
public final class SpecCriterion {
  /** The document's name. */
  public final String document;

  /** The entry's path. */
  public final String path;

  /** The entry's section id. */
  public final String sectionId;

  /** What it is: {@code criterion}, {@code example}, {@code testCase} or {@code scenario}. */
  public final String kind;

  /** The path of the item it belongs to (the root's segment for an entry directly under the root). */
  public final String item;

  /** The id of the item it belongs to. */
  public final String itemId;

  /** Its origin ({@code <version>:CHI-ITEM-<n>}), null when it has none. */
  public final String origin;

  /** An entry; {@code origin} may be null. */
  public SpecCriterion(
      String document,
      String path,
      String sectionId,
      String kind,
      String item,
      String itemId,
      String origin) {
    this.document = document;
    this.path = path;
    this.sectionId = sectionId;
    this.kind = kind;
    this.item = item;
    this.itemId = itemId;
    this.origin = origin;
  }

  /** Whether it is a clarification: it carries an origin. */
  public boolean isClarification() {
    return origin != null;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("document", document);
    out.put("path", path);
    out.put("sectionId", sectionId);
    out.put("kind", kind);
    out.put("item", item);
    out.put("itemId", itemId);
    out.put("origin", origin);
    return out;
  }
}
