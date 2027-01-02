package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** One change item of the release notes ({@link SpecReleaseViews#releaseNotes}). */
public final class SpecReleaseNoteItem {
  /** Its id. */
  public final String id;

  /** Its title, as written; null when absent. */
  public final String title;

  /** Its category, as written; null when absent. */
  public final String category;

  /** Its status, as written; null when absent. */
  public final String status;

  /**
   * Whether the delivery record says it was delivered: true, false, or null when the release is
   * not released.
   */
  public final Boolean delivered;

  /** An item. */
  public SpecReleaseNoteItem(
      String id, String title, String category, String status, Boolean delivered) {
    this.id = id;
    this.title = title;
    this.category = category;
    this.status = status;
    this.delivered = delivered;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("id", id);
    out.put("title", title);
    out.put("category", category);
    out.put("status", status);
    out.put("delivered", delivered);
    return out;
  }
}
