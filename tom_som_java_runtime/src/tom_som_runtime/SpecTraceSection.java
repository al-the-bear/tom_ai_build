package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** One section the trace reached ({@link SpecReleaseViews#specTrace}). */
public final class SpecTraceSection {
  /** The document. */
  public final String document;

  /** The section's path. */
  public final String path;

  /** The section's section id. */
  public final String sectionId;

  /** Its headline, when stored; null otherwise. */
  public final String headline;

  /** The change items its heading names. */
  public final List<String> changeItems;

  /** A section. */
  public SpecTraceSection(
      String document, String path, String sectionId, String headline, List<String> changeItems) {
    this.document = document;
    this.path = path;
    this.sectionId = sectionId;
    this.headline = headline;
    this.changeItems = List.copyOf(changeItems);
  }

  /**
   * The canonical JSON form; {@code history} is the input of {@code :spec-section-history}
   * ({@code --section}, {@code --document}).
   */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("document", document);
    out.put("path", path);
    out.put("sectionId", sectionId);
    out.put("headline", headline);
    out.put("changeItems", new ArrayList<Object>(changeItems));
    Map<String, Object> history = new LinkedHashMap<>();
    history.put("section", path);
    history.put("document", document);
    out.put("history", history);
    return out;
  }
}
