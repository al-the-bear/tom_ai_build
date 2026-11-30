package tom_som_runtime;

import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** What {@link SpecDeriveFields#deriveFields} did. */
public final class SpecDeriveResult {
  /** The document written: the one given, or its copy on a dry run. */
  public final SpecDocument document;
  /** Every place written, in the order written. */
  public final List<SpecDeriveChange> changes;
  /**
   * What it could not write, with the code: {@code unmarkable} (a change it
   * cannot mark exactly in a document under review, left as it was),
   * {@code derivedLookupMiss} (a lookup without exactly one row).
   */
  public final List<SpecValidationError> unresolved;
  /**
   * The list items it renumbered, old path → new: the document ends with every
   * list numbered {@code <list>-1 … <list>-n} (as its YAML reads back), so an
   * item that moved up after a removal, or a row it added, has a new path.
   * {@code changes} and {@code unresolved} name the new paths already; a caller
   * holding paths of its own carries them through this map.
   */
  public final Map<String, String> renamed;

  public SpecDeriveResult(
      SpecDocument document, List<SpecDeriveChange> changes, List<SpecValidationError> unresolved) {
    this(document, changes, unresolved, null);
  }

  public SpecDeriveResult(
      SpecDocument document,
      List<SpecDeriveChange> changes,
      List<SpecValidationError> unresolved,
      Map<String, String> renamed) {
    this.document = document;
    this.changes = Collections.unmodifiableList(new ArrayList<>(changes));
    this.unresolved = Collections.unmodifiableList(new ArrayList<>(unresolved));
    this.renamed =
        Collections.unmodifiableMap(
            renamed == null ? new LinkedHashMap<>() : new LinkedHashMap<>(renamed));
  }

  /** The changes as canonical JSON. */
  List<Object> changesJson() {
    List<Object> out = new ArrayList<>();
    for (SpecDeriveChange c : changes) {
      out.add(c.toJson());
    }
    return out;
  }

  /** The canonical JSON form (the document as its stores). */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("changes", changesJson());
    out.put("unresolved", SpecSyncReport.errorsJson(unresolved));
    out.put("document", document.toJson());
    return out;
  }
}
