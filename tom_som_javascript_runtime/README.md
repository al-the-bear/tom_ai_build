# tom_som_javascript_runtime — generic JavaScript SOM runtime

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

JavaScript port of the generic TomSpecs object-model runtime (paths, model,
reflection, document, validator, YAML/Markdown codecs). Zero external
dependencies (Node built-ins only).

## Where this fits

TomSpecs specifications are documents with a *typed shape*: a spec model
describes which sections exist, what each may contain and how it serializes. The
SOM makes that model usable from nine languages, and each language is a **pair**
— a hand-written runtime (this package) holding everything that is the same
everywhere, and a generated `tom_som_javascript_v0` facade holding the typed
classes for one model version. Without the split, every regeneration would
rewrite the document store, the codecs and the validator; with it, the generator
emits only what actually changes when the model changes.

This package is a faithful transcription of the Dart reference,
[`tom_som_dart_runtime`](../tom_som_dart_runtime), and of the Python and Java
ports — it invents nothing, and "faithful" is a measured claim rather than an
intention: every port is validated against the same goldens, byte for byte
(`SOM §19`). Reach for it directly when you drive the generic API by section
path; otherwise install the typed facade, which pulls this in.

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
public API is re-exported from `tom_som_runtime/index.js`.

## Installation

```bash
npm install tom_som_javascript_runtime
```

The version tracks the TomSpecs **model version**, and `tom_som_javascript_v0`
pins the same one — upgrade both together (`SOM §4.2`). See
[readme_howtointegrate.md](readme_howtointegrate.md) for every dependency route
and how to pin.

## Features

### Modules

| Module | Responsibility |
| --- | --- |
| `spec_paths.js` | The section-path grammar (root / child / list-item segments). |
| `spec_model.js` | The meta-data loader — the exported class graph (`SpecModel`, `SpecRoot`, `SpecClass`, `SpecField`, …). |
| `spec_reflection.js` | Value-free enumeration + path resolution (`SpecReflection`, `SpecResolution`, `SpecNodeKind`). |
| `spec_document.js` | A sparse in-memory document — values keyed by section path; the heading change ids of a release (`changes` / `setChanges` / `changesPaths`, SOM §11.2) and the embedded members (`embedded` / `setEmbedded` / `embeddedEntry`, `embeddedBinding`; SOM §11.3 rule 7) among its stores. |
| `spec_typed_values.js` | Parse/format at the store boundary — the one place the text form of an `int` / `double` / `num` / `bool` / enum-name is decided. |
| `spec_editor.js` | The generic meta-model-driven modification API (`SpecEditor`) — typed edits over any path, without a generated facade; an embedded member is written through `setEmbedded` (`{ schemas }`), and with `{ changes }` (a `SpecChangeWriter`) every value, list item, move (`moveListItem`) and cleared section is written through the release write path. |
| `spec_validator.js` | Validates a document's values against the model. `validateDocument(model, doc, { schemas })` runs the ten phases of SOM §9, the link checks of `validateLinks` as phases 9 and 10, the embedded members against their JSON Schemas as phase 11 (findings with the `line` in the stored YAML; `embeddedComments` a warning, `isWarning`), then the review annotations (with the change-item token's findings `changeTokenWithoutMark`, `changeTokenMalformed`, `changeItemInvalid`) and the heading change ids (`changesMalformed`); a document holding release change marks is checked in phases 1–10 as the release has it. `deprecatedFieldFindings` lists the filled form fields the model declares deprecated, as warnings. |
| `spec_text_pattern.js` | The portable pattern subset (`SomTextPattern`) — a hand-written leftmost-first backtracker over UTF-16 code units, so match spans agree with every other runtime (`RegExp` is the ECMAScript grammar, which accepts far more than the subset and would let a pattern that only works here into the corpus). |
| `spec_query.js` | The lexical/structural query surface (`SpecQueryEngine`, `SpecQuery`, `SpecQueryCursor`) plus the flat tier-1 node projection (`SpecNodeProjection`). |
| `spec_node_creation.js` | The constrained node-creation gate (`checkAddNode`, `SpecNodeCreator`) — a document may only grow in ways the model permits. |
| `spec_codespecs_extract.js` | The Phase-4 CodeSpecs specification extract generator (`CodeSpecsExtractor`, `CodeSpecsAreaCatalog`) — per area, every value `@CodeSpecKind` routes there, verbatim and with provenance. Walks one `@Document` root, resolved at construction from an optional root-type argument (`codespecs_prompt.md` §5). Also reads the artifacts back: `CodeSpecsExtract.fromYaml`, the gate record `CodeSpecsGateRecord` and the scoped `CodeSpecsExtractSet`. |
| `spec_impact_walk.js` | The impact walk of the `tom_specs` change mode, as in the TypeScript runtime: `specImpactWalk` lists every section of every document root of the model for a specification (a root without a document over an empty one) — section-id chain, class, fill state, value count, CodeSpecs routing — and an empty list of sections as a template `<list>/*`; `specImpactLevel` records how far the project has come from a listing of its spec root; `specImpactDocumentFiles` finds the current documents in that listing; `specImpactWalkMarkdown` writes the table. Pure (no IO). |
| `spec_generation_units.js` | The generation-unit register of a document (SOM §11.2): `specGenerationUnits` reads each unit (`SpecGenerationUnit`: id, kind, mappings per area, the standard emitters it ships — `K_SPEC_STANDARD_EMITTERS`), recognised by `@NoArtifact(generation)` as validation phase 8 recognises it; `specDefaultUnits` is the default destination of an area — the extract fills an entry's `units` from it when no section stores units. |
| `spec_codespecs_gate.js` | The Phase-4 Stage-A gate (`CodeSpecsGate`) — checks A1–A5 of `codespecs_prompt.md` §4 run as one over model, document, catalogue and DocSpecs schema; a check that could not run is reported not run, never passed. |
| `spec_document_yaml.js` | Byte-stable `*.tomspecs.yaml` codec (`SOM §12`): an embedded member written as the YAML list or mapping itself, canonically (SOM §12.3 rule 8; `encode` / `decode` take `{ schemas }`), the heading change ids as the list `changes:` after `units`. |
| `spec_document_markdown.js` | DocSpecs-conform Markdown import/export codec (`SOM §11`): the emitter writes the reading view's form tables, record tables, reference lines and section tables with an anchor in every heading, a value no table cell holds as a `Field:` paragraph (SOM §11.2, §11.4, §11.5), its form and section tables headed `TomSpecField`; the parser reads them, with the field column headed `TomSpecField` or `DocSpecsField` (any case), and the older `Field:` layout; an import accepting rejections keeps each rejected block as a `rejected` div for review (SOM §11.7); a stripped rendition's readable header and styled-div headings are written on request and read back, its appendix not read (SOM §11.1, §11.2); the anchors below a list item are qualified, a `linked` marker follows each markable heading and the generated parts open their sections (SOM §11.2, §11.11, §11.12), all removed on parse; an embedded member is its section's one fenced `yaml` block (SOM §11.3 rule 7) and the heading change ids the heading key `changes="…"` after `codeSpec` and `units`. |
| `spec_document_markdown_linked.js` | The rendition's navigation: qualified anchors below a list item and in a `@SameAs` copy (SOM §11.2), the `linked` marker of each link and the summary rows' `Id` links (SOM §11.11). |
| `spec_document_markdown_generated.js` | The rendition's generated parts (SOM §11.12): the requirement views' tables in `derived` blocks, read back as nothing. |
| `spec_markdown_table.js` | `specMarkdownTableRow` — the table row every Markdown writer of the runtime emits, in the compact style markdownlint asks for (MD060): one space either side of a cell, `\| \|` for an empty one. |
| `spec_document_strip.js` | Stripped renditions (SOM §11.10): `stripNotationText` strips one value, `SpecDocumentStrip.strip` a whole document into a `.readable.md` with its readable header and appendix (`SpecStripOptions`, `SpecReadableHeader`, `SpecStripResult`). |
| `spec_document_merge.js` | The merge back (SOM §11.10): `mergeStrippedValue` merges one edited value onto its original, `SpecStripMerge.merge` an edited `.readable.md` onto its document — pieces put back or placed, conflicts and refused edits reported, a stale original merged three ways from git (`SpecStripMergeResult`, `exitCode`); `{ changes }` writes the merge as release change marks. |
| `docspecs_validator.js` | Schema-free DocSpecs parse, schema loader, and never-fail-fast validator (`SOM §14`), with the nine reading-notation rules (`{ tomSpecs: true }`: scanned per form-field value, unknown kinds and classless divs reported) and the reading view's form tables, list bodies, section tables and styled-div headings (`malformedBlock`, `unknownField`); a stripped rendition's readable header and appendix are skipped. A section type with `format: yaml` and a `content:` block holds embedded YAML, checked by `spec_embedded.js` under the seven `embedded…` rules (`embeddedComments` a warning); `new DocSpecsValidator(schema, { schemas })` takes the `SpecSchemaResolver` its JSON Schemas are found by. |
| `spec_embedded.js` | Embedded sections (SOM §11.3 rule 7, SOM §12.3 rule 8): a member annotated `@ContentType('Embedded', …)` — or a DocSpecs section type with `format: yaml` and a `content:` block (`SpecEmbeddedContent.fromDocSpecs`) — holds a YAML value checked against a JSON Schema. `embedded` / `setEmbedded` / `embeddedEntry` (also `SpecDocument` methods) read, write canonically (`writeEmbeddedYaml`, `embeddedYamlLines`: keys in the schema's order, block style, quoting only where YAML needs it — `isEmbeddedBlockString`, `embeddedDoubleQuoted`) and address (`DEPCH#DEP-3`, `specEmbeddedSectionId`) the value; `findEmbeddedYamlBlock`, `parseEmbeddedYaml`, `checkEmbeddedYaml` / `checkEmbeddedValue` / `checkEmbeddedStored` are the checks DocSpecs makes (`SpecEmbeddedFinding`, `SpecEmbeddedFindingCode`); `SpecEmbeddedBinding` (`SpecDocument.embeddedBinding`) routes every `setContent` of an embedded member through the canonical writing or refuses it (`SpecEmbeddedException`), and `embeddedCanonicalText` keeps a carried-over value canonical. A value is JSON with every mapping a `Map` (a plain object would move integer-like keys to the front). |
| `spec_json_schema.js` | The JSON Schemas of embedded sections: `SpecSchemaResolver` (override folders by `$id`, then the bundled copies; paths relative to `baseDir`, `file:` URIs; never the network), `SpecJsonSchemaChecker` (exactly the keywords the bundled schemas use; others reported unsupported), `SpecSchemaView` (the key order the canonical writing follows; `isProse`, `K_SPEC_PROSE_MEDIA_TYPE`), `specJsonPath`. |
| `spec_bundled_schemas.js` | Generated, not edited: `specBundledJsonSchemas`, the published `change-report`, `dependency-change` and `todo` schemas the runtime resolves by `$id`, byte for byte (`dependency-change` and `todo` 1.0 to 1.4), written by `tom_som_conformance/tool/bundle_embedded_schemas.dart` from `tom_binaries/schemas/`. |
| `release/spec_change_items.js` | The change items of a release as the documents name them (SOM §11.2 `changes`): `CHI-ITEM-<n>` or `<version>:CHI-ITEM-<n>` (`K_CHANGE_ITEM_PATTERN`, `SpecChangeItemRef.parse`), the release version pattern (`K_RELEASE_VERSION_PATTERN`), and `changesProblem` — why a heading's change ids are no list of distinct change items (`changesMalformed`). |
| `release/spec_release.js` | The release document `PRM` read with its Solution Blueprint (`tom_specs_model_rules.md` §2.7): `SpecRelease.read(set)` answers typed views of the release (`SpecReleasePart`, with `takenIn`, `replays` and `owedReplays`), its change set (`SpecChangeItem`, `SpecDefectDetail`), providers, dependency changes (`SpecDependencyChange`, from the embedded `DEPCH` member), synchronization points, impact set and delivery record (`SpecDeliveryRecord`, `SpecDeliveredItem`); every value as written. |
| `release/spec_release_checks.js` | The checks of a release: `releaseChecks(set, { atGate })` (references resolve, categories fit the kind by `K_RELEASE_CATEGORY_TABLE`, a category C feature not blocked, every heading change id names an item of the change set or a qualified taken-in item, a category F item complete at a gate, delivered only when the delivery record's conditions hold) and `releaseLineFindings(releases)` (version and base rules, one release in work per line), as `SpecReleaseFinding`s sorted by code, then path, field, concerns and message. |
| `release/spec_change_marks.js` | The write path of a release in work (SOM §11.9.3 *Release change marks*, SOM §11.2 `changes`): `SpecChangeContext` (the change items, author and time a write is attributed to), `SpecChangeWriter` (values marked against their round original, structure recorded in the heading change ids, `releaseView` / `adopt` for whole operations), `specChangeMode` / `specReleaseOfPrm` (whether a release marks its writes) and `SpecChangeRefusal` (`releasedFolder`, `noActiveChangeItems`, `changeItemInvalid`, `reviewMarkInTheWay`). See *Writing in a release* below. |
| `release/spec_release_folder.js` | A release folder created from its base (`tom_specs_release_cycles.md` §RCY-FLD-CRE, §RCY-FLD-INI): `createReleaseFolder(model, { product, version, kind, line, base, releases, prmName, schemas })` answers a `SpecReleaseFolder` — the base's documents (`SpecReleaseFolderBase`) with their heading change ids stripped, a new `PRM` with its release part (status `planned`) and the base's providers, open dependency changes and open synchronization points — or throws a `SpecReleaseFolderRefusal` (`SpecReleaseFolderRefusalCode`, checked in order); `compareReleaseVersions` (semver precedence) and `releaseVersionBump` (`major` / `minor` / `patch`). Pure: the file IO is the caller's. |
| `release/spec_version_compare.js` | Two versions of one document compared value by value (`tom_specs_release_cycles.md` §RCY-MRK-RND): `compareSpecVersions(from, to, { model, view, schemas })` answers a `SpecVersionComparison` (`changes`, `renamed`) of `SpecVersionChange`s — `kind` (`SpecVersionChangeKind`: `added`, `removed`, `changed`), `what` (`SpecVersionValueKind`: `content`, `formField`, `headline`, `codeSpec`, `units`, `item`, `itemId`, `order`), `path`, `fromPath`, `field`, `section`, `sectionId`, the texts as written and, for an embedded value, its `SpecEmbeddedChange`s by item key (`diffEmbeddedValues`, `embeddedValuesEqual`). List items match by section id; values are read through a `SpecCompareView` (`release`: release marks accepted, review marks and annotation blocks gone; `raw`), `specCompareViewText`, `specRoundOriginalText` (every mark rejected); `specListItemSectionId` (a list item's stored or positional section id). |
| `release/spec_round_end.js` | The end of a review round (`tom_specs_release_cycles.md` §RCY-MRK-RND; `tom_specs_change_report.md`): `roundEnd(model, { prm, from, to, round, step, fromCommit, toCommit, reportOnly, schemas })` answers a `SpecRoundEnd` — the `SpecRoundChange`s with their change items and attribution (`unattributed`), the `SpecRoundSection`s as they stood and stand, the report (DocSpecs `change-report/1.0`, `K_CHANGE_REPORT_DOC_SPEC`, with its embedded YAML section, `K_CHANGE_REPORT_SCHEMA_ID`, `K_CHANGE_REPORT_MEDIA_TYPE`) and the documents with their release change marks removed (`cleaned`, `removed` as `SpecRemovedMarks`) — or throws a `SpecRoundEndRefusal` (`SpecRoundEndRefusalCode`: `prmInvalid`, `notInWork`, `fromDocuments`, `toDocuments`); `baseToReleaseReport(model, { base, release, product, version, kind, baseVersion, schemas })` answers the base-to-release report of a release (`kind: base-to-release` of `change-report/1.0`) as a `SpecRoundEnd` — the release's documents compared with its base's (an initial development against an empty base), each value change attributed to its release change marks and its section's heading change ids, unattributed when it has none (never in the initial development) — or throws a `SpecRoundEndRefusal` (`fromDocuments` for the base, `toDocuments` for the release); `specRoundEndRelease`; `specSectionChain` (a section's section-id chain as a round report names it). Pure: reading the documents at the round start and writing the files are the caller's. |
| `release/spec_section_history.js` | One section's history through a release (`tom_specs_release_cycles.md` §RCY-MRK-RND): `SpecChangeReport.read(markdown, name, { schemas })` reads a round change report (its embedded section checked against `change-report/1.0`, its `SpecChangeReportSection`s as they stood and stand); `sectionHistory(reports, { section, chain, document })` follows the section through one release's round reports by path and section-id chain and answers a `SpecSectionHistory` — its `SpecSectionRound`s and the history document (the section at the release's base with every change of the release marked, then round by round) — or throws a `SpecSectionHistoryRefusal` (`SpecSectionHistoryRefusalCode`: `reportInvalid`, `notRound`, `mixedReleases`). Pure: finding and ordering the reports and writing the file are the caller's. |
| `release/spec_release_report.js` | A release's change report (BP-9, `tom_specs_release_cycles.md` §RCY-MRK-REP): `releaseReport(model, { rounds, base, release, product, version, kind, baseVersion, artefacts, schemas })` reads the round reports (`[name, text]`, in the order given; a report of another kind refused `notRound`, one that does not read `reportInvalid`) and names them `rounds/<nn>_<round>.change-report.md`, builds the base-to-release report (`baseToReleaseReport`; `base` null is an initial development) and the semantic diff from the base, checks that every change from the base is covered by a round report of the same document, path and field (else a `SpecEscapedChange`, `escapedChange`; an initial development is not checked), and writes the index (DocSpecs `change-report/1.1`, `K_RELEASE_REPORT_INDEX_DOC_SPEC`, `Kind: release`) with part two's coverage (`SpecReleaseArtefactPart`); it answers a `SpecReleaseReport` or throws a `SpecSectionHistoryRefusal` or a `SpecRoundEndRefusal`. Pure: finding and ordering the reports, reading the base, writing the folder and the generated artefacts are the caller's (`tomspecs :spec-release-report`). |
| `release/spec_change_set.js` | The change set of a release written (`tom_specs_release_cycles.md` §RCY-MOD, the planning of a release): `applyChangeSetOps(model, prm, ops, { blueprint })` applies `SpecChangeSetOp`s (`SpecChangeSetOp.fromJson`, `toJson`) to the `PRM`'s change set in order and all or nothing — `add` (the next `CHI-ITEM-<n>` after the highest id, the category as a letter A to F (`K_CHANGE_CATEGORY_LETTERS`) or its model name, the source (`K_CHANGE_SOURCES`), the links sorted into `features`, `requirements` and `stages` by prefix (`K_CHANGE_LINK_FIELDS`), `proposed` unless `taken`), `take` (a `proposed` item), `remove` (a `proposed` or `taken` item, `K_REMOVABLE_ITEM_STATUSES`; its id may be given again), `drop` and `move` (from `specified` on, the reason kept; a move writes `to <version>: <reason>`). It answers a `SpecChangeSetResult`: every operation's `SpecChangeSetOpResult` (its item, status, the confirm flags `fixSized` for an A item of a patch and `urgent` for an item of an emergency, or its refusal, `SpecChangeSetRefusalCode`: `invalidOp`, `releaseClosed`, `initialDevelopment`, `kindRefusesCategory`, `featureBlocked`, `todoInSet`, `wrongStatus`, `unknownItem`, `unknownLink`), the new `PRM` only when every operation was applied, and `featureCheck` (`run` with the Blueprint, else `notRun`). A document without a release throws a `SpecChangeSetError` (`prmInvalid`), operations or not. The input document is never changed; no change marks or heading change ids are written. |
| `release/spec_three_way_merge.js` | The three-way merge of two versions of a specification document against their common base (`tom_specs_release_cycles.md` §RCY-PAR-TAK): `mergeThreeWay(base, ours, theirs, { model, oursLabel, theirsLabel, path, view, conflictKeepsOurs, mergeChangeIds })` merges per section and per value on the team review merge's engine — list items matched by section id and added, removed or moved (within a list or to another parent), values taken from the side that changed them, embedded values merged as data by item key, heading change ids as sets, marks kept as written — and writes every conflict as an `X-<n>` block numbered after the highest of ours (`Conflicting changes`, `Value changed`, `Item removed`, `Item moved`, `Headline changed`), decided and applied as a review round's are; `path` takes their changes at or below it only; `view` reads every text through a normalizer when the three are compared (written as each side holds it; a paragraph merge decides on the view and writes the raw paragraphs when their counts align, else the whole value; embedded values are parsed from the view), `conflictKeepsOurs` keeps ours (raw) beside a block instead of the base's, and `mergeChangeIds: false` keeps our heading change ids. It answers a `SpecThreeWayResult` (the merged document, `clean`, and the `SpecThreeWayReport`: `merged`, `conflicts` (`SpecThreeWayConflict`), `added`, `removed`, `moved` (`SpecThreeWayChange`)). `splitIntoFragments(model, merged, fragments)` cuts a merged document assembled from fragments back into them, every value to the fragment holding it or its nearest ancestor. No input is changed. |
| `release/spec_take_in.js` | A take-in (`tom_specs_release_cycles.md` §RCY-PAR-TAK): `takeIn(model, { release, from, base, date, others, impact, phase, author, at, schemas })` takes the released release `from` (a `SpecTakeInSide`: its documents by name, one per root, and its `PRM`) into the release in work `release` against their common `base` — every document merged three-way with the release's own change marks accepted for the comparison and kept, a value both changed differently keeping the release's beside an `X-<n>` block; every taken-in change written as release change marks naming the qualified items of its section's heading change ids in `from` (`1.0.2:CHI-ITEM-1`; an item already qualified by a third release kept), those items added to the heading change ids; `{version, date}` recorded in the `PRM`'s `takenIn` (`TAKREL-TAKE-<n>`, headline `<Kind> <version> taken in`); the document-set checks (`syncReport`) over the merged set; and every taken-in path set against the impact set (`written`, `reliedOn`). It answers a `SpecTakeInResult` (documents, `prm`, `changed`, `merges`, `marks` (`SpecTakeInMark`), `checks`, `changedPaths`, `overlaps` (`SpecTakeInOverlap`), `conflictCount`; `alreadyTakenIn` for a version taken in before) or throws a `SpecTakeInRefusal` (`SpecTakeInRefusalCode`: `noBase`, `pastPhase3`, `notReleased`, `wrongDirection`, `baseMismatch`, `prmInvalid`). `takeInFlowsForward(from, into)` is the forward-only rule (a patch or emergency into the minor of its major, an emergency into the patch of its line, an earlier major's line into a major). |
| `release/spec_replay.js` | A replay (`tom_specs_release_cycles.md` §RCY-PAR-REP): `replay(model, { items, onto, version, line, select, releases, prmName, schemas })` sets up the released release `items` (its `PRM`) as a new patch release on the released release `onto` (a `SpecReleaseFolderBase`) — the folder `createReleaseFolder` creates from `onto` (kind `patch`, its line unless `line`), one change item per item of `items` it did not drop or move (or per `select` item) with title, category and links copied, `replaces: <version>:CHI-ITEM-<n>`, status `proposed` and no todo, and the version in its `replays` — answering a `SpecReplayResult` (`folder`, `replayed`, `items` as `SpecReplayedItem`s). `oweReplay(model, { release, items, date })` records in a release in work that it owes that replay (`owedReplays`, `OWEREP-OWED-<n>`; `alreadyOwed` for a version owed already) and answers a `SpecOweReplayResult`; `owedReplayStates(release, product)` settles each owed replay by the `replays` of the product's release documents (`SpecOwedReplayState`). It throws a `SpecReplayRefusal` (`SpecReplayRefusalCode`: `prmInvalid`, `notReleased`, `productMismatch`, `alreadyTakenIn`, `wrongDirection`, `unknownItem`, `nothingToReplay`, `kindRefusesCategory`, `notInWork`); the release folder's `SpecReleaseFolderRefusal`s pass through. |
| `release/spec_sync_check.js` | The cross-product check over shared sections (`tom_specs_release_cycles.md` §RCY-SYN-CHK, `tom_specs_model_rules.md` §9.7.1): `sharedSectionsOf(set)` reads the shared sections register as `SpecSharedSection`s; `resolveSharedSection(set, path)` finds the section a register path names, a list item by position or by section id; `syncCheck(ours, partner, { partnerProduct, agreed, only })` over two `SpecSyncSide`s and the agreed versions (`SpecSyncAgreed`) pairs each of our entries with the partner's (paths crossed, one provider and one consumer), compares the copies value by value (`sharedSectionValues`: list items by stored section id, derived places left out) and answers a `SpecSyncResult` — per section a `SpecSyncSectionResult` with its `SpecSyncVerdict` (`equal`, `changedHere`, `changedThere`, `conflict`, `oneSided`, `notComparable`, `partnerUnavailable`), its differences (`SpecSyncDiffEntry`), the places not comparable and both copies' heading change ids. `sectionExtract(model, document, path)` answers the section with the entries it references, one level (`SpecSectionExtract`). |
| `release/spec_dep_check.js` | The dependency double check (`tom_specs_release_cycles.md`, the dependency changes; `tomspecs :spec-dep-check`): `checkDependencies(release, { todos, unreadable, otherReleases, excusedEntries, gate, prmFile, integrationAt })` compares the `PRM`'s dependency changes and change items (a `SpecRelease`) with a todo snapshot (`SpecDepTodo`, its `processes` as `SpecDepTodoProcess`, `SpecDepTodo.fromJson`) and answers a `SpecDepCheckResult` of `SpecDepCheckFinding`s (`SpecDepCheckCode`: `depNotFiled`, `depOrphanTodo`, `depStateMismatch`, `depBodyDrift` with its side, `depAddedTodo`, `depNotAvailable`, `depUnneeded`, `depMissing`, `depRefDeleted`, `ciNoTodo`, `ciTodoNotInSet`, `ciStateMismatch`, `ciTwoTodos`, `todoFileUnreadable`); `phaseAfterGate(gate)` the phase a gate leads to; `K_DEP_FRAGMENT_MEDIA_TYPE`, `K_DEP_AGREED_FLOW_STATUSES`, `K_OPEN_TODO_STATUSES`. Pure: reading the todo files is the caller's. |
| `release/spec_consolidate.js` | The consolidation of a major (`tom_specs_release_cycles.md` §RCY-PRM-DLV, §RCY-MAJ): `consolidate(releases)` reads the released releases' delivery records and answers a `SpecConsolidation` — per feature, requirement and stage a `SpecConsolidatedEntry` (`deliveredBy`, `deliveredIn`, `switchedOffIn`, `planned`), per change item at its original release a `SpecConsolidatedItem` (status, `deliveredIn`, `lines` by `releaseMinorLine`, `replayedBy`, `replaces`), `SpecNotDelivered`, the open dependency changes of the newest released release, and `SpecConsolidationFinding`s (`SpecConsolidationFindingCode`: `deliveredWithoutRelease`, `deliveredTwice`, `notReleased`, `baseMissing`). `releaseRegistryIds` (in `release/spec_release_checks.js`) answers the ids each registry's entries declare. |
| `release/spec_major_baseline.js` | The history reset at a major and the clarification merge (`tom_specs_release_cycles.md` §RCY-MAJ, §RCY-DEF-MRG): `majorBaseline(model, {documents, release, previous, reachable, deliveryRecord, date, author})` writes the baseline entry `RVENT-REVS-BASELINE-<major>` into each document's revision history and drops the previous major's entries once `reachable` confirms each at the tag (`SpecMajorBaseline`, `SpecBaselineDocument`, `SpecDroppedRevision`, `SpecBaselineStatus`; `SpecMajorBaselineRefusal`: `releaseReleased`, `notMajor`, `previousNotReleased`, `previousNoTag`, `unreachableRevision`); `clarificationWorklist`, `testMappingsOfBacklinks` and `checkClarifications` (`SpecClarificationWorklist`, `SpecClarificationItem`, `SpecClarification`, `SpecClarificationCheck`, `SpecClarificationOutcome`, `SpecClarificationFinding`: `clarificationTestUnmapped`, `clarificationNotFolded`). |
| `release/spec_release_views.js` | Release views and traces: `releaseViewFeatures` and `releaseView` (the documents filtered by the features a release delivers; `SpecReleaseView`, `SpecReleaseViewItem`, `SpecReleaseViewState`, `SpecReleaseViewLater`), `releaseNotes` (`SpecReleaseNotes`, `SpecReleaseNoteItem`, `SpecReleaseNoteDocument`), `specTrace` (`SpecTrace`, `SpecTraceSection`, `SpecTraceRoute`, `SpecTraceExtractEntry`, `SpecTraceRun`, `SpecTraceState`; the strip `K_TRACE_STRIP_COLUMNS`). `codeSpecsIrDocument` (in `release/spec_impact_set.js`) names an area's IR document. |
| `release/spec_defect_tools.js` | The defect tools' document side (`tom_specs_release_cycles.md` §RCY-DEF-CLA): `specCriteria(documents)` answers every criterion and example of a document set as a `SpecCriterion` (document, path, section id, kind — `criterion`, `example`, `testCase`, `scenario` —, the item it belongs to and its id, `origin`; `isClarification` when it has one), over the lists `K_CRITERION_LISTS` names (`FACRIT`, `FAEXM`, `ACE`, `RQTSC`, `RULEXM`, `INTESC`). Joining them with tests is `tomspecs :spec-derivation-check` and `:spec-suite-check`. |
| `release/spec_diff.js` | The semantic diff of two specification versions (RC-T1, `tom_specs_release_cycles.md`): `specDiff(model, { from, to, fromLabel, toLabel, marks, path, schemas })` assembles each side's fragments into a document set, matches the documents by root, reads each side's inline marks as `marks` says (`SpecDiffMarks`: `accept`, `reject`, `keep`) and compares each pair with `compareSpecVersions`; it answers a `SpecDiff` — per `SpecDiffDocument` its `SpecDiffChange`s by path (`SpecDiffChangeKind`: `added`, `removed`, `moved` — list items matched by section id, an item moved to another list keeping its stored section id — and `changed`), each with its old and new value, the word diff of a changed text, embedded values by entry (`#<key><pointer>`) and its section's heading change ids, and the `counts` — or throws a `SpecDiffRefusal` (`SpecDiffRefusalCode`: `fromDocuments`, `toDocuments`); `specDiffMarkdown(diff)` writes the report. Pure: reading files, folders and git versions is the caller's. |
| `release/spec_impact_set.js` | The impact set of a release's change set (RC-T4, `tom_specs_release_cycles.md` §RCY-PTH-P0): `SpecImpactVerdicts.read(yaml)` reads the change analyst's verdicts (`impact/verdicts.yaml`: the change items judged and per path a `SpecImpactVerdict` — `affected`, `needed`, `unaffected` (`SpecImpactVerdictKind`) — for the change items it names, applying to the subtree below it unless a deeper path overrides it); `readImpactTestsMap(yaml)` reads the Phase 5 test mapping (`SpecImpactTestMapping`); both throw a `SpecImpactSetRefusal` (`SpecImpactSetRefusalCode`: `verdictsInvalid`, `testsMapInvalid`). `impactSet({ walk, verdicts, catalog, extracts, backlinks, tests, product, version })` answers a `SpecImpactSet`: the `SpecImpactFinding`s (`SpecImpactFindingCode`: `missingVerdict` — the topmost row only —, `unknownPath`, `invalidVerdict`, `unknownChangeItem`, `duplicateVerdict`, `noChangeItems`), or the set (`K_IMPACT_SET_FORMAT` `impact-set`, `K_IMPACT_SET_FORMAT_VERSION`): the rows written and relied on, the CodeSpecs areas they route to with their IR documents, the mapped tests, the code citing them (a `codespecs-backlinks` index), per change item (`byChangeItem`, a `Map`) and the notes on what was not given; `impactEvaluationMarkdown(verdicts, set, { product, version })` writes the generated part of `impact/evaluation.md` (the verdicts, per change item, the size measure); the set carries the size measure (`measure`: the subtrees written, one per `affected` verdict, the sections and documents written, the new documents). Pure: reading the walk, the files and writing them is the caller's (`tomspecs :spec-impact-set`). |
| `release/spec_dep_update.js` | The dependency update (`tom_specs_release_cycles.md` §RCY-DEP-UPD; `tomspecs :spec-dep-update`): `planDependencyUpdate(release, { todos, ownerQuest, prmSource, interfaceBodies, providerReleases, phaseDates, unreadable, otherReleases, excusedEntries, gate, integrationAt })` over a `SpecRelease` and a todo snapshot (`SpecDepTodo`, with its `due`) answers a `SpecDepUpdateResult`: the plan `SpecDepUpdatePlan` (`dependency-update-plan/1.0`: `create`, `update`, `place`, `proposals` of a `SpecDepProposalKind`, `messages`, `derived`, `prmWrites`, `check`) and the dependency changes as they are to be written, put into the `PRM` by `writeTo(prm, model)` (`setEmbedded`, no change marks); `applyDependencyUpdate(release, applied, options)` first writes the extension's record of what it created (`dependency-update-applied`); a `SpecDepUpdateRefusal` (`embeddedParse`, `embeddedSchema`, `appliedInvalid`) writes nothing; `depUpdateIdStem`, `K_DEP_UPDATE_PLAN_FORMAT`, `K_DEP_UPDATE_PLAN_VERSION`, `K_DEP_UPDATE_PLAN_SCHEMA_ID`, `K_DEP_UPDATE_APPLIED_FORMAT`, `K_DEP_TRACKING_FLOW`, `K_DEP_UPDATE_ON_EVENT`, `K_DEP_ENTRY_STATES`, `K_DEP_AGREED_STATES`, `K_DEP_REFUSED_FLOW_STATUSES`, `K_DEP_NEGOTIATION_OUTCOMES`. The round end and the release report read `specPlanningWrites` from here — which changes of the dependency changes (`K_DEP_CHANGES_MEDIA_TYPE`) are planning writes at `K_DEP_PLANNING_PLACES`, never a change of the specification. Pure: reading and writing the todo files is the caller's. |
| `release/spec_candidates_sync.js` | The candidates sync (`tom_specs_release_cycles.md` §RCY-CAN-PRO; `tomspecs :spec-candidates-sync`): `planCandidatesSync(blueprint, model, { quest, product, blueprintSource, releases, todos })` over the Solution Blueprint, the product's releases (`SpecRelease`; only released ones count, one in work takes the features in its scope) and a todo snapshot (`SpecDepTodo`) answers the plan `SpecCandidatesSyncPlan` (`candidates-sync-plan/1.0`: `ensureGroups`, `create`, `update`, `move`, `cancel`, `findings`, `releases`, `candidatesGroup`, `idStem`; `isEmpty`, `toJson()`) that keeps the product's candidates group level with the deferred features and the stage plan's undelivered features; `candidatesSyncIdStem`, `candidatesFileOf`, `K_CANDIDATES_SYNC_PLAN_FORMAT`, `K_CANDIDATES_SYNC_PLAN_VERSION`, `K_CANDIDATES_SYNC_PLAN_SCHEMA_ID`, `K_CANDIDATE_FLOW`, `K_CANDIDATE_FLOW_ACCEPTED`, `K_CANDIDATE_CATEGORY_FEATURE`, `K_CANDIDATE_CLOSED_STATUSES`. Pure: reading and writing the todo files is the caller's. |
| `som_facade.js` | Editing-facade base types (`SomNode`, `SomScalar`, `SomList`) for the generated `tom_som_javascript_v0`. |
| `spec_place.js` | The place and filter grammar of the links between places (`tom_specs_model_rules.md` §9.7): `SpecPlace` (parsed, resolved under an anchor to the path its value is stored at), `SpecPlaceFilter` (`<SECTIONID>.<field>=<value>`, `\|` alternatives, read by `countOf` too), the `@SameAs` bindings and section positions. The typed link readers themselves (`SpecSync`, `SpecSummaryOf`, `SpecDerivation`, `SpecInverseOf`, `SpecExtractsLinks`, `SpecSameAs`) are in `spec_model.js`. |
| `spec_links_validator.js` | `validateLinks` — the link checks of one document: derived copies, rows, lookups and lists in step, inverses named back, ids named in a text with their rows, summaries against their details, `@SameAs` copies against their holders, pending changes. A lookup with `newest` (`SpecDerivation.newest`) reads the matching row holding the highest version by `specCompareVersions` (a tie: the later row), so several matching rows are no `derivedLookupMiss`, and the places it derives are listed in `historyPlaces`. |
| `spec_document_set.js` | The documents of one specification as a set (`SpecDocumentSet`, from documents, fragments or files), `syncReport` (every shared fact compared across the documents that hold it, `SpecSyncReport` with its findings, codes and resolutions) and `renameId` (an id renamed in every document, with every link naming it; `{ changes }` in a release in work). |
| `spec_derive_fields.js` | `deriveFields` — the derived places of one document written in three steps (link ends and rows; derived values, repeats and `@SameAs` copies; counts, products and ranks), plain or as marked changes, on a copy with `dryRun`, or in a release in work (`{ changes }`) as release change marks; it ends with each `@SameAs` copy's lists in their holder's order and every list numbered positionally (`SpecDeriveResult.renamed` maps the old item paths). |
| `spec_backfill.js` | `backfill` — the Phase 3 documents' accepted end state carried into the Blueprint, plain, with what it leaves and why (`SpecBackfillResult`, `SpecBackfillLeft`); a set still under review is refused (`setHasMarks`); `{ changes }` writes it as release change marks. Its lists end numbered positionally, so the Blueprint reads back from its YAML as itself. |
| `spec_list_order.js` | The positional numbering of a document's lists that `deriveFields` and `backfill` end with (`specRenumberLists`, `specRenamedPath`, `specItemId`); not exported. |
| `spec_prefill.js` | `prefill` — a Phase 3 document started from the Blueprint's shared sections, every pair filled once, then its derived places (`SpecPrefillResult`); `{ changes }` writes into an existing document as release change marks. |
| `spec_review_annotations.js` | Review annotations (SOM §11.9): comments, questions and their answers (team and individual), inline marks (`SpecReviewAnnotations`: insert, answer, decide, comment on a change, assign comment ids, strip, validate), conflict blocks, change times and attribution; `formatCommentBlock` / `formatQuestionBlock` / `formatConflictBlock`. Release change marks (a mark followed by its change-item token `{#CHI-ITEM-3}`, SOM §11.9.3) are listed with their `changeItems`, validated and never decided in a review (accept all / reject all report them as `skipped`, `SpecMarkSkip`; an explicit decision is refused); with a `changeWriter` an accepted proposal becomes a release change mark; `changeMarkText` is the text level of the release write path, `acceptReleaseChangesText` / `rejectReleaseChangesText` / `releaseCleanText` / `hasReleaseChangeMarks` read a value as the release has it, `formatChangeToken` / `changeTokenProblem` write and check the token. |
| `spec_review_merge.js` | Team review (SOM §11.9.8): `mergeReviews` merges the returned copies of a round into one document with votes, individual answers and conflict blocks (`SpecReviewMergeResult`, `SpecReviewMergeReport`). |
| `spec_answers.js` | A review round's answers (SOM §11.9.7): `extractAnswers` collects the answered questions and comments with their section-id chain and line, `renderAnswers` writes `answers.md`. |
| `spec_document_assembly.js` | Fragments of one document assembled into one (`assembleSpecDocuments`, `SpecDocumentAssembly`), refusing overlapping values (`SpecAssemblyOverlap`). |
| `spec_meta.js` | The metadata tree types (`SomMetaTree`, `SomMetaNode`, `SomMetaKind`, …) the YAML codec and the facade navigate by. |
| `spec_meta_bridge.js` | `buildSomMetaTree` — the metadata tree of a model, for one root or all. |
| `spec_meta_diff.js` | `somMetaNodeDiff` — the first difference between two metadata trees, or `null` (form fields compared with their `code` and `multiParagraph` flags and their `deprecated` reason). |
| `spec_notation.js` | The reading notation's scanner (DocSpecs Reading Notation): `scanNotation` returns a value's divs, spans and citations (`NotationElement`, UTF-16 ranges) and the notation's findings (`NotationFinding`, `NotationFindingCode`, `notationSeverity`), which the DocSpecs validator reports as rules. |
| `spec_section_id.js` | List-item section ids: `generateListItemSectionId`, `encodeTwoLetterDate`, `effectiveListItemSectionId`, `K_SECTION_ID_SLOT`, `SpecSectionIdCollision`. |
| `spec_serialization_order.js` | `SpecSerializationOrder` — the model's member order, which every codec writes in. |
| `spec_schema_validation.js` | `validateSpecDocument` — the DocSpecs schema tier over a document's Markdown rendition. |
| `yaml.js` | The YAML reader the codec uses (`parse`, `parseMap`, the typed reading of the review pass), `YamlFloat` / `formatYamlFloat`, the review pass's float form, and the full YAML 1.2 reader of embedded sections (`parseYamlNode`: nodes with their place in the text, flow collections, anchors and aliases; `YamlSyntaxError` with its line). |

### Call style

The surface is the TypeScript runtime's, name for name; `index.js` also carries
the TypeScript spellings `K_CODE_SPECS_*` / `K_CODE_SPEC_KIND_ANNOTATION` beside
`K_CODESPECS_*` / `K_CODESPEC_KIND_ANNOTATION`. Where TypeScript takes
**positional optional parameters**, JavaScript takes **one options object**:

| TypeScript | JavaScript |
| --- | --- |
| `editor.addListItem(listPath, sectionId, month, day)` | `editor.addListItem(listPath, { sectionId, month, day })` |
| `creator.add(parentPath, childSegment, itemId, month, day)` | `creator.add(parentPath, childSegment, { itemId, month, day })` |
| `SomTextPattern.compile(source, caseInsensitive)` | `SomTextPattern.compile(source, { caseInsensitive })` |
| `SomTextPattern.literal(text, caseInsensitive)` | `SomTextPattern.literal(text, { caseInsensitive })` |
| `parse(text, typed)` (`yaml`) | `parse(text, { typed })` |

Every other call has the TypeScript signature.

## Quick start

```javascript
const { SpecDocument } = require('tom_som_javascript_runtime');

// A sparse document keyed by section path.
const doc = new SpecDocument();
doc.setContent('SBP/content', 'A unifying order platform.');
console.log(doc.content('SBP/content'));
// A unifying order platform.
```

## Usage

### The generic path

Load the exported class graph, then resolve paths against it — no generated
classes involved:

```javascript
const {
  SpecModel,
  SpecReflection,
  validateDocument,
} = require('tom_som_javascript_runtime');

const model = SpecModel.fromJson(JSON.parse(metaJson));
const reflection = new SpecReflection(model);

console.log(reflection.resolve('SBP/content') !== null);
// true
console.log(validateDocument(model, doc).length === 0);
// true
```

Typically you drive the runtime through the generated typed facade rather than
by raw section paths.

### Writing in a release

Once a release is in work, every change a writer makes to its documents is a
release change mark naming the change items it serves (SOM §11.9.3, *Release
change marks*), and the section the changed value belongs to — not its
parents — collects the items in its heading change ids (SOM §11.2
`changes`). `SpecChangeWriter` is the one write path:

```javascript
const {
  SpecChangeContext,
  SpecChangeWriter,
  specReleaseOfPrm,
} = require('tom_som_javascript_runtime');

const writer = SpecChangeWriter.forRelease(
  doc,
  specReleaseOfPrm(model, prm),
  new SpecChangeContext(['CHI-ITEM-3'], { author: 'agent_spec_author' }),
  { model },
); // null: the release writes plain
if (writer !== null) writer.setContent('SBP/SCOPE', 'Sessions expire after 15 minutes.');
// Sessions expire after {~~ 30 ~> 15 ~~}{@agent_spec_author …}{#CHI-ITEM-3} minutes.
```

- **When it marks** (`specChangeMode`): a release `inWork`, its kind not
  `initial`, with a change set. The initial development, a planned release
  and one without a change set write plain (`forRelease` answers null); a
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
  (`releaseView`: its release change marks accepted) and hand the result to
  `adopt`, which writes it as release change marks (all or nothing).
  `deriveFields`, `backfill`, `prefill` and `renameId` take `{ changes }` (a
  `SpecChangeContext`) and do this; `SpecEditor` (`{ changes }`),
  `SpecReviewAnnotations` (`{ changeWriter }`) and `SpecStripMerge.merge`
  (`{ changes }`) write through the same writer.

A release change mark is never decided in a review (accept all and reject all
report it as skipped, `changeMark`; an explicit decision is refused). With a
`changeWriter`, `decideMarks`, `acceptAllMarks` and `removeAllAnnotations`
write an accepted proposal as a release change mark; `removeAllAnnotations`
keeps the release change marks and refuses a conflict block.

### Zero external dependencies

The build host carries only Node.js — no npm packages (no js-yaml). JSON parsing
uses the native `JSON.parse`/`JSON.stringify`; YAML uses a **hand-rolled,
dependency-free** parser (`yaml.js`, the constrained docspecs subset, ported from
the Java runtime's `Yaml.java`, beside a full YAML 1.2 reader for embedded
sections, ported from the TypeScript runtime's `yaml.ts`).

### Building and running the tests

Correctness is defined by the shared, language-agnostic conformance corpus in
[`tom_som_conformance/corpus`](../tom_som_conformance), generated from the Dart
reference. This port is validated against the exact same goldens every other port
uses (`SOM §19`):

```bash
node tests/conformance_runner.js   # → "OK: N checks passed"
node --test                        # the thin node:test wrapper
testkit :test                      # conformance + the per-module suites
```

The runner asserts byte-for-byte equality of the YAML and Markdown encodings, the
document round-trips, the Markdown→memory landing, and the reflection /
validation / operations behaviour (exit 0 on success). It also replays the
section-automation tables: the link readers, `validateLinks`, the document set
(`syncReport`, `renameId`), `deriveFields`, `backfill`, `prefill`, the
rendition's navigation and generated parts (`link_rendition_cases.json`) and the
typed inline marks (`typedCases`) — over the fixture model `corpus/links.meta.json`
and, for the cases naming it, the real model of `tom_som_dart_v0/meta/`. It
replays every case of `embedded_cases.json` (`tests/embedded_case_runner.js`),
of `release_check_cases.json` (`tests/release_case_runner.js`) and of
`release_mark_cases.json` and `change_write_cases.json`
(`tests/change_mark_case_runner.js`), each writing its outcome log to
`tom_som_conformance/golden/<area>/javascript.log` (`embedded`, `release`,
`release_marks`, `change_write`; `UPDATE_EMBEDDED=1`, `UPDATE_RELEASE=1`,
`UPDATE_CHANGE_MARKS=1` rewrite them) and checking it byte for byte against
the committed file and against `dart.log`. The release tools' tables are
replayed the same way, each by its `tests/<table>_case_runner.js` into
`golden/<table>/javascript.log` (`UPDATE_<TABLE>=1` rewrites it):
`diff_cases.json`, `three_way_merge_cases.json`, `round_end_cases.json`,
`section_history_cases.json`, `take_in_cases.json`,
`release_folder_cases.json`, `impact_set_cases.json`,
`release_report_cases.json`, `change_set_cases.json`, `replay_cases.json`,
`sync_check_cases.json`, `dep_check_cases.json`, `dep_update_cases.json`,
`candidates_sync_cases.json`, `consolidate_cases.json`,
`major_baseline_cases.json`, `clarification_cases.json`,
`release_views_cases.json` and `defect_criteria_cases.json`. The conformance suite is a
plain-Node `main()` (`tests/conformance_runner.js`), with a thin `node --test`
wrapper (`tests/conformance.test.js`).

## Architecture

```text
        typed path                          generic path
  tom_som_javascript_v0     ─────▶   SomNode / SomScalar / SomList
            │                                   │
            └───────────────┬───────────────────┘
                            ▼
                      SpecDocument         sparse, path-keyed value stores
                            │
        ┌───────────────────┼────────────────────┐
        ▼                   ▼                    ▼
  SpecReflection       SpecEditor          spec_document_yaml.js
  SpecQueryEngine      validateDocument    spec_document_markdown.js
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
| `SomNode` / `SomScalar` / `SomList` | The editing-facade base types the generated `tom_som_javascript_v0` classes extend. |

## Ecosystem

```text
  tom_specs_model ──▶ tom_specs_clitool ──tomspecs :som-generate──▶ tom_som_javascript_v0
   (the model)          (the generator)                     (typed facade)
                                                                  │ depends on
                                                                  ▼
                                                  tom_som_javascript_runtime  ← this package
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
| [som_toolchains.md](../tom_specs_model/doc/som_toolchains.md) | This language plane's build and verify toolchain, and the reference host. |
| [tom_specs_model_meta_schema.md](../tom_specs_model/doc/tom_specs_model_meta_schema.md) | The on-disk schema of `meta/spec_model.meta.json`, which `SpecModel` loads. |

**This package** — its own guides:

| Guide | Covers |
| --- | --- |
| [readme_howtointegrate.md](readme_howtointegrate.md) | Every dependency route and how to pin the version. |

**Siblings** — packages you will reach for next:

| Package | What it is |
| --- | --- |
| [tom_som_javascript_v0](../tom_som_javascript_v0) | The generated typed facade over this runtime — the normal path. |
| [tom_som_dart_runtime](../tom_som_dart_runtime) | The Dart reference this port transcribes. |
| [tom_som_conformance](../tom_som_conformance) | The shared corpus and the cross-language drivers that run every port against it. |

## Status

Version **1.31.1**, tracking the TomSpecs model version. Requires Node.js ≥ 18
(verified with Node 22.x).
`testkit :test` runs its suites and the conformance runner against the shared
corpus; the counts are in its output, not here.
