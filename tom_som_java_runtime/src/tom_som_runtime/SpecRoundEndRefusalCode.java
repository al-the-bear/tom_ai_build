package tom_som_runtime;

/** Why a round is not ended ({@link SpecRoundEndRefusal}). */
public enum SpecRoundEndRefusalCode {
  /** The release document holds no release ({@code PRM}). */
  PRM_INVALID("prmInvalid"),

  /** The release is not in work: only a release in work has rounds whose changes are marked. */
  NOT_IN_WORK("notInWork"),

  /** The documents at the round start do not form a document set. */
  FROM_DOCUMENTS("fromDocuments"),

  /** The documents as they are now do not form a document set. */
  TO_DOCUMENTS("toDocuments");

  /** The code as the canonical JSON form writes it. */
  public final String value;

  SpecRoundEndRefusalCode(String value) {
    this.value = value;
  }
}
