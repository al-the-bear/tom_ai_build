package tom_som_runtime;

import java.util.List;

/**
 * An extract ({@link SpecSyncCheck#sectionExtract}): {@code document} holding the section at
 * {@code path} and the {@code referenced} entries of its own document, {@code fragments} the
 * entries of the other documents of the set, {@code external} the ids named but found in no
 * document.
 */
public final class SpecSectionExtract {
  /** The extract's document. */
  public final SpecDocument document;

  /** The section's path. */
  public final String path;

  /** The paths of the referenced entries of the section's own document. */
  public final List<String> referenced;

  /** The ids referenced that no document holds an entry of. */
  public final List<String> external;

  /**
   * A fragment per other document of the set holding referenced entries, in the set's order.
   */
  public final List<SpecExtractFragment> fragments;

  /** Every part, without fragments. */
  public SpecSectionExtract(
      SpecDocument document, String path, List<String> referenced, List<String> external) {
    this(document, path, referenced, external, List.of());
  }

  /** Every part. */
  public SpecSectionExtract(
      SpecDocument document,
      String path,
      List<String> referenced,
      List<String> external,
      List<SpecExtractFragment> fragments) {
    this.document = document;
    this.path = path;
    this.referenced = List.copyOf(referenced);
    this.external = List.copyOf(external);
    this.fragments = List.copyOf(fragments);
  }
}
