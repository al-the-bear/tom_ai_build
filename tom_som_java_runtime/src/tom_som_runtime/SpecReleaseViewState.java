package tom_som_runtime;

/** How an item stands in the release view ({@link SpecReleaseViews#releaseView}). */
public enum SpecReleaseViewState {
  /** It belongs to a feature the release delivers. */
  RELEASE("release"),

  /** It belongs only to features of later stages. */
  LATER("later"),

  /** It belongs only to features whose prioritization status is {@code Deferred}. */
  DEFERRED("deferred");

  /** The value as the canonical JSON form writes it. */
  public final String value;

  SpecReleaseViewState(String value) {
    this.value = value;
  }

  /** The constant whose value is {@code value}, or null. */
  public static SpecReleaseViewState fromValue(String value) {
    for (SpecReleaseViewState k : values()) {
      if (k.value.equals(value)) {
        return k;
      }
    }
    return null;
  }
}
