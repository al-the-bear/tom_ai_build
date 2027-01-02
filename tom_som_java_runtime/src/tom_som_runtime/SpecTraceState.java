package tom_som_runtime;

/** A state of the trace strip ({@link SpecReleaseViews#specTrace}). */
public enum SpecTraceState {
  /** The column holds. */
  YES("yes"),

  /** It does not. */
  NO("no"),

  /** The release is not at the phase that produces it (before Phase 4 no extracts, before Phase 5 no tests, before Phase 6 no code). */
  NOT_APPLICABLE("notApplicable"),

  /** The input it is read from was not given. */
  NOT_AVAILABLE("notAvailable");

  /** The value as the canonical JSON form writes it. */
  public final String value;

  SpecTraceState(String value) {
    this.value = value;
  }

  /** The constant whose value is {@code value}, or null. */
  public static SpecTraceState fromValue(String value) {
    for (SpecTraceState k : values()) {
      if (k.value.equals(value)) {
        return k;
      }
    }
    return null;
  }
}
