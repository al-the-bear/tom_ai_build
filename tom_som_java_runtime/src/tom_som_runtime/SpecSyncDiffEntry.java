package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** One difference of a shared section: a value at {@code path} (relative to the section). */
public final class SpecSyncDiffEntry {
  /** The value's place, relative to the section. */
  public final String path;

  /** The value before; null where absent. */
  public final String old;

  /** The value after; null where absent. */
  public final String newValue;

  /** Every part. */
  public SpecSyncDiffEntry(String path, String old, String newValue) {
    this.path = path;
    this.old = old;
    this.newValue = newValue;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("path", path);
    out.put("old", old);
    out.put("new", newValue);
    return out;
  }
}
