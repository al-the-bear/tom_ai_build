package tom_som_runtime;

/**
 * The code of a release finding: which check of {@link SpecReleaseChecks} found
 * it. The declared order is the order findings sort by.
 */
public enum SpecReleaseFindingCode {
  /**
   * A reference of the {@code PRM} does not resolve: a feature, requirement or
   * stage of the Blueprint, a provider, an interface section, a shared section,
   * a change item, a replayed item, the base release's version.
   */
  PRM_REFERENCE("prmReference"),
  /**
   * A change item's category is not one the release's kind accepts ({@link
   * SpecReleaseChecks#RELEASE_CATEGORY_TABLE}); as info, a category the kind
   * accepts only on a person's judgement (urgent, fix-sized).
   */
  PRM_CATEGORY("prmCategory"),
  /**
   * A category C item names a feature a dependency change of the {@code PRM}
   * needs while that change is still unavailable for the release.
   */
  PRM_BLOCKED_FEATURE("prmBlockedFeature"),
  /**
   * A heading change id names no item of the change set, or a qualified item of
   * a release that is not taken in.
   */
  PRM_UNNAMED_CHANGE("prmUnnamedChange"),
  /**
   * An item {@code specified} or later appears in no heading's change ids (and
   * does not only change code).
   */
  PRM_UNCHANGED_ITEM("prmUnchangedItem"),
  /**
   * A category F item lacks part of its defect detail: root cause,
   * clarification, regression test, red-green evidence, escape note. Info
   * before a gate, a finding at one.
   */
  PRM_DEFECT_DETAIL("prmDefectDetail"),
  /**
   * A clarification's {@code origin} names this release, but no category F item
   * of its change set.
   */
  PRM_CLARIFICATION_ORIGIN("prmClarificationOrigin"),
  /**
   * An item is {@code delivered} without a delivery record entry holding all
   * five conditions, or a {@code released} release lacks its delivery record or
   * its change report.
   */
  PRM_DELIVERY("prmDelivery"),
  /** Two releases of one product have one version ({@link SpecReleaseChecks#releaseLineFindings}). */
  PRM_VERSION("prmVersion"),
  /**
   * A release's base is no release of the product, or not a released one
   * ({@link SpecReleaseChecks#releaseLineFindings}).
   */
  PRM_BASE("prmBase"),
  /**
   * A second release that is not an emergency is in work on one line ({@link
   * SpecReleaseChecks#releaseLineFindings}).
   */
  PRM_LINE_IN_WORK("prmLineInWork");

  /** The code as the corpus and the logs write it. */
  public final String value;

  SpecReleaseFindingCode(String value) {
    this.value = value;
  }

  @Override
  public String toString() {
    return value;
  }
}
