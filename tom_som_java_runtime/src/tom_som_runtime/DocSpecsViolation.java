package tom_som_runtime;

/**
 * One DocSpecs validation finding — a faithful port of the Go
 * {@code DocSpecsViolation} (itself Dart-parity).
 *
 * <p>Java conventions (mirroring the rest of this runtime): {@code null} stands
 * in for Go's {@code ""} on the optional {@link #sectionId} / {@link #path};
 * the rendered {@link #toString} output is byte-identical to the Go port's
 * {@code String()}.
 */
public final class DocSpecsViolation {
  // The vocabulary of validation violation rules (Dart-parity names).
  public static final String RULE_UNKNOWN_SECTION = "unknownSection";
  public static final String RULE_MISSING_REQUIRED_SECTION = "missingRequiredSection";
  public static final String RULE_ID_PATTERN_MISMATCH = "idPatternMismatch";
  public static final String RULE_TOO_FEW_ITEMS = "tooFewItems";
  public static final String RULE_TOO_MANY_ITEMS = "tooManyItems";
  public static final String RULE_MISSING_REQUIRED_FIELD = "missingRequiredField";
  public static final String RULE_FIELD_PATTERN_MISMATCH = "fieldPatternMismatch";
  public static final String RULE_TEXT_REQUIRED = "textRequired";
  public static final String RULE_TEXT_LENGTH_OUT = "textLengthOut";
  public static final String RULE_FORMAT_MISMATCH = "formatMismatch";
  public static final String RULE_MALFORMED_HEADING = "malformedHeading";
  public static final String RULE_SECTION_OUT_OF_ORDER = "sectionOutOfOrder";
  public static final String RULE_DUPLICATE_ID_PATH = "duplicateIdPath";
  // The reading notation's findings (DocSpecs specification, RN-10), reported
  // by SpecNotation.scanNotation per value: a section's own body, and in a
  // TomSpecs rendition each form field's value apart (SOM §14) (NotationFindingCode).
  public static final String RULE_UNCLOSED_DIV = "unclosedDiv";
  public static final String RULE_STRAY_CLOSING_FENCE = "strayClosingFence";
  public static final String RULE_UNCLOSED_SPAN = "unclosedSpan";
  public static final String RULE_DIV_WITHOUT_KIND = "divWithoutKind";
  public static final String RULE_UNKNOWN_KIND = "unknownKind";
  public static final String RULE_MARK_ACROSS_NOTATION = "markAcrossNotation";
  public static final String RULE_ANNOTATION_INSIDE_DIV = "annotationInsideDiv";
  public static final String RULE_DIV_INSIDE_ANNOTATION = "divInsideAnnotation";
  public static final String RULE_REJECTED_BLOCK = "rejectedBlock";
  // The reading view's list bodies and tables (DocSpecs specification,
  // Findings in list bodies and tables): a form, section or record table
  // without a matching delimiter row, a row of another cell count, a field
  // given twice (the first kept), a refs / records div beside other text or
  // item headings, a records div holding no table or one whose first column
  // is not Id, an unclosed refs / records fence.
  public static final String RULE_MALFORMED_BLOCK = "malformedBlock";
  // A form-table row or a record-table column naming no field of its form.
  public static final String RULE_UNKNOWN_FIELD = "unknownField";
  // The embedded YAML findings (DocSpecs specification, Embedded YAML; SOM
  // §11.3 rule 7), of a section type with `format: yaml` and a `content:`
  // block (DocSpecsSectionType.content); SpecEmbeddedCheck reports them.
  /** The section holds no fenced {@code yaml} block, more than one, or text beside it; at the heading. */
  public static final String RULE_EMBEDDED_MISSING = "embeddedMissing";
  /** The YAML does not parse, or a map key is not a string; at the line the reader names. */
  public static final String RULE_EMBEDDED_PARSE = "embeddedParse";
  /**
   * One per schema error, with the instance's JSON path ({@code $[1].provider});
   * also a top level that does not fit {@code shape}; at the offending node's line.
   */
  public static final String RULE_EMBEDDED_SCHEMA = "embeddedSchema";
  /** A list entry without its {@code item-key}, or a key value that repeats; at the entry. */
  public static final String RULE_EMBEDDED_DUPLICATE_KEY = "embeddedDuplicateKey";
  /** {@code schema} (or a schema it refers to) is neither a readable path nor a known {@code $id}; at the heading. */
  public static final String RULE_EMBEDDED_SCHEMA_NOT_FOUND = "embeddedSchemaNotFound";
  /** The schema uses a keyword {@link SpecJsonSchemaChecker} does not support; at the heading. */
  public static final String RULE_EMBEDDED_SCHEMA_UNSUPPORTED = "embeddedSchemaUnsupported";
  /** A warning ({@link #isWarning}): the block holds YAML comments; at the first comment's line. */
  public static final String RULE_EMBEDDED_COMMENTS = "embeddedComments";

  /**
   * The complete §14 vocabulary, in declaration order — the enumerable form of
   * what Dart gets for free from its enum. The conformance runner diffs it
   * against the rules the shared corpus exercises, so a rule added here without
   * a corpus case fails the suite instead of going unnoticed.
   */
  public static final String[] ALL_RULES = {
    RULE_UNKNOWN_SECTION,
    RULE_MISSING_REQUIRED_SECTION,
    RULE_ID_PATTERN_MISMATCH,
    RULE_TOO_FEW_ITEMS,
    RULE_TOO_MANY_ITEMS,
    RULE_MISSING_REQUIRED_FIELD,
    RULE_FIELD_PATTERN_MISMATCH,
    RULE_TEXT_REQUIRED,
    RULE_TEXT_LENGTH_OUT,
    RULE_FORMAT_MISMATCH,
    RULE_MALFORMED_HEADING,
    RULE_SECTION_OUT_OF_ORDER,
    RULE_DUPLICATE_ID_PATH,
    RULE_UNCLOSED_DIV,
    RULE_STRAY_CLOSING_FENCE,
    RULE_UNCLOSED_SPAN,
    RULE_DIV_WITHOUT_KIND,
    RULE_UNKNOWN_KIND,
    RULE_MARK_ACROSS_NOTATION,
    RULE_ANNOTATION_INSIDE_DIV,
    RULE_DIV_INSIDE_ANNOTATION,
    RULE_REJECTED_BLOCK,
    RULE_MALFORMED_BLOCK,
    RULE_UNKNOWN_FIELD,
    RULE_EMBEDDED_MISSING,
    RULE_EMBEDDED_PARSE,
    RULE_EMBEDDED_SCHEMA,
    RULE_EMBEDDED_DUPLICATE_KEY,
    RULE_EMBEDDED_SCHEMA_NOT_FOUND,
    RULE_EMBEDDED_SCHEMA_UNSUPPORTED,
    RULE_EMBEDDED_COMMENTS,
  };

  public final String rule;
  public final int line;
  public final String message;
  /** The offending/expected section id, {@code null} when not applicable. */
  public final String sectionId;
  /** The document path of the finding, {@code null} when not applicable. */
  public final String path;

  public DocSpecsViolation(String rule, int line, String message) {
    this(rule, line, message, null, null);
  }

  public DocSpecsViolation(String rule, int line, String message, String sectionId) {
    this(rule, line, message, sectionId, null);
  }

  public DocSpecsViolation(
      String rule, int line, String message, String sectionId, String path) {
    this.rule = rule;
    this.line = line;
    this.message = message;
    this.sectionId = sectionId;
    this.path = path;
  }

  /**
   * Whether the finding is a warning rather than an error: {@code unknownKind}
   * and {@code embeddedComments} are. A warning does not make a document
   * invalid.
   */
  public boolean isWarning() {
    return RULE_UNKNOWN_KIND.equals(rule) || RULE_EMBEDDED_COMMENTS.equals(rule);
  }

  @Override
  public String toString() {
    String sid = sectionId != null && !sectionId.isEmpty() ? " [" + sectionId + "]" : "";
    String p = path != null && !path.isEmpty() ? " (" + path + ")" : "";
    return "line " + line + ": " + rule + sid + p + " — " + message;
  }
}
