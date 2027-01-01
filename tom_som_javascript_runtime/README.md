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
| `spec_bundled_schemas.js` | Generated, not edited: `specBundledJsonSchemas`, the published `change-report`, `dependency-change` and `todo` schemas the runtime resolves by `$id`, byte for byte — the TypeScript runtime's `spec_bundled_schemas.ts` literal, which `tom_som_conformance/tool/bundle_embedded_schemas.dart` writes from `tom_binaries/schemas/`. |
| `release/spec_change_items.js` | The change items of a release as the documents name them (SOM §11.2 `changes`): `CHI-ITEM-<n>` or `<version>:CHI-ITEM-<n>` (`K_CHANGE_ITEM_PATTERN`, `SpecChangeItemRef.parse`), the release version pattern (`K_RELEASE_VERSION_PATTERN`), and `changesProblem` — why a heading's change ids are no list of distinct change items (`changesMalformed`). |
| `release/spec_release.js` | The release document `PRM` read with its Solution Blueprint (`tom_specs_model_rules.md` §2.7): `SpecRelease.read(set)` answers typed views of the release (`SpecReleasePart`, with `takenIn`, `replays` and `owedReplays`), its change set (`SpecChangeItem`, `SpecDefectDetail`), providers, dependency changes (`SpecDependencyChange`, from the embedded `DEPCH` member), synchronization points, impact set and delivery record (`SpecDeliveryRecord`, `SpecDeliveredItem`); every value as written. |
| `release/spec_release_checks.js` | The checks of a release: `releaseChecks(set, { atGate })` (references resolve, categories fit the kind by `K_RELEASE_CATEGORY_TABLE`, a category C feature not blocked, every heading change id names an item of the change set or a qualified taken-in item, a category F item complete at a gate, delivered only when the delivery record's conditions hold) and `releaseLineFindings(releases)` (version and base rules, one release in work per line), as `SpecReleaseFinding`s sorted by code, then path, field, concerns and message. |
| `release/spec_change_marks.js` | The write path of a release in work (SOM §11.9.3 *Release change marks*, SOM §11.2 `changes`): `SpecChangeContext` (the change items, author and time a write is attributed to), `SpecChangeWriter` (values marked against their round original, structure recorded in the heading change ids, `releaseView` / `adopt` for whole operations), `specChangeMode` / `specReleaseOfPrm` (whether a release marks its writes) and `SpecChangeRefusal` (`releasedFolder`, `noActiveChangeItems`, `changeItemInvalid`, `reviewMarkInTheWay`). See *Writing in a release* below. |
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
the committed file and against `dart.log`. The conformance suite is a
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

Version **1.32.0**, tracking the TomSpecs model version. Requires Node.js ≥ 18
(verified with Node 22.x). Covered by 21 test files; the conformance runner
reports **OK: 3033 checks passed** and `testkit :test` is green.
