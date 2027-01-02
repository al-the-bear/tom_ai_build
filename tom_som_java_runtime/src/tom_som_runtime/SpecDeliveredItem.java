package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/**
 * One change item's delivery ({@code DELITE}). The flags are {@code null} when
 * not written (or not {@code true} / {@code false}).
 */
public final class SpecDeliveredItem {
  /** The item's path. */
  public final String path;
  /** The item's effective section id. */
  public final String id;
  /** The change item delivered. */
  public final String changeItem;
  /** Whether it is recorded delivered. */
  public final Boolean delivered;
  /** Whether it is released. */
  public final Boolean released;
  /** Whether its acceptance passed. */
  public final Boolean acceptancePassed;
  /** Whether its dependencies are in production. */
  public final Boolean dependenciesInProduction;
  /** Whether it is enabled for users. */
  public final Boolean enabledForUsers;
  /** Whether its documentation is updated. */
  public final Boolean documentationUpdated;

  /** The entry of the given values. */
  public SpecDeliveredItem(
      String path,
      String id,
      String changeItem,
      Boolean delivered,
      Boolean released,
      Boolean acceptancePassed,
      Boolean dependenciesInProduction,
      Boolean enabledForUsers,
      Boolean documentationUpdated) {
    this.path = path;
    this.id = id;
    this.changeItem = changeItem;
    this.delivered = delivered;
    this.released = released;
    this.acceptancePassed = acceptancePassed;
    this.dependenciesInProduction = dependenciesInProduction;
    this.enabledForUsers = enabledForUsers;
    this.documentationUpdated = documentationUpdated;
  }

  /** The five conditions by field name, in the model's order. */
  public Map<String, Boolean> conditions() {
    Map<String, Boolean> out = new LinkedHashMap<>();
    out.put("released", released);
    out.put("acceptancePassed", acceptancePassed);
    out.put("dependenciesInProduction", dependenciesInProduction);
    out.put("enabledForUsers", enabledForUsers);
    out.put("documentationUpdated", documentationUpdated);
    return out;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("path", path);
    out.put("id", id);
    out.put("changeItem", changeItem);
    out.put("delivered", delivered);
    out.putAll(conditions());
    return out;
  }
}
