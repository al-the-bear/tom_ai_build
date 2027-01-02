# tom_som_c_runtime — generic C SOM runtime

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

Generic TomSpecs object-model runtime (C). Paths, model, reflection, document,
validator, YAML/Markdown codecs; zero external dependencies (C standard library
only).

## Where this fits

TomSpecs specifications are documents with a *typed shape*: a spec model
describes which sections exist, what each may contain and how it serializes. The
SOM makes that model usable from nine languages, and each language is a **pair**
— a hand-written runtime (this library) holding everything that is the same
everywhere, and a generated `tom_som_c_v0` facade holding the typed accessors for
one model version. Without the split, every regeneration would rewrite the
document store, the codecs and the validator; with it, the generator emits only
what actually changes when the model changes.

This library is a faithful transcription of the Dart reference,
[`tom_som_dart_runtime`](../tom_som_dart_runtime), and of the Python, Java,
JavaScript, TypeScript, Go and Rust ports — it invents nothing, and "faithful" is
a measured claim rather than an intention: every port is validated against the
same goldens, byte for byte (`SOM §19`). Reach for it directly when you drive the
generic API by section path; otherwise link the typed facade, which links this
in.

## Overview

A SOM document is **sparse and path-keyed**: values live in three stores
(content, form fields, list sequences) under the globally-unique section-ID path
they belong to, and an absent key means "no value" rather than an empty one.
`SpecDocument` is that store. Everything else in the library is a layer over it —
the meta-model (`SpecModel`, `SpecReflection`) that makes generic navigation
possible without generated structs, the byte-stable YAML and Markdown codecs, the
editing and validation tiers, and the Phase-4 CodeSpecs extractor.

It holds **no document values of its own** and contains **no generated typed
structs** — those belong to the per-language `tom_som_<lang>_v0` projects.
`include/tom_som_c_runtime.h` is the umbrella header; the per-module headers may
also be included directly.

## Installation

C has no package registry, so the library is distributed as a library + headers +
pkg-config file, or as a source tarball:

```sh
make install PREFIX=/usr/local   # headers, static/shared libs, and the .pc file
make dist                        # build/tom_som_c_runtime-<version>.tar.gz
```

`make install` honours `DESTDIR` for staged / packaged installs and lays down the
versioned `.so` soname symlinks. The pkg-config `Version` tracks the TomSpecs
**model version**, and `tom_som_c_v0` pins the same one — upgrade both together
(`SOM §4.2`). See [readme_howtointegrate.md](readme_howtointegrate.md) for the
pkg-config / vendored-tarball / in-tree-monorepo routes and how to pin.

## Features

### Modules

| File | Responsibility |
| --- | --- |
| `spec_paths.c` | The section-path grammar (root / child / list-item segments). |
| `spec_model.c` | The meta-data loader — the exported class graph (`SpecModel`, `SpecRoot`, `SpecClass`, `SpecField`, …). |
| `spec_model_links.c` | The typed link readers (`tom_specs_model_rules.md` §9.7): `SpecSync` (`SpecListRelation`), `SpecSummaryOf`, `SpecDerivation`, `SpecInverseOf`, `SpecExtractsLinks`, `SpecSameAs`, read through `spec_annotations_synced_with`, `_summary_of`, `_derived_from`, `_extracts_links`, `_same_as` over a class's or a field's annotations and the form-field qualifiers `derived_from` / `inverse_of` / `summary_of`; a string → string argument keeps the meta's order (`SpecStringPairs`). |
| `spec_place.c` | The place and filter grammar of the link vocabulary: `SpecPlace` and `SpecPlaceFilter` (`\|` alternatives) resolved under an anchor without reading a value (`SpecPlaceResolution`, `SpecPlaceError` with its `SPEC_PLACE_PROBLEM_*`), `spec_same_as_bindings`, `spec_section_positions`. |
| `spec_links_validator.c` | `spec_validate_links` — the link checks of one document: derived values against their sources, summaries against their detail lists, each end of a link against the other, ids named in a text against the link rows (an entry named by its id or by the number its headline starts with, `FR-74`), `@SameAs` copies against their holders, pending changes read with every mark rejected; `SpecLinkValidator` collects beside each finding the fix `deriveFields` writes (`SpecLinkFix`, an `addRow`'s values and a derived list's tuple places in their write order). A lookup with `newest` reads the matching row whose `newest` value is the highest version (`spec_compare_versions`, a tie to the later row), several matching rows then being no `derivedLookupMiss`, and its places are listed in `history_places`. |
| `spec_document_set.c`, `spec_document_set_check.c` | The document set (`tom_specs_model_rules.md` §9.7): a project's documents read side by side, one per root (`SpecDocumentSet`, from documents, fragments or files; its anchor pairs `SpecSyncPair`); `spec_sync_report` — the shared places of each pair compared element by element and value by value, the summaries and inverses across two documents checked, pending and unmarkable values listed (`SpecSyncReport`, `SpecSyncFinding`); `spec_rename_id` — an id renamed in every document at once. |
| `spec_derive_fields.c` | `spec_derive_fields` — the derived places of one document written in three steps from the link fixes `SpecLinkValidator` collects, in their write order: plain or as inline marks under review, in place or as a dry run; then each `@SameAs` copy's lists in its holder's order and every list numbered positionally (`renamed` maps the old item paths). With `SpecDeriveOptions.changes` (a release in work) it runs plain on the release view and writes its result as release change marks (`spec_change_writer_adopt`). |
| `spec_backfill.c` | `spec_backfill` — the accepted Phase 3 end state carried into the Blueprint as plain values, with a revision entry, every list numbered positionally; what it leaves is listed with the reason. With `SpecBackfillOptions.changes` (a release in work) it runs on the release views of the set and writes the Blueprint as release change marks. |
| `spec_list_order.c` | The positional numbering of a document's lists (internal, `spec_list_order_internal.h`): every list `<list>-1 ... <list>-n` in one pass over the stores, an order per list, the old item paths mapped to the new; `spec_derive_fields` and `spec_backfill` end with it, so their result is the document its YAML reads back as. |
| `spec_prefill.c` | `spec_prefill` — a Phase 3 document started from the Blueprint: the pairs that hold nothing yet filled once, then derived. With `SpecPrefillOptions.changes` (a release in work) it runs on the release views of the set; an existing document is written as release change marks, a created one plain with the items in its heading change ids. |
| `spec_reflection.c` | Value-free enumeration + path resolution (`SpecReflection`, `SpecResolution`, node-kind constants). |
| `spec_document.c` | A sparse in-memory document — values keyed by section path; the heading change ids of a release (`spec_document_changes`, `spec_document_changes_text`, `spec_document_set_changes`, `spec_document_changes_paths`, `spec_split_changes` / `spec_join_changes`; SOM §11.2) among its stores, and the embedded binding (`spec_document_embedded_binding`, `spec_document_try_set_content`: a bound document writes an embedded member canonically or refuses it; SOM §11.3 rule 7). |
| `spec_document_assembly.c` | Assembling one document from fragments written in parallel (`spec_document_assemble`) — a refusing merge of the plain-data stores: any place two fragments both write is a `SpecAssemblyOverlap`, and an assembly with an overlap yields no document. |
| `spec_typed_values.c` | Parse/format at the store boundary — the one place the text form of an `int` / `double` / `num` / `bool` / enum-name is decided; also the tagged `SomValue` typed positions travel as. |
| `spec_editor.c` | The generic meta-model-driven modification API (`SpecEditor`) — typed edits over any path, without a generated facade; an embedded member is written through `spec_editor_set_embedded_value` (checked against its schema, `SpecEditor.schemas`), and with a `SpecChangeWriter` (`SpecEditor.changes`) every value, list item, move (`spec_editor_move_list_item`) and cleared section is written through the release write path (a refusal in `refusal_code`, `refusal_path`, `refusal_field`; `spec_editor_free`). |
| `spec_validator.c` | Validates a document's values against the model; a typed value or reference holding inline marks is read as its old value (SOM §11.9.3), a `countOf` target as a `SpecPlaceFilter`. `spec_derived_numbers` gives the value every `countOf`, `productOf` and `rankOf` field calls for. `validate_document` runs the ten phases of SOM §9, the link checks of `spec_validate_links` as phases 9 and 10, the embedded members as phase 11 (`validate_document_with_schemas`: against the bundled schema copies or the resolver given; `SpecValidationError.line`, the warning `embeddedComments`, `spec_validation_error_is_warning`), the review annotations with the change-item tokens (`changeTokenWithoutMark`, `changeTokenMalformed`, `changeItemInvalid`), then the heading change ids (`changesMalformed`); a document holding release change marks is checked as the release has it so far. |
| `spec_text_pattern.c` | The portable pattern subset (`SomTextPattern`) — a hand-written leftmost-first backtracker over UTF-16 code units, so match spans agree with every other runtime (standard C has no regex at all, and POSIX `regex.h` would be both a dependency and a different grammar). |
| `spec_query.c` | The lexical/structural query surface (`SpecQueryEngine`, `SpecQuery`, `SpecQueryCursor`) plus the flat tier-1 node projection (`SpecNodeProjection`). |
| `spec_node_creation.c` | The constrained node-creation gate (`spec_check_add_node`, `spec_node_creator_add`) — a document may only grow in ways the model permits. |
| `spec_codespecs_extract.c` | The Phase-4 CodeSpecs specification-extract generator (`CodeSpecsExtractor`) — routes every section by `@CodeSpecKind` / `@FollowUpKind` / `@NoArtifact` and emits one verbatim, provenance-carrying extract per CodeSpecs area. Walks one `@Document` root, resolved at construction from an optional root-type argument (`codespecs_prompt.md` §5). |
| `spec_generation_units.c` | The generation-unit register of a document (SOM §11.2): `spec_generation_units` reads each unit (`SpecGenerationUnit`: id, kind, mappings per area, standard emitters — `SPEC_STANDARD_EMITTERS`), recognised by `@NoArtifact(generation)` as validation phase 8 recognises it; `spec_default_units` is the default destination of an area — the extract fills an entry's `units` from it when no section stores units. |
| `spec_impact_walk.c` | The impact walk of the `tom_specs` change mode: `spec_impact_walk` lists every section of every document root of the model for a specification (a root without a document over an empty one) — section-id chain, class, fill state, value count, CodeSpecs routing (`spec_codespecs_class_routing` / `spec_codespecs_field_routing`, shared with the extractor) — and an empty list of sections as a template `<list>/*`; `spec_impact_level` records how far the project has come from a listing of its spec root; `spec_impact_document_files` finds the current documents in that listing; `spec_impact_walk_markdown` writes the table. Pure (no IO); every result has its `*_free`. |
| `spec_markdown_table.c` | `spec_markdown_table_row` (and `_row_list`, `_put_row`) — the table row every Markdown writer of the runtime emits (SOM §11.4), in the compact style markdownlint asks for: one space either side of a cell, `\| \|` for an empty one. |
| `spec_value_markdown.c` | The canonical form of Markdown inside a value (SOM §11.3, *Markdown inside a value*): `spec_normalize_value_markdown` (compact tables, `*` emphasis, `[ID]` references, lead-ins, `{name}` placeholders, autolinks, blank lines, list nesting; code, quotes, review marks and the codec's divs as written; the Dart regular expressions as UTF-8 scanners), `spec_value_is_markdown` (where it applies) and `spec_link_value_references` (a rendition's `[ID]` as links). The codec stages, the editor stores and the review tools with a `model` mark Markdown values in this form. |
| `spec_codespecs_records.c` | Reads Phase-4 output back: `spec_codespecs_extract_from_yaml` (the inverse of `spec_codespecs_extract_to_yaml`), the Stage-B gate record `gate.verdicts.yaml` (`CodeSpecsGateRecord` — read, checked, written byte-stable), and `CodeSpecsExtractSet`, a set of extract files scoped by its gate record. Failures fill a `CodeSpecsRecordError`. |
| `spec_codespecs_gate.c` | The Stage-A gate (`CodeSpecsGate`, `codespecs_prompt.md` §4): runs A1 (DocSpecs completeness of the rendered Markdown), A2 (`validate_document`), A3 (every section routed, then the extraction), A4 (required marker arguments populated, from the catalogue's `gate` tables) and A5 (carriers still in the model) as one, reporting a not-run check as not run. |
| `spec_document_yaml.c` | Byte-stable `*.tomspecs.yaml` codec (`SOM §12`): an embedded member written as the YAML list or mapping itself, canonically (SOM §12.3 rule 8; `encode_yaml_with_schemas` / `decode_yaml_with_schemas` take a `SpecSchemaResolver`), the heading change ids as the list `changes:` after `units`. |
| `spec_document_markdown.c` | Meta-data-driven Markdown import/export codec (`SOM §11`): the emitter writes the reading view's form, records and section tables and reference lines, with an anchor in every heading (SOM §11.4, §11.5), and with `spec_markdown_export_root_with_options` styled-div headings below level six and a readable header (SOM §11.1, §11.2), the file stem and document files of links to another document root, and the navigation and generated parts on or off; the parser reads them (a form or section table's field column headed `TomSpecField`, which the emitter writes, or `DocSpecsField`, any case), the older `Field:` layout, removes the `linked` marker and the generated blocks, and skips a readable header and a stripped rendition's appendix. |
| `spec_document_markdown_linked.c` | The rendition's navigation, internal to the codec: qualified anchors, the `linked` marker's entries `Also in`, `Summary of`, `Summarised in`, `Derived from`, `Extracted from`, `Copy of`, `Copied to` (SOM §11.11), the summary rows' `Id` links. |
| `spec_document_markdown_generated.c` | The rendition's generated parts, internal to the codec: the requirement views' tables in `derived` blocks (SOM §11.12). |
| `som_facade.c` | Editing-facade base types (`SomNode`, `SomScalar`, `SomList`) for the generated `tom_som_c_v0`. |
| `yaml.c` | Hand-rolled, dependency-free reader for the constrained docspecs YAML subset. |
| `som_json.c` | Hand-rolled, dependency-free JSON reader/encoder (C ships none). |
| `som_util.c` | C-only support: `SomBuf` (string builder), `SomStrList`, `SomMap` (byte-sorted), small numeric/string helpers. |
| `spec_review_annotations.c` | Review annotations (SOM §11.9): comments, questions and their answers (team and individual), inline marks, conflict blocks, change times and attribution (`spec_review_annotations_make`, `spec_review_annotations_list`, …). Release change marks (a mark followed by its change-item token `{#CHI-ITEM-3}`, SOM §11.9.3) are read and listed (`release_change`, `change_items`), never decided in a review (reported as skipped, `SpecMarkSkip`), and written by `spec_change_mark_text` (`SpecChangeMarkedText`); `spec_accept_release_changes_text`, `spec_reject_release_changes_text`, `spec_release_clean_text`, `spec_release_change_marks_of`, `spec_remove_annotation_blocks_text`, `spec_format_change_token`. With a `change_writer`, set-marked and mark-against write release change marks, and deciding marks, accepting all and removing all annotations write an accepted proposal as one. A value a bound document refuses is reported (`SpecMarkRefusal`). |
| `spec_review_merge.c` | Team review (SOM §11.9.8): `spec_review_merge_documents` / `spec_review_merge_markdown` merge the returned copies of a round into one document with votes, individual answers and conflict blocks. |
| `spec_answers.c` | A review round's answers (SOM §11.9.7): `spec_extract_answers` and `spec_render_answers` (`answers.md`). |
| `spec_meta.c` | The metadata tree types (`SomMetaTree`, `SomMetaNode`, …) the YAML codec and the facade navigate by. |
| `spec_meta_bridge.c` | `som_build_meta_tree` — the metadata tree of a model, for one root or all. |
| `spec_meta_diff.c` | `som_meta_node_diff` — the first difference between two metadata trees, or NULL. |
| `spec_section_id.c` | List-item section ids: `spec_generate_list_item_section_id`, `spec_effective_list_item_section_id`, `spec_section_id_pattern_prefix`. |
| `spec_serialization_order.c` | The model's member order, which every codec writes in (`spec_serialization_order_paths`, `spec_serialization_order_order_key`, `spec_serialization_order_form_fields`). |
| `docspecs_validator.c` | DocSpecs Markdown documents: the schema-free parse (`docspecs_parse_document`, `docspecs_document_all_sections`) and the schema check (`docspecs_validator_new`, `docspecs_validator_new_with` for a TomSpecs rendition, `docspecs_validator_new_with_schemas` with the resolver of embedded sections' JSON Schemas, `docspecs_validator_validate_markdown`), the reading notation's nine rules and the seven embedded-YAML rules of a `format: yaml` section type with a `content:` block included; it reads both form layouts (a form table's field column headed `TomSpecField` or `DocSpecsField`, any case), `refs` / `records` list bodies, section tables and styled-div headings (SOM §14), and the rendition's `linked` marker and generated blocks as no text. |
| `spec_document_merge.c` | The merge back (SOM §11.10): `spec_merge_stripped_value` puts the pieces of one value's strip back into its edited text, `spec_strip_merge` merges an edited readable rendition onto its document (three ways from the original at the export when it moved, structural edits refused, the result checked to strip back), `spec_strip_merge_git_show_file` reads that original from git. With `SpecStripMergeOptions.changes` (a release in work) the merged values are written as release change marks. |
| `spec_document_strip.c` | Stripped renditions (SOM §11.10): `spec_strip_notation_text` drops, unmarks or moves secondary prose and review annotations of one value per `SpecStripOptions` (`spec_strip_options_from_names`), returning the stripped text, its pieces and appendix entries; `spec_document_strip` strips a whole document with the emptying rule and writes its readable rendition, the readable header (`spec_readable_header_format` / `_parse`) first and the appendix *Notes* last. |
| `spec_notation.c` | The reading notation's scanner (DocSpecs Reading Notation RN-1 to RN-13): `spec_scan_notation` returns a value's fenced divs, bracketed spans and citation shapes, nested, with byte and UTF-16 offsets, and its findings. |
| `spec_schema_validation.c` | `validate_spec_document` — the DocSpecs schema tier over a document's Markdown rendition. |
| `spec_embedded.c`, `spec_embedded_api.c` | Embedded YAML sections (SOM §11.3 rule 7, SOM §12.3 rule 8): the `content:` block (`spec_embedded_content_from_docspecs`) or a member annotated `@ContentType('Embedded', …)` (`spec_embedded_content_of_field` / `_of_meta` / `_at`), the one fenced `yaml` block (`spec_find_embedded_yaml_block`) and its checks (`spec_check_embedded_yaml`, `spec_check_embedded_value`: shape, item key, JSON Schema; `spec_check_embedded_stored`), findings under the DocSpecs rule names. The SOM side: `spec_embedded` / `spec_set_embedded` / `spec_embedded_entry` read, write canonically (`spec_write_embedded_yaml`: keys in the schema's order, `SpecSchemaView`) and address (`DEPCH#DEP-3`, `spec_embedded_section_id`) an embedded member; `SpecEmbeddedBinding` (`spec_embedded_binding_new`, `_of_tree`, `_retain`, `_release`) makes every write of a bound document canonical or refused (`SpecEmbeddedError`); `spec_embedded_canonical_text` keeps a carried-over value canonical. |
| `spec_embedded_yaml.c` | `spec_embedded_parse_yaml` — a hand-written YAML 1.2 reader of embedded values (block and flow collections, plain, quoted and block scalars, anchors, aliases, tags, comments) into the JSON data model by the core schema, with each node's line by JSON Pointer, the reader's errors with their lines and the first comment's line. |
| `spec_json_schema.c`, `spec_bundled_schemas.c` | The JSON Schemas of embedded sections: `SpecSchemaResolver` (override folders by `<id>/<version>/<id>.schema.json`, then the bundled copies with `spec_schema_resolver_new_bundled`; paths relative to a base folder, `file:` URIs; never the network), `SpecJsonSchemaChecker` (the reference's keyword set, `$ref` through the resolver, its error order and messages, unsupported keywords reported), `SpecSchemaView` (`spec_schema_view_of`, `_property_order`, `_child`, `_items`, `_is_prose`: the property order and the schema of a key or list item the canonical writing reads). `spec_bundled_schemas.c` is generated, not edited: `spec_bundled_json_schema_count` / `_id` / `_text` / `_text_of`, the published `change-report` 1.0 / 1.1 and `dependency-change` and `todo` 1.0 to 1.4 schemas byte for byte (each as string pieces within the C literal limits), written by `tom_som_conformance/tool/bundle_embedded_schemas.dart` from `tom_binaries/schemas/`. The runtime's pattern matcher has no lookahead: the todo and dependency-change schemas 1.0 to 1.3 keep the id pattern `^(?=.*[a-zäñößü])…` and it is reported unsupported here (`embeddedSchemaUnsupported`); 1.4, which the model names and new documents use, writes it without a lookahead and is checked. |
| `spec_change_items.c` | The change items of a release as the documents name them (SOM §11.2 `changes`): `CHI-ITEM-<n>` or `<version>:CHI-ITEM-<n>` (`spec_is_change_item`, `spec_parse_change_item`), the release version pattern (`spec_is_release_version`), and `spec_changes_problem` — why a heading's change ids are no list of distinct change items (`changesMalformed`). |
| `spec_release.c`, `spec_release_checks.c` | The release document `PRM` read with its Solution Blueprint (`tom_specs_model_rules.md` §2.7): `spec_release_read` answers typed views of the release (its taken-in releases, replays and owed replays), its change set, providers, dependency changes (the embedded list `DEPCH`), synchronization points, impact set and delivery record (`spec_release_to_json`). `spec_release_checks(…, at_gate)`: references resolve, categories fit the kind (`spec_release_category_table_json`, `spec_release_category_condition`), a category C feature is not blocked, every heading change id names an item of the change set or a qualified taken-in item, a category F item at a gate is complete, delivered only when the delivery record's conditions hold; `spec_release_line_findings` checks versions, bases and the releases in work per line (`SpecReleaseFinding`). |
| `spec_change_marks.c` | The write path of a release in work (SOM §11.9.3 *Release change marks*, SOM §11.2 `changes`): `SpecChangeContext` (the change items, author and time a write is attributed to), `SpecChangeWriter` (`spec_change_writer_new` / `_for_release`: values marked against their round original, structure recorded in the heading change ids, embedded prose marked inside its strings, `spec_change_writer_adopt` of a whole operation's result), `spec_change_mode` and `spec_release_of_prm` (whether a release marks its writes), `spec_release_view`, `SpecChangeRefusal` (`releasedFolder`, `noActiveChangeItems`, `changeItemInvalid`, `reviewMarkInTheWay`), and `spec_rename_id_in_release`. |
| `spec_version_compare.c` | Two versions of one document compared value by value (`spec_compare_spec_versions`, `SpecVersionComparison`, `SpecVersionChange`, `SpecVersionChangeKind`, `SpecVersionValueKind`, `SpecCompareView`): content values, form fields, headlines, `codeSpec`, `units`, list items matched by section id, embedded values by entry (`spec_diff_embedded_values`, `SpecEmbeddedChange`, `spec_embedded_values_equal`); `spec_compare_view_text`, `spec_round_original_text`, `spec_list_item_section_id`, `spec_list_of_item`. (`spec_compare_versions` of `spec_model_links.h` is the version-string compare.) |
| `spec_diff.c` | The semantic diff of two document sets (`spec_diff`, `SpecDiff`, `SpecDiffDocument`, `SpecDiffChange`, `SpecDiffChangeKind`, `SpecDiffMarks`, `SpecDiffRefusal`): added, removed, moved, changed by document path, the word diff of a changed text, embedded values by key, the heading change ids beside each change, fragments assembled first; `spec_diff_counts`, `spec_diff_markdown` writes the report. |
| `spec_round_end.c` | The end of a review round of a release (§RCY-MRK-RND, the change report format): `spec_round_end` — the round's changes with their change items and attribution (`SpecRoundChange`, `spec_round_end_unattributed`), the changed sections as they stood and stand (`SpecRoundSection`), the `change-report/1.0` DocSpecs Markdown with its embedded YAML section (`change-report/1.2` with the dependency update's planning writes, `SpecPlanningWrite`, taken with `spec_planning_writes` of `spec_dep_update.c`), and the documents with every release change mark accepted while reviewers' proposals stay (`SpecRoundEndCleaned`, `SpecRemovedMarks`); `spec_base_to_release_report` (a release against its base, attributed by heading change ids); `spec_section_chain`; refusals `SpecRoundEndRefusal` (`prmInvalid`, `notInWork`, `fromDocuments`, `toDocuments`). |
| `spec_section_history.c` | One section's history through a release: `spec_change_report_read` (a round report's embedded section checked against `change-report/1.1`, its changed sections, `SpecChangeReport`), `spec_section_history` — the section followed by path and section-id chain through the round reports, the history document with every change of the release marked and the rounds one by one (`SpecSectionHistory`, `SpecSectionRound`); `SpecSectionHistoryRefusal` (`reportInvalid`, `notRound`, `mixedReleases`). |
| `spec_release_report.c` | A release's change report (BP-9, §RCY-MRK-REP): `spec_release_report` — the round reports in order (`SpecNamedReport`), the base-to-release report, the semantic diff's counts, the completeness check (`spec_escaped_change_to_json`; not in an initial development), part two's coverage (`SpecReleaseArtefactPart`) and the index (`change-report/1.1`, `Kind: release`; `SpecReleaseReport`, `SpecReleaseReportRefusal`). |
| `spec_three_way_merge.c` | The three-way merge of two versions of a document against their common base (`tom_specs_release_cycles.md` §RCY-PAR-TAK): `spec_merge_three_way` (`SpecThreeWayOptions`, `SpecThreeWayResult`, `SpecThreeWayReport`: items added, removed and moved by section id, values per paragraph, form field, typed value and headline, embedded YAML by key, heading change ids as sets, conflicts as `X-<n>` blocks) and `spec_split_into_fragments`. It shares the review merge's engine (`src/spec_review_merge_internal.h`, not installed). |
| `spec_take_in.c` | A take-in (§RCY-PAR-TAK): `spec_take_in` merges another line's released release into a release in work as release change marks naming qualified items (`1.0.2:CHI-ITEM-1`), records it in the `PRM`'s `takenIn`, runs the set checks and the overlap with the impact set (`SpecTakeInSide`, `SpecTakeInOptions`, `SpecTakeInResult`); `spec_take_in_flows_forward`, `SpecTakeInRefusalCode`. |
| `spec_replay.c` | A replay (§RCY-PAR-REP): `spec_replay` sets up a patch release replaying a released release's change items (`SpecReplayRequest`, `SpecReplayResult`); `spec_owe_replay` records the debt in a release in work, `spec_owed_replay_states` says which are settled; `SpecReplayRefusalCode`. |
| `spec_release_folder.c` | A new release folder (`spec_create_release_folder`, `SpecReleaseFolderRequest`, `SpecReleaseFolder`, `SpecReleaseFolderRefusal`, `SpecReleaseFolderRefusalCode`): the base's documents with their heading change ids stripped and a new `PRM` carrying the base's open state; `spec_compare_release_versions`, `spec_release_version_bump`. |
| `spec_change_set.c` | A release's change set written all or nothing (`spec_apply_change_set_ops`: `add`, `take`, `remove`, `drop`, `move`; `SpecChangeSetOp`, `SpecChangeSetResult`, `SpecChangeSetRefusalCode`, the error `prmInvalid`). |
| `spec_consolidate.c` | The consolidation of a major (`spec_consolidate`, `SpecConsolidation`, `SpecConsolidationFindingCode`, `spec_release_minor_line`; the registries read with `spec_release_registry_ids` of `spec_release.h`). |
| `spec_impact_set.c` | The impact set of a release's change set (RC-T4): `spec_impact_verdicts_read` (`impact/verdicts.yaml`, per subtree), `spec_read_impact_tests_map`, `spec_impact_set` — the sections written and relied on, the CodeSpecs areas and IR documents (`spec_codespecs_ir_document`), the tests and the code per change item and in total, the size measure (`measure`: subtrees, sections, documents, new documents); the findings `missingVerdict`, `unknownPath`, `invalidVerdict`, `unknownChangeItem`, `duplicateVerdict`, `noChangeItems` (`SpecImpactFinding`) and the refusals `verdictsInvalid`, `testsMapInvalid` (`SpecImpactSetRefusal`); `spec_impact_evaluation_markdown` writes `impact/evaluation.md`. Pure (no IO). |
| `spec_major_baseline.c` | The history reset at a major (§RCY-MAJ): `spec_major_baseline` writes the baseline entry `RVENT-REVS-BASELINE-<major>` (`spec_baseline_entry_id`) into each document's revision list (`spec_revision_list_path`) and drops the previous major's entries once the `SpecRevisionReachable` callback confirms each revision at the tag (`SpecMajorBaseline`, `SpecBaselineDocument`, `SpecBaselineStatus`, `SpecDroppedRevision`; refusals `SpecMajorBaselineRefusalCode`); `spec_release_major_of`, `spec_item_id_of`. The clarification merge (§RCY-DEF-MRG): `spec_clarification_worklist`, `spec_test_mappings_of_backlinks`, `spec_check_clarifications` (`SpecClarificationOutcome`, `SpecClarificationFindingCode`). |
| `spec_defect_tools.c` | The document side of the defect tools: `spec_criteria` lists every criterion and example of a document set (`SPEC_CRITERION_LISTS`: `FACRIT`, `FAEXM`, `ACE`, `RQTSC`, `RULEXM`, `INTESC`) with its kind, the item it belongs to and its origin (`SpecCriterion`, `spec_criterion_is_clarification`). |
| `spec_sync_check.c` | The cross-product check over shared sections (`tom_specs_model_rules.md` §9.7.1, `tom_specs_release_cycles.md` §RCY-SYN-CHK): `spec_shared_sections_of` (the `SHSEC` register, `SpecSharedSection`), `spec_sync_check` (each of our entries paired with the partner's, the two copies compared value by value, list items by stored section id, derived places left out, texts as the release has them, with the agreed version: `SpecSyncVerdict` `equal`, `changedHere`, `changedThere`, `conflict`, `oneSided`, `notComparable`, `partnerUnavailable`; `SpecSyncSide`, `SpecSyncAgreed`, `SpecSyncResult`), `spec_resolve_shared_section`, `spec_shared_section_values`, `spec_section_extract` and `spec_section_extract_in_set` (`SpecSectionExtract`, its `SpecExtractFragment`s), `spec_extract_body_documents` and `spec_align_extract`. |
| `spec_dep_check.c` | The dependency double check (`tom_specs_release_cycles.md`, the dependency changes; `tomspecs :spec-dep-check`): `spec_check_dependencies` (Dart's `checkDependencies`) compares the `PRM`'s dependency changes and change set with a todo snapshot (`SpecDepTodo`, `SpecDepTodoProcess`, `spec_dep_todo_from_json`) under `SpecDepCheckOptions` (`other_releases`, `excused_entries`, `gate`, `prm_file`, `integration_at`) into `SpecDepCheckResult` (`SpecDepCheckFinding`, `SpecDepCheckCode`: `depNotFiled`, `depOrphanTodo`, `depStateMismatch`, `depBodyDrift`, `depAddedTodo`, `depNotAvailable`, `depUnneeded`, `depMissing`, `depRefDeleted`, `ciNoTodo`, `ciTodoNotInSet`, `ciStateMismatch`, `ciTwoTodos`, `todoFileUnreadable`); `spec_phase_after_gate` (Dart's `phaseAfterGate`). Reads no file. |
| `spec_dep_update.c` | The dependency update (`tom_specs_release_cycles.md` §RCY-DEP-BAC, §RCY-DEP-UPD; `tomspecs :spec-dep-update`): `spec_plan_dependency_update` and `spec_apply_dependency_update` (Dart's `planDependencyUpdate` and `applyDependencyUpdate`) over a release and a todo snapshot (`SpecDepTodo`, with its `due`) under `SpecDepUpdateOptions` (`owner_quest`, `prm_source`, `interface_bodies`, `provider_releases`, `phase_dates`, and the check's options) answer `SpecDepUpdateResult` — the plan `SpecDepUpdatePlan` (format `dependency-update-plan/1.0`: create, update, place, proposals, messages, derived, prmWrites, check; `spec_dep_update_plan_to_json`) and the entries `spec_dep_update_result_write_to` writes with `spec_set_embedded` (no change marks) — or a `SpecDepUpdateRefusal` (`embeddedParse`, `embeddedSchema`, `appliedInvalid`); `SpecDepProposalKind` (`interfaceChanged`, `negotiationOutcome`, `bodyRefresh`, `memberAdded`, `todoDeleted`), `spec_dep_update_id_stem` (Dart's `depUpdateIdStem`), the constants (plan format, version and schema id, the applied format, the tracking flow, `SPEC_DEP_UPDATE_ON_EVENT`, `SPEC_DEP_ENTRY_STATES`), `spec_dep_tracking_status_of_state`, `spec_dep_group_tracking_status`, and `spec_planning_writes` with `SPEC_DEP_CHANGES_MEDIA_TYPE` and `SPEC_DEP_PLANNING_PLACES` (Dart's `specPlanningWrites`, which the round end uses). Reads no file. |
| `spec_candidates_sync.c` | The candidates sync (`tom_specs_release_cycles.md` §RCY-CAN-PRO; `tomspecs :spec-candidates-sync`): `spec_plan_candidates_sync` (Dart's `planCandidatesSync`) over the Solution Blueprint (with its model), the product's releases (`SpecRelease`; those `released` for what they delivered, those `inWork` for their scope) and a todo snapshot (`SpecDepTodo`, with its `title`, `description`, `group_kind`, `product`, `blocked_by`) under `SpecCandidatesSyncOptions` (`quest`, `product`, `blueprint_source`) answers the plan `SpecCandidatesSyncPlan` (format `candidates-sync-plan/1.0`: `ensureGroups`, `create`, `update`, `move`, `cancel`, `findings`, `releases`, `candidatesGroup`, `idStem`; `spec_candidates_sync_plan_to_json`, `spec_candidates_sync_plan_is_empty`); `spec_candidates_sync_id_stem` (`tom_uam` → `uamcand`), `spec_candidates_file_of`, the constants (plan format, version and schema id, `SPEC_CANDIDATE_FLOW` with `SPEC_CANDIDATE_FLOW_ACCEPTED`, `SPEC_CANDIDATE_CATEGORY_FEATURE`, `SPEC_CANDIDATE_CLOSED_STATUSES`). Reads no file. |
| `spec_release_views.c` | Release views and traces: `spec_release_view_features` (the features a release delivers), `spec_release_view_build` (the documents filtered by feature membership — `SpecReleaseViewState` `release` / `later` / `deferred`, later items marked in their headline or omitted, `SpecReleaseViewLater` — optionally restricted to a path; `spec_release_view` of `spec_change_marks.h` is the release's view of a document), `spec_release_notes` (the change set, what the delivery record says was delivered, the base-to-release `SpecDiff` summarised per document) and `spec_trace` (from a change item, own or qualified, or a section to its sections, the routed areas and IR documents, the extract entries, the back-link declarations and the mapped tests, with the trace strip `specified` / `codeSpecs` / `test` / `implemented` / `verified`, `SpecTraceState`; inputs in `SpecTraceInput`). |

## Quick start

```c
#include "tom_som_c_runtime.h"

SpecDocument doc;
spec_document_init(&doc);
spec_document_set_content(&doc, "SBP/content", "A unifying order platform.");
printf("%s\n", spec_document_content(&doc, "SBP/content"));
// A unifying order platform.
spec_document_free(&doc);
```

## Usage

### The generic path

Load the exported class graph, then resolve paths against it — no generated
structs involved:

```c
char *err = NULL;
SpecModel *model = spec_model_from_json_str(meta_json, &err);
SpecReflection reflection = spec_reflection_make(model);

SpecResolution res;
printf("%d\n", spec_reflection_resolve(&reflection, "SBP/content", &res));
// 1
spec_resolution_free(&res);

SpecValidationErrors errs;
validate_document(model, &doc, &errs);
printf("%zu\n", errs.len);
// 0
spec_validation_errors_free(&errs);
```

### Zero external dependencies

The library depends only on the C standard library. JSON parsing uses the
hand-rolled `som_json` module; YAML uses the hand-rolled `yaml` module (the
constrained docspecs subset), and embedded YAML values the hand-rolled reader
of `spec_embedded_yaml` (YAML 1.2 as values use it). The JSON Schemas of
embedded sections are checked by the hand-written `spec_json_schema`. Byte-stable `*.tomspecs.yaml` output requires a
`js_json_string` that matches JavaScript's `JSON.stringify` exactly — it
delegates to `som_json_encode_str`, which emits the short escapes for
`" \ \b \f \n \r \t`, control characters below `0x20` as lowercase `\u00xx`, and
every other char (including `< > & /` and all non-ASCII) verbatim. The
regex-driven Markdown anchors of the reference are replaced by hand-rolled
scanners (`heading_path`, `field_anchor`, `fence_open`, `item_seg`).

### C-specific surface

C has no objects, generics, `Result`, or exceptions, so the runtime is an
accessor-function API over the generic structs. The notable deviations the
emitter mirrors:

- **Manual ownership / lifetime.** There is no `Rc<RefCell<…>>`: the one
  document is shared by **borrowed `SpecDocument *`**. Every facade node holds a
  borrowed document pointer plus the globally-unique section path it lives at
  (owned). The document must outlive every facade and resolution bound to it.
- **`SpecResolution` holds borrowed pointers** into the model (`root` / `field`
  / `target_class`); only `path` is owned. Free it with `spec_resolution_free`.
- **`SomList` is path-based, not generic.** It yields stable item paths; the
  generated typed accessors construct their element facades from those paths.
- **Sorted maps are byte-sorted dynamic arrays** (`SomMap`) with binary search,
  matching the Rust `BTreeMap` byte-order iteration the byte-stable codecs rely
  on. `list_seq` is stored as a `SomMap` with decimal-string values.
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
make unit            # builds + runs the standalone unit tests
make memcheck        # both again under the leak checker (leaks on macOS, else valgrind)
testkit :test        # conformance + the per-module suites + memcheck
```

`make` produces `build/libtom_som_c_runtime.a` (static),
`build/libtom_som_c_runtime.so` (shared), and `build/tom_som_c_runtime.pc`
(pkg-config metadata whose `Version` tracks the TomSpecs model version).

The conformance harness (`tests/conformance.c`) reproduces the same checks as
every other port — model meta, `state.json` round-trip, YAML encode/decode,
Markdown export/parse/landing, reflection, validation, the imperative operations
script, the generic editing script (`SpecEditor`), and the Phase-4 CodeSpecs
extract generator and reading its extracts and gate record back. Exit 0 == all green.

The section-automation tables of this port so far run in
`tests/conformance_links.h` (included by the harness): the link readers and the
place / filter grammar (`link_reader_cases.json`), `spec_validate_links`
(`link_validation_cases.json`) and the typed inline marks (the `typedCases` of
`inline_mark_cases.json` / `change_mark_cases.json`); and in
`tests/conformance_document_set.h`: the document set, its report and the global
rename (`document_set_cases.json`), `spec_derive_fields` (`derive_cases.json`),
`spec_prefill` and `spec_backfill` (`prefill_cases.json`,
`backfill_cases.json`); and in `tests/conformance_rendition.h`: the
rendition's navigation and generated parts (`link_rendition_cases.json`, and
the schema tier over the real model's renditions with and without them,
`uam_requirements_cut.json`) — over the fixture model
`corpus/links.meta.json` and, for the cases naming it, the real model of
`tom_som_dart_v0/meta/`. `tests/spec_document_markdown_linked_test.c` and
`tests/spec_document_markdown_generated_test.c` hold the C surface around the
rendition.

The harness also replays every case of `embedded_cases.json`
(`tests/conformance_embedded.h`), of `release_check_cases.json`
(`tests/conformance_release.h`) and of `release_mark_cases.json` and
`change_write_cases.json` (`tests/conformance_change_marks.h`), each writing
its outcome log and checking it byte for byte against
`tom_som_conformance/golden/<area>/c.log` (`embedded`, `release`,
`release_marks`, `change_write`; `UPDATE_EMBEDDED=1`, `UPDATE_RELEASE=1`,
`UPDATE_CHANGE_MARKS=1` rewrite them) and against `dart.log`.

The release tools replay their tables the same way, each against
`golden/<area>/c.log` and `dart.log`: `diff_cases.json`
(`tests/conformance_diff.h`), `three_way_merge_cases.json`, `take_in_cases.json`,
`replay_cases.json`, `round_end_cases.json`, `section_history_cases.json`,
`release_report_cases.json`, `release_folder_cases.json`, `change_set_cases.json`,
`consolidate_cases.json`, `impact_set_cases.json`, `major_baseline_cases.json`,
`clarification_cases.json`, `defect_criteria_cases.json`, `sync_check_cases.json`,
`dep_check_cases.json`, `dep_update_cases.json`, `candidates_sync_cases.json` and `release_views_cases.json` (`tests/conformance_<area>.h`; `UPDATE_<AREA>=1`
rewrites a log, e.g. `UPDATE_THREE_WAY_MERGE=1`, and `UPDATE_CORPUS=1` all of
them). The round-end and release-report tiers also check every report they
write against the change-report DocSpecs schemas (1.0, 1.1, 1.2) of
`tom_specs_clitool/schemas` when that folder is there.

### Writing in a release

Once a release is in work, every change a writer makes to its documents is a
release change mark naming the change items it serves (SOM §11.9.3, *Release
change marks*), and the section the changed value belongs to — not its
parents — collects the items in its heading change ids (SOM §11.2
`changes`). `SpecChangeWriter` is the one write path:

```c
SpecRelease *release = spec_release_of_prm(model, prm);
SomStrList items;
som_strlist_init(&items);
som_strlist_push_copy(&items, "CHI-ITEM-3");
SpecChangeContext context = {&items, "agent_spec_author", NULL};
SpecChangeWriter *writer = NULL;
SpecChangeRefusal refusal;
spec_change_refusal_init(&refusal);
if (spec_change_writer_for_release(doc, release, &context, 0, model, NULL,
                                   &writer, &refusal) &&
    writer != NULL) { /* NULL: the release writes plain */
  SpecChangeMarkedText t;
  spec_change_writer_set_value(writer, "SBP/SCOPE/content", NULL,
                               "Sessions expire after 15 minutes.", &t,
                               &refusal);
  /* Sessions expire after {~~ 30 ~> 15 ~~}{@agent_spec_author …}{#CHI-ITEM-3} minutes. */
  spec_change_marked_text_free(&t);
}
```

- **When it marks** (`spec_change_mode`): a release `inWork`, its kind not
  `initial`, with a change set. The initial development, a planned release
  and one without a change set write plain (no writer); a `released` or
  `withdrawn` one refuses every write (`releasedFolder`) unless
  `allow_released`. A context without items is refused
  (`noActiveChangeItems`), an item of neither form too (`changeItemInvalid`).
- **A value** (`spec_change_writer_set_value`, `_mark_against`) is marked
  against its round original with `spec_change_mark_text`: a second edit of a
  passage updates its mark, never nests one; a mark overlapping an earlier
  item's names both; an unchanged mark keeps its tokens. A reviewer's
  proposal (a mark without a token) stays a mark of its own; a write that
  would change the passage it holds is refused (`reviewMarkInTheWay`).
- **Structure**: a new list item gets the items in its own heading's change
  ids and its values are written plain; a removed one puts them on its
  list's heading; a moved or renamed item keeps its ids and gets the items;
  `spec_change_writer_clear_section` marks every value deleted (all or
  nothing).
- **Embedded values** (`spec_change_writer_set_embedded`): the prose fields
  of an entry — a string whose schema declares `contentMediaType:
  text/markdown` — are marked inside the string; every other changed key is
  recorded only through the heading change ids of the embedded section; a
  new entry is plain.
- **Whole operations** run plain on the release's view of a document
  (`spec_release_view`: its release change marks accepted) and hand the
  result to `spec_change_writer_adopt`, which writes it as release change
  marks (all or nothing). `spec_derive_fields`, `spec_backfill`,
  `spec_prefill`, `spec_strip_merge` (their options' `changes`) and
  `spec_rename_id_in_release` (a `SpecChangeContext`) do this; `SpecEditor`
  (`changes`) and the review annotations (`change_writer`) take the writer
  itself.

A release change mark is never decided in a review (accept all and reject all
report it as skipped, `changeMark`; an explicit decision is refused). With a
change writer, deciding marks, accepting all marks and removing all
annotations write an accepted proposal as a release change mark; removing all
annotations keeps the release change marks and refuses a conflict block.

### The release tools

The release tools of the Dart reference (`tom_specs_release_cycles.md`) are
ported as pure functions: they take documents and releases as data and answer
what to write; reading and writing files is the `tomspecs` commands'.

- **Comparing versions**: `spec_compare_spec_versions` compares two versions
  of one document value by value, `spec_diff` two document sets (the report by
  `spec_diff_markdown`).
- **Review rounds**: `spec_round_end` writes a round's change report and
  clears the release change marks, `spec_base_to_release_report` compares a
  release with its base, `spec_section_history` follows one section through
  the round reports (`spec_change_report_read`), `spec_release_report` puts
  the release's change report together.
- **Lines**: `spec_merge_three_way` merges two versions against their base,
  `spec_take_in` takes another line's released release into a release in
  work, `spec_replay` / `spec_owe_replay` replay one as a new patch release.
- **The release's documents**: `spec_create_release_folder`,
  `spec_apply_change_set_ops`, `spec_consolidate` (a major), `spec_impact_set`,
  `spec_major_baseline` and the clarification merge, `spec_criteria`.
- **Across products and for readers**: `spec_sync_check` over shared
  sections, `spec_check_dependencies` (the dependency double check), `spec_plan_dependency_update` / `spec_apply_dependency_update` (the dependency update), `spec_plan_candidates_sync` (the candidates sync), `spec_release_view_build`, `spec_release_notes`, `spec_trace`.

Every answer has an owned C form with its `_free` and a canonical JSON form
(`_to_json`) that keeps the Dart reference's key order; a refusal comes back in
a `Spec…Refusal` out-parameter with its code and `_to_json`.
[`doc/review_annotations.md`](doc/review_annotations.md) (*Comparing versions
and the semantic diff*, *Three-way merges, take-ins and replays*, *Ending a
review round*) and [`doc/generic_access.md`](doc/generic_access.md) (*Release
folders, change sets, consolidation*, *Impact set, major baseline and defect
criteria*, *Shared sections and release views*) list the calls.

The corpus directory can be overridden:

```sh
make test CORPUS=/path/to/corpus
```

## Architecture

```text
        typed path                          generic path
     tom_som_c_v0         ─────▶   SomNode / SomScalar / SomList
            │                                   │
            └───────────────┬───────────────────┘
                            ▼
                      SpecDocument         sparse, path-keyed value stores
                            │
        ┌───────────────────┼────────────────────┐
        ▼                   ▼                    ▼
  SpecReflection       SpecEditor          spec_document_yaml.c
  SpecQueryEngine      validate_document   spec_document_markdown.c
        │
        ▼
     SpecModel  ◀── meta/spec_model.meta.json
```

| Type | Responsibility |
| --- | --- |
| `SpecDocument` | The sparse, path-keyed store of a document's content, form and list values. |
| `spec_document_assemble` | One document from ordered name/document fragments; `SpecDocumentAssembly` carries the document or every overlap. |
| `spec_document_move_list_item` | Moves a list item within its list or to another list of its element class, renumbering the affected lists and carrying every value under each item; `SpecListItemMove` names the renames and pinned ids, and `spec_yaml_rekey_review` re-keys a `review:` pass by them. |
| `SpecModel` | The exported class graph — roots, classes, fields, annotations. |
| `SpecReflection` | Resolves and enumerates paths against the model without reading values. |
| `SpecEditor` | Typed edits over any path, driven by the meta-model rather than by generated structs. |
| `SpecNodeCreator` | The creation gate — a document may only grow in ways the model permits. |
| `validate_document` | The instance tier: a filled document's values checked against the model. |
| `spec_validate_links` | The link checks of one document (`tom_specs_model_rules.md` §9.7), with the fixes `deriveFields` writes collected by `SpecLinkValidator`. |
| `SpecPlace` / `SpecPlaceFilter` | The place and filter grammar of the link annotations, resolved under an anchor without reading a value. |
| `SpecDocumentSet` / `spec_sync_report` | The documents of a project read side by side and their agreement checked, pair by pair and across two documents; `spec_rename_id` renames an id everywhere at once. |
| `spec_derive_fields` | Writes a document's derived places (link ends and rows, derived values, `@SameAs` copies, counts, products, ranks), plain or as marks. |
| `spec_prefill` / `spec_backfill` | A Phase 3 document started from the Blueprint; the accepted Phase 3 end state carried back into it. |
| `spec_document_yaml` | Byte-stable `*.tomspecs.yaml` encode/decode. |
| `spec_document_markdown` | DocSpecs-conform Markdown export, parse and round-trip; the rendition's navigation (`linked` marker, qualified anchors) and generated parts (SOM §11.11, §11.12). |
| `SpecQueryEngine` | Lexical/structural search over a document, matching with `SomTextPattern`. |
| `CodeSpecsExtractor` | The Phase-4 extract generator — one verbatim, cited extract per CodeSpecs area. |
| `SpecGenerationUnit` | One generation unit of a document's register, with its mapping per area and the standard emitters it ships (`spec_generation_units`). |
| `SpecImpactWalk` / `SpecImpactLevel` | The impact walk of a specification (one `SpecImpactRootWalk` of `SpecImpactRow`s per document root) and the project's level beside it (`spec_impact_walk`). |
| `CodeSpecsGateRecord` / `CodeSpecsExtractSet` | The Stage-B gate record, and the extract files of one run read back and scoped by it. |
| `CodeSpecsGate` | The Stage-A gate — A1–A5 over model, document, catalogue and schema, one report. |
| `SomNode` / `SomScalar` / `SomList` | The editing-facade base types the generated `tom_som_c_v0` accessors build on. |

## Ecosystem

```text
  tom_specs_model ──▶ tom_specs_clitool ──tomspecs :som-generate──▶ tom_som_c_v0
   (the model)          (the generator)                     (typed facade)
                                                                  │ links
                                                                  ▼
                                                        tom_som_c_runtime  ← this library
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
| [tom_som_c_v0](../tom_som_c_v0) | The generated typed facade over this runtime — the normal path. |
| [tom_som_cpp_runtime](../tom_som_cpp_runtime) | The idiomatic-C++ port transcribed from this one. |
| [tom_som_dart_runtime](../tom_som_dart_runtime) | The Dart reference this port transcribes. |
| [tom_som_conformance](../tom_som_conformance) | The shared corpus and the cross-language drivers that run every port against it. |

## Status

Version **1.32.0**, tracking the TomSpecs model version.
`testkit :test` runs its suites and the conformance runner against the shared
corpus; the counts are in its output, not here.
