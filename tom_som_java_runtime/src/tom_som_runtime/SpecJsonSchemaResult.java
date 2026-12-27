package tom_som_runtime;

import java.util.Collections;
import java.util.List;

/** The result of {@link SpecJsonSchemaChecker#check} — a port of the Dart {@code SpecJsonSchemaResult}. */
public final class SpecJsonSchemaResult {
  /** The schema errors, in the checker's order (see {@link SpecJsonSchemaChecker}). */
  public final List<SpecJsonSchemaError> errors;

  /** The unsupported keywords met, in the order met, each once. */
  public final List<SpecJsonSchemaUnsupported> unsupported;

  public SpecJsonSchemaResult(
      List<SpecJsonSchemaError> errors, List<SpecJsonSchemaUnsupported> unsupported) {
    this.errors = Collections.unmodifiableList(errors);
    this.unsupported = Collections.unmodifiableList(unsupported);
  }

  /** Whether the value passed (unsupported keywords aside). */
  public boolean passed() {
    return errors.isEmpty();
  }
}
