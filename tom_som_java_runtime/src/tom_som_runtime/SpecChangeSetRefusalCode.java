package tom_som_runtime;

/** Why an operation of {@link SpecChangeSet#applyChangeSetOps} is refused. */
public enum SpecChangeSetRefusalCode {
  /** The operation does not read: an unknown op, a missing or malformed field. */
  INVALID_OP("invalidOp"),
  /** The release is {@code released} or {@code withdrawn}. */
  RELEASE_CLOSED("releaseClosed"),
  /** The release is the initial development, which has no change set. */
  INITIAL_DEVELOPMENT("initialDevelopment"),
  /** The release's kind does not take the category. */
  KIND_REFUSES_CATEGORY("kindRefusesCategory"),
  /** A category C item links a feature a dependency change still unavailable needs. */
  FEATURE_BLOCKED("featureBlocked"),
  /** The todo is named by an item of the change set already. */
  TODO_IN_SET("todoInSet"),
  /** The item's status does not allow the operation. */
  WRONG_STATUS("wrongStatus"),
  /** No item of the change set has the id. */
  UNKNOWN_ITEM("unknownItem"),
  /** A link is no feature, requirement or stage, or one the Blueprint does not declare. */
  UNKNOWN_LINK("unknownLink");

  /** The code as the canonical JSON form writes it. */
  public final String value;

  SpecChangeSetRefusalCode(String value) {
    this.value = value;
  }
}
