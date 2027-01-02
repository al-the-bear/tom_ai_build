package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** One document of the diff ({@link SpecDiff}). */
public final class SpecDiffDocument {
  /** Its name: the first fragment's file name (the later side's). */
  public final String document;

  /** Its root's section id ({@code SBP}). */
  public final String root;

  /** Its changes, by path. */
  public final List<SpecDiffChange> changes;

  /** Creates a document. */
  public SpecDiffDocument(String document, String root, List<SpecDiffChange> changes) {
    this.document = document;
    this.root = root;
    this.changes = List.copyOf(changes);
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("document", document);
    out.put("root", root);
    List<Object> c = new ArrayList<>();
    for (SpecDiffChange x : changes) {
      c.add(x.toJson());
    }
    out.put("changes", c);
    return out;
  }
}
