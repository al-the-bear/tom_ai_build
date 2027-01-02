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
- [Release folders, change sets, consolidation](#release-folders-change-sets-consolidation)
- [Impact set, major baseline and defect criteria](#impact-set-major-baseline-and-defect-criteria)
- [Shared sections and release views](#shared-sections-and-release-views)
- [The dependency double check](#the-dependency-double-check)
- [The dependency update](#the-dependency-update)
- [The candidates sync](#the-candidates-sync)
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

## Release folders, change sets, consolidation

`spec_release_folder.hpp`, `spec_change_set.hpp` and `spec_consolidate.hpp` port the Dart reference's
`release/spec_release_folder.dart`, `release/spec_change_set.dart` and `release/spec_consolidate.dart`.
All three are pure: they take documents and releases as data and answer what to write; reading and
writing files is the `tomspecs` commands'.

| Function | Answers | Refusals |
| --- | --- | --- |
| `createReleaseFolder(model, product, version, kind, line?, base?, releases, prmName?, schemas?, date?, author?)` | `SpecReleaseFolder`: `prmName`, `prm`, `documents` (stripped of heading change ids), `stripped`, `release`, carried / left dependency changes and synchronization points, carried providers; `toJson()` | throws `SpecReleaseFolderRefusal` (`code`, `concerns`, `set`, `message`), the first check of `SpecReleaseFolderRefusalCode` that fails |
| `compareReleaseVersions(a, b)` | negative / 0 / positive by Semantic Versioning precedence (build ignored, numbers by digits) | — |
| `releaseVersionBump(base, version)` | `major`, `minor`, `patch` or `nullopt` | — |
| `applyChangeSetOps(model, prm, ops, blueprint?)` | `SpecChangeSetResult`: `ops` (`SpecChangeSetOpResult` each), `prm` (set only when every operation applied), `featureCheck` (`run` / `notRun`) | per operation `SpecChangeSetRefusalCode`; throws `SpecChangeSetError` (`prmInvalid`) |
| `SpecChangeSetOp::fromJson(json)` | an operation read as written (`links` a list or a comma-separated text) | refused when applied (`invalidOp`) |
| `consolidate(releases)` | `SpecConsolidation`: product, major, releases, leftOut, features / requirements / stages (`SpecConsolidatedEntry`), items (`SpecConsolidatedItem`), `notDelivered`, `openDependencyChanges`, findings (`SpecConsolidationFindingCode`) | — |
| `releaseMinorLine(version)` | `<major>.<minor>` or `nullopt` | — |

Constants: `kFinishedDependencyChangeStatuses()`, `kOpenSyncPointStates()`, `kReleaseFolderAuthor`,
`kNewReleaseStatus`, `kChangeCategoryLetters()`, `kChangeSources()`, `kChangeLinkFields()`,
`kRemovableItemStatuses()`, `kTakenItemStatuses()`. Every JSON form keeps the Dart reference's key order.

## Impact set, major baseline and defect criteria

The release tools that work on a document set given to them; reading and
writing the files is the `tomspecs` command's.

| Function | Answers |
| --- | --- |
| `som::SpecImpactVerdicts::read(text)` | The change analyst's verdicts of `impact/verdicts.yaml` (`SpecImpactSetRefusal`, `verdictsInvalid`) |
| `som::readImpactTestsMap(text)` | The Phase 5 test mapping (`testsMapInvalid`) |
| `som::impactSet(walk, verdicts, catalog, inputs)` | `SpecImpactSet`: the findings, else the set (`data`, a JSON object: written, reliedOn, areas, tests, code, byChangeItem, measure, notes); `SpecImpactSetInputs` carries the extracts, the back-link index, the test mapping, product and version |
| `som::impactEvaluationMarkdown(verdicts, set, product, version)` | `impact/evaluation.md` |
| `som::codeSpecsIrDocument(area)` | `<CE-CODE>_<canonical id in snake case>.ir.yaml` |
| `som::majorBaseline(model, documents, release, previous, reachable, deliveryRecord, date, author)` | `SpecMajorBaseline` — per document `written`, `unchanged` or `noRevisionHistory`, the written copies in `written`; refused with `SpecMajorBaselineRefusal` (`releaseReleased`, `notMajor`, `previousNotReleased`, `previousNoTag`, `unreachableRevision`) |
| `som::revisionListPath(model, doc)`, `som::baselineEntryId(major)`, `som::releaseMajorOf(version)`, `som::specItemIdOf(doc, item)` | The revision list, the baseline entry's id, a version's major, a list item's id (stored, else positional) |
| `som::clarificationWorklist(documents, tests, changeItem)` | The clarification worklist (`SpecClarificationWorklist::toJson`, format `clarification-worklist`) |
| `som::testMappingsOfBacklinks(backlinks)` | A back-link index read as the test mapping |
| `som::checkClarifications(documents, worklist, tests)` | Each clarification `folded`, `combined`, `kept` or `notFolded`, the findings `clarificationNotFolded` and `clarificationTestUnmapped` |
| `som::specCriteria(documents)` | Every criterion and example (`SpecCriterion`) with its item and origin; one with an origin is a clarification |

```cpp
som::SpecImpactVerdicts verdicts = som::SpecImpactVerdicts::read(yaml);
som::SpecImpactSetInputs inputs;
inputs.tests = som::readImpactTestsMap(testsYaml);
som::SpecImpactSet set = som::impactSet(walk, verdicts, catalog, inputs);
std::string file; // impact/impact_set.yaml
if (set.findings.empty())
  file = som::writeEmbeddedYaml(set.data);
```

## Shared sections and release views

Two products that share an interface each hold it in their own specification;
their shared sections registers (`SHSEC`) declare the pair. `syncCheck`
compares the two copies and, when there is one, the agreed version:

```cpp
som::SpecSyncSide ours("tom_uam", ourSet), partner("tom_core", partnerSet);
som::SpecSyncResult r = som::syncCheck(ours, &partner, "tom_core");
for (const som::SpecSyncSectionResult& s : r.sections)
  std::cout << s.section << " " << som::specSyncVerdictName(s.verdict) << "\n";
```

| Call | Does |
| --- | --- |
| `som::sharedSectionsOf(set)` | The register entries, the Blueprint's first, each id once |
| `som::syncCheck(ours, partner, partnerProduct, agreed, only)` | One verdict per shared section (`partner` null: `partnerUnavailable`) |
| `som::resolveSharedSection(set, path)` | The document and storage path a register path names (list items by position or section id) |
| `som::sharedSectionValues(model, doc, path)` | A section's values keyed relative to it, as the release has them |
| `som::sectionExtract(model, doc, path)` / `som::alignExtract(...)` | The agreed extract of a section with the entries its references name |
| `som::releaseViewFeatures(release)` | The features a release delivers |
| `som::releaseView(documents, features, later, path)` | The documents filtered by the features: other items marked `(later)` / `(deferred)` or omitted |
| `som::releaseNotes(release, &diff)` | The change set, the delivered items, the diff summary |
| `som::specTrace(documents, item, section, inputs)` | The trace from a change item or a section, with the trace strip |

## The dependency double check

`spec_dep_check.hpp` ports the Dart reference's `release/spec_dep_check.dart`.
It compares the two records of every dependency change and change item — the
release's `PRM` and the todo files — and reads no file: the caller passes the
todos as a snapshot.

```cpp
std::vector<som::SpecDepTodo> todos; // SpecDepTodo::fromJson per record
som::SpecDepCheckOptions options;
options.gate = "G3.2";
options.prmFile = "tom_uam.prm.tomspecs.yaml";
som::SpecDepCheckResult r = som::checkDependencies(release, todos, options);
for (const som::SpecDepCheckFinding& f : r.findings)
  std::cout << f.toString() << "\n";
```

| Call | Does |
| --- | --- |
| `som::checkDependencies(release, todos, options)` | The findings in check order (`SpecDepCheckResult`: `outcome`, `findings`, `toJson`) |
| `som::SpecDepTodo::fromJson(json)` / `som::SpecDepTodoProcess::fromJson(json)` | A todo record of the snapshot, its `processes` entries |
| `som::SpecDepCheckOptions` | `unreadable`, `otherReleases`, `excusedEntries`, `gate`, `prmFile`, `integrationAt` |
| `som::specDepCheckCodeName(code)`, `som::specDepCheckCodes()` | `depNotFiled` … `todoFileUnreadable` (`SpecDepCheckCode`) |
| `som::phaseAfterGate(gate)` | The phase a gate leads to (`G3.1` → 3, `G3.2` → 4, `GR` → 9) |
| `som::kDepFragmentMediaType`, `som::kDepAgreedFlowStatuses()`, `som::kOpenTodoStatuses()` | The interface extract's media type, the agreed flow statuses, the open todo statuses |

The integration specification (`IIS`) and the Blueprint are read from the
release's set; without the `IIS` the body drift and the missing-dependency
checks do not run.

## The dependency update

`spec_dep_update.hpp` ports the Dart reference's `release/spec_dep_update.dart`
(`tomspecs :spec-dep-update`). Over a release and the same todo snapshot it
back-syncs every entry's filed todos into its planning state, plans the todos
to file for the entries with none, runs the double check on the result and
answers the proposals for a person and the derived readiness. It writes
nothing but the `PRM`'s dependency changes, and those only through `writeTo`.

```cpp
som::SpecDepUpdateOptions options;
options.todos = todos; // SpecDepTodo::fromJson per record
options.ownerQuest = "tom_uam";
options.prmSource = "tom_uam/releases/1.1.0/tom_uam.prm.tomspecs.yaml";
som::SpecDepUpdateResult r = som::planDependencyUpdate(release, options);
std::cout << r.plan.toJson() << "\n"; // dependency-update-plan/1.0
r.writeTo(prm, model);                // setEmbedded, no change marks
```

| Call | Does |
| --- | --- |
| `som::planDependencyUpdate(release, options)` | The plan (`SpecDepUpdatePlan`: `create`, `update`, `place`, `proposals`, `messages`, `derived`, `prmWrites`, `check`; `toJson`) and the entries to write (`SpecDepUpdateResult`: `entries`, `path`, `changesPrm`, `writeTo`) |
| `som::applyDependencyUpdate(release, applied, options)` | The extension's record of what it created (`dependency-update-applied`) written into the entries' `generated`, then the plan |
| `som::SpecDepUpdateOptions` | `todos`, `ownerQuest`, `prmSource`, `interfaceBodies`, `providerReleases`, `phaseDates`, and the double check's `unreadable`, `otherReleases`, `excusedEntries`, `gate`, `integrationAt` |
| `som::SpecDepUpdateRefusal` | `code`: `embeddedParse`, `embeddedSchema`, `appliedInvalid` |
| `som::specDepProposalKindName(kind)`, `som::specDepProposalKinds()` | `interfaceChanged`, `negotiationOutcome`, `bodyRefresh`, `memberAdded`, `todoDeleted` (`SpecDepProposalKind`) |
| `som::depUpdateIdStem(release)` | The id stem of the filed todos (`tom_uam@1.1.0` → `uamdep110`) |
| `som::depGroupTrackingStatus(statuses)` | The tracking flow of a group shared by several entries |
| `som::kDepUpdatePlanFormat`, `som::kDepUpdatePlanVersion`, `som::kDepUpdatePlanSchemaId`, `som::kDepUpdateAppliedFormat`, `som::kDepTrackingFlow`, `som::kDepUpdateOnEvent()`, `som::kDepEntryStates()`, `som::kDepAgreedStates()`, `som::kDepTrackingStatusOfState()`, `som::kDepRefusedFlowStatuses()`, `som::kDepNegotiationOutcomes()` | The plan's format, the applied format, the tracking flow, the `on_event` list, the entry states and their tracking statuses |
| `som::specPlanningWrites(def, changes)`, `som::kDepChangesMediaType`, `som::depPlanningPlaces()` | The planning writes among an embedded value's changes, which the round end lists apart |

`dependencyChangeAvailable` (spec_release) reads an entry's
`spec.plannedAvailability` before its `due`.

## The candidates sync

`spec_candidates_sync.hpp` ports the Dart reference's
`release/spec_candidates_sync.dart` (`tomspecs :spec-candidates-sync`). Over
the Solution Blueprint (with its model), the product's releases and the same
todo snapshot it plans what keeps the product's candidates group level with
the Blueprint's deferred features and the features of its stage plan that no
released `PRM` delivered and no release in work has in its scope: one group
per stage, one for the deferred features, the candidates to create, update,
move and cancel. It writes nothing; the extension applies the plan.

```cpp
som::SpecCandidatesSyncOptions options;
options.quest = "tom_uam";
options.product = "tom_uam";
options.blueprintSource = "tom_uam/releases/1.1.0/tom_uam.sbp.tomspecs.yaml";
options.releases = releases; // SpecRelease::read per PRM
options.todos = todos;       // SpecDepTodo::fromJson per record
som::SpecCandidatesSyncPlan plan =
    som::planCandidatesSync(blueprint, model, options);
std::cout << plan.toJson() << "\n"; // candidates-sync-plan/1.0
```

| Call | Does |
| --- | --- |
| `som::planCandidatesSync(blueprint, model, options)` | The plan (`SpecCandidatesSyncPlan`: `ensureGroups`, `create`, `update`, `move`, `cancel`, `findings`, `releases`, `candidatesGroup`, `idStem`; `isEmpty`, `toJson`) |
| `som::SpecCandidatesSyncOptions` | `quest`, `product`, `blueprintSource`, `releases` (only `released` ones deliver; `inWork` ones hold their scope), `todos` |
| `som::candidatesSyncIdStem(product)` | The id stem of synced candidates (`tom_uam` → `uamcand`) |
| `som::candidatesFileOf(quest)` | `candidates.<quest>.todo.yaml` |
| `som::kCandidatesSyncPlanFormat`, `som::kCandidatesSyncPlanVersion`, `som::kCandidatesSyncPlanSchemaId`, `som::kCandidateFlow`, `som::kCandidateFlowAccepted`, `som::kCandidateCategoryFeature`, `som::kCandidateClosedStatuses()` | The plan's format, the candidate flow and its `accepted` status, category C, the closed statuses |

The findings name what the sync could not resolve: `unknownStage`,
`unknownFeature`, `unfiledDependency`, `duplicateCandidate`.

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
