package tom_som_runtime;

/** How much a release finding ({@link SpecReleaseFinding}) weighs. */
public enum SpecReleaseSeverity {
  /** The {@code PRM} is invalid. */
  FINDING("finding"),
  /** Reported for a person; it does not make the {@code PRM} invalid. */
  INFO("info");

  /** The severity as the corpus and the logs write it. */
  public final String value;

  SpecReleaseSeverity(String value) {
    this.value = value;
  }

  @Override
  public String toString() {
    return value;
  }
}
