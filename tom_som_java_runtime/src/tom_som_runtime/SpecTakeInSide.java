package tom_som_runtime;

import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * One side of a take-in: its documents (one per root; fragments are the caller's to assemble) and
 * its release document.
 */
public final class SpecTakeInSide {
  /** The documents, by name: one per root, the {@code PRM} aside. */
  public final Map<String, SpecDocument> documents;

  /** The release document ({@code PRM}). */
  public final SpecDocument prm;

  /** Creates a side. */
  public SpecTakeInSide(Map<String, SpecDocument> documents, SpecDocument prm) {
    this.documents = Collections.unmodifiableMap(new LinkedHashMap<>(documents));
    this.prm = prm;
  }
}
