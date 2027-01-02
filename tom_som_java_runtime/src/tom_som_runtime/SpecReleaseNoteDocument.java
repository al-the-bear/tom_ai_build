package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** One document of the release notes' diff summary ({@link SpecReleaseViews#releaseNotes}). */
public final class SpecReleaseNoteDocument {
  /** The document. */
  public final String document;

  /** Its root. */
  public final String root;

  /** The changes counted by kind ({@code added}, {@code removed}, {@code moved}, {@code changed}). */
  public final Map<String, Integer> counts;

  /** The sections changed, in the diff's order, each once. */
  public final List<String> sections;

  /** A document's summary. */
  public SpecReleaseNoteDocument(
      String document, String root, Map<String, Integer> counts, List<String> sections) {
    this.document = document;
    this.root = root;
    this.counts = counts;
    this.sections = List.copyOf(sections);
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("document", document);
    out.put("root", root);
    out.put("counts", new LinkedHashMap<String, Object>(counts));
    out.put("sections", new ArrayList<Object>(sections));
    return out;
  }
}
