# Changelog

## Unreleased

- The interface extract takes referenced entries from the other documents of
  the set (tom_specs rcyfin2): `SpecSyncCheck.sectionExtract(model, doc, path,
  set)` looks an id the section's own document holds no entry of up in the
  other documents of the `SpecDocumentSet`, in the set's order with the
  Blueprint last and `doc` itself passed over; each document that gives
  entries becomes a `SpecExtractFragment` (name, root type, the document with
  only those entries kept, their paths) in `SpecSectionExtract.fragments`, and
  `external` lists only the ids no document holds. The three-argument form is
  unchanged. `SpecSyncCheck.extractBodyDocuments` splits a body at each line
  that is `---` alone; the dependency check's body drift reads the first part
  only. `tests/SectionExtractCaseRunner.java` replays
  `section_extract_cases.json`; `tests/SpecSectionExtractTest.java` pins the
  set lookup and the body split.

- The codec's YAML reader (`Yaml.parse`) reads every line of a text or
  refuses the text (tom_specs yamlstrict1): a line of a mapping without a
  key, and text left after the top-level node (a dedent back past it), throw
  the new `YamlSyntaxException` naming the 1-based line (`line`), its message
  `line <n> cannot be read: <why>: <the line's text>`; they were skipped, so a
  block scalar ended by an unindented line read as a shorter document and a
  save dropped the rest. `SpecDocumentYaml.decode` refuses such a document.
  `tests/YamlTest.java` pins the lines; `ConformanceRunner` replays
  `yaml_reader_cases.json`.

- The candidates sync (`SpecCandidatesSync.planCandidatesSync`) reads what
  blocks a candidate from the release documents' dependency changes, no
  longer from the Blueprint (model 1.32.0 removes its `dependencyChanges`
  fields): an entry of a release that is not withdrawn blocks the candidate
  of every feature it names in `neededBy.features`, of every feature whose
  target stage it names in `neededBy.stages`, and of every deferred item it
  names in `neededBy.deferred`, by its generated todos (`generated`) that are
  still open; an entry that has none is the finding `unfiledDependency`,
  named `<product>@<version>#DEP-<n>`.
- `SpecDependencyChange.neededByDeferred` reads `spec.neededBy.deferred`
  (dependency change 1.5, bundled); the release checks refer it into the
  Blueprint's deferred scope (`SpecReleaseChecks.DEFERRED_REGISTRY`, `DFSCP`,
  `prmReference`), and the dependency check counts a deferred item of the
  Blueprint as a need (`depUnneeded`).

- The candidates sync, as the Dart and TypeScript runtimes have it
  (tom_specs 14_rcy4c): `SpecCandidatesSync.planCandidatesSync` plans the
  sync of a product's candidates group with the Solution Blueprint — its
  deferred features and the stage plan's features no released `PRM`
  delivered and no release in work has in its scope — over the product's
  releases (`SpecRelease`) and a `SpecDepTodo` snapshot; the plan
  `SpecCandidatesSyncPlan` (`candidates-sync-plan/1.0`: `ensureGroups`,
  `create`, `update`, `move`, `cancel`, `findings`, `releases`,
  `candidatesGroup`, `idStem`; `isEmpty`), the options
  `SpecCandidatesSyncOptions` (`quest`, `product`, `blueprintSource`),
  `candidatesSyncIdStem`, `candidatesFileOf` and the plan, candidate-flow,
  category and closed-status constants. `CandidatesSyncCaseRunner` replays
  `candidates_sync_cases.json`; its `java.log` equals the Dart reference's.

- The dependency update, as the Dart and TypeScript runtimes have it
  (tom_specs 14_rcy4b): `SpecDepUpdate.planDependencyUpdate` and
  `applyDependencyUpdate` back-sync the filed todos (a `SpecDepTodo`
  snapshot) into a release's dependency changes, plan the todos to file per
  provider kind, re-run the double check and derive the takeable features
  and ready stages; the plan `SpecDepUpdatePlan`
  (`dependency-update-plan/1.0`), the result `SpecDepUpdateResult` with
  `writeTo` (`setEmbedded`, no change marks), `SpecDepUpdateRefusal`
  (`embeddedParse`, `embeddedSchema`, `appliedInvalid`) and
  `SpecDepProposalKind`; the options `SpecDepUpdateOptions` (`ownerQuest`,
  `prmSource`, `interfaceBodies`, `providerReleases`, `phaseDates`);
  `depUpdateIdStem`, `depGroupTrackingStatus` and the plan, applied-record,
  tracking-flow, `on_event` and entry-state constants. `specPlanningWrites`,
  which the round end reads, stays in `SpecDepUpdate`.
  `DepUpdateCaseRunner` replays `dep_update_cases.json`; its `java.log`
  equals the Dart reference's.

- The dependency double check, as the Dart and TypeScript runtimes have it
  (tom_specs 14_rcy4): `SpecDepCheck.checkDependencies` compares a release's
  `PRM` — its dependency changes and change items — with a todo snapshot
  (`SpecDepTodo`, `SpecDepTodoProcess`), read-only, and answers a
  `SpecDepCheckResult` of `SpecDepCheckFinding`s (`SpecDepCheckCode`:
  `depNotFiled`, `depOrphanTodo`, `depStateMismatch`, `depBodyDrift`,
  `depAddedTodo`, `depNotAvailable`, `depUnneeded`, `depMissing`,
  `depRefDeleted`, `ciNoTodo`, `ciTodoNotInSet`, `ciStateMismatch`,
  `ciTwoTodos`, `todoFileUnreadable`); the options (`SpecDepCheckOptions`)
  `otherReleases`, `excusedEntries`, `gate`, `prmFile`, `integrationAt`;
  `phaseAfterGate`. `DepCheckCaseRunner` replays `dep_check_cases.json`; its
  `java.log` equals the Dart reference's.

- The document-level release tools, as the Dart and TypeScript runtimes have
  them (tom_specs 14_rcy3): `SpecVersionCompare` (`compareSpecVersions`,
  `diffEmbeddedValues`) and `SpecDiff` (`specDiff`, `specDiffMarkdown`: the
  semantic diff of two document sets by path, embedded YAML by key, model
  stamps as added / removed); `SpecThreeWayMerge` (`mergeThreeWay`,
  `splitIntoFragments`) on the review merge engine, whose conflict targets
  `<path> codeSpec` / `<path> units` the annotation apply step writes;
  `SpecRoundEnd` (`roundEnd`: the round change report and its
  `change-report/1.0` Markdown, the change marks removed, reviewers'
  proposals kept), `SpecSectionHistory`, `SpecReleaseReport`; `SpecTakeIn`
  (`takeIn`, `takeInFlowsForward`); `SpecReleaseFolder`
  (`createReleaseFolder`, `compareReleaseVersions`), `SpecImpactSet`,
  `SpecChangeSet`; `SpecReplay` (`replay`, `oweReplay`, `owedReplayStates`);
  `SpecSyncCheck` (`syncCheck`, `sharedSectionsOf`, `resolveSharedSection`,
  `sharedSectionValues`, `sectionExtract`); `SpecConsolidate`
  (`consolidate`, `releaseMinorLine`); `SpecMajorBaseline` (`majorBaseline`
  and the clarification merge `clarificationWorklist` /
  `checkClarifications`); `SpecReleaseViews` (`releaseView`,
  `releaseNotes`, `specTrace`); `SpecDefectTools` (`specCriteria`);
  `SpecDepUpdate.specPlanningWrites`. Sixteen case runners replay their
  corpus tables; their `java.log` files equal the Dart reference's.

- The bundled schemas gain `todo` 1.4 and `dependency-change` 1.4 (the todo
  id pattern written without a regex lookahead), and the model names
  dependency-change 1.4 for a release's dependency changes (tom_specs
  14_rcy2a). The bundle is written by
  `tom_som_conformance/tool/bundle_embedded_schemas.dart`.

## 1.31.1

- Embedded sections, the SOM side (SOM §11.3 rule 7, SOM §12.3 rule 8), as
  the Dart and TypeScript runtimes have it: `SpecEmbedded.embedded` /
  `setEmbedded` / `embeddedEntry` (also `SpecDocument` methods) read, write
  canonically and address an embedded member (the content node is the YAML
  list or mapping itself); `writeEmbeddedYaml` / `embeddedYamlLines` write a
  value canonically (keys in the schema's order, block style, quoting only
  where YAML needs it); `SpecEmbeddedBinding` (`SpecDocument.embeddedBinding()`,
  set by `fromYaml` when the tree holds an embedded member) checks every
  write of an embedded member or refuses it (`SpecEmbeddedException`);
  `embeddedCanonicalText` keeps a carried-over value canonical (rename,
  strip, merges). The YAML codec writes and reads the member as YAML
  structure (`SpecDocumentYaml.encode` / `decode` take a
  `SpecSchemaResolver`), the Markdown codec as its section's one fenced
  `yaml` block. `SpecValidator.validateDocument(model, doc, schemas)` checks
  the embedded members as phase 11 against the schema found by `$id` and
  version (`SpecValidationError.line`, `isWarning()` for `embeddedComments`;
  the seven `EMBEDDED_*` codes).
- The published `change-report`, `dependency-change` and `todo` schemas are
  bundled (`SpecBundledSchemas.SCHEMAS`), resolved after the override
  folders: `SpecSchemaResolver` uses them by default (an empty map passes
  none).
- The heading change ids of a release (SOM §11.2 `changes`):
  `SpecDocument.changes` / `setChanges` / `changesPaths`, the Markdown
  heading key `changes="…"`, the YAML list `changes:`, and `changesMalformed`
  in `validateDocument`.
- The release document `PRM` and its checks (`tom_specs_model_rules.md`
  §2.7): `SpecChangeItems` and `SpecChangeItemRef`, `SpecRelease.read` with
  its views, and `SpecReleaseChecks` (`releaseChecks`, `releaseLineFindings`,
  `releaseRegistryIds`; `SpecReleaseFinding`).
- Release change marks (SOM §11.9.3, §11.9.5): the change-item token
  `{#CHI-ITEM-3}` after an insert, delete or substitute mark and its
  attribution token is read, listed (`releaseChange`, `changeItems`),
  validated (`changeTokenWithoutMark`, `changeTokenMalformed`,
  `changeItemInvalid`) and never decided in a review (`SpecMarkSkip` in
  `SpecMarkReport.skipped`, an explicit decision refused); `changeMarkText`,
  `acceptReleaseChangesText`, `rejectReleaseChangesText`, `releaseCleanText`,
  `hasReleaseChangeMarks`, `formatChangeToken`, `changeTokenProblem`. The
  write path `SpecChangeWriter` (`SpecChangeContext`,
  `SpecChangeMarks.specChangeMode` / `specReleaseOfPrm`, `SpecChangeRefusal`)
  is taken by `SpecEditor` (`forModel(doc, model, schemas, changes)`, now
  with `moveListItem`), `SpecReviewAnnotations` (the `changeWriter`
  constructor: `setMarked`, `markAgainst`, and an accepted proposal in
  `decideMarks`, `acceptAllMarks` and `removeAllAnnotations` written as a
  release change mark), `deriveFields`, `backfill`, `prefill`, `renameId` and
  `SpecStripMerge.merge` (their options' `changes`). A document holding
  release change marks validates in phases 1–10 as the release has it.
- `SpecRenameChange.toJson` writes `field` right after `path`, as the Dart
  reference does.
- The conformance runner replays every case of `embedded_cases.json`,
  `release_check_cases.json`, `release_mark_cases.json` and
  `change_write_cases.json` (`EmbeddedCaseRunner`, `ReleaseCaseRunner`,
  `ChangeMarkCaseRunner`); their logs `golden/<area>/java.log` (`embedded`,
  `release`, `release_marks`, `change_write`) are byte-equal to `dart.log`.

- A set rendition's pair note for an element the other document lacks reads
  `Held only here, not in <ROOT>` (SOM §11.11; tom_specs specauthz3).
- The document set's `crossReferenceDangling`, as the Dart runtime has it: a
  reference field whose registry the document's own roots do not reach (so its
  instance tier passes the value over) is resolved against the declarations
  of every document of the set, ids and headlines alike, and a value no
  document declares is reported where it stands; a place a pair gives the
  document alone (`detailOnly`) is left to it (tom_specs uamdep100_34).

- Embedded YAML sections in DocSpecs (DocSpecs specification, *Embedded
  YAML*; SOM §11.3 rule 7): a section type with `format: yaml` takes a
  `content:` block (`media-type`, `schema`, `shape`, `item-key`;
  `SpecEmbeddedContent.fromDocSpecs`, refused as the Dart reference refuses
  it), and `DocSpecsValidator` checks such a section's one fenced `yaml`
  block under the seven rules `embeddedMissing`, `embeddedParse`,
  `embeddedSchema`, `embeddedDuplicateKey`, `embeddedSchemaNotFound`,
  `embeddedSchemaUnsupported` and the warning `embeddedComments`
  (`DocSpecsViolation.isWarning`). New `SpecEmbeddedParse` (the value with
  node lines by JSON Pointer and the first comment line, read by a
  dependency-free YAML 1.2 reader), `SpecEmbeddedBlock`, `SpecEmbeddedCheck`,
  `SpecSchemaResolver` (override folders, a base folder, `file:` URIs, `$id`
  lookup) and `SpecJsonSchemaChecker` (the
  reference's keyword set, error order and messages). The validator takes a
  resolver: `new DocSpecsValidator(schema, schemas)`.

## 1.27.0

- `DerivedFrom.lookup` takes `newest`, a row field ordering the rows as a
  version: the derivation reads the matching row whose `newest` value is the
  highest (a tie: the later row), and with `key` and `by` several matching
  rows are no `derivedLookupMiss` (none still is). `SpecDerivation` reads
  `newest` and writes it in its canonical JSON after `map`. New
  `SpecDerivation.compareVersions` compares two versions: split at `.`, `-`
  and `+`, numeric parts as numbers, others as text, a prefix lower, an empty
  value lowest. The link validator lists the places such a lookup derives in
  `historyPlaces`. Pinned by the corpus's `BLU/STA newestVersion`.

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
  bridge copies it, the meta diff compares it); `SpecEditor.setFormValue`
  refuses a non-empty value for a deprecated field with a message naming the
  field, the path and the reason, and writes nothing (clearing stays allowed);
  `SpecValidator.deprecatedFieldFindings` lists the filled ones, in path order and then field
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

- `SomFacade.somWriteStamp(generated, documentVersion, keepStamp)`: the
  model version a write stamps a document with (SOM §4.2), as the Dart
  runtime; the conformance runner asserts the editability corpus'
  `writeStamp` / `keepWriteStamp` columns (writestamp1).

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
  new link_validation_cases (a repeated parent, clean; a row naming a sibling
  parent's detail, `summaryNotInDetail`).

- `countOf` targets may be written `../<SECTIONID>…`: they count the entries
  beneath the parent of the section holding the form (sauvoc3); `where:`
  filters do not take `../`. Conformance: `parentScopedCountMatches` /
  `parentScopedCountMismatch`.

- **Set renditions** (sauvoc1a), as in the Dart runtime:
  `SpecDocumentSetRendition.renderSpecDocumentSet` renders the documents of
  a set (`SpecSetRenditionMember`: file, document, root) in two passes — the
  first collects each rendition's anchors (`specRenditionAnchors`), the
  second writes every link into another document only when that document is
  in the set and has the anchor, else its text stays plain (`render` limits
  the second pass). `SpecDocumentMarkdown` takes the anchors as
  `linkTargets`, and `SpecDocumentStrip.strip` passes them to the readable
  rendition. The conformance runner replays `set_rendition_cases.json`.

- The Markdown codec and the DocSpecs validator read a form or section table
  headed `DocSpecsField` (any case) as one headed `TomSpecField` (05c_rdv2):
  the layout header and the two header shapes escaped on emit take either
  name for the field column; the writer keeps writing `TomSpecField`.

- Conformance (rvclose2): `answer_cases.json` and `codespecs_gate_cases.json`
  carry one `expect`, the table layout; the runner reads it directly (no
  `expectTables`). `expected.tomspecs.md` stays as the parse-only fixture of
  the older `Field:` layout.

- The conformance runner validates the `docspecs_cases.json` cases flagged
  `tomSpecs` with a TomSpecs-mode DocSpecs validator (rvclose1), and the
  rule coverage comes from that table alone (no longer borrowing
  `notation_cases.json`'s validator cases).

- **Derived rows store generated ids** (uamsau8), as in the Dart runtime: a
  row `deriveFields` adds to a list with a section-id pattern stores the
  list's generated id (`<prefix><two-letter date><n>`, dated `at`, else
  today) instead of taking a positional one, and each required form field
  of it no source gives is listed in `unresolved` (`missingRequiredField`).
  An `inverseOf` end is written back only when it is multiple or empty: a
  single-reference end naming another id keeps it, `inverseMissing` still
  reported. `backfill` dates the ids with its run's date, and `prefill`
  takes a `date` option (`SpecPrefillOptions.date`, default today). The
  Markdown reader reads any stored item id other than `<member>-<n>` — a
  pattern-numbered one included — as the next item, carrying its id. The
  conformance runner passes the prefill cases' `date` and checks the derive
  intents `storedIds`, `missingRequiredField` and `inverseMissing`.

- **Backfill keeps what it did not level** (uamsau7), as in the Dart
  runtime: `backfill`'s closing `deriveFields` gets the Blueprint as it was
  before the run (`SpecDeriveOptions.baseline`) and the run's scope
  (`SpecDeriveOptions.scope`: the selected pairs' Blueprint anchors, cut to
  `path`), so it writes only inside them; a derived reference list naming an
  id no row gives keeps it and reports `derivedValueUnbacked` (listed in
  `unresolved`), unless the run removed the row the baseline had for it. The
  revision entry names the newest entry's author when the run names none. A
  `@SameAs` copy is filled, never overwritten (no copy-only element removed,
  no value of its own replaced or cleared), and `sameAsMismatch` says so
  when the copy holds the differing value. A `productOf` value is rounded to
  the sum of its factors' fraction digits (0.7 × 3 = 2.1). The conformance
  runner reads the derive cases' `proposeUnbackedRows`, `baseline` and
  `scope`, and checks the new intents.

- **Link rows compared across the document set** (uamsau4), as in the Dart
  runtime: four new `SpecSyncCode` values after `sharedElementMayBeAdded` —
  `sharedLinkRowDiffers`, `sharedLinkRowMissing`,
  `sharedLinkRowOnlyInBlueprint`, `sharedLinkRowConverse`.
  `SpecSetCheck.compareLinkRows` compares the rows of every list carrying
  `@ExtractsLinks` by the element they belong to and the element they name,
  converses included (a Blueprint text is held to the Phase 3 row's proposed
  text; a leading label up to ` — ` is not detail); `syncReport` and
  `backfill` run it after the pairs, before the cross checks. `collect`
  leaves link-row lists out of a pair (prefill passes `withLinkRows`), and
  leaves out the items of an excluded list too (derived lists included).
  `backfill` levels the rows first (removals, then type and text, then the
  rows held only at the other end, copied whole) and its closing
  `deriveFields` runs with the new `SpecDeriveOptions.proposeUnbackedRows`
  off, so a derived reference list follows the rows. A Blueprint row whose
  converse end holds a row of its own type is that converse (uamsau6): it is
  not paired with a row of another type at its end, and is judged as
  `sharedLinkRowConverse` against those same-type rows first.

- **Unbacked derived ids and per-item derived-list findings** (uamsau3), as
  in the Dart runtime: a reference list derived by `@DerivedFrom.rows` whose
  stored value names registry ids no source row gives is reported as
  `derivedValueUnbacked` (not `derivedValueMismatch`); its value is left as
  it is and `deriveFields` proposes one step-1 row per id (the id in the
  first `take` place that refers to a registry, the `where` filter's field
  set to its first value). A list derived with `map` is checked item by item:
  `derivedItemMissing` at the list once per row whose item it lacks,
  `derivedItemUnbacked` at each item no row gives, in place of the one
  whole-list `derivedValueMismatch`. `deriveFields` repeats step 1's
  additions (up to four more rounds, removals not repeated) until nothing
  changes, so the other end of a proposed symmetric row is added in the same
  run.

- **Extracted links resolve a requirement number** (the start of its
  headline, `FR-74`) to its id; a number shaped like the registry's numbers
  that no entry carries is a `danglingReference`.

- **`backfill` and `deriveFields` end with every list numbered positionally**
  (`<list>-1 … <list>-n`, its counter at n), as in the Dart and TypeScript
  runtimes, so the result is the document its YAML reads back as; a
  `@SameAs` copy's lists take their holder's order. The paths they report are
  the new ones; `SpecDeriveResult.renamed` maps old item paths to new
  (`SpecLinkValidator.sameAsPairs` names the copies with their holders). The
  conformance runner checks the backfill intents `positional` and
  `copyInHolderOrder`.

- **The link checks join `SpecValidator.validateDocument`** (SOM §9), as in
  the Dart and TypeScript runtimes: `SpecValidator.validateDocument` runs
  `SpecValidator.validateLinks` as its phases 9 (derivations) and 10
  (summaries, extracted links, inverse ends, `@SameAs` copies) after phase 8,
  the two reported together as `SpecValidator.validateLinks` returns them
  (sorted by path, then by code), before the review-annotation findings.
  `SpecValidator.validateLinks` stays callable on its own. `syncReport`'s
  `documentFindings` and `prefill`'s `findings` call
  `SpecValidator.validateDocument` alone, so no link finding is reported
  twice; a document whose values break a link annotation now fails
  `SpecValidator.validateDocument`, and with it every check built on it.
- The conformance runner compares `link_validation_cases.json`'s
  `documentErrors` (`instanceErrors` is gone from the table) and checks that
  it ends with `errors`, then the document's review-annotation findings; the
  derive cases' `findingsAfter` is `SpecValidator.validateDocument` alone.

- **Section automation, third part: the rendition's navigation and generated
  parts** (SOM §11.2, §11.11, §11.12), ported from the Go runtime (the
  Python, JavaScript and TypeScript ports and the Dart reference behind it).
  - The navigation (`SpecDocumentMarkdownLinked`): every markable heading is
    followed by its `linked` marker, its entries in the order of SOM §11.11 —
    `Also in` (a `@SyncedWith` anchor or an element of a shared list, held
    here / there with the `heldHere` exceptions), `Summary of`, `Summarised
    in`, `Derived from` (with the derived fields), `Extracted from`, `Copy
    of`, `Copied to`. A markable heading without an entry gets the empty
    marker `[]{.linked}` when its value itself begins with a `linked` span,
    else nothing. A summary row whose `@SummaryOf` has no `match` writes its
    `Id` cell as a link to the detail element it names. The qualified anchors
    (SOM §11.2) come from the same walk.
  - The generated parts (`SpecDocumentMarkdownGenerated`): the four
    requirement views — traceability (`RSP-TRAC` / `RO-TRAC`), coverage
    (`REQCOV`), relationships (`RERE-REQU-LST`) and use-case traceability
    (`USCATR`) — written as a `derived` block at the start of their section,
    after the marker; a section holding such a block is written even without
    a value of its own, and an empty generated place before a value that
    begins with a `derived` block gets an empty block.
  - `SpecDocumentMarkdown.linkedMarkers` / `generatedParts` (both true by
    default; the eight-argument constructor sets them) turn them off;
    `SpecDocumentStrip.strip` dropping or unmarking `linked` / `derived` does.
    The parser removes the marker of a markable heading and the closed
    `derived` block at the start of a generated place's body, whatever they
    say, and an empty value under a generated block is no `missingValue`.
  - The conformance runner replays `link_rendition_cases.json` (markdown,
    given, rejections, parse and re-emit, keys, intent tokens) and the
    real-model schema tier over `uam_requirements_cut.json` with the
    `tom_som_dart_v0` schemas (2325 -> 2501 checks);
    `SpecDocumentMarkdownLinkedTest` and `SpecDocumentMarkdownGeneratedTest`
    are new. `tom_som_conformance/tool/parity_gate.sh` over `java_runtime`:
    all eight section-automation mutations go red.

- **Section automation, second part** (`tom_specs_model_rules.md` §9.7),
  ported from the Go runtime (the Python, JavaScript and TypeScript ports and
  the Dart reference behind it).
  - `SpecDocumentSet`: a project's documents read side by side, one per root
    (the constructor, `fromFragments` assembling the fragments of one root,
    `load` reading YAML or SOM Markdown files), with the anchor pairs of the
    synced classes (`SpecSyncPair`), `blueprintRoot`, `missingRoots` and the
    accessors by type name or section id; refused with a
    `SpecDocumentSetError` (`SpecDocumentSetRefusal`: `sameRoot`, `noRoot`,
    `twoRoots`, `projection`, `overlap`, `unpairable`).
  - `SpecDocumentSet.syncReport` (`SpecSyncReport`, `SpecSyncFinding`,
    `SpecSyncPlace`, `SpecSyncCode`, `SpecSyncResolution`, `SpecSyncHolder`,
    `SpecDocumentFindings`): the shared places of each Phase 3 document
    against the Blueprint, element by element and value by value, the
    summaries and inverses across two documents, pending and unmarkable
    values, each document's own findings, the pairs not started, counts per
    code and per resolution. `SpecDocumentSet.renameId` (`SpecRenameChange`,
    `SpecRenameError`) renames an id in every document at once. The
    comparison internals `SpecSetCheck`, `SpecSetSide`, `SpecSetValue` and
    `SpecSetFound` are public, as backfill and prefill read them.
  - `SpecDeriveFields.deriveFields` (`SpecDeriveOptions`, `SpecDeriveResult`,
    `SpecDeriveChange`): the derived places of one document written in three
    steps, plain or as inline marks under review, the `SpecLinkFix` entries
    applied in the order each records; a change that cannot be marked exactly
    is left `unmarkable`; `dryRun` works on a copy.
  - `SpecPrefill.prefill` (`SpecPrefillOptions`, `SpecPrefillResult`,
    `SpecPrefillError`: `noBlueprint`, `unknownRoot`): a Phase 3 document
    started from the Blueprint, the pairs that hold nothing yet copied with
    their elements' ids, then derived.
  - `SpecBackfill.backfill` (`SpecBackfillOptions`, `SpecBackfillResult`,
    `SpecBackfillChange`, `SpecBackfillLeft`, `SpecBackfillError`:
    `setHasMarks`, `noBlueprint`): the accepted Phase 3 end state carried into
    the Blueprint as plain values (elements added after their nearest
    preceding neighbour, or removed), one revision entry
    (`SpecBackfill.bump`), the Blueprint's derived places rewritten.
  - The conformance runner replays `document_set_cases.json`,
    `derive_cases.json`, `prefill_cases.json` and `backfill_cases.json`
    (2089 -> 2325 checks, the real model giving 132 pairs);
    `SpecDocumentSetTest`, `SpecDeriveFieldsTest` and
    `SpecPrefillBackfillTest` are new.

- **Section automation, first part** (`tom_specs_model_rules.md` §9.7),
  ported from the Go runtime (the Python, JavaScript and TypeScript ports and
  the Dart reference behind it).
  - The typed link readers: `SpecSync` with `SpecListRelation`,
    `SpecSummaryOf`, `SpecDerivation`, `SpecInverseOf`, `SpecExtractsLinks`,
    `SpecSameAs`; `syncedWith()`, `summaryOf()`, `derivedFrom()`,
    `extractsLinks()`, `sameAs()` and `annotationsNamed()` on `SpecClass` and
    `SpecField` (and `SpecAnnotations`); the form-field qualifiers
    `FormFieldSpec.derivedFrom` / `inverseOf` / `summaryOf`;
    `SpecClass.isCodeSpecsProjection()`. A string → string argument
    (`repeats`, `map`, `set`) keeps the meta's order (an insertion-ordered
    map).
  - The place and filter grammar: `SpecPlace`, `SpecPlaceResolution`,
    `SpecPlaceFilter` with `|` alternatives, `SpecPlaceKind`,
    `SpecPlaceProblem`, `SpecPlaceException`, `SpecPlace.sameAsBindings`
    (`SpecSameAsBinding`), `SpecPlace.sectionPositions`
    (`SpecSectionPosition`). `countOf` reads its targets as filters, `|`
    included; a target that is no filter makes the count undecidable.
  - `SpecValidator.validateLinks` (`SpecLinkValidator`): derived copies,
    rows, lookups and lists, inverses named back, ids named in a text with
    their rows, summaries against their details, `@SameAs` copies against
    their holders, pending changes read with every mark rejected; eleven new
    `SpecValidationCode`s (`UNMARKABLE` included, for `deriveFields`);
    `SpecLinkValidator` with the fixes `deriveFields` will read
    (`SpecLinkFix`, recording the order an added row's values and a derived
    list's places are written in) and its value readers;
    `SpecLinkValidator.expandPattern`, `resolvePlaceAt`, `resolveLinkPlace`,
    `linkIds`, `linkFieldOf`. `SpecValidator.derivedNumbers`
    (`SpecDerivedNumber`) gives the values `countOf`, `productOf` and
    `rankOf` call for. Fixes, messages and derived numbers agree with the
    JavaScript, Python and Go runtimes on every link-validation case.
  - Typed values and references holding inline marks read as their old value
    until decided (`SpecTypedValues.somTypedReading`, `somIsTypedField`; the
    parsers, the instance tier and the `@OneOf` discriminator, SOM §11.9.3).
    A headline takes inline marks under the reserved field
    `SpecReviewAnnotations.K_SPEC_HEADLINE_FIELD`, never a comment or
    question block.
  - The conformance runner replays `link_reader_cases.json`,
    `link_validation_cases.json` and the `typedCases` of
    `inline_mark_cases.json` / `change_mark_cases.json` (1862 -> 2089
    checks); `SpecPlaceTest` and `SpecLinkValidatorTest` are new.

- **The merge back** (SOM §11.10), as Dart, TypeScript, C, JavaScript and
  C++ have it: `SpecStripMerge.mergeStrippedValue` merges the edited text of
  one value onto its original, each piece the strip removed put back where
  the edit left its neighbours, after an edited run (`SpecStripMergePlaced`,
  for an author to check) or refused as a conflict (`SpecStripMergeConflict`:
  `crossesBoundary`, `sentenceRemoved`, `stripTextEdited`, `unplaceable`,
  `notation`, `annotations`, `changedBothSides`, `notStrippedBack`,
  `newFinding`), into a `SpecStripValueMerge`. `SpecStripMerge.merge(original,
  edited, options)` merges a whole edited `.readable.md`
  (`SpecStripMergeOptions`: the model, and optionally `schema`, `rootType`,
  `options`, `currentRevision`, `base`, `loadBase`, `fileStem`,
  `documentFiles`): the readable header names the switches, a stale original
  (`currentRevision`) merges three ways from the original at the export
  (`base`, or `loadBase`; `SpecStripMerge.gitShowFile` reads it from git with
  a `ProcessBuilder`), structural edits are refused (`SpecStripMergeRefusal`),
  a wrapped one-paragraph value read back on one line is no edit (SOM §11.4
  rule 13), and the merged document must change only the merged values, strip
  back to the edited text and add no finding (`SpecStripMergeResult` with
  `merged`, `report()` and `exitCode()`; `SpecStripMergedValue`;
  `SpecStripMerge.specStripMergeLabel`).
  `SpecReviewAnnotations.annotationIssuesText` lists a value's malformed
  review annotations. The conformance runner reads `strip_merge_cases.json`
  (`valueCases`, `documentCases`); `SpecDocumentMergeTest` covers the merge
  over the strip corpus, text beyond ASCII and the base read from a scratch
  git repository.

- **The strip of a document** (`SpecDocumentStrip`, SOM §11.10):
  `SpecDocumentStrip.strip(document, options, …)` strips every value —
  content, form-field values and stored headlines — into a copy. Given a
  model (and, optionally, its DocSpecs schema, the root type, the file names
  references link to and a `SpecReadableSource`) it applies the emptying rule
  (a value whose strip would add an instance or schema finding is stripped
  with `SpecStripOptions.keeping()` instead, or left as it was,
  `SpecStripKept`), removes the list items left with nothing
  (`removedItems`), numbers the appendix through the rendition (each
  `SpecAppendixEntry` with its `value`, a `SpecStripValueRef`), renders the
  readable rendition with the appendix *Notes* after
  `<!-- readable-appendix -->` (with links back under `appendixReferences`)
  and checks that it reads back and adds no finding (`SpecStripFinding`).
  `SpecStripResult` carries the stripped document, the changed values
  (`SpecStrippedValue`), the counts and `report()`.
  `SpecReviewAnnotations.stripped()` is the strip with `drop: [comments]`,
  headlines included. `SpecDocument.rootToExport` names the root an export
  takes. Dropping or unmarking `linked` or `derived` leaves the linked
  markers (SOM §11.11) or the generated parts (SOM §11.12) out of the
  rendition.

- **The readable header and styled-div headings** (SOM §11.1, §11.2):
  `SpecReadableHeader.format` / `parse` write and read
  `<!-- readable: drop=…; unmark=…; appendix=…; appendix-references;
  headings=divs; of=<file>@<revision>; commit=<sha>[+dirty] -->`
  (`SpecReadableSource`). `SpecDocumentMarkdown` takes `headingDivs` and
  `readableHeader` in its six-argument constructor: the header is written
  after the docspec line and every section deeper than level six as a
  `<div class="heading<N>" …>` line, its title HTML-escaped
  (`headingDivIndent`); a value line shaped like such a div is escaped
  `\<div …` (`escapableDiv`). The parser skips the readable header before the
  root heading (`SpecMarkdownResult.readableHeader`), reads no further than
  the appendix marker (`APPENDIX_MARKER`) after one, and reads styled-div
  headings (`headingDiv`); `DocSpecsDocument.parse`, and with it the DocSpecs
  validator, skips the header and the appendix too. The conformance runner
  reads `headerCases` and `documentCases` of `strip_cases.json` and runs the
  three `readingView` import cases of the readable header and the styled-div
  headings; `SpecDocumentStripTest` covers the div writer, the appendix and
  the report.

- **The strip of a value** (`SpecDocumentStrip`, SOM §11.10):
  `SpecDocumentStrip.stripNotationText(value, options)` drops, unmarks or
  moves to an appendix the secondary prose of the kinds `SpecStripOptions`
  names (`provenance`, `trace`, `editorial`, `aside`, `linked`, `derived`,
  `comments`; `SpecStripOptions.fromNames` reads the user's lists and throws
  `SpecStripUsageError`), then the whitespace the removals leave. The result
  (`SpecStripTextResult`) carries the counts per kind, `marksDropped`, the
  appendix entries (`SpecAppendixEntry`) and every removed piece with its
  UTF-16 anchor and origin (`SpecStripPiece`); a value with a notation error
  is refused unchanged. `SpecReviewAnnotations.countAnnotationsText` counts
  the review annotations `stripAnnotationsText` removes. The conformance
  runner reads `cases` and `usageCases` of `strip_cases.json`.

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
  runs the 15 `readingView` cases of `markdown_apply_cases.json`;
  `SpecDocumentMarkdownRejectedKeptTest` covers the re-import of a kept
  document.

- **The Markdown emitter writes the reading view's tables** (SOM §11.4,
  §11.5), as Dart and TypeScript do: form tables `| TomSpecField | Value |`
  between `Field:` paragraphs, record tables in a `::: {.records}` div,
  reference lines in a `::: {.refs}` div (reference ids as links to their
  section), section tables `| Section | TomSpecField | Value |`, and an HTML
  anchor in every heading (`<a id="ID"></a>`, qualified below a list item and
  in a `@SameAs` copy, SOM §11.2). A value that cannot be one table cell (a
  `multiParagraph` field, several paragraphs, a block, a line shaped like a
  layout header) stays a `Field:` paragraph; a wrapped one-paragraph value is
  one cell (`SpecDocumentMarkdown.wrappedParagraphJoined`, SOM §11.4 rule 13).
  A second constructor, `SpecDocumentMarkdown(model, document, fileStem,
  documentFiles)`, names the files a reference to another root links to. The
  conformance runner's emitted layout is `tables`: the export is held to
  `expected.tables.md` and `answer_cases.json` / `codespecs_gate_cases.json`
  are read from their `expectTables` results.
- **The DocSpecs validator reads the reading view** (DocSpecs specification,
  List Bodies): form tables give a section's fields (a field missing from table
  and paragraphs is `missingRequiredField`, a pattern mismatch points at its
  row), `refs` lines and `records` tables become a list's virtual items
  (counted towards `min-count`, the container passes `max-text-length 0`; a
  record table reads the item type's own form only), section tables give
  children's fields at their rows (`unknownSection` for a row naming no
  child), styled-div headings `<div class="heading7">` count at their level and
  a `heading6` div is content; a heading's own anchor is stripped from its
  title (`DocSpecsDocument.stripOwnAnchor`). Two new rules:
  `DocSpecsViolation.RULE_MALFORMED_BLOCK` (`malformedBlock`) and
  `RULE_UNKNOWN_FIELD` (`unknownField`). A leading `linked` marker and
  `derived` block of a body are not read as text, and an empty body passes the
  text-length bounds (only `text-required` asks for text). The conformance
  runner runs the 25 `readingView` cases of `docspecs_cases.json`.
- **The Markdown parser reads the reading view's table layout** (SOM §11.4,
  §11.5): form tables `| TomSpecField | Value |` (a code span holding `\|`,
  reference links read as their link texts, the prose before and after a
  table as the form's preamble, a slot marker before a form table), record
  tables in a `::: {.records}` div (an `Id` column, a `Title` column or none,
  `<br>` titles), reference lines in a `::: {.refs}` div, section tables
  `| Section | TomSpecField | Value |`, and heading anchors `<a id="ID">`
  equal to the id or its qualified form removed from the title. Two new
  rejection reasons in `SpecMarkdownRejectReason`, `UNKNOWN_FIELD`
  (`unknownField`: a row or a records column naming no field) and
  `MALFORMED_BLOCK` (`malformedBlock`: a table without its delimiter row, a
  row of another cell count, a field given twice, the malformed `refs` and
  `records` divs); the older `Field:` layout reads as before.
  `SpecDocumentMarkdown.LAYOUT_TABLE_HEADER` is the pattern of a layout
  table's header line. The emitter escapes a value line shaped like a layout
  table header with one space, which the parser removes. The conformance
  runner reads the 28 `readingView` cases of `markdown_import_cases.json`
  that are not the readable header's or the styled-div headings', and lands
  `expected.tables.md` in the document the `Field:` golden lands.
- **The reading notation's scanner** (DocSpecs specification, Reading
  Notation RN-1 … RN-13): `SpecNotation.scanNotation(text, tomSpecs)`
  returning a `NotationScan` — the value's fenced divs, bracketed spans and
  citation shapes as `NotationElement`s (kind, classes, id, attributes, UTF-16
  ranges, lines, nesting) and its `NotationFinding`s (`NotationFindingCode`,
  `notationSeverity`), with `registeredNotationKinds`. The embedded DocSpecs
  validator reports its nine notation rules (`unclosedDiv`, `unclosedSpan`,
  `strayClosingFence`, `divWithoutKind`, `unknownKind`, `annotationInsideDiv`,
  `divInsideAnnotation`, `markAcrossNotation`, `rejectedBlock`) per value: a
  section's own body, and with the new constructor
  `DocSpecsValidator(schema, true)` (which `validateSpecDocument` uses) each
  form field's value apart; a div without a class and an unregistered kind are
  reported only then. The conformance runner reads both tables of
  `notation_cases.json` and runs the reading view's rejected-block case of
  `docspecs_cases.json`.
- **The form-field meta's `multiParagraph` flag** (`Field.multiParagraph`, a
  value of paragraphs or blocks): read from `spec_model.meta.json` into
  `FormFieldSpec` and `SomFormFieldMeta` beside `code`, carried by the
  bridge, written into the generated `_v0` meta tree, and compared — with
  `code`, which it did not compare before — by `SpecMetaDiff.somMetaNodeDiff`.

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
- `SpecImpactWalk`: the impact walk of the `tom_specs` change mode — `specImpactWalk`, `specImpactLevel`, `specImpactDocumentFiles`, `specImpactWalkMarkdown` (`impact_walk_cases.json`). The routing verdict is shared with the extractor as `CodeSpecsRouting.codeSpecsClassRouting` / `codeSpecsFieldRouting`.
- `SpecTypedValues.somFormatDouble` writes a finite double in the one layout
  of every runtime (`10000000.0`, `0.0005`, `1e+21`; it wrote `1.0E7`,
  `5.0E-4`, `1.0E21`) (`typed_value_cases.json`).
- `markdown` is a standard emitter (`SpecGenerationUnits.SPEC_STANDARD_EMITTERS`: `openapi`, `jsonschema`,
  `icu`, `asyncapi`, `markdown`): a generation unit may name it, and the
  validator no longer reports it as unknown. It is the IR's Markdown rendering
  (`tomspecs :ir-emit --standard markdown`, DocSpecs `irspecs-md/1.0`).
- Public, as TS exports them: `SpecDocumentYaml.writeHeader`,
  `SpecDocumentMarkdown.codeSpecOf` / `unitsOf`, and
  `CodeSpecsExtract.codeSpecsYamlString` (was the package-private
  `yamlString`).
- Tests: `SomFacadeEditabilityTest` (the port of TS
  `som_facade_editability_test.ts`: a generated root's static
  `editabilityFor` and its constructor version check, 8 checks) and
  `SpecPublicHelpersTest` (the helpers above, called from outside the package).
- A double literal that overflows to infinity (`1e400`) reads as no value, as
  `NaN` and `Infinity` do (`typed_value_cases.json`).
- Typed values read as the TypeScript runtime does (canonical, decision
  tspubnondart20 (a)): the text is trimmed, `NaN`, `Infinity`, hexadecimal
  and other text outside the int / decimal literal grammar read as `null`.
- The typed YAML reading (the `review:` pass) parses a JSON flow map `{...}` as
  a map, as TS and Dart do; it stayed a string.

## 1.12.0

- `SpecReviewMerge.mergeReviews`: the question proposing a guest reviewer offers three answers —
  (a) yes, from now on (recommended), (b) yes, the next round only, (c) no
  (SOM §11.9.9), as in the eight other runtimes and the review-merge corpus.
- Moves in lockstep with `tom_specs_model` 1.12.0 (an entity's datasource,
  schema and tenancy in `DAENT-IDEN`; `TDIP` routed to dataAccess as well).

## 1.11.0

- The generation units carry the standard emitters they ship
  (`SpecGenerationUnit.emitters`, `SpecGenerationUnits.SPEC_STANDARD_EMITTERS`),
  and validation phase 8 reports `unitEmitterUnknown` for an emitter that is
  none of `openapi`, `jsonschema`, `icu`, `asyncapi`, as in
  `tom_som_dart_runtime` 1.11.0.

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
  `unitsPaths()`; the facade's `$units()` / `$units(value)`. The heading
  comment carries it after `codeSpec` (`units="a,b"`), the YAML node a
  `units:` key after `codeSpec:`, the snapshot a `units` key after
  `codeSpecs`; Markdown apply, list moves, prefix purge, assembly and review
  merge carry it as they carry `codeSpec`.
- Validation phase 8 (generation units): `unknownUnit`, `unitsUnrouted`,
  `duplicateUnitId`, `unitBuildsNothing`, `unitAreaMalformed`. The register is
  recognised by `@NoArtifact(generation)` with the form field `unitId` (a
  mapping by `area`), never by class name.
- CodeSpecs extract entries carry `units`, the nearest stored units at the
  entry's section or above: `units: [..]` after `routingNote` in the YAML, a
  `- units:` line after the routed-by line in the Markdown, each only when
  set; the reader reads it back. `formatVersion` stays 3.
- `SomNode.$headline(null)` and `$codeSpec(null)` clear the store, as in every
  other runtime; they used to do nothing.

## 1.8.1

- No change of structure: the chain moves with `tom_som_dart_runtime` 1.8.1
  (the Dart-only process-check library `spec_checks.dart`). This runtime is
  unchanged.

## 1.8.0

- Plain scalars (SOM §12.5): whether a non-text value (int/double/bool, enum
  member name, scalar list item) is written as a plain one-line scalar is now
  an explicit rule, `SpecDocumentYaml.isPlainYamlScalar` (public), the same as
  Dart's `isPlainYamlScalar`, instead of a re-parse with the hand-rolled
  reader, which let through plain scalars standard YAML rejects (`a: b`, a
  leading backtick). A value holding a colon followed by a space or a space followed by `#`, ending with `:`, starting
  with an indicator, or a core-schema null/bool/number not in its canonical
  print (e.g. `True`, `007`, `1e3`, `1.10`, `-0`, more than 15 digits) is
  written as a block scalar; every runtime writes the same bytes.
- Question and team-answer times (SOM §11.9.2, §11.9.10): a question header
  may carry its time after the id, `**❓ BQ-1 (2026-11-07T14:05+01:00) —
  topic:**`, and the team answer in its label, `**Answer
  (2026-11-07T14:05+01:00):**` (a parenthesis holding only a time is the team
  answer). `insertQuestion` and `insertQuestionAfterComment` have overloads
  with a trailing `at` and write the header time; `setAnswer` without an
  author writes the team answer with a time (reopening writes `**Answer:**`);
  `formatQuestionBlock` has an overload taking `changedAt`. A question lists
  `changedAt` (header) and `answerChangedAt`; `reviewTeamAnswerTimes` is new,
  and `mergeReviews` gives a copy's team answer its time when it writes it as
  an individual answer. A header parenthesis holding no time is malformed.

## 1.7.4

- Change times (SOM §11.9.10): comment headers, attribution tokens and
  individual answers carry the time of their last change next to the author
  (`(Alexis, 2026-11-07T14:05+01:00)`, `{@alice 2026-11-07T14:05+01:00}`,
  `**Answer (alice, 2026-11-07T14:05+01:00):**`). `insertComment`,
  `editComment`, `commentChange`, `editMarkComment`, `setMarked`,
  `markAgainst` and `setAnswer` (with an author) write it, from a new `at`
  overload or the new `clock` of `SpecReviewAnnotations`; `setMarked` keeps
  the token of a mark it writes again unchanged, and `setMarked` /
  `markAgainst` take an `author`. `changedAt` on `SpecReviewAnnotation`,
  `SpecMarkEntry` and `SpecIndividualAnswer`; `mergeReviews` carries a copy's
  times over. New: `normalizeReviewTime`, `isReviewTime`, `systemReviewTime`.
- Edge spaces after punctuation (SOM §11.9.3): whitespace written inside a
  change mark beside the text a decision keeps is kept as one space after
  `.,;:!?)]}` and before a word or `(` / `[`, so accepting
  `sentence.{++ Next sentence.++}` gives `sentence. Next sentence.` rather than
  `sentence.Next sentence.`. A mark written without it stays joined.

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
  `editMarkComment`, `SpecReviewAnnotations.decideAllMarksText`. A malformed
  quote is an `annotationMalformed` finding.

## 1.6.2 – 1.7.1

- Team reviews (SOM §11.9.8): `SpecReviewAnnotations` reads attribution
  tokens after marks (`authors` and `votes`, `SpecMarkVote`, in `list()` and
  `listMarks()`; the token goes with its mark on every decision), individual
  answers (`answers`, `SpecIndividualAnswer`; the question's text ends before
  them), conflict blocks (kind `CONFLICT`, `SpecConflictAlternative`,
  `decisionLetter()`; `paragraphs()` marks them) and `open:` answers and
  decisions (`unresolved()`). `counts()` adds `unresolvedQuestions`,
  `conflicts` and `openConflicts`. `setAnswer(id, answer, author)` writes a
  member's individual answer by the grouping rules. `removeAllAnnotations()`
  applies every decided conflict (`conflicts` in its report,
  `SpecConflictOutcome`) and refuses while one is open, unresolved or
  malformed. `validate()` reports the team findings. The JSON forms take
  `toJson(true)` for the members the team cases pin. New public API:
  `SpecReviewAnnotations.formatConflictBlock`, `isReviewMemberId`.
  Conformance: `team_annotation_cases.json`.

- Merging reviewed copies (SOM §11.9.9), `SpecReviewMerge`:
  `mergeReviews(base, copies, options)` merges a `SpecDocument` (by model
  path, list items by section id; added items, structural conflicts and the
  draft revision entry included) or a plain annotated Markdown `String` (by
  heading path) and returns `SpecReviewMergeResult` (`merged`, `report`:
  `SpecReviewMergeReport`). Inputs: `SpecReviewedCopy`, `SpecReviewMember`,
  `SpecReviewMergeOptions`. A copy that does not fit the base throws
  `SpecReviewMergeError`. Conformance: `review_merge_cases.json`.

- `SpecReviewAnnotations.paragraphs(path, field)` lists a value's
  paragraphs (`SpecParagraph`: index, start and end line, text, and the
  annotation kind when the paragraph is an annotation block). The index is
  exactly what `afterParagraph` of the inserts takes, by the one rule of SOM
  §11.9.1 "Paragraphs". New public type: `SpecParagraph`. Conformance: the
  `paragraphs` op of `annotation_cases.json`.

- Question options (SOM §11.9.2): `SpecReviewAnnotations.list()` reads a
  question's options (`- (a) …`, the recommended one bold, `- **(b)** …`,
  continuation lines joined) into `options`, its `recommended` letter (the
  bold option, else the option that says "recommended", else the letter of a
  `*Recommendation:*` line) and `answerLetter()` (a leading `(b)` or `**(b)**`
  of the answer); the JSON form carries `options`, `recommended` and
  `answerLetter`. `SpecQuestionDraft.recommended` makes `formatQuestionBlock`
  write that option bold. New public type: `SpecQuestionOption` (`letter`,
  `text`, `bold`).

- Extracting answers for a step folder (SOM §11.9.7): ports the Dart
  `spec_answers` module. `SpecAnswers.extractAnswers(model, doc, label, path)`
  lists every question (answered or open), comment and inline mark of a
  document or subtree with its section-id chain and its line in the Markdown
  rendition, in rendition order; `SpecAnswers.renderAnswers(extracts,
  options)` writes the step folder's `answers.md`. New public types:
  `SpecAnswers`, `SpecAnswerKind`, `SpecAnswerEntry`, `SpecAnswerCounts`,
  `SpecAnswerExtract`, `SpecAnswerRenderOptions`. The conformance runner runs
  `answer_cases.json`.

- Writing changes as inline marks (SOM §11.9.3): the static
  `SpecReviewAnnotations.markChangeText(old, new)` diffs by line, then by
  word, merging changes at most two words apart, so accepting all marks gives
  `new` and rejecting all gives `old`. Words are never split and code is never
  marked. `setMarked` (a second edit updates its mark) and `markAgainst`
  (against an earlier version) apply it to a value. New public type:
  `SpecMarkedChange` (`text`, `exact`). The conformance runner runs
  `change_mark_cases.json`.

- Reviewing inline marks (SOM §11.9.3): `SpecReviewAnnotations` gains
  `revision`, `listMarks`, `decideMarks` (accept / reject / leave in one
  write, refused on a stale revision or an unknown id), `acceptAllMarks` /
  `rejectAllMarks` under a path, `removeAllAnnotations` and the static
  `applyInlineMarksText`. Each operation returns a `SpecMarkReport` for the
  decision log. New public types: `SpecMarkDecision`, `SpecMarkEntry`,
  `SpecMarkOutcome`, `SpecMarkIssue`, `SpecMarkReport`. Accepting and
  rejecting (also `applyMark`) follow the whitespace rules: words never join,
  no double space or space before punctuation, and a whole-line mark leaves no
  blank line. Malformed marks are left as written and reported. The
  conformance runner runs `inline_mark_cases.json`.

- Review annotations (SOM §11.9): `SpecReviewAnnotations` ports the Dart
  reference. It lists the comment blocks, question blocks and CriticMarkup
  inline marks of a document's content and form-field values in document order
  (`list`, `counts`) and edits them in place, byte-stable outside the
  annotation it touches (`nextCommentId`, `assignCommentIds`, `insertComment`,
  `insertQuestion`, `insertQuestionAfterComment`, `setAnswer`, `editComment`,
  `resolve`, `applyMark`, `stripped`, and the static `stripAnnotationsText`,
  `formatCommentBlock`, `formatQuestionBlock`). Positions are 0-based lines
  within the value. New public types: `SpecReviewAnnotation`,
  `SpecReviewAnnotationKind`, `SpecMarkKind`, `SpecQuestionDraft`,
  `SpecReviewAnnotationCounts`, `SpecReviewAnnotationError`.
  `validateDocument` gains a last group, ordered by path, with three new codes:
  `SpecValidationCode.ANNOTATION_MISPLACED` (`annotationMisplaced`),
  `ANNOTATION_MALFORMED` (`annotationMalformed`) and `DUPLICATE_ANNOTATION_ID`
  (`duplicateAnnotationId`). The conformance runner runs
  `annotation_cases.json`; the guide is `doc/review_annotations.md`.

- Single-reference fields (uamtc17): `FormFieldSpec.multiple` reads the meta's
  `formFields[].multiple` (absent → false). In the reference phase of
  `validateDocument`, a `refersTo` field that is not `multiple` and holds more than
  one comma-separated id gives the new `SpecValidationCode.MULTIPLE_REFERENCES`
  (`multipleReferences`) at the form path, checked before the registry-scope
  test; every id is still resolved, so dangling ones are also
  `danglingReference`. Verified by the `multipleReferencesInSingleField` and
  `everyDanglingIdOfAList` validation cases.

- Required form fields (uamtc16): `validateDocument` reports the new
  `SpecValidationCode.MISSING_REQUIRED_FIELD` (`missingRequiredField`) in its
  form-section step: for every form path the document holds that resolves to
  a form, each field the model declares `required` (in declared order) whose
  value is absent or empty after trimming gives one error at that form path.
  Verified by the `requiredFieldsFilled`,
  `missingRequiredFieldInListItemForms`, `missingRequiredFieldInMemberForm`
  and `unknownFormField` validation cases; the conformance model now has 15
  classes.

- Derived values (uamtc10): `FormFieldSpec.productOf` and `rankOf` (read from
  the meta's `formFields[].productOf` / `rankOf`, empty / `null` when absent).
  `validateDocument` gains a step after the count check: a `productOf` field
  must hold the product of its operands (a field of the same form, or
  `FORMSID.field` of the sibling form at `<owner>/FORMSID`; an enum operand
  counts as its 1-based position), to the precision the stated number is
  written in, and a stated value that is no number is reported even when an
  operand is empty. A `rankOf` field ranks the instances of its form by the
  named score, highest first: over the instances with both filled the ranks
  are 1 to n, each once, and no instance ranks below one with a lower score.
  Both report the new `SpecValidationCode.DERIVED_VALUE_MISMATCH`
  (`derivedValueMismatch`), ordered by form path; such fields are no longer
  reported as `valueTypeMismatch`. A `countOf` target written `./X` now counts
  only the entries beneath the section holding the form. Verified by the
  `derivedValuesMatch`, `productMismatch`, `rankOutOfOrder`, `rankDuplicate`
  and `scopedCountMismatch` validation cases.

- Exact markdown round trip (SOM §11.3, §11.6, §11.7, §12.4). A body region
  whose units the parser would otherwise bind elsewhere carries slot markers
  (`<!-- slot: <rel> -->`, `.` for the owner): text written after anything
  else or not aimed at the region's default slot, a form preamble that is not
  the default target, and a form sharing a field label with another form of
  the region. The parser sends the text after a marker to the named slot (a
  marker naming no slot stays text) and joins repeated parts with a blank
  line. In a region with any form, every label-shaped text line is escaped by
  one leading space and unescaped on import. A headline's line breaks are
  written as `<br>` in the heading and read back as `\n`. Blank-line runs
  inside a value are kept: neither the markdown emitter nor the YAML encoder
  collapses them any more (`SpecDocumentYaml.dedupEmptyLines` stays as a
  helper). Bodies that parsed correctly without markers render as before.
  Pinned by the regenerated corpus (the new `Mixed` class).
- `SpecDocument.hasValuesUnder` answers from a lazily built prefix index
  instead of scanning every stored key per call; rendering a large document is
  no longer quadratic. Every mutator drops the index; results are unchanged.

## 1.6.1

- Code fields (SOM §11.4 rule 8): a form field whose meta carries `code: true`
  (`FormFieldSpec.code`, `SomFormFieldMeta.code`, new overloaded constructors
  carrying the flag; the existing ones default it to `false`) is written as an
  inline code span when its value is on one line — delimited by one backtick
  more than the longest run inside it, padded with a space when the value
  begins or ends with a backtick or a space — and the markdown import unwraps
  the span again. A value written without a span is kept as written; a
  multi-line value keeps the plain rendering. Pinned by the regenerated corpus
  (`expected.md`, the new `Demo.details.pattern` and `Card.content.selector`
  fields, and the new `markdown_import_cases.json` cases).

## 1.5.0

- Released in lockstep with `tom_specs_model` 1.5.0. Two changes break a caller: the YAML decode's `review` is null when the file has no `review:` key (check for null where it was read as a map), and the model renames two section ids (see `tom_specs_model` 1.5.0).

- The CodeSpecs gate record carries Stage B's gap lines: an `insufficient` entry may hold `gaps:`, each a `CodeSpecsGateGap` with `sectionId`, `required` and `carrier` (`<section-id>.<field>`) and its `codespecs_prompt.md` §6.3 `line`. The reader refuses gaps on any other verdict, an unknown key in a gap, an empty field and a malformed carrier; the writer puts `gaps:` after `resolution`. Additive, so `formatVersion` stays 1. Pinned by new `codespecs_record_cases.json` cases.
- Markdown import stores a pattern-list item's heading id even when it equals the positional pattern default (`UCE-USER-1`), so the id survives a later move or insert and a document's `.md` imports to the same memory as its `.yaml` (SOM §11.5). A pattern-less list's `<member>-<n>` id stays positional. Pinned by the regenerated corpus (`state.json`, `expected.docspecs.yaml`) and each v0 package's Meridian import test.
- `CodeSpecsExtractor` refuses a root that is a generation projection (D13, `CGP`) with a `CodeSpecsExtractError` naming the root, instead of answering every area with an empty extract (`codespecs_prompt.md` §5). New `SpecModel.isGenerationInput` answers that from the root class's `@CodeSpecsProjection` marker, never from a type name. Pinned by two new `codespecs_extract_cases.json` root cases.
- DocSpecs findings name their document path: `SpecDocumentMarkdown.exportRootWithMap` / `SpecDocument.toMarkdownWithMap` return a `SpecMarkdownRendition` (the `toMarkdown` text plus a 1-based heading line → document path map, `pathAtLine`), and the new `SpecSchemaValidation.validateSpecDocument(model, document, schema, rootType)` renders, validates and sets each `DocSpecsViolation.path` from that map (SOM §14).
- Typed fields (`int`/`double`/`num`/`bool`, nullable too): new `somScalarBase` / `somTypedTextReadable`; `setValue`/`setFormValue` refuse a string the type cannot read, `value`/`formValue` throw an `IllegalStateException` on such stored text instead of answering null, and `validateDocument` reports it as the new code `valueTypeMismatch` (scalar leaves and non-enum, non-`countOf` form fields; SOM §9).
- YAML encode: a document with no values writes `document:` + `<root key>: {}` (indented two spaces) instead of `document: {}`, keeping the root key that records which document root the file is (SOM §12.3 rule 4); decode still accepts `document: {}`.
- Query engine: a list item's section id (the `sectionIdExact` / `sectionIdPrefix` filters and the projection's `sectionId`) is the item's own effective id — stored id, else the list's `@SectionIdPattern` with its 1-based position, else `<list>-<position>` — so a list's own id matches only the list (llm_and_d4rt_tools.md §6).
- Markdown import: a section whose owner has only form slots (e.g. a class-level `@Form` on `content`) binds its prose as that form's preamble — the `content` form slot, else the first — with label-shaped lines unescaped, instead of storing it on the owner's path (SOM §11.6).
- `CodeSpecsAreaCatalog.fromJson` rejects a slice, step or area row missing a numeric `number`/`slice` or a non-empty `code`/`part` with an `IllegalArgumentException` naming the row (slices no longer read 0); the row helpers are shared by every catalogue table.
- The `review:` pass types its plain scalars by the YAML 1.2 core schema and writes them back canonically (SOM §12.5): ints up to 64 bits (`Long` beyond `int`, a `Double` beyond 64 bits — previously a `NumberFormatException`), hex/octal ints, `.inf`/`-.inf`/`.nan`, and floats in the shortest round-tripping digits laid out like JavaScript (`3.0`, `1e+300`) via the new `SpecDocumentYaml.reviewScalar` / `formatFloat`.
- YAML decode: `SpecYamlContents.review` is `null` when the file has no `review:` key and a map (empty for `review: {}` or a bare `review:`) when it has one, so decode → encode no longer adds `review: {}` to a file without a review pass (SOM §12.1).

## 1.4.1

- No change of its own: released in lockstep with `tom_specs_model` 1.4.1.

## 1.4.0

- Moving a list item: `SpecDocument.moveListItem(model, itemPath, toIndex[,
  toList])` reorders a list item, or moves it into another list of the same
  element class; the section id is the identity and the path the position.
  Every affected list is renumbered to `<list>-1..n`, every value under each
  item (content, forms, headlines, codeSpecs, nested lists, stored ids) is
  re-keyed with it, and an anonymous item whose positional id changes has its
  old id stored. The result is a `SpecListItemMove` (`path`, `renamed`,
  `pinnedIds`). Refusals change nothing: not a live list item, a `toList` that
  is no model list, a different element class, or a stored id that does not
  fit the destination `@SectionIdPattern` throw `IllegalArgumentException`; a
  stored id already used in the destination throws `SpecSectionIdCollision`;
  a `toIndex` out of range throws `IndexOutOfBoundsException`.
  `SpecDocumentYaml.rekeyReview(review, renamed)` re-keys a `review:` pass with
  the move's `renamed` map. Verified against `list_move_cases.json`.

- Stated counts: `FormFieldSpec.countOf` (read from the meta's
  `formFields[].countOf`, empty when absent) names the entries a form field's
  value counts — `X` (every list item whose element class carries
  `@SectionId(X)`) or `X.f=v` (those entries one of whose own forms holds `v`
  in form field `f`), summed over the targets. `validateDocument` reports the
  new `SpecValidationCode.COUNT_MISMATCH` (`countMismatch`) after the reference
  check when a non-empty stated value is not a whole number or not the number
  of entries the document holds; a target outside the document's registry
  scope skips the field. Verified by the `countMatches` / `countMismatch`
  validation cases.

- Assembling one document from fragments written in parallel:
  `SpecDocument.assemble(fragments)` (also `SpecDocumentAssembly.assemble`)
  takes an ordered `List` of (name, document) `Map.Entry` pairs — or a
  name → document `Map`, in its iteration order — and merges the fragments'
  `toJson` stores. The merge is refusing: a content path, headline or
  code-spec location two fragments both write, a form field two fragments both
  fill (two fragments may fill different fields of one form), or a list two
  fragments both hold is a `SpecAssemblyOverlap` (`store`, `path`, `field`,
  `fragments`, `message()`), and a `SpecDocumentAssembly` with any overlap has
  a null `document` (`ok()` is false). Overlaps are reported in store order
  content, forms, lists, headlines, codeSpecs, then by path. A fragment name
  given twice throws `IllegalArgumentException`. Verified against
  `assembly_cases.json`.
- CodeSpecs: the Stage-A gate (`codespecs_prompt.md` §4, A1–A5) as one
  `CodeSpecsGate(model, document, catalog, schema[, rootType]).run()`
  returning a `CodeSpecsGateReport` (`results` A1..A5 in order, `extracts`
  when A3 passed, `passed()`, `findings()`, `get(check)`). Every check runs;
  one that cannot run is reported not run, with its reason, and never passes.
  A1 renders the document with `toMarkdown` and validates it with
  `DocSpecsValidator`; A2 is `validateDocument`; A3 collects every unrouted
  class from the non-strict `routings()` walk (or the root-resolution error)
  and only then runs `extractAll()`; A4 checks each required marker argument's
  source (with `when` and `resolvesTo`); A5 checks each carrier against the
  model. New `CodeSpecsGateCheck` (`label()` = `A1`..`A5`),
  `CodeSpecsGateCheckResult`, `CodeSpecsGateFinding`. The area catalogue reads
  the optional `gate` block: new `CodeSpecsFieldRef`,
  `CodeSpecsRequiredArgument`, `CodeSpecsCarrier`, and
  `CodeSpecsAreaCatalog.requiredArguments` / `carriers` / `hasGateTables`; a
  gate row missing a required cell throws an `IllegalArgumentException` naming
  the row. Pinned by the corpus table `codespecs_gate_cases.json`.
- CodeSpecs: reading a Phase-4 run back. `CodeSpecsExtract.fromYaml(text[,
  source])` is the inverse of `toYaml` (byte-identical round trip for every
  extract the extractor writes): it requires `formatVersion` 3 and a non-empty
  `area.code`, reads every other absent key as empty, strips a leading
  `CodeSpecPart.` from `area.part`, and refuses a wrong-typed key or a
  `document.entryCount` that disagrees with the entries. New
  `CodeSpecsGateRecord` (`gate.verdicts.yaml`, format 1): the constructor
  checks the shape (CE-* areas named once, `resolution: descoped` only on an
  insufficient area), `fromYaml` also refuses unknown keys and other format
  versions, `toYaml` is byte-stable, plus `verdictFor`, `checkAgainst(catalog)`
  and `withVerdict`. New `CodeSpecsGateVerdict`, `CodeSpecsGateEntry`,
  `CodeSpecsExcludedArea`, and `CodeSpecsExtractSet.fromFiles` /
  `fromDirectory`, which scope an ordered set of extracts by its gate record
  (in scope iff `sufficient`; the record must be total; `not applicable` with
  routed entries and an undescoped `insufficient` are errors) and expose
  `byArea`, `entriesForSection` and `entriesAtPath`. Every reader throws the
  new unchecked `CodeSpecsRecordError`. Pinned by the corpus table
  `codespecs_record_cases.json`.
- CodeSpecs: the area catalogue carries the `codespecs_mapping.md` §4.4.6
  authoring-step table. New `CodeSpecsStep` (`number`, `title`, `slice`,
  `placedBy`, `areaCodes`; `number` and `slice` are required and throw an
  `IllegalArgumentException` naming the row) and `CodeSpecsAreaCatalog.steps`,
  read from the optional `steps` key — a catalogue without it loads with no
  steps. `stepNumbered(n)` returns a step or `null`; `stepsFor(area)` returns
  the steps for `area.authoringSteps` in that order, skipping numbers the
  catalogue does not carry. Pinned by `stepCases` in
  `codespecs_extract_cases.json`.
- DocSpecs: `DocSpecsDocument.replaceSectionBody(text, sectionId, body)`
  returns the text with one section's own body (up to its first child heading)
  replaced and every other byte kept; the region is found by the fence-aware
  `parse`, and the new region is the body without leading/trailing blank lines
  between two blank lines (one blank line for an empty body). Throws
  `IllegalArgumentException` for an id naming no section or several, a body
  heading outside a fence, or a body that leaves a fence open. New
  `allSections()` lists every section depth-first. Pinned by the corpus table
  `docspecs_replace_cases.json`.
- YAML codec: the `review:` pass is written back. `SpecDocumentYaml.encode`
  takes an optional `review` map (written after the document pass by the new
  public `writeReviewPass`: entries sorted by path, fields sorted by name,
  identifier-like strings, booleans and numbers plain, other strings as
  self-verified block scalars, an empty map as `review: {}`), so decode
  followed by encode keeps a reviewed document byte for byte. The new static
  `staleReviewPaths(model, document, review)` lists the review paths that no
  longer resolve — unknown paths and paths through a removed list item.
  `decode` reads the review pass with typed scalars (`Yaml.parse(text, true)`:
  booleans, nulls, floats, JSON flow lists); the document pass stays untyped.
  Pinned by the corpus table `yaml_review_cases.json`.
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
- Markdown import: `SpecDocument.applyMarkdownResult(result[, allowRejections])`
  applies a parsed import as a full overwrite of the roots it covers (SOM
  §11.7) — every value under each root prefix is removed, then the parsed
  content, forms, lists, headlines and codeSpecs are written; other roots are
  kept. A result with rejections is refused with an `IllegalStateException`,
  leaving the document unchanged, unless `allowRejections` is true. The static
  `SpecDocument.fromMarkdown(text, model)` parses and applies into a fresh
  document in one call and returns a `SpecMarkdownImport` (`document`,
  `result`, `rejections()`). Pinned by the `markdown_apply_cases.json` corpus.

## 1.3.3

- Markdown export (SOM §11.4 rule 2): consecutive `@Form` field groups are now
  separated by one blank line, also after a multi-line value, so a markdown
  viewer renders each `FieldName: value` group as its own paragraph and a
  markdown list ending a value no longer swallows the next `Field:` line as a
  lazy continuation. Parse and the DocSpecs validator accept the layout with
  or without the separator; values round-trip unchanged. Exported `*.md` files
  gain blank lines inside form blocks — nothing else about the format moves.

## 1.0.0

- First packaged release of the generic Java SOM runtime.
- Version tracks the TomSpecs model version; the typed `tom_som_java_v0` facade
  pins the same version.
