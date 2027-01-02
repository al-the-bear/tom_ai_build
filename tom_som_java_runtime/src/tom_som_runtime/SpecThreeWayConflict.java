package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** One conflict of a three-way merge, written as the conflict block {@link #id}. */
public final class SpecThreeWayConflict {
  /** The block's id, {@code X-<n>}. */
  public final String id;

  /**
   * The block's topic: {@code Conflicting changes}, {@code Value changed}, {@code Item removed},
   * {@code Item moved} or {@code Headline changed}.
   */
  public final String topic;

  /** The value's path (a structural conflict: the item's). */
  public final String path;

  /** The form field, {@code codeSpec} or {@code units}, or null. */
  public final String field;

  /** The unit's index among the value's paragraphs; null for a whole value. */
  public final Integer paragraph;

  /** The base's text, as the block names it. */
  public final String base;

  /** Our text, as the block names it. */
  public final String ours;

  /** Their text, as the block names it. */
  public final String theirs;

  /** Creates an entry. */
  public SpecThreeWayConflict(
      String id,
      String topic,
      String path,
      String field,
      Integer paragraph,
      String base,
      String ours,
      String theirs) {
    this.id = id;
    this.topic = topic;
    this.path = path;
    this.field = field;
    this.paragraph = paragraph;
    this.base = base;
    this.ours = ours;
    this.theirs = theirs;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("id", id);
    out.put("topic", topic);
    out.put("path", path);
    out.put("field", field);
    out.put("paragraph", paragraph);
    out.put("base", base);
    out.put("ours", ours);
    out.put("theirs", theirs);
    return out;
  }
}
