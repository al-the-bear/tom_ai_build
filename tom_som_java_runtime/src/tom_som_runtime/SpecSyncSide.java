package tom_som_runtime;

/** One side of a check: a product and its document set, read with its own model. */
public final class SpecSyncSide {
  /** The product's id, as the other side's register names it. */
  public final String product;

  /** The product's documents. */
  public final SpecDocumentSet set;

  /** The model version stamp its documents were read with ({@code major.minor}), or null. */
  public final String modelVersion;

  /** Every part. */
  public SpecSyncSide(String product, SpecDocumentSet set, String modelVersion) {
    this.product = product;
    this.set = set;
    this.modelVersion = modelVersion;
  }

  /** A side without a known model version. */
  public SpecSyncSide(String product, SpecDocumentSet set) {
    this(product, set, null);
  }

  /** The side's model. */
  public SpecModel model() {
    return set.model;
  }
}
