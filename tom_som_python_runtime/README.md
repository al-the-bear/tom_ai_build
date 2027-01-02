# tom_som_python_runtime — generic Python SOM runtime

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

Python port of the generic TomSpecs object-model runtime (paths, model,
reflection, document, validator, YAML/Markdown codecs).

## Where this fits

TomSpecs specifications are documents with a *typed shape*: a spec model
describes which sections exist, what each may contain and how it serializes. The
SOM makes that model usable from nine languages, and each language is a **pair**
— a hand-written runtime (this package) holding everything that is the same
everywhere, and a generated `tom_som_python_v0` facade holding the typed classes
for one model version. Without the split, every regeneration would rewrite the
document store, the codecs and the validator; with it, the generator emits only
what actually changes when the model changes.

This package is a faithful transcription of the Dart reference,
[`tom_som_dart_runtime`](../tom_som_dart_runtime) — it invents nothing, and
"faithful" is a measured claim rather than an intention: every port is validated
against the same goldens, byte for byte (`SOM §19`). Reach for it directly when
you drive the generic API by section path; otherwise install the typed facade,
which pulls this in.

## Overview

A SOM document is **sparse and path-keyed**: values live in three stores
(content, form fields, list sequences) under the globally-unique section-ID path
they belong to, and an absent key means "no value" rather than an empty one.
`SpecDocument` is that store. Everything else in the package is a layer over it
— the meta-model (`SpecModel`, `SpecReflection`) that makes generic navigation
possible without generated classes, the byte-stable YAML and Markdown codecs,
the editing and validation tiers, and the Phase-4 CodeSpecs extractor.

It holds **no document values of its own** and contains **no generated typed
classes** — those belong to the per-language `tom_som_<lang>_v0` packages.

## Installation

```bash
pip install tom_som_python_runtime
```

The distribution is `tom_som_python_runtime`; the importable package is
`tom_som_runtime`. The version tracks the TomSpecs **model version**, and
`tom_som_python_v0` pins the same one — upgrade both together (`SOM §4.2`). See
[readme_howtointegrate.md](readme_howtointegrate.md) for the PyPI / git /
editable routes and how to pin.

## Features

### Modules

| Module | Responsibility |
| --- | --- |
| `spec_paths` | The section-path grammar (root / child / list-item segments). |
| `spec_model` | The meta-data loader — the exported class graph (`SpecModel`), with the typed readers of the link annotations (`tom_specs_model_rules.md` §9.7: `SpecSync`, `SpecSummaryOf`, `SpecDerivation`, `SpecInverseOf`, `SpecExtractsLinks`, `SpecSameAs`, and the form-field qualifiers `derived_from`, `inverse_of`, `summary_of`). |
| `spec_place` | The place and filter grammar of the links between places (`tom_specs_model_rules.md` §9.7): `SpecPlace` (parsed, resolved under an anchor to the path its value is stored at, list items written `<list>-*`), `SpecPlaceFilter` (`<SECTIONID>.<field>=<value>`, `\|` alternatives, read by `countOf` too), the `@SameAs` bindings (`spec_same_as_bindings`) and the section positions of a root. |
| `spec_links_validator` | `validate_links` — the link checks of one document: derived copies, rows, lookups and lists in step, inverses named back, ids named in a text with their rows, summaries against their details, `@SameAs` copies against their holders; a value holding pending marks is read with them rejected and listed (`linkValuePending`). A lookup with `newest` (`SpecDerivation.newest`) reads the matching row holding the highest version by `spec_compare_versions` (a tie: the later row), so several matching rows are no `derivedLookupMiss`, and the places it derives are listed in `history_places`. |
| `spec_derive_fields` | `derive_fields` — the derived places of one document written (link ends and rows, derived values and lists, repeats and `@SameAs` copies, then counts, products and ranks), plain or as inline marks in a document under review; a change that cannot be marked exactly is left `unmarkable`; `dry_run` works on a copy; it ends with every list numbered positionally (a `@SameAs` copy's lists in its holder's order), and `SpecDeriveResult.renamed` maps the old item paths; in a release in work (`changes=`) every change is written as release change marks. |
| `spec_document_set` | `SpecDocumentSet` — a project's documents read side by side, one per root, with the anchor pairs of the synced classes; `sync_report` (the shared places of each Phase 3 document against the Blueprint, the links across two documents, pending and unmarkable values, each document's own findings) and `rename_id` (an id renamed in every document at once; `changes=` in a release in work). |
| `spec_prefill` | `prefill` — a Phase 3 document started from the Blueprint: the pairs that hold nothing yet copied with their elements' ids, then derived; `changes=` writes into an existing document as release change marks. |
| `spec_backfill` | `backfill` — the accepted Phase 3 end state carried into the Blueprint as plain values, with one revision entry; refused while a document holds marks or annotation blocks; it ends with every list numbered positionally, so the Blueprint is the document its YAML reads back as; `changes=` writes it as release change marks. |
| `spec_reflection` | Value-free enumeration + path resolution (`SpecReflection`). |
| `spec_document` | A sparse in-memory document — values keyed by section path; the heading change ids of a release (`changes` / `set_changes` / `changes_paths`, SOM §11.2) and the embedded members (`embedded` / `set_embedded` / `embedded_entry`, `embedded_binding`; SOM §11.3 rule 7) among its stores. |
| `spec_document_assembly` | Assembles one document from fragments written in parallel (`SpecDocument.assemble`, `assemble_spec_documents`) — a refusing merge: a place two fragments both write is reported as a `SpecAssemblyOverlap` and yields no document. |
| `spec_typed_values` | Parse/format at the store boundary — the one place the text form of an `int` / `double` / `num` / `bool` / enum-name is decided; a typed value holding inline marks reads as its old value (`som_typed_reading`, SOM §11.9.3). |
| `spec_editor` | The generic meta-model-driven modification API (`SpecEditor`) — typed edits over any path, without a generated facade; an embedded member is written through `set_embedded` (`schemas=`), and with `changes=` (a `SpecChangeWriter`) every value, list item, move (`move_list_item`) and cleared section is written through the release write path. |
| `spec_validator` | Validates a document's values against the model (typed values and references under review read as their old value); `spec_derived_numbers` gives the values `countOf`, `productOf` and `rankOf` call for. `validate_document(model, doc, schemas=...)` runs the ten phases of SOM §9, the link checks of `validate_links` as phases 9 and 10, the embedded members against their JSON Schemas as phase 11 (findings with the `line` in the stored YAML; `embeddedComments` a warning, `is_warning`), then the review annotations (with the change-item token findings `changeTokenWithoutMark`, `changeTokenMalformed`, `changeItemInvalid`) and the heading change ids (`changesMalformed`); a document holding release change marks is read in phases 1–10 as the release has it. |
| `spec_text_pattern` | The portable pattern subset (`SomTextPattern`) — a hand-written leftmost-first backtracker over UTF-16 code units, so match spans agree with every other runtime. `re` is not used, and this module converts to code units explicitly (`utf16_units`) rather than iterating characters: a Python string is a sequence of *code points*, which agrees with code units throughout the BMP and diverges above it. |
| `spec_query` | The lexical/structural query surface (`SpecQueryEngine`, `SpecQuery`, `SpecQueryCursor`) plus the flat tier-1 node projection (`SpecNodeProjection`). |
| `spec_node_creation` | The constrained node-creation gate (`check_add_node`, `SpecNodeCreator`) — a document may only grow in ways the model permits. |
| `spec_document_yaml` | Byte-stable `*.tomspecs.yaml` codec (`SOM §12`): an embedded member written as the YAML list or mapping itself, canonically (SOM §12.3 rule 8; `encode` / `decode` take `schemas=`), the heading change ids as the list `changes:` after `units`. |
| `spec_document_markdown` | Meta-data-driven Markdown import/export codec (`SOM §11`): the emitter writes the reading view's form tables, record tables, reference lines and section tables with an anchor in every heading, a value no table cell holds as a `Field:` paragraph (SOM §11.2, §11.4, §11.5); the parser reads them (a form or section table headed `TomSpecField` or `DocSpecsField`, any case; the writer writes `TomSpecField`) and the older `Field:` layout; an import accepting rejections keeps each rejected block as a `rejected` div for review (SOM §11.7); a stripped rendition's readable header and styled-div headings below level six are written on request (`heading_divs`, `readable_header`) and read back, its appendix not read (SOM §11.1, §11.2); the anchors below a list item and in a `@SameAs` copy are qualified, a `linked` marker follows each markable heading and the generated parts open their sections (SOM §11.2, §11.11, §11.12; options `linked_markers`, `generated_parts`), all removed on parse; an embedded member is its section's one fenced `yaml` block, the heading change ids the heading key `changes="…"` (SOM §11.2). |
| `spec_document_markdown_linked` | The rendition's navigation: qualified anchors below a list item and in a `@SameAs` copy (SOM §11.2), the `linked` marker of each link (`Also in`, `Summary of`, `Summarised in`, `Derived from`, `Extracted from`, `Copy of`, `Copied to`) and the summary rows' `Id` links (SOM §11.11). |
| `spec_document_markdown_generated` | The rendition's generated parts (SOM §11.12): the requirement views' tables in `derived` blocks, read back as nothing. |
| `spec_markdown_table` | `spec_markdown_table_row` — the table row every Markdown writer of the runtime emits, in the compact style markdownlint asks for (MD060): one space either side of a cell, `\| \|` for an empty one. |
| `spec_codespecs_extract` | The Phase-4 CodeSpecs specification extract generator (`CodeSpecsExtractor`, `CodeSpecsAreaCatalog`) — one extract per CodeSpecs area, collecting every value `@CodeSpecKind` routes there **verbatim and with provenance**. It copies and indexes; it never summarises or composes. Walks one `@Document` root, resolved at construction from an optional root-type argument (`codespecs_prompt.md` §5). |
| `spec_generation_units` | The generation-unit register of a document (SOM §11.2): `spec_generation_units` reads each unit (`SpecGenerationUnit`: id, kind, mappings per area, the standard `emitters` it ships), recognised by `@NoArtifact(generation)` as validation phase 8 recognises it; `K_SPEC_STANDARD_EMITTERS` lists the emitters an emitter may name (phase 8 reports any other as `unitEmitterUnknown`); `spec_default_units` is the default destination of an area — the extract fills an entry's `units` from it when no section stores units. |
| `spec_impact_walk` | The impact walk of the `tom_specs` change mode: `spec_impact_walk` lists every section of every document root of the model for a specification (a root without a document over an empty one) — section-id chain, class, fill state, value count, CodeSpecs routing — and an empty list of sections as a template `<list>/*`; `spec_impact_level` records how far the project has come from a listing of its spec root; `spec_impact_document_files` finds the current documents in that listing; `spec_impact_walk_markdown` writes the table. Pure (no IO). |
| `spec_codespecs_gate` | The Phase-4 Stage-A gate (`CodeSpecsGate`) — checks A1–A5 of `codespecs_prompt.md` §4 run as one over model, document, area catalogue (its `gate` tables) and DocSpecs schema; a check that cannot run is reported not run and fails the gate. |
| `spec_codespecs_records` | Reads a Phase-4 run back: `CodeSpecsExtract.from_yaml` (the byte-stable inverse of `to_yaml`), the Stage-B gate record `gate.verdicts.yaml` (`CodeSpecsGateRecord` — read, checked, written), and `CodeSpecsExtractSet`, a tree of extracts scoped by its gate record. |
| `spec_review_annotations` | Review annotations (SOM §11.9): comments, questions and their answers (team and individual), inline marks (in headlines too, under `K_SPEC_HEADLINE_FIELD`), conflict blocks, change times and attribution (`SpecReviewAnnotations`). Release change marks (a change mark followed by a change-item token `{#CHI-ITEM-3}`) are listed (`release_change`, `change_items`), validated and never decided in a review (`SpecMarkSkip`; an explicit decision refused); with `change_writer=` (a `SpecChangeWriter`) `set_marked`, `mark_against`, `decide_marks`, `accept_all_marks` and `remove_all_annotations` write through the release write path (`SpecMarkRefusal` when a bound embedded member refuses). The text level: `change_mark_text`, `accept_release_changes_text`, `reject_release_changes_text`, `release_clean_text`, `has_release_change_marks`, `release_change_marks_of`, `format_change_token`, `change_token_problem`, `remove_annotation_blocks_text`, `replace_annotation_blocks_text`. |
| `spec_review_merge` | Team review (SOM §11.9.8): `merge_reviews` merges the returned copies of a round into one document with votes, individual answers and conflict blocks. |
| `spec_answers` | A review round's answers (SOM §11.9.7): `extract_answers` and `render_answers` (`answers.md`). |
| `spec_meta` | The metadata tree types (`SomMetaTree`, `SomMetaNode`, …) the YAML codec and the facade navigate by. |
| `spec_meta_bridge` | `build_som_meta_tree` — the metadata tree of a model, for one root or all. |
| `spec_meta_diff` | `som_meta_node_diff` — the first difference between two metadata trees, or `None` (form fields compared with their `code`, `url` and `multi_paragraph` flags). |
| `spec_notation` | The reading notation's scanner (DocSpecs Reading Notation): `scan_notation` returns a value's divs, spans and citations (`NotationElement`, UTF-16 ranges) and the notation's findings (`NotationFinding`, `NotationFindingCode`, `notation_severity`), which the DocSpecs validator reports as rules. |
| `spec_document_strip` | Stripped renditions (SOM §11.10): `strip_notation_text` drops, unmarks or moves to an appendix the secondary prose of named kinds of one value (`SpecStripOptions`, `SpecStripOptions.from_names`, `SpecStripUsageError`) and answers the stripped text with its counts, appendix entries and pieces (`SpecStripTextResult`, `SpecAppendixEntry`, `SpecStripPiece`, UTF-16 offsets); `SpecDocumentStrip.strip` strips a whole document with the emptying rule and writes its readable rendition, the readable header (`SpecReadableHeader`, `SpecReadableSource`) and the appendix *Notes* included (`SpecStripResult`, `SpecStripValueRef`, `SpecStrippedValue`, `SpecStripKept`, `SpecStripFinding`); dropping or unmarking `linked` / `derived` leaves the markers / generated parts out. |
| `spec_section_id` | List-item section ids: `generate_list_item_section_id`, `encode_two_letter_date`, `effective_list_item_section_id`. |
| `spec_serialization_order` | `SpecSerializationOrder` — the model's member order, which every codec writes in. |
| `spec_document_merge` | The merge back (SOM §11.10): `merge_stripped_value` merges one edited value onto its original (`SpecStripValueMerge`, `SpecStripMergePlaced`, `SpecStripMergeConflict`), `SpecStripMerge.merge` an edited `.readable.md` onto its document — pieces put back or placed, conflicts and refused edits reported (`SpecStripMergeRefusal`), a stale original merged three ways from the original at the export (`SpecStripMerge.git_show_file` reads it from git; `SpecStripMergeResult` with `merged`, `report`, `exit_code`; `SpecStripMergedValue`, `spec_strip_merge_label`); `changes=` writes the merge as release change marks. |
| `docspecs_validator` | DocSpecs Markdown documents: the schema-free parse (`DocSpecsDocument`) and the schema check (`DocSpecsValidator`), with the nine reading-notation rules (`tom_specs=True`: scanned per form-field value, unknown kinds and classless divs reported); it reads the reading view's form tables (headed `TomSpecField` or `DocSpecsField`, any case), list bodies (`refs`, `records`), section tables and styled-div headings, and the embedded YAML sections of a `format: yaml` type with a `content:` block (`schemas=` the resolver of their JSON Schemas); a stripped rendition's readable header and appendix are skipped. |
| `spec_embedded` | Embedded sections (SOM §11.3 rule 7, SOM §12.3 rule 8): a member annotated `@ContentType('Embedded', …)` (`SpecEmbeddedContent.of_field`, `spec_embedded_content_at`) — or a DocSpecs section type's `content:` block (`SpecEmbeddedContent.from_doc_specs`) — holds a YAML value checked against a JSON Schema. `embedded` / `set_embedded` / `embedded_entry` (also `SpecDocument` methods) read, write canonically (`write_embedded_yaml`, `embedded_yaml_lines`: keys in the schema's order via `embedded_schema_view`, block style, quoting only where YAML needs it; `is_embedded_block_string`, `embedded_double_quoted`) and address an entry by its item key; `SpecEmbeddedBinding` makes every write of an embedded member canonical or refuses it (`SpecEmbeddedException`); `embedded_canonical_text` keeps a carried-over value canonical. The reading (`parse_embedded_yaml`; YAML 1.2 core schema over PyYAML's composer, node lines by JSON Pointer, dates kept as strings, aliases expanded) and the checks (`check_embedded_yaml`, `check_embedded_value`, `check_embedded_stored`: shape, item key, schema). |
| `spec_json_schema` | The JSON Schemas of embedded sections: `SpecSchemaResolver` (override folders by `<id>/<version>/<id>.schema.json`, then the bundled copies; paths relative to `base_dir`, `file:` URIs; never the network), `SpecJsonSchemaChecker` (the keywords the bundled schemas use, errors with JSON path and pointer, unsupported keywords reported once per location) and `SpecSchemaView` (the key order the canonical writing follows; `is_prose`, `K_SPEC_PROSE_MEDIA_TYPE`). |
| `spec_bundled_schemas` | Generated, not edited: `SPEC_BUNDLED_JSON_SCHEMAS`, the published `change-report`, `dependency-change` and `todo` schemas the runtime resolves by `$id`, byte for byte (`dependency-change` and `todo` 1.0 to 1.4), written by `tom_som_conformance/tool/bundle_embedded_schemas.dart` from `tom_binaries/schemas/`. |
| `release.spec_change_items` | The change items of a release as the documents name them (SOM §11.2 `changes`): `CHI-ITEM-<n>` or `<version>:CHI-ITEM-<n>` (`K_CHANGE_ITEM_PATTERN`, `SpecChangeItemRef.parse`), the release version pattern (`K_RELEASE_VERSION_PATTERN`), and `changes_problem` — why a heading's change ids are no list of distinct change items (`changesMalformed`). |
| `release.spec_release` | The release document `PRM` read with its Solution Blueprint (`tom_specs_model_rules.md` §2.7): `SpecRelease.read(doc_set)` answers typed views of the release (`SpecReleasePart`, with `taken_in`, `replays` and `owed_replays`), its change set (`SpecChangeItem`, `SpecDefectDetail`), providers, dependency changes (`SpecDependencyChange`, from the embedded `DEPCH` member), synchronization points, impact set and delivery record. |
| `release.spec_release_checks` | The checks of a release: `release_checks(doc_set, at_gate=...)` (references resolve, categories fit the kind by `K_RELEASE_CATEGORY_TABLE`, a category C feature not blocked, every heading change id names an item of the change set or a qualified taken-in item, a category F item complete at a gate, delivered only when the delivery record's conditions hold) and `release_line_findings` (versions unique, bases released, one release in work per line); findings `SpecReleaseFinding`. |
| `release.spec_change_marks` | The write path of a release in work (SOM §11.9.3 *Release change marks*, SOM §11.2 `changes`): `SpecChangeContext` (the change items, author and time a write is attributed to), `SpecChangeWriter` (values marked against their round original, structure recorded in the heading change ids, `release_view` / `adopt` for whole operations), `spec_change_mode` / `spec_release_of_prm` (whether a release marks its writes), `SpecChangeRefusal`. |
| `release.spec_version_compare` | Two versions of one document compared value by value (`compare_spec_versions`): content, form fields, headlines, `codeSpec`, `units`, list items matched by section id (`item`, `itemId`, `order`), embedded values by entry (`diff_embedded_values`); `SpecCompareView` reads each text as the release has it or raw. |
| `release.spec_diff` | The semantic diff of two document sets by document path (`spec_diff`, `spec_diff_markdown`): fragments assembled first, changes `added`, `removed`, `moved`, `changed` with a word-level text diff, embedded values by key, the marks modes `accept` / `reject` / `keep`, a subtree; refused `fromDocuments` / `toDocuments` (`SpecDiffRefusal`). |
| `release.spec_three_way_merge` | The three-way merge of two versions against their common base on the review merge engine (`merge_three_way`): added, removed and moved list items and sections, embedded YAML merged by key, conflicts as `X-<n>` blocks, items both added under one id taken beside ours (`SpecThreeWayRename`); `split_into_fragments` writes the merge back into its fragments. |
| `release.spec_round_end` | The end of a review round (`round_end`): the round change report's data and its `change-report/1.0` DocSpecs Markdown with the embedded YAML section (`1.2` with planning writes), then every release change mark removed while reviewers' proposals stay; `base_to_release_report` for a whole release; `SpecRoundEndRefusal`. |
| `release.spec_section_history` | One section's history over a release's round reports (`section_history`; `SpecChangeReport.read` reads a report back). |
| `release.spec_release_report` | A release's change report (`release_report`): the round reports in order, the base-to-release report, the completeness check (`escapedChange`) and the `change-report/1.1` index. |
| `release.spec_take_in` | Another line's released release taken into a release in work (`take_in`): the three-way merge written as change marks naming qualified items (`1.4.1:CHI-ITEM-2`), the overlap with an impact set (`SpecTakeInOverlap`); `SpecTakeInRefusal`. |
| `release.spec_release_folder` | A new release folder's documents (`create_release_folder`): the base's documents carried over, the `PRM` started; `compare_release_versions`, `release_version_bump`; `SpecReleaseFolderRefusal`. |
| `release.spec_impact_set` | The impact set of a release (`impact_set`) from the impact walk and the verdicts, with its size measure, the tests map (`read_impact_tests_map`) and the evaluation (`impact_evaluation_markdown`); `code_specs_ir_document`. |
| `release.spec_change_set` | The change set's operations on the `PRM` (`apply_change_set_ops`: add, remove, move, confirm items; `SpecChangeSetError`). |
| `release.spec_replay` | A released release's change items replayed onto another line (`replay`), a replay owed (`owe_replay`) and the owed replays' states (`owed_replay_states`); `SpecReplayRefusalCode`. |
| `release.spec_sync_check` | The cross-product check over shared sections (`sync_check`, one `SpecSyncVerdict` per section): `shared_sections_of`, `resolve_shared_section`, `shared_section_values`, `section_extract` (with `set`, a `SpecDocumentSet`: the ids the section's own document does not hold are taken from the set's other documents, the Blueprint last, each giving a `SpecExtractFragment`), `extract_body_documents` (the documents of an extract's text, split at `---`), `align_extract`. |
| `release.spec_consolidate` | A major's releases consolidated (`consolidate`: delivered and not delivered items, open dependency changes, `SpecConsolidationFindingCode` findings); `release_minor_line`. |
| `release.spec_major_baseline` | The history reset of a new major (`major_baseline`: the baseline revision entry per document, `SpecBaselineStatus`, `SpecMajorBaselineRefusalCode`; `revision_list_path`, `spec_item_id_of`, `release_major_of`, `baseline_entry_id`) and the clarification merge (`clarification_worklist`, `test_mappings_of_backlinks`, `check_clarifications` with `SpecClarificationFindingCode`, `SpecClarificationOutcome`). |
| `release.spec_release_views` | What the documents say for a release (`release_view_features`, `release_view` with `SpecReleaseViewLater`, `SpecReleaseViewState`), its notes (`release_notes`) and the trace of a change item or a section (`spec_trace`, `SpecTraceState`). |
| `release.spec_defect_tools` | The criteria and examples of a release's documents the defect checks map to tests (`spec_criteria`, `SpecCriterion`, `K_CRITERION_LISTS`). |
| `release.spec_dep_check` | The dependency double check (`check_dependencies`: the `PRM`'s dependency changes and change items against a todo snapshot, `SpecDepTodo` with `SpecDepTodoProcess`; options `other_releases`, `excused_entries`, `gate`, `prm_file`, `integration_at`), its `SpecDepCheckResult` of `SpecDepCheckFinding`s with a `SpecDepCheckCode`; `phase_after_gate`. |
| `release.spec_dep_update` | The dependency update (`plan_dependency_update`, `apply_dependency_update`: the `PRM`'s dependency changes against a todo snapshot, `SpecDepTodo` with its `due`; options `owner_quest`, `prm_source`, `interface_bodies`, `provider_releases`, `phase_dates` and the double check's), its `SpecDepUpdateResult` with the plan `SpecDepUpdatePlan` (`dependency-update-plan/1.0`: create, update, place, proposals, messages, derived, prm_writes, check) and `write_to` (`set_embedded`, no change marks); `SpecDepUpdateRefusal`, `SpecDepProposalKind`, `dep_update_id_stem`, `dep_group_tracking_status`, the constants (`K_DEP_UPDATE_PLAN_FORMAT`, `K_DEP_TRACKING_FLOW`, `K_DEP_UPDATE_ON_EVENT`, `K_DEP_ENTRY_STATES`, ...), and the planning writes the round end reads (`spec_planning_writes`, `K_DEP_CHANGES_MEDIA_TYPE`, `K_DEP_PLANNING_PLACES`). |
| `release.spec_candidates_sync` | The candidates sync (`plan_candidates_sync`: the Solution Blueprint's deferred features and the open features of its stage plan against the product's released releases, those in work and a todo snapshot, `SpecDepTodo` with its title, description, group kind, product and `blocked_by`; options `quest`, `product`, `blueprint_source`), its plan `SpecCandidatesSyncPlan` (`candidates-sync-plan/1.0`: ensure_groups, create, update, move, cancel, findings, releases, candidates_group, id_stem; `is_empty`); `candidates_sync_id_stem`, `candidates_file_of` and the constants (`K_CANDIDATES_SYNC_PLAN_FORMAT`, `K_CANDIDATES_SYNC_PLAN_VERSION`, `K_CANDIDATES_SYNC_PLAN_SCHEMA_ID`, `K_CANDIDATE_FLOW`, `K_CANDIDATE_FLOW_ACCEPTED`, `K_CANDIDATE_CATEGORY_FEATURE`, `K_CANDIDATE_CLOSED_STATUSES`). |
| `spec_schema_validation` | `validate_spec_document` — the DocSpecs schema tier over a document's Markdown rendition. |
| `som_facade` | Editing-facade base types (`SomNode`, `SomScalar`, `SomList`) for the generated `tom_som_python_v0`. |

## Quick start

```python
from tom_som_runtime import SpecDocument

doc = SpecDocument()
doc.set_content("SBP/content", "A platform that unifies our order systems.")
print(doc.content("SBP/content"))
# A platform that unifies our order systems.
```

## Usage

### The generic path

Load the exported class graph, then resolve paths against it — no generated
classes involved:

```python
import json
from tom_som_runtime import SpecModel, SpecReflection, validate_document

model = SpecModel.from_json(json.loads(meta_json))
reflection = SpecReflection(model)

print(reflection.resolve("SBP/content") is not None)
# True
print(validate_document(model, doc) == [])
# True
```

### Requirements

- Python ≥ 3.9
- PyYAML ≥ 6.0 (the YAML decoder + the encoder's self-verification, mirroring
  Dart's `package:yaml`).

This is the one SOM runtime with an external dependency; the other eight ship
hand-rolled, dependency-free readers.

### Building and running the tests

Correctness is defined by the shared, language-agnostic conformance corpus in
[`tom_som_conformance/corpus`](../tom_som_conformance), generated from the Dart
reference. This port is validated against the exact same goldens every other
port uses (`SOM §19`):

```bash
python3 tests/conformance_runner.py   # → "OK: N checks passed"
testkit :test                         # conformance + the per-module suites
```

The runner asserts byte-for-byte equality of the YAML and Markdown encodings, the
document round-trips, and the reflection / validation / operations behaviour.
It also replays the section-automation tables of this port so far: the link
readers and the place / filter grammar (`link_reader_cases.json`),
`validate_links` (`link_validation_cases.json`), the typed inline marks
(`typedCases`), the document set with `sync_report` and `rename_id`
(`document_set_cases.json`), `derive_fields` (`derive_cases.json`), `prefill`
and `backfill` (`prefill_cases.json`, `backfill_cases.json`), the rendition's
navigation and generated parts (`link_rendition_cases.json`, and the schema tier
over the real model's renditions with and without them,
`uam_requirements_cut.json`) — over the fixture model `corpus/links.meta.json` and, for the
cases naming it, the real model of `tom_som_dart_v0/meta/`.

It replays every case of `embedded_cases.json` (`tests/embedded_case_runner.py`),
of `release_check_cases.json` (`tests/release_case_runner.py`) and of
`release_mark_cases.json` and `change_write_cases.json`
(`tests/change_mark_case_runner.py`), each writing its outcome log to
`tom_som_conformance/golden/<area>/python.log` (`embedded`, `release`,
`release_marks`, `change_write`; `UPDATE_EMBEDDED=1`, `UPDATE_RELEASE=1`,
`UPDATE_CHANGE_MARKS=1` rewrite them) and checking it byte for byte against
the committed file and against `dart.log`. Each runner also runs alone
(`python3 tests/embedded_case_runner.py`).

The document-level release tools have one runner each,
`tests/<table>_case_runner.py` over `corpus/<table>_cases.json`, writing
`golden/<table>/python.log` byte-equal to `dart.log`: `diff`,
`three_way_merge`, `round_end`, `section_history`, `take_in`,
`release_folder`, `impact_set`, `release_report`, `change_set`, `replay`,
`sync_check`, `consolidate`, `major_baseline`, `clarification`,
`release_views`, `defect_criteria`, `dep_check`, `dep_update` and
`candidates_sync` (`UPDATE_<TABLE>=1`, e.g.
`UPDATE_DIFF=1`, rewrites one; `UPDATE_CORPUS=1` every one but
`release_folder`). `tests/section_extract_case_runner.py` replays
`corpus/section_extract_cases.json` (the interface extract across the
documents of a set), every case against its `expect`; it has no log.

### Writing in a release

Once a release is in work, every change a writer makes to its documents is a
release change mark naming the change items it serves (SOM §11.9.3, *Release
change marks*), and the section the changed value belongs to — not its
parents — collects the items in its heading change ids (SOM §11.2
`changes`). `SpecChangeWriter` is the one write path:

```python
from tom_som_runtime import SpecChangeContext, SpecChangeWriter, spec_release_of_prm

writer = SpecChangeWriter.for_release(
    doc,
    spec_release_of_prm(model, prm),
    SpecChangeContext(["CHI-ITEM-3"], author="agent_spec_author"),
    model=model,
)  # None: the release writes plain
if writer is not None:
    writer.set_content("SBP/SCOPE", "Sessions expire after 15 minutes.")
# Sessions expire after {~~ 30 ~> 15 ~~}{@agent_spec_author …}{#CHI-ITEM-3} minutes.
```

- **When it marks** (`spec_change_mode`): a release `inWork`, its kind not
  `initial`, with a change set. The initial development, a planned release
  and one without a change set write plain (`for_release` answers `None`); a
  `released` or `withdrawn` one refuses every write (`releasedFolder`) unless
  `allow_released`. A context without items is refused
  (`noActiveChangeItems`), an item of neither form too (`changeItemInvalid`).
- **A value** (`set_value`, `set_content`, `set_form_field`, `set_headline`)
  is marked against its round original with `change_mark_text`: a second edit
  of a passage updates its mark, never nests one; a mark overlapping an
  earlier item's names both; an unchanged mark keeps its tokens. A reviewer's
  proposal (a mark without a token) stays a mark of its own; a write that
  would change the passage it holds is refused (`reviewMarkInTheWay`).
- **Structure**: a new list item gets the items in its own heading's change
  ids and its values are written plain; a removed one puts them on its
  list's heading; a moved or renamed item keeps its ids and gets the items;
  `clear_section` marks every value deleted (all or nothing).
- **Embedded values** (`set_embedded`): the prose fields of an entry — a
  string whose schema declares `contentMediaType: text/markdown` — are
  marked inside the string; every other changed key is recorded only through
  the heading change ids of the embedded section; a new entry is plain.
- **Whole operations** run plain on the release's view of a document
  (`release_view`: its release change marks accepted) and hand the result to
  `adopt`, which writes it as release change marks (all or nothing).
  `derive_fields`, `backfill`, `prefill` and `rename_id` take `changes=` (a
  `SpecChangeContext`) and do this; `SpecEditor` (`changes=`),
  `SpecReviewAnnotations` (`change_writer=`) and `SpecStripMerge.merge`
  (`changes=`) write through the same writer.

A release change mark is never decided in a review (accept all and reject all
report it as skipped, `changeMark`; an explicit decision is refused). With a
`change_writer`, `decide_marks`, `accept_all_marks` and
`remove_all_annotations` write an accepted proposal as a release change mark;
`remove_all_annotations` keeps the release change marks and refuses a
conflict block.

## Architecture

```text
        typed path                          generic path
  tom_som_python_v0 facade  ─────▶   SomNode / SomScalar / SomList
            │                                   │
            └───────────────┬───────────────────┘
                            ▼
                      SpecDocument         sparse, path-keyed value stores
                            │
        ┌───────────────────┼────────────────────┐
        ▼                   ▼                    ▼
  SpecReflection       SpecEditor          spec_document_yaml
  SpecQueryEngine      validate_document   spec_document_markdown
        │
        ▼
     SpecModel  ◀── meta/spec_model.meta.json
```

| Type | Responsibility |
| --- | --- |
| `SpecDocument` | The sparse, path-keyed store of a document's content, form and list values. |
| `SpecDocument.assemble` | Merges ordered `(name, document)` fragments into one document, refusing any place two fragments both write (`SpecDocumentAssembly`, `SpecAssemblyOverlap`). |
| `SpecDocument.move_list_item` | Moves a list item to another position of its list, or into another list of the same element class; renumbers the affected lists, carries every value under each item and pins the old id of an anonymous item whose position changed (`SpecListItemMove`). `rekey_review` re-keys a `review:` pass with the move's `renamed` map. |
| `SpecModel` | The exported class graph — roots, classes, fields, annotations. |
| `SpecReflection` | Resolves and enumerates paths against the model without reading values. |
| `SpecEditor` | Typed edits over any path, driven by the meta-model rather than by generated classes. |
| `SpecNodeCreator` | The creation gate — a document may only grow in ways the model permits. |
| `validate_document` | The instance tier: a filled document's values checked against the model. |
| `spec_document_yaml` | Byte-stable `*.tomspecs.yaml` encode/decode. |
| `spec_document_markdown` | DocSpecs-conform Markdown export (the reading view's tables), parse (the tables and the older `Field:` lines, rejected blocks kept for review) and round-trip. |
| `SpecQueryEngine` | Lexical/structural search over a document, matching with `SomTextPattern`. |
| `CodeSpecsExtractor` | The Phase-4 extract generator — one verbatim, cited extract per CodeSpecs area. |
| `SpecGenerationUnit` | One generation unit of a document's register, with its mapping per area and its standard emitters (`spec_generation_units`). |
| `CodeSpecsGate` | The Phase-4 Stage-A gate — checks A1–A5, one `CodeSpecsGateReport`. |
| `CodeSpecsExtractSet` | A run's extracts read back and scoped by the gate record (`CodeSpecsGateRecord`). |
| `SomNode` / `SomScalar` / `SomList` | The editing-facade base types the generated `tom_som_python_v0` classes extend. |

## Ecosystem

```text
  tom_specs_model ──▶ tom_specs_clitool ──tomspecs :som-generate──▶ tom_som_python_v0
   (the model)          (the generator)                     (typed facade)
                                                                  │ depends on
                                                                  ▼
                                                      tom_som_python_runtime  ← this package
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
| [tom_som_python_v0](../tom_som_python_v0) | The generated typed facade over this runtime — the normal path. |
| [tom_som_dart_runtime](../tom_som_dart_runtime) | The Dart reference this port transcribes. |
| [tom_som_conformance](../tom_som_conformance) | The shared corpus and the cross-language drivers that run every port against it. |

## Status

Version **1.32.0**, tracking the TomSpecs model version.
`testkit :test` runs its suites and the conformance runner against the shared
corpus; the counts are in its output, not here.
