package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** One round of a section's history. */
public final class SpecSectionRound {
  /** The report it comes from. */
  public final SpecChangeReport report;

  /** The section as the report holds it. */
  public final SpecChangeReportSection section;

  /** The report's changes of the section, in the report's order. */
  public final List<Map<String, Object>> changes;

  /** A round. */
  public SpecSectionRound(
      SpecChangeReport report, SpecChangeReportSection section, List<Map<String, Object>> changes) {
    this.report = report;
    this.section = section;
    this.changes = List.copyOf(changes);
  }

  /** The change items of its changes, in order, each once. */
  public List<String> changeItems() {
    List<String> items = new ArrayList<>();
    for (Map<String, Object> c : changes) {
      for (Object i : (List<?>) c.get("changeItems")) {
        if (!items.contains((String) i)) {
          items.add((String) i);
        }
      }
    }
    return items;
  }

  /** How many of its changes were made without a mark. */
  public int unattributed() {
    int n = 0;
    for (Map<String, Object> c : changes) {
      if (Boolean.TRUE.equals(c.get("unattributed"))) {
        n++;
      }
    }
    return n;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("report", report.name);
    out.put("round", report.round());
    out.put("step", report.step());
    out.put("fromCommit", report.fromCommit());
    out.put("toCommit", report.toCommit());
    out.put("path", section.path);
    out.put("chain", section.chain);
    out.put("changeItems", new ArrayList<Object>(changeItems()));
    out.put("unattributed", unattributed());
    out.put("added", section.start == null);
    out.put("removed", section.now == null);
    return out;
  }
}
