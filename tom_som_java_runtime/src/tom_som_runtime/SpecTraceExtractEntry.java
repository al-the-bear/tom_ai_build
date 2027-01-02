package tom_som_runtime;

/** One extract entry as the trace reads it: its area, path and section id. */
public final class SpecTraceExtractEntry {
  /** The area code. */
  public final String area;

  /** The entry's path. */
  public final String path;

  /** The entry's section id. */
  public final String sectionId;

  /** An entry. */
  public SpecTraceExtractEntry(String area, String path, String sectionId) {
    this.area = area;
    this.path = path;
    this.sectionId = sectionId;
  }
}
