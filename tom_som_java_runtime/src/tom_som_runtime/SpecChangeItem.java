package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * One change item of a release's change set ({@code CHI}), {@code CHI-ITEM-<n>}.
 * Every value as written, {@code null} when absent; the comma-separated
 * references as their items ({@link SpecRelease#splitReleaseList}).
 */
public final class SpecChangeItem {
  /** The item's path. */
  public final String path;
  /** The item's effective section id, {@code CHI-ITEM-<n>}. */
  public final String id;
  /** The item's title: its headline. */
  public final String title;
  /** Its category ({@link SpecReleaseChecks#CHANGE_CATEGORIES}). */
  public final String category;
  /** The todo it was planned from. */
  public final String todo;
  /** Where it came from. */
  public final String source;
  /** Its status ({@code proposed} ... {@code delivered}, {@code dropped}, {@code moved}). */
  public final String status;
  /** Why it has its status. */
  public final String statusReason;
  /** The item of a replayed release it replaces, {@code <version>:CHI-ITEM-<n>}. */
  public final String replaces;
  /** The Blueprint features it names. */
  public final List<String> features;
  /** The Blueprint requirements it names. */
  public final List<String> requirements;
  /** The Blueprint stages it names. */
  public final List<String> stages;
  /** Its intended effect. */
  public final String intendedEffect;
  /** What it excludes. */
  public final String exclusions;
  /** Its user-visible outcome. */
  public final String userVisibleOutcome;
  /** The defect detail of a category F item; {@code null} when it holds nothing. */
  public final SpecDefectDetail defect;

  /** The item of the given values; the lists are copied (unmodifiable). */
  public SpecChangeItem(
      String path,
      String id,
      String title,
      String category,
      String todo,
      String source,
      String status,
      String statusReason,
      String replaces,
      List<String> features,
      List<String> requirements,
      List<String> stages,
      String intendedEffect,
      String exclusions,
      String userVisibleOutcome,
      SpecDefectDetail defect) {
    this.path = path;
    this.id = id;
    this.title = title;
    this.category = category;
    this.todo = todo;
    this.source = source;
    this.status = status;
    this.statusReason = statusReason;
    this.replaces = replaces;
    this.features = List.copyOf(features);
    this.requirements = List.copyOf(requirements);
    this.stages = List.copyOf(stages);
    this.intendedEffect = intendedEffect;
    this.exclusions = exclusions;
    this.userVisibleOutcome = userVisibleOutcome;
    this.defect = defect;
  }

  /** The path of the item's form. */
  public String formPath() {
    return path + "/content";
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("path", path);
    out.put("id", id);
    out.put("title", title);
    out.put("category", category);
    out.put("todo", todo);
    out.put("source", source);
    out.put("features", features);
    out.put("requirements", requirements);
    out.put("stages", stages);
    out.put("status", status);
    out.put("statusReason", statusReason);
    out.put("replaces", replaces);
    out.put("intendedEffect", intendedEffect);
    out.put("exclusions", exclusions);
    out.put("userVisibleOutcome", userVisibleOutcome);
    out.put("defect", defect == null ? null : defect.toJson());
    return out;
  }
}
