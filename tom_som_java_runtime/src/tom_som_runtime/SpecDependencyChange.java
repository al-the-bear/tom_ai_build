package tom_som_runtime;

import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * One dependency change of a release (an entry of the embedded {@code DEPCH}
 * list, {@code DEP-<n>}): a todo of item type {@code dependency-change} with
 * the specification's fields under {@code spec}. Every scalar as its text
 * ({@link SpecRelease}), {@code null} when absent.
 */
public final class SpecDependencyChange {
  /** The path of the embedded list's content leaf. */
  public final String path;
  /** The entry's id, {@code DEP-<n>} ({@code ""} when it has none). */
  public final String id;
  /** The entry's title. */
  public final String title;
  /** The entry's todo status. */
  public final String status;
  /** The entry's due date. */
  public final String due;
  /** {@code spec.provider}: a provider id of the release. */
  public final String provider;
  /** {@code spec.form}. */
  public final String form;
  /** {@code spec.interface}: a document path of the interface. */
  public final String interfacePath;
  /** {@code spec.neededBy.changeItems}. */
  public final List<String> neededByChangeItems;
  /** {@code spec.neededBy.features}. */
  public final List<String> neededByFeatures;
  /** {@code spec.neededBy.stages}. */
  public final List<String> neededByStages;
  /**
   * {@code spec.neededBy.deferred} (dependency change 1.5): the Blueprint's
   * deferred scope items ({@code DFSCP-…}) that wait for the change.
   */
  public final List<String> neededByDeferred;
  /** {@code spec.neededBy.byContract}. */
  public final String byContract;
  /** {@code spec.neededBy.byImplementation}. */
  public final String byImplementation;
  /** {@code spec.neededBy.release}: {@code <product>@<version>} or a version alone. */
  public final String neededByRelease;
  /** {@code spec.state}. */
  public final String state;
  /** {@code spec.plannedAvailability}, which the dependency update writes. */
  public final String plannedAvailability;
  /** {@code spec.providerRelease}. */
  public final String providerRelease;
  /** {@code spec.providerReleaseStatus}. */
  public final String providerReleaseStatus;
  /** {@code spec.changeItems}: {@code <product>@<version>#CHI-ITEM-<n>} entries. */
  public final List<String> changeItems;
  /** {@code spec.generated}: the todos a dependency update filed. */
  public final List<SpecGeneratedTodo> generated;
  /** The parsed entry, its keys as text, in its order (not part of {@link #toJson}). */
  public final Map<String, Object> entry;

  /** The entry of the given values; the lists and the map are copied (unmodifiable). */
  public SpecDependencyChange(
      String path,
      String id,
      String title,
      String status,
      String due,
      String provider,
      String form,
      String interfacePath,
      List<String> neededByChangeItems,
      List<String> neededByFeatures,
      List<String> neededByStages,
      List<String> neededByDeferred,
      String byContract,
      String byImplementation,
      String neededByRelease,
      String state,
      String plannedAvailability,
      String providerRelease,
      String providerReleaseStatus,
      List<String> changeItems,
      List<SpecGeneratedTodo> generated,
      Map<String, Object> entry) {
    this.path = path;
    this.id = id;
    this.title = title;
    this.status = status;
    this.due = due;
    this.provider = provider;
    this.form = form;
    this.interfacePath = interfacePath;
    this.neededByChangeItems = List.copyOf(neededByChangeItems);
    this.neededByFeatures = List.copyOf(neededByFeatures);
    this.neededByStages = List.copyOf(neededByStages);
    this.neededByDeferred = List.copyOf(neededByDeferred);
    this.byContract = byContract;
    this.byImplementation = byImplementation;
    this.neededByRelease = neededByRelease;
    this.state = state;
    this.plannedAvailability = plannedAvailability;
    this.providerRelease = providerRelease;
    this.providerReleaseStatus = providerReleaseStatus;
    this.changeItems = List.copyOf(changeItems);
    this.generated = List.copyOf(generated);
    this.entry = Collections.unmodifiableMap(new LinkedHashMap<>(entry));
  }

  /** The entry's address, {@code <path>#DEP-<n>}. */
  public String address() {
    return path + "#" + id;
  }

  /**
   * The product {@link #neededByRelease} names, or {@code null} when it names a
   * version alone (this product) or nothing.
   */
  public String neededByProduct() {
    if (neededByRelease == null) {
      return null;
    }
    int at = neededByRelease.indexOf('@');
    return at < 0 ? null : neededByRelease.substring(0, at);
  }

  /** The version {@link #neededByRelease} names, or {@code null} without one. */
  public String neededByVersion() {
    if (neededByRelease == null) {
      return null;
    }
    return neededByRelease.substring(neededByRelease.indexOf('@') + 1);
  }

  /**
   * Whether the entry is needed by a release other than {@code version}: it
   * names one in {@link #neededByRelease} and that is not {@code version}. Such
   * an entry is filed but counts for that release, not for {@code version}'s
   * gate.
   */
  public boolean neededByOtherRelease(String version) {
    String v = neededByVersion();
    return v != null && !v.isEmpty() && !v.equals(version);
  }

  /** The canonical JSON form (without the parsed entry). */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("id", id);
    out.put("title", title);
    out.put("status", status);
    out.put("due", due);
    out.put("provider", provider);
    out.put("form", form);
    out.put("interface", interfacePath);
    Map<String, Object> neededBy = new LinkedHashMap<>();
    neededBy.put("changeItems", neededByChangeItems);
    neededBy.put("features", neededByFeatures);
    neededBy.put("stages", neededByStages);
    neededBy.put("deferred", neededByDeferred);
    neededBy.put("byContract", byContract);
    neededBy.put("byImplementation", byImplementation);
    neededBy.put("release", neededByRelease);
    out.put("neededBy", neededBy);
    out.put("state", state);
    out.put("plannedAvailability", plannedAvailability);
    out.put("providerRelease", providerRelease);
    out.put("providerReleaseStatus", providerReleaseStatus);
    out.put("changeItems", changeItems);
    List<Object> g = new ArrayList<>();
    for (SpecGeneratedTodo t : generated) {
      g.add(t.toJson());
    }
    out.put("generated", g);
    return out;
  }
}
