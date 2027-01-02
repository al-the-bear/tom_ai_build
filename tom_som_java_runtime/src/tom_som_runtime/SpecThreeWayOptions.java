package tom_som_runtime;

import java.util.function.UnaryOperator;

/** The options of {@link SpecThreeWayMerge#mergeThreeWay}. */
public final class SpecThreeWayOptions {
  /** The model both sides are read with. */
  public final SpecModel model;

  /** The name the conflict blocks give our side (a member id: lowercase letters, digits and _). */
  public final String oursLabel;

  /** The name the conflict blocks give their side. */
  public final String theirsLabel;

  /**
   * Only their changes at or below this document path (of ours) are taken; everywhere else ours
   * stands. Null: the whole document.
   */
  public final String path;

  /**
   * How a text is read when the three are compared (a release's change marks accepted, for a
   * take-in); the values are written as each side holds them. Null: as written.
   */
  public final UnaryOperator<String> view;

  /**
   * What a value both sides changed differently keeps beside its block: the base's (false, the
   * default) or ours (true: a take-in keeps the release's own change, marks and all).
   */
  public final boolean conflictKeepsOurs;

  /** Whether heading change ids are merged as sets (the default); false keeps ours. */
  public final boolean mergeChangeIds;

  /** The default options for {@code model}: labels {@code ours} / {@code theirs}, the whole document. */
  public SpecThreeWayOptions(SpecModel model) {
    this(model, null);
  }

  /** The default options for {@code model}, their changes taken only at or below {@code path}. */
  public SpecThreeWayOptions(SpecModel model, String path) {
    this(model, "ours", "theirs", path, null, false, true);
  }

  /** Every option; a null label is {@code ours} / {@code theirs}. */
  public SpecThreeWayOptions(
      SpecModel model,
      String oursLabel,
      String theirsLabel,
      String path,
      UnaryOperator<String> view,
      boolean conflictKeepsOurs,
      boolean mergeChangeIds) {
    this.model = model;
    this.oursLabel = oursLabel == null ? "ours" : oursLabel;
    this.theirsLabel = theirsLabel == null ? "theirs" : theirsLabel;
    this.path = path;
    this.view = view;
    this.conflictKeepsOurs = conflictKeepsOurs;
    this.mergeChangeIds = mergeChangeIds;
  }
}
