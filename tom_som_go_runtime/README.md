# tom_som_go_runtime — generic Go SOM runtime

> **Cross-references.**
> [`tom_specs_model/doc/som_multiplatform_spec_model.md`](../tom_specs_model/doc/som_multiplatform_spec_model.md)
> is the SOM authority: `SOM §9` decides what a runtime must contain, `SOM §6`
> decides the split between the generic and the typed access path, `SOM §11` and
> `SOM §12` decide the `*.tomspecs.md` and `*.tomspecs.yaml` formats, and `SOM §19`
> decides the conformance corpus this port is measured against.
> [`tom_specs_model/doc/som_toolchains.md`](../tom_specs_model/doc/som_toolchains.md)
> decides this language plane's build and verify toolchain. This README says how
> to **use this package's code**; those documents own the model, the formats and
> the rules, and nothing here restates them.

Go port of the generic TomSpecs object-model runtime (paths, model, reflection,
document, validator, YAML/Markdown codecs). Zero external dependencies
(standard library only).

## Where this fits

TomSpecs specifications are documents with a *typed shape*: a spec model
describes which sections exist, what each may contain and how it serializes. The
SOM makes that model usable from nine languages, and each language is a **pair**
— a hand-written runtime (this module) holding everything that is the same
everywhere, and a generated `tom_som_go_v0` facade holding the typed structs for
one model version. Without the split, every regeneration would rewrite the
document store, the codecs and the validator; with it, the generator emits only
what actually changes when the model changes.

This module is a faithful transcription of the Dart reference,
[`tom_som_dart_runtime`](../tom_som_dart_runtime), and of the Python, Java,
JavaScript and TypeScript ports — it invents nothing, and "faithful" is a
measured claim rather than an intention: every port is validated against the same
goldens, byte for byte (`SOM §19`). Reach for it directly when you drive the
generic API by section path; otherwise depend on the typed facade, which
`require`s this module.

## Overview

A SOM document is **sparse and path-keyed**: values live in three stores
(content, form fields, list sequences) under the globally-unique section-ID path
they belong to, and an absent key means "no value" rather than an empty one.
`SpecDocument` is that store. Everything else in the module is a layer over it —
the meta-model (`SpecModel`, `SpecReflection`) that makes generic navigation
possible without generated structs, the byte-stable YAML and Markdown codecs, the
editing and validation tiers, and the Phase-4 CodeSpecs extractor.

It holds **no document values of its own** and contains **no generated typed
structs** — those belong to the per-language `tom_som_<lang>_v0` packages. The
module is `github.com/al-the-bear/tom_ai_build/tom_som_go_runtime`; the Go
package is `somruntime`.

## Installation

```bash
go get github.com/al-the-bear/tom_ai_build/tom_som_go_runtime@v1.1.0
```

Go has no central package registry — a version is a **VCS tag**
(`vMAJOR.MINOR.PATCH`) on this module, mirrored in the in-source `Version`
constant (`doc.go`). The version tracks the TomSpecs **model version**, and
`tom_som_go_v0` pins the same one — upgrade both together (`SOM §4.2`). See
[readme_howtointegrate.md](readme_howtointegrate.md) for the `go get` / version
tag / path-`replace` routes and how to pin.

## Features

### Modules

| File | Responsibility |
| --- | --- |
| `spec_paths.go` | The section-path grammar (root / child / list-item segments). |
| `spec_model.go` | The meta-data loader — the exported class graph (`SpecModel`, `SpecRoot`, `SpecClass`, `SpecField`, …). |
| `spec_model_links.go` | The typed readers of the link annotations (`tom_specs_model_rules.md` §9.7): `SpecSync`, `SpecSummaryOf`, `SpecDerivation`, `SpecInverseOf`, `SpecExtractsLinks`, `SpecSameAs` on classes and fields, and the form-field qualifiers `DerivedFrom`, `InverseOf`, `SummaryOf`. |
| `spec_place.go` | The place and filter grammar of the links between places (`tom_specs_model_rules.md` §9.7): `SpecPlace` (parsed, resolved under an anchor to the path its value is stored at, list items written `<list>-*`), `SpecPlaceFilter` (`<SECTIONID>.<field>=<value>`, `\|` alternatives, read by `countOf` too), the `@SameAs` bindings (`SpecSameAsBindings`) and the section positions of a root. |
| `spec_links_validator.go` | `ValidateLinks` — the link checks of one document: derived copies, rows, lookups and lists in step, inverses named back, ids named in a text with their rows, summaries against their details, `@SameAs` copies against their holders; a value holding pending marks is read with them rejected and listed (`linkValuePending`). A lookup with `newest` reads the matching row whose `newest` field holds the highest version (`SpecCompareVersions`; a tie: the later row), and its places are listed in `HistoryPlaces`. |
| `spec_derive_fields.go` | `DeriveFields` — the derived places of one document written (link ends and rows, derived values and lists, repeats and `@SameAs` copies, then counts, products and ranks), plain or as inline marks in a document under review (`SpecDeriveOptions`); a change that cannot be marked exactly is left `unmarkable`; `DryRun` works on a copy. It ends with each `@SameAs` copy's lists in its holder's order and every list numbered `<list>-1 … <list>-n`, so the result is the document its YAML reads back as (`Renamed`: old item path → new). |
| `spec_document_set.go` | `SpecDocumentSet` — a project's documents read side by side, one per root (`NewSpecDocumentSet`, `SpecDocumentSetFromFragments`, `LoadSpecDocumentSet`), with the anchor pairs of the synced classes; `SyncReport` (the shared places of each Phase 3 document against the Blueprint, the links across two documents, pending and unmarkable values, each document's own findings) and `RenameID` (an id renamed in every document at once). |
| `spec_prefill.go` | `Prefill` — a Phase 3 document started from the Blueprint: the pairs that hold nothing yet copied with their elements' ids, then derived. |
| `spec_backfill.go` | `Backfill` — the accepted Phase 3 end state carried into the Blueprint as plain values, with one revision entry, every list numbered positionally; refused while a document holds marks or annotation blocks. |
| `spec_reflection.go` | Value-free enumeration + path resolution (`SpecReflection`, `SpecResolution`, `SpecNodeKind*`). |
| `spec_document.go` | A sparse in-memory document — values keyed by section path; the heading change ids of a release (`Changes` / `SetChanges` / `ChangesPaths`, SOM §11.2) and the embedded members (`Embedded` / `SetEmbedded` / `EmbeddedEntry`, `EmbeddedBinding`; SOM §11.3 rule 7) among its stores. `SetContent` answers the refusal of a bound embedded member (`*SpecEmbeddedException`). |
| `spec_document_assembly.go` | Assembles one document from fragments written in parallel (`AssembleSpecDocuments`, `SpecDocumentAssemble`) — a refusing merge: a place two fragments both write is reported as a `SpecAssemblyOverlap` and yields no document. |
| `spec_typed_values.go` | Parse/format at the store boundary — the one place the text form of an `int` / `double` / `num` / `bool` / enum-name is decided; a typed value holding inline marks reads as its old value (`SomTypedReading`, SOM §11.9.3). |
| `spec_editor.go` | The generic meta-model-driven modification API (`SpecEditor`) — typed edits over any path, without a generated facade; an embedded member is written through `SetEmbeddedValue` (checked against its schema, `Schemas`), and with a `SpecChangeWriter` (`Changes`) every value, list item, move (`MoveListItem`) and cleared section is written through the release write path. |
| `spec_validator.go` | Validates a document's values against the model (typed values and references under review read as their old value); `SpecDerivedNumbers` gives the values `countOf`, `productOf` and `rankOf` call for. `ValidateDocument` / `ValidateDocumentWithSchemas(model, doc, schemas)` run the ten phases of SOM §9, the link checks of `ValidateLinks` as phases 9 and 10, the embedded members as phase 11 (against the bundled schema copies, or the resolver given; `SpecValidationError.Line`, the warning `embeddedComments`, `IsWarning`), the review annotations with the change-item tokens (`changeTokenWithoutMark`, `changeTokenMalformed`, `changeItemInvalid`), then the heading change ids (`changesMalformed`); a document holding release change marks is checked as the release has it so far. |
| `spec_text_pattern.go` | The portable pattern subset (`SomTextPattern`) — a hand-written leftmost-first backtracker over UTF-16 code units, so match spans agree with every other runtime (Go's RE2-based `regexp` is leftmost-longest and would not). |
| `spec_query.go` | The lexical/structural query surface (`SpecQueryEngine`, `SpecQuery`, `SpecQueryCursor`) plus the flat tier-1 node projection (`SpecNodeProjection`). |
| `spec_node_creation.go` | The constrained node-creation gate (`CheckAddNode`, `SpecNodeCreator`) — a document may only grow in ways the model permits. |
| `spec_codespecs_extract.go` | The Phase-4 CodeSpecs specification extract generator (`CodeSpecsExtractor`, `CodeSpecsAreaCatalog`) — per-area, verbatim, with provenance. Walks one `@Document` root, resolved at construction from an optional root-type argument (`codespecs_prompt.md` §5). |
| `spec_impact_walk.go` | The impact walk of the `tom_specs` change mode: `SpecImpactWalk` lists every section of every document root of the model for a specification (a root without a document over an empty one) — section-id chain, class, fill state, value count, CodeSpecs routing — and an empty list of sections as a template `<list>/*`; `SpecImpactLevelOf` records how far the project has come from a listing of its spec root (`SpecImpactLevel`); `SpecImpactDocumentFiles` finds the current documents in that listing; `SpecImpactWalkMarkdown` writes the table. Pure (no IO). |
| `spec_generation_units.go` | The generation-unit register of a document (SOM §11.2): `SpecGenerationUnits` reads each unit (`SpecGenerationUnit`: id, kind, mappings per area, the standard `Emitters` it ships), recognised by `@NoArtifact(generation)` as validation phase 8 recognises it; `SpecStandardEmitters` lists the emitters an emitter may name (phase 8 reports any other as `unitEmitterUnknown`); `SpecDefaultUnits` is the default destination of an area — the extract fills an entry's `Units` from it when no section stores units. |
| `spec_codespecs_gate.go` | The Phase-4 Stage-A gate (`CodeSpecsGate`) — checks A1–A5 of `codespecs_prompt.md` §4 run as one over model, document, area catalogue (its `gate` tables) and DocSpecs schema; a check that cannot run is reported not run and fails the gate. |
| `spec_codespecs_records.go` | Reads a Phase-4 run back: `CodeSpecsExtractFromYaml` (the byte-stable inverse of `ToYaml`), the Stage-B gate record `gate.verdicts.yaml` (`CodeSpecsGateRecord` — read, checked, written), and `CodeSpecsExtractSet`, a tree of extracts scoped by its gate record. |
| `spec_document_yaml.go` | Byte-stable `*.tomspecs.yaml` codec (`SOM §12`): an embedded member written as the YAML list or mapping itself, canonically (SOM §12.3 rule 8; `EncodeYamlWithSchemas` / `DecodeYamlWithSchemas` take a `SpecSchemaResolver`), the heading change ids as the list `changes:` after `units`. |
| `spec_document_markdown.go` | Meta-data-driven Markdown import/export codec (`SOM §11`): the emitter writes the reading view's form tables, record tables, reference lines and section tables with an anchor in every heading, a value no table cell holds as a `Field:` paragraph (SOM §11.2, §11.4, §11.5); with `HeadingDivs` styled-div headings below level six and with `ReadableHeader` a stripped rendition's readable header (SOM §11.1, §11.2); the parser reads them (a form or section table headed `TomSpecField` or `DocSpecsField`, any case; the writer writes `TomSpecField`), styled-div headings and the older `Field:` layout, skips a readable header (`SpecMarkdownResult.ReadableHeader`) and stops at the appendix marker; an import accepting rejections keeps each rejected block as a `rejected` div for review (SOM §11.7); the anchors below a list item and in a `@SameAs` copy are qualified, a `linked` marker follows each markable heading and the generated parts open their sections (SOM §11.2, §11.11, §11.12; fields `LinkedMarkers`, `GeneratedParts`), all removed on parse. |
| `spec_document_markdown_linked.go` | The rendition's navigation: qualified anchors below a list item and in a `@SameAs` copy (SOM §11.2), the `linked` marker of each link (`Also in`, `Summary of`, `Summarised in`, `Derived from`, `Extracted from`, `Copy of`, `Copied to`) and the summary rows' `Id` links (SOM §11.11). |
| `spec_document_markdown_generated.go` | The rendition's generated parts (SOM §11.12): the requirement views' tables in `derived` blocks, read back as nothing. |
| `spec_document_strip.go` | Stripped renditions (SOM §11.10). The strip of one value: `StripNotationText(value, options)` drops, unmarks or moves to the appendix the secondary prose of the named kinds (`provenance`, `trace`, `editorial`, `aside`, `linked`, `derived`, `comments`) and returns a `SpecStripTextResult` — the text, the counts per kind, `MarksDropped`, the appendix entries (`SpecAppendixEntry`) and the pieces it removed (`SpecStripPiece`, UTF-16 offsets); a value with a notation error is refused unchanged. `SpecStripOptionsFromNames` reads the kind names a user gives (`all`, comma-joined lists) and refuses a misuse with `SpecStripUsageError`. The strip of a document: `SpecDocumentStrip{}.Strip` strips every value into a copy with the emptying rule and writes its readable rendition, the readable header (`SpecReadableHeader`, `SpecReadableSource`) and the appendix *Notes* included (`SpecStripResult`); dropping or unmarking `linked` / `derived` leaves the markers / generated parts out. |
| `spec_document_merge.go` | The merge back of an edited stripped rendition (SOM §11.10). One value: `MergeStrippedValue(original, stripped, edited, pieces)` puts every piece the strip removed back between its unchanged neighbours, places it after an edited run (`SpecStripMergePlaced`) or reports a conflict (`SpecStripMergeConflict`: `crossesBoundary`, `sentenceRemoved`, `stripTextEdited`, `unplaceable`, `notation`, `annotations`) in a `SpecStripValueMerge`. A document: `SpecStripMerge{}.Merge(original, edited, options)` reads the switches from the readable header (or `SpecStripMergeOptions.Options`), merges three ways from a base when the original is stale (`CurrentRevision`, `Base`, `LoadBase`; `GitShowFile` reads a commit's file), refuses structural edits (`SpecStripMergeRefusal`), takes a wrapped paragraph read back on one line as no edit (SOM §11.4 rule 13) and checks the merged document strips back and adds no finding (`SpecStripMergeResult`: `OK`, `ExitCode`, `Report`). |
| `som_facade.go` | Editing-facade base types (`SomNode`, `SomScalar`, `SomList[T]`) for the generated `tom_som_go_v0`. |
| `spec_review_annotations.go` | Review annotations (SOM §11.9): comments, questions and their answers (team and individual), inline marks, in headlines too under `KSpecHeadlineField` (`SpecReviewAnnotations`: insert, answer, decide, comment on a change, assign comment ids, strip, validate), conflict blocks, change times and attribution. Release change marks (a mark followed by its change-item token `{#CHI-ITEM-3}`, SOM §11.9.3) are read and listed (`ReleaseChange`, `ChangeItems`), never decided in a review (reported as skipped, `SpecMarkSkip`); `AcceptReleaseChangesText`, `RejectReleaseChangesText`, `ReleaseCleanText`, `ReleaseChangeMarksOf`, `RemoveAnnotationBlocksText`, `HasReleaseChangeMarks`. With a `ChangeWriter`, `SetMarked` / `MarkAgainst` write release change marks and `DecideMarks`, `AcceptAllMarksChecked` and `RemoveAllAnnotations` write an accepted proposal as one. A value a bound document refuses is reported (`SpecMarkRefusal`). |
| `spec_review_merge.go` | Team review (SOM §11.9.8): `MergeReviews` / `MergeMarkdownReviews` merge the returned copies of a round into one document with votes, individual answers and conflict blocks. |
| `spec_answers.go` | A review round's answers (SOM §11.9.7): `ExtractAnswers` collects the answered questions and comments with their section-id chain and line, `RenderAnswers` writes `answers.md`. |
| `spec_meta.go` | The metadata tree types (`SomMetaTree`, `SomMetaNode`, …) the YAML codec and the facade navigate by. |
| `spec_meta_bridge.go` | `BuildSomMetaTree` — the metadata tree of a model, for one root or all. |
| `spec_meta_diff.go` | `SomMetaNodeDiff` — the first difference between two metadata trees, or `""` (form fields compared with their `Code`, `URL` and `MultiParagraph` flags); an optional position prefix. |
| `spec_notation.go` | The reading notation's scanner (DocSpecs Reading Notation): `ScanNotation` returns a value's divs, spans and citations (`NotationElement`, UTF-16 ranges) and the notation's findings (`NotationFinding`, `NotationFindingCode`, `NotationSeverity`), which the DocSpecs validator reports as rules. |
| `spec_section_id.go` | List-item section ids: `GenerateListItemSectionID`, `EncodeTwoLetterDate`, `EffectiveListItemSectionID`, `SectionIDPatternPrefix`, `SpecSectionIDCollision`. |
| `spec_serialization_order.go` | `SpecSerializationOrder` — the model's member order (`OrderKey`, `OrderPaths`, `OrderFormFields`), which every codec writes in. |
| `docspecs_validator.go` | DocSpecs Markdown documents: the schema-free parse (`DocSpecsDocument`, its sections and `AllSections`), the schema check (`DocSpecsValidator`, with the nine reading-notation rules; `NewDocSpecsValidatorWithTomSpecs(schema, true)`: scanned per form-field value, unknown kinds and classless divs reported; it reads the reading view's form tables (headed `TomSpecField` or `DocSpecsField`, any case), list bodies (`refs`, `records`), section tables and styled-div headings, `docspecs_validator_tables.go`; a stripped rendition's readable header and appendix are skipped; a `format: yaml` section type's `content:` block is checked as embedded YAML, its JSON Schemas found through `NewDocSpecsValidatorWithSchemas(schema, resolver)`) and `DocSpecsReplaceSectionBody`. |
| `spec_embedded.go`, `spec_embedded_api.go` | Embedded YAML sections (SOM §11.3 rule 7, SOM §12.3 rule 8): the `content:` block (`SpecEmbeddedContent`, `SpecEmbeddedContentFromDocSpecs`) or a member annotated `@ContentType('Embedded', …)` (`SpecEmbeddedContentOfField` / `SpecEmbeddedContentOfMeta`), the section's one fenced `yaml` block (`FindEmbeddedYamlBlock`), its value with each node's line (`ParseEmbeddedYaml`) and the checks (`CheckEmbeddedYaml`, `CheckEmbeddedValue`, `CheckEmbeddedStored`) under the seven `embedded…` rules. The SOM side: `SpecEmbedded` / `SpecSetEmbedded` / `SpecEmbeddedEntry` read, write canonically (`WriteEmbeddedYaml`: keys in the schema's order, `SpecSchemaView`) and address (`DEPCH#DEP-3`, `SpecEmbeddedSectionID`) an embedded member; `SpecEmbeddedBinding` makes every write of a bound document canonical or refused (`SpecEmbeddedException`). |
| `spec_json_schema.go`, `spec_schema_view.go`, `spec_bundled_schemas.go` | The JSON Schemas of embedded sections: `SpecSchemaResolver` (override folders by `<id>/<version>/<id>.schema.json`, then the bundled copies; a base folder, `file:` URIs; never the network), `SpecJsonSchemaChecker` (the supported keywords, each unsupported one reported; a `pattern` RE2 cannot compile is reported unsupported), `SpecSchemaView` (the property order and the schema of a key or list item the canonical writing reads), `SpecJsonPath`, `SpecJSONEncode`. `spec_bundled_schemas.go` is generated, not edited: `SpecBundledJsonSchemas`, the published `change-report` 1.0 / 1.1 and `dependency-change` and `todo` 1.0 to 1.4 schemas byte for byte, written by `tom_som_conformance/tool/bundle_embedded_schemas.dart` from `tom_binaries/schemas/`. Go's RE2 has no lookahead: the todo and dependency-change schemas 1.0 to 1.3 keep the id pattern `^(?=.*[a-zäñößü])…` and it is reported unsupported here (`embeddedSchemaUnsupported`); 1.4, which the model names and new documents use, writes it without a lookahead and is checked. |
| `spec_change_items.go` | The change items of a release as the documents name them (SOM §11.2 `changes`): `CHI-ITEM-<n>` or `<version>:CHI-ITEM-<n>` (`IsChangeItem`, `ParseChangeItem`), the release version pattern (`IsReleaseVersion`), and `ChangesProblem` — why a heading's change ids are no list of distinct change items (`changesMalformed`). |
| `spec_release.go`, `spec_release_checks.go` | The release document `PRM` read with its Solution Blueprint (`tom_specs_model_rules.md` §2.7): `ReadSpecRelease(set)` answers typed views of the release (its taken-in releases, replays and owed replays), its change set (`SpecChangeItem`, `SpecDefectDetail`), providers, dependency changes (the embedded list `DEPCH`, `SpecDependencyChange`), synchronization points, impact set and delivery record. `ReleaseChecks(set, atGate)`: references resolve, categories fit the kind (`ReleaseCategoryTable`, `ReleaseCategoryCondition`), a category C feature is not blocked, every heading change id names an item of the change set or a qualified taken-in item, a category F item at a gate is complete, delivered only when the delivery record's conditions hold; `ReleaseLineFindings` checks versions, bases and the releases in work per line (`SpecReleaseFinding`, `SpecReleaseFindingCode`). |
| `spec_change_text.go`, `spec_change_marks.go`, `spec_change_mode.go` | The write path of a release in work (SOM §11.9.3 *Release change marks*, SOM §11.2 `changes`): `ChangeMarkText` (`SpecChangeMarkedText`), `SpecChangeContext` (the change items, author and time a write is attributed to), `SpecChangeWriter` (values marked against their round original, structure recorded in the heading change ids, embedded prose marked inside its strings, `Adopt` of a whole operation's result), `SpecChangeModeOf`, `SpecReleaseOfPrm` and `NewSpecChangeWriterForRelease` (whether a release marks its writes), `SpecReleaseView`, `SpecChangeRefusal` (`releasedFolder`, `noActiveChangeItems`, `changeItemInvalid`, `reviewMarkInTheWay`), and `RenameIDInRelease`. |
| `spec_release_versions.go` | `CompareReleaseVersions` (semantic-version precedence) and `ReleaseVersionBump` (which part of a version rises to another), shared by the release tools. |
| `spec_version_compare.go`, `spec_diff.go` | The semantic comparison of two versions (`tom_specs_release_cycles.md` §RCY-MRK): `CompareSpecVersions` compares two versions of one document value by value (`SpecVersionComparison`, `SpecVersionChange`, `SpecEmbeddedChange`; list items matched by section id, embedded YAML by key, different model stamps as added / removed), read as a view reads them (`SpecCompareView`, `SpecCompareViewText`, `SpecRoundOriginalText`); `SpecDiffOf` (Dart `specDiff`) diffs two document sets by document path, fragments assembled first (`SpecDiff`, `SpecDiffChange`, `SpecDiffDocument`, `SpecDiffOptions`, `SpecDiffMarks`, `SpecDiffRefusal`), `SpecDiffMarkdown` its report. |
| `spec_three_way_merge.go` | `MergeThreeWay` — two versions merged against their common base on the review merge engine: list items and sections added, removed and moved (matched by section id), values per paragraph, field or headline, embedded YAML by key, a conflict as an `X-<n>` block (`SpecThreeWayOptions`, `SpecThreeWayResult`, `SpecThreeWayReport`, `SpecThreeWayChange`, `SpecThreeWayConflict`, `SpecThreeWayRename`); `SplitIntoFragments` cuts a merged document back into its fragments. |
| `spec_round_end.go`, `spec_section_history.go`, `spec_release_report.go` | The end of a review round (`tom_specs_change_report.md`): `RoundEnd` answers a `SpecRoundEnd` — the round's changes with their change items and attribution (`SpecRoundChange`, `SpecRoundSection`), the `change-report/1.0` DocSpecs Markdown with its embedded YAML section, and the documents with their release change marks removed while reviewers' proposals stay (`SpecRemovedMarks`) — or a `SpecRoundEndRefusal`; `BaseToReleaseReport`, `SpecRoundEndRelease`, `SpecSectionChain` (the planning writes it lists apart come from `SpecPlanningWrites` of `spec_dep_update.go`). `ReadSpecChangeReport` and `SectionHistory` give one section's history over the round reports (`SpecSectionHistory`, `SpecSectionHistoryRefusal`); `ReleaseReport` assembles a release's change report (`SpecReleaseReport`). |
| `spec_take_in.go`, `spec_replay.go` | Work between release lines (`tom_specs_release_cycles.md` §RCY-PAR): `TakeIn` merges a released release of another line into the release in work as release change marks naming qualified items (`1.4.1:CHI-ITEM-2`), records it in `takenIn`, runs the set checks and sets the taken-in paths against the impact set (`SpecTakeInResult`, `SpecTakeInMark`, `SpecTakeInOverlap`, `SpecTakeInRefusal`), `TakeInFlowsForward`; `Replay` (a new patch release replaying a released one's items), `OweReplay` and `OwedReplayStates` (`SpecReplayResult`, `SpecOweReplayResult`, `SpecOwedReplayState`, `SpecReplayRefusal` with `SpecReplayRefusalCode`). |
| `spec_release_folder.go`, `spec_change_set.go`, `spec_consolidate.go` | `CreateReleaseFolder` — a release folder from its base: documents with their heading change ids stripped and a new `PRM` carrying the open state over (`SpecReleaseFolderRequest`, `SpecReleaseFolder`, `SpecReleaseFolderRefusal`); `ApplyChangeSetOps` — add, take, remove, drop and move on a `PRM`'s change set, all or nothing (`SpecChangeSetOp`, `SpecChangeSetResult`, `SpecChangeSetRefusalCode`); `Consolidate` — what a major's released releases delivered and what not (`SpecConsolidation`, `SpecConsolidationFindingCode`), `ReleaseMinorLine`. |
| `spec_sync_check.go` | `SyncCheck` — a release's shared sections against a partner's, one `SpecSyncVerdict` per section against the agreed versions (`SpecSyncResult`); `SharedSectionsOf`, `ResolveSharedSection`, `SharedSectionValues`, `SectionExtract`, `AlignExtract`. |
| `spec_dep_check.go` | `CheckDependencies` — the dependency double check (`tomspecs :spec-dep-check`): a release's dependency changes and change items (the `PRM`) against a todo snapshot (`SpecDepTodo`, `SpecDepTodoProcess`), read-only, with the options `OtherReleases`, `ExcusedEntries`, `Gate`, `PrmFile` and `IntegrationAt` (`SpecDepCheckOptions`); its findings (`SpecDepCheckFinding`, `SpecDepCheckResult`) carry a `SpecDepCheckCode` (`depNotFiled`, `depOrphanTodo`, `depStateMismatch`, `depBodyDrift`, `depAddedTodo`, `depNotAvailable`, `depUnneeded`, `depMissing`, `depRefDeleted`, `ciNoTodo`, `ciTodoNotInSet`, `ciStateMismatch`, `ciTwoTodos`, `todoFileUnreadable`); `PhaseAfterGate`. |
| `spec_dep_update.go` | `PlanDependencyUpdate` and `ApplyDependencyUpdate` — the dependency update (`tomspecs :spec-dep-update`): a release's dependency changes against a todo snapshot (`SpecDepTodo` with its `Due`), with the options `OwnerQuest`, `PrmSource`, `InterfaceBodies`, `ProviderReleases`, `PhaseDates` and the double check's (`SpecDepUpdateOptions`); the plan `SpecDepUpdatePlan` (format `dependency-update-plan/1.0`: create, update, place, proposals, messages, derived, prmWrites, check) in a `SpecDepUpdateResult` whose `WriteTo` writes the planning state with `SetEmbedded` (no change marks); `SpecDepUpdateRefusal` (`embeddedParse`, `embeddedSchema`, `appliedInvalid`), `SpecDepProposalKind` (`interfaceChanged`, `negotiationOutcome`, `bodyRefresh`, `memberAdded`, `todoDeleted`), `DepUpdateIDStem`, `DepGroupTrackingStatus`, the constants (`SpecDepUpdatePlanFormat`, `SpecDepUpdatePlanVersion`, `SpecDepUpdatePlanSchemaID`, `SpecDepUpdateAppliedFormat`, `SpecDepTrackingFlow`, `SpecDepUpdateOnEvent`, `SpecDepEntryStates`); `SpecPlanningWrites` with `SpecDepChangesMediaType` and `SpecDepPlanningPlaces`, which the round end lists apart. |
| `spec_candidates_sync.go` | `PlanCandidatesSync` — the candidates sync (`tomspecs :spec-candidates-sync`, `tom_specs_release_cycles.md` §RCY-CAN-PRO): the Solution Blueprint's deferred features and the features of its stage plan not delivered yet, against the product's releases (only those with status `released` count; a release in work keeps its scope) and a todo snapshot (`SpecDepTodo` with its `Title`, `Description`, `GroupKind`, `Product`, `BlockedBy`), with the options `Quest`, `Product` and `BlueprintSource` (`CandidatesSyncOptions`); the plan `SpecCandidatesSyncPlan` (format `candidates-sync-plan/1.0`: ensureGroups, create, update, move, cancel, findings, releases, candidatesGroup, idStem) with `IsEmpty`; `CandidatesSyncIDStem`, `CandidatesFileOf` and the constants (`CandidatesSyncPlanFormat`, `CandidatesSyncPlanVersion`, `CandidatesSyncPlanSchemaID`, `CandidateFlow`, `CandidateFlowAccepted`, `CandidateCategoryFeature`, `CandidateClosedStatuses`). It computes; it writes nothing. |
| `spec_impact_set.go` | `ImpactSet` — a release's impact set from the impact walk and the analyst's verdicts (`ReadSpecImpactVerdicts`, `ReadImpactTestsMap`): written and relied-on sections, areas with their IR documents (`CodeSpecsIrDocument`), tests, code, per change item, and its size measure; `ImpactEvaluationMarkdown`. |
| `spec_major_baseline.go` | `MajorBaseline` — the history reset of a new major (the baseline entry `BaselineEntryID`, the dropped revision entries; `SpecMajorBaselineRefusalCode`, `SpecBaselineStatus`), `RevisionListPath`, `SpecItemIDOf`, `ReleaseMajorOf`; the clarification merge: `ClarificationWorklist`, `TestMappingsOfBacklinks`, `CheckClarifications` (`SpecClarificationFindingCode`, `SpecClarificationOutcome`). |
| `spec_release_views.go`, `spec_defect_tools.go` | What the documents say for a release: `ReleaseViewFeatures`, `ReleaseView` (items of undelivered features marked or omitted, `SpecReleaseViewLater`, `SpecReleaseViewState`; the result type `SpecReleaseViewResult`, Dart `SpecReleaseView`), `ReleaseNotes`, `SpecTraceOf` (Dart `specTrace`; `SpecTrace`, `SpecTraceState`); `SpecCriteria` lists every criterion and example (`SpecCriterion`, `CriterionLists`). |
| `spec_schema_validation.go` | `ValidateSpecDocument` — the DocSpecs schema tier over a document's Markdown rendition. |
| `yaml.go` | The YAML reader the codec uses (`YamlParse`, `YamlParseMap`; a line it cannot place is a `*YamlSyntaxError`, never skipped) and the insertion-ordered `YamlMap` the review pass is read into. |
| `yaml_full.go` | The full YAML 1.2 reader of embedded sections (`ParseYamlNode`): flow collections, anchors and aliases, quoted and block scalars, each `YamlNode` with its place in the text. |

## Quick start

```go
import som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"

doc := som.NewSpecDocument()
doc.SetContent("SBP/content", "A unifying order platform.")
fmt.Println(doc.Content("SBP/content"))
// A unifying order platform.
```

## Usage

### The generic path

Load the exported class graph, then resolve paths against it — no generated
structs involved:

```go
model, err := som.SpecModelFromJSON(metaBytes)
if err != nil {
    log.Fatal(err)
}
reflection := som.NewSpecReflection(model)

fmt.Println(reflection.Resolve("SBP/content") != nil)
// true
fmt.Println(len(som.ValidateDocument(model, doc)) == 0)
// true
```

### Zero external dependencies

The module depends only on the Go standard library — no third-party packages.
JSON parsing uses `encoding/json`; YAML uses a **hand-rolled, dependency-free**
parser (`yaml.go`, the constrained docspecs subset, ported from the Java
runtime's `Yaml.java`; `yaml_full.go`, the full reader of embedded sections,
ported from the TypeScript runtime's `parseYamlNode`). Byte-stable `*.tomspecs.yaml` output requires a custom
`jsJSONString` that matches JavaScript's `JSON.stringify` exactly — Go's
`encoding/json` HTML-escapes `<`, `>`, `&` and U+2028/U+2029, so it is **not**
used for the on-disk YAML scalars.

### Go-specific surface

Go has no classes, exceptions, or enums, so the facade differs from the other
ports in idiomatic ways the emitter mirrors:

- **Exported (Capitalized) accessors** — model field `vision` becomes method
  `Vision()` / `SetVision(string)`. Capitalizing the first letter also makes Go
  keyword collisions impossible (Go keywords are all lowercase).
- **`SomNode` exposes the bound document/path through exported methods `Doc()` /
  `Path()`** over unexported fields, with `NewSomNode` as constructor. A generated
  facade method named `Doc` or `Path` would *shadow* these promoted methods and
  self-recurse, so the Go emitter reserves those two Pascal-cased names — the Go
  analogue of the TypeScript `doc`/`path` guard.
- **Errors instead of exceptions** — the version check returns
  `*SomVersionError`; root constructors return `(*T, error)`.

### Consumed by `tom_som_go_v0`

The generated typed model imports the facade and runtime types from this module
(`import som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"`). The
generator wires resolution with a
`require github.com/al-the-bear/tom_ai_build/tom_som_go_runtime v0.0.0` + a
relative `replace … => ../tom_som_go_runtime` in the `v0` module's `go.mod` (the
Go analogue of the TS relative `file:` dependency), so the module builds both
standalone (external `go get`, resolved via VCS) and in-repo, while keeping the
generated source path-free and golden-stable.

### Building and running the tests

Correctness is defined by the shared, language-agnostic conformance corpus in
[`tom_som_conformance/corpus`](../tom_som_conformance), generated from the Dart
reference. This port is validated against the exact same goldens every other port
uses (`SOM §19`):

```bash
go build ./...                                  # compile the runtime
go vet ./...                                    # static checks
go test ./tests/ -run Conformance -count=1 -v   # → "OK: N checks passed"
testkit :test                                   # conformance + the per-module suites
```

The section-automation tables of this port run in
`tests/conformance_links_test.go`, `tests/conformance_document_set_test.go`
and `tests/conformance_rendition_test.go`:
the link readers and the place / filter grammar (`link_reader_cases.json`),
`ValidateLinks` (`link_validation_cases.json`), the typed inline marks
(`typedCases`), the document set with `SyncReport` and `RenameID`
(`document_set_cases.json`), `DeriveFields` (`derive_cases.json`), `Prefill`
and `Backfill` (`prefill_cases.json`, `backfill_cases.json`), the rendition's
navigation and generated parts (`link_rendition_cases.json`, and the schema
tier over the real model's renditions with and without them,
`uam_requirements_cut.json`) — over the fixture model `corpus/links.meta.json` and, for the cases naming it, the real
model of `tom_som_dart_v0/meta/`.

The runner reproduces every golden byte-for-byte and exercises the same cases as
the Dart/Python/Java/JavaScript/TypeScript runners: model meta-data load,
`state.json` round-trip, YAML encode/decode, Markdown export/round-trip (held to
`expected.tables.md`), the **Markdown→memory landing** check (the `md.land.*`
shared contract — parsing `expected.tables.md` or `expected.tomspecs.md` lands
the same memory as the YAML route), reflection resolution,
validation, the imperative operations script, and the Phase-4 CodeSpecs extract
tier (routing verdicts, the per-area YAML/Markdown goldens, the verbatim-copy
guard and the `ROUTE-TOTAL` error cases), the stripped renditions
(`strip_cases.json`) and the merge back of an edited one
(`strip_merge_cases.json`).

It also replays every case of `embedded_cases.json`
(`tests/conformance_embedded_test.go`), of `release_check_cases.json`
(`tests/conformance_release_test.go`, `TestConformanceRelease`) and of
`release_mark_cases.json` and `change_write_cases.json`
(`tests/conformance_change_marks_test.go`,
`TestConformanceReleaseChangeMarks`), each writing its outcome log and
checking it byte for byte against
`tom_som_conformance/golden/<area>/go.log` (`embedded`, `release`,
`release_marks`, `change_write`; `UPDATE_EMBEDDED=1`, `UPDATE_RELEASE=1`,
`UPDATE_CHANGE_MARKS=1` rewrite them) and against `dart.log`.

The release tools have one runner each, `tests/conformance_<table>_test.go`
(`TestConformance<Table>`), replaying `<table>_cases.json` and writing
`golden/<table>/go.log` for the tables `diff`, `three_way_merge`,
`round_end`, `section_history`, `take_in`, `release_folder`, `impact_set`,
`release_report`, `change_set`, `replay`, `sync_check`, `consolidate`,
`major_baseline`, `clarification`, `release_views`, `defect_criteria`,
`dep_check`, `dep_update` and `candidates_sync`
(`UPDATE_<TABLE>=1`, e.g. `UPDATE_THREE_WAY_MERGE=1`, or `UPDATE_CORPUS=1`
rewrites them).

### Writing in a release

Once a release is in work, every change a writer makes to its documents is a
release change mark naming the change items it serves (SOM §11.9.3, *Release
change marks*), and the section the changed value belongs to — not its
parents — collects the items in its heading change ids (SOM §11.2
`changes`). `SpecChangeWriter` is the one write path:

```go
release, _ := som.SpecReleaseOfPrm(model, prm)
context := &som.SpecChangeContext{ChangeItems: []string{"CHI-ITEM-3"}, Author: "agent_spec_author"}
writer, err := som.NewSpecChangeWriterForRelease(doc, release, context, false, model, nil)
if err == nil && writer != nil { // nil: the release writes plain
	writer.SetContent("SBP/SCOPE", "Sessions expire after 15 minutes.")
	// Sessions expire after {~~ 30 ~> 15 ~~}{@agent_spec_author …}{#CHI-ITEM-3} minutes.
}
```

- **When it marks** (`SpecChangeModeOf`): a release `inWork`, its kind not
  `initial`, with a change set. The initial development, a planned release
  and one without a change set write plain (no writer); a `released` or
  `withdrawn` one refuses every write (`releasedFolder`) unless
  `allowReleased`. A context without items is refused
  (`noActiveChangeItems`), an item of neither form too (`changeItemInvalid`).
- **A value** (`SetValue`, `SetContent`, `SetFormField`, `SetHeadline`) is
  marked against its round original with `ChangeMarkText`: a second edit of a
  passage updates its mark, never nests one; a mark overlapping an earlier
  item's names both; an unchanged mark keeps its tokens. A reviewer's
  proposal (a mark without a token) stays a mark of its own; a write that
  would change the passage it holds is refused (`reviewMarkInTheWay`).
- **Structure**: a new list item gets the items in its own heading's change
  ids and its values are written plain; a removed one puts them on its
  list's heading; a moved or renamed item keeps its ids and gets the items;
  `ClearSection` marks every value deleted (all or nothing).
- **Embedded values** (`SetEmbedded`): the prose fields of an entry — a
  string whose schema declares `contentMediaType: text/markdown` — are
  marked inside the string; every other changed key is recorded only through
  the heading change ids of the embedded section; a new entry is plain.
- **Whole operations** run plain on the release's view of a document
  (`SpecReleaseView`: its release change marks accepted) and hand the result
  to `Adopt`, which writes it as release change marks (all or nothing).
  `DeriveFields`, `Backfill`, `Prefill`, `SpecStripMerge{}.Merge` (their
  options' `Changes`) and `RenameIDInRelease` do this; `SpecEditor` and
  `SpecReviewAnnotations` take the writer itself.

A release change mark is never decided in a review (accept all and reject all
report it as skipped, `changeMark`; an explicit decision is refused). With a
change writer, `DecideMarks`, `AcceptAllMarksChecked` and
`RemoveAllAnnotations` write an accepted proposal as a release change mark;
`RemoveAllAnnotations` keeps the release change marks and refuses a conflict
block.

## Architecture

```text
        typed path                          generic path
    tom_som_go_v0         ─────▶   SomNode / SomScalar / SomList[T]
            │                                   │
            └───────────────┬───────────────────┘
                            ▼
                      SpecDocument         sparse, path-keyed value stores
                            │
        ┌───────────────────┼────────────────────┐
        ▼                   ▼                    ▼
  SpecReflection       SpecEditor          spec_document_yaml.go
  SpecQueryEngine      ValidateDocument    spec_document_markdown.go
        │
        ▼
     SpecModel  ◀── meta/spec_model.meta.json
```

| Type | Responsibility |
| --- | --- |
| `SpecDocument` | The sparse, path-keyed store of a document's content, form and list values. |
| `AssembleSpecDocuments` | Merges an ordered slice of named fragments into one document, refusing any place two fragments both write (`SpecDocumentAssembly`, `SpecAssemblyOverlap`). |
| `SpecDocument.MoveListItem` | Moves a list item to another position of its list, or into another list of the same element class; renumbers the affected lists, carries every value under each item and pins the old id of an anonymous item whose position changed (`SpecListItemMove`). `RekeyReview` re-keys a `review:` pass with the move's `Renamed` map. |
| `SpecModel` | The exported class graph — roots, classes, fields, annotations. |
| `SpecReflection` | Resolves and enumerates paths against the model without reading values. |
| `SpecEditor` | Typed edits over any path, driven by the meta-model rather than by generated structs. |
| `SpecNodeCreator` | The creation gate — a document may only grow in ways the model permits. |
| `ValidateDocument` | The instance tier: a filled document's values checked against the model. |
| `EncodeYaml` / `DecodeYaml` | Byte-stable `*.tomspecs.yaml` encode/decode (`EncodeYamlWithReview` with a `review:` pass; `WriteScalar`, `WriteHeader`, `YamlKey` and `ReviewScalar` are the writer's pieces). |
| `SpecDocumentMarkdown` | DocSpecs-conform Markdown export, parse and round-trip. |
| `StripNotationText` | The strip of one value (SOM §11.10): secondary prose dropped, unmarked or moved to an appendix, with the pieces that went. |
| `SpecDocumentStrip` | The strip of a whole document (SOM §11.10): the stripped copy, the emptying rule, the appendix and the readable rendition with its readable header, checked to read back and validate. |
| `MergeStrippedValue` | The merge back of one edited stripped value (SOM §11.10): the pieces put back, placed or in conflict. |
| `SpecStripMerge` | The merge back of an edited readable rendition onto its document (SOM §11.10): three-way when stale, structural edits refused, the result checked to strip back and add no finding. |
| `SpecQueryEngine` | Lexical/structural search over a document, matching with `SomTextPattern`. |
| `CodeSpecsExtractor` | The Phase-4 extract generator — one verbatim, cited extract per CodeSpecs area. |
| `SpecGenerationUnit` | One generation unit of a document's register, with its mapping per area and its standard emitters (`SpecGenerationUnits`). |
| `CodeSpecsGate` | The Phase-4 Stage-A gate — checks A1–A5, one `CodeSpecsGateReport`. |
| `CodeSpecsExtractSet` | A run's extracts read back and scoped by the gate record (`CodeSpecsGateRecord`). |
| `SomNode` / `SomScalar` / `SomList[T]` | The editing-facade base types the generated `tom_som_go_v0` structs embed. |

## Ecosystem

```text
  tom_specs_model ──▶ tom_specs_clitool ──tomspecs :som-generate──▶ tom_som_go_v0
   (the model)          (the generator)                     (typed facade)
                                                                  │ requires
                                                                  ▼
                                                      tom_som_go_runtime  ← this module
                                                                  │ validated against
                                                                  ▼
                                                         tom_som_conformance
                                                          (shared corpus)
```

## Further documentation

**TomSpecs subject matter** — the authorities this module implements:

| Document | Authority for |
| --- | --- |
| [index.md](../tom_specs_model/doc/index.md) | The catalogue of every TomSpecs subject-matter document, and the `§` citation convention. |
| [som_multiplatform_spec_model.md](../tom_specs_model/doc/som_multiplatform_spec_model.md) | What a SOM runtime must contain, the two access paths, the `*.tomspecs.md` and `*.tomspecs.yaml` formats, the validator, and the conformance corpus. |
| [som_toolchains.md](../tom_specs_model/doc/som_toolchains.md) | This language plane's build and verify toolchain, and the reference host. |
| [tom_specs_model_meta_schema.md](../tom_specs_model/doc/tom_specs_model_meta_schema.md) | The on-disk schema of `meta/spec_model.meta.json`, which `SpecModel` loads. |

**This module** — its own guides:

| Guide | Covers |
| --- | --- |
| [readme_howtointegrate.md](readme_howtointegrate.md) | Every dependency route and how to pin the version. |

**Siblings** — packages you will reach for next:

| Package | What it is |
| --- | --- |
| [tom_som_go_v0](../tom_som_go_v0) | The generated typed facade over this runtime — the normal path. |
| [tom_som_dart_runtime](../tom_som_dart_runtime) | The Dart reference this port transcribes. |
| [tom_som_conformance](../tom_som_conformance) | The shared corpus and the cross-language drivers that run every port against it. |

## Status

Version **1.32.0**, tracking the TomSpecs model version. Requires Go ≥ 1.21.
`testkit :test` runs its suites and the conformance runner against the shared
corpus; the counts are in its output, not here.
