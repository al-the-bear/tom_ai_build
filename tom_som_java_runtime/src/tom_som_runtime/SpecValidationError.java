package tom_som_runtime;

/** One problem found while validating a document. */
public final class SpecValidationError {
  public final String path;
  public final SpecValidationCode code;
  public final String message;

  /**
   * The line in the stored YAML text of an embedded member's finding (phase
   * 11); {@code null} otherwise.
   */
  public final Integer line;

  public SpecValidationError(String path, SpecValidationCode code, String message) {
    this(path, code, message, null);
  }

  public SpecValidationError(
      String path, SpecValidationCode code, String message, Integer line) {
    this.path = path;
    this.code = code;
    this.message = message;
    this.line = line;
  }

  /**
   * Whether the finding is a warning rather than an error: only {@code
   * embeddedComments} is (the precedent of the DocSpecs tier, whose one
   * warning is {@code unknownKind}). A warning does not make a document
   * invalid.
   */
  public boolean isWarning() {
    return code == SpecValidationCode.EMBEDDED_COMMENTS;
  }

  @Override
  public String toString() {
    return "[" + code.value + "] " + path + ": " + message;
  }
}
