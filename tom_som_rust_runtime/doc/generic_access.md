# Generic access — `tom_som_rust_runtime`

The reflective, untyped half of the Rust SOM plane: the document as a
sparse path-keyed store, the model as data, and the question of when to prefer
this over the generated typed facade.

The object model, the two wire formats and the validator contract are the
**subject matter** and are owned by
[`som_multiplatform_spec_model.md`](../../tom_specs_model/doc/som_multiplatform_spec_model.md);
this guide cites it and never restates it. The typed half is
[`tom_som_rust_v0/doc/tutorial.md`](../../tom_som_rust_v0/doc/tutorial.md).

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
classes**. Those belong to `tom_som_rust_v0`, which is a view over exactly the
store this package provides. Both halves address the same document; the
difference is only whether a member is named at compile time or resolved from a
string at run time.

The crate has no third-party dependencies — only the runtime crate — and because `cargo package` requires every dependency to carry a version, the `path` dependency on the runtime also pins the model version.

## Quick Start

```bash
cargo add tom_som_rust_runtime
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
| `SpecValidator` / `validateDocument` | The instance tier: a filled document's values checked against the model; a typed value or reference holding inline marks is read as its old value (SOM §11.9.3); its phases 9 and 10 are the link checks of `validate_links` (SOM §9) |
| `validate_links` | The link checks of one document (`tom_specs_model_rules.md` §9.7): derived values against their sources, summaries against their detail lists, each end of a link against the other, ids named in a text against the link rows, `@SameAs` copies against their holders |
| `SpecDocumentSet`, `sync_report` | A project's documents read side by side, one per root: the places a Phase 3 document shares with the Solution Blueprint compared element by element and value by value, and the links across two documents checked; `rename_id` renames an id in every document |
| `derive_fields`, `backfill`, `prefill` | The writes of the section automation: the derived places of one document (plain, or as inline marks under review), the accepted Phase 3 end state into the Blueprint, a Phase 3 document started from the Blueprint |
| `SpecPlace`, `SpecPlaceFilter` | The place and filter grammar the link annotations are written in, resolved under an anchor without reading a value; the typed link readers (`synced_with`, `summary_of`, `derived_from`, `extracts_links`, `same_as`, the form-field `derived_from` / `inverse_of` / `summary_of`) are on the model's classes, fields and form fields |
| the YAML and Markdown codecs | `*.tomspecs.yaml` and DocSpecs markdown, byte-stable across all nine languages; the emitter writes the reading view's form, record and section tables and reference lines with an anchor in every heading (SOM §11.2, §11.4, §11.5), and the parser reads them as well as the older `Field:` lines; an import accepting rejections keeps each rejected block as a `rejected` div for review (SOM §11.7); the emitter qualifies the anchors below a list item and in a `@SameAs` copy, follows each markable heading with its `linked` marker and opens the requirement views with their generated `derived` tables (SOM §11.2, §11.11, §11.12; fields `linked_markers`, `generated_parts`, a link to another document named through `file_stem` / `document_files`), and the parser removes marker and tables |
| `DocSpecsValidator` | The DocSpecs schema check of a rendition, in the `Field:` layout and in the reading view's tables, list bodies and styled-div headings, skipping a stripped rendition's readable header and appendix |
| `scan_notation` | The reading notation of one text value: its divs, spans and citations and the notation's findings, which the DocSpecs validator reports as rules |
| `strip_notation_text` | The strip of one value (SOM §11.10): the secondary prose of named kinds dropped, unmarked or moved to an appendix, with the pieces that went (UTF-16 offsets); `SpecStripOptions::from_names` reads the kind names |
| `SpecDocumentStrip::strip` | The strip of a whole document (SOM §11.10): every content value, form field and stored headline stripped into a copy; given a model, the emptying rule, the list items left empty removed, the appendix numbered through the rendition and the readable rendition (readable header, styled-div headings, appendix *Notes*) checked to read back and validate (`SpecStripResult`); dropping or unmarking `linked` / `derived` leaves the markers / generated parts out |
| `SpecStripMerge::merge` | The merge back (SOM §11.10): an edited readable rendition merged onto its document, every piece the strip removed put back (`merge_stripped_value` for one value); a stale original merged three ways from its base, structural edits refused, conflicts and placed pieces reported, `exit_code()` 0 or 1 |
| the editing-facade bases | What the generated `tom_som_rust_v0` types extend |

The full catalogue is the [README](../README.md); this guide is about using
them.

## Driving a document by path

A facade is a view; the document is the value. Reach past the typed types whenever a path is computed rather than known — both sides address exactly the same store.

```rust
use tom_som_rust_runtime as som;
use tom_som_rust_v0::meta;

let mut doc = som::SpecDocument::new();
doc.set_content(
    "SBP/content",
    "A platform that unifies our fragmented order systems.",
);

// A repeated section: append an item, then fill a content leaf under it.
let item = doc.add_list_item("SBP/currentLandscape/CUOPME-OPER-LST");
doc.set_content(&format!("{}/content", item), "Average order turnaround: 4.2 days.");

// The whole document serializes to the canonical wire format.
let tree = meta::d00_solution_blueprint_meta_tree();
print!("{}", som::encode_yaml(&doc, &tree, "1.0").expect("encode_yaml"));
```

The path grammar is the model's: a root segment, then a member per level, with
list items addressed by the path the store hands back when you append. Nothing
here needs a generated class, which is why this half of the plane is what
tooling reaches for.

## The model as data

The exported class graph answers "what *can* the model hold?" with no document values involved — enumerate roots and fields, or resolve a concrete path to the model node it lands on (`SOM §7`).

```rust
use std::fs;

use tom_som_rust_runtime as som;

let data = fs::read_to_string("meta/spec_model.meta.json").expect("read meta");
let model = som::SpecModel::from_json_str(&data).expect("parse meta-data");
let reflection = som::SpecReflection::new(&model);

for root in reflection.roots() {
    println!("{}  {}", reflection.root_segment(root), root.title);
}

let res = reflection
    .resolve("SBP/currentLandscape/content")
    .expect("resolve");
println!("kind={}  value_leaf={}", res.kind, res.is_value_leaf());
```

This is the surface that makes generic editing safe rather than blind: before
writing to a path you can ask whether the model has one, what kind of node it
is, and whether it is a value leaf.

The links between places (`tom_specs_model_rules.md` §9.7) are model data too:
the readers return them typed, and a place resolves to where its value is stored
— list items below the anchor written `<list>-*` — again without a document.
`validate_links` then holds a document to them. `validate_document` runs these
checks as its phases 9 and 10 (SOM §9), so a caller that wants both calls
`validate_document` alone.

```rust
if let Some(sync) = model
    .class_named("AcceptanceCriteriaList")
    .and_then(|c| c.synced_with())
{
    println!("{}", sync.document); // the root it is kept in sync with
}

let place = som::SpecPlace::parse("FRED.description").expect("a place");
let r = place.resolve(&reflection, "SBP").expect("resolves");
println!("{} {} {}", r.kind, r.path, r.field());
// formField SBP/introductionAndScope/requirements/functionalRequirements/FRE-REQU-LST-*/FRED description

for e in som::validate_links(&model, &doc) {
    println!("{} {} {}", e.code, e.path, e.message);
}
```

The places a Phase 3 document shares with the Solution Blueprint are compared
across documents: a `SpecDocumentSet` holds one document per root, each under
the name the tools use, and `sync_report` names for every finding the
document, path and value on each side and how it is resolved. `derive_fields`
writes one document's derived places; `backfill` carries an accepted Phase 3
end state into the Blueprint and `prefill` starts a Phase 3 document from it.

```rust
let mut set = som::SpecDocumentSet::new(
    &model,
    vec![
        ("blueprint.tomspecs.yaml".to_string(), blueprint),
        ("rsp.tomspecs.yaml".to_string(), rsp),
    ],
)?;
let report = som::sync_report(&set, None);
for f in &report.findings {
    println!("{} {} {} {}", f.code.name(), f.pair, f.blueprint.path, f.message);
}
if report.clean() {
    som::backfill(&mut set, &som::SpecBackfillOptions::default())?;
}

let derived = som::derive_fields(&model, &mut doc, &som::SpecDeriveOptions::default());
println!("{} places written", derived.changes.len());
```

## Embedded members and heading change ids

Two stores of `SpecDocument` hold more than a string.

An **embedded member** (SOM §11.3 rule 7) is a value whose model field is
annotated `@ContentType('Embedded', …)` — the release document's dependency
changes, `DEPCH`, are one. It is stored as its canonical YAML text and read as
the JSON data model (`Json`: objects keep their key order):

| Call | Does |
| --- | --- |
| `spec_embedded(&doc, path)` / `doc.embedded(path)` | The member's value, `None` when it holds none; a `SpecEmbeddedException` when the stored text does not read |
| `spec_set_embedded(&mut doc, path, &value, &model, schemas)` / `doc.set_embedded(...)` | Writes the value canonically: keys in the schema's order (`SpecSchemaView`), strings quoted as the writing rules say; refused with a `SpecEmbeddedException` (`code`, `path`, `findings`) when the value does not pass |
| `spec_embedded_entry(&doc, path, "DEP-3", &model)` / `doc.embedded_entry(...)` | One list entry by its item key (`DEPCH#DEP-3`, `spec_embedded_section_id`) |
| `doc.embedded_binding()` | The `SpecEmbeddedBinding` of a document read from YAML holding embedded members: every `set_content` of such a member is made canonical or not written; `try_set_content` answers the `SpecEmbeddedException` |

`SpecEditor::set_embedded_value(path, &value)` writes one through the editor,
checked against its schema (`schemas`: the bundled copies by default).
`validate_document_with_schemas(&model, &doc, schemas)` checks every embedded
member as phase 11, each finding with its `line` inside the YAML.

The **heading change ids** of a release (SOM §11.2 `changes`) are the change
items a section's heading collects, `CHI-ITEM-<n>` or
`<version>:CHI-ITEM-<n>`:

```rust
doc.set_changes("SBP/SCOPE", &["CHI-ITEM-3".to_string()]);
let ids: Option<Vec<String>> = doc.changes("SBP/SCOPE");
for p in doc.changes_paths() { /* ... */ }
```

They are written as `changes="CHI-ITEM-3"` in the Markdown heading and as the
list `changes:` after `units` in YAML; `changes_problem` says why a list is
malformed (`changesMalformed`). A release in work writes them through
`SpecChangeWriter` (the README, *Writing in a release*); `SpecEditor` takes one
in `changes`.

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
API_DOCS_TARGETS=rust_runtime buildkit :pipeline api-references
```

That renders it with `cargo doc`. The reasoning behind not committing it, and
the per-language generator notes, are in
[`som_toolchains.md`](../../tom_specs_model/doc/som_toolchains.md),
"Documentation generation".

## Error Handling

Fallible calls return `Result`; nothing panics on a data problem. A document handle is an `Rc<RefCell<SpecDocument>>`, so a typed root and the generic store share one document without either owning it.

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
