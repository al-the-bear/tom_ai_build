package tom_som_runtime;

/** What {@link SpecReleaseViews#releaseView} does with an item of a feature the release does not deliver. */
public enum SpecReleaseViewLater {
  /** Shown, its headline marked {@code (later)} or {@code (deferred)}. */
  MARKED("marked"),

  /** Left out. */
  OMITTED("omitted");

  /** The value as the canonical JSON form writes it. */
  public final String value;

  SpecReleaseViewLater(String value) {
    this.value = value;
  }

  /** The constant whose value is {@code value}, or null. */
  public static SpecReleaseViewLater fromValue(String value) {
    for (SpecReleaseViewLater k : values()) {
      if (k.value.equals(value)) {
        return k;
      }
    }
    return null;
  }
}
