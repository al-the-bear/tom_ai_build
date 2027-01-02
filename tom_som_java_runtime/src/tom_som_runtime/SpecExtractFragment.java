package tom_som_runtime;

import java.util.List;

/**
 * A fragment of an extract (SOM §12.9): the document {@code name} of the set (its root {@code
 * rootType}) with only the {@code referenced} entries kept, in their own model places.
 */
public final class SpecExtractFragment {
  /** The document's name in the set. */
  public final String name;

  /** The root type the document populates. */
  public final String rootType;

  /** The document with only the referenced entries kept. */
  public final SpecDocument document;

  /** The paths of the referenced entries. */
  public final List<String> referenced;

  /** Every part. */
  public SpecExtractFragment(
      String name, String rootType, SpecDocument document, List<String> referenced) {
    this.name = name;
    this.rootType = rootType;
    this.document = document;
    this.referenced = List.copyOf(referenced);
  }
}
