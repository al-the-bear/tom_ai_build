package tom_som_runtime;

/** Why reports are not read, or no history is written from them. */
public enum SpecSectionHistoryRefusalCode {
  /**
   * A report does not read: no {@code CHANGES} section, YAML that does not parse, or a value that
   * fails {@code change-report.schema.json}.
   */
  REPORT_INVALID("reportInvalid"),

  /** A report given is not a round report ({@code kind: base-to-release}). */
  NOT_ROUND("notRound"),

  /** The reports are of more than one release: a history covers one. */
  MIXED_RELEASES("mixedReleases");

  /** The code as the canonical JSON form writes it. */
  public final String value;

  SpecSectionHistoryRefusalCode(String value) {
    this.value = value;
  }
}
