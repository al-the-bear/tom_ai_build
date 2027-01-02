package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/** The options of {@link SpecDepCheck#checkDependencies}. */
public final class SpecDepCheckOptions {
  /** The todo snapshot. */
  public final List<SpecDepTodo> todos;
  /** The todo files that did not parse ({@code todoFileUnreadable}). */
  public final List<String> unreadable;
  /**
   * The product's other open {@code PRM}s ({@code --prm-set}): a generated todo whose {@code source}
   * names one of their entries is accepted when that entry names the same interface and the body
   * shows no drift.
   */
  public final List<SpecRelease> otherReleases;
  /** The entry ids absent at {@code --since}, never {@code depNotFiled}. */
  public final Set<String> excusedEntries;
  /** The gate the check runs before ({@code G3.2}, {@code GR}, …), or null; decides {@code depNotAvailable} by phase. */
  public final String gate;
  /** The file name of the {@code PRM} a generated todo's {@code source} ends with before {@code #DEP-<n>}, or null. */
  public final String prmFile;
  /** The integration specification at a commit, by commit, for the side of a drift. */
  public final Map<String, SpecDocument> integrationAt;

  /** The options for {@code todos}, every other option at its default. */
  public SpecDepCheckOptions(List<SpecDepTodo> todos) {
    this(todos, null, null, null, null, null, null);
  }

  /** Every option; a null list, set or map is empty. */
  public SpecDepCheckOptions(
      List<SpecDepTodo> todos,
      List<String> unreadable,
      List<SpecRelease> otherReleases,
      Set<String> excusedEntries,
      String gate,
      String prmFile,
      Map<String, SpecDocument> integrationAt) {
    this.todos = todos == null ? List.of() : List.copyOf(todos);
    this.unreadable = unreadable == null ? List.of() : List.copyOf(unreadable);
    this.otherReleases = otherReleases == null ? List.of() : List.copyOf(otherReleases);
    this.excusedEntries =
        excusedEntries == null ? Set.of() : new LinkedHashSet<>(excusedEntries);
    this.gate = gate;
    this.prmFile = prmFile;
    this.integrationAt =
        integrationAt == null ? Map.of() : new LinkedHashMap<>(integrationAt);
  }
}
