package tom_som_runtime;

/** How {@link SpecVersionCompare#compareSpecVersions} reads a value before it compares it. */
public enum SpecCompareView {
  /** As the release has it: every release change mark accepted, every review mark rejected, the comment, question and conflict blocks removed. */
  RELEASE("release"),

  /** As written: marks and annotation blocks are part of the text. */
  RAW("raw");

  /** The name as the canonical JSON form writes it. */
  public final String value;

  SpecCompareView(String value) {
    this.value = value;
  }

  /** The constant of the wire name {@code value}. */
  public static SpecCompareView byValue(String value) {
    for (SpecCompareView v : values()) {
      if (v.value.equals(value)) {
        return v;
      }
    }
    throw new IllegalArgumentException("no SpecCompareView " + value);
  }
}
