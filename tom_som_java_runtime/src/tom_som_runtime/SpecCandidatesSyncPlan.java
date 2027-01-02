package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * The plan of the candidates sync ({@link SpecCandidatesSync}): the groups to make sure of, the
 * candidates to create, update, move and cancel, and what the sync could not resolve. Every list
 * holds JSON maps in the shape of the schema {@code candidates-sync-plan/1.0}.
 */
public final class SpecCandidatesSyncPlan {
  /** The product's quest. */
  public final String quest;
  /** The product. */
  public final String product;
  /** The Blueprint as a candidate's {@code source} names it ({@code blueprintSource}). */
  public final String blueprint;
  /** The id stem of the candidates it files ({@link SpecCandidatesSync#candidatesSyncIdStem}). */
  public final String idStem;
  /** The product's open candidates group ({@code <quest>/<id>}), or null when it has none. */
  public final String candidatesGroup;
  /** The released releases it read, {@code <product>@<version>}. */
  public final List<String> releases;
  /** The groups to make sure of. */
  public final List<Map<String, Object>> ensureGroups;
  /** The candidates to create. */
  public final List<Map<String, Object>> create;
  /** The fields to set on existing candidates and groups. */
  public final List<Map<String, Object>> update;
  /** The candidates and groups to move into another group. */
  public final List<Map<String, Object>> move;
  /** The candidates and groups to cancel. */
  public final List<Map<String, Object>> cancel;
  /** What the sync could not resolve. */
  public final List<Map<String, Object>> findings;

  /** Every part. */
  public SpecCandidatesSyncPlan(
      String quest,
      String product,
      String blueprint,
      String idStem,
      String candidatesGroup,
      List<String> releases,
      List<Map<String, Object>> ensureGroups,
      List<Map<String, Object>> create,
      List<Map<String, Object>> update,
      List<Map<String, Object>> move,
      List<Map<String, Object>> cancel,
      List<Map<String, Object>> findings) {
    this.quest = quest;
    this.product = product;
    this.blueprint = blueprint;
    this.idStem = idStem;
    this.candidatesGroup = candidatesGroup;
    this.releases = releases;
    this.ensureGroups = ensureGroups;
    this.create = create;
    this.update = update;
    this.move = move;
    this.cancel = cancel;
    this.findings = findings;
  }

  /** Whether the plan changes nothing: the candidates group is level. */
  public boolean isEmpty() {
    return ensureGroups.isEmpty()
        && create.isEmpty()
        && update.isEmpty()
        && move.isEmpty()
        && cancel.isEmpty();
  }

  /** The plan file's JSON ({@code candidates-sync-plan/1.0}). */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("format", SpecCandidatesSync.CANDIDATES_SYNC_PLAN_FORMAT);
    out.put("formatVersion", SpecCandidatesSync.CANDIDATES_SYNC_PLAN_VERSION);
    out.put("quest", quest);
    out.put("product", product);
    out.put("blueprint", blueprint);
    out.put("idStem", idStem);
    out.put("candidatesGroup", candidatesGroup);
    out.put("releases", new ArrayList<Object>(releases));
    out.put("ensureGroups", new ArrayList<Object>(ensureGroups));
    out.put("create", new ArrayList<Object>(create));
    out.put("update", new ArrayList<Object>(update));
    out.put("move", new ArrayList<Object>(move));
    out.put("cancel", new ArrayList<Object>(cancel));
    out.put("findings", new ArrayList<Object>(findings));
    return out;
  }
}
