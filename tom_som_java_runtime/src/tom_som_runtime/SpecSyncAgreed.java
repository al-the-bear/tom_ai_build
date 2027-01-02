package tom_som_runtime;

/** The agreed version of one shared section: a fragment holding the section at {@code path}. */
public final class SpecSyncAgreed {
  /** The fragment's document. */
  public final SpecDocument document;

  /** The section's path in it. */
  public final String path;

  /** The model it was read with; null: our side's. */
  public final SpecModel model;

  /** Every part. */
  public SpecSyncAgreed(SpecDocument document, String path, SpecModel model) {
    this.document = document;
    this.path = path;
    this.model = model;
  }

  /** An agreed version read with our side's model. */
  public SpecSyncAgreed(SpecDocument document, String path) {
    this(document, path, null);
  }
}
