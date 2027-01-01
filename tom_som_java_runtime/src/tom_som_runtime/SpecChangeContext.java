package tom_som_runtime;

import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * What a release write is attributed to: the active change items, and the author and time of its
 * attribution tokens (SOM §11.9.3).
 */
public final class SpecChangeContext {
  /** The change items the write serves, as named. */
  public final List<String> changeItems;

  /** The review member the marks are attributed to, or null. */
  public final String author;

  /** The change time the marks record, or null (the writer's clock). */
  public final String at;

  /** A context for {@code changeItems} with no author and no fixed time. */
  public SpecChangeContext(List<String> changeItems) {
    this(changeItems, null, null);
  }

  /** A context; {@code author} and {@code at} may be null. */
  public SpecChangeContext(List<String> changeItems, String author, String at) {
    this.changeItems = Collections.unmodifiableList(new ArrayList<>(changeItems));
    this.author = author;
    this.at = at;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("changeItems", new ArrayList<Object>(changeItems));
    out.put("author", author);
    out.put("at", at);
    return out;
  }
}
