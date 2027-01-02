package tom_som_runtime;

/** The code of a finding of the dependency double check ({@link SpecDepCheck#checkDependencies}). */
public enum SpecDepCheckCode {
  /** A dependency change with no generated todo that resolves to a live record (an entry absent at {@code --since} is excused). */
  DEP_NOT_FILED("depNotFiled"),

  /** A todo whose {@code source} names an entry of this {@code PRM} that does not exist. */
  DEP_ORPHAN_TODO("depOrphanTodo"),

  /** An entry's recorded status or flow status differs from its todo's, or a generated todo's {@code source} names another entry and is not accepted as shared. */
  DEP_STATE_MISMATCH("depStateMismatch"),

  /** A generated todo's body (its interface extract) differs from the current interface section; {@code side} says who changed it. */
  DEP_BODY_DRIFT("depBodyDrift"),

  /** A member of a generated group that no entry lists. */
  DEP_ADDED_TODO("depAddedTodo"),

  /** A taken item or feature needs a dependency change that is not ready by the gate (or, without a gate, not planned available by the release). */
  DEP_NOT_AVAILABLE("depNotAvailable"),

  /** An entry no change item, feature, stage or deferred item needs. */
  DEP_UNNEEDED("depUnneeded"),

  /** An interface of the integration specification naming a provider, with no dependency change for it and not offered as is. */
  DEP_MISSING("depMissing"),

  /** A generated todo resolving to a deleted record. */
  DEP_REF_DELETED("depRefDeleted"),

  /** A change item whose {@code todo} does not resolve. */
  CI_NO_TODO("ciNoTodo"),

  /** A todo whose {@code change_item} names an item this {@code PRM} lacks, or one dropped or moved. */
  CI_TODO_NOT_IN_SET("ciTodoNotInSet"),

  /** An item taken or later whose todo is cancelled, or one delivered whose todo is open. */
  CI_STATE_MISMATCH("ciStateMismatch"),

  /** Two todos naming one change item. */
  CI_TWO_TODOS("ciTwoTodos"),

  /** A todo file that does not parse. */
  TODO_FILE_UNREADABLE("todoFileUnreadable");

  /** The value as the canonical JSON form writes it. */
  public final String value;

  SpecDepCheckCode(String value) {
    this.value = value;
  }
}
