package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * The plan of the dependency update ({@link SpecDepUpdate}): what the extension applies on the todo
 * side, what the update derived, and what it wrote into the {@code PRM}. Every list holds JSON maps
 * in the shape of the schema {@code dependency-update-plan/1.0}.
 */
public final class SpecDepUpdatePlan {
  /** The release ({@code <product>@<version>}). */
  public final String release;
  /** The {@code PRM} as a {@code source} names it ({@code prmSource}). */
  public final String prm;
  /** The owner's quest ({@code ownerQuest}). */
  public final String ownerQuest;
  /** The id stem of the todos it files ({@code idStem}). */
  public final String idStem;
  /** Todos to create. */
  public final List<Map<String, Object>> create;
  /** Fields to set on existing todos. */
  public final List<Map<String, Object>> update;
  /** Reference todos to place in other quests. */
  public final List<Map<String, Object>> place;
  /** Proposals for a person. */
  public final List<Map<String, Object>> proposals;
  /** Messages to other quests' quest masters. */
  public final List<Map<String, Object>> messages;
  /** The takeable features and ready stages, never written. */
  public final Map<String, Object> derived;
  /** What this run wrote into the {@code PRM} ({@code prmWrites}: entry, field, old, new). */
  public final List<Map<String, Object>> prmWrites;
  /** The double check after the writes. */
  public final SpecDepCheckResult check;

  /** Every part. */
  public SpecDepUpdatePlan(
      String release,
      String prm,
      String ownerQuest,
      String idStem,
      List<Map<String, Object>> create,
      List<Map<String, Object>> update,
      List<Map<String, Object>> place,
      List<Map<String, Object>> proposals,
      List<Map<String, Object>> messages,
      Map<String, Object> derived,
      List<Map<String, Object>> prmWrites,
      SpecDepCheckResult check) {
    this.release = release;
    this.prm = prm;
    this.ownerQuest = ownerQuest;
    this.idStem = idStem;
    this.create = create;
    this.update = update;
    this.place = place;
    this.proposals = proposals;
    this.messages = messages;
    this.derived = derived;
    this.prmWrites = prmWrites;
    this.check = check;
  }

  /** The plan file's JSON ({@code dependency-update-plan/1.0}). */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("format", SpecDepUpdate.DEP_UPDATE_PLAN_FORMAT);
    out.put("formatVersion", SpecDepUpdate.DEP_UPDATE_PLAN_VERSION);
    out.put("release", release);
    out.put("prm", prm);
    out.put("ownerQuest", ownerQuest);
    out.put("idStem", idStem);
    out.put("create", create);
    out.put("update", update);
    out.put("place", place);
    out.put("proposals", proposals);
    out.put("messages", messages);
    out.put("derived", derived);
    out.put("prmWrites", prmWrites);
    out.put("check", check.toJson());
    return out;
  }
}
