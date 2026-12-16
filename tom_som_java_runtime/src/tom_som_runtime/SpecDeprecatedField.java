package tom_som_runtime;

/**
 * One filled form field the model declares deprecated ({@code Field.deprecated}),
 * as {@link SpecValidator#deprecatedFieldFindings} reports it.
 */
public final class SpecDeprecatedField {
  /** The form's document path. */
  public final String path;
  /** The form field's name. */
  public final String field;
  /** The value the document holds in it. */
  public final String value;
  /** Why the field is deprecated and where its value belongs now. */
  public final String reason;

  /**
   * Every part is required: a warning names the place, the value it would lose
   * and where the value goes instead.
   */
  public SpecDeprecatedField(String path, String field, String value, String reason) {
    this.path = path;
    this.field = field;
    this.value = value;
    this.reason = reason;
  }

  @Override
  public String toString() {
    return "[deprecatedField] " + path + " " + field + ": " + reason;
  }
}
