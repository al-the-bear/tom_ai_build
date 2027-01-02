package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** The result of the dependency double check: the findings in check order. */
public final class SpecDepCheckResult {
  /** The findings, in check order. */
  public final List<SpecDepCheckFinding> findings;

  /** A result of {@code findings} (copied). */
  public SpecDepCheckResult(List<SpecDepCheckFinding> findings) {
    this.findings = List.copyOf(findings);
  }

  /** {@code clean} or {@code findings}. */
  public String outcome() {
    return findings.isEmpty() ? "clean" : "findings";
  }

  /** {@code {outcome, findings}}. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("outcome", outcome());
    List<Object> f = new ArrayList<>();
    for (SpecDepCheckFinding x : findings) {
      f.add(x.toJson());
    }
    out.put("findings", f);
    return out;
  }
}
