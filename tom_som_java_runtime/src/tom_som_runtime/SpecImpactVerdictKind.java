package tom_som_runtime;

/** A verdict of the change analyst (impact set, RC-T4). */
public enum SpecImpactVerdictKind {
  /** The change items write the section. */
  AFFECTED("affected"),

  /** The change items read the section without writing it. */
  NEEDED("needed"),

  /** The change items do not touch the section. */
  UNAFFECTED("unaffected");

  /** The value as the canonical JSON form writes it. */
  public final String value;

  SpecImpactVerdictKind(String value) {
    this.value = value;
  }

  /** The constant whose value is {@code value}, or null. */
  public static SpecImpactVerdictKind fromValue(String value) {
    for (SpecImpactVerdictKind k : values()) {
      if (k.value.equals(value)) {
        return k;
      }
    }
    return null;
  }
}
