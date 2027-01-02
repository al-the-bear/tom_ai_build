package tom_som_runtime;

/** How one clarification of the worklist stands after the merge ({@link SpecMajorBaseline#checkClarifications}). */
public enum SpecClarificationOutcome {
  /** Its entry kept (section id and origin), its item's main text rewritten. */
  FOLDED("folded"),

  /** Its entry gone into an overlapping clarification that is kept. */
  COMBINED("combined"),

  /** Listed as kept, with a reason. */
  KEPT("kept"),

  /** None of these: a finding. */
  NOT_FOLDED("notFolded");

  /** The value as the canonical JSON form writes it. */
  public final String value;

  SpecClarificationOutcome(String value) {
    this.value = value;
  }
}
