//! `tom_som_rust_runtime` — the Rust port of the generic TomSpecs object-model
//! runtime (`tom_som_dart_runtime`).
//!
//! It is the value-free, generated-code-free half of the multi-platform spec
//! model: a meta-data loader ([`SpecModel`]), a reflection/resolution surface
//! ([`SpecReflection`]), a sparse in-memory document ([`SpecDocument`]), a
//! validator, and the YAML/Markdown codecs. It has **zero external
//! dependencies** (Rust standard library only) and is validated against the
//! shared language-agnostic conformance corpus in `tom_som_conformance/corpus`.
//!
//! JSON parsing uses a hand-rolled, dependency-free parser ([`json`]); YAML uses
//! a hand-rolled reader ([`yaml`]). Byte-stable `*.tomspecs.yaml` output requires
//! a custom [`spec_document_yaml::js_json_string`] that matches JavaScript's
//! `JSON.stringify` exactly — so output is identical across every language port.

pub mod docspecs_validator;
pub mod json;
pub mod som_facade;
pub mod spec_answers;
pub mod spec_backfill;
pub mod spec_bundled_schemas;
pub mod spec_candidates_sync;
pub mod spec_change_items;
pub mod spec_change_marks;
pub mod spec_change_set;
pub mod spec_codespecs_extract;
pub mod spec_codespecs_gate;
pub mod spec_codespecs_records;
pub mod spec_consolidate;
pub mod spec_defect_tools;
pub mod spec_dep_check;
pub mod spec_dep_update;
pub mod spec_derive_fields;
pub mod spec_diff;
pub mod spec_document;
pub mod spec_document_assembly;
pub mod spec_document_markdown;
pub mod spec_document_merge;
pub mod spec_document_set;
pub mod spec_document_set_rendition;
pub mod spec_document_strip;
pub mod spec_document_yaml;
pub mod spec_editor;
pub mod spec_embedded;
pub mod spec_embedded_api;
pub(crate) mod spec_embedded_yaml;
pub mod spec_generation_units;
pub mod spec_impact_set;
pub mod spec_impact_walk;
pub mod spec_json_schema;
pub mod spec_links_validator;
pub(crate) mod spec_list_order;
pub mod spec_major_baseline;
pub mod spec_markdown_table;
pub mod spec_meta;
pub mod spec_meta_bridge;
pub mod spec_meta_diff;
pub mod spec_model;
pub mod spec_model_links;
pub mod spec_node_creation;
pub mod spec_notation;
pub mod spec_paths;
pub mod spec_place;
pub mod spec_prefill;
pub mod spec_query;
pub(crate) mod spec_reference_aliases;
pub mod spec_reflection;
pub mod spec_release;
pub mod spec_release_checks;
pub mod spec_release_folder;
pub mod spec_release_report;
pub mod spec_release_views;
pub mod spec_replay;
pub mod spec_review_annotations;
pub mod spec_review_merge;
pub mod spec_round_end;
pub mod spec_schema_validation;
pub mod spec_section_history;
pub mod spec_section_id;
pub mod spec_serialization_order;
pub mod spec_sync_check;
pub mod spec_take_in;
pub mod spec_text_pattern;
pub mod spec_three_way_merge;
pub mod spec_typed_values;
pub mod spec_validator;
pub mod spec_value_markdown;
pub mod spec_version_compare;
pub mod yaml;

// Flat re-exports so consumers (and the generated `tom_som_rust_v0`) can `use
// tom_som_rust_runtime::SpecDocument;` without naming the module — the Rust
// analogue of the Go package's flat surface.
pub use docspecs_validator::{
    bind_docspecs_markdown, docspecs_id_transform, parse_docspecs_document, DocSpecsDocument,
    DocSpecsDocumentSection, DocSpecsFormField, DocSpecsFormType, DocSpecsPatternCheck,
    DocSpecsSchema, DocSpecsSection, DocSpecsSectionType, DocSpecsSubsectionRule,
    DocSpecsValidator, DocSpecsViolation, DOCSPECS_ALL_RULES, DOCSPECS_RULE_ANNOTATION_INSIDE_DIV,
    DOCSPECS_RULE_DIV_INSIDE_ANNOTATION, DOCSPECS_RULE_DIV_WITHOUT_KIND,
    DOCSPECS_RULE_DUPLICATE_ID_PATH, DOCSPECS_RULE_EMBEDDED_COMMENTS,
    DOCSPECS_RULE_EMBEDDED_DUPLICATE_KEY, DOCSPECS_RULE_EMBEDDED_MISSING,
    DOCSPECS_RULE_EMBEDDED_PARSE, DOCSPECS_RULE_EMBEDDED_SCHEMA,
    DOCSPECS_RULE_EMBEDDED_SCHEMA_NOT_FOUND, DOCSPECS_RULE_EMBEDDED_SCHEMA_UNSUPPORTED,
    DOCSPECS_RULE_FIELD_PATTERN_MISMATCH, DOCSPECS_RULE_FORMAT_MISMATCH,
    DOCSPECS_RULE_ID_PATTERN_MISMATCH, DOCSPECS_RULE_MALFORMED_BLOCK,
    DOCSPECS_RULE_MALFORMED_HEADING, DOCSPECS_RULE_MARK_ACROSS_NOTATION,
    DOCSPECS_RULE_MISSING_REQUIRED_FIELD, DOCSPECS_RULE_MISSING_REQUIRED_SECTION,
    DOCSPECS_RULE_REJECTED_BLOCK, DOCSPECS_RULE_SECTION_OUT_OF_ORDER,
    DOCSPECS_RULE_STRAY_CLOSING_FENCE, DOCSPECS_RULE_TEXT_LENGTH_OUT, DOCSPECS_RULE_TEXT_REQUIRED,
    DOCSPECS_RULE_TOO_FEW_ITEMS, DOCSPECS_RULE_TOO_MANY_ITEMS, DOCSPECS_RULE_UNCLOSED_DIV,
    DOCSPECS_RULE_UNCLOSED_SPAN, DOCSPECS_RULE_UNKNOWN_FIELD, DOCSPECS_RULE_UNKNOWN_KIND,
    DOCSPECS_RULE_UNKNOWN_SECTION,
};
pub use json::Json;
pub use som_facade::{
    check_som_model_version, doc_ref, som_editability_for, som_write_stamp, DocRef, SomEditability,
    SomList, SomNode, SomScalar, SomVersionError,
};
pub use spec_answers::{
    extract_answers, render_answers, SpecAnswerCounts, SpecAnswerEntry, SpecAnswerExtract,
    SpecAnswerKind, SpecAnswerRenderOptions, SpecThreadComment,
};
pub use spec_backfill::{
    backfill, spec_backfill_bump, SpecBackfillChange, SpecBackfillChangeKind, SpecBackfillError,
    SpecBackfillErrorCode, SpecBackfillLeft, SpecBackfillLeftReason, SpecBackfillOptions,
    SpecBackfillResult,
};
pub use spec_bundled_schemas::{SPEC_BUNDLED_JSON_SCHEMAS, SPEC_BUNDLED_JSON_SCHEMA_IDS};
pub use spec_candidates_sync::{
    candidates_file_of, candidates_sync_id_stem, plan_candidates_sync, CandidatesSyncOptions,
    SpecCandidatesSyncPlan, K_CANDIDATES_SYNC_PLAN_FORMAT, K_CANDIDATES_SYNC_PLAN_SCHEMA_ID,
    K_CANDIDATES_SYNC_PLAN_VERSION, K_CANDIDATE_CATEGORY_FEATURE, K_CANDIDATE_CLOSED_STATUSES,
    K_CANDIDATE_FLOW, K_CANDIDATE_FLOW_ACCEPTED,
};
pub use spec_change_items::{
    changes_problem, is_change_item, is_change_item_id, is_release_version, parse_change_item,
    SpecChangeItemName,
};
pub use spec_change_marks::{
    rename_id_in_release, spec_change_mode_of, spec_change_section_of,
    spec_change_section_of_field, spec_change_writer_for_release, spec_release_of_prm,
    spec_release_view, spec_release_views_of, SpecChangeContext, SpecChangeError, SpecChangeMode,
    SpecChangeRefusal, SpecChangeRefusalCode, SpecChangeWriter, SpecReleaseViews,
};
pub use spec_change_set::{
    apply_change_set_ops, SpecChangeSetError, SpecChangeSetOp, SpecChangeSetOpResult,
    SpecChangeSetRefusalCode, SpecChangeSetResult, SPEC_CHANGE_CATEGORY_LETTERS,
    SPEC_CHANGE_LINK_FIELDS, SPEC_CHANGE_SOURCES, SPEC_REMOVABLE_ITEM_STATUSES,
};
pub use spec_codespecs_extract::{
    code_specs_class_routing, code_specs_field_routing, code_specs_yaml_string, CodeSpecsArea,
    CodeSpecsAreaCatalog, CodeSpecsCarrier, CodeSpecsExtract, CodeSpecsExtractEntry,
    CodeSpecsExtractError, CodeSpecsExtractor, CodeSpecsFieldRef, CodeSpecsRequiredArgument,
    CodeSpecsRouting, CodeSpecsRoutingVerdict, CodeSpecsSlice, CodeSpecsStep,
    CODE_SPECS_EXTRACT_FORMAT, CODE_SPEC_KIND_ANNOTATION, FOLLOW_UP_KIND_ANNOTATION,
    NO_ARTIFACT_ANNOTATION,
};
pub use spec_codespecs_gate::{
    CodeSpecsGate, CodeSpecsGateCheck, CodeSpecsGateCheckResult, CodeSpecsGateFinding,
    CodeSpecsGateReport,
};
pub use spec_codespecs_records::{
    parse_code_specs_extract_yaml, CodeSpecsExcludedArea, CodeSpecsExtractSet, CodeSpecsGateEntry,
    CodeSpecsGateGap, CodeSpecsGateRecord, CodeSpecsGateVerdict, CodeSpecsRecordError,
    CODE_SPECS_EXTRACT_FILE_SUFFIX, CODE_SPECS_GATE_DESCOPED, CODE_SPECS_GATE_RECORD_FILE,
    CODE_SPECS_GATE_RECORD_FORMAT,
};
pub use spec_consolidate::{
    consolidate, release_minor_line, SpecConsolidatedEntry, SpecConsolidatedItem,
    SpecConsolidation, SpecConsolidationFinding, SpecConsolidationFindingCode, SpecNotDelivered,
    SPEC_TAKEN_ITEM_STATUSES,
};
pub use spec_defect_tools::{spec_criteria, SpecCriterion, CRITERION_LISTS};
pub use spec_dep_check::{
    check_dependencies, phase_after_gate, SpecDepCheckCode, SpecDepCheckFinding,
    SpecDepCheckOptions, SpecDepCheckResult, SpecDepTodo, SpecDepTodoProcess,
    SPEC_DEP_AGREED_FLOW_STATUSES, SPEC_DEP_FRAGMENT_MEDIA_TYPE, SPEC_OPEN_TODO_STATUSES,
};
pub use spec_dep_update::{
    apply_dependency_update, dep_group_tracking_status, dep_tracking_status_of_state,
    dep_update_id_stem, dep_update_on_event, plan_dependency_update, spec_planning_writes,
    SpecDepProposalKind, SpecDepUpdateOptions, SpecDepUpdatePlan, SpecDepUpdateRefusal,
    SpecDepUpdateResult, K_DEP_AGREED_STATES, K_DEP_CHANGES_MEDIA_TYPE, K_DEP_ENTRY_STATES,
    K_DEP_NEGOTIATION_OUTCOMES, K_DEP_PLANNING_PLACES, K_DEP_REFUSED_FLOW_STATUSES,
    K_DEP_TRACKING_FLOW, K_DEP_TRACKING_STATUS_OF_STATE, K_DEP_UPDATE_APPLIED_FORMAT,
    K_DEP_UPDATE_ON_EVENT, K_DEP_UPDATE_PLAN_FORMAT, K_DEP_UPDATE_PLAN_SCHEMA_ID,
    K_DEP_UPDATE_PLAN_VERSION,
};
pub use spec_derive_fields::{
    derive_fields, derive_fields_dry_run, SpecDeriveChange, SpecDeriveChangeKind,
    SpecDeriveOptions, SpecDeriveResult,
};
pub use spec_diff::{
    spec_diff, spec_diff_markdown, SpecDiff, SpecDiffChange, SpecDiffChangeKind, SpecDiffDocument,
    SpecDiffMarks, SpecDiffOptions, SpecDiffRefusal, SpecDiffRefusalCode,
};
pub use spec_document::{
    join_changes, split_changes, DocumentJson, ListJson, SpecDocument, SpecListItemMove,
    SpecListMoveError,
};
pub use spec_document_assembly::{
    assemble_spec_documents, SpecAssemblyOverlap, SpecDocumentAssembly,
};
pub use spec_document_markdown::{
    markdown_escapable_div, markdown_heading_div, markdown_heading_div_indent,
    markdown_heading_title, markdown_is_lint_comment, markdown_is_readable_comment,
    spec_markdown_form_label, spec_markdown_item_title_stem, spec_markdown_kebab_case,
    spec_markdown_title_case, MarkdownFenceTracker, SpecDocumentMarkdown,
    SpecMarkdownExportOptions, SpecMarkdownImport, SpecMarkdownRejection, SpecMarkdownRendition,
    SpecMarkdownResult, SPEC_MARKDOWN_APPENDIX_MARKER, SPEC_MARKDOWN_LINT_SCOPE_COMMENT,
    SPEC_MARKDOWN_REJECT_KIND_MISMATCH, SPEC_MARKDOWN_REJECT_MALFORMED_BLOCK,
    SPEC_MARKDOWN_REJECT_MALFORMED_HEADING, SPEC_MARKDOWN_REJECT_MISSING_VALUE,
    SPEC_MARKDOWN_REJECT_ORPHAN_CONTENT, SPEC_MARKDOWN_REJECT_UNKNOWN_FIELD,
    SPEC_MARKDOWN_REJECT_UNKNOWN_SECTION,
};
pub use spec_document_merge::{
    merge_stripped_value, spec_strip_merge_label, SpecStripBaseLoader, SpecStripMerge,
    SpecStripMergeConflict, SpecStripMergeOptions, SpecStripMergePlaced, SpecStripMergeRefusal,
    SpecStripMergeResult, SpecStripMergedValue, SpecStripValueMerge,
};
pub use spec_document_set::{
    rename_id, spec_set_is_pending, spec_set_reviewed, spec_set_same_typed, spec_set_strip_kind,
    spec_sync_counts_json, sync_report, SpecDocumentFindings, SpecDocumentSet,
    SpecDocumentSetError, SpecDocumentSetLoadError, SpecDocumentSetRefusal, SpecRenameChange,
    SpecRenameError, SpecSetCheck, SpecSetFound, SpecSetSide, SpecSetValue, SpecSyncCode,
    SpecSyncFinding, SpecSyncHolder, SpecSyncPair, SpecSyncPlace, SpecSyncReport,
    SpecSyncResolution,
};
pub use spec_document_set_rendition::{
    render_spec_document_set, spec_rendition_anchors, SpecSetRenditionMember,
    SpecSetRenditionOptions,
};
pub use spec_document_strip::{
    spec_strip_kind_names, spec_strip_notation_kinds, strip_notation_text, SpecAppendixEntry,
    SpecDocumentStrip, SpecDocumentStripOptions, SpecReadableHeader, SpecReadableSource,
    SpecStripFinding, SpecStripKept, SpecStripOptions, SpecStripPiece, SpecStripResult,
    SpecStripTextResult, SpecStripUsageError, SpecStripValueRef, SpecStrippedValue,
    SPEC_STRIP_KIND_NAMES, SPEC_STRIP_NOTATION_KINDS,
};
pub use spec_document_yaml::{
    decode_yaml, decode_yaml_with_schemas, dedup_empty_lines, encode_yaml, encode_yaml_with_review,
    encode_yaml_with_schemas, format_yaml_float, is_plain_yaml_scalar, js_json_string, node_key,
    plain_key, rekey_review, review_scalar, stale_review_paths, write_header, write_review_pass,
    write_scalar, yaml_key, SpecYamlContents, SpecYamlError, SpecYamlFormatException,
    FORMAT_VERSION,
};
pub use spec_editor::{SomValue, SpecEditor};
pub use spec_embedded::{
    check_embedded_section, check_embedded_value, check_embedded_yaml, find_embedded_yaml_block,
    parse_embedded_yaml, DocSpecsContentValue, SpecEmbeddedBlock, SpecEmbeddedContent,
    SpecEmbeddedFinding, SpecEmbeddedParse, SPEC_EMBEDDED_PARSER_PREFIX,
};
pub use spec_embedded_api::{
    check_embedded_stored, embedded_canonical_text, embedded_double_quoted, embedded_key_string,
    embedded_refusing, embedded_same_marks, embedded_schema_view, embedded_text_of_rendition,
    embedded_yaml_fence, embedded_yaml_lines, is_embedded_block_string, is_embedded_rendition_text,
    spec_embedded, spec_embedded_content_at, spec_embedded_content_of_field,
    spec_embedded_content_of_meta, spec_embedded_entry, spec_embedded_section_id,
    spec_set_embedded, spec_tree_has_embedded, write_embedded_yaml, SpecEmbeddedBinding,
    SpecEmbeddedException,
};
pub use spec_generation_units::{
    spec_default_units, spec_generation_units, SpecGenerationUnit, SpecGenerationUnitMapping,
    SPEC_STANDARD_EMITTERS,
};
pub use spec_impact_set::{
    code_specs_ir_document, impact_evaluation_markdown, impact_set, read_impact_tests_map,
    SpecImpactFinding, SpecImpactFindingCode, SpecImpactSet, SpecImpactSetInputs,
    SpecImpactSetRefusal, SpecImpactSetRefusalCode, SpecImpactTestMapping, SpecImpactVerdict,
    SpecImpactVerdictKind, SpecImpactVerdicts, IMPACT_SET_FORMAT, IMPACT_SET_FORMAT_VERSION,
};
pub use spec_impact_walk::{
    spec_impact_document_files, spec_impact_level, spec_impact_walk, spec_impact_walk_markdown,
    SpecImpactFolder, SpecImpactLevel, SpecImpactLevelDocument, SpecImpactRootWalk, SpecImpactRow,
    SpecImpactRowKind,
};
pub use spec_json_schema::{
    spec_bundled_json_schemas, spec_json_encode, spec_json_path, SpecJsonSchemaChecker,
    SpecJsonSchemaError, SpecJsonSchemaResult, SpecJsonSchemaUnsupported, SpecResolvedSchema,
    SpecSchemaResolver, SpecSchemaView, SPEC_PROSE_MEDIA_TYPE,
};
pub use spec_links_validator::{
    spec_expand_pattern, spec_link_field_of, spec_link_ids, spec_resolve_link_place,
    spec_resolve_place_at, validate_links, SpecLinkFix, SpecLinkValidator, SpecSubtreeValue,
    SPEC_LINK_FIX_ADD_ROW, SPEC_LINK_FIX_APPEND, SPEC_LINK_FIX_COPY, SPEC_LINK_FIX_LIST,
    SPEC_LINK_FIX_REMOVE_ROW, SPEC_LINK_FIX_SET,
};
pub use spec_major_baseline::{
    baseline_entry_id, check_clarifications, clarification_worklist, major_baseline,
    release_major_of, revision_list_path, spec_item_id_of, test_mappings_of_backlinks,
    SpecBaselineDocument, SpecBaselineStatus, SpecClarification, SpecClarificationCheck,
    SpecClarificationFinding, SpecClarificationFindingCode, SpecClarificationItem,
    SpecClarificationOutcome, SpecClarificationWorklist, SpecDroppedRevision, SpecMajorBaseline,
    SpecMajorBaselineInputs, SpecMajorBaselineRefusal, SpecMajorBaselineRefusalCode,
    BASELINE_ENTRY_STEM, CLARIFICATION_WORKLIST_FORMAT, CLARIFICATION_WORKLIST_FORMAT_VERSION,
};
pub use spec_markdown_table::spec_markdown_table_row;
pub use spec_meta::{
    SomContentTypeMeta, SomDocMeta, SomFormFieldMeta, SomFormMeta, SomListMetaRef, SomMetaExtra,
    SomMetaNode, SomMetaRef, SomMetaTree, SOM_META_KIND_COMPLEX, SOM_META_KIND_CONTENT,
    SOM_META_KIND_ENUM_VALUE, SOM_META_KIND_FORM, SOM_META_KIND_LIST, SOM_META_KIND_SCALAR,
    SOM_META_KIND_SECTION,
};
pub use spec_meta_bridge::build_som_meta_tree;
pub use spec_meta_diff::{som_meta_node_diff, som_meta_node_diff_at};
pub use spec_model::{
    annotation_named, code_spec_kind, follow_up_kind, no_artifact, parse_field_kind,
    parse_stamp_timestamp, som_model_version_string, strip_enum_prefix, FormFieldSpec, KindLink,
    NoArtifactLink, SpecAnnotation, SpecClass, SpecField, SpecModel, SpecModelStampCheck, SpecRoot,
    DEFAULT_MAX_SNAPSHOT_AGE_SECONDS, SECONDS_PER_DAY, SPEC_FIELD_KIND_COMPLEX,
    SPEC_FIELD_KIND_CONTENT, SPEC_FIELD_KIND_ENUM, SPEC_FIELD_KIND_FORM, SPEC_FIELD_KIND_LIST,
    SPEC_FIELD_KIND_SCALAR, SPEC_FIELD_KIND_SECTION,
};
pub use spec_model_links::{
    annotations_named, spec_compare_versions, spec_string_pair_value, SpecDerivation,
    SpecExtractsLinks, SpecInverseOf, SpecListRelation, SpecSameAs, SpecStringPair, SpecSummaryOf,
    SpecSync,
};
pub use spec_node_creation::{
    check_add_node, SpecCreationCode, SpecCreationError, SpecNodeCreator,
};
pub use spec_notation::{
    notation_severity, registered_notation_kinds, scan_notation, NotationElement, NotationFinding,
    NotationFindingCode, NotationScan, REGISTERED_NOTATION_KINDS,
};
pub use spec_paths::{
    list_item_path, spec_parent_path, spec_path_join, spec_path_segments, split_list_item_segment,
    ListItemSegment, SPEC_PATH_SEPARATOR,
};
pub use spec_place::{
    spec_same_as_bindings, spec_section_positions, SpecPlace, SpecPlaceError, SpecPlaceFilter,
    SpecPlaceResolution, SpecSameAsBinding, SpecSectionPosition, SPEC_PLACE_KIND_CONTENT,
    SPEC_PLACE_KIND_FORM, SPEC_PLACE_KIND_FORM_FIELD, SPEC_PLACE_KIND_HEADLINE,
    SPEC_PLACE_KIND_LIST, SPEC_PLACE_KIND_SECTION, SPEC_PLACE_KIND_SECTION_ID,
    SPEC_PLACE_PROBLEM_AMBIGUOUS, SPEC_PLACE_PROBLEM_ANCHOR_UNRESOLVED,
    SPEC_PLACE_PROBLEM_MALFORMED, SPEC_PLACE_PROBLEM_NOT_LIST_ELEMENT,
    SPEC_PLACE_PROBLEM_NOT_SCOPED, SPEC_PLACE_PROBLEM_NO_CONTENT, SPEC_PLACE_PROBLEM_NO_SUCH_FIELD,
    SPEC_PLACE_PROBLEM_RESERVED_SLOT, SPEC_PLACE_PROBLEM_UNRESOLVED,
};
pub use spec_prefill::{
    prefill, SpecPrefillError, SpecPrefillErrorCode, SpecPrefillOptions, SpecPrefillResult,
};
pub use spec_query::{
    glob_matches, SpecNodeProjection, SpecQuery, SpecQueryCursor, SpecQueryEngine, SpecQueryMatch,
    SpecStateFilter,
};
pub use spec_reflection::{
    SpecReflection, SpecResolution, SPEC_NODE_KIND_COMPLEX, SPEC_NODE_KIND_CONTENT,
    SPEC_NODE_KIND_ENUM_VALUE, SPEC_NODE_KIND_FORM, SPEC_NODE_KIND_LIST,
    SPEC_NODE_KIND_LIST_ITEM_COMPLEX, SPEC_NODE_KIND_LIST_ITEM_SCALAR, SPEC_NODE_KIND_ROOT,
    SPEC_NODE_KIND_SCALAR, SPEC_NODE_KIND_SECTION,
};
pub use spec_release::{
    read_spec_release, split_release_list, SpecChangeItem, SpecChangeItemRef, SpecDefectDetail,
    SpecDeliveredItem, SpecDeliveryRecord, SpecDependencyChange, SpecEvidenceRun,
    SpecFeatureStatus, SpecGapClosure, SpecGeneratedTodo, SpecOwedReplay, SpecProvider,
    SpecRelease, SpecReleasePart, SpecReplayedRelease, SpecSwitchedOffFeature, SpecSyncPoint,
    SpecTakenInRelease, SPEC_RELEASE_BLUEPRINT_ROOT_SECTION_ID, SPEC_RELEASE_PRM_ROOT_SECTION_ID,
};
pub use spec_release_checks::{
    dependency_change_available, release_category_condition, release_category_table_json,
    release_checks, release_findings, release_line_findings, release_line_of, release_registry_ids,
    sort_release_findings, SpecReleaseFinding, SpecReleaseFindingCode, RELEASE_CATEGORY_TABLE,
    SPEC_CHANGED_ITEM_STATUSES, SPEC_CHANGE_CATEGORIES, SPEC_DEFERRED_REGISTRY,
    SPEC_FEATURE_REGISTRY, SPEC_LEFT_ITEM_STATUSES, SPEC_RELEASE_KINDS,
    SPEC_REQUIREMENT_REGISTRIES, SPEC_STAGE_REGISTRY,
};
pub use spec_release_folder::{
    compare_release_versions, create_release_folder, release_version_bump, SpecReleaseFolder,
    SpecReleaseFolderBase, SpecReleaseFolderRefusal, SpecReleaseFolderRefusalCode,
    SpecReleaseFolderRequest, SPEC_FINISHED_DEPENDENCY_CHANGE_STATUSES, SPEC_NEW_RELEASE_STATUS,
    SPEC_OPEN_SYNC_POINT_STATES, SPEC_RELEASE_FOLDER_AUTHOR,
};
pub use spec_release_report::{
    release_report, SpecEscapedChange, SpecReleaseArtefactPart, SpecReleaseReport,
    SpecReleaseReportError, SpecReleaseReportOptions, K_RELEASE_REPORT_INDEX_DOC_SPEC,
};
pub use spec_release_views::{
    release_notes, release_view, release_view_features, spec_trace, SpecReleaseNoteDocument,
    SpecReleaseNoteItem, SpecReleaseNotes, SpecReleaseView, SpecReleaseViewItem,
    SpecReleaseViewLater, SpecReleaseViewState, SpecTrace, SpecTraceExtractEntry, SpecTraceInputs,
    SpecTraceRoute, SpecTraceRun, SpecTraceSection, SpecTraceState, RELEASE_VIEW_EXCLUDED_STATUSES,
    TRACE_STRIP_COLUMNS,
};
pub use spec_replay::{
    owe_replay, owed_replay_states, replay, SpecOweReplayResult, SpecOwedReplayState,
    SpecReplayError, SpecReplayRefusal, SpecReplayRefusalCode, SpecReplayRequest, SpecReplayResult,
    SpecReplayedItem,
};
pub use spec_review_annotations::{
    accept_release_changes_text, annotation_issues_text, apply_inline_marks_text,
    apply_inline_marks_text_skipping, change_mark_text, change_token_problem, conflict_blocks_of,
    count_annotations_text, decide_all_marks_text, format_change_token, format_comment_block,
    format_conflict_block, format_question_block, has_release_change_marks, is_review_member_id,
    is_review_time, mark_change_text, mark_change_text_in_line, normalize_review_time,
    reject_release_changes_text, release_change_marks_of, release_clean_text,
    remove_annotation_blocks_text, replace_annotation_blocks_text, strip_annotations_text,
    system_review_time, validate_review_annotations, SpecChangeMarkedText, SpecConflictAlternative,
    SpecConflictOutcome, SpecIndividualAnswer, SpecMarkDecision, SpecMarkEntry, SpecMarkIssue,
    SpecMarkKind, SpecMarkOutcome, SpecMarkRefusal, SpecMarkReport, SpecMarkSkip, SpecMarkVote,
    SpecMarkedChange, SpecParagraph, SpecQuestionDraft, SpecQuestionOption, SpecReleaseChangeMark,
    SpecReviewAnnotation, SpecReviewAnnotationCounts, SpecReviewAnnotationError,
    SpecReviewAnnotationKind, SpecReviewAnnotations, SpecReviewJsonOptions, K_SPEC_HEADLINE_FIELD,
};
pub use spec_review_merge::{
    merge_reviews, merge_reviews_markdown, SpecMergeAddition, SpecMergeAnswers, SpecMergeComment,
    SpecMergeConflict, SpecMergeGuestQuestion, SpecMergeReviewer, SpecMergeRevision,
    SpecMergeUnanimous, SpecMergeVotes, SpecReviewMember, SpecReviewMergeError,
    SpecReviewMergeOptions, SpecReviewMergeReport, SpecReviewMergeResult, SpecReviewedCopy,
};
pub use spec_round_end::{
    base_to_release_report, round_end, spec_round_end_release, spec_section_chain,
    SpecPlanningWrite, SpecRemovedMarks, SpecRoundChange, SpecRoundEnd, SpecRoundEndOptions,
    SpecRoundEndRefusal, SpecRoundEndRefusalCode, SpecRoundSection, K_CHANGE_REPORT_DOC_SPEC,
    K_CHANGE_REPORT_MEDIA_TYPE, K_CHANGE_REPORT_PLANNING_DOC_SPEC, K_CHANGE_REPORT_SCHEMA_ID,
};
pub use spec_schema_validation::validate_spec_document;
pub use spec_section_history::{
    section_history, SpecChangeReport, SpecChangeReportSection, SpecSectionHistory,
    SpecSectionHistoryRefusal, SpecSectionHistoryRefusalCode, SpecSectionRound,
};
pub use spec_section_id::{
    effective_list_item_section_id, encode_two_letter_date, generate_list_item_section_id,
    is_collision, section_id_pattern_prefix, today_month_day, SpecSectionIdCollision,
    SpecSectionIdError, K_SECTION_ID_SLOT,
};
pub use spec_serialization_order::{SpecSerializationOrder, SERIALIZATION_UNORDERED_FALLBACK};
pub use spec_sync_check::{
    align_extract, extract_body_documents, resolve_shared_section, section_extract,
    section_extract_in, shared_section_values, shared_sections_of, sync_check, SpecExtractFragment,
    SpecResolvedSection, SpecSectionExtract, SpecSharedSection, SpecSyncAgreed, SpecSyncDiffEntry,
    SpecSyncResult, SpecSyncSectionResult, SpecSyncSide, SpecSyncVerdict, K_BLUEPRINT_SECTION_ID,
    K_SHARED_SECTIONS_LIST_ID, K_SYNC_CLEAN_VERDICTS,
};
pub use spec_take_in::{
    take_in, take_in_flows_forward, SpecTakeInMark, SpecTakeInOptions, SpecTakeInOverlap,
    SpecTakeInRefusal, SpecTakeInRefusalCode, SpecTakeInResult, SpecTakeInSide,
};
pub use spec_text_pattern::{SomPatternError, SomTextPattern, SpecMatchSpan};
pub use spec_three_way_merge::{
    merge_three_way, split_into_fragments, SpecThreeWayChange, SpecThreeWayConflict,
    SpecThreeWayOptions, SpecThreeWayRename, SpecThreeWayReport, SpecThreeWayResult,
};
pub use spec_typed_values::{
    som_format_bool, som_format_double, som_format_enum_name, som_format_int, som_format_num,
    som_is_typed_field, som_parse_bool, som_parse_double, som_parse_enum_name, som_parse_int,
    som_parse_num, som_scalar_base, som_typed_reading, som_typed_text_readable, SomNum,
};
pub use spec_validator::{
    deprecated_field_findings, preamble_prose_findings, spec_derived_numbers,
    spec_validation_code_index, validate_document, validate_document_with_schemas,
    SpecDeprecatedField, SpecDerivedNumber, SpecPreambleProse, SpecValidationError,
    SPEC_VALIDATION_ALL_CODES, SPEC_VALIDATION_CODE_ANNOTATION_MALFORMED,
    SPEC_VALIDATION_CODE_ANNOTATION_MISPLACED, SPEC_VALIDATION_CODE_CHANGES_MALFORMED,
    SPEC_VALIDATION_CODE_CHANGE_ITEM_INVALID, SPEC_VALIDATION_CODE_CHANGE_TOKEN_MALFORMED,
    SPEC_VALIDATION_CODE_CHANGE_TOKEN_WITHOUT_MARK, SPEC_VALIDATION_CODE_COUNT_MISMATCH,
    SPEC_VALIDATION_CODE_DANGLING_PATH, SPEC_VALIDATION_CODE_DANGLING_PROSE_REFERENCE,
    SPEC_VALIDATION_CODE_DANGLING_REFERENCE, SPEC_VALIDATION_CODE_DERIVED_ITEM_MISSING,
    SPEC_VALIDATION_CODE_DERIVED_ITEM_UNBACKED, SPEC_VALIDATION_CODE_DERIVED_LOOKUP_MISS,
    SPEC_VALIDATION_CODE_DERIVED_VALUE_MISMATCH, SPEC_VALIDATION_CODE_DERIVED_VALUE_UNBACKED,
    SPEC_VALIDATION_CODE_DETAIL_NOT_IN_SUMMARY, SPEC_VALIDATION_CODE_DUPLICATE_ANNOTATION_ID,
    SPEC_VALIDATION_CODE_DUPLICATE_LINK_ROW, SPEC_VALIDATION_CODE_DUPLICATE_UNIT_ID,
    SPEC_VALIDATION_CODE_EMBEDDED_COMMENTS, SPEC_VALIDATION_CODE_EMBEDDED_DUPLICATE_KEY,
    SPEC_VALIDATION_CODE_EMBEDDED_MISSING, SPEC_VALIDATION_CODE_EMBEDDED_PARSE,
    SPEC_VALIDATION_CODE_EMBEDDED_SCHEMA, SPEC_VALIDATION_CODE_EMBEDDED_SCHEMA_NOT_FOUND,
    SPEC_VALIDATION_CODE_EMBEDDED_SCHEMA_UNSUPPORTED, SPEC_VALIDATION_CODE_ENUM_VALUE_UNKNOWN,
    SPEC_VALIDATION_CODE_EXTENSION_LABEL_MISMATCH, SPEC_VALIDATION_CODE_EXTENSION_TARGET_FOREIGN,
    SPEC_VALIDATION_CODE_EXTRACTED_LINK_MISSING, SPEC_VALIDATION_CODE_EXTRACTED_LINK_STALE,
    SPEC_VALIDATION_CODE_INVERSE_MISSING, SPEC_VALIDATION_CODE_KIND_MISMATCH,
    SPEC_VALIDATION_CODE_LINK_VALUE_PENDING, SPEC_VALIDATION_CODE_MIN_ITEMS,
    SPEC_VALIDATION_CODE_MISSING_REQUIRED_FIELD, SPEC_VALIDATION_CODE_MULTIPLE_REFERENCES,
    SPEC_VALIDATION_CODE_ONE_OF_CASE_MISMATCH, SPEC_VALIDATION_CODE_RESUME_STEP_MISSING,
    SPEC_VALIDATION_CODE_SAME_AS_MISMATCH, SPEC_VALIDATION_CODE_SUMMARY_DUPLICATE,
    SPEC_VALIDATION_CODE_SUMMARY_NOT_IN_DETAIL, SPEC_VALIDATION_CODE_UNITS_UNROUTED,
    SPEC_VALIDATION_CODE_UNIT_AREA_MALFORMED, SPEC_VALIDATION_CODE_UNIT_BUILDS_NOTHING,
    SPEC_VALIDATION_CODE_UNIT_EMITTER_UNKNOWN, SPEC_VALIDATION_CODE_UNKNOWN_FORM_FIELD,
    SPEC_VALIDATION_CODE_UNKNOWN_UNIT, SPEC_VALIDATION_CODE_UNMARKABLE,
    SPEC_VALIDATION_CODE_USE_CASE_STEP_NUMBERING, SPEC_VALIDATION_CODE_VALUE_TYPE_MISMATCH,
};
pub use spec_value_markdown::{
    spec_canonical_value, spec_canonical_values, spec_link_value_references,
    spec_normalize_url_value, spec_normalize_value_markdown, spec_url_autolink,
    spec_value_is_markdown, spec_value_is_url,
};
pub use spec_version_compare::{
    compare_spec_versions, diff_embedded_values, embedded_values_equal, spec_compare_view_text,
    spec_list_item_section_id, spec_list_of_item, spec_round_original_text, SpecCompareView,
    SpecEmbeddedChange, SpecVersionChange, SpecVersionChangeKind, SpecVersionComparison,
    SpecVersionValueKind,
};
