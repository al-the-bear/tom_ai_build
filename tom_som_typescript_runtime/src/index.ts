/**
 * `tom_som_typescript_runtime` — the TypeScript port of the generic TomSpecs
 * object-model runtime (`tom_som_dart_runtime`).
 *
 * This is the value-free, generated-code-free half of the multi-platform spec
 * model: a meta-data loader ({@link SpecModel}), a reflection/resolution surface
 * ({@link SpecReflection}), a sparse in-memory document ({@link SpecDocument}), a
 * validator, and the YAML/Markdown codecs. It has **zero external runtime
 * dependencies** (Node built-ins only; `typescript` is a dev dependency) and is
 * validated against the shared language-agnostic conformance corpus in
 * `tom_som_conformance/corpus`.
 *
 * Re-exports the whole public surface so consumers (including the generated
 * `tom_som_typescript_v0`) import everything from `tom_som_typescript_runtime`.
 */

// paths
export {
  SPEC_PATH_SEPARATOR,
  specPathJoin,
  specPathSegments,
  specParentPath,
  listItemPath,
  splitListItemSegment,
} from './spec_paths';
export type { ListItemSegment } from './spec_paths';

// model
export {
  SpecFieldKind,
  parseFieldKind,
  SpecAnnotation,
  FormFieldSpec,
  SpecField,
  SpecClass,
  SpecRoot,
  SpecModel,
  SpecModelStampCheck,
  KindLink,
  NoArtifactLink,
  SpecListRelation,
  SpecSync,
  SpecSummaryOf,
  SpecDerivation,
  SpecInverseOf,
  SpecExtractsLinks,
  SpecSameAs,
  MILLIS_PER_DAY,
  DEFAULT_MAX_SNAPSHOT_AGE_MS,
  parseStampTimestamp,
  somModelVersionString,
  specCompareVersions,
} from './spec_model';
export type { SpecFieldKindValue } from './spec_model';

// reflection
export { SpecNodeKind, SpecResolution, SpecReflection } from './spec_reflection';
export type { SpecNodeKindValue } from './spec_reflection';

// places and filters of the link vocabulary (tom_specs_model_rules.md §9.7)
export {
  SpecPlaceKind,
  SpecPlaceProblem,
  SpecPlaceException,
  SpecPlace,
  SpecPlaceResolution,
  SpecPlaceFilter,
  SpecSameAsBinding,
  specSameAsBindings,
  SpecSectionPosition,
  specSectionPositions,
} from './spec_place';
export type { SpecPlaceKindValue, SpecPlaceProblemValue } from './spec_place';

// document
export { SpecDocument, SpecListItemMove } from './spec_document';
export type { DocumentJson, ListJson } from './spec_document';

// assembling one document from fragments
export {
  SpecAssemblyOverlap,
  SpecDocumentAssembly,
  assembleSpecDocuments,
} from './spec_document_assembly';
export type { SpecDocumentFragments } from './spec_document_assembly';

// section-id derivation (AA1 criteria 3–6)
export {
  K_SECTION_ID_SLOT,
  effectiveListItemSectionId,
  encodeTwoLetterDate,
  sectionIdPatternPrefix,
  SpecSectionIdCollision,
  generateListItemSectionId,
} from './spec_section_id';

// serialization order (AA1 criterion 7)
export { SpecSerializationOrder } from './spec_serialization_order';

// typed-value store boundary (YRD7)
export {
  somParseInt,
  somFormatInt,
  somParseDouble,
  somFormatDouble,
  somParseNum,
  somFormatNum,
  somParseBool,
  somFormatBool,
  somParseEnumName,
  somFormatEnumName,
  somScalarBase,
  somTypedTextReadable,
  somTypedReading,
  somIsTypedField,
} from './spec_typed_values';

// generic modification API (YRD7)
export { SpecEditor } from './spec_editor';
export type { SomValue } from './spec_editor';

// portable text pattern (regex-free matcher, SOM §9)
export {
  SpecMatchSpan,
  SomPatternError,
  SomTextPattern,
} from './spec_text_pattern';

// lexical/structural query engine (SOM §9)
export {
  SpecStateFilter,
  SpecNodeProjection,
  SpecQueryMatch,
  SpecQuery,
  SpecQueryEngine,
  SpecQueryCursor,
} from './spec_query';
export type { SpecStateFilterValue, SpecQueryInit } from './spec_query';

// constrained node creation (SOM §9)
export {
  SpecCreationCode,
  SpecCreationError,
  checkAddNode,
  SpecNodeCreator,
} from './spec_node_creation';
export type { SpecCreationCodeValue } from './spec_node_creation';

// Phase-4 CodeSpecs specification extract generator (codespecs_mapping.md §1.1.1)
export {
  K_CODE_SPECS_EXTRACT_FORMAT,
  K_CODE_SPEC_KIND_ANNOTATION,
  K_FOLLOW_UP_KIND_ANNOTATION,
  K_NO_ARTIFACT_ANNOTATION,
  CodeSpecsRoutingVerdict,
  CodeSpecsRouting,
  CodeSpecsExtractEntry,
  CodeSpecsSlice,
  CodeSpecsStep,
  CodeSpecsArea,
  CodeSpecsAreaCatalog,
  CodeSpecsExtract,
  CodeSpecsExtractError,
  CodeSpecsExtractor,
  // reading back: extract files and the Stage-B gate record
  K_CODE_SPECS_GATE_RECORD_FILE,
  K_CODE_SPECS_GATE_RECORD_FORMAT,
  K_CODE_SPECS_EXTRACT_FILE_SUFFIX,
  K_CODE_SPECS_GATE_DESCOPED,
  CodeSpecsRecordError,
  parseCodeSpecsExtractYaml,
  codeSpecsYamlString,
  CodeSpecsGateVerdict,
  CodeSpecsGateGap,
  CodeSpecsGateEntry,
  CodeSpecsGateRecord,
  CodeSpecsExcludedArea,
  CodeSpecsExtractSet,
  CodeSpecsFieldRef,
  CodeSpecsRequiredArgument,
  CodeSpecsCarrier,
  codeSpecsClassRouting,
  codeSpecsFieldRouting,
} from './spec_codespecs_extract';
// the generation-unit register of a document (SOM §11.2)
export {
  SpecGenerationUnitMapping,
  SpecGenerationUnit,
  specGenerationUnits,
  specDefaultUnits,
  K_SPEC_STANDARD_EMITTERS,
} from './spec_generation_units';
// the impact walk of the change mode (every root and section, the project's level)
export {
  SpecImpactRowKind,
  SpecImpactRow,
  SpecImpactRootWalk,
  SpecImpactLevel,
  specImpactWalk,
  specImpactLevel,
  specImpactDocumentFiles,
  specImpactWalkMarkdown,
} from './spec_impact_walk';
export type { SpecImpactRowKindValue, SpecImpactFolder } from './spec_impact_walk';
// Phase-4 Stage-A gate (codespecs_prompt.md §4, A1–A5)
export {
  CodeSpecsGate,
  CodeSpecsGateCheck,
  CodeSpecsGateFinding,
  CodeSpecsGateCheckResult,
  CodeSpecsGateReport,
} from './spec_codespecs_gate';
export type {
  CodeSpecsRoutingVerdictValue,
  CodeSpecsFiles,
} from './spec_codespecs_extract';

// validator
export {
  SpecValidationCode,
  SpecValidationError,
  validateDocument,
  specDerivedNumbers,
  deprecatedFieldFindings,
  preambleProseFindings,
} from './spec_validator';
export type {
  SpecValidationCodeValue,
  SpecDerivedNumber,
  SpecDeprecatedField,
  SpecPreambleProse,
} from './spec_validator';

// embedded sections (SOM §11.3 rule 7, SOM §12.3 rule 8): YAML values checked
// against JSON Schemas, written canonically
export {
  SpecEmbeddedContent,
  specEmbeddedContentAt,
  SpecEmbeddedBlock,
  findEmbeddedYamlBlock,
  isEmbeddedRenditionText,
  embeddedYamlFence,
  embeddedTextOfRendition,
  SpecEmbeddedParse,
  parseEmbeddedYaml,
  toEmbeddedJson,
  embeddedSchemaView,
  writeEmbeddedYaml,
  embeddedYamlLines,
  isEmbeddedBlockString,
  embeddedDoubleQuoted,
  SpecEmbeddedFinding,
  checkEmbeddedYaml,
  checkEmbeddedValue,
  checkEmbeddedStored,
  SpecEmbeddedException,
  specEmbeddedSectionId,
  embedded,
  setEmbedded,
  embeddedEntry,
  SpecEmbeddedBinding,
  embeddedCanonicalText,
} from './spec_embedded';
export type {
  SpecEmbeddedMap,
  SpecEmbeddedParseError,
  SpecEmbeddedCheckOptions,
} from './spec_embedded';
export {
  SpecResolvedSchema,
  SpecSchemaResolver,
  SpecJsonSchemaError,
  SpecJsonSchemaUnsupported,
  SpecJsonSchemaResult,
  SpecJsonSchemaChecker,
  SpecSchemaView,
  specJsonPath,
  K_SPEC_PROSE_MEDIA_TYPE,
} from './spec_json_schema';
export type { SpecSchemaResolverInit } from './spec_json_schema';
export { specBundledJsonSchemas } from './spec_bundled_schemas';

// the link checks of one document (tom_specs_model_rules.md §9.7)
export { validateLinks } from './spec_links_validator';

// deriveFields: the derived places of one document, written (§9.7)
export { deriveFields, SpecDeriveChange, SpecDeriveResult } from './spec_derive_fields';

// the document set: syncReport, renameId (tom_specs_model_rules.md §9.7)
export {
  SpecSyncCode,
  specSyncCodeIndex,
  SpecSyncResolution,
  SpecSyncHolder,
  SpecDocumentSetRefusal,
  SpecDocumentSetError,
  SpecSyncPair,
  SpecDocumentSet,
  SpecSyncPlace,
  SpecSyncFinding,
  SpecSyncReport,
  syncReport,
  SpecSetSide,
  SpecSetCheck,
  SpecRenameError,
  SpecRenameChange,
  renameId,
} from './spec_document_set';
// prefill and backfill: the Blueprint into a new Phase 3 document, and the
// accepted Phase 3 end state back into the Blueprint (BP-8, DP-part-operations-2)
export { prefill, SpecPrefillError, SpecPrefillResult } from './spec_prefill';
export {
  backfill,
  SpecBackfillError,
  SpecBackfillChange,
  SpecBackfillLeft,
  SpecBackfillResult,
} from './spec_backfill';
export type {
  SpecSyncCodeValue,
  SpecSyncResolutionValue,
  SpecSyncHolderValue,
  SpecDocumentSetRefusalValue,
  SpecSetOrdered,
  SpecSetValue,
  SpecSetPlaces,
} from './spec_document_set';

// review annotations (SOM §11.9)
export {
  SpecReviewAnnotationKind,
  SpecMarkKind,
  SpecMarkDecision,
  SpecMarkEntry,
  SpecMarkOutcome,
  SpecMarkIssue,
  SpecMarkReport,
  SpecMarkRefusal,
  SpecReviewAnnotation,
  SpecReviewAnnotationCounts,
  SpecQuestionDraft,
  SpecQuestionOption,
  SpecParagraph,
  SpecReviewAnnotationError,
  SpecReviewAnnotations,
  formatCommentBlock,
  formatQuestionBlock,
  applyInlineMarksText,
  K_SPEC_HEADLINE_FIELD,
  decideAllMarksText,
  stripAnnotationsText,
  annotationIssuesText,
  countAnnotationsText,
  SpecMarkedChange,
  markChangeText,
  SpecMarkVote,
  SpecIndividualAnswer,
  SpecConflictAlternative,
  SpecConflictOutcome,
  formatConflictBlock,
  isReviewMemberId,
  isReviewTime,
  normalizeReviewTime,
  systemReviewTime,
  SpecMarkSkip,
  SpecChangeMarkedText,
  changeMarkText,
  hasReleaseChangeMarks,
  acceptReleaseChangesText,
  rejectReleaseChangesText,
  releaseCleanText,
  changeTokenProblem,
  formatChangeToken,
  removeAnnotationBlocksText,
  replaceAnnotationBlocksText,
  SpecReleaseChangeMark,
  releaseChangeMarksOf,
  conflictBlocksOf,
} from './spec_review_annotations';
export type {
  SpecReviewAnnotationKindValue,
  SpecMarkKindValue,
  SpecMarkDecisionValue,
  SpecReviewAnnotationInit,
  SpecReviewJsonOptions,
} from './spec_review_annotations';

// merging the reviewed copies of a team review (SOM §11.9.9)
export {
  SpecReviewMergeError,
  SpecReviewMergeReport,
  SpecReviewMergeResult,
  mergeReviews,
} from './spec_review_merge';
export type {
  SpecReviewMember,
  SpecReviewedCopy,
  SpecReviewMergeOptions,
  SpecMergeReviewer,
  SpecMergeConflict,
  SpecMergeVotes,
  SpecMergeUnanimous,
  SpecMergeAnswers,
  SpecMergeComment,
  SpecMergeAddition,
  SpecMergeGuestQuestion,
  SpecMergeRevision,
} from './spec_review_merge';

// answers of a review round for a step folder (SOM §11.9.7)
export {
  SpecAnswerKind,
  SpecAnswerEntry,
  SpecAnswerCounts,
  SpecAnswerExtract,
  SpecAnswerRenderOptions,
  SpecThreadComment,
  extractAnswers,
  renderAnswers,
} from './spec_answers';
export type { SpecAnswerKindValue, SpecAnswerEntryInit } from './spec_answers';

// facade
export {
  SomNode,
  SomScalar,
  SomList,
  SomVersionError,
  SomEditability,
  somEditabilityFor,
  somWriteStamp,
  checkSomModelVersion,
} from './som_facade';

// metadata core (SOM §7)
export {
  SomMetaKind,
  SomContentTypeMeta,
  SomFormFieldMeta,
  SomFormMeta,
  SomDocMeta,
  SomMetaExtra,
  SomMetaNode,
  SomMetaTree,
  SomMetaRef,
  SomListMetaRef,
} from './spec_meta';
export type {
  SomMetaKindValue,
  SomContentTypeEmbeddedInit,
  SomFormFieldMetaInit,
  SomDocMetaInit,
  SomMetaNodeInit,
  SomMetaRefFactory,
} from './spec_meta';

// meta bridge (spec-model → SomMetaTree)
export { buildSomMetaTree } from './spec_meta_bridge';

// meta diff (agreement oracle: generated trees vs bridge-built trees)
export { somMetaNodeDiff } from './spec_meta_diff';

// yaml codec (hierarchical v2, SOM §12)
export {
  FORMAT_VERSION,
  SpecYamlFormatException,
  SpecYamlContents,
  isPlainYamlScalar,
  nodeKey,
  yamlKey,
  plainKey,
  dedupEmptyLines,
  writeScalar,
  writeHeader,
  writeReviewPass,
  reviewScalar,
  staleReviewPaths,
  rekeyReview,
  SpecDocumentYaml,
  encode as yamlEncode,
  decode as yamlDecode,
} from './spec_document_yaml';
export { YamlFloat, formatYamlFloat } from './yaml';
export type { YamlReviewScalar } from './yaml';

// markdown codec (DocSpecs-conform, SOM §11)
export {
  SpecMarkdownRejectReason,
  SpecMarkdownRejection,
  SpecMarkdownResult,
  SpecMarkdownImport,
  MarkdownFenceTracker,
  SpecDocumentMarkdown,
  type SpecDocumentMarkdownOptions,
  SpecMarkdownRendition,
} from './spec_document_markdown';
export type { SpecMarkdownRejectReasonValue } from './spec_document_markdown';
// the table row every Markdown writer emits (SOM §11.4)
export { specMarkdownTableRow } from './spec_markdown_table';
export {
  specCanonicalValue,
  specCanonicalValues,
  specLinkValueReferences,
  specNormalizeUrlValue,
  specNormalizeValueMarkdown,
  specUrlAutolink,
  specValueIsMarkdown,
  specValueIsUrl,
} from './spec_value_markdown';

// document-set renditions (SOM §11.11)
export {
  SpecSetRenditionMember,
  specRenditionAnchors,
  renderSpecDocumentSet,
  type RenderSpecDocumentSetOptions,
} from './spec_document_set_rendition';

// stripped renditions (SOM §11.10)
export {
  specStripKindNames,
  specStripNotationKinds,
  SpecStripUsageError,
  SpecStripOptions,
  type SpecStripOptionsInit,
  SpecReadableSource,
  SpecReadableHeader,
  SpecStripPiece,
  SpecAppendixEntry,
  SpecStripTextResult,
  stripNotationText,
  SpecStripValueRef,
  SpecStrippedValue,
  SpecStripKept,
  SpecStripFinding,
  SpecStripResult,
  type SpecDocumentStripOptions,
  SpecDocumentStrip,
} from './spec_document_strip';

// the merge back (SOM §11.10)
export {
  SpecStripMergePlaced,
  SpecStripMergeConflict,
  SpecStripValueMerge,
  specStripMergeLabel,
  mergeStrippedValue,
  SpecStripMergedValue,
  SpecStripMergeRefusal,
  SpecStripMergeResult,
  type SpecStripMergeOptions,
  SpecStripMerge,
} from './spec_document_merge';

// docspecs validation (SOM §14)
export {
  DocSpecsViolationRule,
  DocSpecsViolation,
  DocSpecsSection,
  DocSpecsDocument,
  docSpecsIdTransform,
  DocSpecsPatternCheck,
  DocSpecsSubsectionRule,
  DocSpecsSectionType,
  DocSpecsFormField,
  DocSpecsFormType,
  DocSpecsDocumentSection,
  DocSpecsSchema,
  DocSpecsValidator,
  bindDocspecsMarkdown,
} from './docspecs_validator';
export { validateSpecDocument } from './spec_schema_validation';
export {
  registeredNotationKinds,
  NotationFindingCode,
  notationSeverity,
  NotationElement,
  NotationFinding,
  NotationScan,
  scanNotation,
} from './spec_notation';
export type {
  NotationElementType,
  NotationSeverity,
  NotationFindingCodeValue,
} from './spec_notation';
export type {
  DocSpecsViolationRuleValue,
  DocSpecsSectionTypeInit,
  DocSpecsFormFieldInit,
} from './docspecs_validator';

// releases: the release document PRM read with its Blueprint, its checks
// (tom_specs_model_rules.md §2.7) and the heading change ids (SOM §11.2)
export {
  K_RELEASE_VERSION_SOURCE,
  K_RELEASE_VERSION_PATTERN,
  K_CHANGE_ITEM_ID_PATTERN,
  K_CHANGE_ITEM_PATTERN,
  SpecChangeItemRef,
  changesProblem,
} from './release/spec_change_items';
export {
  K_PRM_ROOT_SECTION_ID,
  K_BLUEPRINT_ROOT_SECTION_ID,
  SpecReleasePart,
  SpecTakenInRelease,
  SpecReplayedRelease,
  SpecOwedReplay,
  SpecChangeItem,
  SpecDefectDetail,
  SpecEvidenceRun,
  SpecGapClosure,
  SpecProvider,
  SpecGeneratedTodo,
  SpecDependencyChange,
  SpecSyncPoint,
  SpecDeliveredItem,
  SpecSwitchedOffFeature,
  SpecFeatureStatus,
  SpecDeliveryRecord,
  SpecRelease,
  splitReleaseList,
} from './release/spec_release';
export type { SpecReleaseInit } from './release/spec_release';
// the write path of a release in work: release change marks and the heading
// change ids (SOM §11.9.3 Release change marks, SOM §11.2 changes)
export {
  SpecChangeRefusalCode,
  SpecChangeRefusal,
  SpecChangeMode,
  specChangeMode,
  specReleaseOfPrm,
  SpecChangeContext,
  specChangeSectionOf,
  SpecChangeWriter,
} from './release/spec_change_marks';
export type {
  SpecChangeRefusalCodeValue,
  SpecChangeModeValue,
} from './release/spec_change_marks';
export {
  SpecReleaseFindingCode,
  SpecReleaseSeverity,
  SpecReleaseFinding,
  K_RELEASE_KINDS,
  K_CHANGE_CATEGORIES,
  K_RELEASE_CATEGORY_TABLE,
  releaseCategoryCondition,
  K_CHANGED_ITEM_STATUSES,
  K_LEFT_ITEM_STATUSES,
  K_CODE_ONLY_ROOT_CAUSES,
  K_FEATURE_REGISTRY,
  K_REQUIREMENT_REGISTRIES,
  K_STAGE_REGISTRY,
  K_DEFERRED_REGISTRY,
  K_SHARED_SECTION_REGISTRY,
  releaseChecks,
  releaseFindings,
  sortReleaseFindings,
  releaseLineFindings,
  releaseLineOf,
  dependencyChangeAvailable,
  releaseRegistryIds,
} from './release/spec_release_checks';
export type {
  SpecReleaseFindingCodeValue,
  SpecReleaseSeverityValue,
} from './release/spec_release_checks';
// a release folder created from its base (tom_specs_release_cycles.md
// §RCY-FLD-CRE, §RCY-FLD-INI): the base documents stripped, the new PRM
export {
  SpecReleaseFolderRefusalCode,
  SpecReleaseFolderRefusal,
  SpecReleaseFolderBase,
  SpecReleaseFolder,
  K_FINISHED_DEPENDENCY_CHANGE_STATUSES,
  K_OPEN_SYNC_POINT_STATES,
  K_NEW_RELEASE_STATUS,
  K_RELEASE_FOLDER_AUTHOR,
  createReleaseFolder,
  compareReleaseVersions,
  releaseVersionBump,
} from './release/spec_release_folder';
export type {
  SpecReleaseFolderRefusalCodeValue,
  CreateReleaseFolderOptions,
} from './release/spec_release_folder';
// two versions of a document compared value by value, and the end of a
// review round: the round change report, then the release change marks
// removed (tom_specs_release_cycles.md §RCY-MRK-RND; the change report
// format, tom_specs_change_report.md)
export {
  SpecCompareView,
  SpecVersionChangeKind,
  SpecVersionValueKind,
  SpecEmbeddedChange,
  SpecVersionChange,
  SpecVersionComparison,
  specCompareViewText,
  specRoundOriginalText,
  compareSpecVersions,
  diffEmbeddedValues,
  embeddedValuesEqual,
  specListOfItem,
  specListItemSectionId,
} from './release/spec_version_compare';
export type {
  SpecCompareViewValue,
  SpecVersionChangeKindValue,
  SpecVersionValueKindValue,
} from './release/spec_version_compare';
export {
  K_CHANGE_REPORT_DOC_SPEC,
  K_CHANGE_REPORT_SCHEMA_ID,
  K_CHANGE_REPORT_PLANNING_DOC_SPEC,
  SpecPlanningWrite,
  K_CHANGE_REPORT_MEDIA_TYPE,
  SpecRoundEndRefusalCode,
  SpecRoundEndRefusal,
  SpecRoundChange,
  SpecRoundSection,
  SpecRemovedMarks,
  SpecRoundEnd,
  specRoundEndRelease,
  roundEnd,
  baseToReleaseReport,
  specSectionChain,
} from './release/spec_round_end';
export type {
  SpecRoundEndRefusalCodeValue,
  RoundEndOptions,
  BaseToReleaseOptions,
} from './release/spec_round_end';
// one section's history through a release, read from its round change
// reports (tom_specs_release_cycles.md §RCY-MRK-RND)
export {
  SpecSectionHistoryRefusalCode,
  SpecSectionHistoryRefusal,
  SpecChangeReportSection,
  SpecChangeReport,
  SpecSectionRound,
  SpecSectionHistory,
  sectionHistory,
} from './release/spec_section_history';
export type {
  SpecSectionHistoryRefusalCodeValue,
  SectionHistoryOptions,
} from './release/spec_section_history';
// a release's change report: its round reports in order, the base-to-release
// report, the completeness check and the index (BP-9,
// tom_specs_release_cycles.md §RCY-MRK-REP)
export {
  K_RELEASE_REPORT_INDEX_DOC_SPEC,
  SpecEscapedChange,
  SpecReleaseArtefactPart,
  SpecReleaseReport,
  releaseReport,
} from './release/spec_release_report';
export type { ReleaseReportOptions } from './release/spec_release_report';
// the change set of a release written: change items added, taken, removed,
// dropped and moved in its PRM (tom_specs_release_cycles.md §RCY-MOD)
export {
  SpecChangeSetRefusalCode,
  SpecChangeSetError,
  K_CHANGE_CATEGORY_LETTERS,
  K_CHANGE_SOURCES,
  K_CHANGE_LINK_FIELDS,
  K_REMOVABLE_ITEM_STATUSES,
  SpecChangeSetOp,
  SpecChangeSetOpResult,
  SpecChangeSetResult,
  applyChangeSetOps,
} from './release/spec_change_set';
export type {
  SpecChangeSetRefusalCodeValue,
  ChangeSetOptions,
} from './release/spec_change_set';
// the three-way merge of two versions of a specification against their
// common base, and its split back into fragments
// (tom_specs_release_cycles.md §RCY-PAR-TAK)
export {
  SpecThreeWayConflict,
  SpecThreeWayChange,
  SpecThreeWayRename,
  SpecThreeWayReport,
  SpecThreeWayResult,
  mergeThreeWay,
  splitIntoFragments,
} from './release/spec_three_way_merge';
export type { SpecThreeWayOptions } from './release/spec_three_way_merge';
// a take-in: another line's released release merged into a release in work
// as release change marks (tom_specs_release_cycles.md §RCY-PAR-TAK)
export {
  SpecTakeInRefusalCode,
  SpecTakeInRefusal,
  SpecTakeInSide,
  SpecTakeInMark,
  SpecTakeInOverlap,
  SpecTakeInResult,
  takeIn,
  takeInFlowsForward,
} from './release/spec_take_in';
export type { SpecTakeInRefusalCodeValue, TakeInOptions } from './release/spec_take_in';
// a replay: another line's released release run again as a new patch
// release, and the debt recorded before it (tom_specs_release_cycles.md
// §RCY-PAR-REP)
export {
  SpecReplayRefusalCode,
  SpecReplayRefusal,
  SpecReplayedItem,
  SpecReplayResult,
  SpecOweReplayResult,
  SpecOwedReplayState,
  replay,
  oweReplay,
  owedReplayStates,
} from './release/spec_replay';
export type { SpecReplayRefusalCodeValue, ReplayOptions, OweReplayOptions } from './release/spec_replay';
// the dependency double check: the PRM's dependency changes and change set
// against the todo files (tom_specs_release_cycles.md, the dependency
// changes; tomspecs :spec-dep-check)
export {
  SpecDepCheckCode,
  SpecDepTodoProcess,
  SpecDepTodo,
  SpecDepCheckFinding,
  SpecDepCheckResult,
  K_DEP_FRAGMENT_MEDIA_TYPE,
  K_DEP_AGREED_FLOW_STATUSES,
  K_OPEN_TODO_STATUSES,
  phaseAfterGate,
  checkDependencies,
} from './release/spec_dep_check';
export type { SpecDepCheckCodeValue, DepCheckOptions } from './release/spec_dep_check';
// the dependency update: what is to be filed per provider kind, the
// back-sync, the planning state written into the PRM and the proposals
// (tom_specs_release_cycles.md §RCY-DEP-UPD; tomspecs :spec-dep-update)
export {
  K_DEP_UPDATE_PLAN_FORMAT,
  K_DEP_UPDATE_PLAN_VERSION,
  K_DEP_UPDATE_PLAN_SCHEMA_ID,
  K_DEP_UPDATE_APPLIED_FORMAT,
  K_DEP_TRACKING_FLOW,
  K_DEP_CHANGES_MEDIA_TYPE,
  K_DEP_PLANNING_PLACES,
  specPlanningWrites,
  K_DEP_UPDATE_ON_EVENT,
  K_DEP_ENTRY_STATES,
  K_DEP_AGREED_STATES,
  K_DEP_REFUSED_FLOW_STATUSES,
  K_DEP_NEGOTIATION_OUTCOMES,
  SpecDepProposalKind,
  SpecDepUpdateRefusal,
  SpecDepUpdatePlan,
  SpecDepUpdateResult,
  depUpdateIdStem,
  planDependencyUpdate,
  applyDependencyUpdate,
} from './release/spec_dep_update';
export type { DepUpdateOptions } from './release/spec_dep_update';
// the specification's open scope in the candidates group: the plan that
// keeps a product's candidates group level with the Blueprint's deferred
// features and open stages (tom_specs_release_cycles.md §RCY-CAN-PRO;
// tomspecs :spec-candidates-sync)
export {
  K_CANDIDATES_SYNC_PLAN_FORMAT,
  K_CANDIDATES_SYNC_PLAN_VERSION,
  K_CANDIDATES_SYNC_PLAN_SCHEMA_ID,
  K_CANDIDATE_FLOW,
  K_CANDIDATE_FLOW_ACCEPTED,
  K_CANDIDATE_CATEGORY_FEATURE,
  K_CANDIDATE_CLOSED_STATUSES,
  SpecCandidatesSyncPlan,
  candidatesSyncIdStem,
  candidatesFileOf,
  planCandidatesSync,
} from './release/spec_candidates_sync';
export type { CandidatesSyncOptions } from './release/spec_candidates_sync';
// the consolidation of a major: what its released releases delivered, read
// from their delivery records (tom_specs_release_cycles.md §RCY-PRM-DLV,
// §RCY-MAJ)
export {
  SpecConsolidationFindingCode,
  SpecConsolidationFinding,
  SpecConsolidatedEntry,
  SpecConsolidatedItem,
  SpecNotDelivered,
  SpecConsolidation,
  K_TAKEN_ITEM_STATUSES,
  releaseMinorLine,
  consolidate,
} from './release/spec_consolidate';
export type { SpecConsolidationFindingCodeValue } from './release/spec_consolidate';
// the history reset at a major and the clarification merge
// (tom_specs_release_cycles.md §RCY-MAJ, §RCY-DEF-MRG)
export {
  K_BASELINE_ENTRY_STEM,
  K_CLARIFICATION_WORKLIST_FORMAT,
  K_CLARIFICATION_WORKLIST_FORMAT_VERSION,
  SpecMajorBaselineRefusalCode,
  SpecMajorBaselineRefusal,
  SpecDroppedRevision,
  SpecBaselineStatus,
  SpecBaselineDocument,
  SpecMajorBaseline,
  SpecClarification,
  SpecClarificationItem,
  SpecClarificationWorklist,
  SpecClarificationFindingCode,
  SpecClarificationFinding,
  SpecClarificationOutcome,
  SpecClarificationCheck,
  baselineEntryId,
  releaseMajorOf,
  revisionListPath,
  specItemIdOf,
  majorBaseline,
  testMappingsOfBacklinks,
  clarificationWorklist,
  checkClarifications,
} from './release/spec_major_baseline';
// the defect tools' document side: every criterion and example with its
// item and origin (a clarification carries an origin)
export { K_CRITERION_LISTS, SpecCriterion, specCriteria } from './release/spec_defect_tools';
// release views and traces: the view filtered by the features a release
// delivers, its notes, and the trace from a change item to its sections,
// areas, code and tests
export {
  K_RELEASE_VIEW_EXCLUDED_STATUSES,
  K_TRACE_STRIP_COLUMNS,
  SpecReleaseViewLater,
  SpecReleaseViewState,
  SpecReleaseViewItem,
  SpecReleaseView,
  SpecReleaseNoteItem,
  SpecReleaseNoteDocument,
  SpecReleaseNotes,
  SpecTraceState,
  SpecTraceRoute,
  SpecTraceExtractEntry,
  SpecTraceRun,
  SpecTraceSection,
  SpecTrace,
  releaseViewFeatures,
  releaseView,
  releaseNotes,
  specTrace,
} from './release/spec_release_views';
export type {
  SpecReleaseViewLaterValue,
  SpecReleaseViewStateValue,
  SpecTraceStateValue,
} from './release/spec_release_views';
export type {
  SpecMajorBaselineRefusalCodeValue,
  SpecBaselineStatusValue,
  SpecClarificationFindingCodeValue,
  SpecClarificationOutcomeValue,
} from './release/spec_major_baseline';
// the semantic diff of two specification versions, document by document and
// section by section, and its report (RC-T1, tom_specs_release_cycles.md)
export {
  SpecDiffMarks,
  SpecDiffChangeKind,
  SpecDiffRefusalCode,
  SpecDiffRefusal,
  SpecDiffChange,
  SpecDiffDocument,
  SpecDiff,
  specDiff,
  specDiffMarkdown,
} from './release/spec_diff';
export type {
  SpecDiffMarksValue,
  SpecDiffChangeKindValue,
  SpecDiffRefusalCodeValue,
  SpecDiffOptions,
} from './release/spec_diff';
// the cross-product check over shared sections: one verdict per shared
// section of two products' specifications, and a section's extract
// (tom_specs_release_cycles.md §RCY-SYN-CHK, tom_specs_model_rules.md §9.7.1)
export {
  SpecSyncVerdict,
  K_SYNC_CLEAN_VERDICTS,
  K_BLUEPRINT_SECTION_ID,
  K_SHARED_SECTIONS_LIST_ID,
  SpecSharedSection,
  sharedSectionsOf,
  SpecSyncSide,
  SpecSyncAgreed,
  SpecSyncDiffEntry,
  SpecSyncSectionResult,
  SpecSyncResult,
  syncCheck,
  SpecResolvedSection,
  resolveSharedSection,
  sharedSectionValues,
  SpecSectionExtract,
  SpecExtractFragment,
  sectionExtract,
  extractBodyDocuments,
  alignExtract,
} from './release/spec_sync_check';
export type { SectionExtractOptions, SpecSyncVerdictValue, SyncCheckOptions } from './release/spec_sync_check';
// the impact set of a release's change set: the sections written and relied
// on, their CodeSpecs areas, tests and code, per change item (RC-T4,
// tom_specs_release_cycles.md §RCY-PTH-P0)
export {
  codeSpecsIrDocument,
  K_IMPACT_SET_FORMAT,
  K_IMPACT_SET_FORMAT_VERSION,
  SpecImpactVerdictKind,
  SpecImpactSetRefusalCode,
  SpecImpactSetRefusal,
  SpecImpactVerdict,
  SpecImpactVerdicts,
  SpecImpactTestMapping,
  readImpactTestsMap,
  SpecImpactFindingCode,
  SpecImpactFinding,
  SpecImpactSet,
  impactSet,
  impactEvaluationMarkdown,
} from './release/spec_impact_set';
export type {
  SpecImpactVerdictKindValue,
  SpecImpactSetRefusalCodeValue,
  SpecImpactFindingCodeValue,
  ImpactSetOptions,
} from './release/spec_impact_set';
