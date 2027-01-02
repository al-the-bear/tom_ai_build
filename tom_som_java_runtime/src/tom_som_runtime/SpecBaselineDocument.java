package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** The baseline of one document ({@link SpecMajorBaseline#majorBaseline}). */
public final class SpecBaselineDocument {
  /** The document's name. */
  public final String name;

  /** What was done. */
  public final SpecBaselineStatus status;

  /** The revision list's path, null without one. */
  public final String list;

  /** The baseline entry's path after the write (or as found), null without. */
  public final String entry;

  /** The entry's author, null without. */
  public final String author;

  /** The entries dropped. */
  public final List<SpecDroppedRevision> dropped;

  /** A document's result; {@code list}, {@code entry} and {@code author} may be null. */
  public SpecBaselineDocument(
      String name,
      SpecBaselineStatus status,
      String list,
      String entry,
      String author,
      List<SpecDroppedRevision> dropped) {
    this.name = name;
    this.status = status;
    this.list = list;
    this.entry = entry;
    this.author = author;
    this.dropped = List.copyOf(dropped);
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("name", name);
    out.put("status", status.value);
    out.put("list", list);
    out.put("entry", entry);
    out.put("author", author);
    List<Object> ds = new ArrayList<>();
    for (SpecDroppedRevision d : dropped) {
      ds.add(d.toJson());
    }
    out.put("dropped", ds);
    return out;
  }
}
