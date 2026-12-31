package tom_som_runtime;

/**
 * What a finding of a {@link SpecDocumentSet} reports ({@code tom_specs_model_rules.md}
 * §9.7), in the order the report sorts by; the corpus compares {@link #value}.
 */
public enum SpecSyncCode {
  /** Both documents hold the shared place, and the values differ. */
  SHARED_VALUE_DIFFERS("sharedValueDiffers"),
  /** The Phase 3 document fills a shared place the Blueprint leaves empty. */
  SHARED_VALUE_MISSING("sharedValueMissing"),
  /**
   * The Blueprint fills a shared place the Phase 3 document leaves empty.
   * Nothing tells whether the Phase 3 document emptied it or the Blueprint was
   * written after it, so the agent decides; {@code backfill} never clears it.
   */
  SHARED_VALUE_ONLY_IN_BLUEPRINT("sharedValueOnlyInBlueprint"),
  /** An element of an {@code equal} list (or an id of an {@code equal} reference field) is only in the Phase 3 document. */
  SHARED_ELEMENT_MISSING("sharedElementMissing"),
  /**
   * An element (or id) is only in the Blueprint, under {@code equal} or
   * {@code subset}. Nothing tells whether the Phase 3 document removed it or
   * the Blueprint gained it after the Phase 3 document was written, so the
   * agent decides; {@code backfill} never removes it.
   */
  SHARED_ELEMENT_ONLY_IN_BLUEPRINT("sharedElementOnlyInBlueprint"),
  /**
   * Under {@code subset}, an element (or id) only in the Phase 3 document: it
   * may be added to the Blueprint, and is not carried in.
   */
  SHARED_ELEMENT_MAY_BE_ADDED("sharedElementMayBeAdded"),
  /**
   * A link row (an element of a list carrying {@code @ExtractsLinks}, such as
   * a requirement's dependency rows) both documents hold at the same end
   * differs in its type or its text. {@code backfill} takes the Phase 3
   * values, unless the Blueprint's text says more than the Phase 3 document's
   * (resolution {@code agent}).
   */
  SHARED_LINK_ROW_DIFFERS("sharedLinkRowDiffers"),
  /**
   * A link row only the Phase 3 document holds at its end. When the Blueprint
   * holds it at the other end (its converse, on the element it names),
   * {@code backfill} adds it here; at neither end it is the agent's.
   */
  SHARED_LINK_ROW_MISSING("sharedLinkRowMissing"),
  /**
   * A link row only the Blueprint holds: at neither end of the Phase 3
   * document (the agent's, never removed by {@code backfill}), or as a second
   * row at an end the Phase 3 document holds once ({@code backfill} removes it
   * when the Phase 3 row says at least as much; otherwise it is the agent's).
   */
  SHARED_LINK_ROW_ONLY_IN_BLUEPRINT("sharedLinkRowOnlyInBlueprint"),
  /**
   * A link row the Blueprint holds at the other end of the Phase 3 document's
   * row (its converse). {@code backfill} removes it when the Phase 3 row's
   * text says at least as much; otherwise it is the agent's.
   */
  SHARED_LINK_ROW_CONVERSE("sharedLinkRowConverse"),
  /** A {@code @SummaryOf(document:)} whose summary and detail sit in two documents does not hold. */
  CROSS_SUMMARY_MISMATCH("crossSummaryMismatch"),
  /** An {@code inverseOf} whose two ends sit in two documents is one-sided. */
  CROSS_INVERSE_MISSING("crossInverseMissing"),
  /** A value holding pending change marks, listed for the user. */
  PENDING_REVIEW("pendingReview"),
  /** A change {@code deriveFields} would write in a document under review that cannot be marked exactly. */
  UNMARKABLE("unmarkable"),
  /**
   * A change a marked dry run of {@code deriveFields} would write in a document
   * of the set (a derived value, an inverse end, an extracted row, a count, a
   * {@code @SameAs} copy): resolved by running {@code deriveFields} on that
   * document.
   */
  DERIVED_CHANGE_PENDING("derivedChangePending"),
  /**
   * Both documents hold the shared place, and the values differ in whitespace
   * only: equal once every run of whitespace is one space and the ends are
   * trimmed (line wrapping). Resolved as {@code sharedValueDiffers}.
   */
  SHARED_VALUE_DIFFERS_IN_WHITESPACE("sharedValueDiffersInWhitespace"),
  /**
   * Both documents hold the shared place, and the values differ in notation
   * only: they hold the same words in the same order, read after the rules of
   * {@code tom_specs_model_rules.md} §9.7 (a legacy provenance paragraph, a
   * link's target, a section path's ancestors and every mark, punctuation and
   * whitespace set aside). Resolved as {@code sharedValueDiffers}.
   */
  SHARED_VALUE_DIFFERS_IN_NOTATION("sharedValueDiffersInNotation"),
  /**
   * Both documents hold a shared text value the Phase 3 document holds, it
   * differs in content, and the Blueprint's text says more than the Phase 3
   * document's: longer, and not contained in it (the rule link rows follow, a
   * leading label up to " — " aside). The agent decides; {@code backfill}
   * never overwrites it.
   */
  SHARED_VALUE_BLUEPRINT_SAYS_MORE("sharedValueBlueprintSaysMore"),
  /**
   * A value's prose names a section id of a registry another document of the
   * set holds ({@code INEN-INTE-UC-12} in a Phase 3 document, or a link
   * {@code [ID](<file>#ID)}) that no document of the set declares. The
   * document's own registries are checked by {@code validateDocument}
   * ({@code danglingProseReference}).
   */
  CROSS_PROSE_REFERENCE_DANGLING("crossProseReferenceDangling"),
  /**
   * A reference field of a document whose registry the document's own roots do
   * not reach (so its instance tier skips the value) names an id no document of
   * the set declares: a value that passes in its own document and dangles once
   * carried into the one holding the registry.
   */
  CROSS_REFERENCE_DANGLING("crossReferenceDangling");

  public final String value;

  SpecSyncCode(String value) {
    this.value = value;
  }

  /** The code whose {@link #value} is {@code value}, {@code null} when none is. */
  public static SpecSyncCode of(String value) {
    for (SpecSyncCode c : values()) {
      if (c.value.equals(value)) {
        return c;
      }
    }
    return null;
  }

  /** The position of {@code value} in the declaration order, -1 when it is no code. */
  public static int indexOf(String value) {
    SpecSyncCode c = of(value);
    return c == null ? -1 : c.ordinal();
  }
}
