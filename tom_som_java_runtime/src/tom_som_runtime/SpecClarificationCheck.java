package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** What {@link SpecMajorBaseline#checkClarifications} answers. */
public final class SpecClarificationCheck {
  /** How one clarification of the worklist stands: its document, section id and outcome. */
  public static final class Entry {
    /** The document. */
    public final String document;

    /** The clarification's section id. */
    public final String sectionId;

    /** Its outcome. */
    public final SpecClarificationOutcome outcome;

    /** An entry. */
    public Entry(String document, String sectionId, SpecClarificationOutcome outcome) {
      this.document = document;
      this.sectionId = sectionId;
      this.outcome = outcome;
    }
  }

  /** Per clarification of the worklist. */
  public final List<Entry> outcomes;

  /** The findings; the merge passes without any. */
  public final List<SpecClarificationFinding> findings;

  /** A check. */
  public SpecClarificationCheck(List<Entry> outcomes, List<SpecClarificationFinding> findings) {
    this.outcomes = List.copyOf(outcomes);
    this.findings = List.copyOf(findings);
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    List<Object> cs = new ArrayList<>();
    for (Entry e : outcomes) {
      Map<String, Object> m = new LinkedHashMap<>();
      m.put("document", e.document);
      m.put("sectionId", e.sectionId);
      m.put("outcome", e.outcome.value);
      cs.add(m);
    }
    out.put("clarifications", cs);
    List<Object> fs = new ArrayList<>();
    for (SpecClarificationFinding f : findings) {
      fs.add(f.toJson());
    }
    out.put("findings", fs);
    return out;
  }
}
