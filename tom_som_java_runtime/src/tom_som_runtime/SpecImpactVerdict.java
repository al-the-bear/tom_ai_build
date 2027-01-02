package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** One verdict of the change analyst: a path and everything below it, for some change items. */
public final class SpecImpactVerdict {
  /** The document path the verdict is given on. */
  public final String path;

  /**
   * The verdict as written ({@code affected}, {@code needed}, {@code unaffected}); anything else
   * is the finding {@code invalidVerdict}.
   */
  public final String verdict;

  /** The change items it is given for; null: every change item of the file. */
  public final List<String> changeItems;

  /** Why, in words (carried into {@code evaluation.md}); null when not given. */
  public final String reason;

  /** A verdict; {@code changeItems} and {@code reason} may be null. */
  public SpecImpactVerdict(String path, String verdict, List<String> changeItems, String reason) {
    this.path = path;
    this.verdict = verdict;
    this.changeItems = changeItems == null ? null : List.copyOf(changeItems);
    this.reason = reason;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("path", path);
    out.put("verdict", verdict);
    if (changeItems != null) {
      out.put("changeItems", changeItems);
    }
    if (reason != null) {
      out.put("reason", reason);
    }
    return out;
  }
}
