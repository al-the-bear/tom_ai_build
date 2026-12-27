package tom_som_runtime;

/**
 * One finding of an embedded value: its {@link #code}, its {@link #message}
 * and the {@link #line} it concerns (in the numbering the check was given),
 * when known — a port of the Dart {@code SpecEmbeddedFinding}.
 */
public final class SpecEmbeddedFinding {
  /**
   * The finding's code: one of the {@code embedded…} rule names of {@link
   * DocSpecsViolation} ({@link DocSpecsViolation#RULE_EMBEDDED_MISSING} …).
   */
  public final String code;

  /**
   * What is wrong. For {@code embeddedParse} from the YAML reader the text
   * after {@link SpecEmbeddedParse#PARSER_PREFIX} is the reader's own.
   */
  public final String message;

  /** The line it concerns, or {@code null} (the section as a whole). */
  public final Integer line;

  public SpecEmbeddedFinding(String code, String message, Integer line) {
    this.code = code;
    this.message = message;
    this.line = line;
  }

  /** Whether it is a warning: only {@code embeddedComments} is. */
  public boolean isWarning() {
    return DocSpecsViolation.RULE_EMBEDDED_COMMENTS.equals(code);
  }

  @Override
  public String toString() {
    return "[" + code + "]" + (line == null ? "" : " line " + line) + ": " + message;
  }
}
