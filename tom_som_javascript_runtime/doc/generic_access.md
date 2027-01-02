# Generic access — `tom_som_javascript_runtime`

The reflective, untyped half of the JavaScript SOM plane: the document as a
sparse path-keyed store, the model as data, and the question of when to prefer
this over the generated typed facade.

The object model, the two wire formats and the validator contract are the
**subject matter** and are owned by
[`som_multiplatform_spec_model.md`](../../tom_specs_model/doc/som_multiplatform_spec_model.md);
this guide cites it and never restates it. The typed half is
[`tom_som_javascript_v0/doc/tutorial.md`](../../tom_som_javascript_v0/doc/tutorial.md).

## Table of Contents

- [Overview](#overview)
- [Quick Start](#quick-start)
- [Core Components](#core-components)
- [Driving a document by path](#driving-a-document-by-path)
  - [Embedded members and heading change ids](#embedded-members-and-heading-change-ids)
  - [Release tools on document sets](#release-tools-on-document-sets)
- [The model as data](#the-model-as-data)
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
classes**. Those belong to `tom_som_javascript_v0`, which is a view over exactly the
store this package provides. Both halves address the same document; the
difference is only whether a member is named at compile time or resolved from a
string at run time.

Plain CommonJS with no build step and no runtime dependencies — `require` the package and the typed roots are there.

## Quick Start

```bash
npm install tom_som_javascript_runtime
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
| `SpecValidator` / `validateDocument` | The instance tier: a filled document's values checked against the model; its phases 9 and 10 are the link checks of `validateLinks` (SOM §9) |
| the YAML and Markdown codecs | `*.tomspecs.yaml` and DocSpecs markdown, byte-stable across all nine languages; the emitter writes the reading view's form, record and section tables and reference lines with an anchor in every heading (SOM §11.2, §11.4, §11.5), and the parser reads them as well as the older `Field:` lines; an import accepting rejections keeps each rejected block as a `rejected` div for review (SOM §11.7); the emitter writes a stripped rendition's readable header and styled-div headings on request, and the parser reads them back and stops at its appendix (SOM §11.1, §11.2); the emitter qualifies the anchors below a list item and in a `@SameAs` copy, follows each markable heading with its `linked` marker and opens the requirement views with their generated `derived` tables (SOM §11.2, §11.11, §11.12; options `linkedMarkers`, `generatedParts`), and the parser removes marker and tables |
| `mergeStrippedValue`, `SpecStripMerge` | The merge back (SOM §11.10): an edited value, or a whole edited `.readable.md`, merged onto the original with every stripped piece put back; conflicts and refused structural edits reported, a stale original merged three ways from the original at the export (`SpecStripMerge.gitShowFile`) |
| `stripNotationText`, `SpecDocumentStrip` | Stripped renditions (SOM §11.10): one value, or a whole document into a `.readable.md` with its readable header and appendix, secondary prose dropped, unmarked or moved to the appendix per kind (`SpecStripOptions.fromNames`); dropping or unmarking `linked` / `derived` leaves the markers / generated parts out |
| `DocSpecsValidator` | The DocSpecs schema tier over Markdown: sections, forms and texts, the reading view's form tables, `refs` / `records` list bodies, section tables and styled-div headings, and the reading notation's rules |
| `scanNotation` | The reading notation of one text value: its divs, spans and citations and the notation's findings, which the DocSpecs validator reports as rules |
| the editing-facade bases | What the generated `tom_som_javascript_v0` types extend |

The full catalogue is the [README](../README.md); this guide is about using
them.

## Driving a document by path

A facade is a view; the document is the value. Reach past the typed types whenever a path is computed rather than known — both sides address exactly the same store.

```javascript
const m = require('tom_som_javascript_v0');
const { SpecDocument, yamlEncode } = require('tom_som_javascript_runtime');

const doc = new SpecDocument();
doc.setContent(
  'SBP/content', 'A platform that unifies our fragmented order systems.');

// A repeated section: append an item, then fill a content leaf under it.
const item = doc.addListItem('SBP/currentLandscape/CUOPME-OPER-LST');
doc.setContent(`\${item}/content`, 'Average order turnaround: 4.2 days.');

// The whole document serializes to the canonical wire format.
console.log(yamlEncode(doc, m.d00SolutionBlueprintMetaTree, '1.0'));
```

The path grammar is the model's: a root segment, then a member per level, with
list items addressed by the path the store hands back when you append. Nothing
here needs a generated class, which is why this half of the plane is what
tooling reaches for.

### Embedded members and heading change ids

An embedded member (SOM §11.3 rule 7) holds a YAML value checked against a
JSON Schema — the release document's dependency changes (`DEPCH`) are one.
The store keeps its canonical YAML text; `embedded` reads the value (arrays,
`Map`s, scalars), `setEmbedded` checks a value against its schema (found by
`$id` in the override folders, then in the bundled copies) and writes it
canonically, and `embeddedEntry` addresses one entry by its item key:

```javascript
const path = 'PRM/dependencyChanges/content';
console.log(doc.embeddedEntry(path, 'DEP-1', { model }).get('title'));
// Tenant export API in tom_core

const deps = doc.embedded(path); // an array of Maps, in the order written
deps[0].set('title', 'Tenant export API');
doc.setEmbedded(path, deps, { model }); // checked, then written canonically
```

A document read with `SpecDocument.fromYaml` from a tree holding an embedded
member is bound (`embeddedBinding`): every later `setContent` of such a member
is written canonically or refused with a `SpecEmbeddedException`. The heading
change ids of a release (SOM §11.2 `changes`) are a store of their own:
`changes(path)`, `setChanges(path, items)` and `changesPaths`.

### Release tools on document sets

The release tools of `tom_specs_release_cycles.md` work on the documents
given to them, by name, and answer data: reading folders, git versions and
writing files stay with `tomspecs`. Each throws its own refusal
(`SpecDiffRefusal`, `SpecRoundEndRefusal`, `SpecTakeInRefusal`, …) with a
`code` from its refusal-code object.

| Function | Answers |
| --- | --- |
| `specDiff`, `specDiffMarkdown` | The semantic diff of two document sets by document path, and its report |
| `compareSpecVersions` | Two versions of one document compared value by value |
| `mergeThreeWay`, `splitIntoFragments` | The three-way merge against a common base, conflicts as `X-<n>` blocks; a merged document cut back into its fragments |
| `roundEnd`, `baseToReleaseReport` | The round change report (`change-report/1.0`) and the documents with their release change marks removed |
| `sectionHistory`, `SpecChangeReport.read` | One section's history through a release's round reports |
| `takeIn`, `replay`, `oweReplay`, `owedReplayStates` | Another line's release taken in or replayed, and the replays a release owes |
| `createReleaseFolder`, `impactSet`, `releaseReport`, `applyChangeSetOps` | A release folder from its base, the impact set, the release's change report, the change set written |
| `syncCheck`, `sharedSectionsOf`, `sectionExtract` | The cross-product check over shared sections |
| `consolidate`, `majorBaseline`, `clarificationWorklist`, `checkClarifications` | The consolidation of a major, its history reset and the clarification merge |
| `releaseView`, `releaseNotes`, `specTrace`, `specCriteria` | Release views, notes and traces, and the criteria the defect tools map to tests |

```javascript
const { SpecDocument, buildSomMetaTree, specDiff, specDiffMarkdown } = require('tom_som_javascript_runtime');

const tree = buildSomMetaTree(model, 'D00SolutionBlueprint');
const before = SpecDocument.fromYaml(yaml, tree);
const after = SpecDocument.fromYaml(yaml, tree);
after.setContent('SBP/content', 'The Tom UAM Solution Blueprint, cut further.');

const diff = specDiff(model, {
  from: new Map([['a.sbp.tomspecs.yaml', before]]),
  to: new Map([['a.sbp.tomspecs.yaml', after]]),
});
for (const d of diff.documents) for (const c of d.changes) console.log(c.kind, c.path);
// changed SBP/content
console.log(specDiffMarkdown(diff)); // # Specification Diff ...
```

## The model as data

The exported class graph answers "what *can* the model hold?" with no document values involved — enumerate roots and fields, or resolve a concrete path to the model node it lands on (`SOM §7`).

```javascript
const fs = require('fs');
const { SpecModel, SpecReflection } =
  require('tom_som_javascript_runtime');

const model = SpecModel.fromJson(
  JSON.parse(fs.readFileSync('meta/spec_model.meta.json', 'utf8')));
const reflection = new SpecReflection(model);

for (const root of reflection.roots) {
  console.log(reflection.rootSegment(root), root.title);
}

const res = reflection.resolve('SBP/currentLandscape/content');
console.log(`kind=\${res.kind}  valueLeaf=\${res.isValueLeaf}`);
```

This is the surface that makes generic editing safe rather than blind: before
writing to a path you can ask whether the model has one, what kind of node it
is, and whether it is a value leaf.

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
API_DOCS_TARGETS=javascript_runtime buildkit :pipeline api-references
```

That renders it with `typedoc`. The reasoning behind not committing it, and
the per-language generator notes, are in
[`som_toolchains.md`](../../tom_specs_model/doc/som_toolchains.md),
"Documentation generation".

## Error Handling

Failures `throw`. `validateDocument` returns an array instead; an empty array is the pass.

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
