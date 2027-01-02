package tom_som_runtime;

/** A section of a document set: the document's name and the section's storage path. */
public final class SpecResolvedSection {
  /** The name of the document holding it. */
  public final String document;

  /** Its path as the document stores it (list items by position). */
  public final String path;

  /** Both. */
  public SpecResolvedSection(String document, String path) {
    this.document = document;
    this.path = path;
  }
}
