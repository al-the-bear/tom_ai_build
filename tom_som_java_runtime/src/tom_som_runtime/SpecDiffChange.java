package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** One change of the diff ({@link SpecDiff}). */
public final class SpecDiffChange {
  /** The place: a value's path, an item's path (its later one for a move). */
  public final String path;

  /** What happened. */
  public final SpecDiffChangeKind kind;

  /**
   * A form field's name; {@code @headline}, {@code @codeSpec}, {@code @units}, {@code @sectionId};
   * for an embedded value {@code #<key><pointer>} (or the pointer alone); null otherwise.
   */
  public final String field;

  /** For a move: the earlier path. */
  public final String from;

  /** For a move: the later path. */
  public final String to;

  /** The value before (null when added): a text, or for an embedded value any JSON value. */
  public final Object oldValue;

  /** The value after (null when removed). */
  public final Object newValue;

  /** For a changed text: the later text with its differences marked. */
  public final String textDiff;

  /** The heading change ids of the section the change belongs to; null when it holds none. */
  public final List<String> changeIds;

  /** The section the change belongs to (its group in the report). */
  public final String section;

  /** Creates a change. */
  public SpecDiffChange(
      String path,
      SpecDiffChangeKind kind,
      String section,
      String field,
      String from,
      String to,
      Object oldValue,
      Object newValue,
      String textDiff,
      List<String> changeIds) {
    this.path = path;
    this.kind = kind;
    this.section = section;
    this.field = field;
    this.from = from;
    this.to = to;
    this.oldValue = oldValue;
    this.newValue = newValue;
    this.textDiff = textDiff;
    this.changeIds = changeIds == null ? null : List.copyOf(changeIds);
  }

  /** The canonical JSON form: {@code path} and {@code kind}, then each other key with a value. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("path", path);
    out.put("kind", kind.value);
    if (field != null) {
      out.put("field", field);
    }
    if (from != null) {
      out.put("from", from);
    }
    if (to != null) {
      out.put("to", to);
    }
    if (oldValue != null) {
      out.put("old", oldValue);
    }
    if (newValue != null) {
      out.put("new", newValue);
    }
    if (textDiff != null) {
      out.put("textDiff", textDiff);
    }
    if (changeIds != null) {
      out.put("changeIds", changeIds);
    }
    return out;
  }
}
