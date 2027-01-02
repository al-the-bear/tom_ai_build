package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** A value whose release change marks {@link SpecRoundEnd#roundEnd} removed. */
public final class SpecRemovedMarks {
  /** The value's path. */
  public final String path;

  /** A form field's name, {@code @headline} for a headline, null for content. */
  public final String field;

  /** An entry. */
  public SpecRemovedMarks(String path, String field) {
    this.path = path;
    this.field = field;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("path", path);
    out.put("field", field);
    return out;
  }
}
