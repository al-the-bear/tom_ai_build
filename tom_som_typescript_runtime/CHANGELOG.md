# Changelog

## Unreleased

- The interface extract takes referenced entries from the other documents
  of the set (tom_specs rcyfin2): `sectionExtract(model, doc, path, {set})`
  looks an id the section's own document holds no entry of up in the other
  documents of the `SpecDocumentSet` (in the set's order, the Blueprint
  last, the document identical to `doc` passed over); each document that
  gives entries becomes a `SpecExtractFragment` (`name`, `rootType`,
  `document` with only those entries kept, `referenced`) in
  `SpecSectionExtract.fragments`, and `external` lists only the ids no
  document holds. `extractBodyDocuments(text)` splits a multi-document body
  at each `---` line; the dependency check's body drift reads the
  interface's own (first) fragment. Conformance tier
  `section_extract_cases.json` (`tests/section_extract_case_runner.ts`).

- The candidates sync (`planCandidatesSync`) reads what blocks a candidate
  from the release documents' dependency changes, no longer from the
  Blueprint (model 1.32.0 removes its `dependencyChanges` fields): an entry
  of a release that is not withdrawn blocks the candidate of every feature
  it names in `neededBy.features`, of every feature whose target stage it
  names in `neededBy.stages`, and of every deferred item it names in
  `neededBy.deferred`, by its generated todos (`generated`) that are still
  open; an entry that has none is the finding `unfiledDependency`, named
  `<product>@<version>#DEP-<n>`.
- `SpecDependencyChange.neededByDeferred` reads `spec.neededBy.deferred`
  (dependency change 1.5, bundled); the release checks refer it into the
  Blueprint's deferred scope (`K_DEFERRED_REGISTRY`, `DFSCP`,
  `prmReference`), and the dependency check counts a deferred item of the
  Blueprint as a need (`depUnneeded`).
- The document codec's YAML reader (`parse` in `yaml.ts`) refuses text it
  cannot read with a `YamlSyntaxError` naming the line, instead of skipping a
  mapping line without a key and leaving out everything after a dedent past the
  top-level node. A block scalar ended by an unindented line (a mark written with
  a line break by a script) was read as a shorter document: the fields after it
  read empty, and a save dropped them (vscode_extension markedold1). PyYAML and
  the Dart runtime's `package:yaml` refuse such a file too; the conformance
  tier `yaml_reader_cases.json` pins the refusal across the runtimes (tom_specs
  yamlstrict1).
- The dependency update (`planDependencyUpdate`, `applyDependencyUpdate`):
  a filed todo's tracking flow takes its entry's state mapped onto the flow's
  statuses (`K_DEP_TRACKING_STATUS_OF_STATE`: `agreed` is `accepted`, `available`
  is `delivered`, `to-file` writes nothing); a group is never an entry's todo:
  the group of a provider's `change` entries takes the status derived from
  every entry its members serve (`depGroupTrackingStatus`). A member the
  provider added, or a todo listed under the wrong entry, is placed under its
  own entry — by its `source`, the todo whose work filed it (`filed_by.todo`),
  or the one entry its `blocked_by` / `dependencies` name — and gets that
  entry's `source`; only a member nothing attributes is a `memberAdded`
  proposal, which now names its `group`. `SpecDepTodo` reads `filed_by.todo`
  (`filedByTodo`) and `dependencies`.
- The bundled schemas gain `todo` 1.4 and `dependency-change` 1.4 (the todo
  id pattern written without a regex lookahead), and the model names
  dependency-change 1.4 for a release's dependency changes (tom_specs
  14_rcy2a). The bundle is written by
  `tom_som_conformance/tool/bundle_embedded_schemas.dart`.
- The interface extract (`sectionExtract`) drops only the trailing items a
  list does not keep, so an item of a scalar list keeps the position its path
  names; `alignExtract` places an older extract's item back by its section id,
  and the dependency check aligns a body with it before comparing, as the
  Dart runtime does (tom_specs checksplit14).
- A set rendition's pair note for an element the other document lacks reads
  `Held only here, not in <ROOT>` (SOM §11.11; tom_specs specauthz3).
- The candidates sync, as the Dart runtime has it (1.41.0): a feature in the
  scope of a release in work is no candidate; a deferred item linked to its
  feature (`DFSCP.feature`) gives one candidate, the feature's
  (tom_specs specauthz2).
- The document set's `crossReferenceDangling`, as the Dart runtime has it: a
  reference field whose registry the document's own roots do not reach (so its
  instance tier passes the value over) is resolved against the declarations
  of every document of the set, ids and headlines alike, and a value no
  document declares is reported where it stands; a place a pair gives the
  document alone (`detailOnly`) is left to it (tom_specs uamdep100_34).

- A place's positions (`spec_place.ts`) are walked once per model and scope
  and kept: `validateLinks` resolves a place per link, and every validation
  made the walk again for each, under a reflection of its own. Positions are
  indexed by section id as well. No output changes.

## 1.27.0

- `DerivedFrom.lookup` takes `newest`, a row field (`RVENT.version`):
  `SpecDerivation.newest` reads it and `toJson` writes it after `map`. The
  lookup then takes the row whose `newest` value is the highest version (a
  tie: the later row), not the last one, and several rows matching a `key`
  and `by` are no `derivedLookupMiss`; no row still is.
- New `specCompareVersions(a, b)`: versions split at `.`, `-` and `+`, two
  numeric parts compared as numbers, any other pair as text; a prefix is the
  lower and an empty value the lowest.
- `deriveFields` in a release in work (`changes`) writes a place derived by
  a lookup with `newest` plain, not as a release change mark: it follows the
  revision history, whose entry is the change of record. The links validator
  collects these places as `historyPlaces`.

## 1.24.1

- A rendition's DocSpecs header declares the schema id the shipped schema
  folder has: the id of a `@Document` title turns every run of characters
  other than letters and digits into one dash and drops dashes at the ends,
  the generator's rule. A title holding `&` (`Architecture & Technology
  Specification`) gave `architecture--technology-specification` before,
  which no schema folder holds. Pinned by the corpus's
  `schema_id_cases.json`.
- The query engine searches a container node's own text: a wrapper
  section's narrative (SOM §11.6), held at the section's own path with no
  `content` child, is now among the node's searchable strings and found by a
  `text` query at the section's path (SOM §9, *The query tier*); before, a
  filled wrapper section matched no text query.
- URL fields (`Field(url: true)`, the meta's `url`): stored bare and never
  normalized as value Markdown; a rendition writes a value that is one URL
  as an autolink and reads it back bare (SOM §11.3, §11.4). New
  `specValueIsUrl`, `specUrlAutolink`, `specNormalizeUrlValue`,
  `specCanonicalValue`; the editor stores a URL field bare. The normalizer
  no longer autolinks a schematic URL (`…` or a `{placeholder}` in it).
- The rendition's lint scope turns off only MD024 (SOM §11.1),
  `<!-- markdownlint-disable MD024 -->`: the values are canonical Markdown
  (SOM §11.3), so every other rule of the shared configuration holds.
- `specValueIsMarkdown` also names a section's own body and a form's
  preamble (every value but a typed scalar, an enum value, a scalar list
  item and an embedded member), and `specCanonicalValues(model, doc)` is a
  copy of a document with every Markdown value canonical: what reading its
  rendition stages (SOM §11.3, §11.7).
- Value Markdown normalized on read, on write and in the change detection,
  and `[ID]` rendered as a resolved link (SOM §11.3), as in the Dart
  reference: `specValueIsMarkdown`, `specLinkValueReferences`,
  `SpecReviewAnnotations` `model`, `changeMarkText` `canonical`.
- `specNormalizeValueMarkdown(text)`, the canonical form of a value's
  Markdown (SOM §11.3), byte-identical with the Dart reference on
  `value_markdown_cases.json`.
- `renderAnswers` lists the inline comment threads with
  `includeCommentThreads`: each thread one entry under `### Comment threads`,
  its passage (or change, and its state) and each comment with its author and
  time, without the change marks (SOM §11.9.7); `SpecThreadComment`,
  `SpecAnswerKind.THREAD` and `SpecAnswerCounts.threads` are new.
- `changeMarkText` keeps a release change mark the write leaves alone on a
  line it changes: the mark is held while the line is marked again and put
  back as written, its items with it, and the write's own change gets a mark
  of its own beside it (SOM §11.9.3, *What a write leaves alone*).
- `markChangeText` marks a stretch of a line when the line's text around it
  is given (`before`, `after`): its marks are checked in the line, other
  authors' marks there taken or undone with them, and it is never marked with
  whole-line marks (SOM §11.9.3).
- The generated Markdown passes the workspace's Markdown lint: every table
  row in the compact style (`specMarkdownTableRow`, an empty cell `| |`), a
  blank line between a `records` or `derived` div's fences and its table, a
  rendition and an extract view ending in one newline, the rendition's lint
  scope after its header (SOM §11.1; the parser skips it), a link to a heading
  of the same document naming the anchor the rendition has (a qualified
  `A/B/ID` too) or written as the id alone, the extract view's delimiter row
  `| --- | --- |` and `<` outside a code span escaped.
- The model 1.24.1, regenerated with it: the release document's dependency
  changes are checked against dependency-change 1.3 (todo 1.3 bundled).
  `SpecDependencyChange` reads `spec.neededBy.release`, the later release
  that needs an entry: the dependency check leaves such an entry out of this
  release's gate, the dependency update gives its todos no due date from this
  release's phases, the release checks report another product or a
  malformed version, and the release folder creation makes an entry for the
  new release its own, the key dropped.
- `markChangeText` marks words inserted before leading punctuation alone
  (the punctuation split off when whole words do not round-trip).
- `changeMarkText` keeps the lines a write in a release in work does not
  change as written, their release change marks with their own items, and
  marks only the changed lines again.

## 1.24.0

- The model 1.24.0, regenerated with it: the protocol features
  `saml2ServiceProvider`, `sharedSignals` and `openId4VpVerifier`.
- The document set (`tom_specs_model_rules.md` §9.7): a value or an element
  only the Blueprint holds (`sharedValueOnlyInBlueprint`,
  `sharedElementOnlyInBlueprint`) has resolution `agent`, and its message no
  longer claims the Phase 3 document emptied or removed it; `backfill` never
  clears or removes it. A differing value is reported as
  `sharedValueDiffersInWhitespace` when it differs in line wrapping only, and
  as `sharedValueDiffersInNotation` when it holds the same words in the same
  order (the legacy provenance note, a link's target, a section path's
  ancestors, marks, punctuation and whitespace set aside); both resolve as
  `sharedValueDiffers`. The conformance tiers `document_set_cases.json` and
  `backfill_cases.json` hold the cases.
- The document set (`tom_specs_model_rules.md` §9.7): a text value the
  Phase 3 document holds whose Blueprint text says more than the Phase 3
  document's — longer, and not contained in it, a leading label up to ` — `
  aside, the link rows' rule — is reported as `sharedValueBlueprintSaysMore`
  with resolution `agent`, and `backfill` never overwrites it. Numbers,
  booleans and enums are not text; a value the Blueprint holds (heldHere) is
  the agent's already.
- In a release in work, accepting a reviewer's proposal writes it as a
  release change mark (SOM §11.9.3): `SpecReviewAnnotations` with a
  `changeWriter` does so in `decideMarks`, `acceptAllMarks` and
  `removeAllAnnotations`, and `removeAllAnnotations` keeps the release change
  marks and refuses a conflict block. As tom_som_dart_runtime 1.33.0; the
  conformance tier `release_mark_cases.json` holds the cases.

## 1.23.3

- The model 1.23.3, regenerated with it (no change of the model's classes).
- Bundled later at the same version (the runtime carries the model version,
  and the model did not change): the candidates sync, a port of the Dart
  runtime's (`tom_specs_release_cycles.md` §RCY-CAN-PRO; `tomspecs
  :spec-candidates-sync`): `planCandidatesSync`, `SpecCandidatesSyncPlan`
  (format `candidates-sync-plan/1.0`), `candidatesSyncIdStem`,
  `candidatesFileOf`; `SpecDepTodo` carries `title`, `description`,
  `groupKind`, `product` and `blockedBy`. The conformance tier
  `candidates_sync_cases.json` replays the Dart cases with a byte-identical
  log.

## 1.23.2

- The model 1.23.2: the release document's dependency changes are checked
  against `dependency-change` 1.2 (bundled beside 1.0 and 1.1), whose entries
  carry the planning state the dependency update writes;
  `SpecDependencyChange.state`, `plannedAvailability`, `providerRelease` and
  `providerReleaseStatus` read it and carry it in `toJson`.
- The dependency update, a port of the Dart runtime's
  (`tom_specs_release_cycles.md` §RCY-DEP-UPD): `planDependencyUpdate`,
  `applyDependencyUpdate`, `SpecDepUpdatePlan`, `SpecDepUpdateResult`,
  `SpecDepUpdateRefusal`, `SpecDepProposalKind`; `SpecDepTodo.due`. The
  conformance tier `dep_update_cases.json` replays the Dart cases with a
  byte-identical log.
- `dependencyChangeAvailable` reads the planned availability from
  `spec.plannedAvailability`, else the entry's `due`.
- The round end lists the dependency update's planning writes apart, a port
  of the Dart runtime's: `specPlanningWrites`, `K_DEP_PLANNING_PLACES`,
  `SpecPlanningWrite`, `SpecRoundEnd.planningWrites`,
  `K_CHANGE_REPORT_PLANNING_DOC_SPEC` (`change-report/1.2`), the embedded
  section read against `change-report/1.1`, `SpecChangeReport.planningWrites`
  and the release report's counts; `round_end_cases.json` and
  `release_report_cases.json` replayed byte for byte.

## 1.23.1

- The model 1.23.1: an external interface names its provider (`EIE-IDEN`
  `provider`, `providerOffersAsIs`).
- The dependency double check, a port of the Dart reference held to it byte
  for byte by `dep_check_cases.json`: `checkDependencies` with
  `SpecDepTodo`, `SpecDepTodoProcess`, `SpecDepCheckFinding`,
  `SpecDepCheckResult`, `SpecDepCheckCode` and `phaseAfterGate`.

## 1.23.0

- The model 1.23.0 (the model's version follows the Dart runtime, released
  past 1.19.0 without a model change): the release part's owed replays,
  read as `SpecReleasePart.owedReplays` (`SpecOwedReplay`).
- The replay, a port of the Dart reference held to it byte for byte by
  `replay_cases.json`: `replay`, `oweReplay`, `owedReplayStates`,
  `SpecReplayResult`, `SpecReplayedItem`, `SpecOweReplayResult`,
  `SpecOwedReplayState`, `SpecReplayRefusal` (`SpecReplayRefusalCode`). The
  take-in writes its `takenIn` entry through the same release-list helper.
- Bundled later at the same version (the runtime carries the model
  version): the cross-product check over shared sections, held to the Dart
  reference byte for byte by `sync_check_cases.json` — `syncCheck`,
  `SpecSyncVerdict`, `SpecSyncResult`, `SpecSyncSectionResult`,
  `SpecSyncDiffEntry`, `SpecSyncSide`, `SpecSyncAgreed`,
  `sharedSectionsOf`, `SpecSharedSection`, `resolveSharedSection`,
  `SpecResolvedSection`, `sharedSectionValues`, `sectionExtract`,
  `SpecSectionExtract`.
- Bundled later at the same version: the history reset at a major and the
  clarification merge, held to the Dart reference byte for byte by
  `major_baseline_cases.json` — `majorBaseline`, `SpecMajorBaseline`,
  `SpecBaselineDocument`, `SpecDroppedRevision`, `SpecBaselineStatus`,
  `SpecMajorBaselineRefusal`, `revisionListPath`, `baselineEntryId`,
  `releaseMajorOf`, `specItemIdOf`, `clarificationWorklist`,
  `testMappingsOfBacklinks`, `checkClarifications` and their types.
- Bundled later at the same version: release views and traces, held to the
  Dart reference byte for byte by `release_views_cases.json` —
  `releaseViewFeatures`, `releaseView`, `releaseNotes`, `specTrace` and their
  types; `codeSpecsIrDocument` exported.
- Bundled later at the same version: the consolidation of a major, held to
  the Dart reference byte for byte by `consolidate_cases.json` —
  `consolidate`, `SpecConsolidation`, `SpecConsolidatedEntry`,
  `SpecConsolidatedItem`, `SpecNotDelivered`, `SpecConsolidationFinding`
  (`SpecConsolidationFindingCode`), `releaseMinorLine`,
  `K_TAKEN_ITEM_STATUSES`; and `releaseRegistryIds`, now shared by the
  release checks and the change set.
- Bundled later at the same version: the defect tools' document side, held
  to the Dart reference byte for byte by `defect_criteria_cases.json` —
  `specCriteria`, `SpecCriterion`, `K_CRITERION_LISTS`.

## 1.19.0

- Bundled later at the same version (the runtime carries the model
  version, and the model did not change): ports of the Dart reference,
  each held to it byte for byte by its conformance table: a section's history through a release
  (`section_history_cases.json`: `SpecChangeReport`, `sectionHistory`,
  `specSectionChain`, `specListItemSectionId`, `releaseChangeMarksOf`,
  `conflictBlocksOf`); the semantic diff (`diff_cases.json`: `specDiff`,
  `specDiffMarkdown`); the impact set (`impact_set_cases.json`: `impactSet`,
  `SpecImpactVerdicts`, `readImpactTestsMap`, `impactEvaluationMarkdown`) and
  the impact walk of a release folder's `documents/`
  (`specImpactDocumentFiles`); the change report of a release
  (`release_report_cases.json`: `releaseReport`, `baseToReleaseReport`,
  `SpecEscapedChange`, `SpecReleaseArtefactPart`,
  `K_RELEASE_REPORT_INDEX_DOC_SPEC`); the change set of a release written
  (`change_set_cases.json`: `applyChangeSetOps`, `SpecChangeSetOp`,
  `SpecChangeSetOpResult`, `SpecChangeSetResult`,
  `SpecChangeSetRefusalCode`, `SpecChangeSetError`,
  `K_CHANGE_CATEGORY_LETTERS`, `K_CHANGE_SOURCES`, `K_CHANGE_LINK_FIELDS`,
  `K_REMOVABLE_ITEM_STATUSES`); the three-way merge of two versions of a
  specification against their common base (`three_way_merge_cases.json`:
  `mergeThreeWay`, `splitIntoFragments`, `SpecThreeWayResult`,
  `SpecThreeWayReport`, `SpecThreeWayConflict`, `SpecThreeWayChange`), whose
  `Value changed` blocks on a heading's `codeSpec` or `units` apply to the
  heading, with the options `view` (texts compared through a normalizer,
  written as each side holds them), `conflictKeepsOurs` (a value both
  changed differently keeps ours beside its block) and `mergeChangeIds`
  (false: our heading change ids kept); and a take-in
  (`take_in_cases.json`: `takeIn`, `takeInFlowsForward`, `SpecTakeInSide`,
  `SpecTakeInResult`, `SpecTakeInMark`, `SpecTakeInOverlap`,
  `SpecTakeInRefusal`, `SpecTakeInRefusalCode`).
- The end of a review round (`tom_specs_release_cycles.md` §RCY-MRK-RND;
  the change report format, `tom_specs_change_report.md`),
  `src/release/spec_version_compare.ts` and `src/release/spec_round_end.ts`,
  a port of the Dart reference held to it by `round_end_cases.json` (the log
  `golden/round_end/typescript.log` equals its `dart.log` byte for byte; the
  conformance runner runs the tier, which also checks every report against
  `change-report/1.0`; `UPDATE_ROUND_END=1` rewrites the log):
  `compareSpecVersions` (options object: `model`, `view`, `schemas`)
  answering a `SpecVersionComparison` of `SpecVersionChange`s
  (`SpecVersionChangeKind`, `SpecVersionValueKind`, embedded values as
  `SpecEmbeddedChange`s by item key), `diffEmbeddedValues`,
  `embeddedValuesEqual`, `specListOfItem`, the views `SpecCompareView`,
  `specCompareViewText`, `specRoundOriginalText`; `roundEnd` (options
  object: `prm`, `from`, `to`, `round`, `step`, `fromCommit`, `toCommit`,
  `reportOnly`, `schemas`) answering a `SpecRoundEnd` (`SpecRoundChange`,
  `SpecRoundSection`, `SpecRemovedMarks`, the change report, the cleaned
  documents) or throwing a `SpecRoundEndRefusal`
  (`SpecRoundEndRefusalCode`: `prmInvalid`, `notInWork`, `fromDocuments`,
  `toDocuments`); `specRoundEndRelease`, `K_CHANGE_REPORT_DOC_SPEC`,
  `K_CHANGE_REPORT_SCHEMA_ID`, `K_CHANGE_REPORT_MEDIA_TYPE`. The bundled
  JSON Schemas include `change-report` 1.0.
- Release folders (`tom_specs_release_cycles.md` §RCY-FLD-CRE,
  §RCY-FLD-INI), `src/release/spec_release_folder.ts`, a port of the Dart
  reference held to it by `release_folder_cases.json` (the log
  `golden/release_folder/typescript.log` equals its `dart.log` byte for byte;
  the conformance runner runs the tier, `UPDATE_RELEASE_FOLDER=1` rewrites the
  log): `createReleaseFolder` (options object: `product`, `version`, `kind`,
  `line`, `base`, `releases`, `prmName`, `schemas`) answering a
  `SpecReleaseFolder` (`prmName`, `prm`, `documents`, `stripped`, `release`,
  the carried and left dependency changes, synchronization points and
  providers; `toJson`) from a `SpecReleaseFolderBase`, or throwing a
  `SpecReleaseFolderRefusal` (`SpecReleaseFolderRefusalCode`: `kindInvalid`,
  `productMissing`, `versionInvalid`, `initialWithBase`, `baseMissing`,
  `basePrmInvalid`, `productMismatch`, `baseNotReleased`,
  `baseVersionInvalid`, `versionNotAbove`, `versionBump`, `versionUsed`,
  `lineInWork`, `baseDocuments`, `baseDependencyChanges`);
  `compareReleaseVersions`, `releaseVersionBump`,
  `K_FINISHED_DEPENDENCY_CHANGE_STATUSES`, `K_OPEN_SYNC_POINT_STATES`,
  `K_NEW_RELEASE_STATUS`.
- Release change marks (SOM §11.9.3 *Release change marks*, SOM §11.9.5,
  SOM §11.2 `changes`), a port of the Dart reference held to it by
  `release_mark_cases.json` and `change_write_cases.json` (the logs
  `golden/release_marks/typescript.log` and
  `golden/change_write/typescript.log` equal their `dart.log` byte for byte;
  the conformance runner runs the tier, `UPDATE_CHANGE_MARKS=1` rewrites the
  logs). The notation: a change-item token `{#CHI-ITEM-3}` after a change
  mark (and its attribution token) makes it a release change mark, listed as
  the kind `change` with its `changeItems` (`SpecMarkEntry`,
  `SpecReviewAnnotation`, `ReviewMark`), never decided in a review (accept
  all / reject all leave it and report it in `SpecMarkReport.skipped` as a
  `SpecMarkSkip`; an explicit decision is refused); `validate` reports
  `changeTokenWithoutMark`, `changeTokenMalformed`, `changeItemInvalid`; the
  strip and the merge back carry its tokens with the mark;
  `applyInlineMarksText` takes `skipReleaseChanges`; text helpers
  `hasReleaseChangeMarks`, `acceptReleaseChangesText`,
  `rejectReleaseChangesText`, `releaseCleanText`, `changeTokenProblem`,
  `formatChangeToken`, `removeAnnotationBlocksText`,
  `replaceAnnotationBlocksText`.
- The write path of a release in work, `src/release/spec_change_marks.ts`:
  `changeMarkText` (`SpecChangeMarkedText`), `SpecChangeContext`,
  `SpecChangeWriter` (`setValue`, `setContent`, `setFormField`,
  `setHeadline`, `markAgainst`, `setEmbedded`, `addListItem`,
  `removeListItem`, `moveListItem`, `setItemSectionId`, `clearSection`,
  `recordChange`, `releaseView`, `adopt`, `forRelease`, `sectionOf`),
  `specChangeMode` (`SpecChangeMode`), `specReleaseOfPrm`,
  `specChangeSectionOf` and `SpecChangeRefusal` (`releasedFolder`,
  `noActiveChangeItems`, `changeItemInvalid`, `reviewMarkInTheWay`). The
  writers on it: `SpecEditor` (`{ changes }`, and the new
  `SpecEditor.moveListItem`), `SpecReviewAnnotations` (`{ changeWriter }`:
  `setMarked` / `markAgainst`; without one, a proposal on a value holding
  release change marks keeps them), `deriveFields`, `backfill`, `prefill`,
  `renameId` and `SpecStripMerge.merge` (`{ changes }`);
  `SpecBackfillResult.renamed`.
- `spec_json_schema.ts`: `contentMediaType` is an annotation keyword;
  `SpecSchemaView.contentMediaType` / `isProse` and
  `K_SPEC_PROSE_MEDIA_TYPE` (`text/markdown`) mark the prose fields of an
  embedded value, which take release change marks inside the string.
- `SpecValidationCode`: `CHANGE_TOKEN_WITHOUT_MARK`,
  `CHANGE_TOKEN_MALFORMED`, `CHANGE_ITEM_INVALID`.

- Releases (`tom_specs_model_rules.md` §2.7), `src/release/`, a port of the
  Dart reference held to it by `release_check_cases.json` (the log
  `golden/release/typescript.log` equals `dart.log` byte for byte; the
  conformance runner runs the tier, `UPDATE_RELEASE=1` rewrites the log):
  `SpecRelease.read(set)` and its views of the release document `PRM`,
  `releaseChecks(set, { atGate })`, `releaseLineFindings`, the finding codes
  (`SpecReleaseFindingCode`), the category table
  (`K_RELEASE_CATEGORY_TABLE`, `releaseCategoryCondition`) and the change-item
  patterns (`K_CHANGE_ITEM_PATTERN`, `SpecChangeItemRef`, `changesProblem`).
- Heading change ids (SOM §11.2 `changes`): `SpecDocument.changes` /
  `setChanges` / `changesPaths`, the `changes` map of `toJson` (`loadJson`
  takes a list or the comma-joined text), carried by list moves, purges,
  assembly, the review merge and the strip merge; the Markdown heading key
  `changes="…"` after `codeSpec` and `units`
  (`SpecDocumentMarkdown.changesOf`, `SpecMarkdownResult.changes`); the YAML
  list `changes:` right after `units` (a scalar read as the comma-joined
  text, a mapping refused, a member literally named `changes` guarded);
  `validateDocument` reports `changesMalformed` last.

- Embedded sections (SOM §11.3 rule 7, §12.3 rule 8), `spec_embedded.ts`, a
  port of the Dart reference held to it by `embedded_cases.json` (the log
  `golden/embedded/typescript.log` equals `dart.log` byte for byte):
  `embedded`, `setEmbedded` (canonical YAML, refusing a value its schema does
  not accept and a stored block that does not parse) and `embeddedEntry`, as
  functions and as `SpecDocument` methods; the `*.tomspecs.yaml` codec reads
  and writes an embedded member as YAML structure (`yamlEncode` /
  `yamlDecode` take `{ schemas }`), the Markdown codec as its one fenced
  `yaml` block; `SpecEditor.setValue` writes an embedded member through
  `setEmbedded` (`SpecEditor` takes `{ schemas }`). A value is JSON with every
  mapping a `Map`, so its key order survives.
- `spec_json_schema.ts`: `SpecSchemaResolver` (override folders, the bundled
  copies, paths relative to the DocSpecs schema file; never the network) and
  `SpecJsonSchemaChecker`, a dependency-free checker of the keywords the
  bundled schemas use; any other keyword is a finding.
- `spec_bundled_schemas.ts`: the published `dependency-change` 1.0 and `todo`
  1.0 / 1.1 schemas, generated by
  `tom_som_conformance/tool/bundle_embedded_schemas.dart`.
- `yaml.ts`: a full YAML 1.2 reader (flow collections, anchors and aliases,
  quoted, literal and folded scalars, each node with its line), still without
  a dependency.
- `validateDocument(model, doc, { schemas })`: phase 11, the embedded members
  — `embeddedMissing`, `embeddedParse`, `embeddedSchema`,
  `embeddedDuplicateKey`, `embeddedSchemaNotFound`,
  `embeddedSchemaUnsupported` and the warning `embeddedComments`;
  `SpecValidationError` gains `line` and `isWarning`.
- `DocSpecsSchema` reads a section type's `content:` block, and
  `new DocSpecsValidator(schema, { schemas })` checks embedded YAML sections
  under the same rules (`DocSpecsViolation.isWarning` covers
  `embeddedComments`); `validateSpecDocument` takes `{ schemas }`.
- Every writer of an embedded member goes through the canonical writing:
  `SpecDocument.embeddedBinding` (`new SpecEmbeddedBinding(model)` or
  `SpecEmbeddedBinding.ofTree(tree)`; `SpecDocument.fromYaml` binds a tree
  holding an embedded member) makes `setContent` — typed facade setters, the
  review operations — write an embedded member canonically or refuse it
  (`SpecEmbeddedException`); a review decision on a bound document is refused
  for the embedded value alone and listed in `SpecMarkReport.refused`
  (`SpecMarkRefusal`); `renameId`, the review merge and the strip keep an
  embedded member canonical while it reads (`embeddedCanonicalText`).

## 1.18.0

- The meta's content-type record carries the embedded content type's four
  fields (`mediaType`, `schema`, `shape`, `itemKey`, SOM §11.3); the bridge
  reads them and the meta diff compares them.
- Released with the TomSpecs set at model 1.18.0: the release document `PRM`
  (`D14ProductReleaseManagement`), its embedded dependency changes, the
  examples-and-criteria facet, the shared sections register, the change-marks
  notation and the deprecated release fields of the Blueprint; the document-set
  conformance count is 133 pairs.
- A form field's `deprecated` reason (`Field.deprecated`): `FormFieldSpec`
  and the form-field meta carry it (bridge, diff), `SpecEditor.setFormValue`
  refuses a non-empty value for a deprecated field (clearing stays allowed),
  and `deprecatedFieldFindings(model, doc)` lists the filled ones as warnings.

## 1.13.9

- No change of its own: released with the TomSpecs set at 1.13.9
  (`somWriteStamp` in the Python, Go, Rust, Java, C and C++ runtimes).

## 1.13.8

- `somWriteStamp(generated, documentVersion, keepStamp)`, as the Dart runtime
  (SOM §4.2, qr28).

## 1.13.7

- `backfill` derives its Phase 3 copies on the run's date, as the Dart
  runtime does (sauvoc11).

- `somMetaNodeDiff` compares a form field's `code` and `multiParagraph` flags
  (tspubnondart41): a generated meta tree that drops either no longer compares
  equal. The seven other runtimes already did.

- The document set's report lists each change a marked dry run of
  `deriveFields` would write in a document as `derivedChangePending`,
  resolution `deriveFields` (sauvoc7); the finding names the step, the kind
  and the place, not the marked value. Conformance: `document_set_cases.json`
  and `backfill_cases.json` regenerated.

- `@SummaryOf` is checked against the detail list of the summary's own
  instance (uamsau12): a summary inside a repeated parent is held to that
  parent's details, not to every instance in the document. Conformance: two
  new `link_validation_cases` (a repeated parent, clean; a row naming a
  sibling parent's detail, `summaryNotInDetail`).

- `countOf` targets may be written `../<SECTIONID>…`: they count the entries
  beneath the parent of the section holding the form (sauvoc3); `where:`
  filters do not take `../`. Conformance: `parentScopedCountMatches` /
  `parentScopedCountMismatch`.

- **Set renditions** (sauvoc1a), as in the Dart runtime: `renderSpecDocumentSet` renders
  the documents of a set (member: file, document, root) in two passes — the
  first collects each rendition's anchors (`specRenditionAnchors`), the second writes
  every link into another document only when that document is in the set
  and has the anchor, else its text stays plain. The Markdown writer takes
  the anchors as `linkTargets`, and the strip passes them to the readable
  rendition. The conformance runner replays `set_rendition_cases.json`.

- The Markdown reader and the DocSpecs validator take a form or section table
  whose field column is headed `DocSpecsField` (any case) as well as
  `TomSpecField`; the writer keeps writing `TomSpecField` (05c_rdv2).

- Conformance (rvclose2): `answer_cases.json` and `codespecs_gate_cases.json`
  carry one `expect`, the table layout; the runner reads it directly (no
  `expectTables`). `expected.tomspecs.md` stays as the parse-only fixture of
  the older `Field:` layout.

- The conformance runner validates a `docspecs_cases.json` case flagged
  `tomSpecs` with the validator in TomSpecs mode, and the rule coverage comes
  from that table alone (its notation cases cover every rule; rvclose1).

- **Derived rows store generated ids** (uamsau8), as in the Dart runtime: a row
  `deriveFields` adds without a given id stores the list's generated id
  (`<prefix><two-letter date><n>`, dated by `at`, else today), and each
  required form field of the new row that no source fills is listed in
  `unresolved` (`missingRequiredField`). An inverse is written back into a
  single-reference end only when that end is empty (`inverseMissing` stays
  reported otherwise). `backfill` passes its run date as `at`; `prefill` takes
  an optional `date` (`YYYY-MM-DD`, default today). The Markdown reader takes
  every stored id, a pattern-numbered one included, as the next item: its path
  is its position. The conformance runner passes the prefill cases' `date` and
  checks the derive intents `storedIds`, `missingRequiredField` and
  `inverseMissing`.

- **Backfill keeps to its scope, its author and unbacked ids** (uamsau7), as
  in the Dart runtime. `deriveFields` takes `baseline` (a document) and `scope`
  (paths): outside every scope path no fix, row removal or derived number is
  written. With `proposeUnbackedRows: false` an id a derived reference list
  names and no row gives is kept in the value and listed in `unresolved`
  (`derivedValueUnbacked`); only an id a row of the baseline gave follows the
  rows. `backfill` passes the Blueprint before the run as the baseline and the
  selected pairs' anchors (cut to `path`) as the scope, and its revision entry
  keeps the newest entry's author when the caller names none. A product of
  decimals is written with the sum of its factors' fraction digits (0.7 × 3 =
  2.1). A `@SameAs` copy is only filled: a value it holds or an element only
  it holds stays, and `sameAsMismatch` then says the copy may be ahead of its
  holder. The conformance runner reads the derive cases' `proposeUnbackedRows`,
  `baseline` and `scope` and checks the new intents.

- **Link rows compared across the set** (uamsau4), as in the Dart runtime: `syncReport`
  and `backfill` compare the rows of every list carrying `@ExtractsLinks`
  between the Blueprint and each Phase 3 document by the element a row
  belongs to and the id it names, at either end (`compareLinkRows`, after the
  pairs, before the cross checks). Four new `SpecSyncCode` values follow
  `sharedElementMayBeAdded`: `sharedLinkRowDiffers`, `sharedLinkRowMissing`,
  `sharedLinkRowOnlyInBlueprint` and `sharedLinkRowConverse`; a Blueprint
  text the Phase 3 row's proposed text covers (a leading label up to ` — `
  aside) is the backfill's, one saying more the agent's. `backfill` applies
  them first: converse and second rows removed, differing values written,
  rows held only at the other end added with every value of the Phase 3 row.
  The pairs no longer compare link rows nor the items of a derived or link
  list (a list's items are its path siblings); `prefill` copies link rows
  with the pair (`collect`'s `withLinkRows`). `deriveFields` takes
  `proposeUnbackedRows` (default true; `backfill` passes false, so a derived
  reference list follows the levelled rows).
  A Blueprint row whose converse of the same type is held at the other end
  is that converse (uamsau6): it is set aside before the rows of one end are
  paired in order, and judged against the same-type converse first.

- **Unbacked derived ids and per-item derived-list findings** (uamsau3), as in
  the Dart runtime: a stored reference list derived by `@DerivedFrom.rows`
  that names registry ids no source row gives is reported as the new
  `derivedValueUnbacked` (not `derivedValueMismatch`); the value is left as it
  is and `deriveFields` proposes one step-1 source row per id (the id in the
  first `take` place that refers to the registry, the `where` field set to its
  first value; with `key` and `by`, the key field set to the element's `by`
  value, and no row proposed when either is missing; a row is proposed once
  per check, so a link unbacked at both ends gives one row). A list derived with
  `map` is checked item by item: the new
  `derivedItemMissing` at the list once per row whose item is missing, the new
  `derivedItemUnbacked` at each item no row gives, replacing the single
  whole-list `derivedValueMismatch`; an item holding none of the mapped
  values (not derived yet, e.g. proposed under review) is not reported.
  The conformance runner requires the corpus to provoke the three codes.
  `deriveFields` repeats step 1's additions (not its removals) up to four
  more rounds until nothing changes, so the other end of a proposed symmetric
  row is added in the same run.

- **Extracted links resolve a requirement number** (`validateLinks`), as in the Dart runtime: an
  `@ExtractsLinks` text naming `FR-74` names the entry whose headline starts with that number;
  a word shaped like the registry's numbers that no entry carries is a `danglingReference`.
- **Backfill and `deriveFields` end with positional lists** (SOM §12), as in the Dart runtime: both
  remove and add list items, and in memory an item keeps the path it was
  created at, so their result held gaps (`…-LST-7` after `-4`), fresh paths
  (`…-LST-12` in a list of three) and a `seq` above the item count — content
  its YAML holds, numbered differently, so a write's check
  (`decode(encode(doc)) == doc`) refused it; any backfill write of Tom UAM's
  Blueprint was refused (04_sau16). Both now end with every list numbered
  `<list>-1 … <list>-n`, `seq` = n, values, nested lists and stored ids
  travelling along (`spec_list_order.ts`, not exported; backfill's own
  reorder is folded into it); the paths they report are the new ones, and
  `SpecDeriveResult.renamed` maps old item paths to new. A `@SameAs` copy's
  lists take their holder's order (they were rewritten in id order).
  The conformance runner checks the new `backfill_cases.json` real-model case's intents `positional` (the
  Blueprint's YAML reads back as itself) and `copyInHolderOrder`.

- **The link checks join `validateDocument`** (SOM §9), as in the Dart runtime: `validateDocument` runs
  `validateLinks` as its phases 9 (derivations) and 10 (summaries, extracted
  links, inverse ends, `@SameAs` copies) after phase 8, the two reported
  together as `validateLinks` returns them (sorted by path, then by code),
  before the review-annotation findings. `validateLinks` stays callable on its
  own. `syncReport`'s `documentFindings` and `prefill`'s `findings` call
  `validateDocument` alone, so no link finding is reported twice; a document
  whose values break a link annotation now fails `validateDocument`, and with
  it every check built on it.
- `link_validation_cases.json` holds `documentErrors` (`validateDocument` with
  its link phases) in place of `instanceErrors`; the runner checks that it ends
  with `errors`, then the document's review-annotation findings.

## 1.13.0

- **Section automation**, the port of the Dart runtime (`tom_specs_model_rules.md`
  §9.7): the typed link readers in `spec_model.ts`; `SpecPlace` and
  `SpecPlaceFilter` (`spec_place.ts`, `|` alternatives read by `countOf` too);
  `validateLinks`; `SpecDocumentSet`, `syncReport` and `renameId`;
  `deriveFields`, `backfill` and `prefill`; typed values and headlines under
  review read as their old value until decided (`somTypedReading`, SOM
  §11.9.3); the rendition's qualified anchors, `linked` marker and generated
  parts (SOM §11.2, §11.11, §11.12), and the strip kinds `linked` and
  `derived`. The runner replays `link_reader_cases.json`,
  `link_validation_cases.json`, `document_set_cases.json`, `derive_cases.json`,
  `backfill_cases.json`, `prefill_cases.json`, `link_rendition_cases.json` and
  the `typedCases`.
- **`run_tests.sh` reports a failing test.** It read `$?` after a command
  substitution in the same command, which reset it to `0`, so the suite
  passed whatever its tests returned.
- **Section order and unique id paths in the DocSpecs validator** (SOM §14,
  the DocSpecs specification's Validation Rules 3 and 5): two new rules,
  `sectionOutOfOrder` (the root's children follow `document: sections:`; a
  slot declared `position: any`, new on the schema's document sections, stands
  anywhere, and any other `position` is refused at load) and `duplicateIdPath`
  (a section whose id repeats an earlier sibling's; the same id under two
  parents is valid). The conformance corpus covers both.

## 1.12.2

- **A wrapped paragraph is one table cell** (SOM §11.4 rule 13), the port
  of the Dart rule: `SpecDocumentMarkdown.wrappedParagraphJoined(value)`, the
  joined cell, and the strip's read-back and the merge back counting a value
  differing only by these breaks as unchanged.
- **The merge back** (SOM §11.10), the port of the Dart one:
  `mergeStrippedValue(o, b, e, pieces)`, `SpecStripMerge.merge(original,
  edited, { model, schema, options, currentRevision, base, loadBase })`,
  `SpecStripMerge.gitShowFile` and the result types; `annotationIssuesText`.
  Both runtimes pass `strip_merge_cases.json`.
- **Stripped renditions** (SOM §11.10), the port of the Dart ones:
  `stripNotationText(value, options)`,
  `SpecDocumentStrip.strip(document, options, { model, schema, rootType,
  source })`, `SpecStripOptions.fromNames`, `SpecReadableHeader` and the
  result types; `SpecReviewAnnotations.stripped()` is the strip with
  `drop: [comments]` and strips headlines too. Both runtimes give the same
  `.readable.md` for `tom_uam.sbp`, byte for byte.
- `new SpecDocumentMarkdown(model, doc, { headingDivs, readableHeader })`
  writes styled-div headings below level 6 and the readable header; the parser
  reads `heading<N>` divs (N ≥ 7), skips the readable header
  (`SpecMarkdownResult.readableHeader`) and stops at the appendix marker; the
  DocSpecs validator skips both. `SpecDocument.rootToExport`,
  `countAnnotationsText`.
- The Markdown export searches sorted keys instead of scanning every key per
  list item when it decides a table form.
- **Rejected blocks are kept for review** (SOM §11.7, DocSpecs RN-11), as
  in the Dart runtime: `applyMarkdownResult(result, true)` (and
  `SpecDocument.fromMarkdown`) keeps every rejected block as a `rejected` div
  in the text of the section it stood in, else its parent, at its place; the
  parse result's new `keptContent` holds these values. The validator reports
  each div as `rejectedBlock`; a kept document re-imports clean.
- **The Markdown emitter writes the table layout** (SOM §11.4, §11.5), the
  port of the Dart one: a form's cell values as `| TomSpecField | Value |`
  tables between `Field:` paragraphs, a list of single references as a `refs`
  div of links, a list of single-form items as a `records` table, a section of
  single-form children as a `| Section | TomSpecField | Value |` table, a
  `refersTo` value as a link, and `<a id="<ID>"></a>` in every heading. The
  `Field:`-line layout is no longer emitted; the parser still reads it.
  `new SpecDocumentMarkdown(model, doc, { fileStem, documentFiles })` names the
  files cross-document links point at. The export golden is
  `expected.tables.md`.
- The DocSpecs validator reads a `records` table's columns against the item
  type's own form only, as the Dart one does; it no longer falls back to a
  child's one-field form (the redirection only a `refs` reference takes).
- `npm test` runs every test file of `tests/` (`run_all_tests.ts`), not only
  the conformance runner.
- The Markdown parser reads the table layout (SOM §11.4, §11.5), as the Dart
  one does: form tables headed `| TomSpecField | Value |`, section tables,
  `refs` and `records` list bodies, anchors equal to the section id, the
  rejection reasons `unknownField` and `malformedBlock` (a field given twice in
  either layout included). A value line shaped like a layout header carries one
  escape space on emit and loses it on parse.
- `scanNotation(text, { tomSpecs })` (`spec_notation.ts`): the reading
  notation's scanner, the port of the Dart one: divs, spans and citation shapes
  with kind, attributes, offsets, lines and nesting, and the RN-10 findings
  (`NotationFindingCode`). `new DocSpecsValidator(schema, { tomSpecs })` reports
  them as `DocSpecsViolationRule` entries per section body and, for a TomSpecs
  rendition, per form-field value; `unknownKind` is a warning
  (`DocSpecsViolation.isWarning`). `validateSpecDocument` validates as a
  TomSpecs rendition. Pinned by `notation_cases.json`.
- `FormFieldSpec.multiParagraph` and `SomFormFieldMeta.multiParagraph`, read from
  the meta's `multiParagraph` key (`Field.multiParagraph`): a field whose values
  hold paragraphs or blocks.
- SOM documents are named `*.tomspecs.yaml` / `*.tomspecs.md`: the YAML encoder's
  header line names `*.tomspecs.yaml`, and the impact walk discovers
  `*.tomspecs.yaml` documents in a spec root's `phase*` folders.
- `spec_impact_walk.ts`: the impact walk of the `tom_specs` change mode — `specImpactWalk`, `specImpactLevel`, `specImpactDocumentFiles`, `specImpactWalkMarkdown` (`impact_walk_cases.json`). The routing verdict is shared with the extractor as `codeSpecsClassRouting` / `codeSpecsFieldRouting`.
- `somFormatDouble(-0)` writes `-0.0` (it wrote `0.0`): the sign of a negative
  zero is kept, as in every runtime (`typed_value_cases.json`).
- `markdown` is a standard emitter (`K_SPEC_STANDARD_EMITTERS`: `openapi`, `jsonschema`,
  `icu`, `asyncapi`, `markdown`): a generation unit may name it, and the
  validator no longer reports it as unknown. It is the IR's Markdown rendering
  (`tomspecs :ir-emit --standard markdown`, DocSpecs `irspecs-md/1.0`).
- `somParseDouble` / `somParseNum` refuse a literal that overflows to infinity
  (`1e400`), as they refuse `NaN` and `Infinity`: a spec value is finite. The
  reading is canonical for all nine runtimes (`typed_value_cases.json`).

## 1.12.0

- `mergeReviews`: the question proposing a guest reviewer offers three answers —
  (a) yes, from now on (recommended), (b) yes, the next round only, (c) no
  (SOM §11.9.9), as in the eight other runtimes and the review-merge corpus.
- Moves in lockstep with `tom_specs_model` 1.12.0 (an entity's datasource,
  schema and tenancy in `DAENT-IDEN`; `TDIP` routed to dataAccess as well).

## 1.11.0

- The generation units carry the standard emitters they ship (`emitters`,
  with `K_SPEC_STANDARD_EMITTERS`: `openapi`, `jsonschema`, `icu`,
  `asyncapi`), as in `tom_som_dart_runtime` 1.11.0; validation phase 8
  reports an emitter that is none of them as `unitEmitterUnknown`.

## 1.10.0

- The generation-unit register reader and the CodeSpecs extract's default
  units, as in `tom_som_dart_runtime` 1.10.0: an entry with no stored `units`
  carries every unit whose mappings hold its area.
- Moves with `tom_specs_model` 1.10.0 (no model change). Additive.

## 1.9.0

- Moves with `tom_specs_model` 1.9.0 (the generation-unit register and
  `RevisionEntry.changeId`).
- The `units` member of every section (SOM §11.2), beside `codeSpec`: the
  generation units that take the section where that differs from its area's
  default. `units(path)`, `setUnits(path, value)` (empty clears),
  `unitsPaths`; the facade's `$units`. The heading comment carries it after
  `codeSpec` (`units="a,b"`), the YAML node a `units:` key after `codeSpec:`,
  the snapshot a `units` key after `codeSpecs`; Markdown apply, list moves,
  prefix purge, assembly and review merge carry it as they carry `codeSpec`.
- Validation phase 8 (generation units): `unknownUnit`, `unitsUnrouted`,
  `duplicateUnitId`, `unitBuildsNothing`, `unitAreaMalformed`. The register is
  recognised by `@NoArtifact(generation)` with the form field `unitId` (a
  mapping by `area`), never by class name.
- CodeSpecs extract entries carry `units`, the nearest stored units at the
  entry's section or above: `units: [..]` after `routingNote` in the YAML, a
  `- units:` line after the routed-by line in the Markdown, each only when
  set; the reader reads it back. `formatVersion` stays 3.
- `run_tests.sh` clears `dist/tests` before compiling, so the compiled test of
  a deleted source no longer runs.

## 1.8.1

- No change of structure: the chain moves with `tom_som_dart_runtime` 1.8.1
  (the Dart-only process-check library `spec_checks.dart`). This runtime is
  unchanged.

## 1.8.0

- The YAML encoder decides plain scalars by an explicit rule (SOM §12.5),
  exported as `isPlainYamlScalar`: no line break or control character, no
  leading indicator, no colon followed by a space or space followed by `#`, no trailing `:`, no YAML 1.1 boolean
  word or sexagesimal number, and core-schema values only in their canonical
  print. It no longer re-parses the value with its own reader, which accepted
  `a: b` and a leading backtick and so wrote YAML a standard parser rejects;
  the output now matches the Dart runtime byte for byte.
- Question and team-answer times (SOM §11.9.2, §11.9.10): a question header
  may carry its time after the id, `**❓ BQ-1 (2026-11-07T14:05+01:00) —
  topic:**`, and the team answer in its label, `**Answer
  (2026-11-07T14:05+01:00):**` (a parenthesis holding only a time is the team
  answer). `insertQuestion` and `insertQuestionAfterComment` take `at` and
  write the header time; `setAnswer` without an author writes the team answer
  with a time (reopening writes `**Answer:**`); `formatQuestionBlock` takes
  `changedAt`. A question lists `changedAt` (header) and `answerChangedAt`;
  `reviewTeamAnswerTimes` is new, and `mergeReviews` gives a copy's team
  answer its time when it writes it as an individual answer. A header
  parenthesis holding no time is malformed.

## 1.7.4

- Change times (SOM §11.9.10): comment headers, attribution tokens and
  individual answers carry the time of their last change next to the author
  (`(Alexis, 2026-11-07T14:05+01:00)`, `{@alice 2026-11-07T14:05+01:00}`,
  `**Answer (alice, 2026-11-07T14:05+01:00):**`). `insertComment`,
  `editComment`, `commentChange`, `editMarkComment`, `setMarked`,
  `markAgainst` and `setAnswer` (with an author) write it, from the `at` option
  or the new `clock` option of `SpecReviewAnnotations`; `setMarked` keeps the
  token of a mark it writes again unchanged, and `setMarked` / `markAgainst`
  take an `author`. `changedAt` on `SpecReviewAnnotation`, `SpecMarkEntry` and
  `SpecIndividualAnswer`; `mergeReviews` carries a copy's times over. New:
  `normalizeReviewTime`, `isReviewTime`, `systemReviewTime`.
- Edge spaces after punctuation (SOM §11.9.3): whitespace written inside a
  change mark beside the text a decision keeps stands for one space before
  that text after `.,;:!?)]}` and after it before a word, `(` or `[`, so
  `Done.{++ Next step.++}` accepted reads `Done. Next step.`. Applies when a
  mark is accepted or rejected (`applyInlineMarksText`, `decideMarks`,
  `stripAnnotationsText`, `setMarked`), not when it is removed.

## 1.7.3

- No change. The chain moves with `tom_specs_model` 1.7.3, whose shipped
  tests are corrected.

## 1.7.2

- Comments on changes (SOM §11.9.3): a comment mark that starts with a quote
  of the change before it (`{~~ 30 ~> 15 ~~}{>> [~~ 30 ~> 15 ~~] why? <<}`)
  is that change's comment. `listMarks()` reports `quotedChange`,
  `commentId` and `changeId`; deciding the change leaves the comment with the
  outcome in its quote; accept all / reject all leave change comments and
  remove all removes them; `setMarked` keeps them. New: `commentChange`,
  `editMarkComment`, `decideAllMarksText`. A malformed quote is an
  `annotationMalformed` finding.

## 1.6.2 – 1.7.1

- Team reviews (SOM §11.9.8): `SpecReviewAnnotations` reads attribution
  tokens after marks (`authors` and `votes`, `SpecMarkVote`, in `list()` and
  `listMarks()`; the token goes with its mark on every decision), individual
  answers (`answers`, `SpecIndividualAnswer`; the question's text ends before
  them), conflict blocks (kind `conflict`, `SpecConflictAlternative`,
  `decisionLetter`; `paragraphs()` marks them) and `open:` answers and
  decisions (`unresolved`). `counts()` adds `unresolvedQuestions`,
  `conflicts` and `openConflicts`. `setAnswer(id, answer, { author })`
  writes a member's individual answer by the grouping rules.
  `removeAllAnnotations()` applies every decided conflict (`conflicts` in its
  report, `SpecConflictOutcome`) and refuses while one is open, unresolved or
  malformed. `validate()` reports the team findings. The JSON forms take
  `{ team: true }` for the members the team cases pin. New exports:
  `formatConflictBlock`, `isReviewMemberId`, `SpecReviewJsonOptions`.
  Conformance: `team_annotation_cases.json`.

- Merging reviewed copies (SOM §11.9.9), `spec_review_merge.ts`:
  `mergeReviews(base, copies, options)` merges a `SpecDocument` (by model
  path, list items by section id; added items, structural conflicts and the
  draft revision entry included) or a plain annotated Markdown string (by
  heading path) and returns `SpecReviewMergeResult` (`merged`, `report`:
  `SpecReviewMergeReport`). A copy that does not fit the base throws
  `SpecReviewMergeError`. Conformance: `review_merge_cases.json`.

- `SpecReviewAnnotations.paragraphs({ path, field })` lists a value's
  paragraphs (`SpecParagraph`: `index`, `startLine`, `endLine`, `text`, and
  the `annotation` kind when the paragraph is an annotation block). The index
  is exactly what `afterParagraph` of the inserts takes, by the one rule of
  SOM §11.9.1 "Paragraphs". Conformance: a new `annotation_cases.json` case.

- Question options (SOM §11.9.2): `list()` gives each question its
  `options` (`SpecQuestionOption`: `letter`, `text`, `bold`), its
  `recommended` letter (the bold option, else the option that says
  "recommended", else the letter of a `*Recommendation:*` line) and its
  `answerLetter` (`(b)` or `**(b)**` at the start of the answer).
  `SpecQuestionDraft.recommended` makes `formatQuestionBlock` write that
  option bold. Conformance: `annotation_cases.json`.

- Extracting the answers of a review round for a step folder (SOM §11.9.7),
  `spec_answers.ts`: `extractAnswers(model, doc, { label, path })` lists
  every question (answered or open), comment and inline mark of a document or
  subtree with its section-id chain and its line in the Markdown rendition, in
  rendition order, as a `SpecAnswerExtract` (`label`, `qualifier`, `entries`,
  `counts`) of `SpecAnswerEntry` items with a `SpecAnswerKind`;
  `renderAnswers(extracts, options)` writes the deterministic `answers.md`,
  with `SpecAnswerRenderOptions` (`includeOpen`, `includeMarks`, `title`) and
  `SpecAnswerCounts`. Read-only. Guide: `doc/review_annotations.md`.
  Conformance: `answer_cases.json`.

- Writing changes as inline marks (SOM §11.9.3): `markChangeText(old, new)`
  diffs by line, then by word, merging changes at most two words apart, so
  accepting all marks gives `new` and rejecting all gives `old`. Words are
  never split and code is never marked. Returns a `SpecMarkedChange`
  (`text`, `exact`). `SpecReviewAnnotations.setMarked` (a second edit updates
  its mark) and `markAgainst` (against an earlier version) apply it to a
  value. Conformance: `change_mark_cases.json`.

- Reviewing inline marks (SOM §11.9.3): `SpecReviewAnnotations.revision`,
  `listMarks`, `decideMarks` (accept / reject / leave in one write, refused on
  a stale revision or an unknown id), `acceptAllMarks` / `rejectAllMarks`
  under a path, `removeAllAnnotations`, and `applyInlineMarksText`, with
  `SpecMarkDecision`, `SpecMarkEntry`, `SpecMarkOutcome`, `SpecMarkIssue` and
  `SpecMarkReport` and the `SpecMarkDecisionValue` type. Each operation returns a `SpecMarkReport` for the
  decision log. Accepting and rejecting follow whitespace rules — words never
  join, no double space or space before punctuation, a whole-line mark leaves
  no blank line — which `applyMark` now follows too. Malformed marks are left
  as written and reported. Conformance: `inline_mark_cases.json`.

- Review annotations (SOM §11.9): `SpecReviewAnnotations` (`spec_review_annotations.ts`)
  lists and edits comment blocks, question blocks and CriticMarkup inline
  marks in content and form-field values — `list`, `counts`,
  `nextCommentId`, `assignCommentIds`, `insertComment`, `insertQuestion`,
  `insertQuestionAfterComment`, `setAnswer`, `editComment`, `resolve`,
  `applyMark`, `stripped`, `validate` — with `SpecReviewAnnotation`,
  `SpecReviewAnnotationKind`, `SpecMarkKind`, `SpecQuestionDraft`,
  `SpecReviewAnnotationCounts`, `SpecReviewAnnotationError`,
  `stripAnnotationsText`, `formatCommentBlock` and `formatQuestionBlock`.
  Positions are 0-based line numbers within a value; every edit is
  byte-stable outside the annotation it touches. `validateDocument` reports
  three new codes, listed after `multipleReferences`, as its last group
  (after the derived-value group, ordered by path):
  `SpecValidationCode.ANNOTATION_MISPLACED` (`annotationMisplaced`),
  `ANNOTATION_MALFORMED` (`annotationMalformed`) and
  `DUPLICATE_ANNOTATION_ID` (`duplicateAnnotationId`). Guide:
  `doc/review_annotations.md`. Conformance: `annotation_cases.json` and the
  `annotationsWellFormed` / `annotationMisplaced` / `annotationMalformed` /
  `duplicateAnnotationId` validation cases.
- Single references (uamtc17): `FormFieldSpec.multiple` (meta
  `formFields[].multiple`, absent → `false`), and `validateDocument` reports
  `SpecValidationCode.MULTIPLE_REFERENCES` (`multipleReferences`, listed after
  `missingRequiredField`) in the reference phase: a reference field that is
  not `multiple` and holds more than one non-empty comma-separated id is one
  error at its form path, checked before the registry-scope test; every id is
  still resolved, so dangling ones also report `danglingReference`.
  Conformance: the `multipleReferencesInSingleField` /
  `everyDanglingIdOfAList` validation cases.
- Required form fields (uamtc16): `validateDocument` reports
  `SpecValidationCode.MISSING_REQUIRED_FIELD` (`missingRequiredField`, listed
  after `derivedValueMismatch`) in the form-section phase: for every form path
  the document holds that resolves to a form, each declared field whose
  `required` flag (meta `formFields[].required`, default false) is set and
  whose value is absent or blank after trimming is one error at that form
  path, in declared order — class-level `content` forms and member forms, in
  list items or not. Conformance: the `requiredFieldsFilled` /
  `missingRequiredFieldInListItemForms` / `missingRequiredFieldInMemberForm`
  validation cases; the corpus model now has 15 classes (`RequiredEntry`).
- Derived values (uamtc10): `FormFieldSpec.productOf` (meta
  `formFields[].productOf`, absent → empty) and `FormFieldSpec.rankOf` (meta
  `formFields[].rankOf`, absent → `null`), and `validateDocument` reports
  `SpecValidationCode.DERIVED_VALUE_MISMATCH` (`derivedValueMismatch`, run
  right after the count check). A `productOf` field must state a number equal,
  to the precision it is written in, to the product of its operands — a field
  of the same form or `FORMSID.field` of a sibling form; an enum operand
  contributes its 1-based position; an empty or unreadable operand makes the
  product undecidable. A `rankOf` field must rank the instances of its form
  with a filled rank and score 1 to n, each once, highest score first.
  `countOf` targets written `./X` count only the entries beneath the section
  holding the form. Fields with `countOf`, `productOf` or `rankOf` are no
  longer reported as `valueTypeMismatch`. Conformance: the `derivedValuesMatch`
  / `productMismatch` / `rankOutOfOrder` / `rankDuplicate` /
  `scopedCountMismatch` validation cases.
- Exact Markdown round trip (SOM §11.3, §11.6, §11.7, §12.4): a heading's body
  region writes a slot marker `<!-- slot: <rel> -->` before a body slot the
  parser would otherwise bind elsewhere (text after anything already written,
  a form preamble that is not the region's default target, a form whose labels
  another form of the region shares), and the parser routes the text after a
  marker to the named slot (`.` for the owner itself); a marker naming no slot
  stays text. In a region with any form slot every label-shaped text line
  carries one escape space, stripped on import. A headline's line breaks travel
  as `<br>` in the heading and come back as `\n`. Blank lines inside a value
  are kept as written by both the Markdown emitter and the YAML encoder (no
  more collapse of 2+ blank lines; `dedupEmptyLines` stays as a helper).
- `SpecDocument.hasValuesUnder` answers from a lazily built prefix index (every
  stored key plus each of its prefixes ending before a `/` or `-`), built on
  the first query and dropped by every mutator; rendering a large document is
  no longer quadratic. Results are identical to the former scan.

## 1.6.1

- Code fields (SOM §11.4 rule 8): a form field whose meta carries `code: true`
  (`FormFieldSpec.code`, `SomFormFieldMeta.code`) is written as an inline code
  span when its value is on one line — delimited by one backtick more than the
  longest run inside it, padded with a space when the value begins or ends with
  a backtick or a space — and the markdown import unwraps the span again. A
  value written without a span is kept as written; a multi-line value keeps the
  plain rendering. Pinned by the regenerated corpus (`expected.md`, the new
  `Demo.details.pattern` and `Card.content.selector` fields, and two new
  `markdown_import_cases.json` cases).

## 1.5.0

- Released in lockstep with `tom_specs_model` 1.5.0. Two changes break a caller: the YAML decode's `review` is null when the file has no `review:` key (check for null where it was read as a map), and the model renames two section ids (see `tom_specs_model` 1.5.0).

- The CodeSpecs gate record carries Stage B's gap lines: an `insufficient` entry may hold `gaps:`, each a `CodeSpecsGateGap` with `sectionId`, `required` and `carrier` (`<section-id>.<field>`) and its `codespecs_prompt.md` §6.3 `line`. The reader refuses gaps on any other verdict, an unknown key in a gap, an empty field and a malformed carrier; the writer puts `gaps:` after `resolution`. Additive, so `formatVersion` stays 1. Pinned by new `codespecs_record_cases.json` cases.
- Markdown import stores a pattern-list item's heading id even when it equals the positional pattern default (`UCE-USER-1`), so the id survives a later move or insert and a document's `.md` imports to the same memory as its `.yaml` (SOM §11.5). A pattern-less list's `<member>-<n>` id stays positional. Pinned by the regenerated corpus (`state.json`, `expected.docspecs.yaml`) and each v0 package's Meridian import test.
- `CodeSpecsExtractor` refuses a root that is a generation projection (D13, `CGP`) with a `CodeSpecsExtractError` naming the root, instead of answering every area with an empty extract (`codespecs_prompt.md` §5). New `SpecModel.isGenerationInput` answers that from the root class's `@CodeSpecsProjection` marker, never from a type name. Pinned by two new `codespecs_extract_cases.json` root cases.
- DocSpecs findings name their document path: `SpecDocumentMarkdown.exportRootWithMap` / `SpecDocument.toMarkdownWithMap` return a `SpecMarkdownRendition` (the `toMarkdown` text plus a 1-based heading line → document path map, `pathAtLine`), and the new `validateSpecDocument(model, document, schema, rootType?)` renders, validates and sets each `DocSpecsViolation.path` from that map (SOM §14).
- Typed fields (`int`/`double`/`num`/`bool`, nullable too): new `somScalarBase` / `somTypedTextReadable`; `setValue`/`setFormValue` refuse a string the type cannot read, `value`/`formValue` throw an `Error` on such stored text instead of answering null, and `validateDocument` reports it as the new code `valueTypeMismatch` (scalar leaves and non-enum, non-`countOf` form fields; SOM §9).
- YAML encode: a document with no values writes `document:` and, indented by two, `<root key>: {}` instead of `document: {}`, keeping the root key that records which document root the file is (SOM §12.3 rule 4); decode still accepts `document: {}`.
- Query engine: a list item's section id (the `sectionIdExact` / `sectionIdPrefix` filters and the projection's `sectionId`) is the item's own effective id — stored id, else the list's `@SectionIdPattern` with its 1-based position, else `<list>-<position>` — so a list's own id matches only the list (llm_and_d4rt_tools.md §6).
- Markdown import: a section whose owner has only form slots (e.g. a class-level `@Form` on `content`) binds its prose as that form's preamble — the `content` form slot, else the first — with label-shaped lines unescaped, instead of storing it on the owner's path (SOM §11.6).
- `CodeSpecsAreaCatalog.fromJson` rejects a slice, step or area row missing a numeric `number`/`slice` or a non-empty `code`/`part` with an error naming the row, instead of reading `NaN`.
- The `review:` pass types its plain scalars by the YAML 1.2 core schema and writes them back canonically (SOM §12.5): integers stay exact to 64 bits (`bigint` beyond `Number.isSafeInteger`), whole floats decode as the new exported `YamlFloat` and write as `3.0`, non-finite floats as `.inf`/`-.inf`/`.nan` (new export `reviewScalar`).
- YAML decode: `SpecYamlContents.review` is `null` when the file has no `review:` key and a map (empty for `review: {}` or a bare `review:`) when it has one, so decode → encode no longer adds `review: {}` to a file without a review pass (SOM §12.1).

## 1.4.1

- No change of its own: released in lockstep with `tom_specs_model` 1.4.1.

## 1.4.0

- Moving a list item: `SpecDocument.moveListItem(model, itemPath, toIndex,
  toList?)` moves an item to a 0-based position of its own list or of another
  list of the same element class, returning a `SpecListItemMove` (`path`,
  `renamed` old → new item paths, `pinnedIds` new path → id, both `Map`s). A
  path is a position, the section id is the identity: every affected list is
  renumbered to `<list>-1..n` (seq = n, an emptied list is dropped), every
  value under a moved item travels with it, and an anonymous item whose
  positional id changes stores its old id. Refused with nothing changed: not a
  live list item, `toList` not a model list, a list of another element class,
  a stored id that does not fit the destination `@SectionIdPattern` (`Error`),
  a stored id already used there (`SpecSectionIdCollision`), `toIndex` out of
  range (`RangeError`). `SpecDocumentYaml.rekeyReview(review, renamed)` (also
  the module function `rekeyReview`) re-keys a `review:` pass by the move's
  `renamed` map. Conformance: `list_move_cases.json` (`listMove[*]`).
- Stated counts: `FormFieldSpec.countOf` (read from the meta's
  `formFields[].countOf`, absent → empty), and `validateDocument` reports
  `SpecValidationCode.COUNT_MISMATCH` (`countMismatch`) when a `countOf` form
  field states a value that is not a whole number or not the number of entries
  the document holds (SOM §9, phase 6, run after the reference check). A target
  `X` counts every list item whose element class carries `@SectionId(X)`;
  `X.f=v` counts those whose own form holds `v` in field `f`; the targets sum.
  Empty values and targets outside the document's registry scope are skipped.
  Messages as in Dart. Conformance: the `countMatches` / `countMismatch`
  validation cases.
- Assembling one document from fragments written in parallel:
  `SpecDocument.assemble(fragments)` (also `assembleSpecDocuments`) takes the
  fragments as name → document, in order (a `Map` or an iterable of
  `[name, document]` pairs), and merges their `toJson()` stores. Content,
  headlines and codeSpecs hold one value per path; forms merge field by field,
  so two fragments may fill different fields of one form; a list comes whole
  from one fragment. The merge is refusing: every place two fragments both
  write is a `SpecAssemblyOverlap` (`store`, `path`, `field` for forms,
  `fragments` in given order, `message` as in Dart), reported in store order
  content, forms, lists, headlines, codeSpecs and then by path, and the
  `SpecDocumentAssembly` (`ok`, `document`, `overlaps`) then carries no
  document. A fragment name given twice is an error. Conformance:
  `assembly_cases.json` (`assembly[*]`).
- CodeSpecs: the Stage-A gate (`codespecs_prompt.md` §4, A1–A5) as one
  `CodeSpecsGate` (`{model, document, catalog, schema?, rootType?}`). `run()`
  returns a `CodeSpecsGateReport` — `results` A1..A5 in order, `extracts` when
  A3 passed, `passed`, `findings`, `resultFor(check)` — of
  `CodeSpecsGateCheckResult` (`check`, `ran`, `notRunReason`, `findings`,
  `passed`) and `CodeSpecsGateFinding` (`check`, `code`, `location`,
  `message`); `CodeSpecsGateCheck` `a1`..`a5` with `label` `A1`..`A5`. Every
  check runs; one that could not (no schema, A3 left no extracts, no gate
  tables) is reported not run, with the Dart reason, and the gate fails. A1
  validates the rendered Markdown against the DocSpecs schema, A2 is
  `validateDocument`, A3 reports every unrouted class (or the root-resolution
  error) before running `extractAll()`, A4 checks the required marker
  arguments over the extracts, A5 the carriers against the model. The area
  catalogue reads the optional `gate` key: `CodeSpecsFieldRef`,
  `CodeSpecsRequiredArgument`, `CodeSpecsCarrier`, and
  `CodeSpecsAreaCatalog.requiredArguments` / `carriers` / `hasGateTables`.
  Conformance: `codespecs_gate_cases.json` (`codespecs.gate[*]`).
- CodeSpecs: reading back what a Phase-4 run wrote.
  `CodeSpecsExtract.fromYaml(text, source)` (also `parseCodeSpecsExtractYaml`)
  is the inverse of `toYaml` — byte-identical for every extract the extractor
  writes. It requires the `extract.area` mapping, a non-empty `area.code` and
  `formatVersion` 3; every other absent key reads as empty, a present key of the
  wrong type is an error, and a `document.entryCount` that disagrees with the
  entries is refused. The Stage-B gate record `gate.verdicts.yaml`:
  `CodeSpecsGateVerdict` (`sufficient` / `notApplicable` / `insufficient`, with
  `word` and `parse(word)`), `CodeSpecsGateEntry` (`area`, `verdict`,
  `resolution`, `note`, `descoped`) and `CodeSpecsGateRecord` — checked on
  construction (`CE-*` areas named once, `resolution: descoped` only on an
  insufficient area), `fromYaml` (unknown keys and `formatVersion` other than 1
  refused), byte-stable `toYaml`, `verdictFor`, `checkAgainst(catalog)` and
  `withVerdict(entry)`. `CodeSpecsExtractSet.fromFiles(files)` reads an ordered
  `Map` or list of `[name, text]` pairs, scoped by the gate record among them
  (in scope iff `sufficient`; the record must be total, a `not applicable` area
  with routed entries and an undescoped `insufficient` area are errors), with
  the excluded areas kept visible as `CodeSpecsExcludedArea`; `fromDirectory`
  reads `*.extract.yaml` + `gate.verdicts.yaml` in name order. Lookups `byArea`,
  `entriesForSection`, `entriesAtPath`. Errors are `CodeSpecsRecordError`,
  worded as the Dart reference. Constants `K_CODE_SPECS_GATE_RECORD_FILE`,
  `K_CODE_SPECS_GATE_RECORD_FORMAT`, `K_CODE_SPECS_EXTRACT_FILE_SUFFIX`,
  `K_CODE_SPECS_GATE_DESCOPED`.
  Conformance: `codespecs_record_cases.json` (`codespecs.record.*`).
- CodeSpecs: the area catalogue carries the `codespecs_mapping.md` §4.4.6
  authoring-step table. New `CodeSpecsStep` (`number`, `title`, `slice`,
  `placedBy`, `areaCodes`), `CodeSpecsAreaCatalog.steps` (read from the
  catalogue's optional `steps` key; absent means empty), and
  `CodeSpecsAreaCatalog.stepNumbered(number)` / `stepsFor(area)` — the steps
  that author an area, in authoring order, skipping numbers the catalogue does
  not carry. Conformance: `codespecs_extract_cases.json` `stepCases`
  (`codespecs.stepCases`), including a catalogue without `steps`.
- `DocSpecsDocument.replaceSectionBody(text, sectionId, body)` returns `text`
  with the own body of the section `sectionId` replaced — the lines after its
  heading up to the next heading of any level — and every other byte kept.
  The new region is a blank line, `body` trimmed of leading and trailing blank
  lines, and a blank line. It throws when the id names no section or several,
  and when `body` holds a heading outside a fence or leaves a fence open.
  `DocSpecsDocument.allSections` lists every section depth-first. Pinned by the
  corpus table `docspecs_replace_cases.json`.
- YAML codec: `encode(document, tree, modelVersion, review)` takes the
  optional `review:` pass and writes it back after the document pass
  (`writeReviewPass`): entries sorted by path with JSON-quoted keys, each
  entry's fields sorted by name; booleans, numbers, null and identifier-like
  strings plain, lists as JSON flow, any other string as a self-verified block
  scalar, an empty map as `review: {}`. So a load followed by a save keeps a
  reviewed document's review state, byte-identical to the Dart runtime.
  `decode` reads the review pass with YAML 1.2 core typing (`yaml.parse(text,
  true)`), so its booleans and numbers keep their types.
  `staleReviewPaths(model, document, review)` lists the review paths that no
  longer resolve — unknown to the model, or running through a list item the
  document no longer holds. Pinned by the corpus table
  `yaml_review_cases.json`.
- `SpecDocument.applyMarkdownResult(result, allowRejections)` applies a parsed
  Markdown import as a full overwrite of the roots it covers (SOM §11.7): every
  value under each root prefix is removed, then the parsed content, forms,
  lists, headlines and codeSpecs are written; other roots are kept. A result
  with rejections is refused with an `Error`, the document unchanged, unless
  `allowRejections` is true. `SpecDocument.fromMarkdown(text, model)` parses
  and applies into a fresh document in one call and returns a
  `SpecMarkdownImport` (`document`, `result`, `rejections`). Both are pinned by
  the shared corpus table `markdown_apply_cases.json`.
- Markdown codec: a member's heading id and its transparency are read from its
  meta node (`sectionId`, then `classSectionId`), no longer by looking up the
  node's class name. A wrapper section (`TextSection`, …) carries its owner's
  class name, so the lookup returned the owner's id: the text rendered under a
  heading the DocSpecs schema rejects (the owner nested in itself). It is now
  transparent (SOM §11.6) and its text goes into the owner's body.
- Validator: content stored on a wrapper section (a `section` member that
  resolves to no class) is accepted, as the YAML codec writes it there; it was
  reported as `kindMismatch`.
- Both were found authoring a real Solution Blueprint, where such sections
  could not be written in any form that passed every tier. A new corpus case
  (`Notes.remarks`) pins them in all nine runtimes.

## 1.3.3

- Markdown export (SOM §11.4 rule 2): consecutive `@Form` field groups are now
  separated by one blank line, also after a multi-line value, so a markdown
  viewer renders each `FieldName: value` group as its own paragraph and a
  markdown list ending a value no longer swallows the next `Field:` line as a
  lazy continuation. Parse and the DocSpecs validator accept the layout with
  or without the separator; values round-trip unchanged. Exported `*.md` files
  gain blank lines inside form blocks — nothing else about the format moves.

## 1.0.0

- Generic TomSpecs object-model runtime for TypeScript (Node.js): section-path
  grammar, meta-data model loader, reflection/resolution, sparse document,
  validator, and the YAML/Markdown codecs.
- Zero external runtime dependencies (Node built-ins only; `typescript` and
  `@types/node` are dev-only); validated against the shared language-agnostic
  conformance corpus.
- Ships compiled `dist/` (CommonJS `*.js` plus `*.d.ts` declarations); `prepack`
  rebuilds it from source.
- The version tracks the TomSpecs model version; the runtime is hand-authored
  and its version is realigned by `tom_specs_clitool/bin/generate_som.dart`.
