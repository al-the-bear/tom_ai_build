# Changelog

## Unreleased

- The interface extract (`sectionExtract`) takes an optional
  `const SpecDocumentSet*` (default none): an id the section's own document
  holds no entry of is looked up in the other documents of the set, in the
  set's name order with the Blueprint's document last, the section's own
  document passed over; the first document holding it gives the entry. Each
  document that gives entries becomes a `SpecExtractFragment` (`name`,
  `rootType`, `document` with only those entries kept, `referenced`) in
  `SpecSectionExtract::fragments`, in the set's order; `external` lists only
  the ids no document holds. `extractBodyDocuments` splits an extract's text
  at each line that is `---` alone (the first part always, later parts when
  not blank), and the dependency check reads a body's drift from its first
  part only. `tests/spec_section_extract_test.cpp` pins the set lookup and
  the split; the conformance runner replays `section_extract_cases.json`
  (tom_specs rcyfin2).

- The document codec's YAML reader (`yamlParse`) reads every line of a text
  or refuses it: a line of a mapping without a key, and a line left after the
  top-level node (a dedent back past it), throw the new `YamlSyntaxError`
  (`line()`, the 1-based line; message `line <n> cannot be read: <why>:
  <the line's text>`) instead of being skipped, which read a block scalar
  ended by an unindented line as a shorter document and let a save drop the
  rest. `decodeYaml` answers such a text as its format error,
  `docspecsSchemaFromYamlText` as its error and the CodeSpecs record readers
  as theirs. `tests/yaml_reader_test.cpp` pins the lines (YR-1 to YR-5); the
  conformance runner replays `yaml_reader_cases.json` (tom_specs
  yamlstrict1).

- The candidates sync (`planCandidatesSync`) reads what blocks a candidate
  from the release documents' dependency changes, no longer from the
  Blueprint (model 1.32.0 removes its `dependencyChanges` fields): an entry
  of a release that is not withdrawn blocks the candidate of every feature
  it names in `neededBy.features`, of every feature whose target stage it
  names in `neededBy.stages`, and of every deferred item it names in
  `neededBy.deferred`, by its generated todos (`generated`) that are still
  open; an entry that has none is the finding `unfiledDependency`, named
  `<product>@<version>#DEP-<n>`.
- `SpecDependencyChange::neededByDeferred` reads `spec.neededBy.deferred`
  (dependency change 1.5, bundled); the release checks refer it into the
  Blueprint's deferred scope (`DFSCP`, `prmReference`), and the dependency
  check counts a deferred item of the Blueprint as a need (`depUnneeded`).
  `golden/{candidates_sync,dep_check,embedded,release}/cpp.log` are
  byte-identical to `dart.log` again (tom_specs rcyfin1).

- The candidates sync (`tom_specs_release_cycles.md` §RCY-CAN-PRO;
  `tomspecs :spec-candidates-sync`): new `spec_candidates_sync` —
  `planCandidatesSync` over the Solution Blueprint, the product's releases
  (`SpecRelease`) and a todo snapshot (`SpecDepTodo`) with
  `SpecCandidatesSyncOptions` (`quest`, `product`, `blueprintSource`),
  answering `SpecCandidatesSyncPlan` (`candidates-sync-plan/1.0`: groups,
  candidates to create, update, move and cancel, findings; `isEmpty`);
  `candidatesSyncIdStem`, `candidatesFileOf` and the format, flow, category
  and closed-status constants. The conformance runner replays
  `candidates_sync_cases.json`; `golden/candidates_sync/cpp.log` is
  byte-identical to `dart.log` (`UPDATE_CANDIDATES_SYNC=1`; tom_specs
  14_rcy4c).
- The dependency update (`tom_specs_release_cycles.md` §RCY-DEP-UPD;
  `tomspecs :spec-dep-update`): new `spec_dep_update` —
  `planDependencyUpdate` and `applyDependencyUpdate` over a `SpecRelease` and
  a todo snapshot (`SpecDepTodo`) with `SpecDepUpdateOptions` (`ownerQuest`,
  `prmSource`, `interfaceBodies`, `providerReleases`, `phaseDates`),
  answering `SpecDepUpdateResult` (`writeTo`) with its `SpecDepUpdatePlan`
  (`dependency-update-plan/1.0`); `SpecDepUpdateRefusal`,
  `SpecDepProposalKind`, `depUpdateIdStem`, `depGroupTrackingStatus` and the
  format, flow, event and state constants. `specPlanningWrites`,
  `kDepChangesMediaType` and `depPlanningPlaces` moved here from
  `spec_round_end`, which includes the header and uses them. The conformance
  runner replays `dep_update_cases.json`; `golden/dep_update/cpp.log` is
  byte-identical to `dart.log` (`UPDATE_DEP_UPDATE=1`; tom_specs 14_rcy4b).
- New `spec_version_compare` (`compareSpecVersions`, `SpecVersionComparison`,
  `SpecVersionChange`, `SpecVersionChangeKind`, `SpecVersionValueKind`,
  `SpecCompareView`, `SpecEmbeddedChange`, `diffEmbeddedValues`,
  `embeddedValuesEqual`, `specCompareViewText`, `specRoundOriginalText`,
  `specListItemSectionId`, `specListOfItem`): two versions of one document
  compared value by value, list items by section id, embedded values by entry
  (tom_specs 14_rcy3).
- New `spec_diff` (`specDiff`, `SpecDiff`, `SpecDiffDocument`,
  `SpecDiffChange`, `SpecDiffChangeKind`, `SpecDiffMarks`, `SpecDiffRefusal`,
  `specDiffMarkdown`): the semantic diff of two document sets — added,
  removed, moved, changed by document path, the word diff of text, embedded
  values by key, the heading change ids beside each change; the conformance
  harness replays `diff_cases.json` (`golden/diff/cpp.log`, `UPDATE_DIFF=1`)
  (tom_specs 14_rcy3).
- New `spec_three_way_merge` (`mergeThreeWay`, `SpecThreeWayOptions`,
  `SpecThreeWayResult`, `SpecThreeWayReport`, `splitIntoFragments`): the
  three-way merge of two versions of a document against their common base on
  the review merge's engine — items added, removed and moved by section id,
  embedded YAML merged by key, conflicts as `X-<n>` blocks
  (`tom_specs_release_cycles.md` §RCY-PAR-TAK; tom_specs 14_rcy3).
- New `spec_take_in` (`takeIn`, `takeInFlowsForward`, `SpecTakeInRefusal`)
  and `spec_replay` (`replay`, `oweReplay`, `owedReplayStates`,
  `SpecReplayRefusalCode`): another line's released release taken into a
  release in work as marks naming qualified items, or replayed as a new patch
  release (§RCY-PAR-TAK, §RCY-PAR-REP).
- The review merge's engine is shared with them (`spec_review_merge_internal.hpp`,
  not installed); `copyItem` copies an item as written for the three-way
  merge.
- `SpecSyncPlace::toJson` writes `document` first, as the Dart reference.
- The conformance harness replays `three_way_merge_cases.json`,
  `take_in_cases.json` and `replay_cases.json`; `cpp.log` is byte-identical
  to `dart.log` (`UPDATE_THREE_WAY_MERGE`, `UPDATE_TAKE_IN`, `UPDATE_REPLAY`).
- The end of a review round (tom_specs 14_rcy3): new `spec_round_end`
  (`roundEnd`, `baseToReleaseReport`, `SpecRoundEnd`, `SpecRoundChange`,
  `SpecRoundSection`, `SpecRemovedMarks`, `SpecPlanningWrite`,
  `specPlanningWrites`, `specSectionChain`, `SpecRoundEndRefusal`) — the
  round change report `change-report/1.0` (`1.2` with planning writes) with
  its embedded YAML section, then every release change mark removed while
  reviewers' proposals stay; `spec_section_history` (`SpecChangeReport::read`,
  `sectionHistory`, `SpecSectionHistoryRefusal`); `spec_release_report`
  (`releaseReport`, `SpecReleaseReport`, `SpecEscapedChange`,
  `SpecReleaseArtefactPart`). The conformance runner replays
  `round_end_cases.json`, `section_history_cases.json` and
  `release_report_cases.json`; their `cpp.log` files are byte-identical to
  `dart.log` (`UPDATE_ROUND_END`, `UPDATE_SECTION_HISTORY`,
  `UPDATE_RELEASE_REPORT`).
- Release folders: `createReleaseFolder` (the base documents stripped of heading change ids, the new `PRM`
  with the base's open state, the refusals `SpecReleaseFolderRefusalCode`), `compareReleaseVersions`,
  `releaseVersionBump`; the harness replays `release_folder_cases.json` (`golden/release_folder/cpp.log`).
- Change sets: `applyChangeSetOps` (`add`, `take`, `remove`, `drop`, `move`, all or nothing,
  `SpecChangeSetRefusalCode`, `SpecChangeSetError`); the harness replays `change_set_cases.json`.
- The consolidation of a major: `consolidate`, `SpecConsolidationFindingCode`, `releaseMinorLine`; the
  harness replays `consolidate_cases.json`.
- The impact set of a release (`spec_impact_set`, RC-T4):
  `SpecImpactVerdicts::read`, `readImpactTestsMap`, `impactSet` with its
  size measure, `impactEvaluationMarkdown`, `codeSpecsIrDocument`; the
  conformance runner replays `impact_set_cases.json` (tom_specs 14_rcy3).
- The history reset at a major and the clarification merge
  (`spec_major_baseline`): `majorBaseline` (`SpecMajorBaselineRefusalCode`,
  `SpecBaselineStatus`), `revisionListPath`, `specItemIdOf`,
  `releaseMajorOf`, `baselineEntryId`, `clarificationWorklist`,
  `testMappingsOfBacklinks`, `checkClarifications`
  (`SpecClarificationFindingCode`, `SpecClarificationOutcome`); the runner
  replays `major_baseline_cases.json` and `clarification_cases.json`.
- The document side of the defect tools (`spec_defect_tools`):
  `specCriteria`, `SpecCriterion`, `specCriterionLists`; the runner replays
  `defect_criteria_cases.json`.
- The cross-product check over shared sections (`tom_specs_release_cycles.md`
  §RCY-SYN-CHK): new `spec_sync_check` — `sharedSectionsOf`, `syncCheck`
  (`SpecSyncVerdict`, `SpecSyncSide`, `SpecSyncAgreed`, `SpecSyncResult`),
  `resolveSharedSection`, `sharedSectionValues`, `sectionExtract`,
  `alignExtract`. The conformance runner replays `sync_check_cases.json`;
  `golden/sync_check/cpp.log` is byte-identical to `dart.log` (tom_specs
  14_rcy3).
- Release views and traces: new `spec_release_views` — `releaseViewFeatures`,
  `releaseView` (`SpecReleaseViewLater`, `SpecReleaseViewState`),
  `releaseNotes`, `specTrace` (`SpecTraceState`, `SpecTraceInputs`). The
  conformance runner replays `release_views_cases.json`;
  `golden/release_views/cpp.log` is byte-identical to `dart.log` (tom_specs
  14_rcy3).
- The dependency double check (`tom_specs_release_cycles.md`, the dependency
  changes; `tomspecs :spec-dep-check`): new `spec_dep_check` —
  `checkDependencies` over a `SpecRelease` and a todo snapshot
  (`SpecDepTodo`, `SpecDepTodoProcess`) with `SpecDepCheckOptions`
  (`otherReleases`, `excusedEntries`, `gate`, `prmFile`, `integrationAt`),
  answering `SpecDepCheckResult` of `SpecDepCheckFinding` (`SpecDepCheckCode`
  `depNotFiled` … `todoFileUnreadable`); `phaseAfterGate`,
  `kDepFragmentMediaType`, `kDepAgreedFlowStatuses`, `kOpenTodoStatuses`. The
  conformance runner replays `dep_check_cases.json`;
  `golden/dep_check/cpp.log` is byte-identical to `dart.log`
  (`UPDATE_DEP_CHECK=1`; tom_specs 14_rcy4).
- A set rendition's pair note for an element the other document lacks reads
  `Held only here, not in <ROOT>` (SOM §11.11; tom_specs specauthz3).
- The document set's `crossReferenceDangling`, as the Dart runtime has it: a
  reference field whose registry the document's own roots do not reach (so its
  instance tier passes the value over) is resolved against the declarations
  of every document of the set, ids and headlines alike, and a value no
  document declares is reported where it stands; a place a pair gives the
  document alone (`detailOnly`) is left to it (tom_specs uamdep100_34).

- Embedded YAML sections in DocSpecs (SOM §11.3 rule 7): a section type with
  `format: yaml` takes a `content:` block (`media-type`, `schema`, `shape`,
  `item-key`; refused without `format: yaml`, with an unknown key, a missing
  `media-type` or `schema`, another shape, or `item-key` without
  `shape: list`), and `DocSpecsValidator` checks such a section under seven
  new rules: `embeddedMissing`, `embeddedParse`, `embeddedSchema`,
  `embeddedDuplicateKey`, `embeddedSchemaNotFound`,
  `embeddedSchemaUnsupported` and the warning `embeddedComments`
  (`DocSpecsViolation::isWarning`). The validator takes a `SpecSchemaResolver`.
- New `spec_embedded` (`SpecEmbeddedContent`, `findEmbeddedYamlBlock`,
  `parseEmbeddedYaml`, `checkEmbeddedYaml`, `checkEmbeddedValue`) and
  `spec_json_schema` (`SpecSchemaResolver`, `SpecJsonSchemaChecker`,
  `specJsonPath`).
- Embedded members on the SOM side (SOM §11.3 rule 7, §12.3 rule 8):
  `SpecEmbeddedContent::ofField` / `ofMeta`, `specEmbedded`,
  `specSetEmbedded`, `specEmbeddedEntry`, `specEmbeddedSectionId`, the
  canonical writing `writeEmbeddedYaml` (keys in the schema's order,
  `SpecSchemaView`), `SpecEmbeddedBinding` (every write of a bound document
  canonical or refused, `SpecEmbeddedException`), `checkEmbeddedStored`;
  `SpecDocument::embedded` / `setEmbedded` / `embeddedEntry`; the YAML codec
  writes an embedded member as the YAML itself, the Markdown codec as its
  fenced block; `SpecEditor::setEmbeddedValue`.
- The bundled schema copies (`spec_bundled_schemas.cpp`, generated by
  `tom_som_conformance/tool/bundle_embedded_schemas.dart`):
  `specBundledJsonSchemas()`, the default of `SpecSchemaResolver`.
- `validateDocument(model, doc, schemas)` checks the embedded members as
  phase 11 (`SpecValidationError::line`, `isWarning`), the change-item tokens
  and the heading change ids: eleven new `SpecValidationCode` values, 51 in
  all.
- The heading change ids of a release (SOM §11.2 `changes`):
  `SpecDocument::changes` / `setChanges` / `changesPaths`, written in the
  Markdown heading and as the YAML list `changes:`; new `spec_change_items`
  (`isChangeItem`, `parseChangeItem`, `isReleaseVersion`, `changesProblem`).
- New `spec_release`: the release document `PRM` read with its Blueprint
  (`SpecRelease::read`) and its checks (`releaseChecks`,
  `releaseLineFindings`, `kReleaseCategoryTable`).
- Release change marks (SOM §11.9.3): the change-item token `{#CHI-ITEM-3}`
  read, listed and never decided in a review; `changeMarkText`,
  `releaseCleanText`, `acceptReleaseChangesText`, `rejectReleaseChangesText`,
  `releaseChangeMarksOf`, `removeAnnotationBlocksText`; with a change writer
  `SpecReviewAnnotations` writes release change marks and decides with it.
- New `spec_change_marks`: the release write path (`SpecChangeWriter`,
  `SpecChangeContext`, `specChangeMode`, `specReleaseOfPrm`,
  `specReleaseView`, `SpecChangeRefusal`), taken by `SpecEditor`,
  `deriveFields`, `backfill`, `prefill`, `SpecStripMerge::merge` and
  `renameId`.
- The conformance harness replays every case of `embedded_cases.json`,
  `release_check_cases.json`, `release_mark_cases.json` and
  `change_write_cases.json`, its logs byte-identical to the Dart runtime's
  (`golden/<area>/cpp.log`).

## 1.27.0

- A `lookup` derivation reads the optional argument `newest`
  (`SpecDerivation::newest`, written in the canonical JSON after `map`): the
  matching row holding the highest version wins, whatever the list order (a
  tie: the later row), and several matching rows are then no
  `derivedLookupMiss`, so the header follows the newest revision entry after
  a take-in appended an older one.
- New `specCompareVersions`: trimmed versions split at `.`, `-` and `+`,
  numeric parts compared as numbers and others byte-wise as text, a prefix
  lower than the longer version, an empty value lower than any other.
- The link checker lists the places a lookup with `newest` derives in
  `SpecLinkValidator::historyPlaces`: they follow the revision history.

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
- The canonical form of value Markdown (SOM §11.3, *Markdown inside a
  value*), as in the Dart reference: the normalizer, which values it
  applies to, values staged canonically when a rendition is read, a stored
  `[ID]` rendered as a link to its heading and read back as `[ID]`, the
  editor storing the canonical form, and `setMarked` / `markAgainst` with
  the model marking it so that a reformatting is no change mark;
  `value_markdown_cases.json` replayed byte-identically.
- Rendering answers lists the inline comment threads with the render option
  `includeCommentThreads`: each thread one entry under `### Comment threads`, its
  passage (or change, and its state) and each comment with its author and
  time, without the change marks (SOM §11.9.7).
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
  changes are checked against dependency-change 1.3, whose `spec.neededBy`
  may name the later release that needs an entry (`release`).
- `markChangeText` marks a change from or to a value of white space alone
  (each line of the other side one mark, its white space outside, `exact`),
  and words inserted before leading punctuation alone (the punctuation split
  off when whole words do not round-trip); the shared corpus holds the
  cases.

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
- Deprecated form fields (`tom_specs_model_rules.md` §6.2, `Field.deprecated`):
  the form field spec and the form field meta carry the reason (the meta
  bridge copies it, the meta diff compares it); `SpecEditor::setFormValue`
  refuses a non-empty value for a deprecated field with a message naming the
  field, the path and the reason, and writes nothing (clearing stays allowed);
  `deprecatedFieldFindings` lists the filled ones, in path order and then field
  order, as warnings, never as findings of the validator. The generated
  facade's meta carries the key. The conformance tier
  `deprecated_field_cases.json` holds the cases.

## 1.23.0

- Released with the TomSpecs set at model 1.23.0 (the model's version
  follows the Dart runtime, released past 1.19.0 without a model change):
  the release part's owed replays `owedReplays` (`OWEREP-OWED-LST`, `OwedReplay`
  `OWEREP`) in the meta. The replay (`replay`, `oweReplay`,
  `owedReplayStates`) is in the Dart and TypeScript runtimes; this runtime
  takes it over with 14_rcy3_alfj-round-end-section-history-diff-merge.
- The impact walk reads a release folder's `documents/` first, and the
  phase layout only without one, as the Dart reference does
  (`impact_walk_cases.json`).

## 1.19.0

- Released with the TomSpecs set at model 1.19.0: the dependency changes
  (`DEPCH`) checked against `dependency-change` 1.1, whose todo entries mark
  their prose fields (`contentMediaType: text/markdown`, todo schema 1.2).
  Embedded sections, the release area, release change marks, release folders
  and the round end are in the Dart and TypeScript runtimes; this runtime
  takes them over with 14_rcy2_alfj-embedded-sections-prm-checks-change-marks.

## 1.18.0

- The meta's content-type record carries the embedded content type's four
  fields (`mediaType`, `schema`, `shape`, `itemKey`, SOM §11.3); the bridge
  reads them and the meta diff compares them.
- Released with the TomSpecs set at model 1.18.0: the release document `PRM`
  (`D14ProductReleaseManagement`), its embedded dependency changes, the
  examples-and-criteria facet, the shared sections register, the change-marks
  notation and the deprecated release fields of the Blueprint; the document-set
  conformance count is 133 pairs.
- Reads a form field's `deprecated` key and does not act on it yet.

## 1.13.9

- `somWriteStamp(generated, documentVersion, keepStamp)` (`std::nullopt`
  when the document may not be written): the model version a write stamps a
  document with (SOM §4.2), as the Dart runtime; the conformance runner
  asserts the editability corpus' `writeStamp` / `keepWriteStamp` columns
  (writestamp1).

## 1.13.8

- No change of its own: released with the TomSpecs set at 1.13.8
  (`somWriteStamp` in the Dart, TypeScript and JavaScript runtimes).

## 1.13.7

- `backfill` derives its Phase 3 copies on the run's date, as the Dart
  runtime does (sauvoc11).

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

- The reading view's form and section tables are read with the field column
  headed `TomSpecField` or `DocSpecsField`, any case (05c_rdv2), by the
  Markdown parser and the DocSpecs validator alike; a value line shaped like
  either header is escaped on emit and unescaped on parse. The writer keeps
  writing `TomSpecField`.

- Conformance (rvclose2): `answer_cases.json` and `codespecs_gate_cases.json`
  carry one `expect`, the table layout; the runner reads it directly (no
  `expectTables`). `expected.tomspecs.md` stays as the parse-only fixture of
  the older `Field:` layout.

- The conformance runner reads `docspecs_cases.json`'s cases with
  `tomSpecs: true` with the DocSpecs validator in TomSpecs mode (rvclose1),
  and takes the rule coverage from that table alone (no longer from
  `notation_cases.json`'s `validatorCases`).

- **Derived rows store generated ids, single-reference inverses,
  required-field gaps, Markdown item numbering** (uamsau8), as in the Dart
  runtime. A row `deriveFields` adds stores the list's generated id
  (`<prefix><two-letter date><n>`, dated `at`, else today; a list without a
  section-id pattern stays anonymous), and each required form field of it that
  no source gives is listed in `unresolved` (`missingRequiredField`). An
  inverse end is written back only into a multiple field or an empty single
  reference; a single reference naming another id keeps it and the
  `inverseMissing` stays reported. `backfill` dates its closing derivation
  with the run's date, and `prefill` (`SpecPrefillOptions::date`) takes a
  `date` it passes as `at`. The Markdown reader reads every id but the
  `<member>-<n>` fallback as stored on the next item, a pattern-numbered one
  included: the path is the item's position. The conformance runner passes the
  prefill cases' `date` and checks the derive intents `storedIds`,
  `missingRequiredField` and `inverseMissing`.

- **Backfill scope, unbacked ids kept, author kept, product precision,
  `@SameAs` copies filled only** (uamsau7), as in the Dart runtime. A product
  is rounded to the sum of its factors' fraction digits (a derived factor
  counts its own, an enum 0; at most 15), so 0.7 x 3 is 2.1. `deriveFields`
  gains `SpecDeriveOptions::baseline` and `::scope`: outside the scope paths
  no fix and no derived number is written; without proposed rows an unbacked
  id stays in the value, is reported (`derivedValueUnbacked`, listed in
  `unresolved` inside the scope) and gets no row, unless the baseline's
  derived value named it (its row was removed by the caller), and then it
  follows the rows. A `@SameAs` copy is filled, never overwritten: no element
  only it holds is removed, no value it holds is replaced or cleared;
  `sameAsMismatch` says so when the copy holds the differing value. `backfill`
  snapshots the Blueprint as the baseline, scopes the closing derivation to
  the selected pairs' Blueprint anchors (cut to the path) or the path, and
  names the newest revision entry's author when the caller names none. The
  conformance runner reads the derive cases' `proposeUnbackedRows`, `baseline`
  and `scope`.

- **A Blueprint link row matched by type first** (uamsau6), as in the Dart
  runtime: a row with no partner of its type at its end whose converse in the
  Phase 3 document has its own type is that converse
  (`sharedLinkRowConverse`, judged against those rows), not a row of another
  type paired at this end; then a second row at this end, a row at neither
  end, and any converse, as before.

- **Link rows compared across the document set** (uamsau4), as in the Dart
  runtime. Four sync codes after `sharedElementMayBeAdded`:
  `sharedLinkRowDiffers`, `sharedLinkRowMissing`,
  `sharedLinkRowOnlyInBlueprint`, `sharedLinkRowConverse`. The rows of a list
  carrying `@ExtractsLinks` are compared by the element they belong to and the
  id they name, across the pairs of each Phase 3 document, and a row may be
  held at the other end (its converse); a Blueprint text is covered when the
  Phase 3 row's proposed text contains it or the Blueprint text is no longer
  (a leading label up to ` — ` aside). The report runs the comparison after
  the pairs, before the cross checks. A pair's side leaves link-row lists out
  like derived lists, and now leaves out the items of both (they are siblings
  of the list in the path), unless the pair is written whole (prefill).
  `backfill` removes a covered converse or second row, writes a differing type
  or text, and adds a row held in the Blueprint only at the other end with
  every value of the Phase 3 row, before its other writes; the `deriveFields`
  it runs afterwards no longer proposes rows for unbacked ids
  (`SpecDeriveOptions::proposeUnbackedRows`, passed to `SpecLinkValidator`):
  the value follows the rows.

- **Unbacked derived ids and per-item derived lists** (uamsau3), as in the
  Dart runtime. A reference list derived by `@DerivedFrom.rows` whose stored
  value names registry ids no source row gives is reported as
  `derivedValueUnbacked` (no longer `derivedValueMismatch`): the value is left
  as it is and one step-1 `addRow` is proposed per id, the id in the first
  `take` place that refers to the registry, the `where` filter's field set to
  its first value and, for a derivation with `key` and `by`, the key field set
  to this element's `by` value (nothing proposed when the key place does not
  resolve or the `by` value is empty). A row is proposed once per check: a
  link unbacked at both ends yields one row, not two. A list derived by `@DerivedFrom.rows` with `map` is checked
  item by item: `derivedItemMissing` at the list once per row whose item is
  missing, `derivedItemUnbacked` at each item no row gives (an item holding
  none of the mapped values is not derived yet and is skipped), in place of
  the one whole-list `derivedValueMismatch`; the `list` fix is unchanged.
  `deriveFields` repeats step 1's additions (not its removals) up to four more
  rounds until nothing changes, so the other end of a proposed symmetric row is
  added in the same run. `kSpecValidationAllCodes` holds the three new codes
  after `derivedLookupMiss`.

- **Extracted links resolve a requirement number** (`@ExtractsLinks`): a text
  may name an entry by the number its headline starts with (`FR-74` for the
  entry whose headline is `FR-74 — Item sharing`), resolved to its id; a word
  shaped like the registry's numbers that no entry carries is a
  `danglingReference`.

- **`backfill` and `deriveFields` end with every list numbered positionally**
  (`<list>-1 ... <list>-n`, the counter at n), so the result is the document
  its YAML reads back as; a `@SameAs` copy's lists take their holder's order.
  `SpecDeriveResult` gains `renamed` (old item path -> new; not part of its
  JSON form), and the paths both report are the new ones. The shared helper
  is internal (`src/spec_list_order.cpp`). The conformance runner checks the
  backfill intents `positional` and `copyInHolderOrder`.

- **The link checks join `validateDocument`** (SOM §9), as in the Dart and
  TypeScript runtimes: `validateDocument` runs `validateLinks` as its phases 9
  (derivations) and 10 (summaries, extracted links, inverse ends, `@SameAs`
  copies) after phase 8, the two reported together as `validateLinks` returns
  them (sorted by path, then by code), before the review-annotation findings.
  `validateLinks` stays callable on its own. `syncReport`'s `documentFindings`
  and `prefill`'s `findings` call `validateDocument` alone, so no link finding
  is reported twice; a document whose values break a link annotation now fails
  `validateDocument`, and with it every check built on it.
- The conformance runner compares `link_validation_cases.json`'s
  `documentErrors` (`instanceErrors` is gone from the table) and checks that
  it ends with `errors`, then the document's review-annotation findings; the
  derive cases' `findingsAfter` is `validateDocument` alone.

- **Section automation, the rendition** (SOM §11.2, §11.11, §11.12): the
  navigation (`src/spec_document_markdown_linked.cpp`) — qualified anchors
  from one anchor walk, the `linked` marker after a markable heading with its
  entries in the order `Also in`, `Summary of`, `Summarised in`,
  `Derived from`, `Extracted from`, `Copy of`, `Copied to`, the summary rows'
  `Id` link cells, the placeholder resolution (`[]{.linked}` before a value
  that opens with a `linked` span) — and the generated parts
  (`src/spec_document_markdown_generated.cpp`): the four requirement-view
  tables in `derived` blocks at the start of their sections, the headings
  they force out. Both are internal to the codec, sharing its object
  (`src/spec_document_markdown_internal.hpp`). `SpecMarkdownExportOptions`
  gains `linkedMarkers` and `generatedParts` (on by default), `fileStem` and
  `documentFiles` for links to another document root; `SpecDocumentStripOptions`
  and `SpecStripMergeOptions` gain `fileStem` / `documentFiles`, passed to
  every rendition the strip and the merge back make, and the strip's `linked`
  / `derived` kinds dropped or unmarked turn the marker / the generated parts
  off. The parser removes the marker and a closed `derived` block at a
  generated place, and an empty value under a generated block is no missing
  value. The conformance runner replays `link_rendition_cases.json` (the
  markdown, the given text, rejections, parseMatches, reemitMatches, the keys
  and the intent tokens) and the real model's schema tier with and without
  the navigation (`uam_requirements_cut.json` with the `tom_som_dart_v0`
  schemas) (`tests/conformance_rendition.hpp`; 4379 → 4555 checks);
  `tests/spec_document_markdown_linked_test.cpp` and
  `tests/spec_document_markdown_generated_test.cpp` hold the options, the
  strip kinds, the merge back with a stem, the parser's removal and the
  modules' helpers.

- **Section automation, second part** (`tom_specs_model_rules.md` §9.7): the
  document set (`spec_document_set.hpp`, `src/spec_document_set.cpp`,
  `src/spec_document_set_check.cpp`): `SpecDocumentSet` (from documents,
  `fromFragments`, `load` of YAML and SOM Markdown files; `blueprintRoot()`,
  `blueprint()`, `document()`, `nameOf()`, `roots()`, `names()`,
  `missingRoots()`, `pairs()`, `put()`, `replace()`, `get()`, `getMut()`,
  `rootOf()`), its anchor pairs `SpecSyncPair`, the refusals
  `SpecDocumentSetError` (`sameRoot`, `noRoot`, `twoRoots`, `projection`,
  `overlap`, `unpairable`) and `SpecDocumentSetLoadError`; `syncReport` with
  `SpecSyncReport` (`countsByCode`, `countsByResolution`, `clean`,
  `documentFindings`, `notStarted`, `notStartedPairs`), `SpecSyncFinding`,
  `SpecSyncPlace` (`pendingMarks`), the codes `SpecSyncCode`, resolutions
  `SpecSyncResolution` and holders `SpecSyncHolder`; `renameId` with
  `SpecRenameChange` / `SpecRenameError`; the comparison helpers
  `specSetReviewed`, `specSetIsPending`, `specSetSameTyped`,
  `specSetStripKind`. `deriveFields` / `deriveFieldsDryRun`
  (`spec_derive_fields.hpp`): the three steps applying the `SpecLinkFix`
  entries in their recorded write order, plain or marked, with
  `SpecDeriveChange` (`value`, `rowAdded`, `rowRemoved`) and
  `SpecDeriveResult`. `backfill` (`spec_backfill.hpp`: `SpecBackfillError`
  `setHasMarks` / `noBlueprint`, `SpecBackfillChange` `value` /
  `elementAdded` / `elementRemoved` / `revision` / `derived`,
  `SpecBackfillLeft` with `heldHere` / `mayBeAdded` / the finding's
  resolution, `specBackfillBump`) and `prefill` (`spec_prefill.hpp`:
  `SpecPrefillError` `noBlueprint` / `unknownRoot`, `SpecPrefillResult` with
  `filledPairs` / `skippedPairs`). The conformance runner replays
  `document_set_cases.json` (with DSC4: the real model gives 132 pairs with
  `D00SolutionBlueprint` as the Blueprint root), `derive_cases.json`,
  `prefill_cases.json` and `backfill_cases.json`
  (`tests/conformance_document_set.hpp`; 4143 → 4379 checks);
  `tests/spec_document_set_test.cpp`, `tests/spec_derive_fields_test.cpp` and
  `tests/spec_prefill_backfill_test.cpp` hold the accessors, the typed
  results, the refusals, loading files, the dry runs and the version bump.

- **Section automation, first part** (`tom_specs_model_rules.md` §9.7): the
  typed link readers (`spec_model_links.hpp` / `.cpp`: `SpecSync` with its
  `SpecListRelation`s, `SpecSummaryOf`, `SpecDerivation`, `SpecInverseOf`,
  `SpecExtractsLinks`, `SpecSameAs`, each with `fromArguments` and `toJson`;
  `syncedWith()`, `summaryOf()`, `derivedFrom()`, `extractsLinks()`,
  `sameAs()` and `annotationsNamed()` on `SpecField` and `SpecClass`, the free
  `specSyncedWith` … `specSameAs` over an annotation vector;
  `FormFieldSpec` carries the qualifiers `derivedFrom` / `inverseOf` /
  `summaryOf`; `SpecClass::isCodeSpecsProjection()`; a string → string
  argument keeps the meta's order as `SpecStringPairs`). The place and filter
  grammar (`spec_place.hpp` / `.cpp`): `SpecPlace`, `SpecPlaceFilter` with `|`
  alternatives, `SpecPlaceResolution`, `SpecPlaceError` with the
  `kSpecPlaceProblem*` and `kSpecPlaceKind*` constants (`resolve` throws,
  `tryResolve` answers unset), `specSameAsBindings`, `specSectionPositions`.
  The typed inline marks: `somTypedReading` / `somIsTypedField`; the typed
  parsers and the instance tier read a typed value, a reference or the
  `@OneOf` discriminator under review as its old value; a marked headline is a
  review value under `kSpecHeadlineField` (listed, part of the revision,
  decided), and a comment or question block in a headline is refused.
  `countOf` reads its targets as `SpecPlaceFilter`s (`X.f=a|b`). The
  validator's eleven link codes (`derivedLookupMiss` … `linkValuePending`,
  `unmarkable`; `specValidationCodeIndex`) and `specDerivedNumbers`. The link
  checks (`spec_links_validator.hpp` / `.cpp`): `validateLinks`,
  `SpecLinkValidator` with its value readers and the `SpecLinkFix` each
  finding carries (an `addRow`'s values and a derived list's tuple places in
  their write order: `orderedValueKeys()` / `orderedTupleKeys()`),
  `specExpandPattern`, `specResolvePlaceAt`, `specResolveLinkPlace`,
  `specLinkIds`, `specLinkFieldOf`. The conformance runner replays
  `link_reader_cases.json` (with LR1–LR4 and CO1–CO2),
  `link_validation_cases.json` and the `typedCases` of
  `inline_mark_cases.json` / `change_mark_cases.json`
  (`tests/conformance_links.hpp`; 3860 → 4143 checks);
  `tests/spec_place_test.cpp` and `tests/spec_links_validator_test.cpp` hold
  the errors, defaults, meta order, fixes, derived numbers and the headline
  field. Findings, messages, fixes (with their write order) and derived
  numbers agree with the C and Go runtimes on all 23 link-validation cases,
  reviewed and proposed.

- **The merge back of a stripped rendition** (`spec_document_merge.hpp`, SOM
  §11.10): `mergeStrippedValue(o, b, e, pieces)` puts the pieces one value's
  strip removed back into its edited text — between unchanged neighbours where
  they were, after an edited run as a placed piece (`SpecStripMergePlaced`),
  else a conflict (`SpecStripMergeConflict`: `crossesBoundary`,
  `sentenceRemoved`, `stripTextEdited`, `unplaceable`, `notation`,
  `annotations`) — and answers a `SpecStripValueMerge`.
  `SpecStripMerge::merge(original, edited, extra)` merges an edited readable
  rendition onto its document: the switches from the readable header (or
  given beside it, and then agreeing with it), a stale original (another
  `currentRevision`, or a `base` given) merged three ways from the base given
  or loaded for the header's commit (`loadBase`, e.g. through
  `SpecStripMerge::gitShowFile`), structural edits refused
  (`SpecStripMergeRefusal`: sections added, removed or moved, list items,
  `codeSpec`, `units`, rejected blocks, a stale original without a base, a
  base that does not strip), and the result checked to change only the merged
  values, to strip back to the edited text and to add no finding.
  `SpecStripMergeResult` carries the merged document, the merged values
  (`SpecStripMergedValue`), `exitCode()` and `report()`;
  `specStripMergeLabel` names a value in it. `annotationIssuesText` lists the
  malformed review annotations of one value. The strip shares its diff, mark
  finder, value references and tier findings with the merge through
  `src/spec_document_strip_internal.hpp`. The conformance runner reads
  `strip_merge_cases.json` (`valueCases` 23, `documentCases` 20).

- **The strip of a document** (`spec_document_strip.hpp`, SOM §11.10):
  `SpecDocumentStrip::strip(document, options, extra)` strips every value —
  content, form-field values and stored headlines — into a copy. Given a model
  (`SpecDocumentStripOptions`) it applies the emptying rule (a value whose
  strip would add an instance or schema finding is stripped with the keeping
  options instead, or left as it was, `SpecStripKept`), removes the list items
  left with nothing (`removedItems`), numbers the appendix through the
  rendition (each `SpecAppendixEntry` with its `value`, a
  `SpecStripValueRef`), renders the readable rendition with the appendix
  *Notes* after `<!-- readable-appendix -->` (with links back under
  `appendixReferences`) and checks that it reads back and adds no finding
  (`SpecStripFinding`). `SpecStripResult` carries the stripped document, the
  changed values (`SpecStrippedValue`), the counts and `report()`.
  `SpecReviewAnnotations::stripped()` is the strip with `drop: [comments]`,
  headlines included.

- **The readable header and styled-div headings** (SOM §11.1, §11.2):
  `SpecReadableHeader::format` / `parse` write and read
  `<!-- readable: drop=…; unmark=…; appendix=…; appendix-references;
  headings=divs; of=<file>@<revision>; commit=<sha>[+dirty] -->`
  (`SpecReadableSource`). `markdownExportRootWithOptions` writes it after the
  docspec line and, with `headingDivs`, every section deeper than level six as
  a `<div class="heading<N>" …>` line, its title HTML-escaped; a value line
  shaped like such a div is escaped `\<div …`. The parser skips the readable
  header before the root heading (`SpecMarkdownResult::readableHeader`), reads
  no further than the appendix marker after one, and reads styled-div
  headings; the DocSpecs validator skips the appendix too. The conformance
  runner reads `headerCases` and `documentCases` of `strip_cases.json` and runs
  the three `readingView` import cases of the readable header and the
  styled-div headings.

- **The strip of a value** (`spec_document_strip.hpp`, SOM §11.10):
  `stripNotationText(value, options)` drops, unmarks or moves to an appendix
  the secondary prose of the kinds `SpecStripOptions` names (`provenance`,
  `trace`, `editorial`, `aside`, `linked`, `derived`, `comments`;
  `SpecStripOptions::fromNames` reads the user's lists and throws
  `SpecStripUsageError`), then the whitespace the removals leave. The result
  (`SpecStripTextResult`) carries the counts per kind, `marksDropped`, the
  appendix entries (`SpecAppendixEntry`) and every removed piece with its
  UTF-16 anchor and origin (`SpecStripPiece`); a value with a notation error
  is refused unchanged. `countAnnotationsText` counts the review annotations
  `stripAnnotationsText` removes. The conformance runner reads `cases` and
  `usageCases` of `strip_cases.json`.

- **Rejected blocks kept for review** (SOM §11.7, DocSpecs RN-11): the parse
  result carries `keptContent`, and an apply that accepts rejections
  (`applyMarkdownResult(result, true)`, which `SpecDocument::fromMarkdown`
  uses) keeps each rejected block as a
  `::: {.rejected reason=… line=… label=…}` div in the text of the section it
  stood in, else its parent, at its place: an unknown section (nested unknown
  sections in order), a row naming no field (with `field` when it is one edit
  from a declared field), a field given twice (with `field` and `kept`, the
  form holding the kept value), a table without its delimiter row, a records
  div or row that does not read, an unclosed records fence (escaped), text
  before the root heading, a child heading under a value leaf. The DocSpecs
  validator reports each kept block as `rejectedBlock`. The conformance runner
  runs the 15 `readingView` cases of `markdown_apply_cases.json`.

- **The Markdown emitter writes the reading view's tables** (SOM §11.4,
  §11.5), as Dart and TypeScript do: form tables `| TomSpecField | Value |`
  between `Field:` paragraphs, record tables in a `::: {.records}` div,
  reference lines in a `::: {.refs}` div (reference ids written as links to
  their section, `[ID](#ID)` or `[ID](<root>.tomspecs.md#ID)`), section tables
  `| Section | TomSpecField | Value |`, and an HTML anchor in every heading,
  qualified below list items and in `@SameAs` copies (SOM §11.2). A value no
  table cell holds (a `multiParagraph` field, several paragraphs, a Markdown
  block, `\|` or `<!--`) stays a `Field:` paragraph; a wrapped one-paragraph
  value is one cell (SOM §11.4 rule 13). The conformance runner emits
  `tables`, is held to `expected.tables.md` and reads `expectTables` of
  `answer_cases.json` and `codespecs_gate_cases.json`.

- **The DocSpecs validator reads the reading view** (DocSpecs specification,
  List Bodies): form tables give a section's fields (a field missing from table
  and paragraphs is `missingRequiredField`, a pattern mismatch points at its
  row), `refs` lines and `records` tables become a list's virtual items
  (counted towards `min-count`, the container passes `max-text-length 0`; a
  record table reads the item type's own form only), section tables give
  children's fields at their rows (`unknownSection` for a row naming no
  child), styled-div headings `<div class="heading7">` count at their level and
  a `heading6` div is content; a heading's own anchor is stripped from its
  title. Two new rules: `kDocSpecsRuleMalformedBlock` and
  `kDocSpecsRuleUnknownField`. The conformance runner runs the 25 `readingView`
  cases of `docspecs_cases.json`.
- **Pattern checks are ECMAScript regular expressions** (`std::regex`), as
  Dart and TypeScript test them: groups, alternation and `{n,m}` work (the
  corpus schema's `^(Yes|No)$`). A pattern `std::regex` refuses falls back to
  the former subset matcher.
- The Markdown codec's layout-line helpers are public
  (`markdownLayoutTableHeader`, `markdownTableRowCells`, …), shared by the
  parser and the validator.

- **The Markdown parser reads the reading view's table layout** (SOM §11.4,
  §11.5): form tables `| TomSpecField | Value |` (a code span holding `\|`,
  reference links read as their link texts, prose before and after a table as
  the form's preamble, slot markers before a table), `records` divs (an `Id`
  column, an optional `Title` column, `<br>` titles), `refs` divs (reference
  lines), section tables `| Section | TomSpecField | Value |`, and heading
  anchors `<a id="ID">` equal to the id or its qualified form (removed from the
  title). The older `Field:` layout reads as before.
- **Two new rejection reasons**: `kSpecMarkdownRejectUnknownField` (a row or a
  records column naming no field) and `kSpecMarkdownRejectMalformedBlock` (a
  table without its delimiter row or with a row of another cell count, a field
  given twice — the first kept —, a malformed or unclosed `refs` / `records`
  div). The conformance runner runs the 28 `readingView` import cases and lands
  `expected.tables.md` into the document `expected.tomspecs.md` lands.
- The emitter writes a value line shaped like a layout table header with one
  escape space, which the parser removes, so a value never reads as a table.

- **The reading notation's scanner** (`spec_notation.hpp`, DocSpecs
  specification, Reading Notation RN-1 to RN-13): `scanNotation(text,
  tomSpecs)` returns a value's fenced divs, bracketed spans and citation shapes
  with kind, classes, id, attributes, UTF-16 offsets, lines and nesting
  (`NotationScan`, `NotationElement`), and its findings (`NotationFinding`,
  `NotationFindingCode`, `notationSeverity`); `registeredNotationKinds` lists
  the registered kinds. The port of Dart's `spec_notation.dart`; the
  conformance runner reads both tables of `notation_cases.json`.
- **The DocSpecs validator reports the notation's nine rules**
  (`unclosedDiv`, `strayClosingFence`, `unclosedSpan`, `divWithoutKind`,
  `unknownKind`, `markAcrossNotation`, `annotationInsideDiv`,
  `divInsideAnnotation`, `rejectedBlock`), one scan per section body.
  `DocSpecsValidator(schema, tomSpecs)`: for a TomSpecs rendition each form
  field's value is scanned apart, and a div without a class and an unregistered
  kind are reported too; `validateSpecDocument` validates in that mode, as Dart
  does.
- **`multiParagraph` on the form-field meta** (`Field.multiParagraph`): read
  from `spec_model.meta.json` into `FormFieldSpec` and `SomFormFieldMeta`,
  written by the bridge and by the generated `tom_som_cpp_v0` tree, and
  compared, with `code`, by `somMetaNodeDiff` (`tests/spec_meta_diff_test.cpp`).

- **Section order and unique id paths in the DocSpecs validator** (SOM §14,
  the DocSpecs specification's Validation Rules 3 and 5): two new rules,
  `sectionOutOfOrder` (the root's children follow `document: sections:`; a
  slot declared `position: any`, new on the schema's document sections, stands
  anywhere, and any other `position` is refused at load) and `duplicateIdPath`
  (a section whose id repeats an earlier sibling's; the same id under two
  parents is valid). The conformance corpus covers both.

- SOM documents are named `*.tomspecs.yaml` / `*.tomspecs.md`: the YAML encoder's
  header line names `*.tomspecs.yaml`, and the impact walk discovers
  `*.tomspecs.yaml` documents in a spec root's `phase*` folders.
- `spec_impact_walk.hpp`: the impact walk of the `tom_specs` change mode —
  `specImpactWalk`, `specImpactLevel`, `specImpactDocumentFiles`,
  `specImpactWalkMarkdown` (`impact_walk_cases.json`). The routing verdict is
  shared with the extractor as the free functions `codeSpecsClassRouting` /
  `codeSpecsFieldRouting`.
- `kSpecValidationAllCodes`: every `kSpecValidationCode*` constant, in
  declaration order — the enumerable vocabulary Dart has from its enum, as
  `kDocSpecsAllRules` is for the §14 rules.
  `tests/spec_validation_all_codes_test.cpp` reads the constants and fails when
  a code is missing from the list.
- `markdown` is a standard emitter (`kSpecStandardEmitters`: `openapi`, `jsonschema`,
  `icu`, `asyncapi`, `markdown`): a generation unit may name it, and the
  validator no longer reports it as unknown. It is the IR's Markdown rendering
  (`tomspecs :ir-emit --standard markdown`, DocSpecs `irspecs-md/1.0`).
- The typed review pass (SOM §12.5), as TS and Dart read it:
  `specYamlTypedReview(review)` reads the parsed `review:` pass typed by the
  YAML 1.2 core schema (null, bool, int, float, string, flow collections);
  `specYamlReviewScalar` and `specYamlFormatYamlFloat` print a typed value and a
  float as the writer does (TS `reviewScalar` / `formatYamlFloat`);
  `specYamlWriteTypedReviewPass` writes a typed pass back. The shared
  `yaml_review_cases.json` `typedReview` case checks the reading in all nine
  runtimes.
- `som::SomScalar`: one item of a scalar list, `value()` / `setValue()` on the
  item's own path, as TS and Dart `SomScalar`.
- `SpecReflection::roots()`, `classes()` (the meta-data's order, from the new
  `SpecModel::classesInOrder()`), `classNamed()`, `fieldsOf()`,
  `annotationsOf()`, `fieldAnnotations()`; `SpecModel::modelVersionString()`.
- `SpecSerializationOrder::orderKey(path)` public (TS `orderKey`).
- `systemReviewTime(std::time_t now)` beside `systemReviewTime()` (TS
  `systemReviewTime(now?)`); `extractAnswers` takes `const SpecDocument&`.
- Declared in the headers: `specYamlKey`, `specYamlWriteHeader`
  (`spec_document_yaml.hpp`), `markdownCodeSpecOf` / `markdownUnitsOf`
  (`spec_document_markdown.hpp`; were file-internal `codeSpecOf` / `unitsOf`).
- Docs: the README names `encodeYaml` / `decodeYaml` and `markdownExportRoot` /
  `markdownParse` instead of the absent `SpecDocumentYaml` /
  `SpecDocumentMarkdown` types; `doc/generic_access.md` names
  `validateDocument` instead of an absent `SpecValidator`.
- `tests/public_accessors_test.cpp` (35 checks) covers the above.

- Typed values follow the canonical TypeScript reading (tspubnondart20): `somParseInt` / `somParseDouble` / `somParseNum` trim the text and refuse NaN, Infinity, hex, digit separators and literals overflowing to infinity (`1e400`); `somFormatDouble` lays out 1e3 as `1000.0`.
- `SomList::addWithId` and `addContentWithId` on a list without a
  `@SectionIdPattern` ignore the id and append plainly, as TS and Dart do; they
  used to store it.

## 1.12.0

- `mergeReviews`: the question proposing a guest reviewer offers three answers —
  (a) yes, from now on (recommended), (b) yes, the next round only, (c) no
  (SOM §11.9.9), as in the eight other runtimes and the review-merge corpus.
- Moves in lockstep with `tom_specs_model` 1.12.0 (an entity's datasource,
  schema and tenancy in `DAENT-IDEN`; `TDIP` routed to dataAccess as well).

## 1.11.0

- The generation units carry the standard emitters they ship
  (`SpecGenerationUnit::emitters`, `kSpecStandardEmitters`), and validation
  phase 8 reports `unitEmitterUnknown` for an emitter that is none of
  `openapi`, `jsonschema`, `icu`, `asyncapi`, as in `tom_som_dart_runtime`
  1.11.0.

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
  `unitsPaths()`; `SomNode::units()` / `setUnits()`. The heading comment
  carries it after `codeSpec` (`units="a,b"`), the YAML node a `units:` key
  after `codeSpec:`, the snapshot a `units` key after `codeSpecs`; Markdown
  apply, list moves, prefix purge, assembly and review merge carry it as they
  carry `codeSpec`.
- Validation phase 8 (generation units): `unknownUnit`, `unitsUnrouted`,
  `duplicateUnitId`, `unitBuildsNothing`, `unitAreaMalformed`. The register is
  recognised by `@NoArtifact(generation)` with the form field `unitId` (a
  mapping by `area`), never by class name.
- CodeSpecs extract entries carry `units`, the nearest stored units at the
  entry's section or above: `units: [..]` after `routingNote` in the YAML, a
  `- units:` line after the routed-by line in the Markdown, each only when
  set; the reader reads it back. `formatVersion` stays 3.
- The `codeSpec` heading key is read as its pattern reads it: a quote that is
  never closed is a bare value (it used to give no value).

## 1.8.1

- No change of structure: the chain moves with `tom_som_dart_runtime` 1.8.1
  (the Dart-only process-check library `spec_checks.dart`). This runtime is
  unchanged.

## 1.8.0

- The YAML encoder decides plain scalars by an explicit rule (SOM §12.5), a
  port of the Dart reference: `isPlainYamlScalar` (public) is the decision, and a non-text
  value is written plain exactly when it holds — no more re-parse with this
  port's own lenient YAML reader, which let through plain scalars standard YAML
  rejects (`a: b`, a leading backtick, a space followed by `#`). The rule: no control character
  (tested on decoded UTF-8 code points), no space at either end, no leading
  indicator (`-` only alone or before a space), no `---` / `...` start, no
  a colon followed by a space or a space followed by `#`, no trailing `:`, no YAML 1.1 boolean word or sexagesimal
  number, and a core-schema null/bool/number only in its canonical print
  (`true`, `false`, integers up to 15 digits but not `-0`, fractions up to 15
  significant digits without trailing zero, exponent or a value below
  0.000001, not `-0.0`). Every runtime now writes the same bytes; the corpus
  case "plain scalars follow the YAML 1.2 rule" pins it.
- Question and team-answer change times (SOM §11.9.2, §11.9.10), a port of
  the Dart reference: a question header may carry its time,
  `**❓ <ID> (<time>) — <topic>:**` (a parenthesis without a change time is a
  malformed header), and `**Answer (<time>):**` is the team answer with its
  time. Listings report `changedAt` (header) and the new `answerChangedAt` on
  questions; `toJson()` writes each only when set. `formatQuestionBlock` takes
  an optional `changedAt`; `insertQuestion` and `insertQuestionAfterComment`
  take an optional `at` and write the time (from `at` or the clock), as does
  `setAnswer` without an `author`; reopening writes `**Answer:**` without one.
  New `reviewTeamAnswerTimes`; merging carries a copy's team-answer time into
  the member's individual answer.

## 1.7.4

- Change times (SOM §11.9.10), a port of the Dart reference: comment headers,
  attribution tokens and individual answers carry the time of their last
  change next to the author (`(Alexis, 2026-11-07T14:05+01:00)`,
  `{@alice 2026-11-07T14:05+01:00}`,
  `**Answer (alice, 2026-11-07T14:05+01:00):**`). `insertComment`,
  `editComment`, `commentChange`, `editMarkComment`, `setMarked`,
  `markAgainst` and `setAnswer` (with an author) write it, from `at` or the
  new `clock` (`SpecReviewAnnotations::Clock`) given at construction;
  `setMarked` keeps the token of a mark it writes again unchanged, and
  `setMarked` / `markAgainst` take an `author`. `changedAt` on
  `SpecReviewAnnotation`, `SpecMarkEntry` and `SpecIndividualAnswer`;
  `mergeReviews` carries a copy's times over. New: `som::normalizeReviewTime`,
  `som::isReviewTime`, `som::systemReviewTime`.
- Edge spaces after punctuation (SOM §11.9.3), a port of the Dart reference:
  whitespace written inside a change mark beside the text a decision keeps is
  kept as one space after `.,;:!?)]}` and before a word or `(` / `[`, so
  accepting `sentence.{++ Next sentence.++}` gives `sentence. Next sentence.`
  rather than `sentence.Next sentence.`. A mark written without it stays
  joined.

## 1.7.3

- No change. The chain moves with `tom_specs_model` 1.7.3, whose shipped
  tests are corrected.

## 1.7.2

- Comments on changes (SOM §11.9.3), a port of the Dart reference: a comment
  mark that starts with a quote of the change before it
  (`{~~ 30 ~> 15 ~~}{>> [~~ 30 ~> 15 ~~] why? <<}`) is that change's comment.
  `listMarks()` reports `quotedChange` (`SpecQuotedChange`), `commentId` and
  `changeId`; deciding the change leaves the comment with the outcome in its
  quote; accept all / reject all leave change comments and remove all removes
  them; `setMarked` keeps them. New: `SpecReviewAnnotations::commentChange`,
  `SpecReviewAnnotations::editMarkComment`, `som::decideAllMarksText`. A
  malformed quote is an `annotationMalformed` finding.

## 1.6.2 – 1.7.1

- Team reviews (SOM §11.9.8), a port of the TypeScript reference:
  `SpecReviewAnnotations` reads attribution tokens after marks (`authors` and
  `votes`, `SpecMarkVote`, in `list()` and `listMarks()`; the token goes with
  its mark on every decision), individual answers (`answers`,
  `SpecIndividualAnswer`; the question's text ends before them), conflict
  blocks (`SpecReviewAnnotationKind::Conflict`, `SpecConflictAlternative`,
  `decisionLetter()`; `paragraphs()` marks them) and `open:` answers and
  decisions (`unresolved()`). `counts()` adds `unresolvedQuestions`,
  `conflicts` and `openConflicts`. `setAnswer(id, answer, author)` writes a
  member's individual answer by the grouping rules. `removeAllAnnotations()`
  applies every decided conflict (`SpecMarkReport::conflicts`,
  `SpecConflictOutcome`) and throws while one is open, unresolved or
  malformed. `validate()` reports the team findings. The JSON forms take
  `toJson(bool team)` for the members the team cases pin. New:
  `som::formatConflictBlock`, `som::isReviewMemberId`. `extractAnswers` skips
  conflict blocks. Conformance: `team_annotation_cases.json`.

- Merging reviewed copies (SOM §11.9.9), a new module `spec_review_merge`
  ported from the TypeScript reference: `som::mergeReviews(model, base,
  copies, options)` merges a `SpecDocument` (by model path, list items by
  section id; added items, structural conflicts and the draft revision entry
  included) and `som::mergeReviews(base, copies, options)` a plain annotated
  Markdown string (by heading path); both return `SpecReviewMergeResult`
  (`merged`, `report`: `SpecReviewMergeReport`). A copy that does not fit the
  base throws `SpecReviewMergeError`. Conformance: `review_merge_cases.json`.

- Listing a value's paragraphs (SOM §11.9.1, annot8), a port of the Dart
  reference: `SpecReviewAnnotations::paragraphs(path, field)` returns
  `SpecParagraph`s (`index`, `startLine`, `endLine`, `text`, and the
  `annotation` kind when the paragraph opens an annotation block;
  `toJson`). The index is exactly what `afterParagraph` of the inserts
  takes; a value the document does not hold throws
  `SpecReviewAnnotationError`. Conformance: the `paragraphs` op of
  `annotation_cases.json`.

- Question options (SOM §11.9.2, annot7), in `spec_review_annotations`, a
  port of the Dart reference: a listed question carries its `options`
  (`SpecQuestionOption`: `letter`, `text` with continuation lines joined,
  `bold`) and its `recommended` letter (the bold option, else the option that
  says "recommended", else the letter of a `*Recommendation:*` line);
  `SpecReviewAnnotation::answerLetter()` reads the `(b)` / `**(b)**` an answer
  starts with. The question JSON gains `options`, `recommended` and
  `answerLetter`. `SpecQuestionDraft::recommended` makes
  `formatQuestionBlock` write that option bold, `- **(b)** …`.

- Extracting answers for a step folder (SOM §11.9.7, annot6), a new module
  `spec_answers` ported from the Dart reference: `som::extractAnswers(model,
  doc, label, path)` returns a `SpecAnswerExtract` (`label`, `qualifier`,
  `SpecAnswerEntry` entries with kind, id, section-id chain and rendition line,
  in rendition order; `counts()` gives a `SpecAnswerCounts`), and
  `som::renderAnswers(extracts, options)` writes the `answers.md` text
  (`SpecAnswerRenderOptions`: `includeOpen`, `includeMarks`, `title`). The
  conformance harness runs `answer_cases.json`. Guide:
  `doc/review_annotations.md`, "Extracting answers for a step folder".

- Writing changes as inline marks (SOM §11.9.3, annot5), in
  `spec_review_annotations`, a port of the Dart reference:
  `som::markChangeText(old, new)` diffs by line, then by word, merging changes
  at most two words apart, so accepting all marks gives `new` and rejecting
  all gives `old`; words are never split and code is never marked. It returns
  a `SpecMarkedChange` (`text`, `exact`, `toJson()`).
  `SpecReviewAnnotations::setMarked` (a second edit updates its mark) and
  `markAgainst` (against an earlier version) apply it to a value. The
  conformance harness runs `change_mark_cases.json`. Guide:
  `doc/review_annotations.md`, "Writing changes as marks".

- Inline-mark review (SOM §11.9.3, annot4), in `spec_review_annotations`, a
  port of the Dart reference. `SpecReviewAnnotations` gains `revision()`
  (FNV-1a 64-bit, 16 hex digits), `listMarks(path)` (`SpecMarkEntry`, ids
  `M-<n>`), `decideMarks(decisions, revision)` (throws
  `SpecReviewAnnotationError` on a stale revision or an unknown id),
  `acceptAllMarks(path)`, `rejectAllMarks(path)` and `removeAllAnnotations()`;
  the free function `applyInlineMarksText(text, accept)` works on one value.
  New `enum class SpecMarkDecision` (`specMarkDecisionName`,
  `specMarkDecisionFromName`); every operation returns a `SpecMarkReport` of
  `SpecMarkOutcome`s and `SpecMarkIssue`s (`unclosed`, `nested`, `noArrow`),
  each with `toJson()`. Accepting or rejecting a mark (also `applyMark`) now
  follows the full whitespace rules: tabs count as spaces, `]` and `}` join
  the punctuation set, and a mark that was a whole line takes its line with
  it. The conformance harness runs `inline_mark_cases.json`. Guide:
  `doc/review_annotations.md`, "Reviewing inline marks".

- Review annotations (SOM §11.9, annot2). New module `spec_review_annotations`
  (`include/spec_review_annotations.hpp`, in the umbrella header), a port of
  the Dart `spec_review_annotations.dart`: `som::SpecReviewAnnotations` lists
  comment blocks, question blocks and CriticMarkup inline marks in document
  order (`list()` → `SpecReviewAnnotation`, `toJson()`), counts them
  (`SpecReviewAnnotationCounts`), hands out comment ids (`nextCommentId`,
  `assignCommentIds`), inserts comments and questions (`insertComment`,
  `insertQuestion`, `insertQuestionAfterComment`, with `SpecQuestionDraft`),
  answers and edits them (`setAnswer`, `editComment`), removes them
  (`resolve`), accepts or rejects marks (`applyMark`) and strips a copy
  (`stripped`, `stripAnnotationsText`). Enums `SpecReviewAnnotationKind` and
  `SpecMarkKind`; a missing comment, question, paragraph or mark throws
  `SpecReviewAnnotationError` and changes nothing. Positions are 0-based line
  numbers within a value. Three new validation codes after
  `multipleReferences`: `kSpecValidationCodeAnnotationMisplaced`
  (`"annotationMisplaced"`), `kSpecValidationCodeAnnotationMalformed`
  (`"annotationMalformed"`) and `kSpecValidationCodeDuplicateAnnotationId`
  (`"duplicateAnnotationId"`), reported by `validateDocument` as its last
  group (`validateReviewAnnotations`), stable-sorted by path. The conformance
  harness runs `annotation_cases.json`; the four new validation cases pin the
  codes. Guide: `doc/review_annotations.md`.

- Single-reference check (uamtc17). `FormFieldSpec` gains `multiple` (bool, read from the meta's `formFields[].multiple`, absent = false). New validation code
  `kSpecValidationCodeMultipleReferences` (`"multipleReferences"`), after `missingRequiredField`. In the
  reference phase of `validate_document`, a `refersTo` field not marked
  `multiple` whose value splits (on `,`, trimmed, empty parts dropped) into
  more than one id reports one `multipleReferences` at the form path, before
  the registry-scope test; every id is still resolved, so dangling ones still
  report `danglingReference`. Pinned by the `multipleReferencesInSingleField`
  and `everyDanglingIdOfAList` validation cases.

- Required form fields (uamtc16). New validation code `kSpecValidationCodeMissingRequiredField`
  (`"missingRequiredField"`), after `derivedValueMismatch`. In the form phase
  of `validate_document`, every form path that resolves to a form reports, in
  declared order, each model field marked `required` whose stored value is
  absent or empty after trimming, at the form path. It runs on every form the
  document holds (class-level `content` forms and member forms, in list items
  or not). Pinned by the `requiredFieldsFilled`,
  `missingRequiredFieldInListItemForms` and `missingRequiredFieldInMemberForm`
  validation cases and the extended `unknownFormField` case; the conformance
  model's class count is now 15 (`RequiredEntry`).

- Derived values (uamtc10). `FormFieldSpec` gains `productOf` (read from the
  meta's `formFields[].productOf`; empty when absent) and `rankOf`
  (`std::optional<std::string>`, from `rankOf`). `validateDocument` gains
  phase 7, after the count check: a `productOf` field must hold the product of
  its operands (`name` of the same form or `FORMSID.name` of the sibling form;
  an enum operand counts as its 1-based position), held to the precision the
  value is written in; a `rankOf` field must rank the instances of its form 1
  to n, each once, highest score first. Either is reported as
  `kSpecValidationCodeDerivedValueMismatch` (`"derivedValueMismatch"`) at the
  form path; the phase's findings are stable-sorted by path. Such fields are
  no longer reported as `valueTypeMismatch`. A `countOf` target written `./X`
  (or `./X.f=v`) now counts only the entries beneath the section holding the
  form. Pinned by the `derivedValuesMatch`, `productMismatch`,
  `rankOutOfOrder`, `rankDuplicate` and `scopedCountMismatch` validation cases.

- Exact markdown round trip (SOM §11.3, §11.6, §11.7, §12.4): a section's body
  region writes a slot marker `<!-- slot: <rel> -->` before text the parser
  would otherwise bind elsewhere — text after anything already written, text
  of a slot that is not the region's default target, a form preamble that is
  not the default target, and a form whose labels another form of the region
  shares — and the parser sends the text after a marker to the named slot (a
  content slot, a form preamble, or `.` for the owner), ending any open field;
  a marker naming no slot is plain text. In a region with any form slot every
  label-shaped text line is written with one leading escape space and read
  back without it. A stored headline's line breaks are written as `<br>` in
  the heading title and read back as `\n`. Blank lines inside a value are no
  longer collapsed, neither by the markdown emitter nor by the YAML encoder
  (`specYamlDedupEmptyLines` stays as a helper); the YAML round-trip test now
  asserts preservation (`rt.emptyLinesKept`).
- `SpecDocument::hasValuesUnder` answers from a lazily built prefix index (every
  stored key plus each of its prefixes ending before a `/` or a `-`) instead of
  scanning every key of the five stores per call; every mutator drops the
  index, and a copied or moved document never carries one along. Results are
  unchanged; rendering, validating or querying a large document is no longer
  quadratic. Pinned by `tests/has_values_under_index_test.cpp`.

## 1.6.1

- Code fields (SOM §11.4 rule 8): a form field whose meta carries `code: true`
  (`FormFieldSpec::code`, `SomFormFieldMeta::code`) is written as an inline
  code span when its value is on one line — delimited by one backtick more than
  the longest run inside it, padded with a space when the value begins or ends
  with a backtick or a space — and the markdown import unwraps the span again,
  on both the id-bearing form path and the transparent form-slot path. A value
  written without a span is kept as written; a multi-line value keeps the plain
  rendering. The generated facade meta passes the flag as the trailing
  `SomFormFieldMeta` member. Pinned by the regenerated corpus (`expected.md`,
  the new `Demo.details.pattern` and `Card.content.selector` fields, and two new
  `markdown_import_cases.json` cases).

## 1.5.0

- Released in lockstep with `tom_specs_model` 1.5.0. Two changes break a caller: the YAML decode's `review` is null when the file has no `review:` key (check for null where it was read as a map), and the model renames two section ids (see `tom_specs_model` 1.5.0).

- The CodeSpecs gate record carries Stage B's gap lines: an `insufficient` entry may hold `gaps:`, each a `CodeSpecsGateGap` with `sectionId`, `required` and `carrier` (`<section-id>.<field>`) and its `codespecs_prompt.md` §6.3 `line`. The reader refuses gaps on any other verdict, an unknown key in a gap, an empty field and a malformed carrier; the writer puts `gaps:` after `resolution`. Additive, so `formatVersion` stays 1. Pinned by new `codespecs_record_cases.json` cases.
- Markdown import stores a pattern-list item's heading id even when it equals the positional pattern default (`UCE-USER-1`), so the id survives a later move or insert and a document's `.md` imports to the same memory as its `.yaml` (SOM §11.5). A pattern-less list's `<member>-<n>` id stays positional. Pinned by the regenerated corpus (`state.json`, `expected.docspecs.yaml`) and each v0 package's Meridian import test.
- `CodeSpecsExtractor` refuses a root that is a generation projection (D13, `CGP`) with a `CodeSpecsExtractError` naming the root, instead of answering every area with an empty extract (`codespecs_prompt.md` §5). New `SpecModel::isGenerationInput` answers that from the root class's `@CodeSpecsProjection` marker, never from a type name. Pinned by two new `codespecs_extract_cases.json` root cases.
- DocSpecs findings carry their document path (SOM §14): `markdownExportRootWithMap` / `documentToMarkdownWithMap` / `SpecDocument::toMarkdownWithMap` return a `SpecMarkdownRendition` (markdown identical to the plain export, plus a 1-based heading line → document path map with `pathAtLine`), and the new `validateSpecDocument` (`spec_schema_validation.hpp`) renders, validates and fills each violation's `path`; conformance replays `docspecs_path_cases.json`.
- A typed field (`int` / `double` / `num` / `bool`, nullable too) holding non-empty text its type cannot read (SOM §9): `SpecEditor::setValue` / `setFormValue` refuse such a string (`std::invalid_argument`), `SpecEditor::value` / `formValue` now throw `std::invalid_argument` on such stored text instead of returning null, and `validateDocument` reports the new `valueTypeMismatch` (`kSpecValidationCodeValueTypeMismatch`) for a scalar leaf and for a non-enum, non-`countOf` form field; new helpers `somScalarBase` / `somTypedTextReadable`.
- `encodeYaml`: a document with no values encodes as `document:` + `<root key>: {}` (indented two spaces), keeping the root key (the file's only record of its document root), never `document: {}`; decode still accepts `document: {}` (SOM §12.3 rule 4).
- Query engine (`SpecQueryEngine::sectionIdOf`): a list item (`listItemComplex` / `listItemScalar`) is known by its own effective section id — stored id, else the list's `@SectionIdPattern` with its 1-based position, else `<member>-<position>` — for `sectionIdExact` / `sectionIdPrefix` and the projected `sectionId`; other nodes keep the model `@SectionId` (llm_and_d4rt_tools.md §6).
- `decodeYaml`: `SpecYamlContents::review` is `nullptr` when the file has no `review:` key and a (possibly empty) YAML_MAP when it has one (a bare `review:` included), so a document without a review pass round-trips without gaining `review: {}` (SOM §12.1).
- Markdown import (`MdParser::finalizeBodySlots`): prose under a heading whose owner has no content slot but has form slots (a class-level `@Form` on `content`) is that form's preamble (SOM §11.6) — bound to the `content` form slot, else the first, with a label-shaped line's escape space stripped — instead of landing on the owner's own path (kindMismatch).
- `CodeSpecsAreaCatalog::fromJson` (via `CodeSpecsSlice`/`CodeSpecsStep`/`CodeSpecsArea::fromJson`) throws `std::invalid_argument` naming the row when a slice/step lacks a numeric `number`/`slice` or an area a non-empty `code`/`part`, as Dart does, instead of reading 0 / empty.
- Review-pass scalars are typed by the YAML 1.2 core schema (SOM §12.5): an
  integer beyond 64 bits (decimal, `0o`, `0x`) is a float rather than
  saturated, a float must match the core-schema spelling, an empty value is
  null, and non-finite floats are written `.nan` / `.inf` / `-.inf`.

## 1.4.1

- No change of its own: released in lockstep with `tom_specs_model` 1.4.1.

## 1.4.0

- Moving a list item (vsctsa44). `SpecDocument::moveListItem(model,
  itemPath, toIndex, toList)` moves the item to an index of its own list or,
  given `toList`, of another list of the same element class. A path is a
  position, the section id is the identity: every affected list is renumbered
  to `<list>-1..n` (seq = n, an emptied list dropped), every store key at or
  under an old item path — content, forms, headlines, codeSpecs, item ids,
  list keys and items, seq keys — is re-keyed to the new path, and an
  anonymous item whose positional id changes stores its old one (the moved
  item is not pinned when it crosses lists). Refusals change nothing:
  `std::invalid_argument` (not a live item, not a model list, another element
  class, a stored id not fitting the destination's `@SectionIdPattern`),
  `SomSectionIdError` (collision: the stored id is taken in the destination)
  or `std::out_of_range`. The result, `SpecListItemMove` (`path`, `renamed`,
  `pinnedIds` as ordered `SpecPathPairs`), feeds `specYamlRekeyReview`, which
  returns a review map re-keyed the same way, and `specRekeyPath`. The
  conformance runner checks every case of `list_move_cases.json`
  (`listMove[...]`).

- Stated counts (vsctsa43). `FormFieldSpec::countOf` (read from the meta's
  `formFields[].countOf`; empty when absent) names the entries a form field's
  value counts — `X` for every list item whose element class carries
  `@SectionId(X)`, `X.f=v` for those whose own form holds `v` in form field
  `f`. `validateDocument` gains phase 6, after the reference check: a
  non-empty value that is not a whole number, or not the summed count, is
  reported as `kSpecValidationCodeCountMismatch` (`"countMismatch"`) at the
  form path, with the Dart reference's messages; a field with any target
  outside the document's registry scope is skipped. The conformance runner
  checks the `countMatches` / `countMismatch` validation cases.

- Assembling one document from fragments written in parallel
  (`spec_document_assembly.hpp`). `SpecDocument::assemble` (and the free
  `assembleSpecDocuments`) takes `SpecAssemblyFragments`, an ordered
  `std::vector` of name/document pairs, and returns a `SpecDocumentAssembly` —
  the assembled `document` or, when any place is written by two or more
  fragments, `std::nullopt` and every `SpecAssemblyOverlap` (`store`, `path`,
  `field` for forms, `fragments` in the given order, `message()`). Content,
  headlines and codeSpecs overlap per path, forms per (path, field) — two
  fragments may fill different fields of one form — and lists per list path.
  Overlaps come in store order content, forms, lists, headlines, codeSpecs,
  then path order; `ok()` is true when there are none. The conformance runner
  checks every case of `assembly_cases.json` (`assembly[...]`).

- CodeSpecs: the Stage-A gate (`codespecs_prompt.md` §4, A1–A5) as one
  `CodeSpecsGate` (`spec_codespecs_gate.hpp`). It borrows a model, document,
  catalogue, optional DocSpecs schema and optional root type; `run()` returns
  a `CodeSpecsGateReport` — one `CodeSpecsGateCheckResult` per check (`ran`,
  `notRunReason`, the `CodeSpecsGateFinding`s with `code` / `location` /
  `message`), the extraction run's `extracts` when A3 passed, `passed()`,
  `findings()` and lookup by `CodeSpecsGateCheck`. Every check runs; a check
  that cannot run (no schema, no gate tables, no extraction run) is reported
  not run, with the Dart reference's reason, and fails the gate. A1 renders
  the document to Markdown and validates it with the DocSpecs validator; A2 is
  `validateDocument`; A3 collects every unrouted class of the routing walk (or
  the root-resolution error) before extracting; A4 checks the catalogue's
  required marker arguments against the extracts; A5 checks its carriers
  against the model. `CodeSpecsAreaCatalog::fromJson` reads the optional
  `gate` block: `CodeSpecsFieldRef` (`source()`), `CodeSpecsRequiredArgument`
  (optional `resolvesTo` / `when` + `whenEquals`), `CodeSpecsCarrier`, and the
  catalogue's `requiredArguments`, `carriers` and `hasGateTables`. The
  conformance runner checks every case of `codespecs_gate_cases.json`
  (`codespecsGate[...]`).
- Fix: `specYamlNodeKey` compared a node's `kind` with the kind constants by
  pointer. Two translation units need not share one copy of a string literal,
  and under AddressSanitizer they do not, so a section or complex node lost its
  class section id from its YAML key (`control:` for `CTRL control:`). Kinds
  are compared by content now.

- CodeSpecs: reading Phase-4 output back (`spec_codespecs_records.hpp`).
  `CodeSpecsExtract::fromYaml` / `parseCodeSpecsExtractYaml` parse a
  `<CE-CODE>.extract.yaml` — the inverse of `toYaml`, byte-identical on the
  round trip — refusing an unknown `formatVersion`, a missing `area` /
  `area.code`, a wrongly typed key and a `document.entryCount` that disagrees
  with the entries. The Stage-B gate record: `CodeSpecsGateVerdict`
  (`codeSpecsGateVerdictWord` / `parseCodeSpecsGateVerdict`),
  `CodeSpecsGateEntry`, and `CodeSpecsGateRecord`, whose constructor and
  `fromYaml` admit only the checked shape, with `verdictFor`, `checkAgainst` (a
  catalogue's active areas), `withVerdict` and the byte-stable `toYaml`.
  `CodeSpecsExtractSet::fromFiles` (an ordered vector of name/text pairs) and
  `fromDirectory` scope a run's extracts by its gate record — in scope iff
  `sufficient`, excluded areas kept visible as `CodeSpecsExcludedArea` — with
  `byArea`, `entriesForSection` and `entriesAtPath`. Failures throw
  `CodeSpecsRecordError` carrying the Dart reference's message.
  `codeSpecsYamlString` exposes the extract's string escaper. The conformance
  runner checks every case of `codespecs_record_cases.json`
  (`codespecsRecords.*`).

- CodeSpecs: the area catalogue carries the `codespecs_mapping.md` §4.4.6
  authoring-step table. `CodeSpecsStep` (`number`, `title`, `slice`,
  `placedBy`, `areaCodes`) and `CodeSpecsAreaCatalog::steps`, read from the
  catalogue's `steps` array — absent in an older catalogue, which loads with
  no steps. `CodeSpecsAreaCatalog::stepNumbered(number)` returns the step or
  null; `stepsFor(area)` returns the area's steps in its `authoringSteps`
  order, skipping numbers the catalogue does not carry. The conformance runner
  recomputes `stepCases` from `codespecs_extract_cases.json` (including the
  legacy catalogue with `steps` removed) and compares it with the committed
  table (`codeSpecsExtract.stepCases`).

- DocSpecs: `DocSpecsDocument::replaceSectionBody(text, sectionId, body)`
  returns `text` with the own body of the section whose id is `sectionId`
  replaced: a blank line, `body` without its leading and trailing blank lines,
  a blank line (a single blank line for an empty body); the heading, the
  subsections and every other byte are kept. The region is found by the
  fence-aware parse. Throws `std::invalid_argument` when the id names no
  section or more than one (listing their lines), and when the body holds a
  heading outside a fenced block or leaves a fence open.
  `DocSpecsDocument::allSections()` lists every section depth-first. The
  conformance runner checks it against `docspecs_replace_cases.json`
  (`docspecsReplace[...]`).

- YAML codec: the `review:` pass is written back. `encodeYaml` takes an optional
  `review` (`const YamlValue*`, typically `SpecYamlContents::review.get()`);
  when given, `specYamlWriteReviewPass` appends it after the document pass:
  `review: {}` when empty, else entries sorted by path with JSON-quoted keys,
  each entry's fields sorted by name; null, booleans, numbers and
  identifier-like strings plain, lists as JSON flow, any other string as a
  self-verified block scalar. A decoded plain scalar now carries
  `YamlValue::plain`, so `true`, `null` and numbers keep their YAML type on the
  way back. `specYamlStaleReviewPaths(model, document, review)` lists, sorted,
  the review paths the model no longer resolves or that run through a list item
  the document no longer holds. The conformance runner checks both against
  `yaml_review_cases.json` (`yamlReview[...]`).

- Markdown import: `SpecDocument::applyMarkdownResult(result,
  allowRejections)` applies a parsed import as a full overwrite of the roots
  it covers (SOM §11.7): every value under each root prefix is removed, then
  the parsed content, forms, lists (seq, items, ids), headlines and codeSpecs
  are written; other roots are kept. A result with rejections is refused with
  `std::runtime_error` and nothing changes, unless `allowRejections` is true.
  `SpecDocument::fromMarkdown(text, model)` parses and applies in one call and
  returns a `SpecMarkdownImport` (`document`, `result`, `rejections()`). The
  conformance runner checks both against `markdown_apply_cases.json`, and the
  Markdown-to-memory landing check now goes through `fromMarkdown`.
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

- Generic TomSpecs object-model runtime for idiomatic C++ (C++17, RAII):
  section-path grammar, meta-data model loader, reflection/resolution, sparse
  document, validator, and the YAML/Markdown codecs, plus a hand-rolled JSON
  reader/encoder — built on `std::string` / `std::vector` /
  `std::map<std::string, …>` (byte-ordered, matching the C `SomMap`).
- Zero external dependencies (C++ standard library only); validated against the
  shared language-agnostic conformance corpus.
- Packaged with a `Makefile` that builds a static (`.a`) and a shared (`.so`)
  library, emits a `pkg-config` file (`tom_som_cpp_runtime.pc`) whose `Version`
  tracks the model version, and provides `make install` and `make dist`
  (source tarball) targets.
- The version tracks the TomSpecs model version; the runtime is hand-authored
  and its `Makefile` `VERSION` is realigned by
  `tom_specs_clitool/bin/generate_som.dart`.
