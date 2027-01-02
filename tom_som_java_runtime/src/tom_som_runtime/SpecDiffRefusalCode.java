package tom_som_runtime;

/** Why two sides are not compared. */
public enum SpecDiffRefusalCode {
  /** The earlier side's documents do not form a document set. */
  FROM_DOCUMENTS("fromDocuments"),

  /** The later side's documents do not form a document set. */
  TO_DOCUMENTS("toDocuments");

  /** The name as the canonical JSON form writes it. */
  public final String value;

  SpecDiffRefusalCode(String value) {
    this.value = value;
  }

  /** The constant of the wire name {@code value}. */
  public static SpecDiffRefusalCode byValue(String value) {
    for (SpecDiffRefusalCode v : values()) {
      if (v.value.equals(value)) {
        return v;
      }
    }
    throw new IllegalArgumentException("no SpecDiffRefusalCode " + value);
  }
}
