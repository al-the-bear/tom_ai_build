package tom_som_runtime;

/** Whether the writes of a release are marked ({@link SpecChangeMarks#specChangeMode}). */
public enum SpecChangeMode {
  /**
   * Values are written as given: no release, a release not in work, the initial development, a
   * release without a change set, or a released one written with {@code allowReleased}.
   */
  PLAIN("plain"),

  /**
   * Values are written as release change marks naming the context's change items, and the
   * sections changed accumulate them in their heading change ids.
   */
  MARKED("marked");

  /** The mode as the canonical JSON form writes it. */
  public final String value;

  SpecChangeMode(String value) {
    this.value = value;
  }
}
