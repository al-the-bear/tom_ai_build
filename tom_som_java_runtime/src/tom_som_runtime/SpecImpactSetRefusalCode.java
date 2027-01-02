package tom_som_runtime;

/** Why verdicts or a test mapping are not read ({@link SpecImpactSetRefusal}). */
public enum SpecImpactSetRefusalCode {
  /** The verdicts file does not read as the verdicts shape. */
  VERDICTS_INVALID("verdictsInvalid"),

  /** The test mapping does not read as its shape. */
  TESTS_MAP_INVALID("testsMapInvalid");

  /** The value as the canonical JSON form writes it. */
  public final String value;

  SpecImpactSetRefusalCode(String value) {
    this.value = value;
  }

  /** The constant whose value is {@code value}, or null. */
  public static SpecImpactSetRefusalCode fromValue(String value) {
    for (SpecImpactSetRefusalCode k : values()) {
      if (k.value.equals(value)) {
        return k;
      }
    }
    return null;
  }
}
