package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** The defect detail of a category F change item ({@code DEFDET}). */
public final class SpecDefectDetail {
  /** The detail's path. */
  public final String path;
  /** The root cause ({@code f1TestNotDerived} ...), as written. */
  public final String rootCause;
  /** The escape note. */
  public final String escapeNote;
  /** The clarifications it names. */
  public final List<String> clarifications;
  /** The regression tests it names. */
  public final List<String> regressionTests;
  /** The red-green runs. */
  public final List<SpecEvidenceRun> evidence;
  /** The other places with the same gap. */
  public final List<SpecGapClosure> sameGapElsewhere;

  /** The detail of the given values; the lists are copied (unmodifiable). */
  public SpecDefectDetail(
      String path,
      String rootCause,
      String escapeNote,
      List<String> clarifications,
      List<String> regressionTests,
      List<SpecEvidenceRun> evidence,
      List<SpecGapClosure> sameGapElsewhere) {
    this.path = path;
    this.rootCause = rootCause;
    this.escapeNote = escapeNote;
    this.clarifications = List.copyOf(clarifications);
    this.regressionTests = List.copyOf(regressionTests);
    this.evidence = List.copyOf(evidence);
    this.sameGapElsewhere = List.copyOf(sameGapElsewhere);
  }

  /** The path of the detail's form. */
  public String formPath() {
    return path + "/content";
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("path", path);
    out.put("rootCause", rootCause);
    out.put("clarifications", clarifications);
    out.put("regressionTests", regressionTests);
    out.put("escapeNote", escapeNote);
    List<Object> e = new ArrayList<>();
    for (SpecEvidenceRun r : evidence) {
      e.add(r.toJson());
    }
    out.put("evidence", e);
    List<Object> g = new ArrayList<>();
    for (SpecGapClosure c : sameGapElsewhere) {
      g.add(c.toJson());
    }
    out.put("sameGapElsewhere", g);
    return out;
  }
}
