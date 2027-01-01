package tom_som_runtime;

import java.util.List;

/** The options of {@link SpecPrefill#prefill}. */
public final class SpecPrefillOptions {
  /** The name a document created is given, {@code null} for the root's type name. */
  public String name;
  /** Keeps those pairs (by section id) only; {@code null} for every pair. */
  public List<String> pairs;
  /**
   * The date ({@code YYYY-MM-DD}) the ids of rows the derivation adds carry;
   * {@code null} for today.
   */
  public String date;

  /**
   * A release in work (SOM §11.9.3, <i>Release change marks</i>), or null: the run works on the
   * release's view of the set, and what it writes into an existing document is written as release
   * change marks of the context's items ({@link SpecChangeWriter#adopt}); a document it creates is written plain, its root getting the items in its heading change ids.
   */
  public SpecChangeContext changes;
}
