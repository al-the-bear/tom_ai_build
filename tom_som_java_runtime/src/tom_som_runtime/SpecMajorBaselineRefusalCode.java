package tom_som_runtime;

/** Why {@link SpecMajorBaseline#majorBaseline} refuses. */
public enum SpecMajorBaselineRefusalCode {
  /** The new major's release is released already: its history is final. */
  RELEASE_RELEASED("releaseReleased"),

  /** The new release is not of kind {@code major}. */
  NOT_MAJOR("notMajor"),

  /** The previous major's last release is not released. */
  PREVIOUS_NOT_RELEASED("previousNotReleased"),

  /** The previous major's last release has no tag. */
  PREVIOUS_NO_TAG("previousNoTag"),

  /** A revision entry to be dropped is not reachable at the previous major's tag (or names no revision): the whole write is refused. */
  UNREACHABLE_REVISION("unreachableRevision");

  /** The value as the canonical JSON form writes it. */
  public final String value;

  SpecMajorBaselineRefusalCode(String value) {
    this.value = value;
  }
}
