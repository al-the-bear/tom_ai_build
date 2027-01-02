package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** One change between two versions of a document ({@link SpecVersionCompare}). */
public final class SpecVersionChange {
  /** What happened. */
  public final SpecVersionChangeKind kind;

  /** What it is about. */
  public final SpecVersionValueKind what;

  /** The value's path in the later version (in the earlier one for a removal). */
  public final String path;

  /** The same place's path in the earlier version, null when added. */
  public final String fromPath;

  /** A form field's name; {@code @headline}, {@code @codeSpec}, {@code @units}; else null. */
  public final String field;

  /** The section the change belongs to: the section whose heading change ids record it. */
  public final String section;

  /** For an item or an item id: the item's section id (stored, else positional). */
  public final String sectionId;

  /** The text before as written (null when added). */
  public final String oldValue;

  /** The text after as written (null when removed). */
  public final String newValue;

  /** For an embedded value: its changes by entry; null otherwise. */
  public final List<SpecEmbeddedChange> embedded;

  /** Creates a change. */
  public SpecVersionChange(
      SpecVersionChangeKind kind,
      SpecVersionValueKind what,
      String path,
      String fromPath,
      String field,
      String section,
      String sectionId,
      String oldValue,
      String newValue,
      List<SpecEmbeddedChange> embedded) {
    this.kind = kind;
    this.what = what;
    this.path = path;
    this.fromPath = fromPath;
    this.field = field;
    this.section = section;
    this.sectionId = sectionId;
    this.oldValue = oldValue;
    this.newValue = newValue;
    this.embedded = embedded == null ? null : List.copyOf(embedded);
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("kind", kind.value);
    out.put("what", what.value);
    out.put("path", path);
    out.put("fromPath", fromPath);
    out.put("field", field);
    out.put("section", section);
    out.put("sectionId", sectionId);
    out.put("old", oldValue);
    out.put("new", newValue);
    List<Object> e = null;
    if (embedded != null) {
      e = new ArrayList<>();
      for (SpecEmbeddedChange c : embedded) {
        e.add(c.toJson());
      }
    }
    out.put("embedded", e);
    return out;
  }
}
