package tom_som_runtime;

/**
 * The dependency update refused, nothing written: the {@code PRM}'s dependency changes do not read
 * ({@code embeddedParse}, {@code embeddedMissing}) or are no list ({@code embeddedSchema}), or the
 * applied record does not fit the plan ({@code appliedInvalid}).
 */
public final class SpecDepUpdateRefusal extends RuntimeException {
  private static final long serialVersionUID = 1L;

  /** The refusal's code. */
  public final String code;

  /** A refusal of {@code code}, with prose for the reader. */
  public SpecDepUpdateRefusal(String code, String message) {
    super(message);
    this.code = code;
  }

  @Override
  public String toString() {
    return "SpecDepUpdateRefusal(" + code + "): " + getMessage();
  }
}
