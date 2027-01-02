package tom_som_runtime;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;

/**
 * An embedded value that was not read or not written (SOM §11.3 rule 7);
 * nothing was changed — a port of the Dart {@code SpecEmbeddedException}.
 */
public final class SpecEmbeddedException extends RuntimeException {
  private static final long serialVersionUID = 1L;

  /**
   * Why: {@code embeddedParse} (the stored text, or the text written, does not
   * read), {@code embeddedMissing} (rendition text), {@code embeddedSchema},
   * {@code embeddedDuplicateKey} or {@code embeddedSchemaNotFound} (the value
   * was not written) — a {@code DocSpecsViolation.RULE_EMBEDDED_…} name.
   */
  public final String code;

  /** The document path. */
  public final String path;

  /** The findings behind it, in order; may be empty. */
  public final transient List<SpecEmbeddedFinding> findings;

  /** An exception with no findings. */
  public SpecEmbeddedException(String code, String path, String message) {
    this(code, path, message, null);
  }

  /** An exception with the {@code findings} behind it ({@code null}: none). */
  public SpecEmbeddedException(
      String code, String path, String message, List<SpecEmbeddedFinding> findings) {
    super(message);
    this.code = code;
    this.path = path;
    this.findings =
        findings == null
            ? Collections.emptyList()
            : Collections.unmodifiableList(new ArrayList<>(findings));
  }

  @Override
  public String toString() {
    return "SpecEmbeddedException(" + code + ") " + path + ": " + getMessage();
  }
}
