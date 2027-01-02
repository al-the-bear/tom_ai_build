package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** The verdict on one shared section ({@link SpecSyncCheck#syncCheck}). */
public final class SpecSyncSectionResult {
  /** The register entry's id on the side that declares it. */
  public final String section;

  /** {@code ours} or {@code partner} (an entry only the partner's register holds). */
  public final String side;

  /** The section's path in our specification. */
  public final String ourPath;

  /** The section's path in the partner's specification. */
  public final String partnerPath;

  /** The relation as declared: {@code equal} or {@code subset}. */
  public final String relation;

  /** Our role as declared: {@code provider} or {@code consumer}. */
  public final String role;

  /** The verdict. */
  public final SpecSyncVerdict verdict;

  /** Why, for {@code oneSided}, {@code notComparable} and {@code partnerUnavailable}. */
  public final String reason;

  /** The differences. */
  public final List<SpecSyncDiffEntry> entries;

  /** The places only one side's model version has, relative to the section. */
  public final List<String> notComparable;

  /** The change items the section's headings name on our side. */
  public final List<String> ourChangeItems;

  /** The change items the section's headings name on the partner's side. */
  public final List<String> partnerChangeItems;

  /** Whether an agreed version was compared with. */
  public final boolean agreed;

  /** Every part; null lists are empty, a null relation {@code equal}. */
  public SpecSyncSectionResult(
      String section,
      String side,
      String ourPath,
      String partnerPath,
      String relation,
      String role,
      SpecSyncVerdict verdict,
      String reason,
      List<SpecSyncDiffEntry> entries,
      List<String> notComparable,
      List<String> ourChangeItems,
      List<String> partnerChangeItems,
      boolean agreed) {
    this.section = section;
    this.side = side;
    this.ourPath = ourPath;
    this.partnerPath = partnerPath;
    this.relation = relation == null ? "equal" : relation;
    this.role = role;
    this.verdict = verdict;
    this.reason = reason;
    this.entries = entries == null ? List.of() : List.copyOf(entries);
    this.notComparable = notComparable == null ? List.of() : List.copyOf(notComparable);
    this.ourChangeItems = ourChangeItems == null ? List.of() : List.copyOf(ourChangeItems);
    this.partnerChangeItems =
        partnerChangeItems == null ? List.of() : List.copyOf(partnerChangeItems);
    this.agreed = agreed;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("section", section);
    out.put("side", side);
    out.put("ourPath", ourPath);
    out.put("partnerPath", partnerPath);
    out.put("relation", relation);
    out.put("role", role);
    out.put("verdict", verdict.value);
    out.put("reason", reason);
    out.put("agreed", agreed);
    List<Object> e = new ArrayList<>();
    for (SpecSyncDiffEntry x : entries) {
      e.add(x.toJson());
    }
    out.put("entries", e);
    out.put("notComparable", notComparable);
    out.put("ourChangeItems", ourChangeItems);
    out.put("partnerChangeItems", partnerChangeItems);
    return out;
  }
}
