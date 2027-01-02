package tom_som_runtime;

import java.util.List;

/** The options of {@link SpecCandidatesSync#planCandidatesSync}. */
public final class SpecCandidatesSyncOptions {
  /** The product's quest; every candidate is created there. */
  public final String quest;
  /** The product. */
  public final String product;
  /** The Blueprint as a candidate's {@code source} names it. */
  public final String blueprintSource;
  /**
   * The product's releases: those with status {@code released} count for the stages and features
   * they delivered, those in work for their scope, and every one not withdrawn for its dependency
   * changes.
   */
  public final List<SpecRelease> releases;
  /** The snapshot of the quests' todos. */
  public final List<SpecDepTodo> todos;

  /** The options for {@code quest}, {@code product} and {@code blueprintSource}, the rest empty. */
  public SpecCandidatesSyncOptions(String quest, String product, String blueprintSource) {
    this(quest, product, blueprintSource, null, null);
  }

  /** Every option; a null list is empty. */
  public SpecCandidatesSyncOptions(
      String quest,
      String product,
      String blueprintSource,
      List<SpecRelease> releases,
      List<SpecDepTodo> todos) {
    this.quest = quest;
    this.product = product;
    this.blueprintSource = blueprintSource;
    this.releases = releases == null ? List.of() : List.copyOf(releases);
    this.todos = todos == null ? List.of() : List.copyOf(todos);
  }
}
