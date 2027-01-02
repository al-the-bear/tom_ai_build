package tom_som_runtime;

/** Why {@link SpecTakeIn#takeIn} refuses ({@link SpecTakeInRefusal}). */
public enum SpecTakeInRefusalCode {
  /** The release is the initial development: it has no base, so nothing to take in against. */
  NO_BASE("noBase"),

  /** The release is past Phase 3: its results are replayed ({@code tomspecs :spec-replay}). */
  PAST_PHASE3("pastPhase3"),

  /** The release taken in is not released. */
  NOT_RELEASED("notReleased"),

  /**
   * Results flow forward only: a patch or emergency into the minor in work of its line, the
   * production line into the major in work.
   */
  WRONG_DIRECTION("wrongDirection"),

  /** The base given is not in the base chains of both releases. */
  BASE_MISMATCH("baseMismatch"),

  /** A document of the release does not hold a release ({@code PRM}), or the documents do not form a set. */
  PRM_INVALID("prmInvalid");

  /** The code as the canonical JSON form writes it. */
  public final String value;

  SpecTakeInRefusalCode(String value) {
    this.value = value;
  }
}
