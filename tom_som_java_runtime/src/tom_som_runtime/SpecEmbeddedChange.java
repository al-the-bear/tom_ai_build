package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/**
 * One change of an embedded value (SOM §11.3 rule 7), by the item key of its entry: a whole entry
 * added or removed, or one place in an entry (or in a value that is no keyed list) changed, added
 * or removed.
 */
public final class SpecEmbeddedChange {
  /** What happened. */
  public final SpecVersionChangeKind kind;

  /** The entry's item-key value ({@code DEP-2}), or null when the value is no keyed list. */
  public final String key;

  /** The JSON Pointer of the place inside the entry (or the value): {@code ""} for the whole. */
  public final String pointer;

  /** The value before (the JSON data model), or null when added. */
  public final Object oldValue;

  /** The value after, or null when removed. */
  public final Object newValue;

  /** Creates a change. */
  public SpecEmbeddedChange(
      SpecVersionChangeKind kind, String key, String pointer, Object oldValue, Object newValue) {
    this.kind = kind;
    this.key = key;
    this.pointer = pointer;
    this.oldValue = oldValue;
    this.newValue = newValue;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("kind", kind.value);
    out.put("key", key);
    out.put("pointer", pointer);
    out.put("old", oldValue);
    out.put("new", newValue);
    return out;
  }
}
