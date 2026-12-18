'use strict';

/**
 * The package-root names TS `index.ts` has and this runtime once lacked or
 * spelled differently (runtime parity audit, `runtime_parity.md` § javascript):
 * `formatYamlFloat`, `MILLIS_PER_DAY` and the `K_CODE_SPECS_*` /
 * `K_CODE_SPEC_KIND_ANNOTATION` names beside the JS `K_CODESPECS_*` /
 * `K_CODESPEC_KIND_ANNOTATION` ones. The expected values are the TypeScript
 * runtime's for the same input.
 *
 * When the TypeScript runtime is built beside this package (a workspace
 * checkout), every name its `index.ts` exports is also checked to exist here.
 */

const { test } = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');

const R = require('../tom_som_runtime/index.js');

test('formatYamlFloat writes the canonical review-pass float, as TS', () => {
  const cases = [
    [3, '3.0'],
    [-0, '-0.0'],
    [0.1, '0.1'],
    [1e21, '1e+21'],
    [1e-7, '1e-7'],
    [NaN, '.nan'],
    [Infinity, '.inf'],
    [-Infinity, '-.inf'],
    [100000000000000000000, '100000000000000000000.0'],
  ];
  for (const [x, want] of cases) {
    assert.strictEqual(R.formatYamlFloat(x), want, String(x));
  }
  assert.strictEqual(R.formatYamlFloat, require('../tom_som_runtime/yaml.js').floatText);
});

test('MILLIS_PER_DAY is exported', () => {
  assert.strictEqual(R.MILLIS_PER_DAY, 86400000);
});

test('the TS constant names carry the JS constants\' values', () => {
  const pairs = [
    ['K_CODE_SPECS_EXTRACT_FORMAT', 'K_CODESPECS_EXTRACT_FORMAT', 3],
    ['K_CODE_SPEC_KIND_ANNOTATION', 'K_CODESPEC_KIND_ANNOTATION', 'CodeSpecKind'],
    ['K_CODE_SPECS_GATE_RECORD_FILE', 'K_CODESPECS_GATE_RECORD_FILE', 'gate.verdicts.yaml'],
    ['K_CODE_SPECS_GATE_RECORD_FORMAT', 'K_CODESPECS_GATE_RECORD_FORMAT', 1],
    ['K_CODE_SPECS_EXTRACT_FILE_SUFFIX', 'K_CODESPECS_EXTRACT_FILE_SUFFIX', '.extract.yaml'],
    ['K_CODE_SPECS_GATE_DESCOPED', 'K_CODESPECS_GATE_DESCOPED', 'descoped'],
  ];
  for (const [ts, js, value] of pairs) {
    assert.strictEqual(R[ts], value, ts);
    assert.strictEqual(R[js], value, js);
  }
});

test('every name TS index.ts exports exists here (workspace checkout only)', (t) => {
  const tsIndex = path.join(__dirname, '..', '..', 'tom_som_typescript_runtime', 'dist', 'src', 'index.js');
  if (!fs.existsSync(tsIndex)) {
    t.skip('tom_som_typescript_runtime is not built beside this package');
    return;
  }
  const missing = Object.keys(require(tsIndex))
    .filter((n) => !(n in R))
    .filter((n) => !PENDING_PARITY.has(n));
  assert.deepStrictEqual(missing, []);
});

/**
 * TS names this runtime does not have yet, each with the todo that ports it.
 */
const PENDING_PARITY = new Set([
  // The canonical form of value Markdown (SOM §11.3, *Markdown inside a
  // value*): spec_value_markdown.ts — ported by
  // mdclean3_alrk-normalizer-seven-other-runtimes.
  'specLinkValueReferences',
  'specNormalizeValueMarkdown',
  'specValueIsMarkdown',
  // Embedded sections (SOM §11.3 rule 7): spec_embedded.ts,
  // spec_json_schema.ts, spec_bundled_schemas.ts and the review refusals —
  // ported by 14_rcy2_alfj-embedded-sections-prm-checks-change-marks.
  'SpecEmbeddedContent',
  'specEmbeddedContentAt',
  'SpecEmbeddedBlock',
  'findEmbeddedYamlBlock',
  'isEmbeddedRenditionText',
  'embeddedYamlFence',
  'embeddedTextOfRendition',
  'SpecEmbeddedParse',
  'parseEmbeddedYaml',
  'toEmbeddedJson',
  'embeddedSchemaView',
  'writeEmbeddedYaml',
  'embeddedYamlLines',
  'isEmbeddedBlockString',
  'embeddedDoubleQuoted',
  'SpecEmbeddedFinding',
  'checkEmbeddedYaml',
  'checkEmbeddedValue',
  'checkEmbeddedStored',
  'SpecEmbeddedException',
  'specEmbeddedSectionId',
  'embedded',
  'setEmbedded',
  'embeddedEntry',
  'SpecEmbeddedBinding',
  'embeddedCanonicalText',
  'SpecResolvedSchema',
  'SpecSchemaResolver',
  'SpecJsonSchemaError',
  'SpecJsonSchemaUnsupported',
  'SpecJsonSchemaResult',
  'SpecJsonSchemaChecker',
  'SpecSchemaView',
  'specJsonPath',
  'specBundledJsonSchemas',
  'SpecMarkRefusal',
  // Releases (tom_specs_model_rules.md §2.7, SOM §11.2 `changes`):
  // release/spec_change_items.ts, release/spec_release.ts and
  // release/spec_release_checks.ts — ported by
  // 14_rcy2_alfj-embedded-sections-prm-checks-change-marks.
  'K_RELEASE_VERSION_SOURCE',
  'K_RELEASE_VERSION_PATTERN',
  'K_CHANGE_ITEM_ID_PATTERN',
  'K_CHANGE_ITEM_PATTERN',
  'SpecChangeItemRef',
  'changesProblem',
  'K_PRM_ROOT_SECTION_ID',
  'K_BLUEPRINT_ROOT_SECTION_ID',
  'SpecReleasePart',
  'SpecTakenInRelease',
  'SpecReplayedRelease',
  'SpecOwedReplay',
  'SpecChangeItem',
  'SpecDefectDetail',
  'SpecEvidenceRun',
  'SpecGapClosure',
  'SpecProvider',
  'SpecGeneratedTodo',
  'SpecDependencyChange',
  'SpecSyncPoint',
  'SpecDeliveredItem',
  'SpecSwitchedOffFeature',
  'SpecFeatureStatus',
  'SpecDeliveryRecord',
  'SpecRelease',
  'splitReleaseList',
  'SpecReleaseFindingCode',
  'SpecReleaseSeverity',
  'SpecReleaseFinding',
  'K_RELEASE_KINDS',
  'K_CHANGE_CATEGORIES',
  'K_RELEASE_CATEGORY_TABLE',
  'releaseCategoryCondition',
  'K_CHANGED_ITEM_STATUSES',
  'K_LEFT_ITEM_STATUSES',
  'K_CODE_ONLY_ROOT_CAUSES',
  'K_FEATURE_REGISTRY',
  'K_REQUIREMENT_REGISTRIES',
  'K_STAGE_REGISTRY',
  'K_SHARED_SECTION_REGISTRY',
  'releaseChecks',
  'releaseFindings',
  'sortReleaseFindings',
  'releaseLineFindings',
  'releaseLineOf',
  'dependencyChangeAvailable',
  // Release change marks (SOM §11.9.3 Release change marks, SOM §11.9.5;
  // SOM §11.2 `changes`): the change-item token read and decided in
  // spec_review_annotations.ts, the prose marker of spec_json_schema.ts, and
  // the write path release/spec_change_marks.ts — ported by
  // 14_rcy2_alfj-embedded-sections-prm-checks-change-marks.
  'SpecMarkSkip',
  'SpecChangeMarkedText',
  'changeMarkText',
  'hasReleaseChangeMarks',
  'acceptReleaseChangesText',
  'rejectReleaseChangesText',
  'releaseCleanText',
  'changeTokenProblem',
  'formatChangeToken',
  'removeAnnotationBlocksText',
  'replaceAnnotationBlocksText',
  'K_SPEC_PROSE_MEDIA_TYPE',
  'SpecChangeRefusalCode',
  'SpecChangeRefusal',
  'SpecChangeMode',
  'specChangeMode',
  'specReleaseOfPrm',
  'SpecChangeContext',
  'specChangeSectionOf',
  'SpecChangeWriter',
  // Release folders (tom_specs_release_cycles.md §RCY-FLD-CRE, §RCY-FLD-INI):
  // release/spec_release_folder.ts — ported by
  // 14_rcy2_alfj-embedded-sections-prm-checks-change-marks.
  'SpecReleaseFolderRefusalCode',
  'SpecReleaseFolderRefusal',
  'SpecReleaseFolderBase',
  'SpecReleaseFolder',
  'K_FINISHED_DEPENDENCY_CHANGE_STATUSES',
  'K_OPEN_SYNC_POINT_STATES',
  'K_NEW_RELEASE_STATUS',
  'createReleaseFolder',
  'compareReleaseVersions',
  'releaseVersionBump',
  // Two versions of a document compared and the end of a review round
  // (tom_specs_release_cycles.md §RCY-MRK-RND; the change report format):
  // release/spec_version_compare.ts and release/spec_round_end.ts — ported by
  // 14_rcy2_alfj-embedded-sections-prm-checks-change-marks.
  'SpecCompareView',
  'SpecVersionChangeKind',
  'SpecVersionValueKind',
  'SpecEmbeddedChange',
  'SpecVersionChange',
  'SpecVersionComparison',
  'specCompareViewText',
  'specRoundOriginalText',
  'compareSpecVersions',
  'diffEmbeddedValues',
  'embeddedValuesEqual',
  'specListOfItem',
  'K_CHANGE_REPORT_DOC_SPEC',
  'K_CHANGE_REPORT_SCHEMA_ID',
  'K_CHANGE_REPORT_MEDIA_TYPE',
  'SpecRoundEndRefusalCode',
  'SpecRoundEndRefusal',
  'SpecRoundChange',
  'SpecRoundSection',
  'SpecRemovedMarks',
  'SpecRoundEnd',
  'specRoundEndRelease',
  'roundEnd',
  'specListItemSectionId',
  'specSectionChain',
  // A section's history from a release's round reports
  // (tom_specs_release_cycles.md §RCY-MRK-HIS): the text readers in
  // spec_review_annotations.ts and release/spec_section_history.ts — ported by
  // 14_rcy3_alfj-round-end-section-history-diff-merge.
  'SpecReleaseChangeMark',
  'releaseChangeMarksOf',
  'conflictBlocksOf',
  'SpecSectionHistoryRefusalCode',
  'SpecSectionHistoryRefusal',
  'SpecChangeReportSection',
  'SpecChangeReport',
  'SpecSectionRound',
  'SpecSectionHistory',
  'sectionHistory',
  // The semantic diff of two specification versions (RC-T1):
  // release/spec_diff.ts — ported by
  // 14_rcy3_alfj-round-end-section-history-diff-merge.
  'SpecDiffMarks',
  'SpecDiffChangeKind',
  'SpecDiffRefusalCode',
  'SpecDiffRefusal',
  'SpecDiffChange',
  'SpecDiffDocument',
  'SpecDiff',
  'specDiff',
  'specDiffMarkdown',
  // The impact set of a release (RC-T4): release/spec_impact_set.ts — ported
  // by 14_rcy3_alfj-round-end-section-history-diff-merge.
  'K_IMPACT_SET_FORMAT',
  'K_IMPACT_SET_FORMAT_VERSION',
  'SpecImpactVerdictKind',
  'SpecImpactSetRefusalCode',
  'SpecImpactSetRefusal',
  'SpecImpactVerdict',
  'SpecImpactVerdicts',
  'SpecImpactTestMapping',
  'readImpactTestsMap',
  'SpecImpactFindingCode',
  'SpecImpactFinding',
  'SpecImpactSet',
  'impactSet',
  'impactEvaluationMarkdown',
  // The change report of a release (BP-9): release/spec_release_report.ts and
  // baseToReleaseReport in release/spec_round_end.ts — ported by
  // 14_rcy3_alfj-round-end-section-history-diff-merge.
  'K_RELEASE_REPORT_INDEX_DOC_SPEC',
  'SpecEscapedChange',
  'SpecReleaseArtefactPart',
  'SpecReleaseReport',
  'releaseReport',
  'baseToReleaseReport',
  // The change set of a release written: release/spec_change_set.ts —
  // ported by 14_rcy3_alfj-round-end-section-history-diff-merge.
  'SpecChangeSetRefusalCode',
  'SpecChangeSetError',
  'K_CHANGE_CATEGORY_LETTERS',
  'K_CHANGE_SOURCES',
  'K_CHANGE_LINK_FIELDS',
  'K_REMOVABLE_ITEM_STATUSES',
  'SpecChangeSetOp',
  'SpecChangeSetOpResult',
  'SpecChangeSetResult',
  'applyChangeSetOps',
  // The three-way merge: release/spec_three_way_merge.ts — ported by
  // 14_rcy3_alfj-round-end-section-history-diff-merge.
  'SpecThreeWayConflict',
  'SpecThreeWayChange',
  'SpecThreeWayReport',
  'SpecThreeWayResult',
  'mergeThreeWay',
  'splitIntoFragments',
  // The take-in: release/spec_take_in.ts — ported by
  // 14_rcy3_alfj-round-end-section-history-diff-merge.
  'SpecTakeInRefusalCode',
  'SpecTakeInRefusal',
  'SpecTakeInSide',
  'SpecTakeInMark',
  'SpecTakeInOverlap',
  'SpecTakeInResult',
  'takeIn',
  'takeInFlowsForward',
  // The replay: release/spec_replay.ts — ported by
  // 14_rcy3_alfj-round-end-section-history-diff-merge.
  'SpecReplayRefusalCode',
  'SpecReplayRefusal',
  'SpecReplayedItem',
  'SpecReplayResult',
  'SpecOweReplayResult',
  'SpecOwedReplayState',
  'replay',
  'oweReplay',
  'owedReplayStates',
  // The cross-product check: release/spec_sync_check.ts — ported by
  // 14_rcy3_alfj-round-end-section-history-diff-merge.
  'SpecSyncVerdict',
  'K_SYNC_CLEAN_VERDICTS',
  'K_BLUEPRINT_SECTION_ID',
  'K_SHARED_SECTIONS_LIST_ID',
  'SpecSharedSection',
  'sharedSectionsOf',
  'SpecSyncSide',
  'SpecSyncAgreed',
  'SpecSyncDiffEntry',
  'SpecSyncSectionResult',
  'SpecSyncResult',
  'syncCheck',
  'SpecResolvedSection',
  'resolveSharedSection',
  'sharedSectionValues',
  'SpecSectionExtract',
  'sectionExtract',
  // The consolidation of a major: release/spec_consolidate.ts, and the
  // registry-ids helper of the release checks — ported by
  // 14_rcy3_alfj-round-end-section-history-diff-merge.
  'releaseRegistryIds',
  'SpecConsolidationFindingCode',
  'SpecConsolidationFinding',
  'SpecConsolidatedEntry',
  'SpecConsolidatedItem',
  'SpecNotDelivered',
  'SpecConsolidation',
  'K_TAKEN_ITEM_STATUSES',
  'releaseMinorLine',
  'consolidate',
  // The history reset at a major and the clarification merge:
  // release/spec_major_baseline.ts — ported by
  // 14_rcy3_alfj-round-end-section-history-diff-merge.
  'K_BASELINE_ENTRY_STEM',
  'K_CLARIFICATION_WORKLIST_FORMAT',
  'K_CLARIFICATION_WORKLIST_FORMAT_VERSION',
  'SpecMajorBaselineRefusalCode',
  'SpecMajorBaselineRefusal',
  'SpecDroppedRevision',
  'SpecBaselineStatus',
  'SpecBaselineDocument',
  'SpecMajorBaseline',
  'SpecClarification',
  'SpecClarificationItem',
  'SpecClarificationWorklist',
  'SpecClarificationFindingCode',
  'SpecClarificationFinding',
  'SpecClarificationOutcome',
  'SpecClarificationCheck',
  'baselineEntryId',
  'releaseMajorOf',
  'revisionListPath',
  'specItemIdOf',
  'majorBaseline',
  'testMappingsOfBacklinks',
  'clarificationWorklist',
  'checkClarifications',
  // Release views and traces: release/spec_release_views.ts — ported by
  // 14_rcy3_alfj-round-end-section-history-diff-merge.
  'K_RELEASE_VIEW_EXCLUDED_STATUSES',
  'K_TRACE_STRIP_COLUMNS',
  'SpecReleaseViewLater',
  'SpecReleaseViewState',
  'SpecReleaseViewItem',
  'SpecReleaseView',
  'SpecReleaseNoteItem',
  'SpecReleaseNoteDocument',
  'SpecReleaseNotes',
  'SpecTraceState',
  'SpecTraceRoute',
  'SpecTraceExtractEntry',
  'SpecTraceRun',
  'SpecTraceSection',
  'SpecTrace',
  'releaseViewFeatures',
  'releaseView',
  'releaseNotes',
  'specTrace',
  'codeSpecsIrDocument',
  // The defect tools' document side: release/spec_defect_tools.ts — ported
  // by 14_rcy3_alfj-round-end-section-history-diff-merge.
  'K_CRITERION_LISTS',
  'SpecCriterion',
  'specCriteria',
  // The dependency double check (release/spec_dep_check.ts) — ported by
  // 14_rcy4_alkt-dependency-double-check-other-seven-runtimes.
  'K_DEP_FRAGMENT_MEDIA_TYPE',
  'K_DEP_AGREED_FLOW_STATUSES',
  'K_OPEN_TODO_STATUSES',
  'SpecDepCheckCode',
  'SpecDepTodoProcess',
  'SpecDepTodo',
  'SpecDepCheckFinding',
  'SpecDepCheckResult',
  'phaseAfterGate',
  'checkDependencies',
  // The dependency update and the round end's planning writes
  // (release/spec_dep_update.ts, release/spec_round_end.ts) — ported by
  // 14_rcy4b_alll-dependency-update-other-seven-runtimes.
  'K_CHANGE_REPORT_PLANNING_DOC_SPEC',
  'SpecPlanningWrite',
  'specPlanningWrites',
  'K_DEP_UPDATE_PLAN_FORMAT',
  'K_DEP_UPDATE_PLAN_VERSION',
  'K_DEP_UPDATE_PLAN_SCHEMA_ID',
  'K_DEP_UPDATE_APPLIED_FORMAT',
  'K_DEP_TRACKING_FLOW',
  'K_DEP_CHANGES_MEDIA_TYPE',
  'K_DEP_PLANNING_PLACES',
  'K_DEP_UPDATE_ON_EVENT',
  'K_DEP_ENTRY_STATES',
  'K_DEP_AGREED_STATES',
  'K_DEP_REFUSED_FLOW_STATUSES',
  'K_DEP_NEGOTIATION_OUTCOMES',
  'SpecDepProposalKind',
  'SpecDepUpdateRefusal',
  'SpecDepUpdatePlan',
  'SpecDepUpdateResult',
  'depUpdateIdStem',
  'planDependencyUpdate',
  'applyDependencyUpdate',
  // The candidates sync (release/spec_candidates_sync.ts) — ported by
  // 14_rcy4c_allu-candidates-sync-other-seven-runtimes.
  'K_CANDIDATES_SYNC_PLAN_FORMAT',
  'K_CANDIDATES_SYNC_PLAN_VERSION',
  'K_CANDIDATES_SYNC_PLAN_SCHEMA_ID',
  'K_CANDIDATE_FLOW',
  'K_CANDIDATE_FLOW_ACCEPTED',
  'K_CANDIDATE_CATEGORY_FEATURE',
  'K_CANDIDATE_CLOSED_STATUSES',
  'SpecCandidatesSyncPlan',
  'candidatesSyncIdStem',
  'candidatesFileOf',
  'planCandidatesSync',
]);

test('no pending-parity name is here already (the exception ends with its port)', () => {
  const present = [...PENDING_PARITY].filter((n) => n in R);
  assert.deepStrictEqual(present, []);
});
