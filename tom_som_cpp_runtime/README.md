# tom_som_cpp_runtime — generic C++ SOM runtime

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

Generic TomSpecs object-model runtime (C++). Paths, model, reflection, document,
validator, YAML/Markdown codecs, in idiomatic C++17 with RAII; zero external
dependencies (C++ standard library only).

## Where this fits

TomSpecs specifications are documents with a *typed shape*: a spec model
describes which sections exist, what each may contain and how it serializes. The
SOM makes that model usable from nine languages, and each language is a **pair**
— a hand-written runtime (this library) holding everything that is the same
everywhere, and a generated `tom_som_cpp_v0` facade holding the typed classes for
one model version. Without the split, every regeneration would rewrite the
document store, the codecs and the validator; with it, the generator emits only
what actually changes when the model changes.

This library is a faithful transcription of the **C** reference,
[`tom_som_c_runtime`](../tom_som_c_runtime), which itself ports the Dart
reference and the Python/Java/JavaScript/TypeScript/Go/Rust ports — it invents
nothing, and "faithful" is a measured claim rather than an intention: every port
is validated against the same goldens, byte for byte (`SOM §19`). Reach for it
directly when you drive the generic API by section path; otherwise link the typed
facade, which links this in.

## Overview

A SOM document is **sparse and path-keyed**: values live in three stores
(content, form fields, list sequences) under the globally-unique section-ID path
they belong to, and an absent key means "no value" rather than an empty one.
`SpecDocument` is that store. Everything else in the library is a layer over it —
the meta-model (`SpecModel`, `SpecReflection`) that makes generic navigation
possible without generated classes, the byte-stable YAML and Markdown codecs, the
editing and validation tiers, and the Phase-4 CodeSpecs extractor.

Where the C port shipped its own growable buffer / list / byte-sorted map, this
port uses `std::string`, `std::vector`, and `std::map<std::string, …>` (which
iterates in byte order for `std::string` keys, matching the C `SomMap`'s `strcmp`
ordering — the byte-stable codecs rely on it).

It holds **no document values of its own** and contains **no generated typed
classes** — those belong to the per-language `tom_som_<lang>_v0` projects.
`include/tom_som_cpp_runtime.hpp` is the umbrella header; the per-module headers
may also be included directly.

## Installation

C++ has no universal package registry, so the library is distributed as a
library + headers + pkg-config file, or as a source tarball:

```sh
make install PREFIX=/usr/local   # headers, static/shared libs, and the .pc file
make dist                        # build/tom_som_cpp_runtime-<version>.tar.gz
```

`make install` honours `DESTDIR` for staged / packaged installs and lays down the
versioned `.so` soname symlinks. The pkg-config `Version` tracks the TomSpecs
**model version**, and `tom_som_cpp_v0` pins the same one — upgrade both together
(`SOM §4.2`). See [readme_howtointegrate.md](readme_howtointegrate.md) for the
pkg-config / vendored-tarball / in-tree-monorepo routes and how to pin.

## Features

### Modules

| File | Responsibility |
| --- | --- |
| `spec_paths.cpp` | The section-path grammar (root / child / list-item segments). |
| `spec_model.cpp` | The meta-data loader — the exported class graph (`SpecModel`, `SpecRoot`, `SpecClass`, `SpecField`, …). |
| `spec_model_links.cpp` | The typed link readers (`tom_specs_model_rules.md` §9.7): `SpecSync` (`SpecListRelation`), `SpecSummaryOf`, `SpecDerivation`, `SpecInverseOf`, `SpecExtractsLinks`, `SpecSameAs`, read by `syncedWith()`, `summaryOf()`, `derivedFrom()`, `extractsLinks()`, `sameAs()` on a class or a field and by the form-field qualifiers `derivedFrom` / `inverseOf` / `summaryOf`; a string → string argument keeps the meta's order (`SpecStringPairs`). |
| `spec_place.cpp` | The place and filter grammar of the link vocabulary: `SpecPlace` and `SpecPlaceFilter` (`\|` alternatives) resolved under an anchor without reading a value (`SpecPlaceResolution`, `SpecPlaceError` with its `kSpecPlaceProblem*`), `specSameAsBindings`, `specSectionPositions`. |
| `spec_links_validator.cpp` | `validateLinks` — the link checks of one document: derived values against their sources, summaries against their detail lists, each end of a link against the other, ids named in a text against the link rows, `@SameAs` copies against their holders, pending changes read with every mark rejected; `SpecLinkValidator` collects beside each finding the fix the derive-fields step writes (`SpecLinkFix`, an `addRow`'s values and a derived list's tuple places in their write order). A lookup with `newest` reads the matching row whose `newest` value is the highest version (`specCompareVersions`, a tie to the later row), several matching rows then being no `derivedLookupMiss`, and its places are listed in `historyPlaces`. |
| `spec_document_set.cpp`, `spec_document_set_check.cpp` | The document set (`tom_specs_model_rules.md` §9.7): a project's documents read side by side, one per root (`SpecDocumentSet`, from documents, fragments or files; its anchor pairs `SpecSyncPair`); `syncReport` — the shared places of each pair compared element by element and value by value, the summaries and inverses across two documents checked, pending and unmarkable values listed (`SpecSyncReport`, `SpecSyncFinding`); `renameId` — an id renamed in every document at once. Refusals are exceptions (`SpecDocumentSetError`, `SpecDocumentSetLoadError`, `SpecRenameError`). |
| `spec_derive_fields.cpp` | `deriveFields` — the derived places of one document written in three steps from the link fixes `SpecLinkValidator` collects, in their write order: plain or as inline marks under review, in place or as a dry run (`deriveFieldsDryRun`); it ends with every list numbered positionally (a `@SameAs` copy's lists in their holder's order), the renames in `renamed`. |
| `spec_list_order.cpp` | Internal: the positional numbering of a document's lists that `deriveFields` and `backfill` end with (`src/spec_list_order_internal.hpp`). |
| `spec_backfill.cpp` | `backfill` — the accepted Phase 3 end state carried into the Blueprint as plain values, with a revision entry, every list numbered positionally; what it leaves is listed with the reason (`SpecBackfillError` for a set holding marks or without a Blueprint). |
| `spec_prefill.cpp` | `prefill` — a Phase 3 document started from the Blueprint: the pairs that hold nothing yet filled once, then derived (`SpecPrefillError`). |
| `spec_reflection.cpp` | Value-free enumeration + path resolution (`SpecReflection`, `SpecResolution`, node-kind constants). |
| `spec_document.cpp` | A sparse in-memory document — values keyed by section path; the heading change ids of a release (`changes` / `setChanges` / `changesPaths`, SOM §11.2) and the embedded members (`embedded` / `setEmbedded` / `embeddedEntry`, `embeddedBinding()`; SOM §11.3 rule 7) among its stores. |
| `spec_document_assembly.cpp` | Assembling one document from fragments written in parallel (`SpecDocument::assemble`, `assembleSpecDocuments`) — a refusing merge of the plain-data stores: any place two fragments both write is a `SpecAssemblyOverlap`, and an assembly with an overlap yields no document. |
| `spec_typed_values.cpp` | Parse/format at the store boundary — the one place the text form of an `int` / `double` / `num` / `bool` / enum-name is decided; a value holding inline marks reads as its old value (`somTypedReading`). |
| `spec_editor.cpp` | The generic meta-model-driven modification API (`SpecEditor`) — typed edits over any path, without a generated facade; an embedded member is written through `setEmbeddedValue` (checked against its schema, `setSchemas`), and with a `SpecChangeWriter` (`setChanges`) every value, list item, move (`moveListItem`) and cleared section is written through the release write path. |
| `spec_validator.cpp` | Validates a document's values against the model; a typed value or reference holding inline marks is read as its old value (SOM §11.9.3), a `countOf` target as a `SpecPlaceFilter`. `specDerivedNumbers` gives the value every `countOf`, `productOf` and `rankOf` field calls for. `validateDocument(model, doc, schemas)` runs the ten phases of SOM §9, the link checks of `validateLinks` as phases 9 and 10, the embedded members as phase 11 (against the bundled schema copies, or the resolver given; `SpecValidationError::line`, the warning `embeddedComments`), the review annotations with the change-item tokens (`changeTokenWithoutMark`, `changeTokenMalformed`, `changeItemInvalid`), then the heading change ids (`changesMalformed`); a document holding release change marks is checked as the release has it so far. |
| `spec_text_pattern.cpp` | The portable pattern subset (`SomTextPattern`) — a hand-written leftmost-first backtracker over UTF-16 code units, so match spans agree with every other runtime (`std::regex` is a different grammar with locale-sensitive folding). |
| `spec_query.cpp` | The lexical/structural query surface (`SpecQueryEngine`, `SpecQuery`, `SpecQueryCursor`) plus the flat tier-1 node projection (`SpecNodeProjection`). |
| `spec_node_creation.cpp` | The constrained node-creation gate (`checkAddNode`, `SpecNodeCreator::add`) — a document may only grow in ways the model permits. |
| `spec_codespecs_extract.cpp` | The Phase-4 CodeSpecs specification extract generator (`CodeSpecsExtractor`, `CodeSpecsAreaCatalog`, `CodeSpecsExtract`) — routes annotated nodes to areas and emits the byte-stable per-area YAML/Markdown extracts. Walks one `@Document` root, resolved at construction from an optional root-type argument (`codespecs_prompt.md` §5). |
| `spec_generation_units.cpp` | The generation-unit register of a document (SOM §11.2): `specGenerationUnits` reads each unit (`SpecGenerationUnit`: id, kind, mappings per area, standard emitters — `kSpecStandardEmitters`), recognised by `@NoArtifact(generation)` as validation phase 8 recognises it; `specDefaultUnits` is the default destination of an area — the extract fills an entry's `units` from it when no section stores units. |
| `spec_impact_walk.cpp` | The impact walk of the `tom_specs` change mode: `specImpactWalk` lists every section of every document root of the model for a specification (a root without a document over an empty one) — section-id chain, class, fill state, value count, CodeSpecs routing (`codeSpecsClassRouting` / `codeSpecsFieldRouting`, shared with the extractor) — and an empty list of sections as a template `<list>/*`; `specImpactLevel` records how far the project has come from a listing of its spec root; `specImpactDocumentFiles` finds the current documents in that listing; `specImpactWalkMarkdown` writes the table. Pure (no IO). |
| `spec_markdown_table.cpp` | `specMarkdownTableRow` — the table row every Markdown writer of the runtime emits (SOM §11.4), in the compact style markdownlint asks for: one space either side of a cell, `\| \|` for an empty one. |
| `spec_value_markdown.cpp` | The canonical form of Markdown inside a value (SOM §11.3, *Markdown inside a value*): `specNormalizeValueMarkdown` (compact tables, `*` emphasis, `[ID]` references, lead-ins, `{name}` placeholders, autolinks, blank lines, list nesting; code, quotes, review marks and the codec's divs as written; the Dart regular expressions as UTF-8 scanners), `specValueIsMarkdown` (where it applies) and `specLinkValueReferences` (a rendition's `[ID]` as links). The codec stages, the editor stores and the review tools with a model mark Markdown values in this form. |
| `spec_codespecs_records.cpp` | Reads Phase-4 output back: `CodeSpecsExtract::fromYaml` (the inverse of `toYaml`), the Stage-B gate record `gate.verdicts.yaml` (`CodeSpecsGateRecord` — read, checked, written byte-stable), and `CodeSpecsExtractSet`, a set of extract files scoped by its gate record. Failures throw `CodeSpecsRecordError`. |
| `spec_codespecs_gate.cpp` | The Stage-A gate (`CodeSpecsGate`, `codespecs_prompt.md` §4): runs A1 (DocSpecs completeness of the rendered Markdown), A2 (`validateDocument`), A3 (every section routed, then the extraction), A4 (required marker arguments populated, from the catalogue's `gate` tables) and A5 (carriers still in the model) as one, reporting a not-run check as not run. |
| `spec_document_yaml.cpp` | Byte-stable `*.tomspecs.yaml` codec (`SOM §12`): an embedded member written as the YAML list or mapping itself, canonically (SOM §12.3 rule 8; `encodeYaml` / `decodeYaml` take a `SpecSchemaResolver`), the heading change ids as the list `changes:` after `units`. |
| `spec_document_markdown.cpp` | Meta-data-driven Markdown import/export codec (`SOM §11`): the emitter writes the reading view's form, record and section tables, reference lines and heading anchors (SOM §11.4, §11.5), a value no cell holds as a `Field:` paragraph, and with `markdownExportRootWithOptions` styled-div headings below level six and a readable header (SOM §11.1, §11.2), the file stem and document files of links to another document root, and the navigation and generated parts on or off; the parser reads that layout (a form or section table's field column headed `TomSpecField`, which the emitter writes, or `DocSpecsField`, any case), styled-div headings and the older `Field:` lines, removes the `linked` marker and the generated blocks, skips a readable header and stops at the appendix marker; an import accepting rejections keeps each rejected block as a `rejected` div for review (SOM §11.7). |
| `spec_document_markdown_linked.cpp` | The rendition's navigation, internal to the codec (`src/spec_document_markdown_internal.hpp`): qualified anchors from one anchor walk, the `linked` marker's entries `Also in`, `Summary of`, `Summarised in`, `Derived from`, `Extracted from`, `Copy of`, `Copied to` (SOM §11.11), the summary rows' `Id` links. |
| `spec_document_markdown_generated.cpp` | The rendition's generated parts, internal to the codec: the requirement views' tables in `derived` blocks (SOM §11.12), and the headings they force out. |
| `som_facade.cpp` | Editing-facade base types (`SomNode`, `SomList`, `joinPath`, `checkSomModelVersion`) for the generated `tom_som_cpp_v0`. |
| `yaml.cpp` | Hand-rolled, dependency-free reader for the constrained docspecs YAML subset. |
| `som_json.cpp` | Hand-rolled, dependency-free JSON reader/encoder. |
| `som_util.cpp` | Small numeric/string helpers. |
| `spec_review_annotations.cpp` | Review annotations (SOM §11.9): comments, questions and their answers (team and individual), inline marks, conflict blocks, change times and attribution (`SpecReviewAnnotations`). Release change marks (a mark followed by its change-item token `{#CHI-ITEM-3}`, SOM §11.9.3) are read and listed (`releaseChange`, `changeItems`), never decided in a review (reported as skipped, `SpecMarkSkip`), and written by `changeMarkText` (`SpecChangeMarkedText`); `acceptReleaseChangesText`, `rejectReleaseChangesText`, `releaseCleanText`, `releaseChangeMarksOf`, `removeAnnotationBlocksText`. With a `changeWriter`, `setMarked` / `markAgainst` write release change marks and `decideMarks`, `acceptAllMarks` and `removeAllAnnotations` write an accepted proposal as one. A value a bound document refuses is reported (`SpecMarkRefusal`). |
| `spec_review_merge.cpp` | Team review (SOM §11.9.8): `mergeReviews` merges the returned copies of a round into one document (or Markdown file) with votes, individual answers and conflict blocks. |
| `spec_answers.cpp` | A review round's answers (SOM §11.9.7): `extractAnswers` and `renderAnswers` (`answers.md`). |
| `spec_meta.cpp` | The metadata tree types (`SomMetaTree`, `SomMetaNode`, …) the YAML codec and the facade navigate by. |
| `spec_meta_bridge.cpp` | `somBuildMetaTree` — the metadata tree of a model, for one root or all. |
| `spec_meta_diff.cpp` | `somMetaNodeDiff` — the first difference between two metadata trees, or `""`. |
| `spec_section_id.cpp` | List-item section ids: `specGenerateListItemSectionId`, `specEncodeTwoLetterDate`, `specSectionIdPatternPrefix`. |
| `spec_serialization_order.cpp` | `SpecSerializationOrder` — the model's member order (`orderKey`, `orderPaths`), which every codec writes in. |
| `docspecs_validator.cpp` | DocSpecs Markdown documents: the schema-free parse (`DocSpecsDocument`) and the schema check (`DocSpecsValidator`; its `tomSpecs` flag for a TomSpecs rendition), the reading notation's nine rules included; it reads the reading view's form tables (the field column headed `TomSpecField` or `DocSpecsField`, any case), list bodies (`refs`, `records`), section tables and styled-div headings, and the rendition's `linked` marker and generated blocks as no text. A section type with `format: yaml` and a `content:` block is an embedded YAML section, checked by `spec_embedded` under the seven `embedded…` rules (`embeddedComments` a warning, `DocSpecsViolation::isWarning`); the validator takes a `SpecSchemaResolver` for its JSON Schemas. |
| `spec_embedded.cpp`, `spec_embedded_api.cpp` | Embedded YAML sections (SOM §11.3 rule 7, SOM §12.3 rule 8; DocSpecs specification, *Embedded YAML*): the `content:` block (`SpecEmbeddedContent::fromDocSpecs`) or a member annotated `@ContentType('Embedded', …)` (`SpecEmbeddedContent::ofField` / `ofMeta`), the one fenced `yaml` block (`findEmbeddedYamlBlock`), a YAML 1.2 core-schema reader into the JSON data model with each node's line by JSON Pointer and the first comment line (`parseEmbeddedYaml`), and the checks (`checkEmbeddedYaml`, `checkEmbeddedValue`, `checkEmbeddedStored`). The SOM side: `specEmbedded` / `specSetEmbedded` / `specEmbeddedEntry` read, write canonically (`writeEmbeddedYaml`: keys in the schema's order, `SpecSchemaView`) and address (`DEPCH#DEP-3`, `specEmbeddedSectionId`) an embedded member; `SpecEmbeddedBinding` makes every write of a bound document canonical or refused (`SpecEmbeddedException`). |
| `spec_json_schema.cpp`, `spec_bundled_schemas.cpp` | The JSON Schemas of embedded sections: `SpecSchemaResolver` (override folders by `<id>/<version>/<id>.schema.json`, then the bundled copies; paths relative to `baseDir`, `file:` URIs; never the network), `SpecJsonSchemaChecker` (the keywords the bundled schemas use; others reported as unsupported; `missingReference`), `SpecSchemaView` (the property order and the schema of a key or list item the canonical writing reads), `specJsonPath`. `spec_bundled_schemas.cpp` is generated, not edited: `specBundledJsonSchemas()`, the published `change-report`, `dependency-change` and `todo` schemas byte for byte, written by `tom_som_conformance/tool/bundle_embedded_schemas.dart` from `tom_binaries/schemas/`. |
| `spec_document_strip.cpp` | Stripped renditions (SOM §11.10): `stripNotationText` drops, unmarks or moves to an appendix the secondary prose of named kinds of one value (`SpecStripOptions::fromNames`), reporting the removed pieces with their offsets (`SpecStripTextResult`, `SpecStripPiece`, `SpecAppendixEntry`); `SpecDocumentStrip::strip` strips a whole document with the emptying rule and writes its readable rendition, the readable header (`SpecReadableHeader`) and the appendix *Notes* included (`SpecStripResult`). |
| `spec_document_merge.cpp` | The merge back of an edited stripped rendition (SOM §11.10): `mergeStrippedValue` puts one value's removed pieces back into its edited text (placed pieces, conflicts); `SpecStripMerge::merge` merges an edited readable rendition onto its document — the switches from the readable header, a stale original merged three ways from a base (`SpecStripMerge::gitShowFile`), structural edits refused, the result checked (`SpecStripMergeResult`, `exitCode()`). |
| `spec_notation.cpp` | The reading notation's scanner (DocSpecs Reading Notation RN-1 to RN-13): `scanNotation` returns a value's fenced divs, bracketed spans and citation shapes, nested, with UTF-16 offsets, and its findings (`NotationScan`, `NotationElement`, `NotationFinding`). |
| `spec_schema_validation.cpp` | `validateSpecDocument` — the DocSpecs schema tier over a document's Markdown rendition. |
| `spec_change_items.cpp` | The change items of a release as the documents name them (SOM §11.2 `changes`): `CHI-ITEM-<n>` or `<version>:CHI-ITEM-<n>` (`isChangeItem`, `parseChangeItem`), the release version pattern (`isReleaseVersion`), and `changesProblem` — why a heading's change ids are no list of distinct change items (`changesMalformed`). |
| `spec_release.cpp`, `spec_release_checks.cpp` | The release document `PRM` read with its Solution Blueprint (`tom_specs_model_rules.md` §2.7): `SpecRelease::read(set)` answers typed views of the release (its taken-in releases, replays and owed replays), its change set (`SpecChangeItem`, `SpecDefectDetail`), providers, dependency changes (the embedded list `DEPCH`, `SpecDependencyChange`), synchronization points, impact set and delivery record. `releaseChecks(set, atGate)`: references resolve, categories fit the kind (`kReleaseCategoryTable`, `releaseCategoryCondition`), a category C feature is not blocked, every heading change id names an item of the change set or a qualified taken-in item, a category F item at a gate is complete, delivered only when the delivery record's conditions hold; `releaseLineFindings` checks versions, bases and the releases in work per line (`SpecReleaseFinding`, `SpecReleaseFindingCode`). |
| `spec_change_marks.cpp` | The write path of a release in work (SOM §11.9.3 *Release change marks*, SOM §11.2 `changes`): `SpecChangeContext` (the change items, author and time a write is attributed to), `SpecChangeWriter` (values marked against their round original, structure recorded in the heading change ids, embedded prose marked inside its strings, `adopt` of a whole operation's result), `specChangeMode` and `specReleaseOfPrm` (whether a release marks its writes), `specReleaseView`, `SpecChangeRefusal` (`releasedFolder`, `noActiveChangeItems`, `changeItemInvalid`, `reviewMarkInTheWay`), and `renameId` with a context. |
| `spec_version_compare.cpp` | Two versions of one document compared value by value (`compareSpecVersions`, `SpecVersionComparison`, `SpecVersionChange`, `SpecVersionChangeKind`, `SpecVersionValueKind`, `SpecCompareView`): content values, form fields, headlines, `codeSpec`, `units`, list items matched by section id, embedded values by entry (`diffEmbeddedValues`, `SpecEmbeddedChange`, `embeddedValuesEqual`); `specCompareViewText`, `specRoundOriginalText`, `specListItemSectionId`, `specListOfItem`. |
| `spec_diff.cpp` | The semantic diff of two document sets (`specDiff`, `SpecDiff`, `SpecDiffDocument`, `SpecDiffChange`, `SpecDiffChangeKind`, `SpecDiffMarks`, `SpecDiffRefusal`): added, removed, moved, changed by document path, the word diff of a changed text, embedded values by key, the heading change ids beside each change, fragments assembled first; `specDiffMarkdown` writes the report. |
| `spec_release_folder.cpp` | A new release folder (`createReleaseFolder`, `SpecReleaseFolder`, `SpecReleaseFolderRefusal`, `SpecReleaseFolderRefusalCode`): the base's documents with their heading change ids stripped and a new `PRM` carrying the base's open state; `compareReleaseVersions`, `releaseVersionBump`. |
| `spec_change_set.cpp` | A release's change set written all or nothing (`applyChangeSetOps`: `add`, `take`, `remove`, `drop`, `move`; `SpecChangeSetRefusalCode`, `SpecChangeSetError`). |
| `spec_consolidate.cpp` | The consolidation of a major (`consolidate`, `SpecConsolidation`, `SpecConsolidationFindingCode`, `releaseMinorLine`, `releaseRegistryIds`). |
| `spec_three_way_merge.cpp` | The three-way merge of two versions of a document against their common base (`tom_specs_release_cycles.md` §RCY-PAR-TAK): `mergeThreeWay` (items added, removed and moved by section id, values per paragraph, form field, typed value and headline, embedded YAML by key, heading change ids as sets, conflicts as `X-<n>` blocks) and `splitIntoFragments`. |
| `spec_take_in.cpp` | A take-in (§RCY-PAR-TAK): `takeIn` merges another line's released release into a release in work as release change marks naming qualified items (`1.0.2:CHI-ITEM-1`), records it in the `PRM`'s `takenIn`, runs the set checks and the overlap with the impact set; `takeInFlowsForward`, `SpecTakeInRefusalCode`. |
| `spec_replay.cpp` | A replay (§RCY-PAR-REP): `replay` sets up a patch release replaying a released release's change items; `oweReplay` records the debt in a release in work, `owedReplayStates` says which are settled; `SpecReplayRefusalCode`. |
| `spec_round_end.cpp` | The end of a review round of a release (§RCY-MRK-RND, the change report format): `roundEnd` — the round's changes (`compareSpecVersions`) with their change items and attribution (`SpecRoundChange`, `unattributed`), the changed sections as they stood and stand (`SpecRoundSection`), the `change-report/1.0` DocSpecs Markdown with its embedded YAML section (`change-report/1.2` with the dependency update's planning writes, `SpecPlanningWrite`, from `specPlanningWrites` of `spec_dep_update`), and the documents with every release change mark accepted while reviewers' proposals stay (`cleaned`, `removed`); `baseToReleaseReport` (a release against its base, attributed by heading change ids); `specSectionChain`; refusals `SpecRoundEndRefusal` (`prmInvalid`, `notInWork`, `fromDocuments`, `toDocuments`). |
| `spec_section_history.cpp` | One section's history through a release: `SpecChangeReport::read` (a round report's embedded section checked against `change-report/1.1`, its changed sections), `sectionHistory` — the section followed by path and section-id chain through the round reports, the history document with every change of the release marked (each mark naming the change items of the round marks it overlaps) and the rounds one by one; `SpecSectionHistoryRefusal` (`reportInvalid`, `notRound`, `mixedReleases`). |
| `spec_release_report.cpp` | A release's change report (BP-9, §RCY-MRK-REP): `releaseReport` — the round reports in order (`rounds/<nn>_<round>.change-report.md`), the base-to-release report, the semantic diff's counts, the completeness check (`SpecEscapedChange`, `escapedChange`; not in an initial development), part two's coverage (`SpecReleaseArtefactPart`) and the index (`change-report/1.1`, `Kind: release`). |
| `spec_impact_set.cpp` | The impact set of a release's change set (RC-T4): `SpecImpactVerdicts::read` (`impact/verdicts.yaml`, per subtree), `readImpactTestsMap`, `impactSet` — the sections written and relied on, the CodeSpecs areas and IR documents (`codeSpecsIrDocument`), the tests and the code per change item and in total, the size measure (`measure`: subtrees, sections, documents, new documents); the findings `missingVerdict`, `unknownPath`, `invalidVerdict`, `unknownChangeItem`, `duplicateVerdict`, `noChangeItems` (`SpecImpactFinding`) and the refusals `verdictsInvalid`, `testsMapInvalid` (`SpecImpactSetRefusal`); `impactEvaluationMarkdown` writes `impact/evaluation.md`. Pure (no IO). |
| `spec_major_baseline.cpp` | The history reset at a major (§RCY-MAJ): `majorBaseline` writes the baseline entry `RVENT-REVS-BASELINE-<major>` (`baselineEntryId`) into each document's revision list (`revisionListPath`) and drops the previous major's entries once `reachable` confirms each revision at the tag (`SpecMajorBaseline`, `SpecBaselineDocument`, `SpecBaselineStatus`, `SpecDroppedRevision`; refusals `SpecMajorBaselineRefusalCode`); `releaseMajorOf`, `specItemIdOf`. The clarification merge (§RCY-DEF-MRG): `clarificationWorklist` (`SpecClarificationWorklist`), `testMappingsOfBacklinks`, `checkClarifications` (`SpecClarificationOutcome`, `SpecClarificationFindingCode`). |
| `spec_defect_tools.cpp` | The document side of the defect tools: `specCriteria` lists every criterion and example of a document set (`specCriterionLists`: `FACRIT`, `FAEXM`, `ACE`, `RQTSC`, `RULEXM`, `INTESC`) with its kind, the item it belongs to and its origin (`SpecCriterion`, `isClarification`). |
| `spec_sync_check.cpp` | The cross-product check over shared sections (`tom_specs_model_rules.md` §9.7.1, `tom_specs_release_cycles.md` §RCY-SYN-CHK): `sharedSectionsOf` (the `SHSEC` register, `SpecSharedSection`), `syncCheck` (each of our entries paired with the partner's — paths crossed, one provider and one consumer — the two copies compared value by value, list items by stored section id, derived places left out, texts as the release has them, with the agreed version: `SpecSyncVerdict` `equal`, `changedHere`, `changedThere`, `conflict`, `oneSided`, `notComparable`, `partnerUnavailable`; `SpecSyncSide`, `SpecSyncAgreed`, `SpecSyncResult`), `resolveSharedSection` (a section named by position or section id), `sharedSectionValues`, `sectionExtract` (a section with the entries its reference fields name, `SpecSectionExtract`) and `alignExtract`. |
| `spec_release_views.cpp` | Release views and traces: `releaseViewFeatures` (the features a release delivers), `releaseView` (the documents filtered by feature membership — `SpecReleaseViewState` `release` / `later` / `deferred`, later items marked in their headline or omitted, `SpecReleaseViewLater` — optionally restricted to a path), `releaseNotes` (the change set, what the delivery record says was delivered, the base-to-release `SpecDiff` summarised per document) and `specTrace` (from a change item, own or qualified, or a section to its sections, the routed areas and IR documents, the extract entries, the back-link declarations and the mapped tests, with the trace strip `specified` / `codeSpecs` / `test` / `implemented` / `verified`, `SpecTraceState`; inputs in `SpecTraceInputs`). |
| `spec_dep_check.cpp` | The dependency double check (`tomspecs :spec-dep-check`): `checkDependencies(release, todos, options)` compares every dependency change and change item of the `PRM` with a todo snapshot (`SpecDepTodo`, `SpecDepTodoProcess`) — entries not filed, orphan todos, status and flow mismatches, body drift against the integration specification with its side (`ours`, `theirs`, `both`, `unknown`), added group members, availability by the gate (`phaseAfterGate`) or the planned release, unneeded and missing entries, deleted records, change items without a todo, outside the set, in the wrong state or named twice, unreadable todo files (`SpecDepCheckCode`, `SpecDepCheckFinding`, `SpecDepCheckResult`); `SpecDepCheckOptions` carries `otherReleases`, `excusedEntries`, `gate`, `prmFile` and `integrationAt`. |
| `spec_dep_update.cpp` | The dependency update (`tomspecs :spec-dep-update`): `planDependencyUpdate(release, options)` back-syncs every dependency change's filed todos into its planning state (`spec.generated`, `spec.state`, `spec.plannedAvailability`, `spec.providerRelease`, `spec.providerReleaseStatus`), plans the todos to file for the entries with none by the provider's form (candidate, change group, fork, negotiation, product), runs `checkDependencies` on the result and answers the proposals (`SpecDepProposalKind`) and the derived readiness of features and stages: `SpecDepUpdatePlan` (`dependency-update-plan/1.0`) and `SpecDepUpdateResult` (`writeTo`, `setEmbedded` without change marks); `applyDependencyUpdate` takes the extension's applied record first; `SpecDepUpdateOptions` (`ownerQuest`, `prmSource`, `interfaceBodies`, `providerReleases`, `phaseDates`); refusals `SpecDepUpdateRefusal` (`embeddedParse`, `embeddedSchema`, `appliedInvalid`); `depUpdateIdStem`, the plan and applied formats, the tracking flow, the `on_event` list, the entry states; `specPlanningWrites` (`kDepChangesMediaType`, `depPlanningPlaces`), which the round end uses. |
| `spec_candidates_sync.cpp` | The candidates sync (`tomspecs :spec-candidates-sync`): `planCandidatesSync(blueprint, model, options)` plans what keeps a product's candidates group level with the Solution Blueprint's deferred features and the stage plan's features no released `PRM` delivered and no release in work has in its scope — `SpecCandidatesSyncPlan` (`candidates-sync-plan/1.0`: `ensureGroups`, `create`, `update`, `move`, `cancel`, `findings`, `releases`, `candidatesGroup`, `idStem`; `isEmpty`); `SpecCandidatesSyncOptions` (`quest`, `product`, `blueprintSource`, `releases`, `todos`); `candidatesSyncIdStem`, `candidatesFileOf`, the plan format, the candidate flow and its `accepted` status, category C and the closed statuses. |

## Quick start

```cpp
#include "tom_som_cpp_runtime.hpp"

SpecDocument doc;
doc.setContent("SBP/content", "A unifying order platform.");
std::cout << doc.content("SBP/content") << '\n';
// A unifying order platform.
```

## Usage

### The generic path

Load the exported class graph, then resolve paths against it — no generated
classes involved:

```cpp
std::string err;
auto model = SpecModel::fromJsonStr(metaJson, err);
SpecReflection reflection(*model);

std::cout << reflection.resolve("SBP/content").has_value() << '\n';
// 1
std::cout << validateDocument(*model, doc).empty() << '\n';
// 1
```

### Zero external dependencies

The library depends only on the C++ standard library. JSON parsing uses the
hand-rolled `som_json` module; YAML uses the hand-rolled `yaml` module (the
constrained docspecs subset), and an embedded section's YAML the reader in
`spec_embedded` (YAML 1.2 core schema). Byte-stable `*.tomspecs.yaml` output requires a
quoting helper that matches JavaScript's `JSON.stringify` exactly — it delegates
to `jsonEncodeStr`.

### Idiomatic-C++ surface

The C port was an accessor-function API over plain structs with manual
ownership; this port is RAII classes and value semantics:

- **`SpecDocument`** owns its three sparse byte-sorted stores; accessors return
  `std::string` / `const std::string*` (the latter distinguishes unset from
  empty, replacing the C `NULL`-returning accessors).
- **`SpecResolution`** is a value struct holding borrowed `const` pointers into
  the model (`root` / `field` / `targetClass`); `resolve()` returns
  `std::optional<SpecResolution>`.
- **`SomNode`** holds a borrowed `SpecDocument&` plus an owned path; the document
  must outlive every facade bound to it. **`SomList`** is a path-based view over
  a list field. **`checkSomModelVersion`** throws `SomVersionError` on rejection.
- **`validateDocument`** returns `std::vector<SpecValidationError>`;
  **`markdownParse`** returns a `SpecMarkdownResult` value.
- **The YAML codec carries the `review:` pass** — decode returns it (plain
  scalars typed the way the Dart reference's YAML reader types them), encode
  writes it back with the canonical writer, and a stale-paths function reports
  review entries whose path no longer resolves (`SOM §12.1`). The runtime does
  not interpret the entries.

### Building and running the tests

Correctness is defined by the shared, language-agnostic conformance corpus in
[`tom_som_conformance/corpus`](../tom_som_conformance), generated from the Dart
reference. This port is validated against the exact same goldens every other port
uses (`SOM §19`):

```sh
make                 # builds the static + shared library + pkg-config file
make test            # builds + runs the conformance harness → "OK: N checks passed"
make unittest        # builds + runs the standalone unit tests
testkit :test        # conformance + the per-module suites
```

`make` produces `build/libtom_som_cpp_runtime.a` (static),
`build/libtom_som_cpp_runtime.so` (shared), and `build/tom_som_cpp_runtime.pc`
(pkg-config metadata whose `Version` tracks the TomSpecs model version).

The conformance harness (`tests/conformance.cpp`) reproduces the same checks as
every other port — model meta, `state.json` round-trip, YAML encode/decode,
Markdown export/parse/landing, reflection, validation, the imperative operations
script, and the Phase-4 CodeSpecs extract tier (routing verdicts, the per-area
extracts and their YAML/Markdown goldens, `ROUTE-TOTAL` refusals). Exit 0 == all
green.

The section-automation tables of this port run in
`tests/conformance_links.hpp` (included by the harness): the link readers and
the place / filter grammar (`link_reader_cases.json`), `validateLinks`
(`link_validation_cases.json`) and the typed inline marks (the `typedCases` of
`inline_mark_cases.json` / `change_mark_cases.json`); and in
`tests/conformance_document_set.hpp`: the document set, its report and the
global rename (`document_set_cases.json`), `deriveFields` (`derive_cases.json`),
`prefill` and `backfill` (`prefill_cases.json`, `backfill_cases.json`); and in
`tests/conformance_rendition.hpp`: the rendition's navigation and generated
parts (`link_rendition_cases.json`, and the schema tier over the real model's
renditions with and without them, `uam_requirements_cut.json`) — over
the fixture model `corpus/links.meta.json` and, for the cases naming it, the real model of
`tom_som_dart_v0/meta/`. `tests/spec_document_markdown_linked_test.cpp` and
`tests/spec_document_markdown_generated_test.cpp` hold the C++ surface around
the rendition.

The harness also replays every case of `embedded_cases.json`
(`tests/conformance_embedded.hpp`), of `release_check_cases.json`
(`tests/conformance_release.hpp`) and of `release_mark_cases.json` and
`change_write_cases.json` (`tests/conformance_change_marks.hpp`), each writing
its outcome log and checking it byte for byte against
`tom_som_conformance/golden/<area>/cpp.log` (`embedded`, `release`,
`release_marks`, `change_write`; `UPDATE_EMBEDDED=1`, `UPDATE_RELEASE=1`,
`UPDATE_CHANGE_MARKS=1` rewrite them) and against `dart.log`.
`tests/spec_change_items_test.cpp` holds the C++ surface around them.

The release tools replay their tables the same way, each against
`golden/<area>/cpp.log` and `dart.log`: `diff_cases.json`
(`tests/conformance_diff.hpp`), `three_way_merge_cases.json`, `take_in_cases.json`,
`replay_cases.json`, `round_end_cases.json`, `section_history_cases.json`,
`release_report_cases.json`, `release_folder_cases.json`, `change_set_cases.json`,
`consolidate_cases.json`, `impact_set_cases.json`, `major_baseline_cases.json`,
`clarification_cases.json`, `defect_criteria_cases.json`, `sync_check_cases.json`,
`release_views_cases.json`, `dep_check_cases.json`, `dep_update_cases.json` and `candidates_sync_cases.json` (`tests/conformance_<area>.hpp`; `UPDATE_<AREA>=1`
rewrites a log, e.g. `UPDATE_THREE_WAY_MERGE=1`).

### Writing in a release

Once a release is in work, every change a writer makes to its documents is a
release change mark naming the change items it serves (SOM §11.9.3, *Release
change marks*), and the section the changed value belongs to — not its
parents — collects the items in its heading change ids (SOM §11.2
`changes`). `SpecChangeWriter` is the one write path:

```cpp
std::optional<som::SpecRelease> release = som::specReleaseOfPrm(model, prm);
som::SpecChangeContext context{{"CHI-ITEM-3"}, "agent_spec_author", std::nullopt};
std::optional<som::SpecChangeWriter> writer = som::SpecChangeWriter::forRelease(
    doc, release ? &*release : nullptr, context, false, &model);
if (writer) { // nullopt: the release writes plain
  writer->setContent("SBP/SCOPE", "Sessions expire after 15 minutes.");
  // Sessions expire after {~~ 30 ~> 15 ~~}{@agent_spec_author …}{#CHI-ITEM-3} minutes.
}
```

- **When it marks** (`specChangeMode`): a release `inWork`, its kind not
  `initial`, with a change set. The initial development, a planned release
  and one without a change set write plain (`forRelease` answers nullopt); a
  `released` or `withdrawn` one refuses every write (`releasedFolder`) unless
  `allowReleased`. A context without items is refused
  (`noActiveChangeItems`), an item of neither form too (`changeItemInvalid`).
- **A value** (`setValue`, `setContent`, `setFormField`, `setHeadline`) is
  marked against its round original with `changeMarkText`: a second edit of a
  passage updates its mark, never nests one; a mark overlapping an earlier
  item's names both; an unchanged mark keeps its tokens. A reviewer's
  proposal (a mark without a token) stays a mark of its own; a write that
  would change the passage it holds is refused (`reviewMarkInTheWay`).
- **Structure**: a new list item gets the items in its own heading's change
  ids and its values are written plain; a removed one puts them on its
  list's heading; a moved or renamed item keeps its ids and gets the items;
  `clearSection` marks every value deleted (all or nothing).
- **Embedded values** (`setEmbedded`): the prose fields of an entry — a
  string whose schema declares `contentMediaType: text/markdown` — are
  marked inside the string; every other changed key is recorded only through
  the heading change ids of the embedded section; a new entry is plain.
- **Whole operations** run plain on the release's view of a document
  (`specReleaseView`: its release change marks accepted) and hand the result
  to `adopt`, which writes it as release change marks (all or nothing).
  `deriveFields`, `backfill`, `prefill`, `SpecStripMerge::merge` (their
  options' `changes`) and `renameId` (a `SpecChangeContext`) do this;
  `SpecEditor` and `SpecReviewAnnotations` take the writer itself.

A release change mark is never decided in a review (accept all and reject all
report it as skipped, `changeMark`; an explicit decision is refused). With a
change writer, `decideMarks`, `acceptAllMarks` and `removeAllAnnotations`
write an accepted proposal as a release change mark; `removeAllAnnotations`
keeps the release change marks and refuses a conflict block.

### Comparing versions

`compareSpecVersions(from, to, &model)` compares two versions of one document
value by value — content values, form fields by name, headlines, `codeSpec`,
`units`, list items matched by their section id (stored, else positional),
embedded values as data by their entries' item key — and answers every change
`added`, `removed` or `changed` with its section (`SpecVersionComparison`:
`changes`, `renamed`). `SpecCompareView::Release` reads each text as the
release has it (release change marks accepted, review marks rejected,
annotation blocks removed); `Raw` as written.

`specDiff(model, from, to, "1.4.0", "1.5.0")` is the semantic diff of two
document sets (the files of one root are fragments, assembled first): per
document the changes by path — `added`, `removed`, `moved` (a list item at
another path, or in another list keeping its stored section id), `changed` —
with old and new value, the word diff of a changed text (`textDiff`), embedded
values by entry (`#DEP-2/status`) and the heading change ids of the section.
`SpecDiffMarks` reads the marks first (`Accept`, `Reject`, `Keep`); `path`
keeps a subtree; sides that do not form a set are refused (`SpecDiffRefusal`,
`fromDocuments` / `toDocuments`). `specDiffMarkdown` writes the report.

### Release folders, change sets and the consolidation of a major

- `createReleaseFolder(model, product, version, kind, line, base, releases, prmName, schemas, date, author)`
  (`spec_release_folder.hpp`) answers what a new release folder holds: the base's documents with their
  heading change ids stripped and a new `PRM` with its release part and the base's open state (providers,
  dependency changes not finished, synchronization points not reached). It throws
  `SpecReleaseFolderRefusal` (`SpecReleaseFolderRefusalCode`, `kindInvalid` … `baseDependencyChanges`).
  `compareReleaseVersions` orders semantic versions by precedence; `releaseVersionBump` names the part that rises.
- `applyChangeSetOps(model, prm, ops, blueprint)` (`spec_change_set.hpp`) writes a release's change set —
  `add`, `take`, `remove`, `drop`, `move` — all or nothing, each operation answered with its item, status,
  confirm flags (`fixSized`, `urgent`) or refusal (`SpecChangeSetRefusalCode`); `SpecChangeSetError`
  (`prmInvalid`) refuses a document without a release.
- `consolidate(releases)` (`spec_consolidate.hpp`) reads the released releases of a major: per feature,
  requirement and stage what delivered it, per change item the releases and lines it was delivered on, what
  was planned and not delivered, the open dependency changes and the findings
  (`SpecConsolidationFindingCode`). `releaseMinorLine` names a version's `<major>.<minor>` line; the
  registries are read with `releaseRegistryIds`.

The conformance harness replays `release_folder_cases.json`, `change_set_cases.json` and
`consolidate_cases.json`; `UPDATE_RELEASE_FOLDER=1`, `UPDATE_CHANGE_SET=1` and `UPDATE_CONSOLIDATE=1`
rewrite their `cpp.log`.

The corpus directory can be overridden:

```sh
make test CORPUS=/path/to/corpus
```

## Architecture

```text
        typed path                          generic path
    tom_som_cpp_v0        ─────▶   SomNode / SomScalar / SomList
            │                                   │
            └───────────────┬───────────────────┘
                            ▼
                      SpecDocument         sparse, path-keyed value stores
                            │
        ┌───────────────────┼────────────────────┐
        ▼                   ▼                    ▼
  SpecReflection       SpecEditor          spec_document_yaml.cpp
  SpecQueryEngine      validateDocument    spec_document_markdown.cpp
        │
        ▼
     SpecModel  ◀── meta/spec_model.meta.json
```

| Type | Responsibility |
| --- | --- |
| `SpecDocument` | The sparse, path-keyed store of a document's content, form and list values. |
| `SpecDocument::assemble` | One document from ordered name/document fragments; `SpecDocumentAssembly` carries the document or every overlap. |
| `SpecDocument::moveListItem` | Moves a list item within its list or to another list of its element class, renumbering the affected lists and carrying every value under each item; `SpecListItemMove` names the renames and pinned ids, and `specYamlRekeyReview` re-keys a `review:` pass by them. |
| `SpecModel` | The exported class graph — roots, classes, fields, annotations. |
| `SpecReflection` | Resolves and enumerates paths against the model without reading values. |
| `SpecEditor` | Typed edits over any path, driven by the meta-model rather than by generated classes. |
| `SpecNodeCreator` | The creation gate — a document may only grow in ways the model permits. |
| `validateDocument` | The instance tier: a filled document's values checked against the model. |
| `validateLinks` | The link checks of one document (`tom_specs_model_rules.md` §9.7), with the fixes the derive-fields step writes collected by `SpecLinkValidator`. |
| `SpecPlace` / `SpecPlaceFilter` | The place and filter grammar of the link annotations, resolved under an anchor without reading a value. |
| `SpecDocumentSet` / `syncReport` | The documents of a project read side by side and their agreement checked, pair by pair and across two documents; `renameId` renames an id everywhere at once. |
| `deriveFields` | Writes a document's derived places (link ends and rows, derived values, `@SameAs` copies, counts, products, ranks), plain or as marks. |
| `prefill` / `backfill` | A Phase 3 document started from the Blueprint; the accepted Phase 3 end state carried back into it. |
| `encodeYaml` / `decodeYaml` | Byte-stable `*.tomspecs.yaml` encode/decode (`specYamlWriteScalar`, `specYamlWriteHeader`, `specYamlKey` are the writer's pieces). |
| `markdownExportRoot` / `markdownParse` | DocSpecs-conform Markdown export, parse and round-trip (`documentToMarkdown`, `markdownCodeSpecOf`, `markdownUnitsOf`); the rendition's navigation (`linked` marker, qualified anchors) and generated parts (SOM §11.11, §11.12). |
| `SpecQueryEngine` | Lexical/structural search over a document, matching with `SomTextPattern`. |
| `CodeSpecsExtractor` | The Phase-4 extract generator — one verbatim, cited extract per CodeSpecs area. |
| `SpecGenerationUnit` | One generation unit of a document's register, with its mapping per area and the standard emitters it ships (`specGenerationUnits`). |
| `CodeSpecsGateRecord` / `CodeSpecsExtractSet` | The Stage-B gate record, and the extract files of one run read back and scoped by it. |
| `CodeSpecsGate` | The Stage-A gate — A1–A5 over model, document, catalogue and schema, one report. |
| `SomNode` / `SomList` | The editing-facade base types the generated `tom_som_cpp_v0` classes extend. |

## Ecosystem

```text
  tom_specs_model ──▶ tom_specs_clitool ──tomspecs :som-generate──▶ tom_som_cpp_v0
   (the model)          (the generator)                     (typed facade)
                                                                  │ links
                                                                  ▼
                                                      tom_som_cpp_runtime  ← this library
                                                                  │ validated against
                                                                  ▼
                                                         tom_som_conformance
                                                          (shared corpus)
```

## Further documentation

**TomSpecs subject matter** — the authorities this library implements:

| Document | Authority for |
| --- | --- |
| [index.md](../tom_specs_model/doc/index.md) | The catalogue of every TomSpecs subject-matter document, and the `§` citation convention. |
| [som_multiplatform_spec_model.md](../tom_specs_model/doc/som_multiplatform_spec_model.md) | What a SOM runtime must contain, the two access paths, the `*.tomspecs.md` and `*.tomspecs.yaml` formats, the validator, and the conformance corpus. |
| [som_toolchains.md](../tom_specs_model/doc/som_toolchains.md) | This language plane's build and verify toolchain, and the reference host. |
| [tom_specs_model_meta_schema.md](../tom_specs_model/doc/tom_specs_model_meta_schema.md) | The on-disk schema of `meta/spec_model.meta.json`, which `SpecModel` loads. |

**This library** — its own guides:

| Guide | Covers |
| --- | --- |
| [readme_howtointegrate.md](readme_howtointegrate.md) | Every dependency route and how to pin the version. |

**Siblings** — packages you will reach for next:

| Package | What it is |
| --- | --- |
| [tom_som_cpp_v0](../tom_som_cpp_v0) | The generated typed facade over this runtime — the normal path. |
| [tom_som_c_runtime](../tom_som_c_runtime) | The C reference this port transcribes. |
| [tom_som_dart_runtime](../tom_som_dart_runtime) | The Dart reference the whole plane transcribes. |
| [tom_som_conformance](../tom_som_conformance) | The shared corpus and the cross-language drivers that run every port against it. |

## Status

Version **1.32.0**, tracking the TomSpecs model version. Requires a C++17
compiler.
`testkit :test` runs its suites and the conformance runner against the shared
corpus; the counts are in its output, not here.
