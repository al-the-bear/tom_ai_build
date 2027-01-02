package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * The options of {@link SpecDepUpdate#planDependencyUpdate} and {@link
 * SpecDepUpdate#applyDependencyUpdate}.
 */
public final class SpecDepUpdateOptions {
  /** The todo snapshot. */
  public final List<SpecDepTodo> todos;
  /** The owning product's quest ({@code ownerQuest}); every todo is created there. */
  public final String ownerQuest;
  /**
   * The {@code PRM} as a {@code source} names it ({@code prmSource}, {@code
   * <product-folder>/releases/<version>/<file>}); its last segment is the check's {@code prmFile}.
   */
  public final String prmSource;
  /**
   * The current interface extract of each entry ({@code interfaceBodies}, {@code DEP-<n>} →
   * fragment text): the body of what is filed and the {@code ours} side of a proposal.
   */
  public final Map<String, String> interfaceBodies;
  /**
   * The status of a TomSpecs provider's release in its {@code PRM} ({@code providerReleases}), by
   * {@code <product>@<version>}.
   */
  public final Map<String, String> providerReleases;
  /**
   * The date of our phases ({@code phaseDates}, {@code phase4} → {@code YYYY-MM-DD}) a filed
   * todo's {@code due} is taken from ({@code byContract}, {@code byImplementation}); a phase
   * without a date files no {@code due}.
   */
  public final Map<String, String> phaseDates;
  /** The check's unreadable todo files. */
  public final List<String> unreadable;
  /** The check's other open releases of the product. */
  public final List<SpecRelease> otherReleases;
  /** The check's excused entries. */
  public final Set<String> excusedEntries;
  /** The gate the check runs before, or null. */
  public final String gate;
  /** The integration specification at a commit, by commit. */
  public final Map<String, SpecDocument> integrationAt;

  /** The options for {@code todos}, {@code ownerQuest} and {@code prmSource}, the rest empty. */
  public SpecDepUpdateOptions(List<SpecDepTodo> todos, String ownerQuest, String prmSource) {
    this(todos, ownerQuest, prmSource, null, null, null, null, null, null, null, null);
  }

  /** Every option; a null list, set or map is empty. */
  public SpecDepUpdateOptions(
      List<SpecDepTodo> todos,
      String ownerQuest,
      String prmSource,
      Map<String, String> interfaceBodies,
      Map<String, String> providerReleases,
      Map<String, String> phaseDates,
      List<String> unreadable,
      List<SpecRelease> otherReleases,
      Set<String> excusedEntries,
      String gate,
      Map<String, SpecDocument> integrationAt) {
    this.todos = todos == null ? List.of() : List.copyOf(todos);
    this.ownerQuest = ownerQuest;
    this.prmSource = prmSource;
    this.interfaceBodies = copy(interfaceBodies);
    this.providerReleases = copy(providerReleases);
    this.phaseDates = copy(phaseDates);
    this.unreadable = unreadable == null ? List.of() : List.copyOf(unreadable);
    this.otherReleases = otherReleases == null ? List.of() : List.copyOf(otherReleases);
    this.excusedEntries =
        excusedEntries == null ? new LinkedHashSet<>() : new LinkedHashSet<>(excusedEntries);
    this.gate = gate;
    this.integrationAt =
        integrationAt == null ? new LinkedHashMap<>() : new LinkedHashMap<>(integrationAt);
  }

  private static Map<String, String> copy(Map<String, String> m) {
    return m == null ? new LinkedHashMap<>() : new LinkedHashMap<>(m);
  }
}
