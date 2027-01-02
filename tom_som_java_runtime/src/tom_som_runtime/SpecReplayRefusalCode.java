package tom_som_runtime;

/** Why {@link SpecReplay#replay} or {@link SpecReplay#oweReplay} refuses. */
public enum SpecReplayRefusalCode {
  /** A release document holds no release ({@code PRM}). */
  PRM_INVALID("prmInvalid"),
  /** The release replayed, or the release the replay is set up on, is not released. */
  NOT_RELEASED("notReleased"),
  /** The releases are releases of different products. */
  PRODUCT_MISMATCH("productMismatch"),
  /** The release that receives the replay took the version in already. */
  ALREADY_TAKEN_IN("alreadyTakenIn"),
  /** Results flow forward only ({@link SpecTakeIn#takeInFlowsForward}). */
  WRONG_DIRECTION("wrongDirection"),
  /** A selected item is no item of the replayed release, or one it dropped or moved. */
  UNKNOWN_ITEM("unknownItem"),
  /** The replayed release has no item left to replay. */
  NOTHING_TO_REPLAY("nothingToReplay"),
  /** A patch release takes no item of the category: the item is planned by hand. */
  KIND_REFUSES_CATEGORY("kindRefusesCategory"),
  /** The release that owes the replay is no longer in work ({@code released} or {@code withdrawn}). */
  NOT_IN_WORK("notInWork");

  /** The code as the canonical JSON form writes it. */
  public final String value;

  SpecReplayRefusalCode(String value) {
    this.value = value;
  }
}
