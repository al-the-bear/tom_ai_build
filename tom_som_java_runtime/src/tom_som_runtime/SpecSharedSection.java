package tom_som_runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** One entry of a shared sections register ({@code SHSEC}). */
public final class SpecSharedSection {
  /** The entry's path. */
  public final String path;

  /** Its id ({@code SHSEC-SHAR-<n>}). */
  public final String id;

  /** The share's name: the entry's headline. */
  public final String name;

  /** The form's value {@code localSection} as written. */
  public final String localSection;

  /** The form's value {@code partnerProduct} as written. */
  public final String partnerProduct;

  /** The form's value {@code partnerSection} as written. */
  public final String partnerSection;

  /** The form's value {@code role} as written. */
  public final String role;

  /** {@code equal} (the default when empty) or {@code subset}. */
  public final String relation;

  /** The release whose agreed extract holds the last agreed state; null before. */
  public final String agreedVersion;

  /** Every part ({@code relation} null: {@code equal}). */
  public SpecSharedSection(
      String path,
      String id,
      String name,
      String localSection,
      String partnerProduct,
      String partnerSection,
      String role,
      String relation,
      String agreedVersion) {
    this.path = path;
    this.id = id;
    this.name = name;
    this.localSection = localSection;
    this.partnerProduct = partnerProduct;
    this.partnerSection = partnerSection;
    this.role = role;
    this.relation = relation == null ? "equal" : relation;
    this.agreedVersion = agreedVersion;
  }

  /** The path of the entry's form. */
  public String formPath() {
    return path + "/content";
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("path", path);
    out.put("id", id);
    out.put("name", name);
    out.put("localSection", localSection);
    out.put("partnerProduct", partnerProduct);
    out.put("partnerSection", partnerSection);
    out.put("relation", relation);
    out.put("role", role);
    out.put("agreedVersion", agreedVersion);
    return out;
  }
}
