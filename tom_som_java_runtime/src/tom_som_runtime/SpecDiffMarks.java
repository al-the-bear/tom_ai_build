package tom_som_runtime;

/** How the inline marks of both sides are read before they are compared. */
public enum SpecDiffMarks {
  /** Every mark accepted and every comment, question and conflict block removed. */
  ACCEPT("accept"),

  /** Every mark rejected and every block removed: the state before the marked changes. */
  REJECT("reject"),

  /** As written: marks and blocks are part of the text. */
  KEEP("keep");

  /** The name as the canonical JSON form writes it. */
  public final String value;

  SpecDiffMarks(String value) {
    this.value = value;
  }

  /** The constant of the wire name {@code value}. */
  public static SpecDiffMarks byValue(String value) {
    for (SpecDiffMarks v : values()) {
      if (v.value.equals(value)) {
        return v;
      }
    }
    throw new IllegalArgumentException("no SpecDiffMarks " + value);
  }
}
