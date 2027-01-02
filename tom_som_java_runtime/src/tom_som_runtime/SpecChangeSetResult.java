package tom_som_runtime;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** What {@link SpecChangeSet#applyChangeSetOps} answers. */
public final class SpecChangeSetResult {
  /** Every operation's result, in order. */
  public final List<SpecChangeSetOpResult> ops;
  /** The new {@code PRM} when every operation was applied; null when one was refused. */
  public final SpecDocument prm;
  /** Whether the feature check ran: {@code run} with a Blueprint, else {@code notRun}. */
  public final String featureCheck;

  /** A view of the given values. */
  public SpecChangeSetResult(List<SpecChangeSetOpResult> ops, SpecDocument prm, String featureCheck) {
    this.ops = List.copyOf(ops);
    this.prm = prm;
    this.featureCheck = featureCheck;
  }

  /** Whether every operation was applied. */
  public boolean applied() {
    return prm != null;
  }

  /** The refused operations. */
  public List<SpecChangeSetOpResult> refusals() {
    List<SpecChangeSetOpResult> out = new ArrayList<>();
    for (SpecChangeSetOpResult o : ops) {
      if (o.refused != null) {
        out.add(o);
      }
    }
    return out;
  }

  /** The canonical JSON form. */
  public Map<String, Object> toJson() {
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("applied", applied());
    out.put("featureCheck", featureCheck);
    List<Object> os = new ArrayList<>();
    for (SpecChangeSetOpResult o : ops) {
      os.add(o.toJson());
    }
    out.put("ops", os);
    return out;
  }
}
