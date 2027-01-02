package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** What {@link SpecSyncCheck#syncCheck} answers. */
public final class SpecSyncResult {
  /** Our product. */
  public final String product;

  /** The partner's product. */
  public final String partnerProduct;

  /** Whether the partner's documents were given. */
  public final boolean partnerAvailable;

  /** One result per shared section: ours in register order, then the partner's unpaired ones. */
  public final List<SpecSyncSectionResult> sections;

  /** Every part. */
  public SpecSyncResult(
      String product,
      String partnerProduct,
      boolean partnerAvailable,
      List<SpecSyncSectionResult> sections) {
    this.product = product;
    this.partnerProduct = partnerProduct;
    this.partnerAvailable = partnerAvailable;
    this.sections = List.copyOf(sections);
  }

  /** Whether every section is {@code equal} or {@code notComparable}. */
  public boolean clean() {
    for (SpecSyncSectionResult s : sections) {
      if (!SpecSyncCheck.SYNC_CLEAN_VERDICTS.contains(s.verdict)) {
        return false;
      }
    }
    return true;
  }

  /** The number of sections per verdict, every verdict named. */
  public Map<String, Integer> counts() {
    Map<String, Integer> out = new LinkedHashMap<>();
    for (SpecSyncVerdict v : SpecSyncVerdict.values()) {
      int n = 0;
      for (SpecSyncSectionResult s : sections) {
        if (s.verdict == v) {
          n++;
        }
      }
      out.put(v.value, n);
    }
    return out;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("product", product);
    out.put("partnerProduct", partnerProduct);
    out.put("partnerAvailable", partnerAvailable);
    out.put("clean", clean());
    out.put("counts", new LinkedHashMap<String, Object>(counts()));
    List<Object> s = new ArrayList<>();
    for (SpecSyncSectionResult x : sections) {
      s.add(x.toJson());
    }
    out.put("sections", s);
    return out;
  }
}
