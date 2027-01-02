package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** A taken-in change that meets a section of the release's impact set. */
public final class SpecTakeInOverlap {
  /** The taken-in path. */
  public final String path;

  /** Its document root's section id. */
  public final String root;

  /** {@code written} or {@code reliedOn}: how the impact set lists the section. */
  public final String overlap;

  /** The impact set's section. */
  public final String section;

  /** Creates an entry. */
  public SpecTakeInOverlap(String path, String root, String overlap, String section) {
    this.path = path;
    this.root = root;
    this.overlap = overlap;
    this.section = section;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("path", path);
    out.put("root", root);
    out.put("overlap", overlap);
    out.put("section", section);
    return out;
  }
}
