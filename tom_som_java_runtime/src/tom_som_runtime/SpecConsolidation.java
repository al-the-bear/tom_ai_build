package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** What {@link SpecConsolidate#consolidate} answers. */
public final class SpecConsolidation {
  /** The product, or null. */
  public final String product;
  /** The major, from the released releases' versions; null when none was released. */
  public final Integer major;
  /** The released releases consolidated, in version order. */
  public final List<String> releases;
  /** The ones left out (not released), by their document's name. */
  public final List<String> leftOut;
  /** Per feature: what delivered it. */
  public final List<SpecConsolidatedEntry> features;
  /** Per requirement: what delivered it. */
  public final List<SpecConsolidatedEntry> requirements;
  /** Per stage: what delivered it. */
  public final List<SpecConsolidatedEntry> stages;
  /** Per change item of the releases, at its original release. */
  public final List<SpecConsolidatedItem> items;
  /** What was planned and not delivered. */
  public final SpecNotDelivered notDelivered;
  /** The dependency changes open in the newest released {@code PRM}. */
  public final List<Map<String, Object>> openDependencyChanges;
  /** The findings, by code, release and what they concern. */
  public final List<SpecConsolidationFinding> findings;

  /** A view of the given values. */
  public SpecConsolidation(
      String product,
      Integer major,
      List<String> releases,
      List<String> leftOut,
      List<SpecConsolidatedEntry> features,
      List<SpecConsolidatedEntry> requirements,
      List<SpecConsolidatedEntry> stages,
      List<SpecConsolidatedItem> items,
      SpecNotDelivered notDelivered,
      List<Map<String, Object>> openDependencyChanges,
      List<SpecConsolidationFinding> findings) {
    this.product = product;
    this.major = major;
    this.releases = List.copyOf(releases);
    this.leftOut = List.copyOf(leftOut);
    this.features = List.copyOf(features);
    this.requirements = List.copyOf(requirements);
    this.stages = List.copyOf(stages);
    this.items = List.copyOf(items);
    this.notDelivered = notDelivered;
    this.openDependencyChanges = List.copyOf(openDependencyChanges);
    this.findings = List.copyOf(findings);
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("product", product);
    out.put("major", major);
    out.put("releases", new ArrayList<>(releases));
    out.put("leftOut", new ArrayList<>(leftOut));
    out.put("features", entries(features));
    out.put("requirements", entries(requirements));
    out.put("stages", entries(stages));
    List<Object> is = new ArrayList<>();
    for (SpecConsolidatedItem i : items) {
      is.add(i.toJson());
    }
    out.put("items", is);
    out.put("notDelivered", notDelivered.toJson());
    out.put("openDependencyChanges", new ArrayList<>(openDependencyChanges));
    List<Object> fs = new ArrayList<>();
    for (SpecConsolidationFinding f : findings) {
      fs.add(f.toJson());
    }
    out.put("findings", fs);
    return out;
  }

  private static List<Object> entries(List<SpecConsolidatedEntry> es) {
    List<Object> out = new ArrayList<>();
    for (SpecConsolidatedEntry e : es) {
      out.add(e.toJson());
    }
    return out;
  }
}
