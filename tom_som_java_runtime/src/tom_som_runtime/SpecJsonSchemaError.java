package tom_som_runtime;

/**
 * One schema error: the instance's JSON Pointer ({@link #pointer}, {@code ""}
 * the root, {@code /0/provider}), its JSON path ({@link #path}, {@code $},
 * {@code $[0].provider}) and the message — a port of the Dart
 * {@code SpecJsonSchemaError}.
 */
public final class SpecJsonSchemaError {
  /** The JSON Pointer of the instance node the error is about. */
  public final String pointer;

  /** The DocSpecs JSON path of the same node ({@link SpecJsonSchemaChecker#specJsonPath}). */
  public final String path;

  /** What is wrong, in the checker's words. */
  public final String message;

  public SpecJsonSchemaError(String pointer, String path, String message) {
    this.pointer = pointer;
    this.path = path;
    this.message = message;
  }

  @Override
  public String toString() {
    return path + ": " + message;
  }
}
