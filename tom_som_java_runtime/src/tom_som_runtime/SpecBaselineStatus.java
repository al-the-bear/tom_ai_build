package tom_som_runtime;

/** What {@link SpecMajorBaseline#majorBaseline} does to one document. */
public enum SpecBaselineStatus {
  /** The baseline entry written, the previous entries dropped. */
  WRITTEN("written"),

  /** The document has the baseline entry of this major already. */
  UNCHANGED("unchanged"),

  /** The document's root has no revision history. */
  NO_REVISION_HISTORY("noRevisionHistory");

  /** The value as the canonical JSON form writes it. */
  public final String value;

  SpecBaselineStatus(String value) {
    this.value = value;
  }
}
