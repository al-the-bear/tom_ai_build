package tom_som_runtime;

import java.util.List;

/** One test of the Phase 5 test mapping and the sections it tests. */
public final class SpecImpactTestMapping {
  /** The test (its name or file). */
  public final String test;

  /** The sections it tests: document paths or section ids. */
  public final List<String> sections;

  /** A mapping of {@code test} to {@code sections}. */
  public SpecImpactTestMapping(String test, List<String> sections) {
    this.test = test;
    this.sections = List.copyOf(sections);
  }
}
