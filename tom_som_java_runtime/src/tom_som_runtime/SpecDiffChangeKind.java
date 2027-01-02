package tom_som_runtime;

/** What happened at a place. */
public enum SpecDiffChangeKind {
  /** Only the later side holds it. */
  ADDED("added"),

  /** Only the earlier side holds it. */
  REMOVED("removed"),

  /** A list item standing at another path (matched by its section id). */
  MOVED("moved"),

  /** Both hold it, different. */
  CHANGED("changed");

  /** The name as the canonical JSON form writes it. */
  public final String value;

  SpecDiffChangeKind(String value) {
    this.value = value;
  }

  /** The constant of the wire name {@code value}. */
  public static SpecDiffChangeKind byValue(String value) {
    for (SpecDiffChangeKind v : values()) {
      if (v.value.equals(value)) {
        return v;
      }
    }
    throw new IllegalArgumentException("no SpecDiffChangeKind " + value);
  }
}
