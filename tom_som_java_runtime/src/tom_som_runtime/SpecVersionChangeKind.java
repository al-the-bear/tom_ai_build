package tom_som_runtime;

/** What happened to a value, an item or a list. */
public enum SpecVersionChangeKind {
  /** It is in the later version only. */
  ADDED("added"),

  /** It is in the earlier version only. */
  REMOVED("removed"),

  /** It is in both, different. */
  CHANGED("changed");

  /** The name as the canonical JSON form writes it. */
  public final String value;

  SpecVersionChangeKind(String value) {
    this.value = value;
  }

  /** The constant of the wire name {@code value}. */
  public static SpecVersionChangeKind byValue(String value) {
    for (SpecVersionChangeKind v : values()) {
      if (v.value.equals(value)) {
        return v;
      }
    }
    throw new IllegalArgumentException("no SpecVersionChangeKind " + value);
  }
}
