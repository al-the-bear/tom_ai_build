package tom_som_runtime;

/** The kinds of a proposal of the dependency update ({@link SpecDepUpdate}), for a person. */
public enum SpecDepProposalKind {
  /**
   * The provider edited the body ({@code depBodyDrift} theirs, both or unknown): its interface is
   * proposed for our integration specification.
   */
  INTERFACE_CHANGED("interfaceChanged"),

  /**
   * A negotiation ended {@code agreed} or {@code modified} with an interface that differs from
   * ours: the agreed interface is proposed as ours.
   */
  NEGOTIATION_OUTCOME("negotiationOutcome"),

  /**
   * Our interface section changed since the body was filed ({@code depBodyDrift} ours): the
   * refreshed body is proposed to the provider.
   */
  BODY_REFRESH("bodyRefresh"),

  /** The provider added a member to a filed group ({@code depAddedTodo}). */
  MEMBER_ADDED("memberAdded"),

  /** A filed todo was deleted ({@code depRefDeleted}): refile it, or mark the entry refused. */
  TODO_DELETED("todoDeleted");

  /** The kind as the plan writes it. */
  public final String value;

  SpecDepProposalKind(String value) {
    this.value = value;
  }
}
