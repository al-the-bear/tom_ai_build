package tom_som_runtime;

/**
 * A schema keyword the checker met but does not support. Reported, never
 * silently ignored ({@code embeddedSchemaUnsupported}) — a port of the Dart
 * {@code SpecJsonSchemaUnsupported}.
 */
public final class SpecJsonSchemaUnsupported {
  /**
   * The keyword ({@code patternProperties}), or {@code format: <name>}, or
   * {@code items} for the array form of {@code items}, or {@code pattern} for
   * a pattern the regular expression engine cannot read.
   */
  public final String keyword;

  /**
   * Where it stands: the schema it was reached by (the value named, else its
   * {@code $id}), {@code #}, and the JSON Pointer into that schema.
   */
  public final String location;

  public SpecJsonSchemaUnsupported(String keyword, String location) {
    this.keyword = keyword;
    this.location = location;
  }

  /** The finding's message. */
  public String message() {
    return "the schema keyword \"" + keyword + "\" is not supported (at " + location + ")";
  }
}
