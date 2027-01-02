# Changelog

## Unreleased

- The interface extract takes referenced entries from the other documents of
  the set (tom_specs rcyfin2): `SectionExtractInSet(model, doc, path, set)`
  looks an id the section's own document holds no entry of up in the other
  documents of the set, in the set's order with the Blueprint last (the
  document that is `doc` passed over); each document that gives entries is a
  `SpecExtractFragment` (`Name`, `RootType`, `Document` with only those
  entries kept, `Referenced`) in `SpecSectionExtract.Fragments`, and
  `External` lists only the ids no document holds. `SectionExtract` is the
  call without a set. The kept copy drops a list's trailing items outer lists
  first, in path order. `ExtractBodyDocuments` splits an extract's text at
  each `---` line; the dependency check compares the first document only.
  Pinned by the conformance tier `section_extract_cases.json`, the
  `dep_check_cases.json` case with a fragment of another document, and
  `tests/conformance_section_extract_test.go`.

- The YAML reader reads every line of a text or refuses it (tom_specs
  yamlstrict1): a line of a mapping without a key, and a line left after the
  top-level node (a dedent back past it), are a `*YamlSyntaxError` naming the
  1-based line (`line <n> cannot be read: <why>: <the line>`), no longer
  skipped. Skipping them read a block scalar ended by an unindented line as a
  shorter document, and a save dropped the rest. `YamlParse` and
  `YamlParseTyped` answer `(value, error)`, `YamlParseMap` `(*YamlMap, error)`;
  `DecodeYaml` refuses such a text with the `*YamlSyntaxError`. Pinned by
  `tests/yaml_test.go` (YR-1..5) and the conformance tier
  `yaml_reader_cases.json`.

- The candidates sync (`PlanCandidatesSync`) reads what blocks a candidate
  from the release documents' dependency changes, no longer from the
  Blueprint (model 1.32.0 removes its `dependencyChanges` fields): an entry
  of a release that is not withdrawn blocks the candidate of every feature
  it names in `neededBy.features`, of every feature whose target stage it
  names in `neededBy.stages`, and of every deferred item it names in
  `neededBy.deferred`, by its generated todos (`Generated`) that are still
  open; an entry that has none is the finding `unfiledDependency`, named
  `<product>@<version>#DEP-<n>`.
- `SpecDependencyChange.NeededByDeferred` reads `spec.neededBy.deferred`
  (dependency change 1.5, bundled); the release checks refer it into the
  Blueprint's deferred scope (`DFSCP`, `prmReference`), and the dependency
  check counts a deferred item of the Blueprint as a need (`depUnneeded`).

- `PlanCandidatesSync`, the candidates sync ported from the Dart reference
  (tom_specs 14_rcy4c): the plan `SpecCandidatesSyncPlan`
  (`candidates-sync-plan/1.0`) with `IsEmpty`, the options
  `CandidatesSyncOptions` (`Quest`, `Product`, `BlueprintSource`, the
  releases and the todo snapshot `SpecDepTodo`), `CandidatesSyncIDStem`,
  `CandidatesFileOf` and the constants. The conformance suite replays
  `candidates_sync_cases.json`, writing `golden/candidates_sync/go.log`, equal
  byte for byte to `dart.log`.

- `PlanDependencyUpdate` and `ApplyDependencyUpdate`, the dependency update
  ported from the Dart reference (tom_specs 14_rcy4b): the plan
  `SpecDepUpdatePlan` (`dependency-update-plan/1.0`), the result
  `SpecDepUpdateResult` with `WriteTo`, `SpecDepUpdateRefusal`,
  `SpecDepProposalKind`, `DepUpdateIDStem`, `DepGroupTrackingStatus` and the
  constants, with the options `OwnerQuest`, `PrmSource`, `InterfaceBodies`,
  `ProviderReleases` and `PhaseDates`. `SpecPlanningWrites` moves from
  `spec_round_end.go` into `spec_dep_update.go` with the media type
  `SpecDepChangesMediaType` and the places `SpecDepPlanningPlaces`; the round
  end uses it from there. The conformance suite replays
  `dep_update_cases.json`, writing `golden/dep_update/go.log`, equal byte for
  byte to `dart.log`.

- `CheckDependencies`, the dependency double check ported from the Dart
  reference (tom_specs 14_rcy4): a release's dependency changes and change
  items against a todo snapshot (`SpecDepTodo`, `SpecDepTodoProcess`), with
  the options `OtherReleases`, `ExcusedEntries`, `Gate`, `PrmFile` and
  `IntegrationAt`; `SpecDepCheckFinding`, `SpecDepCheckResult`,
  `SpecDepCheckCode` and `PhaseAfterGate`. The conformance suite replays
  `dep_check_cases.json`, writing `golden/dep_check/go.log`, equal byte for
  byte to `dart.log`.

- The document-level release tools, ported from the Dart reference
  (tom_specs 14_rcy3), on document sets given to them:
  - `CompareSpecVersions` and `SpecDiffOf` (Dart `specDiff`): the semantic
    diff of two versions and of two document sets by document path.
  - `MergeThreeWay` on the review merge engine (list items and sections
    added, removed and moved, embedded YAML by key, conflicts as `X-<n>`
    blocks) and `SplitIntoFragments`.
  - `RoundEnd` with the `change-report/1.0` report and the release change
    marks removed, `BaseToReleaseReport`, `SpecPlanningWrites`;
    `ReadSpecChangeReport` and `SectionHistory`; `ReleaseReport`.
  - `TakeIn` (qualified items `1.4.1:CHI-ITEM-2`, the overlap with an impact
    set), `TakeInFlowsForward`; `Replay`, `OweReplay`, `OwedReplayStates`.
  - `CreateReleaseFolder`, `ApplyChangeSetOps`, `Consolidate`,
    `ReleaseMinorLine`, and the shared `CompareReleaseVersions` /
    `ReleaseVersionBump`.
  - `ImpactSet` with its size measure; `MajorBaseline` and the clarification
    merge (`ClarificationWorklist`, `TestMappingsOfBacklinks`,
    `CheckClarifications`); `SyncCheck` with `SharedSectionsOf`,
    `ResolveSharedSection`, `SharedSectionValues`, `SectionExtract`.
  - `ReleaseViewFeatures`, `ReleaseView` (`SpecReleaseViewResult`, Dart
    `SpecReleaseView`), `ReleaseNotes`, `SpecTraceOf` (Dart `specTrace`),
    `CodeSpecsIrDocument`; `SpecCriteria`.
  - `(*SpecSyncReport).ToOrderedJSON()`: the report with its keys in the
    Dart order; `SpecReleaseChangeMark.ToJSON()`.
- The conformance suite replays the sixteen release-tool tables
  (`diff_cases.json` to `defect_criteria_cases.json`), each writing
  `golden/<table>/go.log`, equal byte for byte to `dart.log`.

- A set rendition's pair note for an element the other document lacks reads
  `Held only here, not in <ROOT>` (SOM §11.11; tom_specs specauthz3).
- The document set's `crossReferenceDangling`, as the Dart runtime has it: a
  reference field whose registry the document's own roots do not reach (so its
  instance tier passes the value over) is resolved against the declarations
  of every document of the set, ids and headlines alike, and a value no
  document declares is reported where it stands; a place a pair gives the
  document alone (`detailOnly`) is left to it (tom_specs uamdep100_34).

- Embedded YAML sections, the DocSpecs side (SOM §11.3 rule 7): a section
  type with `format: yaml` takes a `content:` block (`media-type`, `schema`,
  `shape`, `item-key`; `DocSpecsSectionType.Content`), and the validator
  checks its section's one fenced `yaml` block under the seven new rules
  `embeddedMissing`, `embeddedParse`, `embeddedSchema`,
  `embeddedDuplicateKey`, `embeddedSchemaNotFound`,
  `embeddedSchemaUnsupported` and the warning `embeddedComments`
  (`DocSpecsViolation.IsWarning`). New `NewDocSpecsValidatorWithSchemas`,
  `SpecSchemaResolver`, `SpecJsonSchemaChecker`, `ParseEmbeddedYaml`,
  `CheckEmbeddedYaml` and the full YAML reader `ParseYamlNode`. The
  conformance suite replays the DocSpecs-side cases of
  `embedded_cases.json`.
- Embedded members on the SOM side (SOM §11.3 rule 7, §12.3 rule 8):
  `SpecEmbeddedContentOfField` / `SpecEmbeddedContentOfMeta`, `SpecEmbedded`,
  `SpecSetEmbedded`, `SpecEmbeddedEntry`, `SpecEmbeddedSectionID`, the
  canonical writing `WriteEmbeddedYaml` (keys in the schema's order,
  `SpecSchemaView`), `SpecEmbeddedBinding` (every write of a bound document
  canonical or refused, `SpecEmbeddedException`), `CheckEmbeddedStored`;
  `SpecDocument.Embedded` / `SetEmbedded` / `EmbeddedEntry`, and
  `SpecDocument.SetContent` answers the refusal of a bound member; the YAML
  codec writes an embedded member as the YAML itself
  (`EncodeYamlWithSchemas`, `DecodeYamlWithSchemas`), the Markdown codec as
  its fenced block; `SpecEditor.SetEmbeddedValue`.
- The bundled schema copies (`spec_bundled_schemas.go`, generated by
  `tom_som_conformance/tool/bundle_embedded_schemas.dart`):
  `SpecBundledJsonSchemas`, the default of `NewSpecSchemaResolver`. The todo
  and dependency-change schemas 1.0 to 1.3 keep their lookahead id pattern,
  which RE2 reports unsupported; 1.4 is checked.
- `ValidateDocumentWithSchemas(model, doc, schemas)` checks the embedded
  members as phase 11 (`SpecValidationError.Line`, `IsWarning`), the
  change-item tokens and the heading change ids: eleven new
  `SpecValidationCode` values, 51 in all.
- The heading change ids of a release (SOM §11.2 `changes`):
  `SpecDocument.Changes` / `SetChanges` / `ChangesPaths`, written in the
  Markdown heading (`changes="…"`) and as the YAML list `changes:`; new
  `spec_change_items` (`IsChangeItem`, `ParseChangeItem`, `ChangesProblem`).
- New `spec_release` and `spec_release_checks`: the release document `PRM`
  read with its Blueprint (`ReadSpecRelease`) and checked (`ReleaseChecks`,
  `ReleaseLineFindings`, the category table, `SpecReleaseFinding`).
- Release change marks (SOM §11.9.3): the change-item token read with its
  mark, listed (`ReleaseChange`, `ChangeItems`), never decided in a review
  (`SpecMarkReport.Skipped`), validated; `ChangeMarkText`,
  `ReleaseCleanText`, `AcceptReleaseChangesText`, `RejectReleaseChangesText`,
  `ReleaseChangeMarksOf`, `RemoveAnnotationBlocksText`; with a change writer
  `SpecReviewAnnotations` writes release change marks and decides with it
  (`AcceptAllMarksChecked`).
- New `spec_change_marks`: the release write path (`SpecChangeWriter`,
  `SpecChangeContext`, `SpecChangeModeOf`, `SpecReleaseOfPrm`,
  `SpecReleaseView`, `SpecChangeRefusal`), taken by `SpecEditor`,
  `DeriveFields`, `Backfill`, `Prefill`, `SpecStripMerge{}.Merge` and
  `RenameIDInRelease`.
- The conformance suite replays every case of `embedded_cases.json`,
  `release_check_cases.json`, `release_mark_cases.json` and
  `change_write_cases.json`, writing `golden/<area>/go.log`.

## 1.27.0

- `DerivedFrom.lookup` takes `newest`, a row field ordering the rows as a
  version: the derivation reads the matching row whose `newest` value is the
  highest (a tie: the later row), and with `key` and `by` several matching
  rows are no `derivedLookupMiss` (none still is). `SpecDerivation` reads
  `newest` and writes it in its canonical JSON after `map`. New
  `SpecCompareVersions` compares two versions: split at `.`, `-` and `+`,
  numeric parts as numbers, others as text, a prefix lower, an empty value
  lowest. The link validator lists the places such a lookup derives in
  `HistoryPlaces`. Pinned by the corpus's `BLU/STA newestVersion`.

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
  `IncludeCommentThreads`: each thread one entry under `### Comment threads`, its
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
  bridge copies it, the meta diff compares it); `SpecEditor.SetFormValue`
  refuses a non-empty value for a deprecated field with a message naming the
  field, the path and the reason, and writes nothing (clearing stays allowed);
  `DeprecatedFieldFindings` lists the filled ones, in path order and then field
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

- `SomWriteStamp(generated, documentVersion, keepStamp)` (`""` when the
  document may not be written): the model version a write stamps a document
  with (SOM §4.2), as the Dart runtime; the conformance runner asserts the
  editability corpus' `writeStamp` / `keepWriteStamp` columns (writestamp1).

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

- **Set renditions** (sauvoc1a), as in the Dart runtime: `RenderSpecDocumentSet` renders
  the documents of a set (member: file, document, root) in two passes — the
  first collects each rendition's anchors (`SpecRenditionAnchors`), the second writes
  every link into another document only when that document is in the set
  and has the anchor, else its text stays plain. The Markdown writer takes
  the anchors as `LinkTargets`, and the strip passes them to the readable
  rendition. The conformance runner replays `set_rendition_cases.json`.

- The Markdown codec and the DocSpecs validator read a form or section table
  whose field column is headed `DocSpecsField` (any case) as well as
  `TomSpecField`; the writer keeps writing `TomSpecField` (05c_rdv2).

- The conformance runner validates a `docspecs_cases.json` case flagged
  `tomSpecs` with the DocSpecs validator in TomSpecs mode, and takes the
  rule coverage from that table alone (rvclose1).

- **Derived rows store generated ids; single-reference inverses; required
  gaps; markdown item numbering** (uamsau8, as in the Dart runtime): a row
  `DeriveFields` adds to a list with a section-id pattern stores the list's
  generated id (dated `At`, else today) instead of taking a positional one,
  and each required form field of it no source gives is listed in
  `Unresolved` as `missingRequiredField`. An `inverseOf` end is written back
  only when its field is multiple or still empty (a single reference naming
  another id keeps it; `inverseMissing` stays reported). `Backfill` passes its
  run date to the closing `DeriveFields`; `SpecPrefillOptions` gains `Date`.
  The Markdown reader takes a stored id shaped like a position as the next
  item, carrying the id.

- **Backfill and deriveFields keep to their scope and lose nothing**
  (uamsau7, as in the Dart runtime): `scope` and `baseline` on deriveFields;
  with unbacked rows not proposed an unbacked id stays in the value and is
  reported (`derivedValueUnbacked`) unless a row of the baseline gave it; a
  `@SameAs` copy is filled, never overwritten (`sameAsMismatch` reports the
  difference); a product is written with the precision of its factors
  (0.7 × 3 = 2.1); backfill scopes its derivation to its pairs and path and
  keeps the newest revision entry's author when none is named.

- **A Blueprint link row is matched to its converse by type first**
  (uamsau6, as in the Dart runtime): a leftover Blueprint row whose converse
  end in the Phase 3 document holds a row of its own type is that converse
  (`SpecSyncCodeSharedLinkRowConverse`, judged against the same-type rows),
  not a row of another type at this end; only then the second-row and
  neither-end findings, else any converse.

- **Link rows compared across the documents** (uamsau4, as in the Dart
  runtime): four new codes after `SpecSyncCodeSharedElementMayBeAdded` —
  `SpecSyncCodeSharedLinkRowDiffers`, `SpecSyncCodeSharedLinkRowMissing`,
  `SpecSyncCodeSharedLinkRowOnlyInBlueprint`,
  `SpecSyncCodeSharedLinkRowConverse` (also in `SpecSyncCodes`). A list
  carrying `@ExtractsLinks` is no longer compared inside a pair: `SyncReport`
  and `Backfill` compare its rows by the element they name, across the pairs
  of each Phase 3 document (`SpecSetCheck.CompareLinkRows`, after the pairs
  and before the cross checks), a row held at the other end (its converse)
  judged against the Phase 3 row's proposed text. `Collect` takes a new
  `withLinkRows` argument (`Prefill` passes true) and otherwise leaves such
  lists and their items out (derived lists now leave their items out too).
  `Backfill` applies the row findings first (converses and second rows
  removed, row type and text written, rows held only at the other end added
  with every value the Phase 3 row holds) and runs `DeriveFields` with the
  new `SpecDeriveOptions.NoUnbackedRowProposals` (the reference runtimes'
  `proposeUnbackedRows: false`; `SpecLinkValidator.ProposeUnbackedRows`),
  which makes a derived reference list follow its rows instead of proposing
  rows for it.

- **Unbacked derived ids and per-item derived-list findings** (uamsau3, as
  in the Dart runtime): a reference list derived by `@DerivedFrom.rows` whose
  stored value names registry ids no source row gives is reported as the new
  `SpecValidationCodeDerivedValueUnbacked` (not `derivedValueMismatch`); the
  value is left as it is and `DeriveFields` proposes one step-1 source row per
  id (the id in the first `take` place that refers to the registry, the
  `where` filter's field set to its first value). A list derived with `map`
  is checked item by item: `SpecValidationCodeDerivedItemMissing` at the list
  once per row whose item it lacks, `SpecValidationCodeDerivedItemUnbacked`
  at each item no row gives, in place of the one whole-list
  `derivedValueMismatch`; the three are in `SpecValidationAllCodes` after
  `derivedLookupMiss`. `DeriveFields` repeats step 1's additions (not its
  removals) up to four more rounds until nothing changes, so the other end of
  a proposed symmetric row is added in the same run.

- **Extracted links resolve a requirement number**: an `@ExtractsLinks`
  text naming `FR-74` names the entry whose headline starts with it, as its
  id does; a number shaped like the registry's numbers that no entry carries
  is a `danglingReference`.
- **`Backfill` and `DeriveFields` end with every list numbered
  positionally** (`<list>-1 … <list>-n`, its counter at n), as in the Dart
  and TypeScript runtimes, so the result is the document its YAML reads back
  as; a `@SameAs` copy's lists take their holder's order, and the changes they
  report name the new paths. `SpecDeriveResult.Renamed` maps each renumbered
  item's old path to its new one (not part of the JSON form). The
  conformance runner checks the backfill intents `positional` and
  `copyInHolderOrder`.

- **The link checks join `ValidateDocument`** (SOM §9), as in the Dart and
  TypeScript runtimes: `ValidateDocument` runs `ValidateLinks` as its phases 9
  (derivations) and 10 (summaries, extracted links, inverse ends, `@SameAs`
  copies) after phase 8, the two reported together as `ValidateLinks` returns
  them (sorted by path, then by code), before the review-annotation findings.
  `ValidateLinks` stays callable on its own. `SyncReport`'s `DocumentFindings`
  and `Prefill`'s `Findings` call `ValidateDocument` alone, so no link finding
  is reported twice; a document whose values break a link annotation now fails
  `ValidateDocument`, and with it every check built on it.
- The conformance runner compares `link_validation_cases.json`'s
  `documentErrors` (`instanceErrors` is gone from the table) and checks that
  it ends with `errors`, then the document's review-annotation findings; the
  derive cases' `findingsAfter` is `ValidateDocument` alone.

- **Section automation, first part** (`tom_specs_model_rules.md` §9.7),
  ported from the Python and JavaScript runtimes (the TypeScript port and the
  Dart reference behind them).
  - The typed link readers (`spec_model_links.go`): `SpecSync` with
    `SpecListRelation`, `SpecSummaryOf`, `SpecDerivation`, `SpecInverseOf`,
    `SpecExtractsLinks`, `SpecSameAs`; `SyncedWith`, `SummaryOf`,
    `DerivedFrom`, `ExtractsLinks`, `SameAs` and `AnnotationsNamed` on
    `SpecClass` and `SpecField`; the form-field qualifiers
    `FormFieldSpec.DerivedFrom` / `InverseOf` / `SummaryOf`;
    `SpecClass.IsCodeSpecsProjection`. A string → string argument
    (`repeats`, `map`, `set`) keeps the meta's order (`[]SpecStringPair`):
    `SpecAnnotation` keeps the raw text of its arguments.
  - The place and filter grammar (`spec_place.go`): `SpecPlace`,
    `SpecPlaceResolution`, `SpecPlaceFilter` with `|` alternatives,
    `SpecPlaceKind*`, `SpecPlaceProblem*`, `*SpecPlaceError`,
    `SpecSameAsBindings`, `SpecSectionPositions`. `countOf` reads its targets
    as filters, `|` included; a target that is no filter makes the count
    undecidable.
  - `ValidateLinks` (`spec_links_validator.go`): derived copies, rows,
    lookups and lists, inverses named back, ids named in a text with their
    rows, summaries against their details, `@SameAs` copies against their
    holders, pending changes read with every mark rejected; eleven new
    `SpecValidationCode`s (`unmarkable` included, for `deriveFields`) and
    `SpecValidationCodeIndex`; `SpecLinkValidator` with the fixes
    `deriveFields` will read (`SpecLinkFix`) and its value readers;
    `SpecExpandPattern`, `SpecResolvePlaceAt`, `SpecResolveLinkPlace`.
    `SpecDerivedNumbers` gives the values `countOf`, `productOf` and `rankOf`
    call for. Fixes, messages and derived numbers agree with the JavaScript
    and Python runtimes on every link-validation case.
  - Typed values and references holding inline marks read as their old value
    until decided (`SomTypedReading`, `SomIsTypedField`; the parsers, the
    instance tier and the `@OneOf` discriminator, SOM §11.9.3). A headline
    takes inline marks under the reserved field `KSpecHeadlineField`, never a
    comment or question block.
  - The conformance suite replays `link_reader_cases.json`,
    `link_validation_cases.json` and the `typedCases` of
    `inline_mark_cases.json` / `change_mark_cases.json`
    (`tests/conformance_links_test.go`; 2075 -> 2302 checks);
    `tests/spec_place_test.go` and `tests/spec_links_validator_test.go` are
    new.

- **Section automation, second part** (`tom_specs_model_rules.md` §9.7),
  ported from the Python and JavaScript runtimes (the TypeScript port and the
  Dart reference behind them).
  - `SpecDocumentSet` (`spec_document_set.go`): a project's documents read
    side by side, one per root (`NewSpecDocumentSet`,
    `SpecDocumentSetFromFragments` assembling the fragments of one root,
    `LoadSpecDocumentSet` from YAML or SOM Markdown files), the Blueprint root
    from `@Document(basedOn:)` and the anchor pairs of the synced classes
    (`SpecSyncPair`); refused with a `*SpecDocumentSetError`
    (`SpecDocumentSetRefusal*`: `sameRoot`, `noRoot`, `twoRoots`,
    `projection`, `overlap`, `unpairable`). `Put` adds or replaces a document.
  - `SyncReport`: the places each Phase 3 document shares with the Blueprint
    compared element by element and value by value (`equal` / `subset` /
    `superset` relations with their `where:` filters, `heldHere`,
    `detailOnly`, typed sameness), the summaries and inverses across two
    documents, pending and unmarkable values, each document's own findings,
    the roots and pairs not started (`SpecSyncReport` with `CountsByCode`,
    `CountsByResolution`, `Clean`; `SpecSyncFinding`, `SpecSyncPlace`,
    `SpecSyncCode*`, `SpecSyncResolution*`, `SpecSyncHolder*`). The comparison
    internals are `SpecSetCheck` and `SpecSetSide`.
  - `RenameID`: an id renamed in every document at once, the element and every
    value naming it as a whole token (`SpecRenameChange`); refused, nothing
    changed, when an element already carries the new id (`*SpecRenameError`).
  - `DeriveFields` (`spec_derive_fields.go`): the derived places of one
    document in three steps — link ends and rows, derived values and lists
    with repeats and `@SameAs` copies, counts, products and ranks — plain or
    as inline marks attributed to an author at a change time
    (`SpecDeriveOptions`); a change that cannot be marked exactly is left
    `unmarkable`, a lookup without its row `derivedLookupMiss`
    (`SpecDeriveResult`, `SpecDeriveChange`). `SpecLinkFix` records the order
    an added row's values and a derived list's tuples are written in
    (`ValueKeys`, `TupleKeys`), so the changes come in the reference order.
  - `Prefill` (`spec_prefill.go`): a Phase 3 document started from the
    Blueprint, the pairs holding nothing yet copied with their elements' ids
    and then derived; a created document joins the set (`SpecPrefillResult`,
    `*SpecPrefillError`: `noBlueprint`, `unknownRoot`).
  - `Backfill` (`spec_backfill.go`): the accepted Phase 3 end state carried
    into the Blueprint as plain values — values written or cleared, elements
    added at their place or removed — with one revision entry and the
    Blueprint's derived places rewritten; what it leaves is listed with the
    reason (`SpecBackfillResult`, `SpecBackfillChange`, `SpecBackfillLeft`;
    `*SpecBackfillError`: `setHasMarks`, `noBlueprint`).
  - The conformance suite replays `document_set_cases.json`,
    `derive_cases.json`, `prefill_cases.json` and `backfill_cases.json`
    (`tests/conformance_document_set_test.go`; the real model gives 132 pairs
    with `D00SolutionBlueprint` as the Blueprint root; 2302 -> 2538 checks);
    `tests/spec_document_set_test.go`, `tests/spec_derive_fields_test.go` and
    `tests/spec_prefill_backfill_test.go` are new.

- **Section automation, third part: the rendition's navigation and generated
  parts** (SOM §11.2, §11.11, §11.12), ported from the Python runtime (the
  JavaScript and TypeScript ports and the Dart reference behind it).
  - The navigation (`spec_document_markdown_linked.go`): every markable
    heading is followed by its `linked` marker, its entries in the order of
    SOM §11.11 — `Also in` (a `@SyncedWith` anchor or an element of a shared
    list, held here / there with the `heldHere` exceptions), `Summary of`,
    `Summarised in`, `Derived from` (with the derived fields), `Extracted
    from`, `Copy of`, `Copied to`. A markable heading without an entry gets
    the empty marker `[]{.linked}` when its value itself begins with a
    `linked` span, else nothing. A summary row whose `@SummaryOf` has no
    `match` writes its `Id` cell as a link to the detail element it names.
    The qualified anchors (SOM §11.2) come from the same walk.
  - The generated parts (`spec_document_markdown_generated.go`): the four
    requirement views — traceability (`RSP-TRAC` / `RO-TRAC`), coverage
    (`REQCOV`), relationships (`RERE-REQU-LST`) and use-case traceability
    (`USCATR`) — written as a `derived` block at the start of their section,
    after the marker; a section holding such a block is written even without
    a value of its own, and an empty generated place before a value that
    begins with a `derived` block gets an empty block.
  - `SpecDocumentMarkdown.LinkedMarkers` / `GeneratedParts` (both true from
    `NewSpecDocumentMarkdown`) turn them off; a stripped rendition dropping or
    unmarking `linked` / `derived` does. The parser removes the marker of a
    markable heading and the closed `derived` block at the start of a
    generated place's body, whatever they say, and an empty value under a
    generated block is no `missingValue`.
  - The conformance suite replays `link_rendition_cases.json` (markdown,
    given, rejections, parse and re-emit, keys, intent tokens) and the
    real-model schema tier over `uam_requirements_cut.json` with the
    `tom_som_dart_v0` schemas (`tests/conformance_rendition_test.go`; 2538 ->
    2714 checks); `tests/spec_document_markdown_linked_test.go` and
    `tests/spec_document_markdown_generated_test.go` are new.
    `tom_som_conformance/tool/parity_gate.sh` over `go_runtime`: all eight
    section-automation mutations go red.

- **The merge back of an edited stripped rendition** (SOM §11.10, RV9),
  ported from the JavaScript and Rust runtimes; `spec_document_merge.go` is
  new. Go now has the whole reading view.
  - One value: `MergeStrippedValue(original, stripped, edited, pieces)` puts
    each piece the strip removed back between its unchanged neighbours; next
    to an edit it places it after the edited run (`SpecStripMergePlaced`,
    UTF-16 offset) or reports a `SpecStripMergeConflict` —
    `crossesBoundary`, `sentenceRemoved`, `stripTextEdited`, `unplaceable`,
    and `notation` / `annotations` for a merged value with an error neither
    side had (`SpecStripValueMerge`; `SpecStripMergeLabel` names a value in a
    report).
  - A document: `SpecStripMerge{}.Merge(original, edited, options)` takes the
    switches from the readable header or `SpecStripMergeOptions.Options`
    (which must agree; a `*SpecStripUsageError` otherwise), merges three ways
    when the original is stale (`CurrentRevision`, `Base`, `LoadBase`),
    refuses rejected blocks and structural edits (`SpecStripMergeRefusal`:
    sections or list items added, removed or moved, a changed codeSpec or
    units), takes a wrapped paragraph read back on one line as no edit (SOM
    §11.4 rule 13) and writes the merged document only when it changes just
    the merged values, strips back to the edited text and adds no finding
    (`SpecStripMergeResult`: `OK`, `ExitCode`, `Report`, `ReportLines`;
    `SpecStripMergedValue`). `FileStem` and `DocumentFiles` go to the codec.
    `SpecStripMerge{}.GitShowFile(commit, path)` reads a file as it was at a
    commit (`git show <commit>:./<name>` in its folder; a commit starting
    with `-` is refused).
  - `AnnotationIssuesText`: the malformed review annotations of one value.
  - The conformance runner reads all `valueCases` and `documentCases` of
    `strip_merge_cases.json` (2031 -> 2075 checks);
    `tests/spec_document_merge_test.go` is new (its git checks use a scratch
    repository in the system temp directory).

- **Stripped renditions** (SOM §11.10, RV7 and RV8), ported from the
  JavaScript and Rust runtimes; `spec_document_strip.go` is new.
  - The strip of one value: `StripNotationText(value, options)` drops,
    unmarks or moves to the appendix the secondary prose of the named kinds
    (`provenance`, `trace`, `editorial`, `aside`, `linked`, `derived`,
    `comments`): comments first, then the notation from the outside in, then
    the whitespace the removals leave. `SpecStripTextResult` holds the text,
    the counts per kind, `MarksDropped`, the appendix entries
    (`SpecAppendixEntry`) and the pieces it removed (`SpecStripPiece`,
    offsets in UTF-16 code units); a value with a notation error is refused
    unchanged. `SpecStripOptions` with `SpecStripOptionsFromNames` (`all`,
    comma-joined names, `SpecStripUsageError`), `SpecStripKindNames`,
    `SpecStripNotationKinds`; `CountAnnotationsText`.
  - The strip of a document: `SpecDocumentStrip{}.Strip` strips every content
    value, form field and stored headline into a copy; given a model it
    applies the emptying rule (`SpecStripKept`), removes the list items left
    empty (`RemovedItems`), numbers the appendix through the rendition,
    renders the `.readable.md` with its readable header and appendix *Notes*
    (`AppendixReferences` links each moved element to its entry) and checks
    it reads back and validates (`SpecStripResult`, `SpecStripFinding`,
    `SpecStripValueRef`, `SpecStrippedValue`). The plan of one value, the
    edit scripts and the tier findings stay package-internal for the merge
    back.
  - The readable header (`SpecReadableHeader`, `ParseSpecReadableHeader`,
    `SpecReadableSource`): the codec writes `ReadableHeader` after the
    `docspec` line, the parser skips it (`SpecMarkdownResult.ReadableHeader`)
    and stops at the appendix marker (`SpecMarkdownAppendixMarker`), as the
    DocSpecs parse does. `HeadingDivs` writes the sections below level six as
    styled-div headings (`SpecMarkdownHeadingDiv`,
    `SpecMarkdownHeadingDivIndent`), which the parser and the heading map
    read back; a div-shaped value line is escaped. `SpecDocument.RootToExport`.
  - `SpecReviewAnnotations.Stripped()` is the strip with `drop: [comments]`:
    headlines are stripped too.
  - The conformance runner reads the four tables of `strip_cases.json` and
    runs the last three `readingView` import cases: no `readingView` skip is
    left (1927 -> 2031 checks); `tests/spec_document_strip_test.go` is new.

- **Rejected blocks kept for review** (SOM §11.7, DocSpecs RN-11): the parse
  result carries `KeptContent`, and an apply that accepts rejections
  (`ApplyMarkdownResult(result, true)`, which `SpecDocumentFromMarkdown`
  uses) keeps each rejected block as a
  `::: {.rejected reason=… line=… label=…}` div in the text of the section it
  stood in, else its parent, at its place: an unknown section (nested unknown
  sections in order), a row naming no field (with `field` when it is one edit
  from a declared field), a field given twice (with `field` and `kept`, the
  form holding the kept value), a table without its delimiter row, a records
  div or row that does not read, an unclosed records fence (escaped), text
  before the root heading, a child heading under a value leaf. The DocSpecs
  validator reports each kept block as `rejectedBlock`. The conformance runner
  runs the 15 `readingView` cases of `markdown_apply_cases.json` with their
  `rejectedBlocks` (1927 checks);
  `tests/spec_document_markdown_rejected_kept_test.go` is new.

- **The Markdown emitter writes the reading view's tables** (SOM §11.4,
  §11.5), as Dart and TypeScript do: form tables `| TomSpecField | Value |`
  between `Field:` paragraphs, record tables in a `::: {.records}` div,
  reference lines in a `::: {.refs}` div, section tables
  `| Section | TomSpecField | Value |`, and an HTML anchor in every heading
  (`<a id="ID"></a>`, qualified below a list item and in a `@SameAs` copy,
  SOM §11.2). A value that cannot be one table cell (a `multiParagraph`
  field, several paragraphs, a block, a line shaped like a layout header)
  stays a `Field:` paragraph; a wrapped one-paragraph value is one cell
  (`SpecMarkdownWrappedParagraphJoined`, SOM §11.4 rule 13). A reference to
  another root links to its rendition file, named by the new
  `SpecDocumentMarkdown.FileStem` / `DocumentFiles` fields. The conformance
  runner's emitted layout is `tables`: the export is held to
  `expected.tables.md`, and `answer_cases.json` / `codespecs_gate_cases.json`
  carry the table layout as their one `expect` (`expected.tomspecs.md`, the
  `Field:` layout, is parsed only).

- **The DocSpecs validator reads the reading view** (DocSpecs specification,
  List Bodies; Findings in list bodies and tables): form tables give a
  section's fields (a field missing from table and paragraphs is
  `missingRequiredField`, `fieldPatternMismatch` and the other field findings
  point at the row, a field given twice keeps the first), `refs` lines and
  `records` tables become a list's virtual items (counted towards
  `min-count`, the container passes `max-text-length: 0`; a record table
  reads the item type's own form only), section tables give children's
  fields at their rows (`unknownSection` for a row naming no child),
  styled-div headings `<div class="heading7">` count at their level and a
  `heading6` div is content; a heading's own anchor is no part of its title
  (`StripOwnAnchor`). Two new rules, `DocSpecsRuleMalformedBlock`
  (`malformedBlock`) and `DocSpecsRuleUnknownField` (`unknownField`), in
  `DocSpecsAllRules` (22 -> 24). A leading `linked` marker and `derived`
  block of a body are not read as text, and an empty body passes the
  text-length bounds (only `text-required` asks for text). The walk is in
  `docspecs_validator_tables.go`. The conformance runner runs all 25
  `readingView` cases of `docspecs_cases.json` (1888 -> 1912 checks).

- **The Markdown parser reads the reading view's table layout** (SOM §11.4,
  §11.5): form tables `| TomSpecField | Value |` (a code span holding `\|`,
  reference links read as their link texts, the prose before and after a
  table as the form's preamble, a slot marker before a form table), record
  tables in a `::: {.records}` div (an `Id` column, a `Title` column or none,
  `<br>` titles), reference lines in a `::: {.refs}` div, section tables
  `| Section | TomSpecField | Value |`, and heading anchors `<a id="ID">`
  equal to the id or its qualified form removed from the title. Two new
  rejection reasons, `SpecMarkdownRejectUnknownField` (`unknownField`: a row
  or a records column naming no field) and `SpecMarkdownRejectMalformedBlock`
  (`malformedBlock`: a table without its delimiter row, a row of another cell
  count, a field given twice — the first kept —, the malformed `refs` and
  `records` divs); the older `Field:` layout reads as before. The emitter
  escapes a value line shaped like a layout table header with one space,
  which the parser removes. The conformance runner reads the 28 `readingView`
  cases of `markdown_import_cases.json` that are not the readable header's or
  the styled-div headings', and lands `expected.tables.md` in the document
  the `Field:` golden lands.
- **The reading notation's scanner** (DocSpecs specification, Reading
  Notation RN-1 … RN-13): `spec_notation.go` with `ScanNotation(text,
  tomSpecs)` returning a `NotationScan` — the value's fenced divs, bracketed
  spans and citation shapes as `NotationElement`s (type, kind, classes, id,
  attributes, UTF-16 ranges, lines, nesting) and its `NotationFinding`s
  (`NotationFindingCode`, `NotationSeverity`), with `RegisteredNotationKinds`.
  Offsets are UTF-16 code units as in every other runtime, although Go strings
  are UTF-8; whitespace, trim and `.` follow JavaScript. The DocSpecs
  validator reports its nine notation rules (`unclosedDiv`, `unclosedSpan`,
  `strayClosingFence`, `divWithoutKind`, `unknownKind`, `annotationInsideDiv`,
  `divInsideAnnotation`, `markAcrossNotation`, `rejectedBlock`; the
  `DocSpecsRule*` constants, in `DocSpecsAllRules`) per value: a section's own
  body, and with `NewDocSpecsValidatorWithTomSpecs(schema, true)` (which
  `ValidateSpecDocument` uses) each form field's value apart; a div without a
  class and an unregistered kind are reported only then. The conformance
  runner reads both tables of `notation_cases.json`, and the DocSpecs case
  `readingView: rejected block` runs.
- **The form-field meta's `MultiParagraph` flag** (`Field.multiParagraph`, a
  value of paragraphs or blocks): read from `spec_model.meta.json` into
  `FormFieldSpec` and `SomFormFieldMeta` beside `Code`, carried by the bridge,
  written into the generated `_v0` meta tree, and compared — with `Code`,
  which it did not compare before — by `SomMetaNodeDiff`.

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
- `spec_impact_walk.go`: the impact walk of the `tom_specs` change mode — `SpecImpactWalk`, `SpecImpactLevelOf`, `SpecImpactDocumentFiles`, `SpecImpactWalkMarkdown` (`impact_walk_cases.json`). The routing verdict is shared with the extractor as `CodeSpecsClassRouting` / `CodeSpecsFieldRouting`.
- `SpecValidationAllCodes`: every `SpecValidationCode` constant, in declaration
  order — the enumerable vocabulary Dart has from its enum, as `DocSpecsAllRules`
  is for the §14 rules. A test reads the constant block and fails when a code is
  missing from the list.
- `SomFormatDouble` writes a finite double in the one layout of every runtime
  (`10000000.0`, `1e-7`; it wrote `1e+07`, `1e-07`), and `SomFormatNum` writes
  a whole value beyond the int64 range as a double (1e21 was written as
  `9223372036854775807`) (`typed_value_cases.json`).
- `markdown` is a standard emitter (`SpecStandardEmitters`: `openapi`, `jsonschema`,
  `icu`, `asyncapi`, `markdown`): a generation unit may name it, and the
  validator no longer reports it as unknown. It is the IR's Markdown rendering
  (`tomspecs :ir-emit --standard markdown`, DocSpecs `irspecs-md/1.0`).
- Exported, as TS exports them: `YamlKey`, `WriteScalar`, `WriteHeader` (both
  writing into a `*strings.Builder`), `ReviewScalar`, `FormatYamlFloat` (was
  `reviewFloat`), `SpecDocumentMarkdownCodeSpecOf` / `SpecDocumentMarkdownUnitsOf`
  (TS `SpecDocumentMarkdown.codeSpecOf` / `unitsOf`) and `CodeSpecsYamlString`.
- JSON constructors, as TS `fromJson`: `SpecQuestionDraftFromJSON`, and
  `CodeSpecsSliceFromJSON`, `CodeSpecsStepFromJSON`, `CodeSpecsAreaFromJSON`,
  `CodeSpecsFieldRefFromJSON`, `CodeSpecsRequiredArgumentFromJSON` and
  `CodeSpecsCarrierFromJSON`, with the catalogue reader's checks and messages.
- `SomMetaNodeDiff(a, b, at...)` takes the position prefix TS and Dart take
  (default `<root>`).
- Docs: `doc.go` names `SomEditabilityFor` (not the absent `CanEditSomModel`);
  the README names `EncodeYaml` / `DecodeYaml` (not an absent
  `SpecDocumentYaml` type); `doc/generic_access.md` names `ValidateDocument`.
- Typed values follow the canonical (TypeScript) reading: `SomParseInt` /
  `SomParseDouble` / `SomParseNum` trim the text and refuse NaN, Infinity,
  hexadecimal and digit separators (shared corpus `typed_value_cases.json`).
- `SomList.AddContentWithID(content, sectionID)`: the explicit-id form of
  `AddContent`, as TS `addContent(content, sectionId)`.
- `SomList.AddWithID` on a list without a `@SectionIdPattern` ignores the id and
  appends plainly, as TS and Dart do; it used to store it.

## 1.12.0

- `MergeReviews`: the question proposing a guest reviewer offers three answers —
  (a) yes, from now on (recommended), (b) yes, the next round only, (c) no
  (SOM §11.9.9), as in the eight other runtimes and the review-merge corpus.
- Moves in lockstep with `tom_specs_model` 1.12.0 (an entity's datasource,
  schema and tenancy in `DAENT-IDEN`; `TDIP` routed to dataAccess as well).

## 1.11.0

- The generation units carry the standard emitters they ship (`Emitters`,
  `SpecStandardEmitters`), and validation phase 8 reports an emitter that is
  no standard emitter as `unitEmitterUnknown`, as in `tom_som_dart_runtime`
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
  default. `Units(path)`, `SetUnits(path, value)` (empty clears),
  `UnitsPaths()`; `SomNode.Units()` / `SetUnits()`. The heading comment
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

## 1.8.1

- No change of structure: the chain moves with `tom_som_dart_runtime` 1.8.1
  (the Dart-only process-check library `spec_checks.dart`). This runtime is
  unchanged.

## 1.8.0

- Plain YAML scalars (SOM §12.5): whether a non-text value (int, double,
  bool, enum member name, scalar list item) is written plain is decided by an
  explicit rule, the new public `IsPlainYamlScalar`, and no longer by re-reading the
  scalar with the runtime's own YAML reader, which let through values a
  standard YAML parser rejects (`a: b`, `x #y`, a leading backtick). The rule
  also keeps out indicators, the YAML 1.1-only boolean words and sexagesimal
  numbers, and core-schema values (null, bool, number) that are not in their
  canonical print, so every runtime writes the same bytes.
- Question and team-answer times (SOM §11.9.2, §11.9.10): a question header
  may carry its time after the id, `**❓ BQ-1 (2026-11-07T14:05+01:00) —
  topic:**`, and the team answer in its label, `**Answer
  (2026-11-07T14:05+01:00):**` (a parenthesis holding only a time is the team
  answer). `InsertQuestion` and `InsertQuestionAfterComment` take a new `at`
  argument and write the header time; `SetAnswer` without an author writes the
  team answer with a time (reopening writes `**Answer:**`);
  `FormatQuestionBlock` takes the time to write after the id. A question lists
  `ChangedAt` (header) and the new `AnswerChangedAt`, and `MergeReviews` gives
  a copy's team answer its time when it writes it as an individual answer. A
  header parenthesis holding no time is malformed.

## 1.7.4

- Change times (SOM §11.9.10): comment headers, attribution tokens and
  individual answers carry the time of their last change next to the author
  (`(Alexis, 2026-11-07T14:05+01:00)`, `{@alice 2026-11-07T14:05+01:00}`,
  `**Answer (alice, 2026-11-07T14:05+01:00):**`). `InsertComment`,
  `EditComment`, `CommentChange`, `EditMarkComment`, `SetMarked`,
  `MarkAgainst` and `SetAnswer` (with an author) write it, from their new `at`
  argument or the clock of `NewSpecReviewAnnotationsWithClock` (the `Clock`
  field); `SetMarked` keeps the token of a mark it writes again unchanged, and
  `SetMarked` / `MarkAgainst` take an `author` and return an error.
  `FormatCommentBlock` takes a `changedAt`. `ChangedAt` on
  `SpecReviewAnnotation`, `SpecMarkEntry` and `SpecIndividualAnswer`;
  `MergeReviews` carries a copy's times over. New: `NormalizeReviewTime`,
  `IsReviewTime`, `SystemReviewTime`.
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
  is that change's comment. `ListMarks()` reports `QuotedChange`,
  `CommentID` and `ChangeID`; deciding the change leaves the comment with the
  outcome in its quote; accept all / reject all leave change comments and
  remove all removes them; `SetMarked` keeps them. New: `CommentChange`,
  `EditMarkComment`, `DecideAllMarksText`. A malformed quote is an
  `annotationMalformed` finding.

## 1.6.2 – 1.7.1

- Team reviews (SOM §11.9.8): `SpecReviewAnnotations` reads attribution
  tokens after marks (`Authors` and `Votes`, `SpecMarkVote`, in `List()` and
  `ListMarks()`; the token goes with its mark on every decision), individual
  answers (`Answers`, `SpecIndividualAnswer`; the question's text ends before
  them), conflict blocks (kind `SpecReviewAnnotationKindConflict`,
  `SpecConflictAlternative`, `DecisionLetter()`; `Paragraphs` marks them) and
  `open:` answers and decisions (`Unresolved()`). `Counts()` adds
  `UnresolvedQuestions`, `Conflicts` and `OpenConflicts`.
  `SetAnswer(id, answer, author)` takes an author (`""` for the team) and
  writes a member's individual answer by the grouping rules.
  `RemoveAllAnnotations()` now returns `(SpecMarkReport, error)`: it applies
  every decided conflict (`Conflicts` in its report, `SpecConflictOutcome`)
  and refuses while one is open, unresolved or malformed. `Validate()`
  reports the team findings. The listing types gain
  `ToJSONWith(SpecReviewJSONOptions{Team: true})` for the members the team
  cases pin. New: `FormatConflictBlock`, `IsReviewMemberID`. Conformance:
  `team_annotation_cases.json`.

- Merging reviewed copies (SOM §11.9.9), `spec_review_merge.go`:
  `MergeReviews(model, base, copies, options)` merges `*SpecDocument` copies
  (by model path, list items by section id; added items, structural conflicts
  and the draft revision entry included) and `MergeMarkdownReviews(base,
  copies, options)` plain annotated Markdown (by heading path); both return a
  `*SpecReviewMergeResult` (`Merged`, `Report`: `SpecReviewMergeReport`). A
  copy that does not fit the base is refused with a `*SpecReviewMergeError`.
  Conformance: `review_merge_cases.json`.

- `SpecReviewAnnotations.Paragraphs(path, field)` lists a value's paragraphs
  (`SpecParagraph`: `Index`, `StartLine`, `EndLine`, `Text`, and the
  `Annotation` kind when the paragraph is an annotation block). The index is
  exactly what `afterParagraph` of the inserts takes, by the one rule of SOM
  §11.9.1 "Paragraphs". Conformance: a new `annotation_cases.json` case.

- Question options (SOM §11.9.2): a listed question carries its `Options`
  (`SpecQuestionOption`: `Letter`, `Text` with continuation lines joined,
  `Bold`), its `Recommended` letter (the bold option, else the option that
  says "recommended", else the letter of a `*Recommendation:*` line) and
  `AnswerLetter()` (`(b)` or `**(b)**` at the start of the answer), all in
  `ToJSON()`. `SpecQuestionDraft.Recommended` makes `FormatQuestionBlock`
  write that option bold.

- Extracting answers for a step folder (SOM §11.9.7):
  `ExtractAnswers(model, doc, label, path)` collects a document's questions
  (answered and open), comments and inline marks, each with its section-id
  chain and its line in the Markdown rendition, as a `SpecAnswerExtract` of
  `SpecAnswerEntry`s (`SpecAnswerKind`, `SpecAnswerCounts`).
  `RenderAnswers(extracts, options)` writes them as the step folder's
  `answers.md`; `SpecAnswerRenderOptions` (`DefaultSpecAnswerRenderOptions`)
  adds the open questions and the inline marks and sets the title. The
  conformance runner replays `answer_cases.json`.

- Writing changes as inline marks (SOM §11.9.3): `MarkChangeText(old, new)`
  diffs by line, then by word, merging changes at most two words apart, so
  accepting all marks gives `new` and rejecting all gives `old`. Words are
  never split and code is never marked. It returns a `SpecMarkedChange`
  (`Text`, `Exact`). `SpecReviewAnnotations.SetMarked` (a second edit updates
  its mark) and `MarkAgainst` (against an earlier version) apply it to a
  value. The conformance runner replays `change_mark_cases.json`.

- Reviewing inline marks (SOM §11.9.3): `SpecReviewAnnotations` gains
  `Revision`, `ListMarks(path)`, `DecideMarks(decisions, revision)` (accept /
  reject / leave in one write, refused with a `*SpecReviewAnnotationError` on
  a stale revision or an unknown id), `AcceptAllMarks(path)` /
  `RejectAllMarks(path)` and `RemoveAllAnnotations`, plus the function
  `ApplyInlineMarksText(text, accept)`. Each operation returns a
  `SpecMarkReport` (`SpecMarkOutcome`s and `SpecMarkIssue`s) for the decision
  log; marks are listed as `SpecMarkEntry` and decided with
  `SpecMarkDecision` (`SpecMarkDecisionAccept`, `…Reject`, `…Leave`, all in
  `SpecMarkDecisions`). Accepting and rejecting follow the SOM §11.9.3
  whitespace rules (words never join, no double space or space before
  punctuation, a whole-line mark leaves no blank line), and `ApplyMark` and
  `StripAnnotationsText` now follow them too. Malformed marks are left as
  written and reported. The conformance runner replays
  `inline_mark_cases.json`.

- Review annotations (SOM §11.9): `SpecReviewAnnotations`
  (`NewSpecReviewAnnotations(doc, qualifier)`) lists and edits comment blocks,
  question blocks and CriticMarkup inline marks in content and form-field
  values — `List`, `Counts`, `NextCommentID`, `AssignCommentIDs`,
  `InsertComment`, `InsertQuestion`, `InsertQuestionAfterComment`,
  `SetAnswer`, `EditComment`, `Resolve`, `ApplyMark`, `Stripped`, `Validate` —
  with `SpecReviewAnnotation`, `SpecReviewAnnotationKind`, `SpecMarkKind`,
  `SpecQuestionDraft`, `SpecReviewAnnotationCounts`,
  `SpecReviewAnnotationError`, `StripAnnotationsText`, `FormatCommentBlock`
  and `FormatQuestionBlock`. Positions are 0-based line numbers within a
  value. `ValidateDocument` gains a last group (ordered by path) with three
  new codes: `SpecValidationCodeAnnotationMisplaced` (`annotationMisplaced`),
  `SpecValidationCodeAnnotationMalformed` (`annotationMalformed`) and
  `SpecValidationCodeDuplicateAnnotationID` (`duplicateAnnotationId`). The
  conformance runner replays `annotation_cases.json`; the guide is
  `doc/review_annotations.md`.

- Single-reference fields (uamtc17): `FormFieldSpec.Multiple` (meta
  `formFields[].multiple`, absent → false). `ValidateDocument` reports the new
  `SpecValidationCodeMultipleReferences` (`multipleReferences`) in the reference phase: a reference field
  without `multiple` whose value splits on `,` into more than one non-empty
  id gets one error at the form path, checked before the registry-scope test;
  every id is still resolved, so dangling ones also report
  `danglingReference`. The corpus cases `multipleReferencesInSingleField` and
  `everyDanglingIdOfAList` pin it.

- Required form fields (uamtc16): `ValidateDocument` reports the new
  `SpecValidationCodeMissingRequiredField` (`missingRequiredField`) in the
  form-section step — for every form path the document holds that resolves to
  a form, each declared form field with `Required` set (meta
  `formFields[].required`) whose value is absent or blank after trimming, in
  declared order. The corpus cases `requiredFieldsFilled`,
  `missingRequiredFieldInListItemForms` and `missingRequiredFieldInMemberForm`
  pin it; the corpus model holds 15 classes.
- Derived values (uamtc10): `FormFieldSpec.ProductOf` (meta
  `formFields[].productOf`, absent → empty slice) and `FormFieldSpec.RankOf`
  (meta `formFields[].rankOf`, absent → empty string). `ValidateDocument`
  gains an instance-tier step right after the count check (one group ordered
  by form path), reporting the new
  `SpecValidationCodeDerivedValueMismatch` (`derivedValueMismatch`): a
  `ProductOf` field must hold a number equal to the product of its operands
  (`f` of the same form, `F.f` of the sibling form `F`; an enum operand
  counts as its 1-based position) to the precision it is written in; a
  `RankOf` field must rank the instances of its form 1 to n, each once, with
  no instance ranked below one with a lower score. Undecidable operands skip
  the check; a stated value that is no number is always reported. Such fields
  are no longer reported as `valueTypeMismatch`. A `countOf` target written
  `./X` now counts only the entries beneath the section holding the form.
  The corpus cases `derivedValuesMatch`, `productMismatch`, `rankOutOfOrder`,
  `rankDuplicate` and `scopedCountMismatch` pin it.
- `SpecDocument.HasValuesUnder` answers from a lazily built prefix index
  (every stored key plus each of its prefixes ending before a `/` or `-`),
  dropped by every mutator, instead of scanning every stored key per call.
  Rendering a large document is no longer quadratic; results are unchanged.
- Exact markdown round trip (SOM §11.3, §11.6, §11.7, §12.4): a heading body
  that holds several slots precedes a slot with a slot marker
  (`<!-- slot: <rel> -->`) wherever the parser would otherwise bind its text
  elsewhere — text after anything already written, a text slot that is not
  the region's default target, a form preamble that is not the default
  target, and a form whose labels another form of the region shares. The
  import routes the text after a marker to the named slot (`.` for the owner
  itself) and ends any open field; a marker naming no slot stays text. A
  headline's line breaks are written as `<br>` and read back as `\n`. Blank
  lines inside a value are kept on both the markdown and the YAML side (the
  `\n{3,}` collapse is gone; `DedupEmptyLines` remains as a helper). In a
  region with any form, every label-shaped text line — content, preamble or
  continuation — carries one escape space, stripped again on import.

## 1.6.1

- Code fields (SOM §11.4 rule 8): a form field whose meta carries `code: true`
  (`FormFieldSpec.Code`, `SomFormFieldMeta.Code`) is written as an inline code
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
- `CodeSpecsExtractor` refuses a root that is a generation projection (D13, `CGP`) with a `CodeSpecsExtractError` naming the root, instead of answering every area with an empty extract (`codespecs_prompt.md` §5). New `(*SpecModel).IsGenerationInput` answers that from the root class's `@CodeSpecsProjection` marker, never from a type name. Pinned by two new `codespecs_extract_cases.json` root cases.
- DocSpecs findings carry their document path (SOM §14): `SpecDocumentMarkdown.ExportRootWithMap` / `SpecDocument.ToMarkdownWithMap` return a `SpecMarkdownRendition` (the `ExportRoot` text plus a 1-based heading line → document path map, with `PathAtLine`), and the new `ValidateSpecDocument(model, document, schema, rootType)` renders, runs the DocSpecs validator and sets each finding's `Path`; pinned by the new `docspecs_path_cases.json`.
- Typed text (SOM §9, `valueTypeMismatch`): an `int`/`double`/`num`/`bool` field holding non-empty text its parser cannot read is refused by `SetValue`/`SetFormValue` (error), makes `Value`/`FormValue` return an error instead of `nil`, and is reported by `ValidateDocument` as the new `SpecValidationCodeValueTypeMismatch` (scalar leaves; form fields without enum values or `CountOf`); new helpers `SomScalarBase`, `SomTypedTextReadable`. Pinned by the new `validation_cases.json` case and the `setRawFormField`/`valueUnreadable`/`formValueUnreadable` editor ops.
- YAML empty document (SOM §12.3 rule 4): the encoder writes an empty document as `document:` then `<root key>: {}` (indented two spaces) instead of `document: {}`, keeping the root key that records which document root the file is; decode still accepts `document: {}`. Pinned by the new `yaml_review_cases.json` roundTrip case.
- Query section ids (llm_and_d4rt_tools.md §6): a list item is known by its own effective id — stored, else the list's `@SectionIdPattern` with its 1-based position, else `<member>-<position>` — in the `sectionIdExact`/`sectionIdPrefix` filters and the projection's `SectionID`, so a list's own id matches only the list; pinned by four new `query_cases.json` cases and `projection_cases.json`.
- YAML review pass presence (SOM §12.1): `DecodeYaml` returns `Review == nil` when the file has no `review:` key and a non-nil (possibly empty) map when it has one, so a file without a review pass round-trips without gaining `review: {}`; pinned by the new `yaml_review_cases.json` case.
- Markdown import (SOM §11.6): prose in a section whose owner has no content slot but has form slots (a class-level `@Form` on `content`) is that form's preamble — `finalizeBodySlots` binds it to `<owner>/content` (else the first form slot) and strips the escape space of a label-shaped preamble line, instead of storing it on the owner's path (kindMismatch); pinned by the new last `markdown_import_cases.json` case.
- CodeSpecs catalogue: `CodeSpecsAreaCatalogFromJSON` rejects a malformed slice, step or area row with an error naming the row (`title "Shared types" is missing a numeric "number"`) instead of reading 0 or ""; pinned by the new `catalogErrorCases` table of `codespecs_extract_cases.json`.
- Review-pass scalars keep their YAML 1.2 type (SOM §12.5): `YamlParseTyped` reads `0o`/`0x` integers, `.inf`/`.nan` and an empty value (null), keeps ints and floats distinct (an integer beyond 64 bits reads as a float), and `WriteReviewPass` writes floats so they read back as floats (`3.0`, `1e+300`, `-.inf`). Pinned by two new `yaml_review_cases.json` cases.

## 1.4.1

- No change of its own: released in lockstep with `tom_specs_model` 1.4.1.

## 1.4.0

- Moving a list item (vsctsa44): `SpecDocument.MoveListItem(model, itemPath,
  toIndex, toList)` moves an item to position `toIndex` of its list (`toList`
  `""`), or of `toList`, another list of the same element class, and returns a
  `*SpecListItemMove` (`Path`, `Renamed` old → new item paths, `PinnedIDs` new
  path → id). A path is a position, the section id is the identity: every
  affected list is renumbered to `<list>-1..n` (seq = n, an emptied list is
  dropped), every store key at or under an old item path is re-keyed, and an
  anonymous item whose positional id changes has its old id stored. Refusals
  change nothing: `*SpecListMoveArgumentError` (not a live list item, not a
  model list, another element class, a stored id not fitting the destination
  `@SectionIdPattern`), `*SpecSectionIDCollision` (the stored id is taken in
  the destination), `*SpecListMoveRangeError` (`toIndex` out of range).
  `RekeyReview(review, renamed)` returns the `review:` pass re-keyed the same
  way; since a Go map has no order, it tries the old paths in ascending order.
  The `list_move_cases.json` corpus table pins both.
- Stated counts (vsctsa43): `FormFieldSpec.CountOf` reads the meta's
  `formFields[].countOf` (absent → empty slice), and `ValidateDocument` gains a
  sixth, instance-tier step after the reference check. A form field with
  `CountOf` must hold a whole number equal to the entries the document holds:
  a target `X` counts every list item whose element class carries
  `@SectionId(X)`, `X.f=v` only those whose own form holds `v` in `f`, summed
  over the targets. A blank value, or a target outside the document's registry
  scope, is skipped; anything else that does not match is reported under the
  new `SpecValidationCodeCountMismatch` (`countMismatch`). The corpus cases
  `countMatches` and `countMismatch` pin it.
- Document assembly (`spec_document_assembly.go`) merges fragments written in
  parallel into one document. `AssembleSpecDocuments(fragments)` (also
  `SpecDocumentAssemble`, the Go spelling of `SpecDocument.assemble`) takes an
  ordered `[]SpecAssemblyFragment` (`Name`, `Document`) and merges the
  plain-data stores of `ToJSON()`: content, headlines and code-spec locations
  one value per path, forms field by field, lists whole. The merge is
  refusing — a place two fragments both write is a `SpecAssemblyOverlap`
  (`Store`, `Path`, `Field`, `Fragments`, `Message()`) and the
  `SpecDocumentAssembly` then carries no `Document` (`Ok()` is false).
  Overlaps are reported in store order, then path order (UTF-16 code-unit
  order, as the reference sorts). The `assembly_cases.json` corpus table pins
  it.
- CodeSpecs gate (`spec_codespecs_gate.go`) runs Stage A of
  `codespecs_prompt.md` §4 as one `NewCodeSpecsGate(model, document, catalog,
  schema, rootType).Run()`, returning a `CodeSpecsGateReport` with one
  `CodeSpecsGateCheckResult` per check A1–A5 (`Ran`, `NotRunReason`,
  `Findings`, `Passed()`), the extraction run's `Extracts` when A3 passed, and
  `Result(check)` lookup. A1 validates the rendered Markdown against the
  DocSpecs schema (nil schema: not run), A2 runs `ValidateDocument`, A3
  reports every unrouted section of the non-strict walk (or the
  root-resolution error), A4 holds each required marker argument of a used
  area to a populated source (with the `When` filter and `ResolvesTo` check),
  A5 checks every carrier still exists in the model. A check that cannot run
  is reported not run, with its reason, and fails the gate. `Run` returns an
  error only where the reference throws (A1's Markdown render failing).
  `CodeSpecsAreaCatalogFromJSON` reads the optional `gate` key into
  `RequiredArguments` (`CodeSpecsRequiredArgument`), `Carriers`
  (`CodeSpecsCarrier`) and `HasGateTables`; field references are
  `CodeSpecsFieldRef`, and a gate row missing a required key is an error. The
  `codespecs_gate_cases.json` corpus table pins it.
- CodeSpecs records (`spec_codespecs_records.go`) read back what a Phase-4 run
  wrote. `CodeSpecsExtractFromYaml(text, source)` (also
  `ParseCodeSpecsExtractYaml`) is the inverse of `ToYaml` — byte-stable for
  every extract the extractor writes; it requires `formatVersion` 3 and a
  non-empty `area.code`, reads every other absent key as empty, refuses a
  present key of the wrong type and a `document.entryCount` that disagrees
  with the entries. `CodeSpecsGateRecord` reads, checks and writes the Stage-B
  gate record `gate.verdicts.yaml` (`CodeSpecsGateRecordFromYaml`,
  `NewCodeSpecsGateRecord`, `ToYaml`, `VerdictFor`, `CheckAgainst(catalog)`,
  `WithVerdict`), with the `CodeSpecsGate*` verdict words and
  `CodeSpecsGateEntry`. `CodeSpecsExtractSetFromFiles([]CodeSpecsFile)` — an
  ordered slice, since Go maps are unordered — and
  `CodeSpecsExtractSetFromDirectory(path)` read a tree of extracts scoped by
  its gate record (`Extracts`, `Sources`, `Excluded`, `Gate`, `ByArea`,
  `EntriesForSection`, `EntriesAtPath`). Errors are `*CodeSpecsRecordError`.
  A gate entry's absent resolution/note is `""`, so `note: ""` reads as no
  note. The `codespecs_record_cases.json` corpus table pins it.
- CodeSpecs catalogue: `CodeSpecsAreaCatalog.Steps` carries the
  `codespecs_mapping.md` §4.4.6 authoring-step table as `CodeSpecsStep` rows
  (`Number`, `Title`, `Slice`, `PlacedBy`, `AreaCodes`); a catalogue without a
  `steps` key loads with none. `StepNumbered(n)` finds one step and
  `StepsFor(area)` returns the steps of `area.AuthoringSteps` in that order,
  skipping numbers the catalogue does not carry. The `stepCases` table of
  `codespecs_extract_cases.json` pins it.
- DocSpecs section-body replacement: `DocSpecsReplaceSectionBody(text,
  sectionID, body)` returns the document with one section's own body (the lines
  between its heading and the next heading of any level) replaced, every other
  byte kept; the region is found by the fence-aware `ParseDocSpecsDocument`.
  The body is trimmed of leading/trailing blank lines and framed by one blank
  line on each side (an empty body leaves a single blank line). It errors when
  the id names no section or several (listing their lines), and when the body
  holds a heading outside a fence or leaves a fence open.
  `DocSpecsDocument.AllSections()` lists every section depth-first. Pinned by
  the shared corpus table `docspecs_replace_cases.json`.
- YAML review pass: `EncodeYamlWithReview(document, tree, modelVersion,
  review)` writes the opaque `review:` pass back after the document pass
  (`EncodeYaml` is unchanged and writes none), through the exported
  `WriteReviewPass`: entries sorted by path with JSON-quoted keys, fields sorted
  by name, booleans/numbers/identifier-like strings plain, other strings as
  self-verified block scalars, lists as JSON flow, an empty map as
  `review: {}`. `DecodeYaml` now reads the review pass with the new
  `YamlParseTyped` (YAML 1.2 core-schema booleans, null and numbers), so a
  decode followed by an encode is byte-identical. `StaleReviewPaths(model,
  document, review)` lists the review paths that no longer resolve — unknown to
  the model, or running through a removed list item. Pinned by the shared
  corpus table `yaml_review_cases.json`.
- Markdown load/apply: `SpecDocumentFromMarkdown(text, model)` loads a DocSpecs
  Markdown document into a fresh document in one call and returns a
  `SpecMarkdownImport` (`Document`, `Result`, `Rejections()`); rejected blocks
  are reported, not loaded. `SpecDocument.ApplyMarkdownResult(result,
  allowRejections)` applies a parse result as a full overwrite of the roots it
  covers (SOM §11.7), keeping every other root, and refuses a result with
  rejections — changing nothing — unless they are allowed. Both are pinned by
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

- Generic TomSpecs object-model runtime for Go: section-path grammar, meta-data
  model loader, reflection/resolution, sparse document, validator, and the
  YAML/Markdown codecs.
- Zero external dependencies (Go standard library only); validated against the
  shared language-agnostic conformance corpus.
- Published under the domain-qualified module path
  `github.com/al-the-bear/tom_ai_build/tom_som_go_runtime`; the version is a VCS
  tag (`vMAJOR.MINOR.PATCH`) mirrored in the in-source `Version` constant
  (`doc.go`).
- The version tracks the TomSpecs model version; the runtime is hand-authored
  and its version is realigned by `tom_specs_clitool/bin/generate_som.dart`.
