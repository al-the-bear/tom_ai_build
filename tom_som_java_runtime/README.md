# tom_som_java_runtime — generic Java SOM runtime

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

Generic TomSpecs object-model runtime for Java: the value-free,
generated-code-free half of the multi-platform spec model. The editing-facade
base for `tom_som_java_v0`.

## Where this fits

TomSpecs specifications are documents with a *typed shape*: a spec model
describes which sections exist, what each may contain and how it serializes. The
SOM makes that model usable from nine languages, and each language is a **pair**
— a hand-written runtime (this package) holding everything that is the same
everywhere, and a generated `tom_som_java_v0` facade holding the typed classes
for one model version. Without the split, every regeneration would rewrite the
document store, the codecs and the validator; with it, the generator emits only
what actually changes when the model changes.

This package is a faithful transcription of the Dart reference,
[`tom_som_dart_runtime`](../tom_som_dart_runtime), and of the Python port — it
invents nothing, and "faithful" is a measured claim rather than an intention:
every port is validated against the same goldens, byte for byte (`SOM §19`).
Reach for it directly when you drive the generic API by section path; otherwise
depend on the typed facade, which pulls this in.

## Overview

A SOM document is **sparse and path-keyed**: values live in three stores
(content, form fields, list sequences) under the globally-unique section-ID path
they belong to, and an absent key means "no value" rather than an empty one.
`SpecDocument` is that store. Everything else in the package is a layer over it
— the meta-model (`SpecModel`, `SpecReflection`) that makes generic navigation
possible without generated classes, the byte-stable YAML and Markdown codecs, the
editing and validation tiers, and the Phase-4 CodeSpecs extractor.

It holds **no document values of its own** and contains **no generated typed
classes** — those belong to the per-language `tom_som_<lang>_v0` packages. The
Maven artifact is `tom_som_java_runtime` (group `io.github.al-the-bear`); the
Java package is `tom_som_runtime`.

## Installation

```xml
<dependency>
  <groupId>io.github.al-the-bear</groupId>
  <artifactId>tom_som_java_runtime</artifactId>
  <version>1.31.1</version>
</dependency>
```

The version tracks the TomSpecs **model version**, and `tom_som_java_v0` pins the
same one — upgrade both together (`SOM §4.2`). See
[readme_howtointegrate.md](readme_howtointegrate.md) for the Maven / local
install / JDK-only `build_jar.sh` routes and how to pin.

## Features

### Types

| Type(s) | Responsibility |
| --- | --- |
| `SpecPaths` | The section-path grammar (root / child / list-item segments). |
| `SpecModel`, `SpecRoot`, `SpecClass`, `SpecField`, … | The meta-data loader — the exported class graph. |
| `SpecSync`, `SpecListRelation`, `SpecSummaryOf`, `SpecDerivation`, `SpecInverseOf`, `SpecExtractsLinks`, `SpecSameAs` | The typed readers of the link annotations (`tom_specs_model_rules.md` §9.7): `syncedWith()`, `summaryOf()`, `derivedFrom()`, `extractsLinks()`, `sameAs()` and `annotationsNamed()` on `SpecClass` and `SpecField`, the form-field qualifiers `FormFieldSpec.derivedFrom` / `inverseOf` / `summaryOf`, `SpecClass.isCodeSpecsProjection()`. A string → string argument (`repeats`, `map`, `set`) keeps the meta's order. |
| `SpecPlace`, `SpecPlaceFilter`, `SpecPlaceResolution`, `SpecPlaceKind`, `SpecPlaceProblem`, `SpecPlaceException`, `SpecSameAsBinding`, `SpecSectionPosition` | The place and filter grammar of the links between places (`tom_specs_model_rules.md` §9.7): a place parsed and resolved under an anchor to the path its value is stored at (list items written `<list>-*`), a filter `<SECTIONID>.<field>=<value>` with `\|` alternatives (read by `countOf` too), the `@SameAs` bindings (`SpecPlace.sameAsBindings`) and the section positions of a root (`SpecPlace.sectionPositions`). |
| `SpecLinkValidator`, `SpecLinkFix` | `SpecValidator.validateLinks` — the link checks of one document: derived copies, rows, lookups and lists in step, inverses named back, ids named in a text with their rows, summaries against their details, `@SameAs` copies against their holders; a value holding pending marks is read with them rejected and listed (`linkValuePending`). `SpecLinkValidator` collects beside every finding the fix `deriveFields` writes (`SpecLinkFix`, the order of an added row's values and of a derived list's places recorded). A lookup with `newest` reads the matching row whose `newest` field holds the highest version (`SpecDerivation.compareVersions`; a tie: the later row), and its places are listed in `historyPlaces`. |
| `SpecDeriveFields`, `SpecDeriveOptions`, `SpecDeriveResult`, `SpecDeriveChange` | `deriveFields` — the derived places of one document written (link ends and rows, derived values and lists, repeats and `@SameAs` copies, then counts, products and ranks), plain or as inline marks in a document under review; a change that cannot be marked exactly is left `unmarkable`; `dryRun` works on a copy. It ends with each `@SameAs` copy's lists in their holder's order and every list numbered positionally (the document its YAML reads back as); `renamed` maps the item paths that changed. In a release in work (`SpecDeriveOptions.changes`, a `SpecChangeContext`) it writes release change marks. |
| `SpecDocumentSet`, `SpecSyncPair`, `SpecSyncReport`, `SpecSyncFinding`, `SpecSyncPlace`, `SpecSyncCode`, `SpecSyncResolution`, `SpecSyncHolder`, `SpecDocumentFindings`, `SpecDocumentSetError`, `SpecDocumentSetRefusal`, `SpecRenameChange`, `SpecRenameError`, `SpecSetCheck`, `SpecSetSide` | A project's documents read side by side, one per root (`new SpecDocumentSet`, `fromFragments`, `load`), with the anchor pairs of the synced classes; `syncReport` (the shared places of each Phase 3 document against the Blueprint, the links across two documents, pending and unmarkable values, each document's own findings) and `renameId` (an id renamed in every document at once). `renameId(set, from, to, context)` writes release change marks in a release in work. |
| `SpecPrefill`, `SpecPrefillOptions`, `SpecPrefillResult`, `SpecPrefillError` | `prefill` — a Phase 3 document started from the Blueprint: the pairs that hold nothing yet copied with their elements' ids, then derived. `SpecPrefillOptions.changes` writes into an existing document as release change marks. |
| `SpecBackfill`, `SpecBackfillOptions`, `SpecBackfillResult`, `SpecBackfillChange`, `SpecBackfillLeft`, `SpecBackfillError` | `backfill` — the accepted Phase 3 end state carried into the Blueprint as plain values, with one revision entry; refused while a document holds marks or annotation blocks. Its result has every list numbered positionally, so its YAML reads back as itself. `SpecBackfillOptions.changes` writes it as release change marks. |
| `SpecReflection`, `SpecResolution`, `SpecNodeKind` | Value-free enumeration + path resolution. |
| `SpecDocument` | A sparse in-memory document — values keyed by section path; the heading change ids of a release (`changes` / `setChanges` / `changesPaths`, SOM §11.2) and the embedded members (`embedded` / `setEmbedded` / `embeddedEntry`, `embeddedBinding()`; SOM §11.3 rule 7) among its stores. |
| `SpecDocumentAssembly`, `SpecAssemblyOverlap` | Assembling one document from fragments written in parallel (`SpecDocument.assemble`): a refusing merge of the plain-data stores — a content path, form field, list, headline or code-spec location two fragments both write is an overlap, and an assembly with any overlap has no document. |
| `SpecListItemMove` | Moving a list item (`SpecDocument.moveListItem`) to another position of its list, or into another list of the same element class: the affected lists are renumbered, every value under each item travels with it, and an anonymous item whose position changed keeps its old id (pinned). `SpecDocumentYaml.rekeyReview` re-keys a `review:` pass with the move's `renamed` map. |
| `SpecTypedValues` | Parse/format at the store boundary — the one place the text form of an `int` / `double` / `num` / `bool` / enum-name is decided; a typed value holding inline marks reads as its old value (`somTypedReading`, SOM §11.9.3). |
| `SpecEditor` | The generic meta-model-driven modification API — typed edits over any path, without a generated facade; an embedded member is written through `setEmbedded` (`SpecEditor.forModel(doc, model, schemas)`), and with a `SpecChangeWriter` (`forModel(doc, model, schemas, changes)`) every value, list item, move (`moveListItem`) and cleared section is written through the release write path. |
| `SpecValidator`, `SpecDerivedNumber` | Validates a document's values against the model (typed values and references under review read as their old value); `derivedNumbers` gives the values `countOf`, `productOf` and `rankOf` call for. `SpecValidator.validateDocument(model, doc, schemas)` runs the ten phases of SOM §9, the link checks of `SpecValidator.validateLinks` as phases 9 and 10, the embedded members against their JSON Schemas as phase 11 (`SpecValidationError.line` in the stored YAML; `embeddedComments` a warning, `isWarning()`), then the review annotations (with the change-item token's findings `changeTokenWithoutMark`, `changeTokenMalformed`, `changeItemInvalid`) and the heading change ids (`changesMalformed`); a document holding release change marks is checked in phases 1–10 as the release has it (`SpecChangeWriter.releaseView`). |
| `SomTextPattern`, `SomPatternError` | The portable pattern subset — a hand-written leftmost-first backtracker over UTF-16 code units, so match spans agree with every other runtime (`java.util.regex` is a different grammar, and its case folding is Unicode-wide where the contract stops at ASCII). |
| `SpecQuery`, `SpecQueryEngine`, `SpecQueryCursor`, `SpecQueryMatch` | The lexical/structural query surface plus the flat tier-1 node projection. |
| `SpecNodeCreator`, `SpecCreationError`, `SpecCreationCode` | The constrained node-creation gate (`checkAddNode`, `add`) — a document may only grow in ways the model permits. |
| `SpecDocumentYaml` | Byte-stable `*.tomspecs.yaml` codec (`SOM §12`): an embedded member written as the YAML list or mapping itself, canonically (SOM §12.3 rule 8; `encode` / `decode` take a `SpecSchemaResolver`), the heading change ids as the list `changes:` after `units`. |
| `SpecDocumentMarkdown` | Meta-data-driven Markdown import/export codec (`SOM §11`): the emitter writes the reading view's form tables, record tables, reference lines and section tables with an anchor in every heading, a value no table cell holds as a `Field:` paragraph (SOM §11.2, §11.4, §11.5); its form and section tables are headed `TomSpecField`, and the parser reads `DocSpecsField` there too, any case; the parser reads them and the older `Field:` layout; an import accepting rejections keeps each rejected block as a `rejected` div for review (SOM §11.7); a stripped rendition's readable header and styled-div headings below level six are written on request (`headingDivs`, `readableHeader`) and read back, its appendix not read (SOM §11.1, §11.2); the anchors below a list item and in a `@SameAs` copy are qualified, a `linked` marker follows each markable heading and the generated parts open their sections (SOM §11.2, §11.11, §11.12; options `linkedMarkers`, `generatedParts`), all removed on parse; an embedded member is its section's one fenced `yaml` block (SOM §11.3 rule 7) and the heading change ids the heading key `changes="…"` after `codeSpec` and `units`. The package-private `SpecDocumentMarkdownLinked` (the navigation: qualified anchors, the marker's entries `Also in`, `Summary of`, `Summarised in`, `Derived from`, `Extracted from`, `Copy of`, `Copied to`, the summary rows' `Id` links) and `SpecDocumentMarkdownGenerated` (the requirement views' tables in `derived` blocks) serve it. |
| `SomNode`, `SomScalar`, `SomList`, `SomFacade` | Editing-facade base types for the generated `tom_som_java_v0`. |
| `SomEditability`, `SomVersionError` | `SOM §4.2` version-check outcome enum (non-throwing `SomFacade.somEditabilityFor`; `SomFacade.somWriteStamp`, the stamp a write writes) and its throwing error. |
| `SpecAnnotations`, `KindLink`, `NoArtifactLink` | The annotation lookups shared by `SpecClass` and `SpecField`, including the three routing verdicts of `codespecs_mapping.md` §8.3 (`@CodeSpecKind` / `@FollowUpKind` / `@NoArtifact`). |
| `CodeSpecsExtractor`, `CodeSpecsExtract`, `CodeSpecsAreaCatalog`, `CodeSpecsArea`, `CodeSpecsSlice`, `CodeSpecsStep`, `CodeSpecsRouting`, `CodeSpecsExtractEntry`, `CodeSpecsExtractError` | The Phase-4 CodeSpecs specification-extract generator: per area, every value the document routes there — verbatim, with provenance — plus its YAML and Markdown artifacts. Walks one `@Document` root, resolved at construction from an optional root-type argument (`codespecs_prompt.md` §5). |
| `SpecGenerationUnits`, `SpecGenerationUnit`, `SpecGenerationUnitMapping` | The generation-unit register of a document (SOM §11.2): `specGenerationUnits` reads each unit (`SpecGenerationUnit`: id, kind, mappings per area, the standard emitters it ships), recognised by `@NoArtifact(generation)` as validation phase 8 recognises it; `specDefaultUnits` is the default destination of an area — the extract fills an entry's `units` from it when no section stores units. `SPEC_STANDARD_EMITTERS` lists the standard emitters (`openapi`, `jsonschema`, `icu`, `asyncapi`, `markdown`); phase 8 reports any other as `unitEmitterUnknown`. |
| `SpecImpactWalk`, `SpecImpactRootWalk`, `SpecImpactRow`, `SpecImpactRowKind`, `SpecImpactLevel`, `SpecImpactLevelDocument`, `SpecImpactFolder` | The impact walk of the `tom_specs` change mode: `specImpactWalk` lists every section of every document root of the model for a specification (a root without a document over an empty one) — section-id chain, class, fill state, value count, CodeSpecs routing — and an empty list of sections as a template `<list>/*`; `specImpactLevel` records how far the project has come from a listing of its spec root; `specImpactDocumentFiles` finds the current documents in that listing; `specImpactWalkMarkdown` writes the table. The routing verdict is shared with the extractor as `CodeSpecsRouting.codeSpecsClassRouting` / `codeSpecsFieldRouting`. Pure (no IO). |
| `SpecMarkdownTable` | `row` — the table row every Markdown writer of the runtime emits (SOM §11.4), in the compact style markdownlint asks for: one space either side of a cell, `\| \|` for an empty one. |
| `SpecValueMarkdown` | The canonical form of Markdown inside a value (SOM §11.3, *Markdown inside a value*): `specNormalizeValueMarkdown` (compact tables, `*` emphasis, `[ID]` references, lead-ins, `{name}` placeholders, autolinks, blank lines, list nesting; code, quotes, review marks and the codec's divs as written), `specValueIsMarkdown` (where it applies) and `specLinkValueReferences` (a rendition's `[ID]` as links). The codec stages, the editor stores and the review tools with a model mark Markdown values in this form. |
| `CodeSpecsGate`, `CodeSpecsGateReport`, `CodeSpecsGateCheckResult`, `CodeSpecsGateFinding`, `CodeSpecsGateCheck`, `CodeSpecsFieldRef`, `CodeSpecsRequiredArgument`, `CodeSpecsCarrier` | The Stage-A gate (`codespecs_prompt.md` §4, A1–A5) run as one over model, document, catalogue and DocSpecs schema: every check runs, a check that cannot run is reported not run, and the report carries the extracts when A3 passed. A4/A5 read the catalogue's optional `gate` tables. |
| `CodeSpecsExtract.fromYaml`, `CodeSpecsGateRecord`, `CodeSpecsGateEntry`, `CodeSpecsGateVerdict`, `CodeSpecsExtractSet`, `CodeSpecsExcludedArea`, `CodeSpecsRecordError` | Reading a Phase-4 run back: an extract file (the inverse of `toYaml`, refusing an unknown `formatVersion`), the Stage-B gate record `gate.verdicts.yaml` (read, checked, edited with `withVerdict`, written byte-stable) and a set of extracts scoped by that record (`fromFiles`, `fromDirectory`), with the excluded areas kept visible. |
| `SpecReviewAnnotations`, `SpecReviewAnnotation`, `SpecReviewAnnotationKind`, `SpecMarkSkip`, `SpecReleaseChangeMark`, `SpecChangeMarkedText` | Review annotations (SOM §11.9): comments, questions and their answers (team and individual), inline marks, in headlines too under `K_SPEC_HEADLINE_FIELD`, conflict blocks, change times and attribution. Release change marks (a mark followed by its change-item token `{#CHI-ITEM-3}`, SOM §11.9.3) are listed with their `changeItems`, validated and never decided in a review (accept all / reject all report them in `SpecMarkReport.skipped`, `SpecMarkSkip`; an explicit decision is refused); with a `changeWriter` (the five-argument constructor) an accepted proposal becomes a release change mark and `removeAllAnnotations` keeps the release change marks and refuses a conflict block; the static `changeMarkText` is the text level of the release write path, `acceptReleaseChangesText` / `rejectReleaseChangesText` / `releaseCleanText` / `hasReleaseChangeMarks` / `applyInlineMarksText(value, accept, skipReleaseChanges)` read a value as the release has it, `formatChangeToken` / `changeTokenProblem` write and check the token. |
| `SpecReviewMerge`, `SpecReviewMergeResult`, `SpecReviewMergeReport`, `SpecReviewMergeOptions` | Team review (SOM §11.9.8): `SpecReviewMerge.mergeReviews` merges the returned copies of a round into one document (or Markdown file) with votes, individual answers and conflict blocks. |
| `SpecAnswers`, `SpecAnswerExtract`, `SpecAnswerEntry` | A review round's answers (SOM §11.9.7): `extractAnswers` and `renderAnswers` (`answers.md`). |
| `SomMetaTree`, `SomMetaNode`, `SomMetaKind`, … | The metadata tree the YAML codec and the facade navigate by. |
| `SomMetaBridge` | `buildSomMetaTree` — the metadata tree of a model, for one root or all. |
| `SpecMetaDiff` | `somMetaNodeDiff` — the first difference between two metadata trees (form fields compared with their `code` and `multiParagraph` flags). |
| `SpecSectionId`, `SpecSectionIdCollision` | List-item section ids: `generateListItemSectionId`, `effectiveListItemSectionId`. |
| `SpecSerializationOrder` | The model's member order, which every codec writes in. |
| `DocSpecsDocument`, `DocSpecsValidator`, `DocSpecsViolation` | DocSpecs Markdown documents: the schema-free parse (`DocSpecsDocument.parse`) and the schema check, with the nine reading-notation rules (`new DocSpecsValidator(schema, true)`: scanned per form-field value, unknown kinds and classless divs reported); it reads the reading view's form tables, list bodies (`refs`, `records`), section tables (headed `TomSpecField` or `DocSpecsField`, any case) and styled-div headings; a stripped rendition's readable header and appendix are skipped. |
| `SpecDocumentStrip`, `SpecStripOptions`, `SpecStripTextResult`, `SpecStripPiece`, `SpecAppendixEntry`, `SpecStripUsageError`, `SpecStripResult`, `SpecStripValueRef`, `SpecStrippedValue`, `SpecStripKept`, `SpecStripFinding`, `SpecReadableHeader`, `SpecReadableSource` | Stripped renditions (SOM §11.10): `SpecDocumentStrip.stripNotationText` drops, unmarks or moves to an appendix the secondary prose of named kinds of one value (`SpecStripOptions.fromNames`), reporting the removed pieces with their UTF-16 offsets; `SpecDocumentStrip.strip` strips a whole document with the emptying rule and writes its readable rendition, the readable header (`SpecReadableHeader`) and the appendix *Notes* included (`SpecStripResult`); dropping or unmarking `linked` / `derived` leaves the markers / generated parts out. |
| `SpecStripMerge`, `SpecStripMergeOptions`, `SpecStripMergeResult`, `SpecStripMergedValue`, `SpecStripMergeRefusal`, `SpecStripValueMerge`, `SpecStripMergePlaced`, `SpecStripMergeConflict` | The merge back (SOM §11.10): `SpecStripMerge.mergeStrippedValue` merges one edited value onto its original, `SpecStripMerge.merge` an edited `.readable.md` onto its document — pieces put back or placed, conflicts and refused edits reported, a stale original merged three ways from the original at the export (`SpecStripMerge.gitShowFile` reads it from git; `SpecStripMergeResult.report()`, `exitCode()`). `SpecStripMergeOptions.changes` writes the merge as release change marks. |
| `SpecNotation`, `NotationScan`, `NotationElement`, `NotationFinding`, `NotationFindingCode` | The reading notation's scanner (DocSpecs Reading Notation): `SpecNotation.scanNotation` returns a value's divs, spans and citations (`NotationElement`, UTF-16 ranges) and the notation's findings (`NotationFinding`, `NotationFindingCode`, `notationSeverity`), which the DocSpecs validator reports as rules; `registeredNotationKinds`. |
| `SpecEmbeddedContent`, `SpecEmbeddedBlock`, `SpecEmbeddedParse`, `SpecEmbeddedCheck`, `SpecEmbeddedFinding` | Embedded YAML sections (DocSpecs *Embedded YAML*, SOM §11.3 rule 7): a `format: yaml` section type's `content:` block, or a member annotated `@ContentType('Embedded', …)` (`SpecEmbeddedContent.ofField`), the section's one fenced `yaml` block, the value read into the JSON data model with each node's line (YAML 1.2 core schema, aliases expanded, dates kept as strings, a non-string key an error; no external library), and the checks the DocSpecs validator and validation phase 11 report — shape, item key, schema — under the `embedded…` rules (`SpecEmbeddedCheck.checkStored` for a stored value). |
| `SpecEmbedded`, `SpecEmbeddedBinding`, `SpecEmbeddedException`, `SpecSchemaView` | Embedded sections, the SOM side (SOM §11.3 rule 7, SOM §12.3 rule 8): `SpecEmbedded.embedded` / `setEmbedded` / `embeddedEntry` (also `SpecDocument` methods) read, write canonically and address (`DEPCH#DEP-3`, `specEmbeddedSectionId`) an embedded member — the content node is the YAML list or mapping itself; `writeEmbeddedYaml` / `embeddedYamlLines` write a value canonically (keys in the schema's order from `embeddedSchemaView`, block style, quoting only where YAML needs it — `isEmbeddedBlockString`, `embeddedDoubleQuoted`); `SpecEmbeddedBinding` (`SpecDocument.embeddedBinding()`, set by `SpecDocument.fromYaml` when the tree holds an embedded member) routes every `setContent` of an embedded member through the canonical writing or refuses it (`SpecEmbeddedException`: `code`, `path`, `findings`); `embeddedCanonicalText` keeps a carried-over value canonical. |
| `SpecSchemaResolver`, `SpecResolvedSchema`, `SpecJsonSchemaChecker`, `SpecJsonSchemaResult`, `SpecJsonSchemaError`, `SpecJsonSchemaUnsupported` | Where an embedded section's JSON Schema is found (override folders by `$id`, then the bundled copies; paths relative to the DocSpecs schema's folder, `file:` URIs; never the network) and the hand-written checker of the keywords the reference supports, with its error order, JSON paths and unsupported-keyword reports. `new DocSpecsValidator(schema, resolver)` uses it. |
| `SpecBundledSchemas` | Generated, not edited: `SpecBundledSchemas.SCHEMAS`, the published `change-report`, `dependency-change` and `todo` schemas the resolver finds by `$id`, byte for byte (`dependency-change` and `todo` 1.0 to 1.4), written by `tom_som_conformance/tool/bundle_embedded_schemas.dart` from `tom_binaries/schemas/`. |
| `SpecChangeItems`, `SpecChangeItemRef` | The change items of a release as the documents name them (SOM §11.2 `changes`): `CHI-ITEM-<n>` or `<version>:CHI-ITEM-<n>` (`CHANGE_ITEM_PATTERN`, `SpecChangeItemRef.parse`), the release version pattern (`RELEASE_VERSION_PATTERN`), and `changesProblem` — why a heading's change ids are no list of distinct change items (`changesMalformed`). |
| `SpecRelease`, `SpecReleasePart`, `SpecChangeItem`, `SpecDefectDetail`, `SpecDependencyChange`, `SpecSyncPoint`, `SpecDeliveryRecord`, `SpecDeliveredItem`, `SpecProvider`, … | The release document `PRM` read with its Solution Blueprint (`tom_specs_model_rules.md` §2.7): `SpecRelease.read(set)` answers typed views of the release (with its taken-in releases, replays and owed replays), its change set, providers, dependency changes (from the embedded `DEPCH` member; the JSON key `interface` is `SpecDependencyChange.interfacePath`), synchronization points, impact set and delivery record; every value as written, each view with `toJson()`. |
| `SpecReleaseChecks`, `SpecReleaseFinding`, `SpecReleaseFindingCode`, `SpecReleaseSeverity` | The checks of a release: `releaseChecks(set, atGate)` (references resolve, categories fit the kind by `RELEASE_CATEGORY_TABLE` / `releaseCategoryCondition`, a category C feature not blocked, every heading change id names an item of the change set or a qualified taken-in item, a category F item complete at a gate, delivered only when the delivery record's conditions hold) and `releaseLineFindings(releases)` (version and base rules, one release in work per line), sorted by code, then path, field, concerns and message. |
| `SpecChangeWriter`, `SpecChangeMarks`, `SpecChangeContext`, `SpecChangeMode`, `SpecChangeRefusal`, `SpecChangeRefusalCode` | The write path of a release in work (SOM §11.9.3 *Release change marks*, SOM §11.2 `changes`): `SpecChangeContext` (the change items, author and time a write is attributed to), `SpecChangeWriter` (values marked against their round original, structure recorded in the heading change ids, `releaseView` / `adopt` for whole operations), `SpecChangeMarks.specChangeMode` / `specReleaseOfPrm` (whether a release marks its writes) and `SpecChangeRefusal` (`releasedFolder`, `noActiveChangeItems`, `changeItemInvalid`, `reviewMarkInTheWay`). See *Writing in a release* below. |
| `SpecVersionCompare`, `SpecVersionComparison`, `SpecVersionChange`, `SpecVersionChangeKind`, `SpecEmbeddedChange` | The comparison of two versions of one document (`tom_specs_release_cycles.md` §RCY-MRK-RND): `compareSpecVersions` by document path — sections, list items matched by section id, form fields added, removed, moved and changed, a changed text's word diff; `diffEmbeddedValues` / `embeddedValuesEqual` compare embedded YAML by key; `specCompareViewText`, `specRoundOriginalText`, `specListItemSectionId`, `specListOfItem`. |
| `SpecDiff`, `SpecDiffDocument`, `SpecDiffChange`, `SpecDiffChangeKind`, `SpecDiffMarks`, `SpecDiffRefusal`, `SpecDiffRefusalCode` | The semantic diff of two document sets (RC-T1): `specDiff(model, from, to, ...)` — fragments assembled first, document by document, every change `added`, `removed`, `moved` or `changed` with its old and new value, the word diff and its section's heading change ids, embedded values by entry, different model stamps as added / removed, the marks modes `accept` / `reject` / `keep`, a subtree — and `specDiffMarkdown`, the report. |
| `SpecThreeWayMerge`, `SpecThreeWayOptions`, `SpecThreeWayResult`, `SpecThreeWayReport`, `SpecThreeWayConflict`, `SpecThreeWayChange`, `SpecThreeWayRename` | The three-way merge of two versions against their common base, on the review merge engine (`SpecReviewMerge`): `mergeThreeWay` — added, removed and moved list items and sections, embedded YAML merged by key, conflicts written as `X-<n>` blocks whose targets include `<path> codeSpec` / `<path> units` (applied by `SpecReviewAnnotations`) — and `splitIntoFragments`. |
| `SpecRoundEnd`, `SpecChangeReport`, `SpecRoundChange`, `SpecRoundSection`, `SpecRemovedMarks`, `SpecPlanningWrite`, `SpecRoundEndRefusal`, `SpecRoundEndRefusalCode`, … | The end of a review round (`tom_specs_change_report.md`): `roundEnd` — the round change report's data and its `change-report/1.0` DocSpecs Markdown with the embedded YAML section, then every inline change mark removed while reviewers' proposals stay; `baseToReleaseReport`, `specRoundEndRelease`, `specSectionChain`; `SpecDepUpdate.specPlanningWrites` (the planning writes of a dependency-changes value). |
| `SpecSectionHistory`, `SpecSectionRound`, `SpecSectionHistoryRefusal`, `SpecSectionHistoryRefusalCode` | `sectionHistory`: one section's history through a release, round by round, from the round change reports. |
| `SpecReleaseReport`, `SpecReleaseArtefactPart`, `SpecEscapedChange` | `releaseReport`: a release's change report — the round reports, the base-to-release report, the completeness check and the generated artefacts' changes. |
| `SpecTakeIn`, `SpecTakeInSide`, `SpecTakeInMark`, `SpecTakeInOverlap`, `SpecTakeInResult`, `SpecTakeInRefusal`, `SpecTakeInRefusalCode` | `takeIn`: another line's released release taken into a release in work — change marks naming qualified items (`1.4.1:CHI-ITEM-2`), conflicts as `X-<n>` blocks, the overlap with an impact set; `takeInFlowsForward`. |
| `SpecReleaseFolder`, `SpecReleaseFolderBase`, `SpecReleaseFolderRefusal`, `SpecReleaseFolderRefusalCode` | `createReleaseFolder`: a release's documents and `PRM` from its base release's (or the initial development's); `compareReleaseVersions`, `releaseVersionBump`. |
| `SpecImpactSet`, `SpecImpactVerdicts`, `SpecImpactVerdict`, `SpecImpactVerdictKind`, `SpecImpactFinding`, `SpecImpactFindingCode`, `SpecImpactTestMapping`, `SpecImpactSetRefusal`, `SpecImpactSetRefusalCode` | `impactSet`: a release's impact set from its impact walk and verdicts, with its size measure; `impactEvaluationMarkdown`, `readImpactTestsMap`, `codeSpecsIrDocument`. |
| `SpecChangeSet`, `SpecChangeSetOp`, `SpecChangeSetOpResult`, `SpecChangeSetResult`, `SpecChangeSetError`, `SpecChangeSetRefusalCode` | `applyChangeSetOps`: a release's change set planned — items added, removed, moved, confirmed — in its `PRM`. |
| `SpecReplay`, `SpecReplayResult`, `SpecReplayedItem`, `SpecOweReplayResult`, `SpecOwedReplayState`, `SpecReplayRefusal`, `SpecReplayRefusalCode` | `replay` (another line's released release replayed onto a new patch release), `oweReplay`, `owedReplayStates`; the release part's `owedReplays` (`SpecOwedReplay`). |
| `SpecSyncCheck`, `SpecSyncResult`, `SpecSyncSectionResult`, `SpecSyncVerdict`, `SpecSharedSection`, `SpecResolvedSection`, `SpecSectionExtract`, … | `syncCheck`: a release's shared sections against a partner's, one verdict per section; `sharedSectionsOf`, `resolveSharedSection`, `sharedSectionValues`, `sectionExtract`, `alignExtract`. |
| `SpecConsolidate`, `SpecConsolidation`, `SpecConsolidatedItem`, `SpecConsolidatedEntry`, `SpecNotDelivered`, `SpecConsolidationFinding`, `SpecConsolidationFindingCode` | `consolidate`: a major of a product over its released releases — what each delivered and what not, the open dependency changes, the findings; `releaseMinorLine`, `TAKEN_ITEM_STATUSES` (the registry ids: `SpecReleaseChecks.releaseRegistryIds`). |
| `SpecMajorBaseline`, `SpecBaselineDocument`, `SpecBaselineStatus`, `SpecDroppedRevision`, `SpecMajorBaselineRefusal`, `SpecMajorBaselineRefusalCode`, `SpecClarification*` | `majorBaseline`: the history reset of a new major (the baseline revision entry, the dropped entries); `revisionListPath`, `specItemIdOf`, `releaseMajorOf`, `baselineEntryId`; the clarification merge `clarificationWorklist`, `testMappingsOfBacklinks`, `checkClarifications` (`SpecClarificationFindingCode`, `SpecClarificationOutcome`). |
| `SpecReleaseViews`, `SpecReleaseView`, `SpecReleaseViewItem`, `SpecReleaseViewLater`, `SpecReleaseViewState`, `SpecReleaseNotes`, `SpecTrace`, `SpecTraceState`, … | `releaseViewFeatures`, `releaseView` (the documents as a release delivers them), `releaseNotes`, `specTrace` (a change item to its sections, codeSpecs, tests, implementation and verification). |
| `SpecDefectTools`, `SpecCriterion` | `specCriteria`: every criterion and example of a document (the lists `CRITERION_LISTS`), for the defect checks. |
| `SpecDepCheck`, `SpecDepCheckOptions`, `SpecDepCheckResult`, `SpecDepCheckFinding`, `SpecDepCheckCode`, `SpecDepTodo`, `SpecDepTodoProcess` | `checkDependencies`: the dependency double check (`tomspecs :spec-dep-check`) — a release's `PRM` (its dependency changes and change items) against a todo snapshot (`SpecDepTodo.fromJson`), read-only; the options `otherReleases`, `excusedEntries`, `gate`, `prmFile`, `integrationAt` (and `unreadable`); `phaseAfterGate`, `DEP_FRAGMENT_MEDIA_TYPE`, `DEP_AGREED_FLOW_STATUSES`, `OPEN_TODO_STATUSES`. |
| `SpecDepUpdate`, `SpecDepUpdateOptions`, `SpecDepUpdatePlan`, `SpecDepUpdateResult`, `SpecDepUpdateRefusal`, `SpecDepProposalKind` | `planDependencyUpdate` and `applyDependencyUpdate`: the dependency update (`tomspecs :spec-dep-update`) — the back-sync of the filed todos into the `PRM`'s dependency changes (`generated`, `state`, `plannedAvailability`, `providerRelease`, `providerReleaseStatus`), the todos to file per provider kind, the double check, the derived takeable features and ready stages, and the proposals for a person (`SpecDepProposalKind`: `interfaceChanged`, `negotiationOutcome`, `bodyRefresh`, `memberAdded`, `todoDeleted`); the options `ownerQuest`, `prmSource`, `interfaceBodies`, `providerReleases`, `phaseDates` (and the check's); the plan `dependency-update-plan/1.0` (`SpecDepUpdatePlan.toJson`: create, update, place, proposals, messages, derived, prmWrites, check); `SpecDepUpdateResult.writeTo` (`setEmbedded`, no change marks); the refusals `embeddedParse`, `embeddedSchema`, `appliedInvalid`; `depUpdateIdStem`, `depGroupTrackingStatus`, `specPlanningWrites` (the round end's planning writes) and the constants (`DEP_UPDATE_PLAN_FORMAT`, `DEP_UPDATE_PLAN_VERSION`, `DEP_UPDATE_PLAN_SCHEMA_ID`, `DEP_UPDATE_APPLIED_FORMAT`, `DEP_TRACKING_FLOW`, `DEP_UPDATE_ON_EVENT`, `DEP_CHANGES_MEDIA_TYPE`, `DEP_PLANNING_PLACES`, `DEP_ENTRY_STATES`, …). |
| `SpecCandidatesSync`, `SpecCandidatesSyncOptions`, `SpecCandidatesSyncPlan` | `planCandidatesSync`: the candidates sync (`tomspecs :spec-candidates-sync`) — the plan that keeps a product's candidates group level with the Solution Blueprint's deferred features and the features of its stage plan not delivered by a released `PRM` nor in the scope of a release in work, over the product's releases (`SpecRelease`) and a todo snapshot (`SpecDepTodo`); the options `quest`, `product`, `blueprintSource` (and `releases`, `todos`); the plan `candidates-sync-plan/1.0` (`SpecCandidatesSyncPlan.toJson`: ensureGroups, create, update, move, cancel, findings, releases, candidatesGroup, idStem; `isEmpty`); `candidatesSyncIdStem`, `candidatesFileOf` and the constants (`CANDIDATES_SYNC_PLAN_FORMAT`, `CANDIDATES_SYNC_PLAN_VERSION`, `CANDIDATES_SYNC_PLAN_SCHEMA_ID`, `CANDIDATE_FLOW`, `CANDIDATE_FLOW_ACCEPTED`, `CANDIDATE_CATEGORY_FEATURE`, `CANDIDATE_CLOSED_STATUSES`). |
| `SpecSchemaValidation` | `validateSpecDocument` — the DocSpecs schema tier over a document's Markdown rendition. |
| `Yaml` | The YAML reader the codec uses (`Yaml.parse`, typed for the review pass, SOM §12.5). |

## Quick start

```java
import tom_som_runtime.SpecDocument;

SpecDocument doc = new SpecDocument();
doc.setContent("SBP/content", "A platform that unifies our order systems.");
System.out.println(doc.content("SBP/content"));
// A platform that unifies our order systems.
```

## Usage

### The generic path

Load the exported class graph, then resolve paths against it — no generated
classes involved:

```java
SpecModel model = SpecModel.fromJson(Json.parseObject(metaJson));
SpecReflection reflection = new SpecReflection(model);

System.out.println(reflection.resolve("SBP/content") != null);
// true
System.out.println(SpecValidator.validateDocument(model, doc).isEmpty());
// true
```

### Writing in a release

Once a release is in work, every change a writer makes to its documents is a
release change mark naming the change items it serves (SOM §11.9.3, *Release
change marks*), and the section the changed value belongs to — not its
parents — collects the items in its heading change ids (SOM §11.2
`changes`). `SpecChangeWriter` is the one write path:

```java
SpecChangeWriter writer =
    SpecChangeWriter.forRelease(
        doc,
        SpecChangeMarks.specReleaseOfPrm(model, prm),
        new SpecChangeContext(List.of("CHI-ITEM-3"), "agent_spec_author", null),
        false,
        model,
        null); // null: the release writes plain
if (writer != null) {
  writer.setContent("SBP/SCOPE", "Sessions expire after 15 minutes.");
  // Sessions expire after {~~ 30 ~> 15 ~~}{@agent_spec_author …}{#CHI-ITEM-3} minutes.
}
```

- **When it marks** (`SpecChangeMarks.specChangeMode`): a release `inWork`,
  its kind not `initial`, with a change set. The initial development, a
  planned release and one without a change set write plain (`forRelease`
  answers null); a `released` or `withdrawn` one refuses every write
  (`releasedFolder`) unless `allowReleased`. A context without items is
  refused (`noActiveChangeItems`), an item of neither form too
  (`changeItemInvalid`).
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
  `deriveFields`, `backfill`, `prefill`, `renameId` and `SpecStripMerge.merge`
  take a `SpecChangeContext` (`changes`) and do this; `SpecEditor` and
  `SpecReviewAnnotations` take the writer itself.

A release change mark is never decided in a review (accept all and reject all
report it as skipped, `changeMark`; an explicit decision is refused). With a
`changeWriter`, `decideMarks`, `acceptAllMarks` and `removeAllAnnotations`
write an accepted proposal as a release change mark; `removeAllAnnotations`
keeps the release change marks and refuses a conflict block.

### Zero external dependencies

The build host carries only the JDK (`javac`/`java`) — no Maven, Gradle, JUnit,
SnakeYAML, or Gson. The runtime therefore ships **hand-rolled, dependency-free**
`Json` and `Yaml` parsers (the constrained docspecs subset), and the conformance
suite is a plain-Java `main()` (`ConformanceRunner`) rather than a JUnit harness.

### Building and running the tests

Correctness is defined by the shared, language-agnostic conformance corpus in
[`tom_som_conformance/corpus`](../tom_som_conformance), generated from the Dart
reference. This port is validated against the exact same goldens every other port
uses (`SOM §19`):

```bash
./build_jar.sh        # JDK-only jar build
javac -Xlint:all -d build src/tom_som_runtime/*.java tests/ConformanceRunner.java tests/CaseDocuments.java tests/*CaseRunner.java
java -cp build ConformanceRunner ../tom_som_conformance/corpus   # → "OK: N checks passed"
testkit :test         # conformance + the per-module suites
```

The runner asserts byte-for-byte equality of the YAML and Markdown encodings, the
document round-trips, the Markdown→memory landing, the reflection / validation /
operations behaviour, and the Phase-4 CodeSpecs extracts (exit 0 on success).

The section-automation tables of this port run in the same runner: the
link readers and the place / filter grammar (`link_reader_cases.json`),
`validateLinks` (`link_validation_cases.json`), the typed inline marks (the
`typedCases` of `inline_mark_cases.json` / `change_mark_cases.json`), the
document set with `syncReport` and `renameId` (`document_set_cases.json`),
`deriveFields` (`derive_cases.json`), `prefill` and `backfill`
(`prefill_cases.json`, `backfill_cases.json`), the rendition's navigation
and generated parts (`link_rendition_cases.json`, and the schema tier over the
real model's renditions with and without them, `uam_requirements_cut.json`),
a document set rendered together (`set_rendition_cases.json`) —
over the fixture model `corpus/links.meta.json` and, for the cases naming it,
the real model of `tom_som_dart_v0/meta/`. `SpecPlaceTest`,
`SpecLinkValidatorTest`, `SpecDocumentSetTest`, `SpecDeriveFieldsTest`,
`SpecPrefillBackfillTest`, `SpecDocumentMarkdownLinkedTest` and
`SpecDocumentMarkdownGeneratedTest` hold the Java surface around them.

The runner also replays every case of `embedded_cases.json`
(`tests/EmbeddedCaseRunner.java`), of `release_check_cases.json`
(`tests/ReleaseCaseRunner.java`) and of `release_mark_cases.json` and
`change_write_cases.json` (`tests/ChangeMarkCaseRunner.java`), each writing
its outcome log to `tom_som_conformance/golden/<area>/java.log` (`embedded`,
`release`, `release_marks`, `change_write`; `UPDATE_EMBEDDED=1`,
`UPDATE_RELEASE=1`, `UPDATE_CHANGE_MARKS=1` rewrite them) and checking it
byte for byte against the committed file and against `dart.log`. Each runner
also runs alone (`java -cp build EmbeddedCaseRunner`, …).

The document-level release tools have a runner per table, each replaying every
case and writing `golden/<table>/java.log` (`UPDATE_<TABLE>=1` or
`UPDATE_CORPUS=1` rewrite it): `DiffCaseRunner` (`diff`), `ThreeWayMergeCaseRunner`
(`three_way_merge`), `RoundEndCaseRunner` (`round_end`), `SectionHistoryCaseRunner`
(`section_history`), `TakeInCaseRunner` (`take_in`), `ReleaseFolderCaseRunner`
(`release_folder`), `ImpactSetCaseRunner` (`impact_set`), `ReleaseReportCaseRunner`
(`release_report`), `ChangeSetCaseRunner` (`change_set`), `ReplayCaseRunner`
(`replay`), `SyncCheckCaseRunner` (`sync_check`), `ConsolidateCaseRunner`
(`consolidate`), `MajorBaselineCaseRunner` (`major_baseline`),
`ClarificationCaseRunner` (`clarification`), `ReleaseViewsCaseRunner`
(`release_views`), `DefectCriteriaCaseRunner` (`defect_criteria`) and
`DepCheckCaseRunner` (`dep_check`), `DepUpdateCaseRunner` (`dep_update`) and
`CandidatesSyncCaseRunner` (`candidates_sync`); the case
documents are built by `tests/CaseDocuments.java`. The conformance runner runs
them all, so its build names them:
`javac -Xlint:all -d build src/tom_som_runtime/*.java tests/ConformanceRunner.java tests/CaseDocuments.java tests/*CaseRunner.java`.
`SpecEmbeddedTest`, `SpecChangeItemsTest` and `SpecChangeMarksTest` hold the
Java surface around them.

## Architecture

```text
        typed path                          generic path
   tom_som_java_v0        ─────▶   SomNode / SomScalar / SomList
            │                                   │
            └───────────────┬───────────────────┘
                            ▼
                      SpecDocument         sparse, path-keyed value stores
                            │
        ┌───────────────────┼────────────────────┐
        ▼                   ▼                    ▼
  SpecReflection       SpecEditor          SpecDocumentYaml
  SpecQueryEngine      SpecValidator       SpecDocumentMarkdown
        │
        ▼
     SpecModel  ◀── meta/spec_model.meta.json
```

| Type | Responsibility |
| --- | --- |
| `SpecDocument` | The sparse, path-keyed store of a document's content, form and list values. |
| `SpecDocumentAssembly` | One document from fragments written in parallel (`SpecDocument.assemble`) — refusing any place two fragments both write. |
| `SpecModel` | The exported class graph — roots, classes, fields, annotations. |
| `SpecReflection` | Resolves and enumerates paths against the model without reading values. |
| `SpecEditor` | Typed edits over any path, driven by the meta-model rather than by generated classes. |
| `SpecNodeCreator` | The creation gate — a document may only grow in ways the model permits. |
| `SpecValidator` | The instance tier: a filled document's values checked against the model; `validateLinks`, the link checks of one document (`tom_specs_model_rules.md` §9.7). |
| `SpecPlace`, `SpecPlaceFilter` | The place and filter grammar the link annotations are written in, resolved without reading a value. |
| `SpecDocumentSet`, `SpecDeriveFields`, `SpecPrefill`, `SpecBackfill` | The documents of a project side by side: the shared places compared (`syncReport`), an id renamed everywhere (`renameId`), a document's derived places written (`deriveFields`), the Blueprint into a new Phase 3 document (`prefill`) and the accepted Phase 3 end state back (`backfill`). |
| `SpecDocumentYaml` | Byte-stable `*.tomspecs.yaml` encode/decode. |
| `SpecDocumentMarkdown` | DocSpecs-conform Markdown export, parse and round-trip. |
| `SpecQueryEngine` | Lexical/structural search over a document, matching with `SomTextPattern`. |
| `CodeSpecsExtractor` | The Phase-4 extract generator — one verbatim, cited extract per CodeSpecs area. |
| `SpecGenerationUnit` | One generation unit of a document's register, with its mapping per area and its standard emitters (`SpecGenerationUnits.specGenerationUnits`). |
| `SpecImpactWalk` | The impact walk of a specification — every section of every document root, with its fill state and CodeSpecs routing, and the project's level. |
| `CodeSpecsExtractSet` | The extracts of one run read back and scoped by their gate record. |
| `CodeSpecsGate` | The Stage-A gate — A1–A5 over model, document, catalogue and schema, all run, none failing fast. |
| `SomNode` / `SomScalar` / `SomList` | The editing-facade base types the generated `tom_som_java_v0` classes extend. |

## Ecosystem

```text
  tom_specs_model ──▶ tom_specs_clitool ──tomspecs :som-generate──▶ tom_som_java_v0
   (the model)          (the generator)                     (typed facade)
                                                                  │ depends on
                                                                  ▼
                                                     tom_som_java_runtime  ← this package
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
| [tom_som_java_v0](../tom_som_java_v0) | The generated typed facade over this runtime — the normal path. |
| [tom_som_dart_runtime](../tom_som_dart_runtime) | The Dart reference this port transcribes. |
| [tom_som_conformance](../tom_som_conformance) | The shared corpus and the cross-language drivers that run every port against it. |

## Status

Version **1.31.1**, tracking the TomSpecs model version. Requires JDK ≥ 17
(verified with `javac`/`java` 21).
`testkit :test` runs its suites and the conformance runner against the shared
corpus; the counts are in its output, not here.
