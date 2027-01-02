package tom_som_runtime;

import java.util.AbstractMap;
import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** What {@link SpecTakeIn#takeIn} answers. */
public final class SpecTakeInResult {
  /** The version taken in. */
  public final String version;

  /** Whether the version was taken in already (nothing new; nothing written). */
  public final boolean alreadyTakenIn;

  /** The release's documents after the take-in, by name. */
  public final Map<String, SpecDocument> documents;

  /** The {@code PRM} with the take-in recorded; null when nothing was taken in. */
  public final SpecDocument prm;

  /** The names of the documents the take-in changed. */
  public final List<String> changed;

  /** Per document, what the merge did. */
  public final Map<String, SpecThreeWayReport> merges;

  /** The marks written. */
  public final List<SpecTakeInMark> marks;

  /** The document-set checks over the merged set ({@link SpecDocumentSet#syncReport}), or null. */
  public final Map<String, Object> checks;

  /** Whether an impact set was given. */
  public final boolean impactChecked;

  /** Every taken-in path, (document, path) — the changed paths. */
  public final List<Map.Entry<String, String>> changedPaths;

  /** The overlaps with the impact set. */
  public final List<SpecTakeInOverlap> overlaps;

  /** A version taken in already: nothing new. */
  public SpecTakeInResult(String version, boolean alreadyTakenIn) {
    this(
        version,
        alreadyTakenIn,
        Map.of(),
        null,
        List.of(),
        Map.of(),
        List.of(),
        null,
        false,
        List.of(),
        List.of());
  }

  /** Creates a result. */
  public SpecTakeInResult(
      String version,
      boolean alreadyTakenIn,
      Map<String, SpecDocument> documents,
      SpecDocument prm,
      List<String> changed,
      Map<String, SpecThreeWayReport> merges,
      List<SpecTakeInMark> marks,
      Map<String, Object> checks,
      boolean impactChecked,
      List<Map.Entry<String, String>> changedPaths,
      List<SpecTakeInOverlap> overlaps) {
    this.version = version;
    this.alreadyTakenIn = alreadyTakenIn;
    this.documents = Collections.unmodifiableMap(new LinkedHashMap<>(documents));
    this.prm = prm;
    this.changed = List.copyOf(changed);
    this.merges = Collections.unmodifiableMap(new LinkedHashMap<>(merges));
    this.marks = List.copyOf(marks);
    this.checks = checks;
    this.impactChecked = impactChecked;
    List<Map.Entry<String, String>> paths = new ArrayList<>();
    for (Map.Entry<String, String> e : changedPaths) {
      paths.add(new AbstractMap.SimpleImmutableEntry<>(e.getKey(), e.getValue()));
    }
    this.changedPaths = Collections.unmodifiableList(paths);
    this.overlaps = List.copyOf(overlaps);
  }

  /** The conflicts the take-in left, over every document. */
  public int conflictCount() {
    int n = 0;
    for (SpecThreeWayReport r : merges.values()) {
      n += r.conflicts.size();
    }
    return n;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("version", version);
    out.put("alreadyTakenIn", alreadyTakenIn);
    out.put("changed", new ArrayList<Object>(changed));
    Map<String, Object> m = new LinkedHashMap<>();
    for (Map.Entry<String, SpecThreeWayReport> e : merges.entrySet()) {
      m.put(e.getKey(), e.getValue().toJson());
    }
    out.put("merges", m);
    List<Object> mk = new ArrayList<>();
    for (SpecTakeInMark x : marks) {
      mk.add(x.toJson());
    }
    out.put("marks", mk);
    out.put("conflicts", conflictCount());
    out.put("checks", checks);
    Map<String, Object> overlap = new LinkedHashMap<>();
    overlap.put("impactChecked", impactChecked);
    List<Object> cp = new ArrayList<>();
    for (Map.Entry<String, String> e : changedPaths) {
      Map<String, Object> x = new LinkedHashMap<>();
      x.put("document", e.getKey());
      x.put("path", e.getValue());
      cp.add(x);
    }
    overlap.put("changedPaths", cp);
    List<Object> ov = new ArrayList<>();
    for (SpecTakeInOverlap x : overlaps) {
      ov.add(x.toJson());
    }
    overlap.put("overlaps", ov);
    out.put("overlap", overlap);
    return out;
  }
}
