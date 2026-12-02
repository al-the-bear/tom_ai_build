package tom_som_runtime;

/**
 * One document of a set to render (SOM §11.11): the file name of its
 * rendition (no path: the documents of a set lie in one folder), the
 * document, and the root it populates.
 */
public final class SpecSetRenditionMember {
  /** The rendition's file name, e.g. {@code tom_uam.rsp.tomspecs.md}. */
  public final String file;

  /** The document. */
  public final SpecDocument document;

  /** The root the document populates. */
  public final SpecRoot root;

  /** All three are known where a set is read. */
  public SpecSetRenditionMember(String file, SpecDocument document, SpecRoot root) {
    this.file = file;
    this.document = document;
    this.root = root;
  }
}
