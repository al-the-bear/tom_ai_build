# tom_som_typescript_runtime — generic TypeScript SOM runtime

> **Cross-references.**
> [`tom_specs_model/doc/som_multiplatform_spec_model.md`](../tom_specs_model/doc/som_multiplatform_spec_model.md)
> is the SOM authority: `SOM §9` decides what a runtime must contain, `SOM §6`
> decides the split between the generic and the typed access path, `SOM §11` and
> `SOM §12` decide the `*.tomspecs.md` and `*.tomspecs.yaml` formats, and `SOM §19`
> decides the conformance corpus this port is measured against.
> [`tom_specs_model/doc/som_toolchains.md`](../tom_specs_model/doc/som_toolchains.md)
> decides this language plane's build and verify toolchain, including the pinned
> project-local compiler. This README says how to **use this package's code**;
> those documents own the model, the formats and the rules, and nothing here
> restates them.

TypeScript port of the generic TomSpecs object-model runtime (paths, model,
reflection, document, validator, YAML/Markdown codecs). Zero external runtime
dependencies (Node built-ins only); typescript is a dev dependency.

## Where this fits

TomSpecs specifications are documents with a *typed shape*: a spec model
describes which sections exist, what each may contain and how it serializes. The
SOM makes that model usable from nine languages, and each language is a **pair**
— a hand-written runtime (this package) holding everything that is the same
everywhere, and a generated `tom_som_typescript_v0` facade holding the typed
classes for one model version. Without the split, every regeneration would
rewrite the document store, the codecs and the validator; with it, the generator
emits only what actually changes when the model changes.

This package is a faithful transcription of the Dart reference,
[`tom_som_dart_runtime`](../tom_som_dart_runtime), and of the Python, Java and
JavaScript ports — it invents nothing, and "faithful" is a measured claim rather
than an intention: every port is validated against the same goldens, byte for
byte (`SOM §19`). Reach for it directly when you drive the generic API by
section path; otherwise install the typed facade, which pulls this in.

## Overview

A SOM document is **sparse and path-keyed**: values live in three stores
(content, form fields, list sequences) under the globally-unique section-ID path
they belong to, and an absent key means "no value" rather than an empty one.
`SpecDocument` is that store. Everything else in the package is a layer over it
— the meta-model (`SpecModel`, `SpecReflection`) that makes generic navigation
possible without generated classes, the byte-stable YAML and Markdown codecs,
the editing and validation tiers, and the Phase-4 CodeSpecs extractor.

It holds **no document values of its own** and contains **no generated typed
classes** — those belong to the per-language `tom_som_<lang>_v0` packages. The
public API is re-exported from `src/index.ts` (compiled to `dist/src/index.js`
with declarations at `dist/src/index.d.ts`).

## Installation

```bash
npm install tom_som_typescript_runtime
```

Both this package and the facade ship compiled `dist/` (`*.js` + `*.d.ts`). The
version tracks the TomSpecs **model version**, and `tom_som_typescript_v0` pins
the same one — upgrade both together (`SOM §4.2`). See
[readme_howtointegrate.md](readme_howtointegrate.md) for the npm / git /
path-link routes, version pinning, and building from source.

## Features

### Modules

| Module | Responsibility |
| --- | --- |
| `spec_paths.ts` | The section-path grammar (root / child / list-item segments). |
| `spec_model.ts` | The meta-data loader — the exported class graph (`SpecModel`, `SpecRoot`, `SpecClass`, `SpecField`, …). |
| `spec_reflection.ts` | Value-free enumeration + path resolution (`SpecReflection`, `SpecResolution`, `SpecNodeKind`). |
| `spec_document.ts` | A sparse in-memory document — values keyed by section path. |
| `spec_typed_values.ts` | Parse/format at the store boundary — the one place the text form of an `int` / `double` / `num` / `bool` / enum-name is decided. |
| `spec_editor.ts` | The generic meta-model-driven modification API (`SpecEditor`) — typed edits over any path, without a generated facade; with `{ changes }` (a `SpecChangeWriter`) every value, list item, move and cleared section is written through the release write path. |
| `spec_validator.ts` | Validates a document's values against the model (`validateDocument`): the ten phases of SOM §9, the link checks of `validateLinks` as phases 9 and 10, then the review annotations (with the change-item token's findings `changeTokenWithoutMark`, `changeTokenMalformed`, `changeItemInvalid`, SOM §11.9.5). `deprecatedFieldFindings` lists the filled form fields the model declares deprecated, as warnings. |
| `spec_text_pattern.ts` | The portable pattern subset (`SomTextPattern`) — a hand-written leftmost-first backtracker over UTF-16 code units, so match spans agree with every other runtime (`RegExp` is the ECMAScript grammar, which accepts far more than the subset and would let a pattern that only works here into the corpus). |
| `spec_query.ts` | The lexical/structural query surface (`SpecQueryEngine`, `SpecQuery`, `SpecQueryCursor`) plus the flat tier-1 node projection (`SpecNodeProjection`). |
| `spec_node_creation.ts` | The constrained node-creation gate (`checkAddNode`, `SpecNodeCreator`) — a document may only grow in ways the model permits. |
| `spec_codespecs_extract.ts` | The Phase-4 CodeSpecs specification extract generator (`CodeSpecsExtractor`, `CodeSpecsAreaCatalog`) — per CodeSpecs area, every value `@CodeSpecKind` routes there, verbatim and with provenance. Walks one `@Document` root, resolved at construction from an optional root-type argument (`codespecs_prompt.md` §5). Also reads the artifacts back: `CodeSpecsExtract.fromYaml`, the gate record `CodeSpecsGateRecord` and the scoped `CodeSpecsExtractSet`. |
| `spec_impact_walk.ts` | The impact walk of the `tom_specs` change mode: `specImpactWalk` lists every section of every document root of the model for a specification (a root without a document over an empty one) — section-id chain, class, fill state, value count, CodeSpecs routing — and an empty list of sections as a template `<list>/*`; `specImpactLevel` records how far the project has come from a listing of its spec root; `specImpactDocumentFiles` finds the current documents in that listing (those directly in `documents/`, else the older layout's directly in a `phase*` folder); `specImpactWalkMarkdown` writes the table; `SpecImpactRow.fromJson` / `SpecImpactRootWalk.fromJson` read a walk back from its JSON. Pure (no IO); the extension's `tomAi_specImpactWalk` runs it in-process. |
| `spec_generation_units.ts` | The generation-unit register of a document (SOM §11.2): `specGenerationUnits` reads each unit (`SpecGenerationUnit`: id, kind, mappings per area, the standard emitters it ships — `K_SPEC_STANDARD_EMITTERS`), recognised by `@NoArtifact(generation)` as validation phase 8 recognises it; `specDefaultUnits` is the default destination of an area — the extract fills an entry's `units` from it when no section stores units. |
| `spec_codespecs_gate.ts` | The Phase-4 Stage-A gate (`CodeSpecsGate`) — checks A1–A5 of `codespecs_prompt.md` §4 run as one over model, document, catalogue and DocSpecs schema; a check that could not run is reported not run, never passed. |
| `spec_document_yaml.ts` | Byte-stable `*.tomspecs.yaml` codec (`SOM §12`). |
| `spec_document_markdown.ts` | Meta-data-driven Markdown import/export codec (`SOM §11`). |
| `som_facade.ts` | Editing-facade base types (`SomNode`, `SomScalar`, `SomList<T>`) for the generated `tom_som_typescript_v0`. |
| `spec_review_annotations.ts` | Review annotations (SOM §11.9): comments, questions and their answers (team and individual), inline marks (`SpecReviewAnnotations`: insert, answer, decide, comment on a change, assign comment ids, strip, validate), conflict blocks, change times and attribution; `formatCommentBlock` / `formatQuestionBlock` / `formatConflictBlock`. Release change marks (SOM §11.9.3 *Release change marks*: a mark followed by its change-item token `{#CHI-ITEM-3}`) are listed as the kind `change` with their `changeItems`, validated and never decided in a review (accept all / reject all report them as `skipped`, an explicit decision is refused); `changeMarkText` is the text level of the release write path, `acceptReleaseChangesText` / `rejectReleaseChangesText` / `releaseCleanText` read a value as the release has it; `releaseChangeMarksOf` lists a text's release change marks (`SpecReleaseChangeMark`: `kind`, `removed`, `added`, `changeItems`) and `conflictBlocksOf` its conflict blocks as written. |
| `spec_review_merge.ts` | Team review (SOM §11.9.8): `mergeReviews` merges the returned copies of a round into one document with votes, individual answers and conflict blocks (`SpecReviewMergeResult`, `SpecReviewMergeReport`). |
| `spec_answers.ts` | A review round's answers (SOM §11.9.7): `extractAnswers` collects the answered questions and comments with their section-id chain and line, `renderAnswers` writes `answers.md`. |
| `spec_place.ts` | The place and filter grammar of the links between places (`tom_specs_model_rules.md` §9.7): `SpecPlace` (parsed, resolved under an anchor to the path its value is stored at), `SpecPlaceFilter` (`<SECTIONID>.<field>=<value>`, `\|` alternatives, read by `countOf` too), the `@SameAs` bindings and section positions. The typed link readers themselves (`SpecSync`, `SpecSummaryOf`, `SpecDerivation`, `SpecInverseOf`, `SpecExtractsLinks`, `SpecSameAs`) are in `spec_model.ts`. |
| `spec_links_validator.ts` | `validateLinks` — the link checks of one document: derived copies, rows, lookups and lists in step, inverses named back, ids named in a text with their rows (a text names an entry by its id or by the number its headline starts with, `FR-74`; a number no entry carries is a `danglingReference`), summaries against their details, `@SameAs` copies against their holders, pending changes. A lookup reads the last matching row, or with `newest` (a row field, e.g. `RVENT.version`) the row whose value of it is the highest by `specCompareVersions` (a tie: the later row); such a place follows the revision history, and `deriveFields` in a release in work writes it plain, not as a release change mark. |
| `spec_document_set.ts` | The documents of one specification as a set (`SpecDocumentSet`, from documents or fragments), `syncReport` (every shared fact compared across the documents that hold it, `SpecSyncReport`) and `renameId` (an id renamed in every document). |
| `spec_derive_fields.ts` | `deriveFields` — the derived places of one document written in three steps, plain or as marked changes; it ends with each `@SameAs` copy's lists in its holder's order and every list numbered positionally (`renamed` maps the old item paths). |
| `spec_backfill.ts` | `backfill` — the Phase 3 documents' accepted end state carried into the Blueprint, plain, with what it leaves and why. Its result has every list numbered positionally. |
| `spec_list_order.ts` | Internal, not exported: numbers a document's lists positionally (`<list>-1 … <list>-n`, `seq` = n), every value and stored id travelling along. |
| `spec_prefill.ts` | `prefill` — a Phase 3 document started from the Blueprint's shared sections. |
| `spec_document_markdown_linked.ts` | The rendition's navigation: qualified anchors below a list item (SOM §11.2) and the `linked` marker of each link (SOM §11.11), removed on parse. |
| `spec_document_markdown_generated.ts` | The rendition's generated parts (SOM §11.12): the requirement views' tables in `derived` blocks, read back as nothing. |
| `spec_document_assembly.ts` | Fragments of one document assembled into one (`assembleSpecDocuments`, `SpecDocumentAssembly`), refusing overlapping values (`SpecAssemblyOverlap`). |
| `spec_meta.ts` | The metadata tree types (`SomMetaTree`, `SomMetaNode`, `SomMetaKind`, …) the YAML codec and the facade navigate by. |
| `spec_meta_bridge.ts` | `buildSomMetaTree` — the metadata tree of a model, for one root or all. |
| `spec_meta_diff.ts` | `somMetaNodeDiff` — the first difference between two metadata trees, or `null`. |
| `spec_section_id.ts` | List-item section ids: `generateListItemSectionId`, `encodeTwoLetterDate`, `effectiveListItemSectionId`, `K_SECTION_ID_SLOT`, `SpecSectionIdCollision`. |
| `spec_serialization_order.ts` | `SpecSerializationOrder` — the model's member order (`orderKey`, `orderPaths`), which every codec writes in. |
| `docspecs_validator.ts` | DocSpecs Markdown documents: the schema-free parse (`DocSpecsDocument`, its sections and `allSections`) and the schema check (`DocSpecsValidator`, `DocSpecsViolation`). |
| `spec_schema_validation.ts` | `validateSpecDocument` — the DocSpecs schema tier over a document's Markdown rendition (`options.schemas` for embedded sections). |
| `spec_embedded.ts` | Embedded sections (SOM §11.3 rule 7, SOM §12.3 rule 8): a member annotated `@ContentType('Embedded', …)` holds a YAML value checked against a JSON Schema. `embedded` / `setEmbedded` / `embeddedEntry` (also `SpecDocument` methods) read, write canonically (`writeEmbeddedYaml`: keys in the schema's order, block style, quoting only where YAML needs it) and address (`DEPCH#DEP-3`) the value; `checkEmbeddedYaml` / `checkEmbeddedValue` / `checkEmbeddedStored` are the checks DocSpecs makes; `SpecEmbeddedBinding` (`SpecDocument.embeddedBinding`) routes every `setContent` of an embedded member through the canonical writing or refuses it (`SpecEmbeddedException`), and `embeddedCanonicalText` keeps a carried-over value canonical. A value is JSON with every mapping a `Map` (a plain object would move integer-like keys to the front). |
| `release/spec_change_items.ts` | The change items of a release as the documents name them (SOM §11.2 `changes`): `CHI-ITEM-<n>` or `<version>:CHI-ITEM-<n>` (`K_CHANGE_ITEM_PATTERN`, `SpecChangeItemRef.parse`), the release version pattern, and `changesProblem` — why a heading's change ids are no list of distinct change items (`changesMalformed`). The ids themselves are a `SpecDocument` store (`changes` / `setChanges` / `changesPaths`), written as the Markdown heading key `changes="…"` after `codeSpec` and `units` and as the YAML list `changes:` after `units`. |
| `release/spec_release.ts` | The release document `PRM` read with its Solution Blueprint (`tom_specs_model_rules.md` §2.7): `SpecRelease.read(set)` answers typed views of the release (`SpecReleasePart`, with `takenIn`, `replays` and `owedReplays` — `SpecOwedReplay`: version, date), its change set (`SpecChangeItem`, `SpecDefectDetail`), providers, dependency changes (`SpecDependencyChange`, from the embedded `DEPCH` member, addressed `<path>#DEP-<n>`), synchronization points, impact set and delivery record (`SpecDeliveryRecord`, `SpecDeliveredItem.conditions`); every value as written. |
| `release/spec_change_marks.ts` | The write path of a release in work (SOM §11.9.3 *Release change marks*, SOM §11.2 `changes`): `SpecChangeContext` (the change items, author and time a write is attributed to), `SpecChangeWriter` (values marked against their round original, structure recorded in the heading change ids, `releaseView` / `adopt` for whole operations), `specChangeMode` / `specReleaseOfPrm` (whether a release marks its writes) and `SpecChangeRefusal` (`releasedFolder`, `noActiveChangeItems`, `changeItemInvalid`, `reviewMarkInTheWay`). See *Writing in a release* below. |
| `release/spec_release_checks.ts` | The checks of a release: `releaseChecks(set, { atGate })` (references, categories by `K_RELEASE_CATEGORY_TABLE`, blocked features, heading change ids, defect details, delivery) and `releaseLineFindings(releases)` (version, base, one release in work per line), as `SpecReleaseFinding`s (`code`, `severity`, `document`, `path`, `field`, `concerns`, `message`) sorted by code, then path, field, concerns and message. |
| `release/spec_release_folder.ts` | A release folder created from its base (`tom_specs_release_cycles.md` §RCY-FLD-CRE, §RCY-FLD-INI): `createReleaseFolder(model, { product, version, kind, line, base, releases, prmName, schemas })` answers a `SpecReleaseFolder` — the base's documents (`SpecReleaseFolderBase`) with their heading change ids stripped, a new `PRM` with its release part (status `planned`) and the base's providers, open dependency changes and open synchronization points — or throws a `SpecReleaseFolderRefusal` (`SpecReleaseFolderRefusalCode`, checked in order); `compareReleaseVersions` (semver precedence) and `releaseVersionBump` (`major` / `minor` / `patch`). Pure: the file IO is the caller's. |
| `release/spec_version_compare.ts` | Two versions of one document compared value by value (`tom_specs_release_cycles.md` §RCY-MRK-RND): `compareSpecVersions(from, to, { model, view, schemas })` answers a `SpecVersionComparison` (`changes`, `renamed`) of `SpecVersionChange`s — `kind` (`SpecVersionChangeKind`: `added`, `removed`, `changed`), `what` (`SpecVersionValueKind`: `content`, `formField`, `headline`, `codeSpec`, `units`, `item`, `itemId`, `order`), `path`, `fromPath`, `field`, `section`, `sectionId`, the texts as written and, for an embedded value, its `SpecEmbeddedChange`s by item key (`diffEmbeddedValues`, `embeddedValuesEqual`). List items match by section id; values are read through a `SpecCompareView` (`release`: release marks accepted, review marks and annotation blocks gone; `raw`), `specCompareViewText`, `specRoundOriginalText` (every mark rejected); `specListItemSectionId` (a list item's stored or positional section id). |
| `release/spec_round_end.ts` | The end of a review round (`tom_specs_release_cycles.md` §RCY-MRK-RND; `tom_specs_change_report.md`): `roundEnd(model, { prm, from, to, round, step, fromCommit, toCommit, reportOnly, schemas })` answers a `SpecRoundEnd` — the `SpecRoundChange`s with their change items and attribution (`unattributed`), the `SpecRoundSection`s as they stood and stand, the report (DocSpecs `change-report/1.0`, `K_CHANGE_REPORT_DOC_SPEC`, with its embedded YAML section, `K_CHANGE_REPORT_SCHEMA_ID`, `K_CHANGE_REPORT_MEDIA_TYPE`) and the documents with their release change marks removed (`cleaned`, `removed` as `SpecRemovedMarks`) — or throws a `SpecRoundEndRefusal` (`SpecRoundEndRefusalCode`: `prmInvalid`, `notInWork`, `fromDocuments`, `toDocuments`); `baseToReleaseReport(model, { base, release, product, version, kind, baseVersion, schemas })` answers the base-to-release report of a release (`kind: base-to-release` of `change-report/1.0`) as a `SpecRoundEnd` — the release's documents compared with its base's (an initial development against an empty base), each value change attributed to its release change marks and its section's heading change ids, unattributed when it has none (never in the initial development) — or throws a `SpecRoundEndRefusal` (`fromDocuments` for the base, `toDocuments` for the release); `specRoundEndRelease`; `specSectionChain` (a section's section-id chain as a round report names it). Pure: reading the documents at the round start and writing the files are the caller's. |
| `release/spec_section_history.ts` | One section's history through a release (`tom_specs_release_cycles.md` §RCY-MRK-RND): `SpecChangeReport.read(markdown, name, { schemas })` reads a round change report (its embedded section checked against `change-report/1.0`, its `SpecChangeReportSection`s as they stood and stand); `sectionHistory(reports, { section, chain, document })` follows the section through one release's round reports by path and section-id chain and answers a `SpecSectionHistory` — its `SpecSectionRound`s and the history document (the section at the release's base with every change of the release marked, then round by round) — or throws a `SpecSectionHistoryRefusal` (`SpecSectionHistoryRefusalCode`: `reportInvalid`, `notRound`, `mixedReleases`). Pure: finding and ordering the reports and writing the file are the caller's. |
| `release/spec_release_report.ts` | A release's change report (BP-9, `tom_specs_release_cycles.md` §RCY-MRK-REP): `releaseReport(model, { rounds, base, release, product, version, kind, baseVersion, artefacts, schemas })` reads the round reports (`[name, text]`, in the order given; a report of another kind refused `notRound`, one that does not read `reportInvalid`) and names them `rounds/<nn>_<round>.change-report.md`, builds the base-to-release report (`baseToReleaseReport`; `base` null is an initial development) and the semantic diff from the base, checks that every change from the base is covered by a round report of the same document, path and field (else a `SpecEscapedChange`, `escapedChange`; an initial development is not checked), and writes the index (DocSpecs `change-report/1.1`, `K_RELEASE_REPORT_INDEX_DOC_SPEC`, `Kind: release`) with part two's coverage (`SpecReleaseArtefactPart`); it answers a `SpecReleaseReport` or throws a `SpecSectionHistoryRefusal` or a `SpecRoundEndRefusal`. Pure: finding and ordering the reports, reading the base, writing the folder and the generated artefacts are the caller's (`tomspecs :spec-release-report`). |
| `release/spec_change_set.ts` | The change set of a release written (`tom_specs_release_cycles.md` §RCY-MOD, the planning of a release): `applyChangeSetOps(model, prm, ops, { blueprint })` applies `SpecChangeSetOp`s (`SpecChangeSetOp.fromJson`, `toJson`) to the `PRM`'s change set in order and all or nothing — `add` (the next `CHI-ITEM-<n>` after the highest id, the category as a letter A to F (`K_CHANGE_CATEGORY_LETTERS`) or its model name, the source (`K_CHANGE_SOURCES`), the links sorted into `features`, `requirements` and `stages` by prefix (`K_CHANGE_LINK_FIELDS`), `proposed` unless `taken`), `take` (a `proposed` item), `remove` (a `proposed` or `taken` item, `K_REMOVABLE_ITEM_STATUSES`; its id may be given again), `drop` and `move` (from `specified` on, the reason kept; a move writes `to <version>: <reason>`). It answers a `SpecChangeSetResult`: every operation's `SpecChangeSetOpResult` (its item, status, the confirm flags `fixSized` for an A item of a patch and `urgent` for an item of an emergency, or its refusal, `SpecChangeSetRefusalCode`: `invalidOp`, `releaseClosed`, `initialDevelopment`, `kindRefusesCategory`, `featureBlocked`, `todoInSet`, `wrongStatus`, `unknownItem`, `unknownLink`), the new `PRM` only when every operation was applied, and `featureCheck` (`run` with the Blueprint, else `notRun`). A document without a release throws a `SpecChangeSetError` (`prmInvalid`), operations or not. The input document is never changed; no change marks or heading change ids are written. |
| `release/spec_three_way_merge.ts` | The three-way merge of two versions of a specification document against their common base (`tom_specs_release_cycles.md` §RCY-PAR-TAK): `mergeThreeWay(base, ours, theirs, { model, oursLabel, theirsLabel, path, view, conflictKeepsOurs, mergeChangeIds })` merges per section and per value on the team review merge's engine — list items matched by section id and added, removed or moved (within a list or to another parent), values taken from the side that changed them, embedded values merged as data by item key, heading change ids as sets, marks kept as written — and writes every conflict as an `X-<n>` block numbered after the highest of ours (`Conflicting changes`, `Value changed`, `Item removed`, `Item moved`, `Headline changed`), decided and applied as a review round's are; `path` takes their changes at or below it only; `view` reads every text through a normalizer when the three are compared (written as each side holds it; a paragraph merge decides on the view and writes the raw paragraphs when their counts align, else the whole value; embedded values are parsed from the view), `conflictKeepsOurs` keeps ours (raw) beside a block instead of the base's, and `mergeChangeIds: false` keeps our heading change ids. It answers a `SpecThreeWayResult` (the merged document, `clean`, and the `SpecThreeWayReport`: `merged`, `conflicts` (`SpecThreeWayConflict`), `added`, `removed`, `moved` (`SpecThreeWayChange`)). `splitIntoFragments(model, merged, fragments)` cuts a merged document assembled from fragments back into them, every value to the fragment holding it or its nearest ancestor. No input is changed. |
| `release/spec_take_in.ts` | A take-in (`tom_specs_release_cycles.md` §RCY-PAR-TAK): `takeIn(model, { release, from, base, date, others, impact, phase, author, at, schemas })` takes the released release `from` (a `SpecTakeInSide`: its documents by name, one per root, and its `PRM`) into the release in work `release` against their common `base` — every document merged three-way with the release's own change marks accepted for the comparison and kept, a value both changed differently keeping the release's beside an `X-<n>` block; every taken-in change written as release change marks naming the qualified items of its section's heading change ids in `from` (`1.0.2:CHI-ITEM-1`; an item already qualified by a third release kept), those items added to the heading change ids; `{version, date}` recorded in the `PRM`'s `takenIn` (`TAKREL-TAKE-<n>`, headline `<Kind> <version> taken in`); the document-set checks (`syncReport`) over the merged set; and every taken-in path set against the impact set (`written`, `reliedOn`). It answers a `SpecTakeInResult` (documents, `prm`, `changed`, `merges`, `marks` (`SpecTakeInMark`), `checks`, `changedPaths`, `overlaps` (`SpecTakeInOverlap`), `conflictCount`; `alreadyTakenIn` for a version taken in before) or throws a `SpecTakeInRefusal` (`SpecTakeInRefusalCode`: `noBase`, `pastPhase3`, `notReleased`, `wrongDirection`, `baseMismatch`, `prmInvalid`). `takeInFlowsForward(from, into)` is the forward-only rule (a patch or emergency into the minor of its major, an emergency into the patch of its line, an earlier major's line into a major). |
| `release/spec_replay.ts` | A replay (`tom_specs_release_cycles.md` §RCY-PAR-REP): `replay(model, { items, onto, version, line, select, releases, prmName, schemas })` sets up the released release `items` (its `PRM`) as a new patch release on the released release `onto` (a `SpecReleaseFolderBase`) — the folder `createReleaseFolder` creates from `onto` (kind `patch`, its line unless `line`), one change item per item of `items` it did not drop or move (or per `select` item) with title, category and links copied, `replaces: <version>:CHI-ITEM-<n>`, status `proposed` and no todo, and the version in its `replays` — answering a `SpecReplayResult` (`folder`, `replayed`, `items` as `SpecReplayedItem`s). `oweReplay(model, { release, items, date })` records in a release in work that it owes that replay (`owedReplays`, `OWEREP-OWED-<n>`; `alreadyOwed` for a version owed already) and answers a `SpecOweReplayResult`; `owedReplayStates(release, product)` settles each owed replay by the `replays` of the product's release documents (`SpecOwedReplayState`). It throws a `SpecReplayRefusal` (`SpecReplayRefusalCode`: `prmInvalid`, `notReleased`, `productMismatch`, `alreadyTakenIn`, `wrongDirection`, `unknownItem`, `nothingToReplay`, `kindRefusesCategory`, `notInWork`); the release folder's `SpecReleaseFolderRefusal`s pass through. |
| `release/spec_sync_check.ts` | The cross-product check over shared sections (`tom_specs_release_cycles.md` §RCY-SYN-CHK, `tom_specs_model_rules.md` §9.7.1): `sharedSectionsOf(set)` reads the shared sections register as `SpecSharedSection`s; `resolveSharedSection(set, path)` finds the section a register path names, a list item by position or by section id; `syncCheck(ours, partner, { partnerProduct, agreed, only })` over two `SpecSyncSide`s and the agreed versions (`SpecSyncAgreed`) pairs each of our entries with the partner's (paths crossed, one provider and one consumer), compares the copies value by value (`sharedSectionValues`: list items by stored section id, derived places left out) and answers a `SpecSyncResult` — per section a `SpecSyncSectionResult` with its `SpecSyncVerdict` (`equal`, `changedHere`, `changedThere`, `conflict`, `oneSided`, `notComparable`, `partnerUnavailable`), its differences (`SpecSyncDiffEntry`), the places not comparable and both copies' heading change ids. `sectionExtract(model, document, path)` answers the section with the entries it references, one level (`SpecSectionExtract`). |
| `release/spec_consolidate.ts` | The consolidation of a major (`tom_specs_release_cycles.md` §RCY-PRM-DLV, §RCY-MAJ): `consolidate(releases)` reads the released releases' delivery records and answers a `SpecConsolidation` — per feature, requirement and stage a `SpecConsolidatedEntry` (`deliveredBy`, `deliveredIn`, `switchedOffIn`, `planned`), per change item at its original release a `SpecConsolidatedItem` (status, `deliveredIn`, `lines` by `releaseMinorLine`, `replayedBy`, `replaces`), `SpecNotDelivered`, the open dependency changes of the newest released release, and `SpecConsolidationFinding`s (`SpecConsolidationFindingCode`: `deliveredWithoutRelease`, `deliveredTwice`, `notReleased`, `baseMissing`). `releaseRegistryIds` (in `release/spec_release_checks.ts`) answers the ids each registry's entries declare. |
| `release/spec_major_baseline.ts` | The history reset at a major and the clarification merge (`tom_specs_release_cycles.md` §RCY-MAJ, §RCY-DEF-MRG): `majorBaseline(model, {documents, release, previous, reachable, deliveryRecord, date, author})` writes the baseline entry `RVENT-REVS-BASELINE-<major>` into each document's revision history and drops the previous major's entries once `reachable` confirms each at the tag (`SpecMajorBaseline`, `SpecBaselineDocument`, `SpecDroppedRevision`, `SpecBaselineStatus`; `SpecMajorBaselineRefusal`: `releaseReleased`, `notMajor`, `previousNotReleased`, `previousNoTag`, `unreachableRevision`); `clarificationWorklist`, `testMappingsOfBacklinks` and `checkClarifications` (`SpecClarificationWorklist`, `SpecClarificationItem`, `SpecClarification`, `SpecClarificationCheck`, `SpecClarificationOutcome`, `SpecClarificationFinding`: `clarificationTestUnmapped`, `clarificationNotFolded`). |
| `release/spec_release_views.ts` | Release views and traces: `releaseViewFeatures` and `releaseView` (the documents filtered by the features a release delivers; `SpecReleaseView`, `SpecReleaseViewItem`, `SpecReleaseViewState`, `SpecReleaseViewLater`), `releaseNotes` (`SpecReleaseNotes`, `SpecReleaseNoteItem`, `SpecReleaseNoteDocument`), `specTrace` (`SpecTrace`, `SpecTraceSection`, `SpecTraceRoute`, `SpecTraceExtractEntry`, `SpecTraceRun`, `SpecTraceState`; the strip `K_TRACE_STRIP_COLUMNS`). `codeSpecsIrDocument` (in `release/spec_impact_set.ts`) names an area's IR document. |
| `release/spec_defect_tools.ts` | The defect tools' document side (`tom_specs_release_cycles.md` §RCY-DEF-CLA): `specCriteria(documents)` answers every criterion and example of a document set as a `SpecCriterion` (document, path, section id, kind — `criterion`, `example`, `testCase`, `scenario` —, the item it belongs to and its id, `origin`; `isClarification` when it has one), over the lists `K_CRITERION_LISTS` names (`FACRIT`, `FAEXM`, `ACE`, `RQTSC`, `RULEXM`, `INTESC`). Joining them with tests is `tomspecs :spec-derivation-check` and `:spec-suite-check`. |
| `release/spec_diff.ts` | The semantic diff of two specification versions (RC-T1, `tom_specs_release_cycles.md`): `specDiff(model, { from, to, fromLabel, toLabel, marks, path, schemas })` assembles each side's fragments into a document set, matches the documents by root, reads each side's inline marks as `marks` says (`SpecDiffMarks`: `accept`, `reject`, `keep`) and compares each pair with `compareSpecVersions`; it answers a `SpecDiff` — per `SpecDiffDocument` its `SpecDiffChange`s by path (`SpecDiffChangeKind`: `added`, `removed`, `moved` — list items matched by section id, an item moved to another list keeping its stored section id — and `changed`), each with its old and new value, the word diff of a changed text, embedded values by entry (`#<key><pointer>`) and its section's heading change ids, and the `counts` — or throws a `SpecDiffRefusal` (`SpecDiffRefusalCode`: `fromDocuments`, `toDocuments`); `specDiffMarkdown(diff)` writes the report. Pure: reading files, folders and git versions is the caller's. |
| `release/spec_impact_set.ts` | The impact set of a release's change set (RC-T4, `tom_specs_release_cycles.md` §RCY-PTH-P0): `SpecImpactVerdicts.read(yaml)` reads the change analyst's verdicts (`impact/verdicts.yaml`: the change items judged and per path a `SpecImpactVerdict` — `affected`, `needed`, `unaffected` (`SpecImpactVerdictKind`) — for the change items it names, applying to the subtree below it unless a deeper path overrides it); `readImpactTestsMap(yaml)` reads the Phase 5 test mapping (`SpecImpactTestMapping`); both throw a `SpecImpactSetRefusal` (`SpecImpactSetRefusalCode`: `verdictsInvalid`, `testsMapInvalid`). `impactSet({ walk, verdicts, catalog, extracts, backlinks, tests, product, version })` answers a `SpecImpactSet`: the `SpecImpactFinding`s (`SpecImpactFindingCode`: `missingVerdict` — the topmost row only —, `unknownPath`, `invalidVerdict`, `unknownChangeItem`, `duplicateVerdict`, `noChangeItems`), or the set (`K_IMPACT_SET_FORMAT` `impact-set`, `K_IMPACT_SET_FORMAT_VERSION`): the rows written and relied on, the CodeSpecs areas they route to with their IR documents, the mapped tests, the code citing them (a `codespecs-backlinks` index), per change item (`byChangeItem`, a `Map`) and the notes on what was not given; `impactEvaluationMarkdown(verdicts, set, { product, version })` writes the generated part of `impact/evaluation.md` (the verdicts, per change item, the size measure); the set carries the size measure (`measure`: the subtrees written, one per `affected` verdict, the sections and documents written, the new documents). Pure: reading the walk, the files and writing them is the caller's (`tomspecs :spec-impact-set`). |
| `spec_json_schema.ts` | The schemas of embedded sections: `SpecSchemaResolver` (override folders in the published layout `<dir>/<id>/<version>/<id>.schema.json`, then the bundled copies, by `$id`; a path relative to `baseDir`; never the network), `SpecJsonSchemaChecker` (a dependency-free checker of exactly the keywords the bundled schemas use, its error order and English messages part of the cross-runtime contract; any other keyword a `SpecJsonSchemaUnsupported`), `SpecSchemaView` (the key order the canonical writing follows; `contentMediaType` / `isProse`, the prose fields `text/markdown` marks, `K_SPEC_PROSE_MEDIA_TYPE`) and `specJsonPath`. |
| `spec_bundled_schemas.ts` | Generated, not edited: `specBundledJsonSchemas`, the published `change-report` 1.0 / 1.1 and `dependency-change` and `todo` 1.0 to 1.4 schemas byte for byte (`tom_som_conformance/tool/bundle_embedded_schemas.dart`). |
| `yaml.ts` | The YAML reader the codec uses (`parse`, `parseMap`; `parse(text, true)` types the review pass, SOM §12.5), the full YAML 1.2 reader of embedded values (flow collections, anchors and aliases, quoted, literal and folded scalars, each node with its line; internal) and `YamlFloat` / `formatYamlFloat`, the review pass's float form. |

The embedded findings carry the names DocSpecs gives them, as `SpecValidationCode` (instance tier, phase 11, with the finding's `line` in the stored YAML) and `DocSpecsViolationRule` (DocSpecs tier): `embeddedMissing`, `embeddedParse`, `embeddedSchema`, `embeddedDuplicateKey`, `embeddedSchemaNotFound`, `embeddedSchemaUnsupported`, and `embeddedComments`, the one warning (`isWarning`).

## Quick start

```typescript
import { SpecDocument } from 'tom_som_typescript_runtime';

const doc = new SpecDocument();
doc.setContent('SBP/content', 'A unifying order platform.');
console.log(doc.content('SBP/content'));
// A unifying order platform.
```

## Usage

### The generic path

Load the exported class graph, then resolve paths against it — no generated
classes involved:

```typescript
import {
  SpecModel,
  SpecReflection,
  validateDocument,
} from 'tom_som_typescript_runtime';

const model = SpecModel.fromJson(JSON.parse(metaJson));
const reflection = new SpecReflection(model);

console.log(reflection.resolve('SBP/content') !== null);
// true
console.log(validateDocument(model, doc).length === 0);
// true
```

Most projects reach for the runtime alone only when driving the generic API by
section path.

### Writing in a release

Once a release is in work, every change a writer makes to its documents is a
release change mark naming the change items it serves (SOM §11.9.3, *Release
change marks*), and the section the changed value belongs to — not its
parents — collects the items in its heading change ids (SOM §11.2
`changes`). `SpecChangeWriter` is the one write path:

```typescript
import { SpecChangeContext, SpecChangeWriter, specReleaseOfPrm } from 'tom_som_typescript_runtime';

const writer = SpecChangeWriter.forRelease(
  doc,
  specReleaseOfPrm(model, prm),
  new SpecChangeContext(['CHI-ITEM-3'], { author: 'agent_spec_author' }),
  { model },
); // null: the release writes plain
writer?.setContent('SBP/SCOPE', 'Sessions expire after 15 minutes.');
// Sessions expire after {~~ 30 ~> 15 ~~}{@agent_spec_author …}{#CHI-ITEM-3} minutes.
```

- **When it marks** (`specChangeMode`): a release `inWork`, its kind not
  `initial`, with a change set. The initial development, a planned release
  and one without a change set write plain (`forRelease` answers null); a
  `released` or `withdrawn` one refuses every write (`releasedFolder`) unless
  `allowReleased`. A context without items is refused
  (`noActiveChangeItems`), an item of neither form too (`changeItemInvalid`).
- **A value** (`setValue`, `setContent`, `setFormField`, `setHeadline`; typed
  values like text) is marked against its round original with
  `changeMarkText`: a second edit of a passage updates its mark, never nests
  one; a mark overlapping an earlier item's names both; an unchanged mark
  keeps its tokens. A reviewer's proposal (a mark without a token) stays a
  mark of its own; a write that would change the passage it holds is refused
  (`reviewMarkInTheWay`).
- **Structure**: a new list item gets the items in its own heading's change
  ids and its values are written plain; a removed one puts them on its
  list's heading; a moved or renamed item keeps its ids and gets the items;
  `clearSection` marks every value deleted (all or nothing).
- **Embedded values** (`setEmbedded`): the prose fields of an entry — a
  string whose schema declares `contentMediaType: text/markdown`
  (`SpecSchemaView.isProse`) — are marked inside the string; every other
  changed key is recorded only through the heading change ids of the
  embedded section; a new entry is plain.
- **Whole operations** run plain on the release's view of a document
  (`releaseView`: its release change marks accepted) and hand the result to
  `adopt`, which writes it as release change marks (all or nothing; items
  matched by stored id, else by path). `deriveFields`, `backfill`, `prefill`
  and `renameId` take `{ changes }` (a `SpecChangeContext`) and do this;
  `SpecEditor` (`{ changes }`), `SpecReviewAnnotations` (`{ changeWriter }`)
  and `SpecStripMerge.merge` (`{ changes }`) write through the same writer.

A release change mark is never decided in a review (accept all and reject all
report it as skipped, `changeMark`; an explicit decision is refused);
`removeAllAnnotations` at a round's end removes it and keeps its change.

### Zero external runtime dependencies

The compiled JavaScript depends only on Node built-ins — no npm packages (no
js-yaml). JSON parsing uses the native `JSON.parse`/`JSON.stringify`; YAML uses a
**hand-rolled, dependency-free** parser (`yaml.ts`: the constrained docspecs
subset, ported from the Java runtime's `Yaml.java`, and a full YAML 1.2 reader
for embedded values); the JSON Schemas of embedded sections are checked by a
hand-written checker (`spec_json_schema.ts`). The only dev dependencies
are the compiler itself (`typescript`, pinned `6.0.3`) and `@types/node`.

### Consumed by `tom_som_typescript_v0`

The generated typed model imports the facade and runtime types from this package
by its bare name (`import { SomList, SomNode, … } from 'tom_som_typescript_runtime'`).
The generator wires resolution by declaring a relative `file:` dependency on this
package, so both `tsc` (via `dist/src/index.d.ts`) and `node` (via
`dist/src/index.js`) resolve it through `node_modules` — keeping the generated
source path-free and golden-stable. Build this package (`npm run build`) before
compiling the `v0` project.

### Building and running the tests

Correctness is defined by the shared, language-agnostic conformance corpus in
[`tom_som_conformance/corpus`](../tom_som_conformance), generated from the Dart
reference. This port is validated against the exact same goldens every other port
uses (`SOM §19`):

```bash
npm install          # brings the pinned tsc + @types/node
npm run build        # tsc → dist/
npm run conformance  # node dist/tests/conformance_runner.js  → "OK: N checks passed"
npm test             # build + conformance
npm install && ./node_modules/.bin/tsc && node dist/tests/conformance_runner.js   # conformance
testkit :test        # conformance + the per-module suites
```

The runner reproduces every golden byte-for-byte and exercises the same cases as
the Dart/Python/Java/JavaScript runners: model meta-data load, `state.json`
round-trip, YAML encode/decode, Markdown export/round-trip, the
**Markdown→memory landing** check (the `md.land.*` shared contract — parsing
`expected.tables.md`, the table layout this runtime emits, or
`expected.tomspecs.md`, the older `Field:` lines, lands the same memory as the
YAML route), reflection resolution,
validation, the imperative operations script, and the **Phase-4 CodeSpecs
extract** tier (routing verdicts, the per-area extracts with their YAML and
Markdown goldens, and the `ROUTE-TOTAL` error cases), and the **embedded
sections** tier (`embedded_cases.json`: parsing, canonical writing, the checks,
the codecs, the DocSpecs tier, schema resolution, a bound document's writers),
whose log `golden/embedded/typescript.log` must equal the Dart reference's
`dart.log` byte for byte (`UPDATE_EMBEDDED=1 npm run conformance` rewrites
`typescript.log`), and the **release checks** tier (`release_check_cases.json`:
the `PRM` read with its Blueprint, its checks, the line checks, the category
table and the heading change ids), whose log `golden/release/typescript.log`
must equal `golden/release/dart.log` byte for byte (`UPDATE_RELEASE=1 npm run
conformance` rewrites `typescript.log`), and the **release change marks** tier
(`release_mark_cases.json`, the notation read; `change_write_cases.json`, the
write path and the writers on it), whose logs
`golden/release_marks/typescript.log` and `golden/change_write/typescript.log`
must equal their `dart.log` byte for byte (`UPDATE_CHANGE_MARKS=1 npm run
conformance` rewrites them), and the **release folders** tier
(`release_folder_cases.json`: the version rules, folders created and every
refusal), whose log `golden/release_folder/typescript.log` must equal
`golden/release_folder/dart.log` byte for byte (`UPDATE_RELEASE_FOLDER=1 npm run
conformance` rewrites `typescript.log`), and the **round end** tier
(`round_end_cases.json`: the views, `diffEmbeddedValues`,
`compareSpecVersions` and `roundEnd` with its change report and refusals),
whose log `golden/round_end/typescript.log` must equal
`golden/round_end/dart.log` byte for byte (`UPDATE_ROUND_END=1 npm run
conformance` rewrites `typescript.log`), and the **section history** tier
(`section_history_cases.json`: `releaseChangeMarksOf`, `conflictBlocksOf`,
`SpecChangeReport.read` and `sectionHistory` with its history document and
refusals), whose log `golden/section_history/typescript.log` must equal
`golden/section_history/dart.log` byte for byte (`UPDATE_SECTION_HISTORY=1 npm
run conformance` rewrites `typescript.log`), and the **diff** tier
(`diff_cases.json`: `specDiff` — added, removed, moved and changed values and
items, embedded values by entry, the marks modes, a subtree, fragments and the
refusals — and `specDiffMarkdown`, the report), whose log
`golden/diff/typescript.log` must equal `golden/diff/dart.log` byte for byte
(`UPDATE_DIFF=1 npm run conformance` rewrites `typescript.log`), and the
**impact set** tier (`impact_set_cases.json`: `SpecImpactVerdicts.read`,
`readImpactTestsMap` and `impactSet` over the Demo document's impact walk with
the catalogue and extracts of `codespecs_extract_cases.json` — the sections
written and relied on, the areas, tests and code, per change item, the findings
and refusals — and `impactEvaluationMarkdown`), whose log
`golden/impact_set/typescript.log` must equal `golden/impact_set/dart.log` byte
for byte (`UPDATE_IMPACT_SET=1 npm run conformance` rewrites `typescript.log`).

The **release report** tier (`release_report_cases.json`) replays
`releaseReport` over the round reports of `section_history_cases.json` (by
index), the change-marks document as the base and
`corpus/release_report/release.sbp.tomspecs.yaml` (the document as the third
round left it, written by the Dart builder) as the release: the round files in
the order given, the base-to-release report, the completeness check with its
escaped changes, an initial development not checked, the index and every
refusal (`notRound`, `reportInvalid`, `fromDocuments`, `toDocuments`). Every
written report must pass its DocSpecs schema with the clitool's schemas
(`change-report/1.0` and `1.1`), and the log
`golden/release_report/typescript.log` must equal
`golden/release_report/dart.log` byte for byte (`UPDATE_RELEASE_REPORT=1 npm
run conformance` rewrites `typescript.log`).

The **change set** tier (`change_set_cases.json`) replays `applyChangeSetOps`
over the release tier's documents (`corpus/release/release.prm.tomspecs.yaml`,
a minor release in work whose items stand in every status, and
`release.sbp.tomspecs.yaml`), each case's edits applied as the release tier
applies them: add, take, remove, drop and move, the confirm flags, all or
nothing, the feature check run and not run, and every refusal code. The input
document must stay unchanged, every new `PRM` must write and read back through
YAML (the re-encoded text and the change items equal), and the log
`golden/change_set/typescript.log` must equal `golden/change_set/dart.log`
byte for byte (`UPDATE_CHANGE_SET=1 npm run conformance` rewrites
`typescript.log`).

The **three-way merge** tier (`three_way_merge_cases.json`) replays
`mergeThreeWay` and `splitIntoFragments` over the change-marks tier's model and
document (`corpus/change_marks/change_marks.sbp.tomspecs.yaml`), each case's
documents built as the round-end tier builds them: values merged per section
(paragraphs, form fields by name, typed values, headlines), items added,
removed and moved (within a list and to another parent), embedded values as
data by item key, heading change ids as sets, marks kept, the `path` option,
and fragments assembled and written back. Every merged document must read back
from its YAML, and the log `golden/three_way_merge/typescript.log` must equal
`golden/three_way_merge/dart.log` byte for byte (`UPDATE_THREE_WAY_MERGE=1 npm
run conformance` rewrites `typescript.log`).

The **take-in** tier (`take_in_cases.json`) replays `takeIn` over the same
model, the change-marks Solution Blueprint and the release document
(`corpus/release/release.prm.tomspecs.yaml`), the documents built as the
round-end tier builds them (mark edits included): changes taken in as marks
naming the qualified items, an item of a third release keeping its qualifier,
the release's own mark kept, a value both changed differently as a block
beside the release's value, the overlap with an impact set, the base reached
through the chain of other releases, every refusal code and an
`alreadyTakenIn` case. Every written document must read back from its YAML,
and the log `golden/take_in/typescript.log` must equal
`golden/take_in/dart.log` byte for byte (`UPDATE_TAKE_IN=1 npm run
conformance` rewrites `typescript.log`).

The **consolidation** tier (`consolidate_cases.json`) replays `consolidate`
over release documents built from the release tier's: a major with a release
in work, replays on two lines and on one, a take-in, a feature switched off,
and every finding. The log `golden/consolidate/typescript.log` must equal
`golden/consolidate/dart.log` byte for byte (`UPDATE_CONSOLIDATE=1 npm run
conformance` rewrites `typescript.log`).

The **history-reset** tier (`major_baseline_cases.json`) replays
`majorBaseline` over its own small model and documents
(`major_baseline.meta.json`, `major_baseline/`): the baseline entry written,
the previous major's entries dropped when reachable at the tag (the git check
stubbed), a document with the entry already left as it is, and every refusal
and document status. The log `golden/major_baseline/typescript.log` must equal
`golden/major_baseline/dart.log` byte for byte (`UPDATE_MAJOR_BASELINE=1 npm
run conformance` rewrites `typescript.log`).

The **release-views** tier (`release_views_cases.json`) replays
`releaseView` and `specTrace` over its own small model and document
(`release_views.meta.json`, `release_views/`): items marked later or deferred
or omitted, restricted to a path or a list, and the trace of own and taken-in
items and of a section with every state of the strip. The log
`golden/release_views/typescript.log` must equal
`golden/release_views/dart.log` byte for byte (`UPDATE_RELEASE_VIEWS=1 npm run
conformance` rewrites `typescript.log`).

The **defect-criteria** tier (`defect_criteria_cases.json`) replays
`specCriteria` over its own small model and document
(`defect_criteria.meta.json`, `defect_criteria/`): every criterion place with
two clarifications, an origin removed and another added, a list emptied. The
log `golden/defect_criteria/typescript.log` must equal
`golden/defect_criteria/dart.log` byte for byte (`UPDATE_DEFECT_CRITERIA=1 npm
run conformance` rewrites `typescript.log`).

The **cross-product check** tier (`sync_check_cases.json`) replays
`syncCheck` over the release tier's model and Blueprint and a second model
version (`sync_partner.meta.json`): every verdict, `subset`, no agreed version,
different model versions, three products pairwise, a share of a whole list and
a register path by section id. The log `golden/sync_check/typescript.log` must
equal `golden/sync_check/dart.log` byte for byte (`UPDATE_SYNC_CHECK=1 npm run
conformance` rewrites `typescript.log`).

The **replay** tier (`replay_cases.json`) replays `replay`, `oweReplay` and
`owedReplayStates` over the release tier's model and documents: an emergency
replayed onto a released minor as a patch, a selection of its items, a line
given, the debt recorded once and beside an earlier one, its settlement by the
product's `replays` (another product's ignored), every refusal code and two of
the release folder's. The log `golden/replay/typescript.log` must equal
`golden/replay/dart.log` byte for byte (`UPDATE_REPLAY=1 npm run conformance`
rewrites `typescript.log`).

It also replays the section-automation tables: the link readers, `validateLinks`,
the document set (`syncReport`, `renameId`), `deriveFields`, `backfill`,
`prefill`, the rendition's navigation and generated parts, and the typed inline
marks (`typedCases`) — over the fixture model `corpus/links.meta.json` and, for
the cases naming it, the real model of `tom_som_dart_v0/meta/`.

## Architecture

```text
        typed path                          generic path
  tom_som_typescript_v0     ─────▶   SomNode / SomScalar / SomList
            │                                   │
            └───────────────┬───────────────────┘
                            ▼
                      SpecDocument         sparse, path-keyed value stores
                            │
        ┌───────────────────┼────────────────────┐
        ▼                   ▼                    ▼
  SpecReflection       SpecEditor          spec_document_yaml.ts
  SpecQueryEngine      validateDocument    spec_document_markdown.ts
        │
        ▼
     SpecModel  ◀── meta/spec_model.meta.json
```

| Type | Responsibility |
| --- | --- |
| `SpecDocument` | The sparse, path-keyed store of a document's content, form and list values. |
| `SpecDocument.assemble` | Merges fragment documents written in parallel into one, refusing every place two fragments both write (`SpecDocumentAssembly`, `SpecAssemblyOverlap`). |
| `SpecDocument.moveListItem` | Moves a list item within its list or to another list of the same element class, renumbering paths and pinning anonymous ids (`SpecListItemMove`); `SpecDocumentYaml.rekeyReview` re-keys the `review:` pass to match. |
| `SpecModel` | The exported class graph — roots, classes, fields, annotations. |
| `SpecReflection` | Resolves and enumerates paths against the model without reading values. |
| `SpecEditor` | Typed edits over any path, driven by the meta-model rather than by generated classes. |
| `SpecNodeCreator` | The creation gate — a document may only grow in ways the model permits. |
| `validateDocument` | The instance tier: a filled document's values checked against the model. |
| `SpecDocumentYaml` | Byte-stable `*.tomspecs.yaml` encode/decode. |
| `SpecDocumentMarkdown` | DocSpecs-conform Markdown export, parse and round-trip. |
| `SpecQueryEngine` | Lexical/structural search over a document, matching with `SomTextPattern`. |
| `CodeSpecsExtractor` | The Phase-4 extract generator — one verbatim, cited extract per CodeSpecs area. |
| `SpecGenerationUnit` | One generation unit of a document's register, with its mapping per area (`specGenerationUnits`). |
| `CodeSpecsExtractSet` | Reads extracts back (`CodeSpecsExtract.fromYaml`) and scopes them by the Stage-B gate record (`CodeSpecsGateRecord`, `gate.verdicts.yaml`). |
| `CodeSpecsGate` | The Phase-4 Stage-A gate — A1 (DocSpecs completeness), A2 (values), A3 (routing), A4 (required marker arguments), A5 (carriers) in one `CodeSpecsGateReport`. |
| `SomNode` / `SomScalar` / `SomList<T>` | The editing-facade base types the generated `tom_som_typescript_v0` classes extend. |

## Ecosystem

```text
  tom_specs_model ──▶ tom_specs_clitool ──tomspecs :som-generate──▶ tom_som_typescript_v0
   (the model)          (the generator)                     (typed facade)
                                                                  │ depends on
                                                                  ▼
                                                  tom_som_typescript_runtime  ← this package
                                                                  │ validated against
                                                                  ▼
                                                         tom_som_conformance
                                                          (shared corpus)
```

## Further documentation

**TomSpecs subject matter** — the authorities this package implements:

| Document | Authority for |
| --- | --- |
| [index.md](../tom_specs_model/doc/index.md) | The catalogue of every TomSpecs subject-matter document, and the `§` citation convention. |
| [som_multiplatform_spec_model.md](../tom_specs_model/doc/som_multiplatform_spec_model.md) | What a SOM runtime must contain, the two access paths, the `*.tomspecs.md` and `*.tomspecs.yaml` formats, the validator, and the conformance corpus. |
| [som_toolchains.md](../tom_specs_model/doc/som_toolchains.md) | This language plane's build and verify toolchain, and the pinned project-local compiler. |
| [tom_specs_model_meta_schema.md](../tom_specs_model/doc/tom_specs_model_meta_schema.md) | The on-disk schema of `meta/spec_model.meta.json`, which `SpecModel` loads. |

**This package** — its own guides:

| Guide | Covers |
| --- | --- |
| [readme_howtointegrate.md](readme_howtointegrate.md) | Every dependency route, version pinning, and building from source. |

**Siblings** — packages you will reach for next:

| Package | What it is |
| --- | --- |
| [tom_som_typescript_v0](../tom_som_typescript_v0) | The generated typed facade over this runtime — the normal path. |
| [tom_som_dart_runtime](../tom_som_dart_runtime) | The Dart reference this port transcribes. |
| [tom_som_conformance](../tom_som_conformance) | The shared corpus and the cross-language drivers that run every port against it. |

## Status

Version **1.31.1**, tracking the TomSpecs model version. Requires Node.js ≥ 18.
`testkit :test` runs its suites and the conformance runner against the shared
corpus; the counts are in its output, not here.
