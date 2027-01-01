# tom_som_dart_runtime — generic Dart SOM runtime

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

TomSpecs Specification Object Model — generic Dart runtime. The
language-independent, hand-written runtime shared by every generated typed
`tom_som_dart_v0` facade and the TomSpecs editor: the path-keyed in-memory
document representation, the meta-model ("reflection") classes that load the
exported spec-model meta-data, and the document validator. Pure Dart, no Flutter
dependency.

## Where this fits

TomSpecs specifications are documents with a *typed shape*: a spec model
describes which sections exist, what each may contain and how it serializes. The
SOM makes that model usable from nine languages, and each language is a **pair**
— a hand-written runtime (this package) holding everything that is the same
everywhere, and a generated `tom_som_<lang>_v0` facade holding the typed classes
for one model version. Without the split, every regeneration would rewrite the
document store, the codecs and the validator, and nine independent
reimplementations would drift; with it, the generator emits only what actually
changes when the model changes.

This package is additionally the **reference** for the other eight runtimes:
everything they mirror, they mirror from here (`SOM §9`), and the shared
conformance corpus in [`tom_som_conformance`](../tom_som_conformance) is computed
from this runtime rather than hand-written. It is also the shared layer beneath
both TomSpecs Flutter apps — the editor (`tom_specs_editor`) and the model
reviewer (`tom_specs_reviewer`) — so **a reader for the spec model belongs here
rather than in either app**: an accessor added here is inherited by both, whereas
one added in an app has to be duplicated to reach the other.

## Overview

A SOM document is **sparse and path-keyed**: values live in three stores
(content, form fields, list sequences) under the globally-unique section-ID path
they belong to, and an absent key means "no value" rather than an empty one.
`SpecDocument` is that store. Everything else in the package is a layer over it:

- **the meta-model** — `SpecModel` loads the exported class graph
  (`meta/spec_model.meta.json`), and `SpecReflection` resolves a path against it
  without touching values, which is what makes generic navigation possible;
- **the codecs** — byte-stable `*.tomspecs.yaml` and DocSpecs-conform Markdown,
  both driven by the meta-model so a new model version needs no codec change;
- **the editing and validation tiers** — `SpecEditor` for typed edits over any
  path, `SpecNodeCreator` to keep growth inside what the model permits, and
  `validateDocument` for the instance-tier check;
- **the scripting and Phase-4 tiers** — `SpecQueryEngine` over the portable
  `SomTextPattern` subset, and `CodeSpecsExtractor`, the machine half of Phase 4.

Most callers depend on the typed facade `tom_som_dart_v0`, which re-exports this
runtime. Reach for the runtime directly when you need the **generic**, untyped
document API or the meta-model.

## Installation

```yaml
dependencies:
  tom_som_dart_runtime: ^1.1.0
```

```bash
dart pub add tom_som_dart_runtime
```

The version tracks the TomSpecs **model version**, and `tom_som_dart_v0` pins the
same one — upgrade both together (`SOM §4.2`). See
[readme_howtointegrate.md](readme_howtointegrate.md) for every dependency route
and how to pin.

## Features

### Modules

| Module | Responsibility |
| --- | --- |
| `spec_paths.dart` | The section-path grammar (root / child / list-item segments). |
| `spec_model.dart` | The meta-data loader — the exported class graph (`SpecModel`, `SpecRoot`, `SpecClass`, `SpecField`, …). |
| `spec_meta.dart`, `spec_meta_bridge.dart`, `spec_meta_diff.dart` | The metadata tree (`SomMetaNode`, `SomMetaTree`, `buildSomMetaTree`) and its comparison (`SOM §7`). |
| `spec_reflection.dart` | Value-free enumeration + path resolution (`SpecReflection`, `SpecResolution`, `SpecNodeKind`). |
| `spec_place.dart` | The places and filters the link annotations name (`tom_specs_model_rules.md` §9.7): `SpecPlace` parses `FRED.description`, `FRE.@headline`, `./RQDEP`, a `/` path, and resolves it under an anchor to the document path its value is stored at; `SpecPlaceFilter` parses `X`, `./X`, `X.f=a\|b` (what `countOf` and every `where:` read); `specSameAsBindings` finds the holder of each `@SameAs` copy. The typed readers of the links themselves (`syncedWith`, `summaryOf`, `derivedFrom`, `extractsLinks`, `sameAs`, and the form-field qualifiers) are in `spec_model.dart`. |
| `spec_document.dart` | A sparse in-memory document — values keyed by section path; beside the values, a section's stored headline, `codeSpec`, generation `units` and heading change ids (SOM §11.2 `changes`: `changes(path)` answers the change items as written, `CHI-ITEM-3` or `1.4.1:CHI-ITEM-2`; `setChanges(path, items)`, an empty list clearing them; `changesPaths`; carried in `toJson` / `loadJson` as a `changes` map of item lists, and moved, re-keyed, cleared, merged and assembled as `units` is). |
| `spec_typed_values.dart` | Parse/format at the store boundary — the one place the text form of an `int` / `double` / `num` / `bool` / enum-name is decided. |
| `spec_editor.dart` | The generic meta-model-driven modification API (`SpecEditor`) — typed edits over any path, without a generated facade; an embedded member is written through `setEmbedded`. |
| `spec_embedded.dart` | Embedded sections (SOM §11.3 rule 7, SOM §12.3 rule 8): a member annotated `@ContentType('Embedded', …)` holds a YAML value checked against a JSON Schema (the release document's `DEPCH`). On `SpecDocument` (extension `SpecDocumentEmbedded`): `embedded(path)` — the parsed value (lists, `Map<String, Object?>`s, strings, numbers, booleans, null; `content(path)` stays the YAML text); `setEmbedded(path, value, model:, schemas:)` — writes it as canonical YAML (keys in the schema's `properties` order, a `$ref`'d schema's first; two-space indent; block style, `[]` / `{}` for an empty list / map; strings plain where YAML allows, else a `\|-` block or double-quoted), refusing a value its schema does not accept (`embeddedSchema`, `embeddedDuplicateKey`, `embeddedSchemaNotFound`) and a stored block that does not parse (`embeddedParse`) with a `SpecEmbeddedException`; `embeddedEntry(path, key, model:)` — the list entry whose item key is `key` (`DEPCH#DEP-3`). Every writer goes through the canonical writing: a document bound with `SpecDocument.embeddedBinding = SpecEmbeddedBinding(model)` (or `SpecEmbeddedBinding.ofTree(tree)`; `SpecDocument.fromYaml` binds a tree holding an embedded member) writes an embedded member canonically in `setContent` — typed facade setters and the review operations included — or refuses it; a review decision is refused for that value alone (`SpecMarkReport.refused`); `renameId`, the review merge and the strip keep the value canonical while it reads (`embeddedCanonicalText`). The pieces: `SpecEmbeddedContent` (media type, schema, shape, item key; from a model member, a meta node or a DocSpecs `content:` block), `specEmbeddedContentAt`, `parseEmbeddedYaml`, `writeEmbeddedYaml` / `embeddedYamlLines`, `checkEmbeddedYaml` / `checkEmbeddedValue` / `checkEmbeddedStored` (`SpecEmbeddedFinding`), `findEmbeddedYamlBlock` and `embeddedYamlFence` (the rendition's fenced block). |
| `spec_json_schema.dart` | The JSON Schemas of embedded sections. `SpecSchemaResolver(overrideDirs:, baseDir:)` finds a schema — a `$id` in each override folder (`<dir>/<id>/<version>/<id>.schema.json`, the file's own `$id` matching), then in the bundled copies; a path relative to `baseDir` (the DocSpecs schema file's folder); never the network; another version of a schema is another `$id`. `SpecJsonSchemaChecker` checks a value against one, with no dependency, supporting exactly the keywords the bundled schemas use (`$ref`, `type`, `enum`, `const`, `minLength`, `pattern`, `format` `date` / `uri`, `minimum`, `maximum`, `minItems`, `uniqueItems`, `items`, `contains`, `required`, `minProperties`, `properties`, `additionalProperties`, `propertyNames`, `allOf`, `anyOf`, `oneOf`, `if` / `then` / `else`; the annotations ignored): any other keyword is a finding, `embeddedSchemaUnsupported`. Each error carries its JSON path (`$[1].provider`). `SpecSchemaView` is the key order the canonical writing follows. |
| `spec_bundled_schemas.g.dart` | Generated (`tom_som_conformance/tool/bundle_embedded_schemas.dart`): `specBundledJsonSchemas`, the published `change-report` 1.0 / 1.1 and `dependency-change` and `todo` 1.0 to 1.4 schemas by `$id`, each file's text byte for byte (1.4: the todo id pattern without a regex lookahead). |
| `spec_validator.dart` | Validates a document's values against the model (`validateDocument(model, doc, schemas:)`): the ten phases of SOM §9, the link checks of `validateLinks` as phases 9 and 10, the embedded members as phase 11 (`embeddedMissing`, `embeddedParse`, `embeddedSchema`, `embeddedDuplicateKey`, `embeddedSchemaNotFound`, `embeddedSchemaUnsupported`, and the warning `embeddedComments` — `SpecValidationError.isWarning`; `SpecValidationError.line` is the line in the stored YAML), then the review annotations and the heading change ids (`changesMalformed`, SOM §11.9.5). `deprecatedFieldFindings` lists the filled form fields the model declares deprecated, as warnings. |
| `spec_links_validator.dart` | The link checks of one document (`validateLinks`, `tom_specs_model_rules.md` §9.7): derived values against their sources, summaries against their detail lists, each end of a link against the other, ids named in a text against the link rows, a `@SameAs` copy against its holder; values read with pending marks rejected, and listed. |
| `spec_derive_fields.dart` | `deriveFields` (a part of `spec_links_validator.dart`): writes the derived places of one document in three steps — link ends and rows, derived values with `@SummaryOf` repeats and `@SameAs` copies, then counts, products and ranks — plainly or, in a document under review, as inline marks; idempotent, with a dry run, and what it cannot write (`unmarkable`, `derivedLookupMiss`) left unresolved; it ends with each `@SameAs` copy's lists in its holder's order and every list numbered positionally (`renamed` maps the old item paths). |
| `spec_document_set.dart` | A project's documents read side by side, one per root (`SpecDocumentSet`: fragments assembled, the refusals named, the anchor pairs computed from `@SyncedWith` / `@DetailedIn`); `syncReport` compares every shared place of each pair (elements by section id, text trimmed, typed values as their type reads them, list order ignored) and the links across two documents, and lists every value holding pending marks; `renameId` renames an id in every document at once. |
| `release/` | The release document `PRM` (`D14ProductReleaseManagement`) read with its release's Solution Blueprint and checked with it (`tom_specs_model_rules.md` §2.7). `spec_release.dart`: `SpecRelease.read(set)` finds the `PRM` (root section id `PRM`) and the Blueprint (`SBP`) in a `SpecDocumentSet` — `null` without a `PRM`; a set never holds two (`SpecDocumentSetRefusal.sameRoot`, `overlap` for fragments) — and answers typed views, every value as written: `SpecReleasePart` (product, version, kind, line, `releasePath`, status, base, the dates, tag, `takenIn`, `replays`, `owedReplays` — `SpecOwedReplay`: version, date), `SpecChangeItem` (`CHI-ITEM-<n>`: title, category, todo, source, features, requirements, stages, status, `replaces`, the intent, `SpecDefectDetail` with its `SpecEvidenceRun`s and `SpecGapClosure`s), `SpecProvider`, `SpecDependencyChange` (an entry of `DEPCH` read through `embedded()`: provider, form, interface, `neededBy`, `changeItems`, the `generated` todos, `due`; `address` is `<path>#DEP-<n>`), `SpecSyncPoint` (with its shared sections), the impact set file, `SpecDeliveryRecord` (`SpecDeliveredItem` with its five `conditions`, `SpecSwitchedOffFeature`, `SpecFeatureStatus`); `toJson` is the corpus's form. Navigation follows the model's member names. `spec_release_checks.dart`: `releaseChecks(set, atGate:)` answers `SpecReleaseFinding`s (`code`, `severity` finding / info, `document`, `path`, `field`, `concerns`, `message`), sorted by code, path, field, concerns and message — `prmReference`, `prmCategory` (`kReleaseCategoryTable`, `releaseCategoryCondition`), `prmBlockedFeature` (`dependencyChangeAvailable`), `prmUnnamedChange`, `prmUnchangedItem`, `prmDefectDetail` (info unless `atGate`), `prmClarificationOrigin`, `prmDelivery`; `releaseLineFindings(releases)` checks a product's releases together — `prmVersion`, `prmBase`, `prmLineInWork` (`releaseLineOf`). `spec_change_items.dart`: the change-item forms (`kChangeItemPattern`, `SpecChangeItemRef`, `kReleaseVersionPattern`) and `changesProblem`, what `changesMalformed` reports. `spec_change_marks.dart`: the write path of a release in work — `SpecChangeContext`, `SpecChangeWriter`, `specChangeMode` (see *Writing in a release* below). `spec_release_folder.dart`: a release folder created from its base (`tom_specs_release_cycles.md` §RCY-FLD-CRE), pure — `createReleaseFolder(model, product:, version:, kind:, line:, base:, releases:, prmName:, schemas:)` takes the base's documents and `PRM` as data (`SpecReleaseFolderBase`) and answers a `SpecReleaseFolder`: every document (or fragment) with its heading change ids stripped (`stripped`), and a new `PRM` with its release part (status `planned`, the base's version as base), an empty change set and the base's open state — its providers, its dependency changes not `completed` nor `cancelled` (`kFinishedDependencyChangeStatuses`), its synchronization points `open` or `differences` (`kOpenSyncPointStates`), copied with their ids (`carried…`, `left…`); refusals are `SpecReleaseFolderRefusal`s (`SpecReleaseFolderRefusalCode`: `kindInvalid`, `productMissing`, `versionInvalid`, `initialWithBase`, `baseMissing`, `basePrmInvalid`, `productMismatch`, `baseNotReleased`, `baseVersionInvalid`, `versionNotAbove`, `versionBump`, and with `releases` `versionUsed`, `lineInWork` through `releaseLineFindings`; `baseDocuments`, `baseDependencyChanges`); `compareReleaseVersions` (semver precedence) and `releaseVersionBump`. The files are the caller's (`tomspecs :spec-release-create`). `spec_version_compare.dart`: two versions of a document compared value by value (`tom_specs_release_cycles.md` §RCY-MRK-RND) — `compareSpecVersions(from, to, model:, view:, schemas:)` answers a `SpecVersionComparison` (`changes`, `renamed`): each `SpecVersionChange` `added`, `removed` or `changed` (`SpecVersionChangeKind`), about a `content` value, a `formField` by name, a `headline`, `codeSpec`, `units`, an `item` (matched by section id, stored or positional, then by path), an `itemId` or a list's `order` (`SpecVersionValueKind`), with its path in both versions, its section, the texts as written and, for an embedded value, its changes by entry (`SpecEmbeddedChange`, `diffEmbeddedValues`); a value is read through `SpecCompareView.release` (`specCompareViewText`: release change marks accepted, review marks rejected, annotation blocks removed) or `raw`. `spec_round_end.dart`: the end of a review round, pure — `roundEnd(model, prm:, from:, to:, round:, step:, fromCommit:, toCommit:, reportOnly:, schemas:)` checks the release (`specRoundEndRelease`), compares each document with its version at the round start (fragments assembled, documents matched by root), attributes each change (`SpecRoundChange`: `changeItems`, `unattributed` — a value whose text with every mark rejected, `specRoundOriginalText`, differs from the round start's, or a structural change whose heading holds no change id), cuts each changed section's part of the rendition as it stood and stands (`SpecRoundSection`) and writes the change report (`SpecRoundEnd.report`, DocSpecs `change-report/1.0` with its embedded data `SpecRoundEnd.data`; the format is `tom_specs_change_report.md`), then removes every release change mark (`cleaned`, `removed`); refusals are `SpecRoundEndRefusal`s (`prmInvalid`, `notInWork`, `fromDocuments`, `toDocuments`); the initial development, which marks no change, gets its report with no change unattributed (`tom_specs_release_cycles.md` §RCY-MRK-BND). Reading the round start from git, validating the report and writing are the caller's (`tomspecs :spec-round-end`); `specSectionChain(model, document, section)` names a section as a report does, and `specListItemSectionId` an item's section id, stored or positional. `spec_section_history.dart`: a section's history through a release, pure — `SpecChangeReport.read(markdown, name, schemas:)` reads a change report (its embedded section checked against `change-report/1.0`, its changed sections `SpecChangeReportSection` as they stood and stand), and `sectionHistory(reports, section:, chain:, document:)` follows the section through the round reports in their order (by path, then by its section-id chain, which a move keeps; a rename recorded as an `itemId` change adds the old chain) and answers a `SpecSectionHistory`: its rounds (`SpecSectionRound`) and the history document — the section at the release's base with every change of the release marked, each mark naming the change items of the round marks it overlaps (`releaseChangeMarksOf`), the conflict blocks the rounds recorded (`conflictBlocksOf`), then round by round; refusals are `SpecSectionHistoryRefusal`s (`reportInvalid`, `notRound`, `mixedReleases`). Finding and ordering the reports and writing the file are the caller's (`tomspecs :spec-section-history`). `spec_diff.dart`: the semantic diff of two specification versions (RC-T1), pure — `specDiff(model, from:, to:, fromLabel:, toLabel:, marks:, path:, schemas:)` assembles each side's fragments (refusals `SpecDiffRefusal`: `fromDocuments`, `toDocuments`), matches documents by root, reads inline marks as `SpecDiffMarks` says (`accept`, `reject`, `keep`) and compares each pair with `compareSpecVersions`; it answers a `SpecDiff` (`documents`, `counts`, `isEmpty`) whose `SpecDiffChange`s are `added`, `removed`, `moved` or `changed` (`SpecDiffChangeKind`) by document path — list items matched by section id (also into another list by a stored id), form fields by name, a changed text with its word diff (`markChangeText`), embedded values by entry (`#<key><pointer>`), the section's heading change ids beside each; `specDiffMarkdown` writes the report. Reading files, folders and git versions is the caller's (`tomspecs :spec-diff`). `spec_impact_set.dart`: the impact set of a release (RC-T4), pure — `SpecImpactVerdicts.read` reads `impact/verdicts.yaml` (verdicts `affected`, `needed`, `unaffected` per subtree, for the change items named; `SpecImpactSetRefusal` `verdictsInvalid`), `readImpactTestsMap` the Phase 5 test mapping (`testsMapInvalid`), and `impactSet(walk:, verdicts:, catalog:, extracts:, backlinks:, tests:, product:, version:)` answers a `SpecImpactSet`: its `SpecImpactFinding`s (`missingVerdict` — the topmost section without a verdict —, `unknownPath`, `invalidVerdict`, `unknownChangeItem`, `duplicateVerdict`, `noChangeItems`) or the set — the sections written and relied on with their change items, the CodeSpecs areas and IR documents they route to (routing, extracts), the tests and the code (back-link index), per change item and in total, with `notes` for what was not given; `impactEvaluationMarkdown` writes the generated part of `impact/evaluation.md` from the verdicts (per change item and the size measure); the set carries the size measure (`measure`: the subtrees written, one per `affected` verdict, the sections and documents written, the new documents). Reading the files and writing the set are the caller's (`tomspecs :spec-impact-set`). `spec_release_report.dart`: the change report of a release (BP-9, `tom_specs_release_cycles.md` §RCY-MRK-REP), pure — `releaseReport(model, rounds:, base:, release:, product:, version:, kind:, baseVersion:, artefacts:)` reads the round reports in the order given (`SpecSectionHistoryRefusal` `reportInvalid`, `notRound`) and names them `rounds/<nn>_<round>.change-report.md`, writes the base-to-release report (`baseToReleaseReport` in `spec_round_end.dart`: `change-report/1.0`, `kind: base-to-release`, its changes attributed by their heading change ids; a null `base` is an initial development, compared against nothing), runs the completeness check (every change covered by a change of a round report of the same document, path and field, else a `SpecEscapedChange`, `escapedChange`; not in an initial development) and writes the index (`change-report/1.1`, `Kind: release`) with the counts of `specDiff` and part two's coverage (`SpecReleaseArtefactPart`). Finding the reports, reading the folders, part two (the git diffs) and writing the folder are the caller's (`tomspecs :spec-release-report`). `spec_change_set.dart`: the change set of a release written (`tom_specs_release_cycles.md` §RCY-MOD), pure — `applyChangeSetOps(model, prm, ops, blueprint:)` applies `SpecChangeSetOp`s (`add`, `take`, `remove`, `drop`, `move`) in order and all or nothing, and answers a `SpecChangeSetResult`: per operation its item, status and `confirm` flags (`fixSized`, `urgent`) or its `SpecChangeSetRefusalCode` (`invalidOp`, `releaseClosed`, `initialDevelopment`, `kindRefusesCategory`, `featureBlocked`, `todoInSet`, `wrongStatus`, `unknownItem`, `unknownLink`), the new `PRM` when every operation was applied, and `featureCheck` (`run` with the Blueprint, else `notRun`); a document without a release throws a `SpecChangeSetError`. No change marks are written. Reading and writing the files are the caller's (`tomspecs :spec-change-set`). `spec_three_way_merge.dart` (a part of `spec_review_merge.dart`, on its engine): the three-way merge of two specification versions against their common base (`tom_specs_release_cycles.md` §RCY-PAR-TAK), pure — `mergeThreeWay(base, ours, theirs, SpecThreeWayOptions(model:, oursLabel:, theirsLabel:, path:))` answers a `SpecThreeWayResult`: ours with their changes taken — list items matched by section id (added, removed, moved within a list or to another parent), values merged per section (paragraphs, form fields by name, typed values, headlines and heading markers, embedded values as data by item key, heading change ids as sets, marks as written) — and every difference both made written as an `X-<n>` conflict block, decided and applied as a review round's are; its `SpecThreeWayReport` lists the merged values (`SpecThreeWayChange`: path, field, side, kind), the conflicts (`SpecThreeWayConflict`: base, ours, theirs) and the items added, removed and moved. `splitIntoFragments` cuts a merged document back into the fragments it was assembled from; the options `view` (how texts are compared), `conflictKeepsOurs` and `mergeChangeIds` serve the take-in. Reading the sets and writing the result are the caller's (`tomspecs :spec-merge`). `spec_take_in.dart` (another part of the same library): the take-in (`tom_specs_release_cycles.md` §RCY-PAR-TAK), pure — `takeIn(model, release:, from:, base:, date:, others:, impact:, phase:, author:, at:)` over three `SpecTakeInSide`s (documents and release document) merges the released release into the release in work, writes every taken-in change as release change marks naming the qualified items of its section's heading change ids in the released folder (a third release's items kept as qualified), keeps the release's own marks and its value beside a conflict block, records `takenIn`, runs `syncReport` over the merged set and sets the taken-in paths against the impact set; it answers a `SpecTakeInResult` (`SpecTakeInMark`, `SpecTakeInOverlap`), or `alreadyTakenIn`, or refuses (`SpecTakeInRefusal`: `noBase`, `pastPhase3`, `notReleased`, `wrongDirection`, `baseMismatch`, `prmInvalid`); `takeInFlowsForward` states which releases flow into which. Reading the folders and writing are the caller's (`tomspecs :spec-take-in`). `spec_replay.dart` (a part of the same library): the replay (`tom_specs_release_cycles.md` §RCY-PAR-REP), pure — `replay(model, items:, onto:, version:, line:, select:, releases:, prmName:, schemas:)` sets up the released release `items` (its `PRM`) as a new patch release on the released release `onto` (a `SpecReleaseFolderBase`): the folder `createReleaseFolder` creates from `onto` (kind `patch`, its line unless `line`), whose change set gets one item per item of `items` it did not drop or move (or per `select` item) with title, category and links copied, `replaces: <version>:CHI-ITEM-<n>`, status `proposed` and no todo, and whose `replays` gets the version; it answers a `SpecReplayResult` (`folder`, `replayed`, `items` as `SpecReplayedItem`s). `oweReplay(model, release:, items:, date:)` records in a release in work that it owes that replay (`owedReplays`, `OWEREP-OWED-<n>`; a version owed already answers `alreadyOwed`) and answers a `SpecOweReplayResult`; `owedReplayStates(release, product)` settles each owed replay by the `replays` of the product's release documents (`SpecOwedReplayState`). Refusals are `SpecReplayRefusal`s (`SpecReplayRefusalCode`: `prmInvalid`, `notReleased`, `productMismatch`, `alreadyTakenIn`, `wrongDirection`, `unknownItem`, `nothingToReplay`, `kindRefusesCategory`, `notInWork`), the release folder's pass through as `SpecReleaseFolderRefusal`s. Reading the folders and writing are the caller's (`tomspecs :spec-replay`). `spec_sync_check.dart`: the cross-product check over shared sections (`tom_specs_release_cycles.md` §RCY-SYN-CHK, `tom_specs_model_rules.md` §9.7.1), pure — `sharedSectionsOf(set)` reads the shared sections register (`SHSEC-SHAR-LST`, the Blueprint first) as `SpecSharedSection`s; `resolveSharedSection(set, path)` finds the section a register path names, a list item by position or by its section id (`SpecResolvedSection`); `syncCheck(ours, partner, partnerProduct:, agreed:, only:)` over two `SpecSyncSide`s (a product and its document set, read with its own model) and the agreed versions (`SpecSyncAgreed`, by our entry's id) pairs each of our entries naming the partner with the partner's entry naming us (the paths crossed, one provider and one consumer, so three products pair with the provider), compares the copies value by value (`sharedSectionValues`: list items by stored section id, derived places left out, texts with release change marks accepted) and answers a `SpecSyncResult` (`clean`, `counts`): per section a `SpecSyncSectionResult` with its `SpecSyncVerdict` (`equal`, `changedHere`, `changedThere`, `conflict`, `oneSided`, `notComparable` — a place one model version has only, never a difference —, `partnerUnavailable`), the differences (`SpecSyncDiffEntry`: place, old, new), the places not comparable and the heading change ids of both copies. `sectionExtract(model, document, path)` cuts the section and, one level deep, the entries its reference fields name out of its document (`SpecSectionExtract`, the ids named elsewhere in `external`). Reading the folders, the agreed extracts and writing them are the caller's (`tomspecs :spec-sync-check`, `:spec-sync-agree`). `spec_consolidate.dart`: the consolidation of a major (`tom_specs_release_cycles.md` §RCY-PRM-DLV, §RCY-MAJ), pure — `consolidate(releases)` over the releases as read (each with its Blueprint copy) reads the released releases' delivery records and answers a `SpecConsolidation`: per feature, requirement and stage a `SpecConsolidatedEntry` (`deliveredBy`, `deliveredIn`, `switchedOffIn`, `planned`; a feature delivered by a delivered item linking it or its status `Delivered`, unless switched off there; a stage by `stagesDelivered`), per change item at its original release a `SpecConsolidatedItem` (status, `deliveredIn`, the `lines` — `releaseMinorLine`, `<major>.<minor>` — it was delivered on, `replayedBy`, `replaces`; a replay delivers the item it replays, a taken-in item counts once at its original release), `SpecNotDelivered` (items `taken` or later not recorded delivered — `kTakenItemStatuses` —, features switched off and delivered by none, stages planned and delivered by none), the open dependency changes of the newest released release, and `SpecConsolidationFinding`s (`SpecConsolidationFindingCode`: `deliveredWithoutRelease`, `deliveredTwice`, `notReleased` — its content left out —, `baseMissing`). `releaseRegistryIds(model, documents)` (in `spec_release_checks.dart`) answers the ids each registry's entries declare, as the release checks and the change set read them. Reading the folders and writing the report are the caller's (`tomspecs :spec-consolidate`). `spec_major_baseline.dart`: the history reset at a major (`tom_specs_release_cycles.md` §RCY-MAJ) and the clarification merge (`tom_specs_release_cycles.md` §RCY-DEF-MRG), pure — `majorBaseline(model, documents:, release:, previous:, reachable:, deliveryRecord:, date:, author:)` writes into the revision history of every document (`revisionListPath`) the baseline entry `RVENT-REVS-BASELINE-<major>` (`baselineEntryId`: the new version, the date, the author, a summary naming the release the major starts from, its tag and `deliveryRecord`, the tag as its change) and drops the previous major's entries, each only when `reachable` confirms its `changeId` at the tag; no change mark is written, the lists are numbered and the header's derived values follow the entry; a document with the entry already is `unchanged`, one without a revision list `noRevisionHistory` (`SpecBaselineStatus`); it answers a `SpecMajorBaseline` (`documents` as `SpecBaselineDocument`s with their `SpecDroppedRevision`s, `written`), or refuses (`SpecMajorBaselineRefusal`: `releaseReleased`, `notMajor`, `previousNotReleased`, `previousNoTag`, `unreachableRevision` listing every entry). `clarificationWorklist(documents, tests:, changeItem:)` answers a `SpecClarificationWorklist` — per item that holds clarifications (a list item whose form holds an `origin`) a `SpecClarificationItem` with its main text, its `SpecClarification`s (section id — `specItemIdOf` —, kind, origin, values, the tests mapped to it) and the clarifications that overlap (same `when`); `testMappingsOfBacklinks` reads a back-link index as a test mapping; `checkClarifications(documents, worklist, tests:)` answers a `SpecClarificationCheck`, per clarification `folded`, `combined`, `kept` or `notFolded` (`SpecClarificationOutcome`) and the findings `clarificationTestUnmapped`, `clarificationNotFolded` (`SpecClarificationFinding`). The git check and the files are the caller's (`tomspecs :spec-major-baseline`). `spec_release_views.dart`: release views and traces, pure — `releaseViewFeatures(release)` (the features the change items link, an item `dropped` or `moved` none; for an initial development also the `includedFeatures` of the stages its items name) and `releaseView(documents, features:, later:, path:)` answer a `SpecReleaseView`: every item that belongs to features (a feature register entry, or an item naming one in `featureId`) as a `SpecReleaseViewItem` with its `SpecReleaseViewState` (`release`, `later`, `deferred` — all its features `prioritizationStatus: Deferred`), the documents with later and deferred items marked in their headline or omitted (`SpecReleaseViewLater`), restricted to a path; `releaseNotes(release, diff:)` answers `SpecReleaseNotes` (the change set as `SpecReleaseNoteItem`s, delivered and not once released, per document a `SpecReleaseNoteDocument` with the changes counted by kind and the sections changed; none for an initial development); `specTrace(documents, item:/section:, changeItems:, routes:, extracts:, backlinks:, tests:, runs:, phase:)` answers a `SpecTrace` — the `SpecTraceSection`s whose heading change ids name the item (each with its `history` input), the items, the `SpecTraceRoute`s (area, IR document — `codeSpecsIrDocument`), the extract areas, the code and the tests at or below the sections, and the strip `specified`, `codeSpecs`, `test`, `implemented`, `verified` (`SpecTraceState`: `yes`, `no`, `notApplicable` by phase, `notAvailable` without its input; red-green evidence verifies a category F item). Routing the sections, reading the files and writing are the caller's (`tomspecs :spec-release-view`, `:spec-release-notes`, `:spec-trace`). `spec_defect_tools.dart`: the defect tools' document side — `specCriteria(documents)` answers every criterion and example of a document set as a `SpecCriterion` (document, path, section id, kind — `criterion`, `example`, `testCase`, `scenario` —, the item it belongs to and its id, `origin`; `isClarification` when it has one), over the lists `kCriterionLists` names (`FACRIT`, `FAEXM`, `ACE`, `RQTSC`, `RULEXM`, `INTESC`); joining them with tests is `tomspecs :spec-derivation-check` and `:spec-suite-check`. |
| `spec_backfill.dart` | `backfill` (a part of `spec_document_set.dart`): carries the accepted end state of the Phase 3 documents into the Blueprint as plain values — differing and missing values written, emptied ones cleared, missing elements added after their neighbour, Blueprint-only elements removed — leaving `detailOnly`, `heldHere` conflicts, `subset` additions and cross-document findings with their reasons; refuses a set under review (`setHasMarks`); one revision entry per run that changed anything; idempotent, with a dry run and `pairs` / `path` scoping; its result has every list numbered positionally, so it is the document its YAML reads back as. |
| `spec_list_order.dart` | Internal, not exported: numbers a document's lists positionally (`<list>-1 … <list>-n`, `seq` = n), every value and stored id travelling along — how `deriveFields` and `backfill` end. |
| `spec_prefill.dart` | `prefill` (a part of `spec_document_set.dart`): starts a Phase 3 document from the Blueprint — creating it when the set has none — copying every value, element (with its stored id) and headline of each pair outside `detailOnly` as plain values, skipping a pair whose anchor holds anything, leaving the front matter empty; then `deriveFields` (plain) and the document's validation. A second run writes nothing. |
| `spec_text_pattern.dart` | The portable pattern subset (`SomTextPattern`) — a hand-written leftmost-first backtracker over UTF-16 code units, so match spans agree with every other runtime. |
| `spec_query.dart` | The lexical/structural query surface (`SpecQueryEngine`, `SpecQuery`, `SpecQueryCursor`) plus the flat tier-1 node projection. |
| `spec_node_creation.dart` | The constrained node-creation gate (`checkAddNode`, `SpecNodeCreator`) — a document may only grow in ways the model permits. |
| `spec_codespecs_extract.dart` | The Phase-4 CodeSpecs specification-extract generator (`CodeSpecsExtractor`, `CodeSpecsAreaCatalog`) — one bounded, cited extract per CodeSpecs area, copied verbatim with provenance, never summarised. Walks one `@Document` root, resolved at construction from an optional root-type argument (`codespecs_prompt.md` §5). |
| `spec_impact_walk.dart` | The impact walk of the `tom_specs` change mode: `specImpactWalk` lists every section of every document root of the model for a specification (a root without a document over an empty one) — section-id chain, class, fill state, value count, CodeSpecs routing — and an empty list of sections as a template `<list>/*`; `specImpactLevel` records how far the project has come from a listing of its spec root; `specImpactDocumentFiles` finds the current documents in that listing (the `*.tomspecs.yaml` directly in its `documents/` folder, else — the older layout — directly in its `phase*` folders); `SpecImpactRootWalk.fromJson` reads a walk back from its JSON; `specImpactWalkMarkdown` writes the table. Pure (no IO); `tomspecs :spec-impact-walk` is the command over it. |
| `spec_generation_units.dart` | The generation-unit register of a document (SOM §11.2): `specGenerationUnits` reads each unit (`SpecGenerationUnit`: id, kind, mappings per area, the standard emitters it ships — `kSpecStandardEmitters`), recognised by `@NoArtifact(generation)` as validation phase 8 recognises it; `specDefaultUnits` is the default destination of an area — the extract fills an entry's `units` from it when no section stores units. |
| `spec_document_yaml.dart` | Byte-stable `*.tomspecs.yaml` codec (`SOM §12`); an embedded member's node is the YAML value itself, read into and written from canonical text (`schemas:` finds the key order); a section's heading change ids are the `changes:` key, a YAML list beside `units:` (a scalar reads as the heading value's text). |
| `spec_document_markdown.dart` | Meta-data-driven Markdown import/export codec (`SOM §11`), with two parts: `spec_document_markdown_linked.dart`, the qualified anchors below a list item and the `linked` marker at each linked place (SOM §11.2, §11.11), and `spec_document_markdown_generated.dart`, the generated tables of the requirement views in `derived` blocks (SOM §11.12); the parser removes all three. |
| `docspecs_validator.dart` | Schema-free DocSpecs parse, schema loader, and never-fail-fast validator (`SOM §14`); a section type's `content:` block (`format: yaml`) makes its section embedded YAML, checked under the same `embedded…` rules as `tom_doc_specs` (`DocSpecsValidator(schema, schemas:)`). |
| `spec_review_annotations.dart` | Review annotations (SOM §11.9): comments, questions and their answers (team and individual), inline marks, conflict blocks, change times and attribution (`SpecReviewAnnotations`); release change marks (SOM §11.9.3 *Release change marks*: a mark followed by its change-item token `{#CHI-ITEM-3}`), listed as the kind `change` with their `changeItems`, validated (`changeTokenWithoutMark`, `changeTokenMalformed`, `changeItemInvalid`) and never decided in a review; `changeMarkText`, the text level of the release write path. |
| `spec_review_merge.dart` | Team review (SOM §11.9.8): `mergeReviews` merges the returned copies of a round into one document with votes, individual answers and conflict blocks. |
| `spec_answers.dart` | A review round's answers (SOM §11.9.7): `extractAnswers` and `renderAnswers` (`answers.md`). |
| `spec_document_assembly.dart` | Fragments of one document assembled into one (`assembleSpecDocuments`, `SpecDocument.assemble`), refusing overlapping values (`SpecAssemblyOverlap`). |
| `spec_codespecs_gate.dart` | The Phase-4 Stage-A gate (`CodeSpecsGate`) — checks A1–A5 of `codespecs_prompt.md` §4 run as one; a check that could not run is reported not run, never passed. |
| `spec_codespecs_records.dart` | A Phase-4 run read back: the extracts (`CodeSpecsExtract.fromYaml`), the gate record (`CodeSpecsGateRecord`) and the scoped `CodeSpecsExtractSet`. |
| `spec_schema_validation.dart` | `validateSpecDocument` — the DocSpecs schema tier over a document's Markdown rendition. |
| `som_facade.dart` | Editing-facade base types (`SomNode`, `SomScalar`, `SomList`, `checkSomModelVersion`, `somEditabilityFor`, `somWriteStamp`) for the generated `tom_som_dart_v0`. |
| `spec_section_id.dart`, `spec_serialization_order.dart` | Section-id and serialization-order helpers shared by the codecs. |
| `spec_checks.dart` (a library of its own) | The TomSpecs process checks over a document's text — answer import, in-place mark acceptance, required fields, the question and feature registers, Project Idea and model coverage, the authorization cross-check; see [doc/spec_checks.md](doc/spec_checks.md). |
| `spec_annotation_display.dart` | The annotations' display semantics (`SpecChip`, `SpecRowExtras`, `kRenderedAnnotations`), shared by both TomSpecs Flutter apps. |

It holds **no document values of its own** and contains **no generated typed
classes** — those belong to the per-language `tom_som_<lang>_v0` packages.

## Quick start

```dart
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

void main() {
  // The generic, path-keyed document store underneath every typed facade.
  final doc = SpecDocument();
  doc.setContent('SBP/content', 'A platform that unifies our order systems.');

  print(doc.content('SBP/content'));
  // A platform that unifies our order systems.
}
```

## Usage

### The generic path

Load the exported class graph, then resolve and enumerate by path — no generated
classes involved:

```dart
final model = SpecModel.fromJson(jsonDecode(metaJson) as Map<String, dynamic>);
final reflection = SpecReflection(model);

print(reflection.resolve('SBP/content') != null);
// true
```

### Editing and validation

`SpecEditor` applies typed edits over any path — converting at the store
boundary and refusing a path the model does not permit; `validateDocument`
checks the whole instance against the model:

```dart
final editor = SpecEditor.forModel(doc, model);
editor.setValue('SBP/content', 'A unifying order platform.');

print(validateDocument(model, doc).isEmpty);
// true
```

An embedded member holds a YAML value; read it parsed, write it canonically
(the schema's key order, block style), and the instance tier checks it against
its JSON Schema:

```dart
doc.setEmbedded('PRM/dependencyChanges/content', [
  {'id': 'DEP-1', 'title': 'Tenant export API', /* … */},
], model: model);
final entry = doc.embeddedEntry(
  'PRM/dependencyChanges/content',
  'DEP-1',
  model: model,
);
```

### Writing in a release

Once a release is in work, every change a writer makes to its documents is a
release change mark naming the change items it serves (SOM §11.9.3, *Release
change marks*), and the section the changed value belongs to — not its
parents — collects the items in its heading change ids (SOM §11.2
`changes`). `SpecChangeWriter` is the one write path:

```dart
final release = specReleaseOfPrm(model, prm); // the release's PRM
final writer = SpecChangeWriter.forRelease(
  doc,
  release,
  const SpecChangeContext(['CHI-ITEM-3'], author: 'agent_spec_author'),
  model: model,
); // null: the release writes plain
writer?.setContent('SBP/SCOPE', 'Sessions expire after 15 minutes.');
// Sessions expire after {~~ 30 ~> 15 ~~}{@agent_spec_author …}{#CHI-ITEM-3} minutes.
```

- **When it marks** (`specChangeMode`): a release `inWork`, its kind not
  `initial`, with a change set. The initial development, a planned release
  and one without a change set write plain (`forRelease` answers null); a
  `released` or `withdrawn` one refuses every write (`releasedFolder`)
  unless `allowReleased`. A context without items is refused
  (`noActiveChangeItems`), an item of neither form too
  (`changeItemInvalid`).
- **A value** (`setValue`, `setContent`, `setFormField`, `setHeadline`;
  typed values like text) is marked against its round original — its
  release change marks rejected — with `changeMarkText`: a second edit of a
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
  marked inside the string; every other changed key is recorded only
  through the heading change ids of the embedded section; a new entry is
  plain.
- **Whole operations** run plain on the release's view of a document
  (`releaseView`: its release change marks accepted) and hand the result to
  `adopt`, which writes it as release change marks (all or nothing; items
  matched by stored id, else by path). `deriveFields`, `backfill`,
  `prefill` and `renameId` take `changes:` (a `SpecChangeContext`) and do
  this; `SpecEditor(changes:)`, `SpecReviewAnnotations(changeWriter:)`,
  `SpecStripMerge.merge(changes:)` and `AnswerImporter(changes:)` write
  through the same writer.

A release change mark is never decided in a review (accept all and reject
all report it as skipped, `changeMark`; an explicit decision is refused);
`removeAllAnnotations` at a round's end removes it and keeps its change.

### Serializing

Both codecs are byte-stable and driven by the metadata tree, so any runtime
reproduces any other runtime's bytes:

```dart
final tree = buildSomMetaTree(model);
final yaml = SpecDocumentYaml.encode(document: doc, tree: tree);
final round = SpecDocumentYaml.decode(yaml, tree);

print(round.document.content('SBP/content') == doc.content('SBP/content'));
// true
```

### Changing the public surface

This package's public surface is the source for the generated D4rt bridges in
`tom_som_dart_scripting` (`lib/src/bridges/som_runtime_bridges.b.dart`), which
are generated **there**, not here. Adding, removing or re-signing anything
reachable from the barrel makes those bridges stale, so follow the edit with:

```bash
cd ../tom_som_dart_scripting/tool/bridge_generator && dart run bin/regenerate_bridges.dart
```

That package's test suite fails until this is done — see its README § The
bridges — but it fails only for whoever next runs *that* suite, which is why
the regen belongs here, at the point of editing.

### Building and running the tests

Correctness is defined by the shared, language-agnostic conformance corpus in
[`tom_som_conformance/corpus`](../tom_som_conformance), which is generated from
this runtime and which every other port is validated against byte-for-byte
(`SOM §19`):

```bash
dart pub get
dart analyze
testkit :test         # or: dart test
```

## Architecture

```text
        typed path                          generic path
  tom_som_dart_v0 facade   ─────▶   SomNode / SomScalar / SomList
            │                                   │
            └───────────────┬───────────────────┘
                            ▼
                      SpecDocument         sparse, path-keyed value stores
                            │
        ┌───────────────────┼────────────────────┐
        ▼                   ▼                    ▼
  SpecReflection       SpecEditor       SpecDocumentYaml
  SpecQueryEngine      validateDocument SpecDocumentMarkdown
        │
        ▼
     SpecModel  ◀── meta/spec_model.meta.json
```

| Type | Responsibility |
| --- | --- |
| `SpecDocument` | The sparse, path-keyed store of a document's content, form and list values. |
| `SpecModel` | The exported class graph — roots, classes, fields, annotations. |
| `SpecReflection` | Resolves and enumerates paths against the model without reading values. |
| `SpecPlace` / `SpecPlaceFilter` | The link vocabulary's places and filters, parsed and resolved under an anchor. |
| `SpecEditor` | Typed edits over any path, driven by the meta-model rather than by generated classes. |
| `SpecNodeCreator` | The creation gate — a document may only grow in ways the model permits. |
| `validateDocument` | The instance tier: a filled document's values checked against the model. |
| `validateLinks` | The link checks of one document, reported like the instance tier. |
| `deriveFields` | Writes the derived places of one document, plain or as marks. |
| `SpecDocumentSet` / `syncReport` | The documents of a project side by side, and the validation of what they share. |
| `SpecRelease` / `releaseChecks` | A release's `PRM` read with its Blueprint, and the checks of the two together. |
| `backfill` | Carries the Phase 3 documents' accepted end state into the Blueprint. |
| `prefill` | Starts a Phase 3 document from the Blueprint. |
| `SpecDocumentYaml` | Byte-stable `*.tomspecs.yaml` encode/decode. |
| `SpecDocumentMarkdown` | DocSpecs-conform Markdown export, parse and round-trip. |
| `SpecQueryEngine` | Lexical/structural search over a document, matching with `SomTextPattern`. |
| `CodeSpecsExtractor` | The Phase-4 extract generator — one verbatim, cited extract per CodeSpecs area. |
| `SpecGenerationUnit` | One generation unit of a document's register, with its mapping per area and its standard emitters (`specGenerationUnits`). |
| `SomNode` / `SomScalar` / `SomList` | The editing-facade base types the generated `tom_som_dart_v0` classes extend. |

## Ecosystem

```text
  tom_specs_model ──▶ tom_specs_clitool ──tomspecs :som-generate──▶ tom_som_dart_v0
   (the model)          (the generator)                     (typed facade)
                                                                  │ depends on
                                                                  ▼
                                                        tom_som_dart_runtime  ← this package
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
| [tom_specs_model_rules.md](../tom_specs_model/doc/tom_specs_model_rules.md) | The model-authoring rules the class graph obeys — field shapes, section ids, annotations, invariants. |

**Runnable samples** — a whole task carried end to end across several
packages, as opposed to this package's own `example/`:
[`tom_specs_samples/`](../tom_specs_samples/README.md)
(`tom_specs_documentation_standard.md` §7).

**This package** — its own guides:

| Guide | Covers |
| --- | --- |
| [readme_howtointegrate.md](readme_howtointegrate.md) | Every dependency route and how to pin the version. |

**Siblings** — packages you will reach for next:

| Package | What it is |
| --- | --- |
| [tom_som_dart_v0](../tom_som_dart_v0) | The generated typed facade over this runtime — the normal path. |
| [tom_som_conformance](../tom_som_conformance) | The shared corpus and the cross-language drivers that run every port against it. |
| [tom_specs_clitool](../tom_specs_clitool) | The generator (`tomspecs :som-generate`) and the model-inspection tools. |
| [tom_spec_engine](../tom_spec_engine) | The scripting plane, where this package's D4rt bridges are generated. |

## Status

Version **1.43.0**. The runtime is released on its own, past the TomSpecs model
version when its API grows; the generated facades track the model version.
`testkit :test` runs its suites and the conformance runner against the shared
corpus; the counts are in its output, not here.
