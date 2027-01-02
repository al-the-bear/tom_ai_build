package tom_som_runtime;

import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** What {@link SpecVersionCompare#compareSpecVersions} answers. */
public final class SpecVersionComparison {
  /** Every change, ordered by path, then the kind of value, then the field. */
  public final List<SpecVersionChange> changes;

  /** The items matched in both versions whose path differs: earlier path to later path. */
  public final Map<String, String> renamed;

  /** Creates a comparison. */
  public SpecVersionComparison(List<SpecVersionChange> changes, Map<String, String> renamed) {
    this.changes = List.copyOf(changes);
    this.renamed = Collections.unmodifiableMap(new LinkedHashMap<>(renamed));
  }

  /** Whether the two versions are equal (as the view reads them). */
  public boolean isEmpty() {
    return changes.isEmpty();
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    List<Object> c = new ArrayList<>();
    for (SpecVersionChange x : changes) {
      c.add(x.toJson());
    }
    out.put("changes", c);
    out.put("renamed", new LinkedHashMap<String, Object>(renamed));
    return out;
  }
}
