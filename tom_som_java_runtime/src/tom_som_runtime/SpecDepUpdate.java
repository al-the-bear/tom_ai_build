package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * The dependency update's parts the round end reads ({@code spec_dep_update.dart}): the media
 * type of the dependency changes and the planning writes among an embedded value's changes.
 */
public final class SpecDepUpdate {
  private SpecDepUpdate() {}

  /** The media type of the release document's dependency changes (dependency change 1.2). */
  public static final String DEP_CHANGES_MEDIA_TYPE =
      "application/vnd.tom.tomspecs.dependency-changes+yaml";

  /**
   * The places of an entry the dependency update writes as planning state, never a change of the
   * specification ({@link #specPlanningWrites}).
   */
  public static final List<String> DEP_PLANNING_PLACES =
      List.of(
          "/spec/generated",
          "/spec/state",
          "/spec/plannedAvailability",
          "/spec/providerRelease",
          "/spec/providerReleaseStatus");

  /**
   * The planning writes among {@code changes}, the changes of an embedded value of the content
   * {@code def} ({@link SpecVersionCompare#diffEmbeddedValues}): by index, the changes of every
   * entry of the dependency changes whose changes are all at or below a {@link
   * #DEP_PLANNING_PLACES} place. An entry added or removed whole, or one with any other change,
   * contributes none. Empty for any other value.
   */
  public static Set<Integer> specPlanningWrites(
      SpecEmbeddedContent def, List<SpecEmbeddedChange> changes) {
    Set<Integer> out = new LinkedHashSet<>();
    if (def == null || !DEP_CHANGES_MEDIA_TYPE.equals(def.mediaType)) {
      return out;
    }
    Map<String, List<Integer>> byEntry = new LinkedHashMap<>();
    Set<String> mixed = new LinkedHashSet<>();
    for (int i = 0; i < changes.size(); i++) {
      String key = changes.get(i).key;
      if (key == null) {
        continue;
      }
      byEntry.computeIfAbsent(key, k -> new ArrayList<>()).add(i);
      if (!atPlace(changes.get(i).pointer)) {
        mixed.add(key);
      }
    }
    for (Map.Entry<String, List<Integer>> e : byEntry.entrySet()) {
      if (!mixed.contains(e.getKey())) {
        out.addAll(e.getValue());
      }
    }
    return out;
  }

  private static boolean atPlace(String pointer) {
    for (String p : DEP_PLANNING_PLACES) {
      if (pointer.equals(p) || pointer.startsWith(p + "/")) {
        return true;
      }
    }
    return false;
  }
}
