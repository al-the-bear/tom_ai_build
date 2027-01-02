package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** A synchronization point of a release ({@code SYNPOI}), {@code SYNPOI-SYNC-<n>}. */
public final class SpecSyncPoint {
  /** The item's path. */
  public final String path;
  /** The item's effective section id. */
  public final String id;
  /** The partner product: a provider id ({@code PRV-PROV-<n>}). */
  public final String partnerProduct;
  /** The partner's release. */
  public final String partnerRelease;
  /** The point's position, as written. */
  public final String position;
  /** Its state, as written. */
  public final String state;
  /** The date it was agreed. */
  public final String agreedDate;
  /** The decision taken. */
  public final String decision;
  /** The shared sections it names (the {@code refs} of its shared-sections form). */
  public final List<String> sharedSections;
  /**
   * The path of its shared-sections form; {@code null} when the model declares
   * none. Not part of {@link #toJson}.
   */
  public final String sharedSectionsPath;

  /** The point of the given values; the list is copied (unmodifiable). */
  public SpecSyncPoint(
      String path,
      String id,
      String partnerProduct,
      String partnerRelease,
      String position,
      String state,
      String agreedDate,
      String decision,
      List<String> sharedSections,
      String sharedSectionsPath) {
    this.path = path;
    this.id = id;
    this.partnerProduct = partnerProduct;
    this.partnerRelease = partnerRelease;
    this.position = position;
    this.state = state;
    this.agreedDate = agreedDate;
    this.decision = decision;
    this.sharedSections = List.copyOf(sharedSections);
    this.sharedSectionsPath = sharedSectionsPath;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("path", path);
    out.put("id", id);
    out.put("partnerProduct", partnerProduct);
    out.put("partnerRelease", partnerRelease);
    out.put("position", position);
    out.put("state", state);
    out.put("agreedDate", agreedDate);
    out.put("decision", decision);
    out.put("sharedSections", sharedSections);
    return out;
  }
}
