package tom_som_runtime;

import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** A taken-in change written as release change marks ({@link SpecTakeIn#takeIn}). */
public final class SpecTakeInMark {
  /** The document's name. */
  public final String document;

  /** The value's path (an item: its path). */
  public final String path;

  /** The form field, {@code headline}, {@code codeSpec} or {@code units}; null for content or an item. */
  public final String field;

  /** {@code added}, {@code removed}, {@code changed} or {@code moved}. */
  public final String kind;

  /**
   * The qualified items it is attributed to ({@code 1.0.2:CHI-ITEM-1}); empty when the released
   * folder names none for its section (written plain).
   */
  public final List<String> items;

  /** Creates an entry. */
  public SpecTakeInMark(String document, String path, String field, String kind, List<String> items) {
    this.document = document;
    this.path = path;
    this.field = field;
    this.kind = kind;
    this.items = Collections.unmodifiableList(new ArrayList<>(items));
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("document", document);
    out.put("path", path);
    out.put("field", field);
    out.put("kind", kind);
    out.put("items", new ArrayList<Object>(items));
    return out;
  }
}
