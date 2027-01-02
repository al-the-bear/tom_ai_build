package tom_som_runtime;

import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * A mark a decision left as it is, and why: a release change mark ({@code changeMark}, SOM
 * §11.9.3), which a review never decides.
 */
public final class SpecMarkSkip {
  /** The mark's {@code M-<n>} id. */
  public final String id;

  /** The value's document path. */
  public final String path;

  /** The form field, or null for content. */
  public final String field;

  /** The 0-based line of the mark within its value. */
  public final int line;

  /** The mark's kind. */
  public final SpecMarkKind markKind;

  /** The change items its token names. */
  public final List<String> changeItems;

  /** The mark as written, its tokens included. */
  public final String markup;

  /** Why it was left: {@code changeMark}. */
  public final String reason;

  /** Creates a skip with the reason {@code changeMark}. */
  public SpecMarkSkip(
      String id,
      String path,
      String field,
      int line,
      SpecMarkKind markKind,
      List<String> changeItems,
      String markup) {
    this(id, path, field, line, markKind, changeItems, markup, "changeMark");
  }

  /** Creates a skip. */
  public SpecMarkSkip(
      String id,
      String path,
      String field,
      int line,
      SpecMarkKind markKind,
      List<String> changeItems,
      String markup,
      String reason) {
    this.id = id;
    this.path = path;
    this.field = field;
    this.line = line;
    this.markKind = markKind;
    this.changeItems = Collections.unmodifiableList(new ArrayList<>(changeItems));
    this.markup = markup;
    this.reason = reason;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("id", id);
    out.put("path", path);
    out.put("field", field);
    out.put("line", line);
    out.put("markKind", markKind.value);
    out.put("changeItems", new ArrayList<Object>(changeItems));
    out.put("markup", markup);
    out.put("reason", reason);
    return out;
  }
}
