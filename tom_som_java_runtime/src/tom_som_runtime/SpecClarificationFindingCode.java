package tom_som_runtime;

/** What {@link SpecMajorBaseline#checkClarifications} finds. */
public enum SpecClarificationFindingCode {
  /** A test the worklist maps to a clarification is mapped to no existing section id any more. */
  CLARIFICATION_TEST_UNMAPPED("clarificationTestUnmapped"),

  /** A clarification is neither folded (its entry kept with its origin, the main text of its item rewritten), combined into an overlapping one, nor listed as kept with a reason. */
  CLARIFICATION_NOT_FOLDED("clarificationNotFolded");

  /** The value as the canonical JSON form writes it. */
  public final String value;

  SpecClarificationFindingCode(String value) {
    this.value = value;
  }
}
