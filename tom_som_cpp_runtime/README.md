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
| `spec_document.cpp` | A sparse in-memory document — values keyed by section path. |
| `spec_document_assembly.cpp` | Assembling one document from fragments written in parallel (`SpecDocument::assemble`, `assembleSpecDocuments`) — a refusing merge of the plain-data stores: any place two fragments both write is a `SpecAssemblyOverlap`, and an assembly with an overlap yields no document. |
| `spec_typed_values.cpp` | Parse/format at the store boundary — the one place the text form of an `int` / `double` / `num` / `bool` / enum-name is decided; a value holding inline marks reads as its old value (`somTypedReading`). |
| `spec_editor.cpp` | The generic meta-model-driven modification API (`SpecEditor`) — typed edits over any path, without a generated facade. |
| `spec_validator.cpp` | Validates a document's values against the model; a typed value or reference holding inline marks is read as its old value (SOM §11.9.3), a `countOf` target as a `SpecPlaceFilter`. `specDerivedNumbers` gives the value every `countOf`, `productOf` and `rankOf` field calls for. `validateDocument` runs the ten phases of SOM §9, the link checks of `validateLinks` as phases 9 and 10, then the review annotations. |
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
| `spec_document_yaml.cpp` | Byte-stable `*.tomspecs.yaml` codec (`SOM §12`). |
| `spec_document_markdown.cpp` | Meta-data-driven Markdown import/export codec (`SOM §11`): the emitter writes the reading view's form, record and section tables, reference lines and heading anchors (SOM §11.4, §11.5), a value no cell holds as a `Field:` paragraph, and with `markdownExportRootWithOptions` styled-div headings below level six and a readable header (SOM §11.1, §11.2), the file stem and document files of links to another document root, and the navigation and generated parts on or off; the parser reads that layout (a form or section table's field column headed `TomSpecField`, which the emitter writes, or `DocSpecsField`, any case), styled-div headings and the older `Field:` lines, removes the `linked` marker and the generated blocks, skips a readable header and stops at the appendix marker; an import accepting rejections keeps each rejected block as a `rejected` div for review (SOM §11.7). |
| `spec_document_markdown_linked.cpp` | The rendition's navigation, internal to the codec (`src/spec_document_markdown_internal.hpp`): qualified anchors from one anchor walk, the `linked` marker's entries `Also in`, `Summary of`, `Summarised in`, `Derived from`, `Extracted from`, `Copy of`, `Copied to` (SOM §11.11), the summary rows' `Id` links. |
| `spec_document_markdown_generated.cpp` | The rendition's generated parts, internal to the codec: the requirement views' tables in `derived` blocks (SOM §11.12), and the headings they force out. |
| `som_facade.cpp` | Editing-facade base types (`SomNode`, `SomList`, `joinPath`, `checkSomModelVersion`) for the generated `tom_som_cpp_v0`. |
| `yaml.cpp` | Hand-rolled, dependency-free reader for the constrained docspecs YAML subset. |
| `som_json.cpp` | Hand-rolled, dependency-free JSON reader/encoder. |
| `som_util.cpp` | Small numeric/string helpers. |
| `spec_review_annotations.cpp` | Review annotations (SOM §11.9): comments, questions and their answers (team and individual), inline marks, conflict blocks, change times and attribution (`SpecReviewAnnotations`). |
| `spec_review_merge.cpp` | Team review (SOM §11.9.8): `mergeReviews` merges the returned copies of a round into one document (or Markdown file) with votes, individual answers and conflict blocks. |
| `spec_answers.cpp` | A review round's answers (SOM §11.9.7): `extractAnswers` and `renderAnswers` (`answers.md`). |
| `spec_meta.cpp` | The metadata tree types (`SomMetaTree`, `SomMetaNode`, …) the YAML codec and the facade navigate by. |
| `spec_meta_bridge.cpp` | `somBuildMetaTree` — the metadata tree of a model, for one root or all. |
| `spec_meta_diff.cpp` | `somMetaNodeDiff` — the first difference between two metadata trees, or `""`. |
| `spec_section_id.cpp` | List-item section ids: `specGenerateListItemSectionId`, `specEncodeTwoLetterDate`, `specSectionIdPatternPrefix`. |
| `spec_serialization_order.cpp` | `SpecSerializationOrder` — the model's member order (`orderKey`, `orderPaths`), which every codec writes in. |
| `docspecs_validator.cpp` | DocSpecs Markdown documents: the schema-free parse (`DocSpecsDocument`) and the schema check (`DocSpecsValidator`; its `tomSpecs` flag for a TomSpecs rendition), the reading notation's nine rules included; it reads the reading view's form tables (the field column headed `TomSpecField` or `DocSpecsField`, any case), list bodies (`refs`, `records`), section tables and styled-div headings, and the rendition's `linked` marker and generated blocks as no text. A section type with `format: yaml` and a `content:` block is an embedded YAML section, checked by `spec_embedded` under the seven `embedded…` rules (`embeddedComments` a warning, `DocSpecsViolation::isWarning`); the validator takes a `SpecSchemaResolver` for its JSON Schemas. |
| `spec_embedded.cpp` | Embedded YAML sections, the DocSpecs side (SOM §11.3 rule 7; DocSpecs specification, *Embedded YAML*): the `content:` block (`SpecEmbeddedContent::fromDocSpecs`), the one fenced `yaml` block (`findEmbeddedYamlBlock`), a YAML 1.2 core-schema reader into the JSON data model with each node's line by JSON Pointer and the first comment line (`parseEmbeddedYaml`), and the checks (`checkEmbeddedYaml`, `checkEmbeddedValue`: shape, item key, schema). The SOM document API of embedded members (setEmbedded, canonical writing) is not ported. |
| `spec_json_schema.cpp` | The JSON Schemas of embedded sections: `SpecSchemaResolver` (override folders by `<id>/<version>/<id>.schema.json`, paths relative to `baseDir`, `file:` URIs, bundled copies passed as a map — this runtime ships none) and `SpecJsonSchemaChecker` (the keywords the bundled schemas use; others reported as unsupported; `missingReference`), `specJsonPath`. |
| `spec_document_strip.cpp` | Stripped renditions (SOM §11.10): `stripNotationText` drops, unmarks or moves to an appendix the secondary prose of named kinds of one value (`SpecStripOptions::fromNames`), reporting the removed pieces with their offsets (`SpecStripTextResult`, `SpecStripPiece`, `SpecAppendixEntry`); `SpecDocumentStrip::strip` strips a whole document with the emptying rule and writes its readable rendition, the readable header (`SpecReadableHeader`) and the appendix *Notes* included (`SpecStripResult`). |
| `spec_document_merge.cpp` | The merge back of an edited stripped rendition (SOM §11.10): `mergeStrippedValue` puts one value's removed pieces back into its edited text (placed pieces, conflicts); `SpecStripMerge::merge` merges an edited readable rendition onto its document — the switches from the readable header, a stale original merged three ways from a base (`SpecStripMerge::gitShowFile`), structural edits refused, the result checked (`SpecStripMergeResult`, `exitCode()`). |
| `spec_notation.cpp` | The reading notation's scanner (DocSpecs Reading Notation RN-1 to RN-13): `scanNotation` returns a value's fenced divs, bracketed spans and citation shapes, nested, with UTF-16 offsets, and its findings (`NotationScan`, `NotationElement`, `NotationFinding`). |
| `spec_schema_validation.cpp` | `validateSpecDocument` — the DocSpecs schema tier over a document's Markdown rendition. |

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
./run_conformance.sh # same as `make test`, via the wrapper script
./run_tests.sh       # conformance + the per-module suites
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

The corpus directory can be overridden:

```sh
make test CORPUS=/path/to/corpus
./run_conformance.sh /path/to/corpus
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

Version **1.13.9**, tracking the TomSpecs model version. Requires a C++17
compiler. Covered by 24 test files; the conformance runner reports
**OK: 4555 checks passed** and `./run_tests.sh` is green.
