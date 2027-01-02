package tom_som_runtime;

import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * One release change mark of a text (SOM §11.9.3), as {@link
 * SpecReviewAnnotations#releaseChangeMarksOf} reads it.
 */
public final class SpecReleaseChangeMark {
  /** An insertion, a deletion or a substitution. */
  public final SpecMarkKind kind;

  /** The text the mark removes: a deletion's text, a substitution's old text; empty for an insertion. */
  public final String removed;

  /** The text the mark adds: an insertion's text, a substitution's new text; empty for a deletion. */
  public final String added;

  /** The change items its token names, as written. */
  public final List<String> changeItems;

  /** Creates a mark. */
  public SpecReleaseChangeMark(
      SpecMarkKind kind, String removed, String added, List<String> changeItems) {
    this.kind = kind;
    this.removed = removed;
    this.added = added;
    this.changeItems = Collections.unmodifiableList(new ArrayList<>(changeItems));
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("kind", kind.value);
    out.put("removed", removed);
    out.put("added", added);
    out.put("changeItems", new ArrayList<Object>(changeItems));
    return out;
  }
}
