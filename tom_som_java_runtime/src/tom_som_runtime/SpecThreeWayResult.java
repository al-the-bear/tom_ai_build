package tom_som_runtime;

/** What {@link SpecThreeWayMerge#mergeThreeWay} answers. */
public final class SpecThreeWayResult {
  /** The merged document: ours with their changes taken and the conflicts written as blocks. */
  public final SpecDocument merged;

  /** What the merge did. */
  public final SpecThreeWayReport report;

  /** Creates a result. */
  public SpecThreeWayResult(SpecDocument merged, SpecThreeWayReport report) {
    this.merged = merged;
    this.report = report;
  }

  /** Whether the merge left no conflict. */
  public boolean clean() {
    return report.conflicts.isEmpty();
  }
}
