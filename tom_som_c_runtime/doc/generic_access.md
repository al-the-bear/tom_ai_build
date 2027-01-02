# Generic access — `tom_som_c_runtime`

The reflective, untyped half of the C SOM plane: the document as a
sparse path-keyed store, the model as data, and the question of when to prefer
this over the generated typed facade.

The object model, the two wire formats and the validator contract are the
**subject matter** and are owned by
[`som_multiplatform_spec_model.md`](../../tom_specs_model/doc/som_multiplatform_spec_model.md);
this guide cites it and never restates it. The typed half is
[`tom_som_c_v0/doc/tutorial.md`](../../tom_som_c_v0/doc/tutorial.md).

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
classes**. Those belong to `tom_som_c_v0`, which is a view over exactly the
store this package provides. Both halves address the same document; the
difference is only whether a member is named at compile time or resolved from a
string at run time.

There is no registry: both halves build to a static and a shared library with a pkg-config `.pc` file, so `make install` and `pkg-config --cflags --libs` are the integration surface.

## Quick Start

```bash
make install (then compile against pkg-config `tom_som_c_runtime`)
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
| `SpecValidator` / `validateDocument` | The instance tier: a filled document's values checked against the model; a typed value or reference holding inline marks is read as its old value (SOM §11.9.3); its phases 9 and 10 are the link checks of `spec_validate_links` (SOM §9) |
| `spec_validate_links` | The link checks of one document (`tom_specs_model_rules.md` §9.7): derived values against their sources, summaries against their detail lists, each end of a link against the other, ids named in a text against the link rows, `@SameAs` copies against their holders |
| `SpecDocumentSet`, `spec_sync_report` | A project's documents read side by side, one per root: the places a Phase 3 document shares with the Blueprint compared pair by pair, the summaries and inverses across two documents checked; `spec_rename_id` renames an id in every document at once |
| `spec_derive_fields`, `spec_prefill`, `spec_backfill` | The writes of section automation: a document's derived places, a Phase 3 document started from the Blueprint, the accepted Phase 3 end state carried back into it |
| `SpecPlace`, `SpecPlaceFilter` | The place and filter grammar the link annotations are written in, resolved under an anchor without reading a value; the typed link readers (`spec_annotations_synced_with`, `_summary_of`, `_derived_from`, `_extracts_links`, `_same_as`, the form-field `derived_from` / `inverse_of` / `summary_of`) read a class's or a field's annotations |
| the YAML and Markdown codecs | `*.tomspecs.yaml` and DocSpecs markdown, byte-stable across all nine languages; the emitter writes the reading view's tables (SOM §11.4, §11.5), the qualified anchors and the `linked` marker after a markable heading (SOM §11.2, §11.11) and the requirement views' generated tables in `derived` blocks (SOM §11.12) — `SpecMarkdownExportOptions` turns the marker and the generated parts off and names the files links to another document root point to (`file_stem`, `document_files`) — and the parser reads the tables and the older `Field:` lines and removes the marker and the generated blocks; an import accepting rejections keeps each rejected block as a `rejected` div for review (SOM §11.7) |
| `spec_strip_notation_text` | The strip of one value (SOM §11.10): secondary prose and review annotations dropped, unmarked or moved to an appendix, with the pieces that restore the original |
| `spec_strip_merge` | The merge back (SOM §11.10): an edited readable rendition merged onto its document, every piece the strip removed put back (`spec_merge_stripped_value` for one value); a stale original merged three ways from the original at the export, read from the readable header's commit with `spec_strip_merge_git_show_file`; structural edits refused; the report and an exit code |
| `spec_document_strip` | The strip of a document (SOM §11.10): every value stripped into a copy; given a model, the emptying rule, the list items left empty removed, and the readable rendition — the readable header after the docspec line (SOM §11.1), styled-div headings below level six with `heading_divs`, the appendix *Notes* after `<!-- readable-appendix -->`, no `linked` marker or generated parts when `linked` / `derived` is dropped or unmarked — checked to read back. The Markdown parser and the DocSpecs validator skip the header and stop at the appendix |
| `spec_scan_notation` | The reading notation of one text value: its divs, spans and citations and the notation's findings, which the DocSpecs validator reports as rules |
| the editing-facade bases | What the generated `tom_som_c_v0` types extend |

The full catalogue is the [README](../README.md); this guide is about using
them.

## Driving a document by path

A facade is a view; the document is the value. Reach past the typed types whenever a path is computed rather than known — both sides address exactly the same store.

```c
#include "tom_som_c_runtime.h"
#include "tom_som_c_v0_meta.h"

SpecDocument doc;
spec_document_init(&doc);
spec_document_set_content(
    &doc, "SBP/content",
    "A platform that unifies our fragmented order systems.");

/* A repeated section: each append returns the new item's OWNED path. */
char *item = spec_document_add_list_item(
    &doc, "SBP/currentLandscape/CUOPME-OPER-LST");
char *leaf = spec_path_join(item, "content");
spec_document_set_content(&doc, leaf, "Average order turnaround: 4.2 days.");
free(leaf);
free(item);

/* encode_yaml also returns an owned buffer the caller frees. */
char *err = NULL;
char *yaml = encode_yaml(&doc, d00_solution_blueprint_meta_tree(), "1.0", &err);
printf("%s", yaml);
free(yaml);
spec_document_free(&doc);
```

The path grammar is the model's: a root segment, then a member per level, with
list items addressed by the path the store hands back when you append. Nothing
here needs a generated class, which is why this half of the plane is what
tooling reaches for.

## The model as data

The exported class graph answers "what *can* the model hold?" with no document values involved — enumerate roots and fields, or resolve a concrete path to the model node it lands on (`SOM §7`).

```c
#include "tom_som_c_runtime.h"

char *err = NULL;
SpecModel *model = spec_model_from_json_str(data, &err);
SpecReflection ref = spec_reflection_make(model);

/* The roots are model data; the reflection resolves paths against them. */
for (size_t i = 0; i < model->roots_len; i++) {
  const SpecRoot *root = &model->roots[i];
  printf("%s  %s\n", spec_reflection_root_segment(root), root->title);
}

SpecResolution res;
if (spec_reflection_resolve(&ref, "SBP/currentLandscape/content", &res)) {
  printf("kind=%s  value_leaf=%d\n", res.kind,
         spec_resolution_is_value_leaf(&res));
  spec_resolution_free(&res);
}
spec_model_free(model);
```

This is the surface that makes generic editing safe rather than blind: before
writing to a path you can ask whether the model has one, what kind of node it
is, and whether it is a value leaf.

The links between places (`tom_specs_model_rules.md` §9.7) are model data too:
the readers return them typed, and a place resolves to where its value is stored
— list items below the anchor written `<list>-*` — again without a document.
`spec_validate_links` then holds a document to them. `validate_document` runs
these checks as its phases 9 and 10 (SOM §9), so a caller that wants both calls
`validate_document` alone.

```c
SpecSync sync;
const SpecClass *cls = spec_model_class_named(model, "AcceptanceCriteriaList");
if (cls != NULL && spec_annotations_synced_with(&cls->annotations, &sync)) {
  printf("%s\n", sync.document); /* the root it is kept in sync with */
  spec_sync_free(&sync);
}

SpecPlace place;
SpecPlaceResolution r;
SpecPlaceError perr;
spec_place_error_init(&perr);
if (spec_place_parse("FRED.description", &place, &perr)) {
  if (spec_place_resolve(&place, &ref, "SBP", &r, &perr)) {
    printf("%s %s %s\n", r.kind, r.path, spec_place_resolution_field(&r));
    // formField SBP/introductionAndScope/requirements/functionalRequirements/FRE-REQU-LST-*/FRED description
    spec_place_resolution_free(&r);
  }
  spec_place_free(&place);
}
spec_place_error_free(&perr);

SpecValidationErrors links;
spec_validate_links(model, &doc, &links);
for (size_t i = 0; i < links.len; i++) {
  printf("%s %s %s\n", links.items[i].code, links.items[i].path,
         links.items[i].message);
}
spec_validation_errors_free(&links);
```

Across documents, a `SpecDocumentSet` holds one copy of each and compares
them without assembling them; `spec_derive_fields` writes what the link checks
found missing.

```c
SpecNamedDocument docs[2] = {{"blueprint.tomspecs.yaml", &bp},
                             {"requirements.tomspecs.yaml", &req}};
SpecDocumentSet set;
SpecDocumentSetError serr;
spec_document_set_error_init(&serr);
if (spec_document_set_new(model, docs, 2, &set, &serr)) {
  SpecSyncReport report;
  spec_sync_report(&set, NULL, &report); /* NULL: every pair */
  for (size_t i = 0; i < report.findings_len; i++) {
    printf("%s %s\n", spec_sync_code_name(report.findings[i].code),
           report.findings[i].message);
  }
  spec_sync_report_free(&report);
  spec_document_set_free(&set);
}
spec_document_set_error_free(&serr);

SpecDeriveOptions options = {0}; /* plain values, in place */
SpecDeriveResult derived;
spec_derive_fields(model, &doc, &options, &derived);
printf("%zu places written\n", derived.changes_len);
spec_derive_result_free(&derived);
```

## Embedded members and heading change ids

Two stores of `SpecDocument` hold more than a string.

An **embedded member** (SOM §11.3 rule 7) is a value whose model field is
annotated `@ContentType('Embedded', …)` — the release document's dependency
changes, `DEPCH`, are one. It is stored as its canonical YAML text and read as
JSON data (`spec_embedded_api.h`):

| Call | Does |
| --- | --- |
| `spec_embedded(doc, path, &value, &err)` | The member's value as an owned `SomJson` (NULL when empty) |
| `spec_set_embedded(doc, path, value, model, schemas, &err)` | Writes the value canonically: keys in the schema's order (`SpecSchemaView`), strings quoted as the writing rules say; `schemas` NULL for the bundled copies |
| `spec_embedded_entry(doc, "DEPCH", "DEP-3", model, &entry, &err)` | One list entry by its item key (`spec_embedded_section_id`) |
| `spec_document_embedded_binding(doc)` | The `SpecEmbeddedBinding` of a document read from YAML holding embedded members: every write of such a member (`spec_document_try_set_content`) is made canonical, or refused with a `SpecEmbeddedError` (`code`, `path`, `findings`) |

`spec_editor_set_embedded_value(&editor, path, json, &err)` writes one through
the editor, checked against its schema (`SpecEditor.schemas`: the bundled
copies when NULL). `validate_document_with_schemas(model, doc, schemas, &out)`
checks every embedded member as phase 11, each finding with its `line` inside
the YAML.

The **heading change ids** of a release (SOM §11.2 `changes`) are the change
items a section's heading collects, `CHI-ITEM-<n>` or
`<version>:CHI-ITEM-<n>`:

```c
SomStrList ids;
som_strlist_init(&ids);
som_strlist_push_copy(&ids, "CHI-ITEM-3");
spec_document_set_changes(&doc, "SBP/SCOPE", &ids);
som_strlist_free(&ids);
if (spec_document_changes(&doc, "SBP/SCOPE", &ids)) { /* ids: CHI-ITEM-3 */ }
som_strlist_free(&ids);
```

They are written as `changes="CHI-ITEM-3"` in the Markdown heading and as the
list `changes:` after `units` in YAML; `spec_changes_problem` says why a list
is malformed (`changesMalformed`). A release in work writes them through
`SpecChangeWriter` (the README, *Writing in a release*); `SpecEditor` takes
one in `changes`.

## Release folders, change sets, consolidation

`spec_release_folder.h`, `spec_change_set.h` and `spec_consolidate.h` port the
Dart reference's `release/spec_release_folder.dart`,
`release/spec_change_set.dart` and `release/spec_consolidate.dart`. All three
are pure: they take documents and releases as data and answer what to write;
reading and writing files is the `tomspecs` commands'.

| Function | Answers | Refusals |
| --- | --- | --- |
| `spec_create_release_folder(model, &request, &folder, &refusal)` | 1 with a `SpecReleaseFolder`: `prm_name`, `prm`, `documents` by the base's file names (stripped of heading change ids), `stripped`, `release` (the part in `SPEC_RELEASE_FOLDER_PART_KEYS`' order), carried / left dependency changes and synchronization points, carried providers; `spec_release_folder_to_json`. `SpecReleaseFolderRequest`: product, version, kind, line, base (`SpecReleaseFolderBase`: documents, `prm_name`, `prm`; NULL for the initial development), the product's other releases, `prm_name`, schemas, date, author | 0 with `SpecReleaseFolderRefusal` (`code`, `concerns`, `set`, `message`; `_to_json`), the first check of `SpecReleaseFolderRefusalCode` that fails |
| `spec_compare_release_versions(a, b)` | negative / 0 / positive by Semantic Versioning precedence (build ignored, numbers by digits) | — |
| `spec_release_version_bump(base, version)` | `major`, `minor`, `patch` or NULL | — |
| `spec_apply_change_set_ops(model, prm, ops, len, blueprint, &result, &error)` | 1 with a `SpecChangeSetResult`: `ops` (`SpecChangeSetOpResult` each), `prm` (set only when every operation applied), the feature check (`run` / `notRun`; not run with `blueprint` NULL) | per operation `SpecChangeSetRefusalCode`; 0 with `error` when `prm` holds no release (`prmInvalid`, `spec_change_set_error_to_json`) |
| `spec_change_set_op_from_json(json, &op)` | an operation read as written (`links` a list or a comma-separated text); `spec_change_set_op_to_json` | refused when applied (`invalidOp`) |
| `spec_consolidate(releases, len, &out)` | `SpecConsolidation`: product, major, releases, left out, features / requirements / stages (`SpecConsolidatedEntry`), items (`SpecConsolidatedItem`), not delivered (`SpecNotDeliveredItem`, `SpecNotDeliveredFeature`), open dependency changes (`SpecOpenDependencyChange`), findings (`SpecConsolidationFinding`, `SpecConsolidationFindingCode`) | — |
| `spec_release_minor_line(version)` | `<major>.<minor>` (owned) or NULL | — |
| `spec_release_registry_ids(model, docs, len, &ids)`, `spec_release_registry_declares(ids, registry, id)` (`spec_release.h`) | the ids every registry of a release's documents declares, first declared first | — |

Constants: `SPEC_FINISHED_DEPENDENCY_CHANGE_STATUSES`,
`SPEC_OPEN_SYNC_POINT_STATES`, `SPEC_RELEASE_FOLDER_AUTHOR`,
`SPEC_NEW_RELEASE_STATUS`, `SPEC_CHANGE_CATEGORY_LETTERS`,
`SPEC_CHANGE_SOURCES`, `SPEC_CHANGE_LINK_FIELDS`,
`SPEC_REMOVABLE_ITEM_STATUSES`, `SPEC_TAKEN_ITEM_STATUSES`. Every JSON form
keeps the Dart reference's key order; `spec_change_item_to_json`
(`spec_release.h`) writes one change item.

## Impact set, major baseline and defect criteria

The release tools that work on a document set given to them; reading and
writing the files is the `tomspecs` command's.

| Function | Answers |
| --- | --- |
| `spec_impact_verdicts_read(text, &verdicts, &refusal)` | The change analyst's verdicts of `impact/verdicts.yaml` (`SpecImpactVerdicts`; `SpecImpactSetRefusal`, `verdictsInvalid`) |
| `spec_read_impact_tests_map(text, &tests, &refusal)` | The Phase 5 test mapping (`SpecImpactTestMappingList`; `testsMapInvalid`) |
| `spec_impact_set(&input, &set)` | `SpecImpactSet`: the findings (`SpecImpactFinding`), else the set (`data`: written, reliedOn, areas, tests, code, byChangeItem, measure, notes); `SpecImpactSetInput` carries the walk, the verdicts, the area catalogue, the extracts, the back-link index, the test mapping, product and version; `spec_impact_set_to_json` |
| `spec_impact_evaluation_markdown(verdicts, set, product, version)` | `impact/evaluation.md` |
| `spec_codespecs_ir_document(area)` | `<CE-CODE>_<canonical id in snake case>.ir.yaml` |
| `spec_major_baseline(model, documents, len, release, previous, reachable, ctx, delivery_record, date, author, &out, &refusal)` | `SpecMajorBaseline` — per document (`SpecBaselineDocument`) `written`, `unchanged` or `noRevisionHistory` (`SpecBaselineStatus`) with the written copy, the dropped entries (`SpecDroppedRevision`); `reachable` (`SpecRevisionReachable`) answers whether a revision is reachable at the previous major's tag; refused with `SpecMajorBaselineRefusal` (`releaseReleased`, `notMajor`, `previousNotReleased`, `previousNoTag`, `unreachableRevision`) |
| `spec_revision_list_path(model, doc)`, `spec_baseline_entry_id(major)`, `spec_release_major_of(version, &major)`, `spec_item_id_of(doc, item)` | The revision list, the baseline entry's id (`SPEC_BASELINE_ENTRY_STEM`), a version's major, a list item's id (stored, else positional) |
| `spec_clarification_worklist(documents, len, tests, change_item)` | The clarification worklist as JSON (format `SPEC_CLARIFICATION_WORKLIST_FORMAT`) |
| `spec_test_mappings_of_backlinks(backlinks, &tests)` | A back-link index read as the test mapping |
| `spec_check_clarifications(documents, len, worklist, tests)` | `{clarifications, findings}`: each clarification `folded`, `combined`, `kept` or `notFolded` (`SpecClarificationOutcome`), the findings `clarificationNotFolded` and `clarificationTestUnmapped` (`SpecClarificationFindingCode`) |
| `spec_criteria(documents, len, &out)` | Every criterion and example (`SpecCriterion`) of the lists `SPEC_CRITERION_LISTS` names, with its item and origin; one with an origin is a clarification (`spec_criterion_is_clarification`) |

```c
SpecImpactVerdicts verdicts;
SpecImpactSetRefusal refusal;
if (spec_impact_verdicts_read(verdicts_yaml, &verdicts, &refusal)) {
  SpecImpactSetInput input = {0};
  input.walk = &walk;
  input.verdicts = &verdicts;
  input.catalog = catalog;
  SpecImpactSet set;
  spec_impact_set(&input, &set);
  SomJson *json = spec_impact_set_to_json(&set); /* impact/impact_set.yaml */
  som_json_free(json);
  spec_impact_set_free(&set);
  spec_impact_verdicts_free(&verdicts);
} else {
  spec_impact_set_refusal_free(&refusal);
}
```

## Shared sections and release views

Two products that share an interface each hold it in their own specification;
their shared sections registers (`SHSEC`) declare the pair. `spec_sync_check`
compares the two copies and, when there is one, the agreed version:

```c
SpecSyncSide ours = {"tom_uam", &our_set, NULL};
SpecSyncSide partner = {"tom_core", &partner_set, NULL};
SpecSyncResult r;
spec_sync_check(&ours, &partner, "tom_core", NULL, 0, NULL, &r);
for (size_t i = 0; i < r.sections_len; i++)
  printf("%s %s\n", r.sections[i].section,
         spec_sync_verdict_name(r.sections[i].verdict));
spec_sync_result_free(&r);
```

| Call | Does |
| --- | --- |
| `spec_shared_sections_of(set, &out)` | The register entries (`SpecSharedSection`), the Blueprint's first, each id once |
| `spec_sync_check(ours, partner, partner_product, agreed, agreed_len, only, &out)` | One verdict per shared section (`SpecSyncVerdict`; `partner` NULL: `partnerUnavailable`); `spec_sync_result_clean`, `spec_sync_result_to_json` |
| `spec_resolve_shared_section(set, path, &document, &section_path)` | The document and storage path a register path names (list items by position or section id) |
| `spec_shared_section_values(model, doc, path, &map)` | A section's values keyed relative to it, as the release has them |
| `spec_section_extract(model, doc, path, &extract)` / `spec_section_extract_in_set(model, doc, path, set, &extract)` / `spec_align_extract(model, fragment, reference, path)` | The agreed extract of a section with the entries its references name (`SpecSectionExtract`; with a set, the entries of the other documents as `fragments`, the Blueprint looked in last) |
| `spec_release_view_features(release, &features)` | The features a release delivers |
| `spec_release_view_build(documents, len, features, later, path, &view)` | The documents filtered by the features: other items marked `(later)` / `(deferred)` or omitted (`SpecReleaseViewLater`, `SpecReleaseViewState`; `SpecReleaseView`, `spec_release_view_to_json`) |
| `spec_release_notes(release, diff)` | The notes' JSON: the change set, the delivered items, the `SpecDiff` summary |
| `spec_trace(documents, len, &input, &err)` | The trace's JSON from a change item or a section, with the trace strip (`SpecTraceState`, `SPEC_TRACE_STRIP_COLUMNS`; inputs in `SpecTraceInput`) |

## The dependency double check

`spec_check_dependencies` (`spec_dep_check.h`, Dart's `checkDependencies`)
compares the two records of every dependency change and change item: the
release's `PRM` and a snapshot of the todo files, which the caller reads. It
reads no file; the integration specification (`IIS`) and the Blueprint come
from the release's set when it holds them.

```c
SpecDepTodo todo;
spec_dep_todo_from_json(todo_json, &todo);
SpecDepCheckOptions opts = {0};
opts.gate = "G3.2";
opts.prm_file = "tom_uam.prm.tomspecs.yaml";
SpecDepCheckResult r;
spec_check_dependencies(&release, &todo, 1, &opts, &r);
for (size_t i = 0; i < r.len; i++)
  printf("%s %s\n", spec_dep_check_code_name(r.findings[i].code),
         r.findings[i].detail);
spec_dep_check_result_free(&r);
spec_dep_todo_free(&todo);
```

| Call | Does |
| --- | --- |
| `spec_check_dependencies(release, todos, len, options, &out)` | The findings in check order (`SpecDepCheckFinding`, `SpecDepCheckCode`); `spec_dep_check_result_outcome`, `spec_dep_check_result_to_json` |
| `SpecDepCheckOptions` | `unreadable`, `other_releases` (Dart's `otherReleases`), `excused_entries`, `gate`, `prm_file` (`prmFile`), `integration_at` (`integrationAt`, `SpecDepIntegrationAt`) |
| `spec_dep_todo_from_json(json, &todo)` / `spec_dep_todo_free(&todo)` | A todo of the snapshot (`SpecDepTodo`, `SpecDepTodoProcess`) |
| `spec_phase_after_gate(gate)` | The phase a gate leads to (`G3.1` 3, `G3.2` 4, `GR` 9; -1 for none) |

## The dependency update

`spec_plan_dependency_update` (`spec_dep_update.h`, Dart's
`planDependencyUpdate`) plans what is to be filed for the `PRM`'s dependency
changes, back-syncs the todos already filed into the entries' planning state
(`generated`, `state`, `plannedAvailability`, `providerRelease`,
`providerReleaseStatus`), runs the double check on the result and proposes
what needs a person. `spec_apply_dependency_update`
(`applyDependencyUpdate`) takes the extension's record of what it created
(`dependency-update-applied`) and does the same. Neither reads a file nor
writes one: the caller applies the plan and writes the entries.

```c
SpecDepUpdateOptions opts = {0};
opts.owner_quest = "tom_uam";
opts.prm_source = "tom_uam/releases/1.1.0/tom_uam.prm.tomspecs.yaml";
SpecDepUpdateResult r;
SpecDepUpdateRefusal refusal;
if (spec_plan_dependency_update(&release, todos, len, &opts, &r, &refusal)) {
  char *plan = spec_dep_update_plan_to_json(&r.plan);
  /* ... apply the plan's create, update and place ... */
  free(plan);
  spec_dep_update_result_write_to(&r, prm, model, NULL, NULL);
  spec_dep_update_result_free(&r);
}
spec_dep_update_refusal_free(&refusal);
```

| Call | Does |
| --- | --- |
| `spec_plan_dependency_update(release, todos, len, options, &out, &refusal)` | The plan and the entries (`SpecDepUpdateResult`, `SpecDepUpdatePlan`); 0 with `SpecDepUpdateRefusal` (`embeddedParse`, `embeddedSchema`) |
| `spec_apply_dependency_update(release, applied, todos, len, options, &out, &refusal)` | The same after the applied record; refused also `appliedInvalid` |
| `SpecDepUpdateOptions` | `owner_quest` (`ownerQuest`), `prm_source` (`prmSource`), `interface_bodies` (`interfaceBodies`), `provider_releases` (`providerReleases`), `phase_dates` (`phaseDates`), `check` (`SpecDepCheckOptions`) |
| `spec_dep_update_plan_to_json(plan)` | The plan file (`dependency-update-plan/1.0`: create, update, place, proposals, messages, derived, prmWrites, check) |
| `spec_dep_update_result_write_to(result, prm, model, schemas, &err)` | The entries into the `PRM` with `spec_set_embedded`, no change marks; nothing when `spec_dep_update_result_changes_prm` is 0 |
| `spec_dep_update_id_stem(release)` | The id stem of the filed todos (`tom_uam@1.1.0` → `uamdep110`) |
| `spec_dep_proposal_kind_name(kind)` | `interfaceChanged`, `negotiationOutcome`, `bodyRefresh`, `memberAdded`, `todoDeleted` (`SpecDepProposalKind`) |
| `spec_dep_tracking_status_of_state(state)` / `spec_dep_group_tracking_status(statuses, len)` | The owner's tracking flow status of an entry and of a shared group |
| `spec_planning_writes(def, changes, &out, &len)` | The planning writes among an embedded value's changes (`SPEC_DEP_CHANGES_MEDIA_TYPE`, `SPEC_DEP_PLANNING_PLACES`); the round end reports them |

## The candidates sync

`spec_plan_candidates_sync` (`spec_candidates_sync.h`, Dart's
`planCandidatesSync`) plans how a product's candidates group is kept level
with the Solution Blueprint's open scope: every deferred feature and every
feature of the stage plan that no released release delivered and no release
in work has in its scope becomes a candidate, one group per stage and one for
the deferred features, inside the candidates group. It reads no file and
writes nothing: the caller applies the plan.

```c
SpecCandidatesSyncOptions opts = {0};
opts.quest = "tom_uam";
opts.product = "tom_uam";
opts.blueprint_source =
    "tom_uam/releases/1.1.0/documents/tom_uam.sbp.tomspecs.yaml";
opts.releases = releases; /* const SpecRelease *const * */
opts.releases_len = releases_len;
opts.todos = todos; /* SpecDepTodo, spec_dep_todo_from_json */
opts.todos_len = todos_len;
SpecCandidatesSyncPlan plan;
spec_plan_candidates_sync(blueprint, model, &opts, &plan);
if (!spec_candidates_sync_plan_is_empty(&plan)) {
  char *json = spec_candidates_sync_plan_to_json(&plan);
  /* ... apply ensureGroups, create, update, move and cancel ... */
  free(json);
}
spec_candidates_sync_plan_free(&plan);
```

| Call | Does |
| --- | --- |
| `spec_plan_candidates_sync(blueprint, model, options, &out)` | The plan (`SpecCandidatesSyncPlan`: `ensure_groups`, `create`, `update`, `move`, `cancel`, `findings` — `unknownStage`, `unknownFeature`, `duplicateCandidate`, `unfiledDependency` —, `releases`, `candidates_group`, `id_stem`) |
| `SpecCandidatesSyncOptions` | `quest`, `product`, `blueprint_source` (`blueprintSource`), `releases`, `todos` |
| `spec_candidates_sync_plan_to_json(plan)` / `spec_candidates_sync_plan_to_json_value(plan)` | The plan file (`candidates-sync-plan/1.0`) as text or as a `SomJson` value |
| `spec_candidates_sync_plan_is_empty(plan)` | Whether the plan changes nothing (Dart's `isEmpty`) |
| `spec_candidates_sync_id_stem(product)` / `spec_candidates_file_of(quest)` | The id stem of new candidates (`tom_uam` → `uamcand`) and their file (`candidates.<quest>.todo.yaml`) |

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
API_DOCS_TARGETS=c_runtime buildkit :pipeline api-references
```

That renders it with `doxygen`. The reasoning behind not committing it, and
the per-language generator notes, are in
[`som_toolchains.md`](../../tom_specs_model/doc/som_toolchains.md),
"Documentation generation".

## Error Handling

There are no exceptions: a fallible call returns a status and writes an owned message to an `err` out-parameter. **Ownership is the thing to get right** — a typed getter returns an *owned* string the caller frees, while `spec_document_content` returns a *borrowed* pointer it must not.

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
