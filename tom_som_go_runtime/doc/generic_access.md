# Generic access — `tom_som_go_runtime`

The reflective, untyped half of the Go SOM plane: the document as a
sparse path-keyed store, the model as data, and the question of when to prefer
this over the generated typed facade.

The object model, the two wire formats and the validator contract are the
**subject matter** and are owned by
[`som_multiplatform_spec_model.md`](../../tom_specs_model/doc/som_multiplatform_spec_model.md);
this guide cites it and never restates it. The typed half is
[`tom_som_go_v0/doc/tutorial.md`](../../tom_som_go_v0/doc/tutorial.md).

## Table of Contents

- [Overview](#overview)
- [Quick Start](#quick-start)
- [Core Components](#core-components)
- [Driving a document by path](#driving-a-document-by-path)
- [The model as data](#the-model-as-data)
- [Embedded members and heading change ids](#embedded-members-and-heading-change-ids)
- [The release tools](#the-release-tools)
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
classes**. Those belong to `tom_som_go_v0`, which is a view over exactly the
store this package provides. Both halves address the same document; the
difference is only whether a member is named at compile time or resolved from a
string at run time.

Go versions live in VCS tags rather than a manifest, so each module also carries an in-source `Version` constant, and the generator writes a `require` plus a local `replace` so the module builds both standalone and in-repo.

## Quick Start

```bash
go get github.com/al-the-bear/tom_ai_build/tom_som_go_runtime@v1.1.0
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
| `ValidateDocument` (`SpecValidationError`) | The instance tier: a filled document's values checked against the model; a typed value or reference holding inline marks is read as its old value (SOM §11.9.3); its phases 9 and 10 are the link checks of `ValidateLinks` (SOM §9) |
| `ValidateLinks` | The link checks of one document (`tom_specs_model_rules.md` §9.7): derived values against their sources, summaries against their detail lists, each end of a link against the other, ids named in a text against the link rows, `@SameAs` copies against their holders |
| `SpecPlace`, `SpecPlaceFilter` | The place and filter grammar the link annotations are written in, resolved under an anchor without reading a value; the typed link readers (`SyncedWith`, `SummaryOf`, `DerivedFrom`, `ExtractsLinks`, `SameAs`, the form-field `DerivedFrom` / `InverseOf` / `SummaryOf`) are on the model's classes, fields and form fields |
| `DeriveFields` | The derived places of one document written (`tom_specs_model_rules.md` §9.7), plain or as inline marks under review; `DryRun` answers the changes on a copy |
| `SpecDocumentSet`, `SyncReport`, `RenameID` | The documents of a project read side by side, one per root: the places a Phase 3 document shares with the Blueprint compared, the links across two documents checked, an id renamed in every document at once |
| `Prefill`, `Backfill` | The Blueprint into a new Phase 3 document, and the accepted Phase 3 end state back into the Blueprint |
| the YAML and Markdown codecs | `*.tomspecs.yaml` and DocSpecs markdown, byte-stable across all nine languages; the emitter writes the reading view's form, record and section tables and reference lines with an anchor in every heading (SOM §11.2, §11.4, §11.5), and the parser reads them as well as the older `Field:` lines; an import accepting rejections keeps each rejected block as a `rejected` div for review (SOM §11.7); the emitter qualifies the anchors below a list item and in a `@SameAs` copy, follows each markable heading with its `linked` marker and opens the requirement views with their generated `derived` tables (SOM §11.2, §11.11, §11.12; fields `LinkedMarkers`, `GeneratedParts`), and the parser removes marker and tables |
| `DocSpecsValidator` | The DocSpecs schema check of a rendition, in the `Field:` layout and in the reading view's tables, list bodies and styled-div headings, skipping a stripped rendition's readable header and appendix |
| `ScanNotation` | The reading notation of one text value: its divs, spans and citations and the notation's findings, which the DocSpecs validator reports as rules |
| `StripNotationText` | The strip of one value (SOM §11.10): the secondary prose of named kinds dropped, unmarked or moved to an appendix, with the pieces that went (UTF-16 offsets); `SpecStripOptionsFromNames` reads the kind names |
| `SpecDocumentStrip{}.Strip` | The strip of a whole document (SOM §11.10): every content value, form field and stored headline stripped into a copy; given a model, the emptying rule, the list items left empty removed, the appendix numbered through the rendition and the readable rendition (readable header, styled-div headings, appendix *Notes*) checked to read back and validate (`SpecStripResult`); dropping or unmarking `linked` / `derived` leaves the markers / generated parts out |
| `MergeStrippedValue`, `SpecStripMerge{}.Merge` | The merge back of an edited stripped rendition (SOM §11.10): one value's pieces put back, placed after an edit or reported as a conflict (`SpecStripValueMerge`); a whole readable rendition merged onto its document, three-way from a base when the original is stale (`GitShowFile` reads a commit's file), structural edits refused, the merged document checked to strip back to the edited text and to add no finding (`SpecStripMergeResult`) |
| the editing-facade bases | What the generated `tom_som_go_v0` types extend |

The full catalogue is the [README](../README.md); this guide is about using
them.

## Driving a document by path

A facade is a view; the document is the value. Reach past the typed types whenever a path is computed rather than known — both sides address exactly the same store.

```go
import (
	"fmt"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
	somv0 "github.com/al-the-bear/tom_ai_build/tom_som_go_v0"
)

doc := som.NewSpecDocument()
doc.SetContent("SBP/content",
	"A platform that unifies our fragmented order systems.")

// A repeated section: append an item, then fill a content leaf under it.
item := doc.AddListItem("SBP/currentLandscape/CUOPME-OPER-LST")
doc.SetContent(item+"/content", "Average order turnaround: 4.2 days.")

// The whole document serializes to the canonical wire format.
yaml, err := som.EncodeYaml(doc, somv0.D00SolutionBlueprintMetaTree, "1.0")
if err != nil {
	panic(err)
}
fmt.Print(yaml)
```

The path grammar is the model's: a root segment, then a member per level, with
list items addressed by the path the store hands back when you append. Nothing
here needs a generated class, which is why this half of the plane is what
tooling reaches for.

## The model as data

The exported class graph answers "what *can* the model hold?" with no document values involved — enumerate roots and fields, or resolve a concrete path to the model node it lands on (`SOM §7`).

```go
data, err := os.ReadFile("meta/spec_model.meta.json")
if err != nil {
	panic(err)
}
model, err := som.SpecModelFromJSON(data)
if err != nil {
	panic(err)
}
reflection := som.NewSpecReflection(model)

for _, root := range reflection.Roots() {
	fmt.Println(reflection.RootSegment(root), root.Title)
}

res := reflection.Resolve("SBP/currentLandscape/content")
fmt.Printf("kind=%s  valueLeaf=%v\n", res.Kind, res.IsValueLeaf())
```

This is the surface that makes generic editing safe rather than blind: before
writing to a path you can ask whether the model has one, what kind of node it
is, and whether it is a value leaf.

The links between places (`tom_specs_model_rules.md` §9.7) are model data too:
the readers return them typed, and a place resolves to where its value is stored
— list items below the anchor written `<list>-*` — again without a document.
`ValidateLinks` then holds a document to them. `ValidateDocument` runs these
checks as its phases 9 and 10 (SOM §9), so a caller that wants both calls
`ValidateDocument` alone.

```go
if sync := model.Classes["AcceptanceCriteriaList"].SyncedWith(); sync != nil {
	fmt.Println(sync.Document) // the root it is kept in sync with
}

place, err := som.ParseSpecPlace("FRED.description")
if err != nil {
	panic(err)
}
r, err := place.Resolve(reflection, "SBP")
if err != nil {
	panic(err)
}
fmt.Println(r.Kind, r.Path, r.Field())
// formField SBP/introductionAndScope/requirements/functionalRequirements/FRE-REQU-LST-*/FRED description

for _, e := range som.ValidateLinks(model, doc) {
	fmt.Println(e.Code, e.Path, e.Message)
}
```

Across documents, the set compares what a Phase 3 document shares with the
Blueprint; `DeriveFields` writes a document's derived places:

```go
set, err := som.NewSpecDocumentSet(model, []som.SpecNamedDocument{
	{Name: "sbp.tomspecs.yaml", Document: sbp},
	{Name: "rsp.tomspecs.yaml", Document: rsp},
})
if err != nil {
	panic(err) // a *SpecDocumentSetError: two documents of one root, …
}
for _, f := range som.SyncReport(set, nil).Findings {
	fmt.Println(f.Code, f.Resolution, f.Message)
}

result := som.DeriveFields(model, rsp, som.SpecDeriveOptions{DryRun: true})
for _, c := range result.Changes {
	fmt.Println(c.Step, c.Kind, c.Path, c.Field, c.NewValue)
}
```

## Embedded members and heading change ids

Two stores of `SpecDocument` hold more than a string.

An **embedded member** (SOM §11.3 rule 7) is a value whose model field is
annotated `@ContentType('Embedded', …)` — the release document's dependency
changes, `DEPCH`, are one. It is stored as its canonical YAML text and read as
JSON data (`*som.YamlMap`, `[]interface{}`, strings, numbers, booleans, nil):

| Call | Does |
| --- | --- |
| `som.SpecEmbedded(doc, path)` / `doc.Embedded(path)` | The member's value and whether it holds one; a `*SpecEmbeddedException` when the stored text does not read |
| `som.SpecSetEmbedded(doc, path, value, model, schemas)` / `doc.SetEmbedded(...)` | Writes the value canonically: keys in the schema's order (`SpecSchemaView`), strings quoted as the writing rules say; refused with a `*SpecEmbeddedException` (`Code`, `Path`, `Findings`) when the value does not pass |
| `som.SpecEmbeddedEntry(doc, path, "DEP-3", model)` / `doc.EmbeddedEntry(...)` | One list entry by its item key (`DEPCH#DEP-3`, `SpecEmbeddedSectionID`) |
| `doc.EmbeddedBinding()` | The `SpecEmbeddedBinding` of a document read from YAML holding embedded members: every `SetContent` of such a member is made canonical, or refused with a `*SpecEmbeddedException` |

`SpecEditor.SetEmbeddedValue(path, value)` writes one through the editor,
checked against its schema (`Schemas`: the bundled copies by default).
`ValidateDocumentWithSchemas(model, doc, schemas)` checks every embedded member
as phase 11, each finding with its `Line` inside the YAML.

The **heading change ids** of a release (SOM §11.2 `changes`) are the change
items a section's heading collects, `CHI-ITEM-<n>` or
`<version>:CHI-ITEM-<n>`:

```go
doc.SetChanges("SBP/SCOPE", []string{"CHI-ITEM-3"})
ids, ok := doc.Changes("SBP/SCOPE")
for _, p := range doc.ChangesPaths() { /* ... */ }
```

They are written as `changes="CHI-ITEM-3"` in the Markdown heading and as the
list `changes:` after `units` in YAML; `som.ChangesProblem` says why a list is
malformed (`changesMalformed`). A release in work writes them through
`SpecChangeWriter` (the README, *Writing in a release*); `SpecEditor` takes one
in `Changes`.

## The release tools

The document-level release tools (`tom_specs_release_cycles.md`) work on
document sets handed to them — reading files, git revisions and folder layouts
is the `tomspecs` commands' part. Each answers a result with `ToJSON()` in the
Dart reference's key order, or a refusal error carrying its code.

| Call | Does |
| --- | --- |
| `som.CompareSpecVersions(from, to, model, view, schemas)` | Two versions of one document compared value by value (`SpecVersionComparison`): sections, list items matched by section id, form fields added, removed, moved, changed; a word-level text diff of content values; embedded YAML by key |
| `som.SpecDiffOf(model, from, to, opts)` | Two document sets compared by document path, fragments assembled first (`SpecDiff`); `SpecDiffMarkdown` writes the report |
| `som.MergeThreeWay(base, ours, theirs, opts)` | Two versions merged against their base (`SpecThreeWayResult`); a conflict is an `X-<n>` block; `SplitIntoFragments` cuts the result back into fragments |
| `som.RoundEnd(model, opts)` / `som.BaseToReleaseReport(model, opts)` | A round's change report (`change-report/1.0`) and the documents with their release change marks removed (`SpecRoundEnd`) |
| `som.ReadSpecChangeReport(...)`, `som.SectionHistory(...)` | One section's history over the round reports |
| `som.ReleaseReport(model, opts)` | A release's change report, its round reports and the base-to-release report |
| `som.TakeIn(model, req)` | Another line's released release taken into the release in work as release change marks naming qualified items |
| `som.Replay(model, req)`, `som.OweReplay(...)`, `som.OwedReplayStates(...)` | A released release replayed onto a new patch release; an owed replay recorded and settled |
| `som.CreateReleaseFolder(model, req)` | A release's folder contents from its base: the documents and the new `PRM` |
| `som.ApplyChangeSetOps(model, prm, ops, blueprint)` | Add, take, remove, drop and move on a change set, all or nothing |
| `som.Consolidate(releases)` | What a major's released releases delivered and what not |
| `som.SyncCheck(ours, partner, product, agreed, only)` | The shared sections against a partner's, one `SpecSyncVerdict` each |
| `som.CheckDependencies(release, opts)` | The dependency double check: the `PRM`'s dependency changes and change items against a todo snapshot (`SpecDepTodo`), one `SpecDepCheckFinding` each; `PhaseAfterGate` |
| `som.PlanDependencyUpdate(release, opts)`, `som.ApplyDependencyUpdate(release, applied, opts)` | The dependency update: the plan (`SpecDepUpdatePlan`, `dependency-update-plan/1.0`) of what to file, the back-sync of the filed todos into the entries, the derived features and stages, the proposals; `SpecDepUpdateResult.WriteTo` writes the planning state; `SpecPlanningWrites` |
| `som.PlanCandidatesSync(blueprint, model, opts)` | The candidates sync: the plan (`SpecCandidatesSyncPlan`, `candidates-sync-plan/1.0`) that keeps a product's candidates group level with the Blueprint's open scope — the groups to ensure, the candidates to create, update, move and cancel, the findings; `IsEmpty`, `CandidatesSyncIDStem`, `CandidatesFileOf` |
| `som.ImpactSet(in)` | A release's impact set and its size measure |
| `som.MajorBaseline(model, in)` | The history reset of a new major; `ClarificationWorklist` / `CheckClarifications` the clarification merge |
| `som.ReleaseView(...)`, `som.ReleaseNotes(...)`, `som.SpecTraceOf(...)` | The documents as a release delivers them, its notes, a change item's trace |
| `som.SpecCriteria(docs)` | Every acceptance criterion and example, in document order |

Where a Go name takes another form than the Dart one: `SpecDiffOf` is Dart's
`specDiff` and `SpecTraceOf` its `specTrace` (the result types hold the
plain names), `SpecReleaseViewResult` is Dart's class `SpecReleaseView`
(`SpecReleaseView` is the release's view of a document in the write path).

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
API_DOCS_TARGETS=go_runtime buildkit :pipeline api-references
```

That renders it with `go doc`. The reasoning behind not committing it, and
the per-language generator notes, are in
[`som_toolchains.md`](../../tom_specs_model/doc/som_toolchains.md),
"Documentation generation".

## Error Handling

Errors are values, never panics: every fallible call returns `(T, error)`. The generic store returns **comma-ok** (`value, ok := doc.Content(path)`) where the typed facade returns a plain string — the distinction is "is it set?" versus "give me the value".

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
