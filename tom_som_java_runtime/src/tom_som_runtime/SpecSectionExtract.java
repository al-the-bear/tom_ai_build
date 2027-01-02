package tom_som_runtime;

import java.util.List;

/**
 * An extract ({@link SpecSyncCheck#sectionExtract}): {@code document} holding the section at
 * {@code path} and the {@code referenced} entries; {@code external} the ids named but not found.
 */
public final class SpecSectionExtract {
  /** The extract's document. */
  public final SpecDocument document;

  /** The section's path. */
  public final String path;

  /** The paths of the referenced entries included. */
  public final List<String> referenced;

  /** The ids referenced that the document holds no entry of. */
  public final List<String> external;

  /** Every part. */
  public SpecSectionExtract(
      SpecDocument document, String path, List<String> referenced, List<String> external) {
    this.document = document;
    this.path = path;
    this.referenced = List.copyOf(referenced);
    this.external = List.copyOf(external);
  }
}
