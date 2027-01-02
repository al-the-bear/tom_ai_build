package tom_som_runtime;

/** Why a consolidation ({@link SpecConsolidate#consolidate}) reports a release or an item. */
public enum SpecConsolidationFindingCode {
  /** A delivery record names an item delivered while its release is not {@code released}. */
  DELIVERED_WITHOUT_RELEASE("deliveredWithoutRelease"),
  /** One feature or change item delivered by two releases of one line, a replay excepted. */
  DELIVERED_TWICE("deliveredTwice"),
  /** A release given whose {@code PRM} is not {@code released}: reported, its content left out. */
  NOT_RELEASED("notReleased"),
  /** A release whose base is neither among the releases given nor the major's first release. */
  BASE_MISSING("baseMissing");

  /** The code as the canonical JSON form writes it. */
  public final String value;

  SpecConsolidationFindingCode(String value) {
    this.value = value;
  }
}
