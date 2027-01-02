package tom_som_runtime;

/** One test of the release's last recorded run and its result. */
public final class SpecTraceRun {
  /** The test. */
  public final String test;

  /** Its result ({@code pass} or {@code fail}). */
  public final String result;

  /** A run's result. */
  public SpecTraceRun(String test, String result) {
    this.test = test;
    this.result = result;
  }
}
