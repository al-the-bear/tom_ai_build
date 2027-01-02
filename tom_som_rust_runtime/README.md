# tom_som_rust_runtime — generic Rust SOM runtime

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

Generic TomSpecs object-model runtime (Rust port). Paths, model, reflection,
document, validator, YAML/Markdown codecs; zero external dependencies (standard
library only).

## Where this fits

TomSpecs specifications are documents with a *typed shape*: a spec model
describes which sections exist, what each may contain and how it serializes. The
SOM makes that model usable from nine languages, and each language is a **pair**
— a hand-written runtime (this crate) holding everything that is the same
everywhere, and a generated `tom_som_rust_v0` facade holding the typed structs
for one model version. Without the split, every regeneration would rewrite the
document store, the codecs and the validator; with it, the generator emits only
what actually changes when the model changes.

This crate is a faithful transcription of the Dart reference,
[`tom_som_dart_runtime`](../tom_som_dart_runtime), and of the Python, Java,
JavaScript, TypeScript and Go ports — it invents nothing, and "faithful" is a
measured claim rather than an intention: every port is validated against the same
goldens, byte for byte (`SOM §19`). Reach for it directly when you drive the
generic API by section path; otherwise depend on the typed facade, which pulls
this in.

## Overview

A SOM document is **sparse and path-keyed**: values live in three stores
(content, form fields, list sequences) under the globally-unique section-ID path
they belong to, and an absent key means "no value" rather than an empty one.
`SpecDocument` is that store. Everything else in the crate is a layer over it —
the meta-model (`SpecModel`, `SpecReflection`) that makes generic navigation
possible without generated structs, the byte-stable YAML and Markdown codecs, the
editing and validation tiers, and the Phase-4 CodeSpecs extractor.

It holds **no document values of its own** and contains **no generated typed
structs** — those belong to the per-language `tom_som_<lang>_v0` crates.

## Installation

```toml
[dependencies]
tom_som_rust_runtime = { path = "../tom_som_rust_runtime", version = "1.1.0" }
```

The crate is `publish = false` (proprietary). The version tracks the TomSpecs
**model version**, and `tom_som_rust_v0` pins the same one — upgrade both
together (`SOM §4.2`). See
[readme_howtointegrate.md](readme_howtointegrate.md) for the crates.io / git /
path routes, version pinning, and `cargo package` from source.

## Features

### Modules

| File | Responsibility |
| --- | --- |
| `spec_paths.rs` | The section-path grammar (root / child / list-item segments). |
| `spec_model.rs` | The meta-data loader — the exported class graph (`SpecModel`, `SpecRoot`, `SpecClass`, `SpecField`, …). |
| `spec_model_links.rs` | The typed link readers (`tom_specs_model_rules.md` §9.7): `SpecSync` (`SpecListRelation`), `SpecSummaryOf`, `SpecDerivation`, `SpecInverseOf`, `SpecExtractsLinks`, `SpecSameAs`, read through `synced_with`, `summary_of`, `derived_from`, `extracts_links`, `same_as` on classes and fields and the form-field qualifiers `derived_from` / `inverse_of` / `summary_of`; a string → string argument keeps the meta's order. |
| `spec_place.rs` | The place and filter grammar of the link vocabulary: `SpecPlace` and `SpecPlaceFilter` (`\|` alternatives) resolved under an anchor without reading a value (`SpecPlaceResolution`, `SpecPlaceError` with its `SPEC_PLACE_PROBLEM_*`), `spec_same_as_bindings`, `spec_section_positions`. |
| `spec_links_validator.rs` | `validate_links` — the link checks of one document: derived values against their sources, summaries against their detail lists, each end of a link against the other, ids named in a text against the link rows, `@SameAs` copies against their holders, pending changes read with every mark rejected; `SpecLinkValidator` collects beside each finding the fix `deriveFields` writes (`SpecLinkFix`). A lookup with `newest` reads the matching row whose `newest` value is the highest version (`spec_compare_versions`, a tie to the later row), several matching rows then being no `derivedLookupMiss`, and its places are listed in `history_places`. |
| `spec_document_set.rs` | A project's specification documents read side by side, one per root (`SpecDocumentSet`, built from documents, fragments or files), and their validation: `sync_report` compares the places each Phase 3 document shares with the Solution Blueprint, pair by pair, and checks the links across two documents (`SpecSyncReport`, `SpecSyncFinding`); `rename_id` renames a section id in every document at once. |
| `spec_derive_fields.rs` | `derive_fields` — the derived places of one document written, plain or as inline marks: link ends and generated rows, derived values and lists, summary repeats, `@SameAs` copies, counts, products and ranks (`SpecDeriveResult`, `SpecDeriveChange`); it ends with each `@SameAs` copy's lists in its holder's order and every list numbered positionally (`renamed` maps the old item paths). |
| `spec_backfill.rs` | `backfill` — the accepted end state of the Phase 3 documents carried into the Blueprint as plain values, with a revision entry (`SpecBackfillResult`, `SpecBackfillLeft`); refused while a document holds review marks. Its result has every list numbered positionally, so it is the document its YAML reads back as. |
| `spec_list_order.rs` | Crate-private: numbers a document's lists positionally (`<list>-1 … <list>-n`, `seq` = n), every value and stored id travelling along — how `derive_fields` and `backfill` end. |
| `spec_prefill.rs` | `prefill` — a Phase 3 document started from the Blueprint: the pairs holding nothing yet filled once, the derived places derived (`SpecPrefillResult`). |
| `spec_reflection.rs` | Value-free enumeration + path resolution (`SpecReflection`, `SpecResolution`, node-kind constants). |
| `spec_document.rs` | A sparse in-memory document — values keyed by section path; the heading change ids of a release (`changes` / `set_changes` / `changes_paths`, SOM §11.2) and the embedded members (`embedded` / `set_embedded` / `embedded_entry`, `embedded_binding`; SOM §11.3 rule 7) among its stores. `try_set_content` answers the refusal of a bound embedded member (`SpecEmbeddedException`); `set_content` leaves a refused value unwritten. `SpecDocument::move_list_item` moves a list item to another position of its list, or into another list of the same element class: the affected lists are renumbered, every value under each item travels with it, and an anonymous item whose position changed keeps its old id (`SpecListItemMove`; refusals are `SpecListMoveError`). `rekey_review` (`spec_document_yaml.rs`) re-keys a `review:` pass with the move's `renamed` pairs. |
| `spec_document_assembly.rs` | Assembling one document from fragments written in parallel (`SpecDocument::assemble`, `assemble_spec_documents`): a refusing merge of the plain-data stores — a content path, form field, list, headline or code-spec location two fragments both write is a `SpecAssemblyOverlap`, and an assembly with any overlap has no document. |
| `spec_typed_values.rs` | Parse/format at the store boundary — the one place the text form of an `int` / `double` / `num` / `bool` / enum-name is decided. |
| `spec_editor.rs` | The generic meta-model-driven modification API (`SpecEditor`) — typed edits over any path, without a generated facade; an embedded member is written through `set_embedded_value` (checked against its schema, `schemas`), and with a `SpecChangeWriter` (`changes`) every value, list item, move (`move_list_item`) and cleared section is written through the release write path. |
| `spec_validator.rs` | Validates a document's values against the model; a typed value or reference holding inline marks is read as its old value (SOM §11.9.3), a `countOf` target as a `SpecPlaceFilter`. `spec_derived_numbers` gives the value every `countOf`, `productOf` and `rankOf` field calls for. `validate_document` / `validate_document_with_schemas(model, doc, schemas)` run the ten phases of SOM §9, the link checks of `validate_links` as phases 9 and 10, the embedded members as phase 11 (against the bundled schema copies, or the resolver given; `SpecValidationError::line`, the warning `embeddedComments`, `is_warning`), the review annotations with the change-item tokens (`changeTokenWithoutMark`, `changeTokenMalformed`, `changeItemInvalid`), then the heading change ids (`changesMalformed`); a document holding release change marks is checked as the release has it so far. |
| `spec_text_pattern.rs` | The portable pattern subset (`SomTextPattern`) — a hand-written leftmost-first backtracker over UTF-16 code units, so match spans agree with every other runtime (std ships no regex, and the `regex` crate would be both a dependency this crate does not take and a different grammar). |
| `spec_query.rs` | The lexical/structural query surface (`SpecQueryEngine`, `SpecQuery`, `SpecQueryCursor`) plus the flat tier-1 node projection (`SpecNodeProjection`). |
| `spec_node_creation.rs` | The constrained node-creation gate (`check_add_node`, `SpecNodeCreator`) — a document may only grow in ways the model permits. |
| `spec_codespecs_extract.rs` | The Phase-4 CodeSpecs specification extract generator (`CodeSpecsExtractor`, `CodeSpecsAreaCatalog`) — one verbatim, provenance-carrying extract per CodeSpecs area. Walks one `@Document` root, resolved at construction from an optional root-type argument (`codespecs_prompt.md` §5). |
| `spec_generation_units.rs` | The generation-unit register of a document (SOM §11.2): `spec_generation_units` reads each unit (`SpecGenerationUnit`: id, kind, mappings per area, the standard emitters it ships), recognised by `@NoArtifact(generation)` as validation phase 8 recognises it; `spec_default_units` is the default destination of an area — the extract fills an entry's `units` from it when no section stores units. `SPEC_STANDARD_EMITTERS` lists the standard emitters (`openapi`, `jsonschema`, `icu`, `asyncapi`, `markdown`); phase 8 reports any other as `unitEmitterUnknown`. |
| `spec_impact_walk.rs` | The impact walk of the `tom_specs` change mode: `spec_impact_walk` lists every section of every document root of the model for a specification (a root without a document over an empty one) — section-id chain, class, fill state, value count, CodeSpecs routing — and an empty list of sections as a template `<list>/*`; `spec_impact_level` records how far the project has come from a listing of its spec root; `spec_impact_document_files` finds the current documents in that listing; `spec_impact_walk_markdown` writes the table. Pure (no IO). |
| `spec_codespecs_gate.rs` | The Stage-A gate (`codespecs_prompt.md` §4, A1–A5): `CodeSpecsGate::new(model, document, catalog, schema, root_type).run()` returns a `CodeSpecsGateReport` — every check runs, a check that cannot run is reported not run, and the report carries the extracts when A3 passed. A4/A5 read the catalogue's optional `gate` tables (`CodeSpecsRequiredArgument`, `CodeSpecsCarrier`). |
| `spec_codespecs_records.rs` | Reading a Phase-4 run back: `CodeSpecsExtract::from_yaml` (the inverse of `to_yaml`, refusing an unknown `formatVersion`), the Stage-B gate record `gate.verdicts.yaml` (`CodeSpecsGateRecord`: read, checked, edited with `with_verdict`, written byte-stable) and `CodeSpecsExtractSet` (`from_files`, `from_directory`) — the extracts scoped by that record, with the excluded areas kept visible. Every reader returns `Result<_, CodeSpecsRecordError>`. |
| `spec_document_yaml.rs` | Byte-stable `*.tomspecs.yaml` codec (`SOM §12`): an embedded member written as the YAML list or mapping itself, canonically (SOM §12.3 rule 8; `encode_yaml_with_schemas` / `decode_yaml_with_schemas` take a `SpecSchemaResolver`), the heading change ids as the list `changes:` after `units`. |
| `spec_document_markdown.rs` | Meta-data-driven Markdown import/export codec (`SOM §11`): the emitter writes the reading view's form tables, record tables, reference lines and section tables with an anchor in every heading, a value no table cell holds as a `Field:` paragraph (SOM §11.2, §11.4, §11.5); its form and section tables are headed `TomSpecField`, and the parser reads `DocSpecsField` there too, any case, and with `SpecMarkdownExportOptions` styled-div headings below level six and a readable header (SOM §11.1, §11.2); the parser reads them, styled-div headings and the older `Field:` layout, skips a readable header and stops at the appendix marker; an import accepting rejections keeps each rejected block as a `rejected` div for review (SOM §11.7); the anchors below a list item and in a `@SameAs` copy are qualified, a `linked` marker follows each markable heading and the generated parts open their sections (SOM §11.2, §11.11, §11.12; fields `linked_markers`, `generated_parts`), all removed on parse; a link to another document names `<file_stem>.<root id>.tomspecs.md` or the file `document_files` gives. |
| `spec_document_markdown_linked.rs` | The rendition's navigation, a child module of the codec: qualified anchors, the `linked` marker's entries `Also in`, `Summary of`, `Summarised in`, `Derived from`, `Extracted from`, `Copy of`, `Copied to` (SOM §11.11), the summary rows' `Id` links. |
| `spec_document_markdown_generated.rs` | The rendition's generated parts, a child module of the codec: the requirement views' tables in `derived` blocks (SOM §11.12). |
| `som_facade.rs` | Editing-facade base types (`SomNode`, `SomScalar`, `SomList<T>`) for the generated `tom_som_rust_v0`. |
| `yaml.rs` | Hand-rolled, dependency-free reader for the constrained docspecs YAML subset. |
| `json.rs` | Hand-rolled, dependency-free JSON reader/encoder (Rust std ships no JSON). |
| `spec_review_annotations.rs` | Review annotations (SOM §11.9): comments, questions and their answers (team and individual), inline marks, conflict blocks, change times and attribution (`SpecReviewAnnotations`). Release change marks (a mark followed by its change-item token `{#CHI-ITEM-3}`, SOM §11.9.3) are read and listed (`release_change`, `change_items`), never decided in a review (reported as skipped, `SpecMarkSkip`); `accept_release_changes_text`, `reject_release_changes_text`, `release_clean_text`, `release_change_marks_of`, `remove_annotation_blocks_text`, `has_release_change_marks`. With a `change_writer`, `set_marked` / `mark_against` write release change marks and `decide_marks`, `accept_all_marks_checked` and `remove_all_annotations` write an accepted proposal as one. A value a bound document refuses is reported (`SpecMarkRefusal`). |
| `spec_review_merge.rs` | Team review (SOM §11.9.8): `merge_reviews` / `merge_reviews_markdown` merge the returned copies of a round into one document with votes, individual answers and conflict blocks. |
| `spec_answers.rs` | A review round's answers (SOM §11.9.7): `extract_answers` and `render_answers` (`answers.md`). |
| `spec_meta.rs` | The metadata tree types (`SomMetaTree`, `SomMetaNode`, …) the YAML codec and the facade navigate by. |
| `spec_meta_bridge.rs` | `build_som_meta_tree` — the metadata tree of a model, for one root or all. |
| `spec_meta_diff.rs` | `som_meta_node_diff` — the first difference between two metadata trees, or `None` (form fields compared with their `code` and `multi_paragraph` flags); `som_meta_node_diff_at` names the starting position. |
| `spec_document_strip.rs` | Stripped renditions (SOM §11.10). The strip of one value: `strip_notation_text(value, &options)` drops, unmarks or moves to the appendix the secondary prose of the named kinds (`provenance`, `trace`, `editorial`, `aside`, `linked`, `derived`, `comments`) and returns a `SpecStripTextResult` — the text, the counts per kind, `marks_dropped`, the appendix entries (`SpecAppendixEntry`) and the pieces it removed (`SpecStripPiece`, UTF-16 offsets); a value with a notation error is refused unchanged. `SpecStripOptions::from_names` reads the kind names a user gives (`all`, comma-joined lists) and refuses a misuse with `SpecStripUsageError`. The strip of a document: `SpecDocumentStrip::strip` strips every value into a copy with the emptying rule and writes its readable rendition, the readable header (`SpecReadableHeader`, `SpecReadableSource`) and the appendix *Notes* included (`SpecStripResult`); dropping or unmarking `linked` / `derived` leaves the markers / generated parts out. |
| `spec_document_merge.rs` | The merge back of an edited stripped rendition (SOM §11.10): `merge_stripped_value` puts one value's removed pieces back into its edited text (`SpecStripValueMerge`, `SpecStripMergePlaced`, `SpecStripMergeConflict`); `SpecStripMerge::merge` merges an edited readable rendition onto its document — the switches from the readable header, a stale original merged three ways from a base (`SpecStripMergeOptions`, `SpecStripMerge::git_show_file`), structural edits refused (`SpecStripMergeRefusal`), the result checked (`SpecStripMergeResult` with `merged`, `report()`, `exit_code()`; `SpecStripMergedValue`, `spec_strip_merge_label`). |
| `spec_notation.rs` | The reading notation's scanner (DocSpecs Reading Notation): `scan_notation` returns a value's divs, spans and citations (`NotationElement`, UTF-16 ranges) and the notation's findings (`NotationFinding`, `NotationFindingCode`, `notation_severity`), which the DocSpecs validator reports as rules. |
| `spec_section_id.rs` | List-item section ids: `generate_list_item_section_id`, `encode_two_letter_date`, `effective_list_item_section_id`, `K_SECTION_ID_SLOT`. |
| `spec_serialization_order.rs` | `SpecSerializationOrder` — the model's member order, which every codec writes in. |
| `docspecs_validator.rs` | DocSpecs Markdown documents: the schema-free parse (`parse_docspecs_document`, `DocSpecsDocument`) and the schema check (`DocSpecsValidator`), with the nine reading-notation rules (`DocSpecsValidator::with_tom_specs(schema, true)`: scanned per form-field value, unknown kinds and classless divs reported); it reads the reading view's form tables, list bodies (`refs`, `records`), section tables (headed `TomSpecField` or `DocSpecsField`, any case) and styled-div headings; a `format: yaml` section type with a `content:` block is checked as an embedded YAML section (`DocSpecsValidator::with_schemas` finds its JSON Schema). |
| `spec_embedded.rs`, `spec_embedded_api.rs` | Embedded YAML sections (SOM §11.3 rule 7, SOM §12.3 rule 8): the `content:` block (`SpecEmbeddedContent`) or a member annotated `@ContentType('Embedded', …)` (`spec_embedded_content_of_field` / `spec_embedded_content_of_meta`), the one fenced `yaml` block, the YAML read into the JSON data model with node lines (`parse_embedded_yaml`, its reader in `spec_embedded_yaml.rs`), and the shape, item-key and schema checks (`check_embedded_yaml`, `check_embedded_value`, `check_embedded_stored`). The SOM side: `spec_embedded` / `spec_set_embedded` / `spec_embedded_entry` read, write canonically (`write_embedded_yaml`: keys in the schema's order, `SpecSchemaView`) and address (`DEPCH#DEP-3`, `spec_embedded_section_id`) an embedded member; `SpecEmbeddedBinding` makes every write of a bound document canonical or refused (`SpecEmbeddedException`). |
| `spec_json_schema.rs`, `spec_bundled_schemas.rs` | The JSON Schemas of embedded sections: `SpecSchemaResolver` (override folders by `<id>/<version>/<id>.schema.json`, then the bundled copies; paths, `file:` URIs; never the network), `SpecJsonSchemaChecker` (the Dart checker's keyword set; `pattern` through the crate's own matcher, a pattern outside it reported unsupported), `SpecSchemaView` (the property order and the schema of a key or list item the canonical writing reads), `spec_json_path`, `spec_json_encode`. `spec_bundled_schemas.rs` is generated, not edited: `SPEC_BUNDLED_JSON_SCHEMAS`, the published `change-report` 1.0 / 1.1 and `dependency-change` and `todo` 1.0 to 1.4 schemas byte for byte, written by `tom_som_conformance/tool/bundle_embedded_schemas.dart` from `tom_binaries/schemas/`. The crate's matcher has no lookahead: the todo and dependency-change schemas 1.0 to 1.3 keep the id pattern `^(?=.*[a-zäñößü])…` and it is reported unsupported here (`embeddedSchemaUnsupported`); 1.4, which the model names and new documents use, writes it without a lookahead and is checked. |
| `spec_change_items.rs` | The change items of a release as the documents name them (SOM §11.2 `changes`): `CHI-ITEM-<n>` or `<version>:CHI-ITEM-<n>` (`is_change_item`, `parse_change_item`), the release version pattern (`is_release_version`), and `changes_problem` — why a heading's change ids are no list of distinct change items (`changesMalformed`). |
| `spec_release.rs`, `spec_release_checks.rs` | The release document `PRM` read with its Solution Blueprint (`tom_specs_model_rules.md` §2.7): `read_spec_release(&set)` answers typed views of the release (its taken-in releases, replays and owed replays), its change set (`SpecChangeItem`, `SpecDefectDetail`), providers, dependency changes (the embedded list `DEPCH`, `SpecDependencyChange`), synchronization points, impact set and delivery record. `release_checks(&set, at_gate)`: references resolve, categories fit the kind (`RELEASE_CATEGORY_TABLE`, `release_category_condition`), a category C feature is not blocked, every heading change id names an item of the change set or a qualified taken-in item, a category F item at a gate is complete, delivered only when the delivery record's conditions hold; `release_line_findings` checks versions, bases and the releases in work per line (`SpecReleaseFinding`, `SpecReleaseFindingCode`). |
| `spec_change_text.rs`, `spec_change_marks.rs` | The write path of a release in work (SOM §11.9.3 *Release change marks*, SOM §11.2 `changes`): `change_mark_text` (`SpecChangeMarkedText`; a child module of `spec_review_annotations`), `SpecChangeContext` (the change items, author and time a write is attributed to), `SpecChangeWriter` (values marked against their round original, structure recorded in the heading change ids, embedded prose marked inside its strings, `adopt` of a whole operation's result; each operation takes the document it writes), `spec_change_mode_of`, `spec_release_of_prm` and `spec_change_writer_for_release` (whether a release marks its writes), `spec_release_view`, `SpecChangeRefusal` (`releasedFolder`, `noActiveChangeItems`, `changeItemInvalid`, `reviewMarkInTheWay`, within `SpecChangeError`), and `rename_id_in_release`. |
| `spec_version_compare.rs`, `spec_diff.rs` | Two versions compared (`tom_specs_release_cycles.md` §RCY-MRK-RND, RC-T1): `compare_spec_versions` — one document's two versions value by value (content values, form fields by name, headlines, `codeSpec`, `units`; list items matched by section id as `item`, `itemId`, `order`; embedded values as data by item key, `SpecEmbeddedChange`), read as the release has them or as written (`SpecCompareView`); `spec_diff` — two document sets by document path, fragments assembled first, every change `added`, `removed`, `moved`, `changed` with old and new value, the word diff of a text and the section's heading change ids (`SpecDiff`, `SpecDiffRefusal`), and `spec_diff_markdown`, the report. |
| `spec_three_way_merge.rs` | The three-way merge of two versions of a document against their common base (`tom_specs_release_cycles.md` §RCY-PAR-TAK), on the review merge's engine: `merge_three_way` (items added, removed and moved by section id, within a list and to another parent; values merged per section — paragraphs, form fields, typed values, headlines; embedded values as data by item key; heading change ids as sets; conflicts as `X-<n>` blocks) and `split_into_fragments`. |
| `spec_take_in.rs` | A take-in (§RCY-PAR-TAK): `take_in` merges another line's released release into a release in work three-way, writing every taken-in change as release change marks naming qualified items (`1.0.2:CHI-ITEM-1`), recording `takenIn` in the `PRM`, running the set checks and the overlap with the impact set; `take_in_flows_forward`; refusals `SpecTakeInRefusalCode`. |
| `spec_release_folder.rs`, `spec_change_set.rs`, `spec_consolidate.rs` | The release folder and the planning of a release (`tom_specs_release_cycles.md` §RCY-FLD-CRE, §RCY-MOD, §RCY-PRM-DLV): `create_release_folder(&model, &SpecReleaseFolderRequest, base, releases, schemas)` answers the new folder (`SpecReleaseFolder`: the base documents with their heading change ids stripped, a new `PRM` with its release part, the base's providers, open dependency changes and open synchronization points) or a `SpecReleaseFolderRefusal` (`SpecReleaseFolderRefusalCode`, the checks in order); `compare_release_versions` and `release_version_bump` (Semantic Versioning precedence, the step a version takes). `apply_change_set_ops(&model, &prm, &ops, blueprint)` writes a change set all or nothing (`SpecChangeSetOp` add / take / remove / drop / move, each answered with its `SpecChangeSetOpResult` or `SpecChangeSetRefusalCode`; `SpecChangeSetError` when the document holds no release). `consolidate(&[(&release, &set)])` answers what a major's released releases delivered (`SpecConsolidation`: per feature, requirement, stage and change item, what was not delivered, the open dependency changes, the findings `SpecConsolidationFindingCode`); `release_minor_line`. The shared registries `SPEC_FEATURE_REGISTRY`, `SPEC_REQUIREMENT_REGISTRIES`, `SPEC_STAGE_REGISTRY` and `SPEC_CHANGED_ITEM_STATUSES` (`spec_release_checks.rs`) go with `release_registry_ids`. |
| `spec_impact_set.rs` | The impact set of a release's change set (RC-T4): `SpecImpactVerdicts::read` (`impact/verdicts.yaml`, verdicts per subtree), `read_impact_tests_map` (the Phase 5 test mapping), `impact_set(walk, verdicts, catalog, &SpecImpactSetInputs)` — the verdicts checked against the impact walk (`SpecImpactFinding`, `SpecImpactFindingCode`: nothing else answered while there is one), the sections written and relied on, the CodeSpecs areas with their IR documents (`code_specs_ir_document`), the tests, the code citing them, per change item, and the size measure (`measure`: subtrees, sections and documents written, new documents) — and `impact_evaluation_markdown` (`impact/evaluation.md`). Refusals `SpecImpactSetRefusal` (`verdictsInvalid`, `testsMapInvalid`). Pure. |
| `spec_major_baseline.rs` | The history reset at a major (`tom_specs_release_cycles.md` §RCY-MAJ): `major_baseline(model, documents, &SpecMajorBaselineInputs)` writes the baseline entry `RVENT-REVS-BASELINE-<major>` (`baseline_entry_id`) into each document's revision list (`revision_list_path`) and drops the previous major's entries once `reachable` confirms each at the previous major's tag (`SpecMajorBaseline`, `SpecBaselineDocument`, `SpecBaselineStatus`, `SpecDroppedRevision`; refusals `SpecMajorBaselineRefusal` with `SpecMajorBaselineRefusalCode`); no change mark is written. The clarification merge (§RCY-DEF-MRG): `clarification_worklist` (`SpecClarificationWorklist`, `SpecClarificationItem`, `SpecClarification`), `test_mappings_of_backlinks`, `check_clarifications` (`SpecClarificationCheck`, `SpecClarificationOutcome`, `SpecClarificationFinding`, `SpecClarificationFindingCode`). Also `spec_item_id_of` (a list item's stored or positional id) and `release_major_of`. |
| `spec_defect_tools.rs` | The document side of the defect tools (§RCY-DEF-CLA, §RCY-DEF-RED): `spec_criteria` lists every criterion and example of a document set (`SpecCriterion`: section id, kind, item, `origin`; `is_clarification`) from the lists `CRITERION_LISTS` names. |
| `spec_round_end.rs`, `spec_section_history.rs`, `spec_release_report.rs` | The end of a review round and the release's change report (§RCY-MRK-RND): `round_end` — the round's changes with their change items and attribution, the changed sections as they stood and stand, the `change-report/1.0` DocSpecs Markdown with its embedded YAML section, then every release change mark removed while reviewers' proposals stay (`SpecRoundEnd`, `SpecRoundEndRefusal`); `SpecChangeReport::read` and `section_history` (one section through a release's round reports); `release_report` (the round reports, the base-to-release report, the completeness check, the index). |
| `spec_replay.rs` | A replay (§RCY-PAR-REP): `replay` sets up another line's released release as a new patch release on a released release (`SpecReplayResult`; refusals `SpecReplayRefusalCode` or the release folder's, `SpecReplayError`), `owe_replay` records the debt in a release in work's `owedReplays`, `owed_replay_states` settles it. |
| `spec_sync_check.rs` | The check across products over shared sections (§RCY-SYN-CHK): `sync_check` — one verdict per shared section (`SpecSyncVerdict`: `equal`, `changedHere`, `changedThere`, `conflict`, `oneSided`, `notComparable`, `partnerUnavailable`) against the partner's copy and the agreed version; `shared_sections_of`, `resolve_shared_section`, `shared_section_values`, `section_extract`, `align_extract`. |
| `spec_release_views.rs` | What a release's documents say for it: `release_view_features` and `release_view` (items of features the release does not deliver marked `(later)` / `(deferred)` or left out), `release_notes` (the change set, what was delivered, the diff summary), `spec_trace` (from a change item or a section to its sections, areas, code and tests, with the trace strip `specified`, `codeSpecs`, `test`, `implemented`, `verified`). |
| `spec_dep_check.rs` | The dependency double check (`tom_specs_release_cycles.md`, the dependency changes; `tomspecs :spec-dep-check`): `check_dependencies(&release, &set, &todos, &SpecDepCheckOptions)` compares the `PRM`'s dependency changes and change items with a todo snapshot (`SpecDepTodo`, `SpecDepTodoProcess`) — unfiled entries, orphan and added todos, state and flow mismatches, body drift against the integration specification (`side` ours / theirs / both / unknown), entries not available by the gate (`phase_after_gate`) or no longer needed, interfaces without an entry, change items without a live todo or named twice — as `SpecDepCheckResult` with its `SpecDepCheckFinding`s (`SpecDepCheckCode`); options `other_releases`, `excused_entries`, `gate`, `prm_file`, `integration_at`, `unreadable`. Read-only. |
| `spec_dep_update.rs` | The dependency update (`tom_specs_release_cycles.md` §RCY-DEP-BAC, §RCY-DEP-UPD; `tomspecs :spec-dep-update`): `plan_dependency_update(&release, &set, &SpecDepUpdateOptions)` and `apply_dependency_update(&release, &set, &applied, &options)` (the extension's `dependency-update-applied` record) back-sync the filed todos into the `PRM`'s dependency changes (their `generated`, `state`, `plannedAvailability` from the todos' `due`, `providerRelease`, `providerReleaseStatus`), file what is unfiled per provider kind (candidate, change group and member, fork, negotiation, product), re-run the double check and answer `SpecDepUpdateResult` — the plan `SpecDepUpdatePlan` (format `dependency-update-plan/1.0`: `create`, `update`, `place`, `proposals` of a `SpecDepProposalKind`, `messages`, `derived`, `prm_writes`, `check`) and the entries `write_to` writes with `set_embedded` (no change marks); refused with `SpecDepUpdateRefusal` (`embeddedParse`, `embeddedSchema`, `appliedInvalid`). Options `todos`, `owner_quest`, `prm_source`, `interface_bodies`, `provider_releases`, `phase_dates` and the check's. `dep_update_id_stem`, `dep_group_tracking_status`, the constants (`K_DEP_UPDATE_PLAN_FORMAT`, `K_DEP_UPDATE_APPLIED_FORMAT`, `K_DEP_TRACKING_FLOW`, `K_DEP_UPDATE_ON_EVENT`, `K_DEP_ENTRY_STATES`, ...), and `spec_planning_writes` (the planning writes the round end lists apart). |
| `spec_candidates_sync.rs` | The candidates sync (`tom_specs_release_cycles.md` §RCY-CAN-PRO; `tomspecs :spec-candidates-sync`): `plan_candidates_sync(&blueprint, &model, &CandidatesSyncOptions)` over the Solution Blueprint, the product's releases (only those with status `released` deliver; a release in work keeps the features of its scope) and a todo snapshot (`SpecDepTodo`) answers the plan `SpecCandidatesSyncPlan` (format `candidates-sync-plan/1.0`: `ensure_groups`, `create`, `update`, `move_` (`move`), `cancel`, `findings`, `releases`, `candidates_group`, `id_stem`; `is_empty`, `to_json`) that keeps the product's candidates group level with the deferred features and the open features of the stage plan. Options `quest`, `product`, `blueprint_source`, `releases`, `todos`. `candidates_sync_id_stem`, `candidates_file_of` and the constants (`K_CANDIDATES_SYNC_PLAN_FORMAT`, `K_CANDIDATES_SYNC_PLAN_VERSION`, `K_CANDIDATES_SYNC_PLAN_SCHEMA_ID`, `K_CANDIDATE_FLOW`, `K_CANDIDATE_FLOW_ACCEPTED`, `K_CANDIDATE_CATEGORY_FEATURE`, `K_CANDIDATE_CLOSED_STATUSES`). |
| `spec_schema_validation.rs` | `validate_spec_document` — the DocSpecs schema tier over a document's Markdown rendition. |

## Quick start

```rust
use tom_som_rust_runtime as som;

let mut doc = som::SpecDocument::new();
doc.set_content("SBP/content", "A unifying order platform.");
println!("{}", doc.content_or("SBP/content"));
// A unifying order platform.
```

## Usage

### The generic path

Load the exported class graph, then resolve paths against it — no generated
structs involved:

```rust
let model = som::SpecModel::from_json_str(&meta_json).unwrap();
let reflection = som::SpecReflection::new(&model);

println!("{}", reflection.resolve("SBP/content").is_some());
// true
println!("{}", som::validate_document(&model, &doc).is_empty());
// true
```

### Zero external dependencies

The crate depends only on the Rust standard library — no `serde`, `serde_json`,
`serde_yaml`, or `regex`. JSON parsing uses the hand-rolled `json` module; YAML
uses the hand-rolled `yaml` module (the constrained docspecs subset). Byte-stable
`*.tomspecs.yaml` output requires a `js_json_string` that matches JavaScript's
`JSON.stringify` exactly — it delegates to `json::encode_str`, which emits the
short escapes for `" \ \b \f \n \r \t`, control characters below `0x20` as
lowercase `\u00xx`, and every other char (including `< > & /` and all non-ASCII)
verbatim. The regex-driven Markdown anchors of the reference are replaced by
hand-rolled scanners (`heading_path`, `field_anchor`, `fence_open`, `item_seg`).

### Rust-specific surface

Rust has ownership, `Result`, and reserved keywords, so the facade differs from
the other ports in idiomatic ways the emitter mirrors:

- **Shared document via `Rc<RefCell<SpecDocument>>`** — aliased as `DocRef`. A
  child facade clones the `Rc` (a cheap reference-count bump) and every read or
  write borrows the cell, so a mutation through the typed surface is immediately
  visible through the generic path and vice-versa.
- **No `doc`/`path` name guard** — generated accessors reference the bound
  document explicitly through the embedded `SomNode` (`self.node`), so a method
  named `doc` or `path` cannot shadow anything. This is a deviation from the
  Go/TypeScript ports, which need a reserved-name guard.
- **`Result` instead of exceptions** — the version check returns
  `Result<(), SomVersionError>`; `SomVersionError` implements `std::error::Error`.
- **Reserved-keyword collisions** are resolved by the emitter with a trailing
  underscore (`type_`, `match_`, `self_`, `move_`, …).

### Consumed by `tom_som_rust_v0`

The generated typed model depends on this crate via a relative path dependency in
the `v0` crate's `Cargo.toml`
(`tom_som_rust_runtime = { path = "../tom_som_rust_runtime" }`), keeping the
generated source path-free and golden-stable.

### Building and running the tests

Correctness is defined by the shared, language-agnostic conformance corpus in
[`tom_som_conformance/corpus`](../tom_som_conformance), generated from the Dart
reference. This port is validated against the exact same goldens every other port
uses (`SOM §19`):

```bash
cargo build                                 # compile the runtime
cargo test                                  # the whole suite
cargo test --test conformance -- --nocapture # → "OK: N checks passed"
testkit :test                               # conformance + the per-module suites
```

The conformance test reproduces every golden byte-for-byte and exercises the same
cases as the Dart/Python/Java/JavaScript/TypeScript/Go runners: model meta-data
load, `state.json` round-trip, YAML encode/decode, Markdown export/round-trip,
the **Markdown→memory landing** check (the `md.land.*` shared contract — parsing
`expected.tomspecs.md` lands the same memory as the YAML route), reflection resolution,
validation, the imperative operations script, and the **Phase-4 CodeSpecs tier**
(the routing diagnostic, the per-area extracts with their YAML/Markdown goldens,
the "copied, never composed" guard and the `ROUTE-TOTAL` error cases), and the
reading back of extracts and the gate record (`codespecs_record_cases.json`).

The section-automation tables run in `tests/conformance_links/mod.rs` — the
link readers and the place / filter grammar (`link_reader_cases.json`),
`validate_links` (`link_validation_cases.json`) and the typed inline marks
(`typedCases`) — and in `tests/conformance_document_set/mod.rs` — the document
set, its report and the global rename (`document_set_cases.json`),
`derive_fields` (`derive_cases.json`), `prefill` and `backfill`
(`prefill_cases.json`, `backfill_cases.json`) — and in
`tests/conformance_rendition/mod.rs` — the rendition's navigation and
generated parts (`link_rendition_cases.json`, and the schema tier over the
real model's renditions with and without them, `uam_requirements_cut.json`)
and a document set rendered together (`set_rendition_cases.json`)
— over the fixture model `corpus/links.meta.json` and, for the cases naming
it, the real model of `tom_som_dart_v0/meta/`.
`tests/spec_document_markdown_linked.rs` and
`tests/spec_document_markdown_generated.rs` hold the Rust surface around the
rendition.

It also replays every case of `embedded_cases.json`
(`tests/conformance_embedded/mod.rs`), of `release_check_cases.json`
(`tests/conformance_release/mod.rs`) and of `release_mark_cases.json` and
`change_write_cases.json` (`tests/conformance_change_marks/mod.rs`), each
writing its outcome log and checking it byte for byte against
`tom_som_conformance/golden/<area>/rust.log` (`embedded`, `release`,
`release_marks`, `change_write`; `UPDATE_EMBEDDED=1`, `UPDATE_RELEASE=1`,
`UPDATE_CHANGE_MARKS=1` rewrite them) and against `dart.log`.

The release tools' tables each run as a test of their own in
`tests/conformance.rs` (`cargo test --test conformance conformance_<table>`):
`diff`, `three_way_merge`, `round_end`, `section_history`, `take_in`,
`release_folder`, `impact_set`, `release_report`, `change_set`, `replay`,
`sync_check`, `consolidate`, `major_baseline`, `clarification`,
`release_views`, `defect_criteria`, `dep_check`, `dep_update` and `candidates_sync` replay `<table>_cases.json`
(`tests/conformance_<table>/mod.rs`; the case documents of the
change-marks tier are read by `tests/conformance_case_docs/mod.rs`) and
write `golden/<table>/rust.log`, byte-equal to `dart.log`;
`UPDATE_<TABLE>=1` (`UPDATE_DIFF=1`, `UPDATE_ROUND_END=1`, ...) or
`UPDATE_CORPUS=1` rewrites them.

### Writing in a release

Once a release is in work, every change a writer makes to its documents is a
release change mark naming the change items it serves (SOM §11.9.3, *Release
change marks*), and the section the changed value belongs to — not its
parents — collects the items in its heading change ids (SOM §11.2
`changes`). `SpecChangeWriter` is the one write path; it holds the context
and takes the document each operation writes:

```rust
let release = spec_release_of_prm(&model, &prm)?;
let context = SpecChangeContext {
    change_items: vec!["CHI-ITEM-3".to_string()],
    author: "agent_spec_author".to_string(),
    ..Default::default()
};
// `None`: the release writes plain.
if let Some(mut writer) =
    spec_change_writer_for_release(release.as_ref(), Some(&context), false, Some(&model), None)?
{
    writer.set_content(&mut doc, "SBP/SCOPE", "Sessions expire after 15 minutes.")?;
    // Sessions expire after {~~ 30 ~> 15 ~~}{@agent_spec_author …}{#CHI-ITEM-3} minutes.
}
```

- **When it marks** (`spec_change_mode_of`): a release `inWork`, its kind not
  `initial`, with a change set. The initial development, a planned release
  and one without a change set write plain (no writer); a `released` or
  `withdrawn` one refuses every write (`releasedFolder`) unless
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
  (`spec_release_view`: its release change marks accepted) and hand the
  result to `adopt`, which writes it as release change marks (all or
  nothing). `derive_fields`, `backfill`, `prefill`, `SpecStripMerge::merge`
  (their options' `changes`) and `rename_id_in_release` do this; `SpecEditor`
  and `SpecReviewAnnotations` take the writer itself.

A release change mark is never decided in a review (accept all and reject all
report it as skipped, `changeMark`; an explicit decision is refused). With a
change writer, `decide_marks`, `accept_all_marks_checked` and
`remove_all_annotations` write an accepted proposal as a release change mark;
`remove_all_annotations` keeps the release change marks and refuses a
conflict block.

### The release tools

The document-level release tools of `tom_specs_release_cycles.md` — the
semantic diff and the three-way merge, the round end with its change report,
a section's history, the take-in and the replay, the release folder, the
change set, the impact set, the release report, the check across products,
the consolidation and the baseline of a major, the release views, the
criteria of the defect tools and the dependency double check — are pure functions over the documents given
to them; reading folders, files and git versions and writing the results
stays in the `tomspecs` commands. [`doc/generic_access.md`](doc/generic_access.md),
*Release tools*, lists them; the three-way merge and the take-in are in
[`doc/review_annotations.md`](doc/review_annotations.md).

```rust
// What changed between the base release and this one, by document path.
let diff = spec_diff(&model, base_docs, release_docs, &SpecDiffOptions::default())?;
// End a review round: the change report, then the marks removed.
let round = round_end(&model, &prm, round_start, now, &options)?;
```

## Architecture

```text
        typed path                          generic path
   tom_som_rust_v0        ─────▶   SomNode / SomScalar / SomList<T>
            │                                   │
            └───────────────┬───────────────────┘
                            ▼
                      SpecDocument         sparse, path-keyed value stores
                            │
        ┌───────────────────┼────────────────────┐
        ▼                   ▼                    ▼
  SpecReflection       SpecEditor          spec_document_yaml.rs
  SpecQueryEngine      validate_document   spec_document_markdown.rs
        │
        ▼
     SpecModel  ◀── meta/spec_model.meta.json
```

| Type | Responsibility |
| --- | --- |
| `SpecDocument` | The sparse, path-keyed store of a document's content, form and list values. |
| `SpecDocument::assemble` | One document from fragments written in parallel — refusing any place two fragments both write. |
| `SpecModel` | The exported class graph — roots, classes, fields, annotations. |
| `SpecReflection` | Resolves and enumerates paths against the model without reading values. |
| `SpecEditor` | Typed edits over any path, driven by the meta-model rather than by generated structs. |
| `SpecNodeCreator` | The creation gate — a document may only grow in ways the model permits. |
| `validate_document` | The instance tier: a filled document's values checked against the model. |
| `validate_links` | The link checks of one document (`tom_specs_model_rules.md` §9.7), with the fixes `deriveFields` writes collected by `SpecLinkValidator`. |
| `SpecPlace` / `SpecPlaceFilter` | The place and filter grammar of the link annotations, resolved under an anchor without reading a value. |
| `SpecDocumentSet` / `sync_report` | A project's documents read side by side, and the places the Phase 3 documents share with the Solution Blueprint compared (`tom_specs_model_rules.md` §9.7). |
| `derive_fields` / `backfill` / `prefill` | The writes of the section automation: a document's derived places, the Phase 3 end state into the Blueprint, a Phase 3 document started from the Blueprint. |
| `spec_document_yaml` | Byte-stable `*.tomspecs.yaml` encode/decode. |
| `spec_document_markdown` | DocSpecs-conform Markdown export (the reading view's tables), parse (the tables and the older `Field:` lines, rejected blocks kept for review) and round-trip. |
| `strip_notation_text` | The strip of one value (SOM §11.10): secondary prose dropped, unmarked or moved to an appendix, with the pieces that went. |
| `SpecDocumentStrip` | The strip of a whole document (SOM §11.10): the stripped copy, the emptying rule, the appendix and the readable rendition with its readable header, checked to read back and validate. |
| `SpecStripMerge` | The merge back (SOM §11.10): an edited readable rendition merged onto its document, every piece the strip removed put back (`merge_stripped_value` for one value), conflicts, placed pieces and refused edits reported. |
| `SpecQueryEngine` | Lexical/structural search over a document, matching with `SomTextPattern`. |
| `CodeSpecsExtractor` | The Phase-4 extract generator — one verbatim, cited extract per CodeSpecs area. |
| `SpecGenerationUnit` | One generation unit of a document's register, with its mapping per area and its standard emitters (`spec_generation_units`). |
| `CodeSpecsExtractSet` | The extracts of one run read back and scoped by their gate record. |
| `CodeSpecsGate` | The Stage-A gate — A1–A5 over model, document, catalogue and schema, all run, none failing fast. |
| `SomNode` / `SomScalar` / `SomList<T>` | The editing-facade base types the generated `tom_som_rust_v0` structs embed. |

## Ecosystem

```text
  tom_specs_model ──▶ tom_specs_clitool ──tomspecs :som-generate──▶ tom_som_rust_v0
   (the model)          (the generator)                     (typed facade)
                                                                  │ depends on
                                                                  ▼
                                                     tom_som_rust_runtime  ← this crate
                                                                  │ validated against
                                                                  ▼
                                                         tom_som_conformance
                                                          (shared corpus)
```

## Further documentation

**TomSpecs subject matter** — the authorities this crate implements:

| Document | Authority for |
| --- | --- |
| [index.md](../tom_specs_model/doc/index.md) | The catalogue of every TomSpecs subject-matter document, and the `§` citation convention. |
| [som_multiplatform_spec_model.md](../tom_specs_model/doc/som_multiplatform_spec_model.md) | What a SOM runtime must contain, the two access paths, the `*.tomspecs.md` and `*.tomspecs.yaml` formats, the validator, and the conformance corpus. |
| [som_toolchains.md](../tom_specs_model/doc/som_toolchains.md) | This language plane's build and verify toolchain, and the reference host. |
| [tom_specs_model_meta_schema.md](../tom_specs_model/doc/tom_specs_model_meta_schema.md) | The on-disk schema of `meta/spec_model.meta.json`, which `SpecModel` loads. |

**This crate** — its own guides:

| Guide | Covers |
| --- | --- |
| [readme_howtointegrate.md](readme_howtointegrate.md) | Every dependency route and how to pin the version. |

**Siblings** — packages you will reach for next:

| Package | What it is |
| --- | --- |
| [tom_som_rust_v0](../tom_som_rust_v0) | The generated typed facade over this runtime — the normal path. |
| [tom_som_dart_runtime](../tom_som_dart_runtime) | The Dart reference this port transcribes. |
| [tom_som_conformance](../tom_som_conformance) | The shared corpus and the cross-language drivers that run every port against it. |

## Status

Version **1.32.0**, tracking the TomSpecs model version.
`testkit :test` runs its suites and the conformance runner against the shared
corpus; the counts are in its output, not here.
