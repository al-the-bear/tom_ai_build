# Generic access — `tom_som_cpp_runtime`

The reflective, untyped half of the C++ SOM plane: the document as a
sparse path-keyed store, the model as data, and the question of when to prefer
this over the generated typed facade.

The object model, the two wire formats and the validator contract are the
**subject matter** and are owned by
[`som_multiplatform_spec_model.md`](../../tom_specs_model/doc/som_multiplatform_spec_model.md);
this guide cites it and never restates it. The typed half is
[`tom_som_cpp_v0/doc/tutorial.md`](../../tom_som_cpp_v0/doc/tutorial.md).

## Table of Contents

- [Overview](#overview)
- [Quick Start](#quick-start)
- [Core Components](#core-components)
- [Driving a document by path](#driving-a-document-by-path)
- [The model as data](#the-model-as-data)
- [Embedded members and heading change ids](#embedded-members-and-heading-change-ids)
- [When to prefer the generic path](#when-to-prefer-the-generic-path)
- [Building and testing](#building-and-testing)
- [The API reference](#the-api-reference)
- [Error Handling](#error-handling)
- [Best Practices](#best-practices)

## Overview

A TomSpecs document is **sparse and path-keyed**: a value lives under the
globally-unique section-id path it belongs to, and an absent key means "no
value" rather than an empty one. This package is that store, plus everything
that is the same in every language — the codecs, the validator, the reflection
surface and the editing tiers.

It holds **no document values of its own** and contains **no generated typed
classes**. Those belong to `tom_som_cpp_v0`, which is a view over exactly the
store this package provides. Both halves address the same document; the
difference is only whether a member is named at compile time or resolved from a
string at run time.

Idiomatic C++17 with RAII throughout — the document is a value that must outlive every facade bound to it, and getters return `std::string` by value, so there is nothing to free.

## Quick Start

```bash
make install (then compile against pkg-config `tom_som_cpp_runtime`)
```

Most consumers depend on the typed facade, which pulls this in. Depend on it
directly when you drive documents by path — tooling, migration, bulk edits, or
anything that computes the path rather than knowing it.

## Core Components

| Type | Role |
| --- | --- |
| `SpecDocument` | The sparse, path-keyed store of content, form and list values |
| `SpecModel` | The exported class graph — roots, classes, fields, annotations |
| `SpecReflection` | Resolves and enumerates paths against the model **without reading values** |
| `validateDocument` (`SpecValidationError`) | The instance tier: a filled document's values checked against the model; a typed value or reference holding inline marks is read as its old value (SOM §11.9.3); its phases 9 and 10 are the link checks of `validateLinks` (SOM §9) |
| `validateLinks` | The link checks of one document (`tom_specs_model_rules.md` §9.7): derived values against their sources, summaries against their detail lists, each end of a link against the other, ids named in a text against the link rows, `@SameAs` copies against their holders |
| `SpecDocumentSet`, `syncReport` | A project's documents read side by side, one per root: the places a Phase 3 document shares with the Blueprint compared pair by pair, the summaries and inverses across two documents checked; `renameId` renames an id in every document at once |
| `deriveFields`, `prefill`, `backfill` | The writes of section automation: a document's derived places, a Phase 3 document started from the Blueprint, the accepted Phase 3 end state carried back into it |
| `SpecPlace`, `SpecPlaceFilter` | The place and filter grammar the link annotations are written in, resolved under an anchor without reading a value; the typed link readers (`syncedWith()`, `summaryOf()`, `derivedFrom()`, `extractsLinks()`, `sameAs()` on a class or a field, the form-field `derivedFrom` / `inverseOf` / `summaryOf`) read its annotations |
| the YAML and Markdown codecs | `*.tomspecs.yaml` and DocSpecs markdown, byte-stable across all nine languages; the emitter writes the reading view's form, record and section tables and reference lines (SOM §11.4, §11.5), the qualified anchors and the `linked` marker after a markable heading (SOM §11.2, §11.11) and the requirement views' generated tables in `derived` blocks (SOM §11.12) — `SpecMarkdownExportOptions` turns the marker and the generated parts off (`linkedMarkers`, `generatedParts`) and names the files links to another document root point to (`fileStem`, `documentFiles`) — and the parser reads the tables and the older `Field:` lines and removes the marker and the generated blocks; an import accepting rejections keeps each rejected block as a `rejected` div for review (SOM §11.7) |
| `DocSpecsValidator` | The DocSpecs schema check of a rendition, in the `Field:` layout and in the reading view's tables, list bodies and styled-div headings; the `linked` marker and the generated blocks are no text |
| `stripNotationText` | The strip of one text value (SOM §11.10): secondary prose of named kinds dropped, unmarked or moved to an appendix, with the pieces removed |
| `SpecDocumentStrip` | The strip of a document (SOM §11.10): every value stripped into a copy; given a model, the emptying rule, the list items left empty removed, and the readable rendition — the readable header after the docspec line (`SpecReadableHeader`, SOM §11.1), styled-div headings below level six with `headingDivs`, the appendix *Notes* after `<!-- readable-appendix -->`, no `linked` marker or generated parts when `linked` / `derived` is dropped or unmarked — checked to read back and to add no finding |
| `SpecStripMerge` | The merge back (SOM §11.10): an edited readable rendition merged onto its document, every piece the strip removed put back (`mergeStrippedValue` for one value); a stale original merged three ways from its base, structural edits refused, conflicts and placed pieces reported, `exitCode()` 0 or 1 |
| `scanNotation` | The reading notation of one text value: its divs, spans and citations and the notation's findings, which the DocSpecs validator reports as rules |
| the editing-facade bases | What the generated `tom_som_cpp_v0` types extend |

The full catalogue is the [README](../README.md); this guide is about using
them.

## Driving a document by path

A facade is a view; the document is the value. Reach past the typed types whenever a path is computed rather than known — both sides address exactly the same store.

```cpp
#include "tom_som_cpp_runtime.hpp"
#include "tom_som_cpp_v0_meta.hpp"

som::SpecDocument doc;
doc.setContent("SBP/content",
               "A platform that unifies our fragmented order systems.");

// A repeated section: append an item, then fill a content leaf under it.
const std::string item =
    doc.addListItem("SBP/currentLandscape/CUOPME-OPER-LST");
doc.setContent(som::joinPath(item, "content"),
               "Average order turnaround: 4.2 days.");

// The whole document serializes to the canonical wire format.
std::string err;
std::optional<std::string> yaml = som::encodeYaml(
    doc, tom_som_v0_meta::d00SolutionBlueprintMetaTree(), "1.0", &err);
std::cout << *yaml;
```

The path grammar is the model's: a root segment, then a member per level, with
list items addressed by the path the store hands back when you append. Nothing
here needs a generated class, which is why this half of the plane is what
tooling reaches for.

## The model as data

The exported class graph answers "what *can* the model hold?" with no document values involved — enumerate roots and fields, or resolve a concrete path to the model node it lands on (`SOM §7`).

```cpp
#include "tom_som_cpp_runtime.hpp"

std::string err;
std::unique_ptr<som::SpecModel> model = som::SpecModel::fromJsonStr(data, &err);
som::SpecReflection ref(*model);

// The roots are model data; the reflection resolves paths against them.
for (const som::SpecRoot& root : model->roots) {
  std::cout << som::SpecReflection::rootSegment(root) << "  " << root.title
            << "\n";
}

std::optional<som::SpecResolution> res =
    ref.resolve("SBP/currentLandscape/content");
std::cout << "kind=" << res->kind << "  valueLeaf=" << res->isValueLeaf()
          << "\n";
```

This is the surface that makes generic editing safe rather than blind: before
writing to a path you can ask whether the model has one, what kind of node it
is, and whether it is a value leaf.

The links between places (`tom_specs_model_rules.md` §9.7) are model data too:
the readers return them typed, and a place resolves to where its value is stored
— list items below the anchor written `<list>-*` — again without a document.
`validateLinks` then holds a document to them. `validateDocument` runs these
checks as its phases 9 and 10 (SOM §9), so a caller that wants both calls
`validateDocument` alone.

```cpp
if (const som::SpecClass* cls = model->classNamed("AcceptanceCriteriaList")) {
  if (std::optional<som::SpecSync> sync = cls->syncedWith()) {
    std::cout << sync->document << "\n";  // the root it is kept in sync with
  }
}

// Throws som::SpecPlaceError (problem() names why) when it does not resolve;
// tryResolve answers unset instead.
som::SpecPlaceResolution r =
    som::SpecPlace::parse("FRED.description").resolve(ref, "SBP");
std::cout << r.kind << " " << r.path << " " << r.field() << "\n";
// formField SBP/introductionAndScope/requirements/functionalRequirements/FRE-REQU-LST-*/FRED description

for (const som::SpecValidationError& e : som::validateLinks(*model, doc)) {
  std::cout << e.code << " " << e.path << " " << e.message << "\n";
}
```

Across documents, a `SpecDocumentSet` holds one copy of each and compares
them without assembling them; `deriveFields` writes what the link checks found
missing.

```cpp
// Throws som::SpecDocumentSetError (refusal names why) when the documents make
// no set: two of one root, one of no root or of two, unpairable positions.
som::SpecDocumentSet set(*model, {{"blueprint.tomspecs.yaml", bp},
                                  {"requirements.tomspecs.yaml", req}});
som::SpecSyncReport report = som::syncReport(set);  // every pair
for (const som::SpecSyncFinding& f : report.findings) {
  std::cout << som::specSyncCodeName(f.code) << " " << f.message << "\n";
}

som::SpecDeriveOptions options;  // plain values, in place
som::SpecDeriveResult derived = som::deriveFields(*model, doc, options);
std::cout << derived.changes.size() << " places written\n";
```

## Embedded members and heading change ids

Two stores of `SpecDocument` hold more than a string.

An **embedded member** (SOM §11.3 rule 7) is a value whose model field is
annotated `@ContentType('Embedded', …)` — the release document's dependency
changes, `DEPCH`, are one. It is stored as its canonical YAML text and read as
JSON data:

| Call | Does |
| --- | --- |
| `som::specEmbedded(doc, path)` / `doc.embedded(path)` | The member's value as `som::Json` (nullopt when empty) |
| `som::specSetEmbedded(doc, path, value)` / `doc.setEmbedded(path, value)` | Writes the value canonically: keys in the schema's order (`SpecSchemaView`), strings quoted as the writing rules say |
| `som::specEmbeddedEntry(doc, "DEPCH#DEP-3")` / `doc.embeddedEntry(...)` | One list entry by its item key (`specEmbeddedSectionId`) |
| `doc.embeddedBinding()` | The `SpecEmbeddedBinding` of a document read from YAML holding embedded members: every write of such a member is made canonical, or refused with a `SpecEmbeddedException` (`code`, `path`, `findings`) |

`SpecEditor::setEmbeddedValue(path, json)` writes one through the editor,
checked against its schema (`setSchemas`: the bundled copies by default).
`validateDocument(model, doc, schemas)` checks every embedded member as phase
11, each finding with its `line` inside the YAML.

The **heading change ids** of a release (SOM §11.2 `changes`) are the change
items a section's heading collects, `CHI-ITEM-<n>` or
`<version>:CHI-ITEM-<n>`:

```cpp
doc.setChanges("SBP/SCOPE", std::vector<std::string>{"CHI-ITEM-3"});
std::optional<std::vector<std::string>> ids = doc.changes("SBP/SCOPE");
for (const std::string& p : doc.changesPaths()) { /* ... */ }
```

They are written as `changes="CHI-ITEM-3"` in the Markdown heading and as the
list `changes:` after `units` in YAML; `som::changesProblem` says why a list is
malformed (`changesMalformed`). A release in work writes them through
`SpecChangeWriter` (the README, *Writing in a release*); `SpecEditor` takes one
with `setChanges`.

## When to prefer the generic path

| Prefer the **typed facade** when | Prefer the **generic store** when |
| --- | --- |
| The section is known at authoring time | The path is computed, or comes from data |
| You want the compiler to catch a typo | You are walking every section of a document |
| You are writing application code | You are writing tooling, a migration or a bulk edit |
| The document root is fixed | The root varies, or several are handled uniformly |

The two are not alternatives at run time — the facade *is* a view over this
store, so a program can use both on one document and see one set of values. The
choice is per call site, not per program.

## Building and testing

```bash
testkit :test
```

Every SOM package carries that same script, whatever the ecosystem underneath,
and [`tom_som_conformance`](../../tom_som_conformance) aggregates all eighteen —
which is also what proves this port reads a document identically to the other
eight. The per-language toolchain is
[`som_toolchains.md`](../../tom_specs_model/doc/som_toolchains.md).

## The API reference

The full generated reference lives in `build/api_doc/` and is **not
committed** — it is output, and it regenerates:

```bash
cd ../tom_specs_clitool
API_DOCS_TARGETS=cpp_runtime buildkit :pipeline api-references
```

That renders it with `doxygen`. The reasoning behind not committing it, and
the per-language generator notes, are in
[`som_toolchains.md`](../../tom_specs_model/doc/som_toolchains.md),
"Documentation generation".

## Error Handling

A fallible call returns `std::optional` and writes to a `std::string* err`; only the version check throws. `content()` on the generic store returns `const std::string*`, which is how "unset" is distinguished from "empty".

The generic path has one failure mode the typed path does not:

| Symptom | Cause |
| --- | --- |
| A read returns nothing | The path is absent from the document — **or** it names a section the model does not have. The store cannot tell you which |
| The encoder reports a value it cannot place | The document holds a path the metadata tree does not describe |
| Validation reports an error the typed path would not have allowed | The generic store accepts any path; validation is where that is caught |

That first row is the price of the generic path, and the reason to resolve a
path against `SpecReflection` before writing to it: a typo and a genuinely empty
section are indistinguishable afterwards.

## Best Practices

- **Resolve before you write.** `SpecReflection` turns "did I spell it right?"
  into a question with an answer.
- **Treat an absent value and an absent path as different questions.** The store
  answers the first; only the model answers the second.
- **Pin the runtime and the facade together.** They carry the same version
  because they are generated from one model.
- **Use the generic path for tooling, the typed path for application code.** The
  choice is per call site.
- **Validate after a bulk edit.** The generic store accepts paths the model does
  not have; validation is the check that catches it.
- **Regenerate the API reference rather than looking for it in the repo.** It is
  deliberately not committed.

---

Back to the [documentation index](index.md).
