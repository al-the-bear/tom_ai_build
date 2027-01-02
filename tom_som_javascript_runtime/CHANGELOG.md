# Changelog

## Unreleased

- The interface extract takes referenced entries from the other documents
  of the set (tom_specs rcyfin2): `sectionExtract(model, doc, path, {set})`
  looks an id `doc` holds no entry of up in the other documents of `set`
  (in the set's order, the Blueprint last, `doc` itself passed over); each
  document that gives entries becomes a `SpecExtractFragment` (`name`,
  `rootType`, `document`, `referenced`) in `SpecSectionExtract.fragments`,
  and `external` lists only the ids no document holds. Without `set` it
  answers as before. `extractBodyDocuments(text)` splits an extract body at
  each `---` line; the dependency check's body drift reads the body's first
  document only. Both are exported at the package root. The conformance
  runner replays `section_extract_cases.json`;
  `tests/section_extract.test.js` covers the set lookup and the split.

- The YAML reader (`tom_som_runtime/yaml.js` `parse`) reads every line of a
  text or refuses the text, as the TypeScript runtime's does (tom_specs
  yamlstrict1): a line of a mapping without a key and a line left after the
  top-level node (a dedent back past it) throw `YamlSyntaxError` naming the
  1-based line, `line <n> cannot be read: <why>: <the line>`, instead of
  being skipped, so a block scalar ended by an unindented line no longer
  reads as a shorter document that a save would truncate.
  `tests/yaml.test.js` pins the lines (YR-1 to YR-5); the conformance runner
  replays `yaml_reader_cases.json` (`parse` cases on the reader, `decode`
  cases on the document decoder).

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
  (dependency change 1.5, bundled; `deferred` in the canonical JSON after
  `stages`); the release checks refer it into the Blueprint's deferred
  scope (`K_DEFERRED_REGISTRY`, `DFSCP`, exported at the package root), and
  the dependency check counts a deferred item of the Blueprint as a need
  (`depUnneeded`). The logs of the candidates sync, dependency check,
  embedded and release tiers are byte-equal to `dart.log` again.

- The candidates sync (`release/spec_candidates_sync.js`), as the Dart and
  TypeScript runtimes have it (tom_specs 14_rcy4c): `planCandidatesSync`
  over the Solution Blueprint, the product's releases (`SpecRelease`) and a
  todo snapshot (`SpecDepTodo`) with the options `quest`, `product` and
  `blueprintSource`, answering the plan `SpecCandidatesSyncPlan`
  (`candidates-sync-plan/1.0`, `isEmpty`); `candidatesSyncIdStem`,
  `candidatesFileOf` and the plan, candidate-flow, category and
  closed-status constants, all exported at the package root. The
  conformance runner replays every case of `candidates_sync_cases.json`
  (`tests/candidates_sync_case_runner.js`); its log
  `golden/candidates_sync/javascript.log` is byte-equal to `dart.log`. The
  pending-parity list of `tests/som_exports.test.js` is empty.

- The dependency update (`release/spec_dep_update.js`), as the Dart and
  TypeScript runtimes have it (tom_specs 14_rcy4b): `planDependencyUpdate`
  and `applyDependencyUpdate` over a `SpecRelease` and a todo snapshot
  (`SpecDepTodo`) with the options `ownerQuest`, `prmSource`,
  `interfaceBodies`, `providerReleases` and `phaseDates`, answering a
  `SpecDepUpdateResult` (the plan `SpecDepUpdatePlan`, `writeTo`) or a
  `SpecDepUpdateRefusal`; `SpecDepProposalKind`, `depUpdateIdStem` and the
  plan, applied-record, tracking-flow, `on_event` and entry-state constants.
  `specPlanningWrites` stays in the same module, which the round end reads;
  all of them are exported at the package root. The conformance runner
  replays every case of `dep_update_cases.json`
  (`tests/dep_update_case_runner.js`); its log
  `golden/dep_update/javascript.log` is byte-equal to `dart.log`.

- The dependency double check (`release/spec_dep_check.js`), as the Dart
  and TypeScript runtimes have it (tom_specs 14_rcy4): `checkDependencies`
  over a `SpecRelease` and a todo snapshot (`SpecDepTodo`,
  `SpecDepTodoProcess`) with the options `otherReleases`, `excusedEntries`,
  `gate`, `prmFile` and `integrationAt`, answering a `SpecDepCheckResult` of
  `SpecDepCheckFinding`s (`SpecDepCheckCode`); `phaseAfterGate`. Exported at
  the package root. The conformance runner replays every case of
  `dep_check_cases.json` (`tests/dep_check_case_runner.js`); its log
  `golden/dep_check/javascript.log` is byte-equal to `dart.log`.
- The release tools on document sets (`tom_specs_release_cycles.md`), as the
  Dart and TypeScript runtimes have them (tom_specs 14_rcy3): the semantic
  diff (`release/spec_diff.js`, `specDiff`, `specDiffMarkdown`) and the
  version comparison (`release/spec_version_compare.js`,
  `compareSpecVersions`); the three-way merge on the review merge's engine
  (`release/spec_three_way_merge.js`, `mergeThreeWay`,
  `splitIntoFragments`); the round end and its change report
  (`release/spec_round_end.js`, `roundEnd`, `baseToReleaseReport`, the
  planning writes `SpecPlanningWrite` read by `release/spec_dep_update.js`'s
  `specPlanningWrites`); a section's history
  (`release/spec_section_history.js`); the take-in
  (`release/spec_take_in.js`); the release folder, the impact set, the
  release report and the change set (`release/spec_release_folder.js`,
  `spec_impact_set.js`, `spec_release_report.js`, `spec_change_set.js`); the
  replay (`release/spec_replay.js`); the cross-product check
  (`release/spec_sync_check.js`); the consolidation
  (`release/spec_consolidate.js`); the history reset at a major and the
  clarification merge (`release/spec_major_baseline.js`); release views,
  notes and traces (`release/spec_release_views.js`); the defect tools'
  document side (`release/spec_defect_tools.js`). The package root also
  exports `SpecReleaseChangeMark`, `releaseChangeMarksOf` and
  `conflictBlocksOf`.
- The conformance runner replays every case of `diff_cases.json`,
  `three_way_merge_cases.json`, `round_end_cases.json`,
  `section_history_cases.json`, `take_in_cases.json`,
  `release_folder_cases.json`, `impact_set_cases.json`,
  `release_report_cases.json`, `change_set_cases.json`, `replay_cases.json`,
  `sync_check_cases.json`, `consolidate_cases.json`,
  `major_baseline_cases.json`, `clarification_cases.json`,
  `release_views_cases.json` and `defect_criteria_cases.json`; their logs
  `golden/<table>/javascript.log` are byte-equal to `dart.log`.
- The bundled schemas gain `todo` 1.4 and `dependency-change` 1.4 (the todo
  id pattern written without a regex lookahead), and the model names
  dependency-change 1.4 for a release's dependency changes (tom_specs
  14_rcy2a). The bundle is written by
  `tom_som_conformance/tool/bundle_embedded_schemas.dart`.

## 1.31.1

- Embedded sections, the SOM side (SOM §11.3 rule 7, SOM §12.3 rule 8), as
  the Dart and TypeScript runtimes have it: `SpecDocument.embedded` /
  `setEmbedded` / `embeddedEntry` read, write canonically and address an
  embedded member (the content node is the YAML list or mapping itself);
  `writeEmbeddedYaml` / `embeddedYamlLines` write a value canonically (keys
  in the schema's order, block style, quoting only where YAML needs it);
  `SpecEmbeddedBinding` (`SpecDocument.embeddedBinding`, set by `fromYaml`
  when the tree holds an embedded member) checks every write of an embedded
  member or refuses it (`SpecEmbeddedException`); `embeddedCanonicalText`
  keeps a carried-over value canonical (rename, strip, merges). The YAML
  codec writes and reads the member as YAML structure (`encode` / `decode`
  take `{ schemas }`), the Markdown codec as its section's one fenced `yaml`
  block. `validateDocument(model, doc, { schemas })` checks the embedded
  members as phase 11 against the schema found by `$id` and version
  (`SpecValidationError.line`, `isWarning` for `embeddedComments`).
- The published `change-report`, `dependency-change` and `todo` schemas are
  bundled (`spec_bundled_schemas.js`, `specBundledJsonSchemas`), resolved
  after the override folders.
- The heading change ids of a release (SOM §11.2 `changes`):
  `SpecDocument.changes` / `setChanges` / `changesPaths`, the Markdown heading
  key `changes="…"`, the YAML list `changes:`, and `changesMalformed` in
  `validateDocument`.
- The release document `PRM` and its checks (`tom_specs_model_rules.md`
  §2.7): `release/spec_change_items.js`, `release/spec_release.js`
  (`SpecRelease.read`) and `release/spec_release_checks.js`
  (`releaseChecks`, `releaseLineFindings`, `releaseRegistryIds`).
- Release change marks (SOM §11.9.3, §11.9.5): the change-item token
  `{#CHI-ITEM-3}` after an insert, delete or substitute mark and its
  attribution token is read, listed (`releaseChange`, `changeItems`),
  validated (`changeTokenWithoutMark`, `changeTokenMalformed`,
  `changeItemInvalid`) and never decided in a review (`SpecMarkSkip`, an
  explicit decision refused); `changeMarkText`, `acceptReleaseChangesText`,
  `rejectReleaseChangesText`, `releaseCleanText`, `hasReleaseChangeMarks`,
  `formatChangeToken`, `changeTokenProblem`. The write path
  `release/spec_change_marks.js` (`SpecChangeWriter`, `SpecChangeContext`,
  `specChangeMode`, `specReleaseOfPrm`, `SpecChangeRefusal`) is taken by
  `SpecEditor` (`{ changes }`, now with `moveListItem`),
  `SpecReviewAnnotations` (`{ changeWriter }`: `setMarked`, `markAgainst`,
  and an accepted proposal in `decideMarks`, `acceptAllMarks` and
  `removeAllAnnotations` written as a release change mark), `deriveFields`,
  `backfill`, `prefill`, `renameId` and `SpecStripMerge.merge`
  (`{ changes }`). A document holding release change marks validates in
  phases 1–10 as the release has it.
- The conformance runner replays every case of `embedded_cases.json`,
  `release_check_cases.json`, `release_mark_cases.json` and
  `change_write_cases.json`; their logs `golden/<area>/javascript.log`
  (`embedded`, `release`, `release_marks`, `change_write`) are byte-equal to
  `dart.log`.

- A set rendition's pair note for an element the other document lacks reads
  `Held only here, not in <ROOT>` (SOM §11.11; tom_specs specauthz3).
- The document set's `crossReferenceDangling`, as the Dart runtime has it: a
  reference field whose registry the document's own roots do not reach (so its
  instance tier passes the value over) is resolved against the declarations
  of every document of the set, ids and headlines alike, and a value no
  document declares is reported where it stands; a place a pair gives the
  document alone (`detailOnly`) is left to it (tom_specs uamdep100_34).

- Embedded YAML sections, the DocSpecs side (SOM §11.3 rule 7; DocSpecs
  specification, *Embedded YAML*): a section type with `format: yaml` takes a
  `content:` block (`media-type`, `schema`, `shape`, `item-key`;
  `DocSpecsSectionType.content`), refused without `format: yaml` and for an
  unknown key, a missing `media-type` or `schema`, a bad `shape` or an
  `item-key` without `shape: list`. The validator checks such a section's one
  fenced `yaml` block under seven new rules — `embeddedMissing`,
  `embeddedParse`, `embeddedSchema`, `embeddedDuplicateKey`,
  `embeddedSchemaNotFound`, `embeddedSchemaUnsupported` and the warning
  `embeddedComments` (`DocSpecsViolation.isWarning`) — and takes the resolver
  of its JSON Schemas (`new DocSpecsValidator(schema, { schemas })`).
- New `spec_embedded.js` (`SpecEmbeddedContent`, `findEmbeddedYamlBlock`,
  `parseEmbeddedYaml`, `checkEmbeddedYaml`, `checkEmbeddedValue`, …) and
  `spec_json_schema.js` (`SpecSchemaResolver`, `SpecJsonSchemaChecker`,
  `SpecSchemaView`, `specJsonPath`).
- `yaml.js` gains the full YAML 1.2 reader of embedded values
  (`parseYamlNode`, `YamlSyntaxError`).
- The golden log's `docspecs-invalid` section reaches the seven embedded
  rules.

## 1.27.0

- A `lookup` derivation with `newest` (`SpecDerivation.newest`, read from the
  annotation and written in its canonical JSON after `map`) reads the
  matching row holding the highest version, whatever the list order (a tie:
  the later row); several matching rows are then no `derivedLookupMiss`, only
  none is. The link validator lists the places such a lookup derives in
  `historyPlaces` (`<path>#<field>`).
- New `specCompareVersions(a, b)`: two version strings split at `.`, `-` and
  `+`, numeric parts compared as numbers, others as text; a prefix is the
  lower and an empty value is lower than any other. Pinned by the corpus's
  `newestVersion` derive and validation cases.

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

## 1.23.0

- Released with the TomSpecs set at model 1.23.0 (the model's version
  follows the Dart runtime, released past 1.19.0 without a model change):
  the release part's owed replays `owedReplays` (`OWEREP-OWED-LST`, `OwedReplay`
  `OWEREP`) in the meta. The replay (`replay`, `oweReplay`,
  `owedReplayStates`) is in the Dart and TypeScript runtimes; this runtime
  takes it over with 14_rcy3_alfj-round-end-section-history-diff-merge.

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

- **Derived rows store generated ids** (uamsau8), as in the Dart and
  TypeScript runtimes: a row `deriveFields` adds without a given id stores
  the list's generated id (`<prefix><two-letter date><n>`, dated by `at`,
  else today), and each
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
  in the Dart and TypeScript runtimes. `deriveFields` takes `baseline` (a
  document) and `scope` (paths): outside every scope path no fix, row removal or derived number is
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

- **Link rows compared across the set** (uamsau4), as in the Dart and
  TypeScript runtimes: `syncReport` and `backfill` compare the rows of every list carrying `@ExtractsLinks`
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
  the Dart and TypeScript runtimes: a stored reference list derived by
  `@DerivedFrom.rows` that names registry ids no source row gives is reported as the new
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

- **Extracted links resolve a requirement number** (`@ExtractsLinks`), as
  in the Dart runtime: a text may name an entry by the number its headline
  starts with (`FR-74` for the entry headed `FR-74 — Item sharing`), not
  only by its section id; a word shaped like the registry's numbers that no
  entry carries is a `danglingReference` at the text.

- **`backfill` and `deriveFields` end with every list numbered
  positionally** (`<list>-1 … <list>-n`, its counter at n), as in the Dart
  and TypeScript runtimes, so the result is the document its YAML reads back
  as; a `@SameAs` copy's lists take their holder's order first
  (`spec_list_order.js`, not exported). The paths they report are the new
  ones; `SpecDeriveResult.renamed` maps old item paths to new. The
  conformance runner checks the backfill intents `positional` and
  `copyInHolderOrder`.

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

- **The rendition's navigation and generated parts** (SOM §11.2, §11.11,
  §11.12), as Dart and TypeScript have them: below a list item or a
  `@SameAs` copy a heading's anchor is qualified (`<A>/…/<id>`); a markable
  heading is followed by its `linked` marker (`Also in`, `Summary of`,
  `Summarised in`, `Derived from`, `Extracted from`, `Copy of`, `Copied to`),
  a summary row's `Id` cell links the detail element it names, and the
  requirement views open their sections with a generated table in a
  `derived` block (`spec_document_markdown_linked.js`,
  `spec_document_markdown_generated.js`). The options `linkedMarkers` and
  `generatedParts` (default true) turn them off; a stripped rendition dropping
  or unmarking `linked` / `derived` does. The parser removes the marker and
  the generated block, and an empty value under a generated block is no
  missing value. The conformance runner replays `link_rendition_cases.json`
  and the schema tier over the real model's renditions with and without them
  (2302 checks); `parity_gate.sh` over `javascript_runtime` sends all eight
  section-automation mutations red.

- **Section automation over the document set** (`tom_specs_model_rules.md`
  §9.7), as Dart and TypeScript have it: `SpecDocumentSet` holds the
  documents of one specification (from documents, `fromFragments`, or `load`
  from YAML / SOM Markdown files; refused with `SpecDocumentSetError` and a
  `SpecDocumentSetRefusal`), pairs every `@DetailedIn` class with its detail
  root (`SpecSyncPair`) and answers `syncReport`: every shared fact compared
  across the documents that hold it (`SpecSyncReport`, `SpecSyncFinding` with
  `SpecSyncCode`, `specSyncCodeIndex`, `SpecSyncResolution`, `SpecSyncHolder`,
  `SpecSyncPlace`; `countsByCode`, `countsByResolution`, `documentFindings`,
  `notStarted`). `renameId` renames a section id in every document with every
  link naming it (`SpecRenameChange`, `SpecRenameError`). `deriveFields`
  writes the derived places of one document in three steps, plain or as
  marked changes, `dryRun` on a copy (`SpecDeriveChange`, `SpecDeriveResult`).
  `prefill` starts a Phase 3 document from the Blueprint (`SpecPrefillResult`,
  `SpecPrefillError`; `SpecSetSide`, `SpecSetCheck`); `backfill` carries the
  accepted Phase 3 end state into the Blueprint, plain, with what it leaves
  and why (`SpecBackfillChange`, `SpecBackfillLeft`, `SpecBackfillResult`,
  `SpecBackfillError`). The conformance runner replays
  `document_set_cases.json`, `derive_cases.json`, `prefill_cases.json` and
  `backfill_cases.json` (2126 checks); no TypeScript name is pending parity
  any more.

- **The merge back** (SOM §11.10), as Dart, TypeScript and C have it:
  `mergeStrippedValue` merges the edited text of one value onto its original,
  each piece the strip removed put back where the edit left its neighbours,
  after an edited run (`SpecStripMergePlaced`, for an author to check) or
  refused as a conflict (`SpecStripMergeConflict`: `crossesBoundary`,
  `sentenceRemoved`, `stripTextEdited`, `unplaceable`, `notation`,
  `annotations`, `changedBothSides`, `notStrippedBack`, `newFinding`), into a
  `SpecStripValueMerge`. `SpecStripMerge.merge` merges a whole edited
  `.readable.md`: the readable header names the switches, a stale original
  (`currentRevision`) merges three ways from the original at the export
  (`base`, or `loadBase`; `SpecStripMerge.gitShowFile` reads it from git),
  structural edits are refused (`SpecStripMergeRefusal`), and the merged
  document must strip back to the edited text (`SpecStripMergeResult` with
  `merged`, `report` and `exitCode`; `SpecStripMergedValue`;
  `specStripMergeLabel`). `annotationIssuesText` lists a value's malformed
  review annotations. The conformance runner reads `strip_merge_cases.json`
  (`valueCases`, `documentCases`).

- **Stripped renditions** (SOM §11.10), as Dart, TypeScript and C have
  them: `stripNotationText` strips one value with `SpecStripOptions`
  (`fromNames` with `drop` / `unmark` / `appendix` per kind — the names
  `specStripKindNames`, the notation kinds `specStripNotationKinds` —,
  `appendixReferences`, `headingDivs`; `SpecStripUsageError` for a name it
  cannot take) into a `SpecStripTextResult` (the text, the pieces it removed
  as `SpecStripPiece`, the counts per kind, `marksDropped`, the appendix
  entries `SpecAppendixEntry`, the notation findings).
  `SpecDocumentStrip.strip` strips every value of a document, stored
  headlines included, into a copy: given a model it keeps what the emptying
  rule needs (`SpecStripKept`), removes list items left empty
  (`removedItems`), numbers the appendix through the rendition and writes the
  `.readable.md` with its readable header (`SpecReadableHeader`,
  `SpecReadableSource`) and appendix, checked by parsing it back
  (`SpecStripResult`, `SpecStripValueRef`, `SpecStrippedValue`,
  `SpecStripFinding`). `countAnnotationsText` counts a value's review
  annotations. `SpecDocument.rootToExport` names the root an export takes.
- **The Markdown codec reads and writes the readable rendition's parts**:
  the emitter takes `{ headingDivs, readableHeader }` — a section deeper than
  level 6 as a styled-div heading (`<div class="heading7" …>`, SOM §11.2),
  the readable header after the `docspec` line (SOM §11.1) —, and a value line
  that would read as a styled-div heading is escaped (SOM §11.3). The parser
  reads styled-div headings, skips the readable header (the result's
  `readableHeader`) and stops at the appendix marker; the DocSpecs validator
  skips both too. The conformance runner reads `strip_cases.json` (`cases`,
  `usageCases`, `headerCases`, `documentCases`) and runs the last three
  `readingView` cases of `markdown_import_cases.json`.

- **Rejected blocks kept for review** (SOM §11.7, DocSpecs RN-11): the parse
  result carries `keptContent`, and an apply that accepts rejections
  (`applyMarkdownResult(result, true)`, which `SpecDocument.fromMarkdown`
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
  reference lines in a `::: {.refs}` div, section tables
  `| Section | TomSpecField | Value |`, and an HTML anchor in every heading
  (`<a id="ID"></a>`, qualified below a list item and in a `@SameAs` copy,
  SOM §11.2). A value that cannot be one table cell (a `multiParagraph`
  field, several paragraphs, a block, a line shaped like a layout header)
  stays a `Field:` paragraph; a wrapped one-paragraph value is one cell
  (`SpecDocumentMarkdown.wrappedParagraphJoined`, SOM §11.4 rule 13). The
  constructor takes `{ fileStem, documentFiles }`, the files a reference to
  another root links to. The conformance runner's emitted layout is `tables`:
  the export is held to `expected.tables.md` and `answer_cases.json` /
  `codespecs_gate_cases.json` are read from their `expectTables` results.

- **The DocSpecs validator reads the reading view's forms** (DocSpecs
  specification, List Bodies, Findings in list bodies and tables): form
  tables give a section's fields (a required field missing from table and
  paragraphs is reported, `fieldPatternMismatch` and the other field findings
  point at the row), `refs` lines and `records` tables in a list container
  become its items (counted towards `min-count`, the container passing
  `max-text-length: 0`), section tables give the children's fields at their
  rows, styled-div headings (`<div class="heading7">`) count at their level
  while a `heading6` div is content, and a heading's own anchor is no part of
  its title (`stripOwnAnchor`). Two new rules, `malformedBlock` and
  `unknownField`; a section-table row naming no child is `unknownSection`.
  The conformance runner runs the 25 `readingView` cases of
  `docspecs_cases.json`.

- **The reading notation's scanner** (DocSpecs specification, Reading
  Notation RN-1 … RN-13): `spec_notation.js` with `scanNotation(text,
  { tomSpecs })` returning a `NotationScan` — the value's fenced divs,
  bracketed spans and citation shapes as `NotationElement`s (kind, classes,
  id, attributes, UTF-16 ranges, lines, nesting) and its `NotationFinding`s
  (`NotationFindingCode`, `notationSeverity`), with `registeredNotationKinds`.
  The embedded DocSpecs validator reports its nine notation rules
  (`unclosedDiv`, `unclosedSpan`, `strayClosingFence`, `divWithoutKind`,
  `unknownKind`, `annotationInsideDiv`, `divInsideAnnotation`,
  `markAcrossNotation`, `rejectedBlock`) per value: a section's own body, and
  with the new option `{ tomSpecs: true }` (which `validateSpecDocument`
  passes) each form field's value apart; a div without a class and an
  unregistered kind are reported only then. The conformance runner reads both
  tables of `notation_cases.json`.
- **The form-field meta's `multiParagraph` flag** (`Field.multiParagraph`, a
  value of paragraphs or blocks): read from `spec_model.meta.json` into
  `FormFieldSpec` and `SomFormFieldMeta` beside `code`, carried by the
  bridge, written into the generated `_v0` meta tree, and compared — with
  `code`, which it did not compare before — by `somMetaNodeDiff`.

- **The Markdown parser reads the reading view's table layout** (SOM §11.4,
  §11.5): form tables `| TomSpecField | Value |` (a code span holding `\|`,
  reference links read as their link texts, the prose before and after a
  table as the form's preamble, a slot marker before a form table), record
  tables in a `::: {.records}` div (an `Id` column, a `Title` column or none,
  `<br>` titles), reference lines in a `::: {.refs}` div, section tables
  `| Section | TomSpecField | Value |`, and heading anchors `<a id="ID">`
  equal to the id or its qualified form removed from the title. Two new
  rejection reasons, `unknownField` (a row or a records column naming no
  field) and `malformedBlock` (a table without its delimiter row, a row of
  another cell count, a field given twice, the malformed `refs` and
  `records` divs); the older `Field:` layout reads as before. The emitter
  escapes a value line shaped like a layout table header with one space,
  which the parser removes. The conformance runner reads the 28 `readingView`
  cases of `markdown_import_cases.json` that are not the readable header's or
  the styled-div headings', and lands `expected.tables.md` in the document
  the `Field:` golden lands.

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
- `spec_impact_walk.js`: the impact walk of the `tom_specs` change mode — `specImpactWalk`, `specImpactLevel`, `specImpactDocumentFiles`, `specImpactWalkMarkdown` (`impact_walk_cases.json`), as in the TypeScript runtime. The routing verdict is shared with the extractor as `codeSpecsClassRouting` / `codeSpecsFieldRouting`.
- `somFormatDouble(-0)` writes `-0.0` (it wrote `0.0`): the sign of a negative
  zero is kept, as in every runtime (`typed_value_cases.json`).
- `markdown` is a standard emitter (`K_SPEC_STANDARD_EMITTERS`: `openapi`, `jsonschema`,
  `icu`, `asyncapi`, `markdown`): a generation unit may name it, and the
  validator no longer reports it as unknown. It is the IR's Markdown rendering
  (`tomspecs :ir-emit --standard markdown`, DocSpecs `irspecs-md/1.0`).
- `index.js` exports `formatYamlFloat` and `MILLIS_PER_DAY`, and the TS
  constant names `K_CODE_SPECS_*` / `K_CODE_SPEC_KIND_ANNOTATION` beside
  `K_CODESPECS_*` / `K_CODESPEC_KIND_ANNOTATION` (same values), so every name
  of the TS `index.ts` is exported. The README lists every module and the
  calls that take an options object where TS takes positional parameters.
- A double literal that overflows to infinity (`1e400`) reads as no value, as
  `NaN` and `Infinity` do (`typed_value_cases.json`).
- Typed values follow the canonical SOM reading: `somParseInt`,
  `somParseDouble` and `somParseNum` trim the text and refuse `NaN` and
  `Infinity`.
- The typed YAML reading (the `review:` pass) parses a JSON flow map `{...}` as
  a map and reads an empty plain value as null, as TS and Dart do (a flow map
  stayed a string, an empty value an empty map).
- `SpecDocumentMarkdown.codeSpecOf` returns the value trimmed, `''` when
  absent, as TS and Dart do (it returned it untrimmed, `null` when absent).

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

## 1.8.1

- No change of structure: the chain moves with `tom_som_dart_runtime` 1.8.1
  (the Dart-only process-check library `spec_checks.dart`). This runtime is
  unchanged.

## 1.8.0

- The YAML encoder decides plain scalars by an explicit rule (SOM §12.5),
  exported as `isPlainYamlScalar`: no line break or control character, no
  leading indicator, no a colon followed by a space or a space followed by `#`, no trailing `:`, no YAML 1.1 boolean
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
  `formatConflictBlock`, `isReviewMemberId`. Conformance:
  `team_annotation_cases.json`.

- Merging reviewed copies (SOM §11.9.9), `spec_review_merge.js`:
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
  `spec_answers.js`: `extractAnswers(model, doc, { label, path })` lists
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
  `SpecMarkReport`. Each operation returns a `SpecMarkReport` for the
  decision log. Accepting and rejecting follow whitespace rules — words never
  join, no double space or space before punctuation, a whole-line mark leaves
  no blank line — which `applyMark` now follows too. Malformed marks are left
  as written and reported. Conformance: `inline_mark_cases.json`.

- Review annotations (SOM §11.9): `SpecReviewAnnotations` (`spec_review_annotations.js`)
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
- `SpecDocument.hasValuesUnder` answers from a lazily built prefix index (every
  stored key plus each prefix ending right before a `/` or a `-`), built on the
  first question and dropped by every mutator, instead of scanning every stored
  key per call. Results are unchanged; rendering, validating or querying a
  large document is no longer quadratic.
- Exact markdown round trip (SOM §11.2, §11.3, §11.6, §11.7, §12.4): a body
  region's text the parser would otherwise bind elsewhere is preceded by a slot
  marker `<!-- slot: <rel> -->` (text after anything already written, a form
  preamble that is not the region's default target, a form whose labels another
  form of the region shares), and the import routes the text after a marker to
  the named slot — the owner (`.`), a content slot or a form's preamble — and
  ends any open field; a marker naming no slot stays text. A headline's line
  breaks are written as `<br>` and read back as `\n`. Blank lines inside a
  value are kept as written by both the markdown emitter and the YAML encoder
  (no more collapse of 2+ blank lines; `dedupEmptyLines` stays as a helper). In
  a region with any form, every label-shaped text line carries one escape space
  on emit and loses it on import. Documents that need no marker render as
  before.

## 1.6.1

- Code fields (SOM §11.4 rule 8): a form field whose meta carries `code: true`
  (`FormFieldSpec.code`, `SomFormFieldMeta.code`) is written as an inline code
  span when its value is on one line — delimited by one backtick more than the
  longest run inside it, padded with a space when the value begins or ends with
  a backtick or a space — and the markdown import unwraps the span again, on
  both the id-bearing form path and the transparent form-slot path. A value
  written without a span is kept as written; a multi-line value keeps the plain
  rendering. Pinned by the regenerated corpus (`expected.md`, the new
  `Demo.details.pattern` and `Card.content.selector` fields, and two new
  `markdown_import_cases.json` cases).

## 1.5.0

- Released in lockstep with `tom_specs_model` 1.5.0. Two changes break a caller: the YAML decode's `review` is null when the file has no `review:` key (check for null where it was read as a map), and the model renames two section ids (see `tom_specs_model` 1.5.0).

- The CodeSpecs gate record carries Stage B's gap lines: an `insufficient` entry may hold `gaps:`, each a `CodeSpecsGateGap` with `sectionId`, `required` and `carrier` (`<section-id>.<field>`) and its `codespecs_prompt.md` §6.3 `line`. The reader refuses gaps on any other verdict, an unknown key in a gap, an empty field and a malformed carrier; the writer puts `gaps:` after `resolution`. Additive, so `formatVersion` stays 1. Pinned by new `codespecs_record_cases.json` cases.
- Markdown import stores a pattern-list item's heading id even when it equals the positional pattern default (`UCE-USER-1`), so the id survives a later move or insert and a document's `.md` imports to the same memory as its `.yaml` (SOM §11.5). A pattern-less list's `<member>-<n>` id stays positional. Pinned by the regenerated corpus (`state.json`, `expected.docspecs.yaml`) and each v0 package's Meridian import test.
- `CodeSpecsExtractor` refuses a root that is a generation projection (D13, `CGP`) with a `CodeSpecsExtractError` naming the root, instead of answering every area with an empty extract (`codespecs_prompt.md` §5). New `SpecModel#isGenerationInput` answers that from the root class's `@CodeSpecsProjection` marker, never from a type name. Pinned by two new `codespecs_extract_cases.json` root cases.
- DocSpecs findings carry their document path (SOM §14): the Markdown renderer records the path behind every heading — `SpecDocumentMarkdown#exportRootWithMap` / `SpecDocument#toMarkdownWithMap` return a `SpecMarkdownRendition` (the markdown plus a 1-based heading line → path map, with `pathAtLine`) — and the new `validateSpecDocument(model, document, schema, rootType)` renders, validates and sets each violation's `path` from it. Pinned by the new `docspecs_path_cases.json`.
- A typed field (`int`, `double`, `num`, `bool`, nullable too) holding non-empty text its type cannot read is never read as unset (SOM §9): the new `somScalarBase` / `somTypedTextReadable` helpers decide it, the editor's typed setters refuse such a string with an `Error`, the typed `value` / `formValue` reads throw naming the path, text and type, and `validateDocument` reports it as the new `valueTypeMismatch` code (scalar leaves; form fields without enum values or `countOf`). Pinned by the new `validation_cases.json` case and the `setRawFormField` / `valueUnreadable` / `formValueUnreadable` ops of `editor_cases.json`.
- The YAML codec encodes a document with no values as `document:` followed by `<root key>: {}` (indented two spaces) — the same root key a non-empty document writes — instead of `document: {}`, because the root key is the file's only record of which document root it is (SOM §12.3 rule 4); decode still accepts `document: {}`. Pinned by the new `yaml_review_cases.json` round-trip case.
- Query engine: a list item (`listItemComplex` / `listItemScalar`) is known by its own effective section id — its stored id, else the list's `@SectionIdPattern` with the 1-based position, else `<list field>-<position>` — for the `sectionIdExact` / `sectionIdPrefix` filters and the projection's `sectionId`; a list's own id now matches only the list (llm_and_d4rt_tools.md §6). Pinned by the new `query_cases.json` cases and `projection_cases.json`.
- The YAML codec's decode returns the `review:` pass as `null` when the file has no `review:` key (an explicit `review: {}` or a bare `review:` still gives an empty map), so decode-then-encode no longer adds `review: {}` to a file without a review pass (SOM §12.1). Pinned by the new `yaml_review_cases.json` round-trip case.
- Markdown import: prose in a section whose owner has only form slots (a class-level `@Form` on the `content` member) is that form's preamble (SOM §11.6) — it binds to the `content` form slot, else the first form slot, with a label-shaped line's escape space stripped — instead of the owner's own path, which the model rejected. Pinned by the last `markdown_import_cases.json` case.
- A malformed CodeSpecs area catalogue row (a slice or step without a numeric `number`/`slice`, a string where a number belongs, an area without a non-empty `code`/`part`) now throws an `Error` that names the row, as the Dart reference does, instead of loading `NaN` or `undefined`. Pinned by the six `catalogErrorCases` of `codespecs_extract_cases.json`.
- The catalogue's int lists (`cites`, `slices`, `authoringSteps`) reject a non-numeric entry naming the row, and the records reader's `_intList` checks integers again: two functions of that name had shadowed each other, so both read their lists unchecked.
- Review-pass scalars keep their YAML 1.2 type (SOM §12.5): the typed reader resolves `0o`/`0x` ints and `.inf`/`.nan`, returns an int beyond `Number.isSafeInteger` as a `BigInt` (beyond 64 bits as a float) and a whole float as the new `YamlFloat` wrapper, and the new `reviewScalar` writes floats so they read back as floats (`3.0`, `1e+300`, `-.inf`). Pinned by two new `yaml_review_cases.json` cases.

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
  worded as the Dart reference. Constants `K_CODESPECS_GATE_RECORD_FILE`,
  `K_CODESPECS_GATE_RECORD_FORMAT`, `K_CODESPECS_EXTRACT_FILE_SUFFIX`,
  `K_CODESPECS_GATE_DESCOPED`.
  Conformance: `codespecs_record_cases.json` (`codespecs.record.*`).
- CodeSpecs: `CodeSpecsStep` (`number`, `title`, `slice`, `placedBy`,
  `areaCodes`) — one row of the `codespecs_mapping.md` §4.4.6 authoring-step
  table — and `CodeSpecsAreaCatalog.steps`, read from the catalogue's optional
  `steps` key (absent means empty). `stepNumbered(number)` finds a step;
  `stepsFor(area)` returns the steps that author an area in authoring order,
  skipping numbers the catalogue does not carry. Conformance:
  `codespecs_extract_cases.json` `stepCases` (`codespecs.stepCases`),
  including a catalogue without `steps`.
- DocSpecs: `DocSpecsDocument.allSections` (every section, depth-first) and
  static `DocSpecsDocument.replaceSectionBody(text, sectionId, body)`, which
  replaces one section's own body (up to its first child heading) and keeps
  every other byte. It throws when the id names no section or several, and
  when the body holds a heading outside a fenced block or leaves a fence
  open. Conformance: `docspecs_replace_cases.json` (`docspecsReplace[…]`).
- YAML codec: `encode(document, tree, modelVersion, review)` writes the
  `review:` pass back when `review` is given (`review: {}` when empty), via the
  new `writeReviewPass` — entries sorted by path, fields sorted by name,
  identifier-like strings plain and other strings as self-verified block
  scalars — so a decode followed by an encode keeps a reviewed document
  byte-identical. `decode` returns the review pass with typed values (booleans,
  `null`, numbers, JSON flow lists; `yaml.parse(text, {typed: true})`). New
  `staleReviewPaths(model, document, review)` reports the sorted review paths
  that no longer resolve or run through a removed list item. Conformance:
  `yaml_review_cases.json` (`yamlReview[…]`).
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
- `SpecDocument.applyMarkdownResult(result, allowRejections = false)` applies a
  parsed Markdown import as a full overwrite of the roots it covers (SOM
  §11.7), keeping every other root; a result with rejections is refused with
  an `Error`, the document unchanged, unless `allowRejections` is true.
  `SpecDocument.fromMarkdown(text, model)` parses and applies into a fresh
  document in one call and returns a `SpecMarkdownImport`
  `{document, result, rejections}`. Pinned by `markdown_apply_cases.json`.

## 1.3.3

- Markdown export (SOM §11.4 rule 2): consecutive `@Form` field groups are now
  separated by one blank line, also after a multi-line value, so a markdown
  viewer renders each `FieldName: value` group as its own paragraph and a
  markdown list ending a value no longer swallows the next `Field:` line as a
  lazy continuation. Parse and the DocSpecs validator accept the layout with
  or without the separator; values round-trip unchanged. Exported `*.md` files
  gain blank lines inside form blocks — nothing else about the format moves.

## 1.0.0

- Generic TomSpecs object-model runtime for JavaScript (Node.js): section-path
  grammar, meta-data model loader, reflection/resolution, sparse document,
  validator, and the YAML/Markdown codecs.
- Zero external dependencies (Node built-ins only); validated against the shared
  language-agnostic conformance corpus.
- The version tracks the TomSpecs model version; the runtime is hand-authored
  and its version is realigned by `tom_specs_clitool/bin/generate_som.dart`.
