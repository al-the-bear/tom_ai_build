package tom_som_runtime;

/**
 * Why a release folder is not created ({@link SpecReleaseFolderRefusal}); the checks run in this
 * order, the first that fails refuses.
 */
public enum SpecReleaseFolderRefusalCode {
  /** The kind is none of {@link SpecReleaseChecks#RELEASE_KINDS}. */
  KIND_INVALID("kindInvalid"),
  /** No product is named. */
  PRODUCT_MISSING("productMissing"),
  /** The version is not semantic ({@link SpecChangeItems#RELEASE_VERSION_PATTERN}). */
  VERSION_INVALID("versionInvalid"),
  /** The initial development has no base. */
  INITIAL_WITH_BASE("initialWithBase"),
  /** A release other than the initial development needs its base. */
  BASE_MISSING("baseMissing"),
  /** The base's release document holds no release ({@code PRM}). */
  BASE_PRM_INVALID("basePrmInvalid"),
  /** The base is a release of another product. */
  PRODUCT_MISMATCH("productMismatch"),
  /** The base is not released; a withdrawn release is never a base. */
  BASE_NOT_RELEASED("baseNotReleased"),
  /** The base's version is not semantic. */
  BASE_VERSION_INVALID("baseVersionInvalid"),
  /** The version is not above the base's. */
  VERSION_NOT_ABOVE("versionNotAbove"),
  /** The part of the version that rises does not fit the kind. */
  VERSION_BUMP("versionBump"),
  /** Another release of the product has the version. */
  VERSION_USED("versionUsed"),
  /** A release that is not an emergency is in work on the line already. */
  LINE_IN_WORK("lineInWork"),
  /** The base's documents do not form a document set. */
  BASE_DOCUMENTS("baseDocuments"),
  /** The base's dependency changes do not read. */
  BASE_DEPENDENCY_CHANGES("baseDependencyChanges");

  /** The code as the canonical JSON form writes it. */
  public final String value;

  SpecReleaseFolderRefusalCode(String value) {
    this.value = value;
  }
}
