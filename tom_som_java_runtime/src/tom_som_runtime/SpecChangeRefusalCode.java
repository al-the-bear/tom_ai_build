package tom_som_runtime;

/** Why a write of a release is refused ({@link SpecChangeRefusal}). */
public enum SpecChangeRefusalCode {
  /**
   * The release is {@code released} or {@code withdrawn}: its folder is closed to writes unless
   * the caller passes {@code allowReleased}.
   */
  RELEASED_FOLDER("releasedFolder"),

  /**
   * The release is in work and marks its changes, but the write names no change item: an
   * unattributed change is never written.
   */
  NO_ACTIVE_CHANGE_ITEMS("noActiveChangeItems"),

  /**
   * A change item of the write is neither {@code CHI-ITEM-<n>} nor {@code
   * <version>:CHI-ITEM-<n>}, or is named twice.
   */
  CHANGE_ITEM_INVALID("changeItemInvalid"),

  /**
   * The write would change a passage a reviewer's proposal (a review mark without a token) holds,
   * so the proposal could not stay a mark of its own (SOM §11.9.3).
   */
  REVIEW_MARK_IN_THE_WAY("reviewMarkInTheWay");

  /** The code as the canonical JSON form writes it. */
  public final String value;

  SpecChangeRefusalCode(String value) {
    this.value = value;
  }
}
