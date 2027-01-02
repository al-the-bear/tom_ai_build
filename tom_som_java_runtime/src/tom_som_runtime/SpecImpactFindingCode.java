package tom_som_runtime;

/** What is wrong with the verdicts against the walk ({@link SpecImpactFinding}). */
public enum SpecImpactFindingCode {
  /** A section of the walk without a verdict for a change item (the topmost such section is named, not each one below it). */
  MISSING_VERDICT("missingVerdict"),

  /** A verdict on a path the walk does not hold. */
  UNKNOWN_PATH("unknownPath"),

  /** A verdict that is none of {@code affected}, {@code needed}, {@code unaffected}. */
  INVALID_VERDICT("invalidVerdict"),

  /** A verdict naming a change item the file does not judge. */
  UNKNOWN_CHANGE_ITEM("unknownChangeItem"),

  /** Two verdicts on one path for one change item. */
  DUPLICATE_VERDICT("duplicateVerdict"),

  /** No change item is judged. */
  NO_CHANGE_ITEMS("noChangeItems");

  /** The value as the canonical JSON form writes it. */
  public final String value;

  SpecImpactFindingCode(String value) {
    this.value = value;
  }

  /** The constant whose value is {@code value}, or null. */
  public static SpecImpactFindingCode fromValue(String value) {
    for (SpecImpactFindingCode k : values()) {
      if (k.value.equals(value)) {
        return k;
      }
    }
    return null;
  }
}
