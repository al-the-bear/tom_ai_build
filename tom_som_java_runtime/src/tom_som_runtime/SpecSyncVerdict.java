package tom_som_runtime;

/** The verdict on one shared section ({@link SpecSyncCheck#syncCheck}). */
public enum SpecSyncVerdict {
  /** Both copies agree with the agreed version (under {@code subset}: our copy is contained in the partner's). */
  EQUAL("equal"),

  /** Only our copy differs from the agreed version: the partner follows. */
  CHANGED_HERE("changedHere"),

  /** Only the partner's copy differs from the agreed version: we follow. */
  CHANGED_THERE("changedThere"),

  /** Both copies differ from the agreed version, and differently; without an agreed version, the two copies differ. */
  CONFLICT("conflict"),

  /** Declared on one side only, the declarations do not pair, or a declared path does not resolve. */
  ONE_SIDED("oneSided"),

  /** The comparable values agree, but a place exists in one side's model version only. */
  NOT_COMPARABLE("notComparable"),

  /** The partner's document set was not given or not readable. */
  PARTNER_UNAVAILABLE("partnerUnavailable");

  /** The name as the canonical JSON form writes it. */
  public final String value;

  SpecSyncVerdict(String value) {
    this.value = value;
  }

  /** The constant of the wire name {@code value}. */
  public static SpecSyncVerdict byValue(String value) {
    for (SpecSyncVerdict v : values()) {
      if (v.value.equals(value)) {
        return v;
      }
    }
    throw new IllegalArgumentException("no SpecSyncVerdict " + value);
  }
}
