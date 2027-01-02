# Changelog

## Unreleased

- The interface extract takes referenced entries from the other documents
  of the set (tom_specs rcyfin2): new `spec_section_extract_in_set` (the set
  may be NULL; `spec_section_extract` passes none) looks an id the section's
  own document holds no entry of up in the other documents of the set, in
  the set's name order with the Blueprint last, the section's own document
  passed over; the first document holding the id gives its entry. Each
  document that gives entries is a `SpecExtractFragment` (`name`,
  `root_type`, the document with only those entries kept, `referenced`) in
  `SpecSectionExtract.fragments`, in the set's name order, freed with the
  extract; `external` lists only the ids no document holds. New
  `spec_extract_body_documents` splits a body at each line that is `---`
  alone (the first part always, later parts when not blank); the
  dependency check's body drift decodes and reads the header of the first
  part only. The harness replays `section_extract_cases.json`;
  `golden/dep_check/c.log` gains the case
  `depBodyDrift-none-with-a-fragment-of-another-document`;
  `tests/spec_section_extract_test.c` pins the set lookup and the split.

- The YAML reader reads every line of a text or refuses it (tom_specs
  yamlstrict1): a line of a mapping without a key, and a line left after the
  top-level node (a dedent back past it), are refused, never skipped —
  skipping them read a block scalar ended by an unindented line as a shorter
  document, and a save dropped the rest. New `yaml_parse_checked` answers the
  refusal as `YamlSyntaxError` (the 1-based `line`, the message `line <n>
  cannot be read: <why>: <the line's text>`; `yaml_syntax_error_free`);
  `yaml_parse` and `yaml_parse_map` answer NULL for a refused text.
  `decode_yaml` fails with that message, the CodeSpecs record readers with
  `<name> is not valid YAML: <message>`. `tests/yaml_reader_test.c` pins the
  lines (YR-1..5); the harness replays `yaml_reader_cases.json`.

- The candidates sync (`spec_plan_candidates_sync`) reads what blocks a
  candidate from the release documents' dependency changes, no longer from
  the Blueprint (model 1.32.0 removes its `dependencyChanges` fields): an
  entry of a release that is not withdrawn blocks the candidate of every
  feature it names in `neededBy.features`, of every feature whose target
  stage it names in `neededBy.stages`, and of every deferred item it names
  in `neededBy.deferred`, by its generated todos (`generated`) that are
  still open; an entry that has none is the finding `unfiledDependency`,
  named `<product>@<version>#DEP-<n>`.
- `SpecDependencyChange.needed_by_deferred` reads `spec.neededBy.deferred`
  (dependency change 1.5, bundled); the release checks refer it into the
  Blueprint's deferred scope (`DFSCP`, `prmReference`), and the dependency
  check counts a deferred item of the Blueprint as a need (`depUnneeded`).
  `golden/candidates_sync`, `dep_check`, `embedded` and `release` `c.log`
  are byte-identical to `dart.log`.

- The candidates sync (tom_specs 14_rcy4c, `tomspecs
  :spec-candidates-sync`): new `spec_candidates_sync` —
  `spec_plan_candidates_sync` (the Dart `planCandidatesSync`) over the
  Solution Blueprint, the product's releases and a `SpecDepTodo` snapshot
  with `SpecCandidatesSyncOptions` (`quest`, `product`, `blueprint_source`),
  answering the plan `SpecCandidatesSyncPlan` (`candidates-sync-plan/1.0`:
  `ensureGroups`, `create`, `update`, `move`, `cancel`, `findings`;
  `spec_candidates_sync_plan_to_json`, `spec_candidates_sync_plan_is_empty`);
  `spec_candidates_sync_id_stem`, `spec_candidates_file_of` and the plan and
  candidate-flow constants; the header is in the umbrella header. The harness
  replays `candidates_sync_cases.json` (`UPDATE_CANDIDATES_SYNC`);
  `golden/candidates_sync/c.log` is byte-identical to `dart.log`.
- The dependency update (tom_specs 14_rcy4b, `tomspecs :spec-dep-update`):
  new `spec_dep_update` — `spec_plan_dependency_update` and
  `spec_apply_dependency_update` (the Dart `planDependencyUpdate` and
  `applyDependencyUpdate`) over a release and a `SpecDepTodo` snapshot with
  `SpecDepUpdateOptions` (`owner_quest`, `prm_source`, `interface_bodies`,
  `provider_releases`, `phase_dates`, the check's options), answering
  `SpecDepUpdateResult` (the plan `SpecDepUpdatePlan`,
  `dependency-update-plan/1.0`, and `spec_dep_update_result_write_to`) or a
  `SpecDepUpdateRefusal`; `SpecDepProposalKind`, `spec_dep_update_id_stem`,
  the plan and tracking constants. `spec_planning_writes`,
  `SPEC_DEP_CHANGES_MEDIA_TYPE` and `SPEC_DEP_PLANNING_PLACES` moved here from
  `spec_round_end` (whose header includes this one); the header is in the
  umbrella header. The harness replays `dep_update_cases.json`
  (`UPDATE_DEP_UPDATE`); `golden/dep_update/c.log` is byte-identical to
  `dart.log`.
- The dependency double check (tom_specs 14_rcy4, `tomspecs
  :spec-dep-check`): new `spec_dep_check` — `spec_check_dependencies` (the
  Dart `checkDependencies`) over a release and a todo snapshot
  (`SpecDepTodo`, `SpecDepTodoProcess`, `spec_dep_todo_from_json`) with
  `SpecDepCheckOptions` (`other_releases`, `excused_entries`, `gate`,
  `prm_file`, `integration_at`), answering `SpecDepCheckResult`
  (`SpecDepCheckFinding`, `SpecDepCheckCode`), and `spec_phase_after_gate`;
  the header is in the umbrella header. The harness replays
  `dep_check_cases.json` (`UPDATE_DEP_CHECK`); `golden/dep_check/c.log` is
  byte-identical to `dart.log`.
- The release tools of the Dart reference ported to C (tom_specs 14_rcy3),
  each a new module with its header in the umbrella header; every conformance
  log below is byte-identical to `dart.log`.
- New `spec_version_compare` (`spec_compare_spec_versions`,
  `SpecVersionComparison`, `SpecVersionChange`, `SpecVersionChangeKind`,
  `SpecVersionValueKind`, `SpecCompareView`, `SpecEmbeddedChange`,
  `spec_diff_embedded_values`, `spec_embedded_values_equal`,
  `spec_compare_view_text`, `spec_round_original_text`,
  `spec_list_item_section_id`, `spec_list_of_item`): two versions of one
  document compared value by value, list items by section id, embedded values
  by entry. The Dart `compareSpecVersions` is `spec_compare_spec_versions`
  (`spec_compare_versions` is the version-string compare of
  `spec_model_links.h`).
- New `spec_diff` (`spec_diff`, `SpecDiff`, `SpecDiffDocument`,
  `SpecDiffChange`, `SpecDiffChangeKind`, `SpecDiffMarks`, `SpecDiffRefusal`,
  `spec_diff_counts`, `spec_diff_markdown`): the semantic diff of two
  document sets; the conformance harness replays `diff_cases.json`
  (`golden/diff/c.log`, `UPDATE_DIFF=1`).
- The end of a review round: new `spec_round_end` (`spec_round_end`,
  `spec_base_to_release_report`, `SpecRoundEnd`, `SpecRoundChange`,
  `SpecRoundSection`, `SpecRemovedMarks`, `SpecPlanningWrite`,
  `spec_planning_writes`, `spec_section_chain`, `SpecRoundEndRefusal`),
  `spec_section_history` (`spec_change_report_read`, `SpecChangeReport`,
  `spec_section_history`, `SpecSectionHistoryRefusal`) and
  `spec_release_report` (`spec_release_report`, `SpecReleaseReport`,
  `SpecNamedReport`, `SpecReleaseArtefactPart`). The harness replays
  `round_end_cases.json`, `section_history_cases.json` and
  `release_report_cases.json` (`UPDATE_ROUND_END`, `UPDATE_SECTION_HISTORY`,
  `UPDATE_RELEASE_REPORT`) and checks every written report against the
  change-report DocSpecs schemas of `tom_specs_clitool/schemas` when that
  folder is there.
- New `spec_three_way_merge` (`spec_merge_three_way`, `SpecThreeWayOptions`,
  `spec_three_way_options_init`, `SpecThreeWayResult`, `SpecThreeWayReport`,
  `spec_split_into_fragments`): the three-way merge of two versions of a
  document against their common base on the review merge's engine
  (`tom_specs_release_cycles.md` §RCY-PAR-TAK), which it shares through
  `src/spec_review_merge_internal.h` (not installed); the review merge's
  canonical path of a rest still naming an item is none, and an item is
  copied as written without members, as in the Dart reference.
- New `spec_take_in` (`spec_take_in`, `spec_take_in_flows_forward`,
  `SpecTakeInSide`, `SpecTakeInOptions`, `SpecTakeInResult`,
  `SpecTakeInRefusal`) and `spec_replay` (`spec_replay`, `spec_owe_replay`,
  `spec_owed_replay_states`, `SpecReplayRequest`, `SpecReplayResult`,
  `SpecReplayRefusalCode`): another line's released release taken into a
  release in work as marks naming qualified items, or replayed as a new patch
  release (§RCY-PAR-TAK, §RCY-PAR-REP). The harness replays
  `three_way_merge_cases.json`, `take_in_cases.json` and `replay_cases.json`
  (`UPDATE_THREE_WAY_MERGE`, `UPDATE_TAKE_IN`, `UPDATE_REPLAY`).
- `spec_sync_place_to_json` writes `document` first, as the Dart reference.
- Release folders: new `spec_release_folder` (`spec_create_release_folder`,
  `SpecReleaseFolderRequest`, `SpecReleaseFolder`,
  `SpecReleaseFolderRefusalCode`, `spec_compare_release_versions`,
  `spec_release_version_bump`); change sets: new `spec_change_set`
  (`spec_apply_change_set_ops`, `SpecChangeSetOp`, `SpecChangeSetResult`,
  `SpecChangeSetRefusalCode`); the consolidation of a major: new
  `spec_consolidate` (`spec_consolidate`, `SpecConsolidation`,
  `SpecConsolidationFindingCode`, `spec_release_minor_line`).
  `spec_release.h` adds `spec_release_registry_ids`,
  `spec_release_registry_declares` and `spec_change_item_to_json`. The
  harness replays `release_folder_cases.json`, `change_set_cases.json` and
  `consolidate_cases.json` (`UPDATE_RELEASE_FOLDER`, `UPDATE_CHANGE_SET`,
  `UPDATE_CONSOLIDATE`).
- The cross-product check over shared sections (§RCY-SYN-CHK): new
  `spec_sync_check` — `spec_shared_sections_of`, `spec_sync_check`
  (`SpecSyncVerdict`, `SpecSyncSide`, `SpecSyncAgreed`, `SpecSyncResult`),
  `spec_resolve_shared_section`, `spec_shared_section_values`,
  `spec_section_extract`, `spec_align_extract`; the harness replays
  `sync_check_cases.json` (`UPDATE_SYNC_CHECK`).
- The impact set of a release (RC-T4): new `spec_impact_set`
  (`spec_impact_verdicts_read`, `spec_read_impact_tests_map`,
  `spec_impact_set` with its size measure, `spec_impact_evaluation_markdown`,
  `spec_codespecs_ir_document`); the harness replays `impact_set_cases.json`
  (`UPDATE_IMPACT_SET`).
- The history reset at a major and the clarification merge: new
  `spec_major_baseline` (`spec_major_baseline`,
  `SpecMajorBaselineRefusalCode`, `SpecBaselineStatus`,
  `spec_revision_list_path`, `spec_item_id_of`, `spec_release_major_of`,
  `spec_baseline_entry_id`, `spec_clarification_worklist`,
  `spec_test_mappings_of_backlinks`, `spec_check_clarifications`); the
  document side of the defect tools: new `spec_defect_tools`
  (`spec_criteria`, `SpecCriterion`, `SPEC_CRITERION_LISTS`). The harness
  replays `major_baseline_cases.json`, `clarification_cases.json` and
  `defect_criteria_cases.json` (`UPDATE_MAJOR_BASELINE`,
  `UPDATE_CLARIFICATION`, `UPDATE_DEFECT_CRITERIA`).
- Release views and traces: new `spec_release_views` —
  `spec_release_view_features`, `spec_release_view_build` (the Dart
  `releaseView`; `spec_release_view` is the release's view of a document in
  `spec_change_marks.h`), `spec_release_notes`, `spec_trace`
  (`SpecReleaseViewLater`, `SpecReleaseViewState`, `SpecTraceState`,
  `SpecTraceInput`); the harness replays `release_views_cases.json`
  (`UPDATE_RELEASE_VIEWS`).
- A set rendition's pair note for an element the other document lacks reads
  `Held only here, not in <ROOT>` (SOM §11.11; tom_specs specauthz3).
- The document set's `crossReferenceDangling`, as the Dart runtime has it: a
  reference field whose registry the document's own roots do not reach (so its
  instance tier passes the value over) is resolved against the declarations
  of every document of the set, ids and headlines alike, and a value no
  document declares is reported where it stands; a place a pair gives the
  document alone (`detailOnly`) is left to it (tom_specs uamdep100_34).

- Embedded YAML sections (SOM §11.3 rule 7; DocSpecs specification,
  *Embedded YAML*): a DocSpecs section type with `format: yaml` takes a
  `content:` block (`media-type`, `schema`, `shape`, `item-key`; refused
  without `format: yaml` and for an unknown key, a missing `media-type` or
  `schema`, another `shape`, an `item-key` without `shape: list`), kept as
  `DocSpecsSectionType.content`. Such a section is validated as the Dart
  reference does: its one fenced `yaml` block read (YAML 1.2, the core
  schema) and checked for shape, item key and its JSON Schema, under the
  seven new rules `embeddedMissing`, `embeddedParse`, `embeddedSchema`,
  `embeddedDuplicateKey`, `embeddedSchemaNotFound`,
  `embeddedSchemaUnsupported` and the warning `embeddedComments`
  (`DOCSPECS_ALL_RULES` now 31).
- New `spec_embedded` (the content block, the block finder, the checks),
  `spec_embedded_parse_yaml` (the reader, with node lines by JSON Pointer)
  and `spec_json_schema` (`SpecSchemaResolver`, `SpecJsonSchemaChecker`,
  `spec_json_path`). `docspecs_validator_new_with_schemas` gives a validator
  the resolver of the schemas; without one a validation reads paths from the
  current folder, then the bundled copies.
- The bundled schema copies (`spec_bundled_schemas.c`, generated by
  `tom_som_conformance/tool/bundle_embedded_schemas.dart` from
  `tom_binaries/schemas/`): the published `change-report`,
  `dependency-change` and `todo` schemas byte for byte, as string pieces
  within the C literal limits (`spec_bundled_json_schema_count`, `_id`,
  `_text`, `_text_of`; `spec_schema_resolver_new_bundled`). The todo and
  dependency-change schemas 1.0 to 1.3 keep their lookahead id pattern,
  reported unsupported (`embeddedSchemaUnsupported`); 1.4 is checked.
- The SOM embedded API (SOM §11.3 rule 7, SOM §12.3 rule 8, new
  `spec_embedded_api.h`): `spec_embedded`, `spec_set_embedded`,
  `spec_embedded_entry`, the canonical writing (`spec_write_embedded_yaml`,
  keys in the schema's order through `SpecSchemaView`), the binding of a
  document (`SpecEmbeddedBinding`, `spec_document_try_set_content`: every
  write canonical or refused with `SpecEmbeddedError`), the YAML codec
  writing an embedded member as YAML itself and the Markdown codec as its
  fenced block (`encode_yaml_with_schemas`, `decode_yaml_with_schemas`), the
  editor's `spec_editor_set_embedded_value`, and validation phase 11
  (`validate_document_with_schemas`, `SpecValidationError.line`,
  `spec_validation_error_is_warning`).
- Heading change ids (SOM §11.2 `changes`): a store of the document
  (`spec_document_changes`, `spec_document_set_changes`,
  `spec_document_changes_paths`), the YAML list `changes:` after `units`,
  the Markdown heading attribute `changes="…"`, carried by the assembly,
  the list numbering, the review merge and the strip merge; new
  `spec_change_items.h` (`spec_is_change_item`, `spec_parse_change_item`,
  `spec_is_release_version`, `spec_changes_problem`).
- The release document `PRM` (new `spec_release.h`): `spec_release_read`
  with its typed views and `spec_release_to_json`, `spec_release_checks`,
  `spec_release_line_findings`, the category table
  (`spec_release_category_table_json`, `spec_release_category_condition`).
- Release change marks (SOM §11.9.3): the change-item token `{#CHI-ITEM-3}`
  after a mark's attribution token, read, listed and never decided in a
  review (`SpecMarkSkip`, `SpecMarkRefusal`); `spec_change_mark_text`,
  `spec_accept_release_changes_text`, `spec_reject_release_changes_text`,
  `spec_release_clean_text`, `spec_release_change_marks_of`,
  `spec_remove_annotation_blocks_text`. The write path of a release in work
  (new `spec_change_marks.h`): `SpecChangeContext`, `SpecChangeWriter`
  (values, list items, moves, renames, cleared sections, embedded values,
  `spec_change_writer_adopt`), `spec_change_mode`, `spec_release_of_prm`,
  `spec_release_view`, `SpecChangeRefusal`, `spec_rename_id_in_release`;
  `SpecEditor.changes`, the review annotations' `change_writer` and the
  `changes` option of `spec_derive_fields`, `spec_backfill`, `spec_prefill`
  and `spec_strip_merge` write through it.
- Eleven validation codes (51 in all, in the reference's order): the change
  codes `changeTokenWithoutMark`, `changeTokenMalformed`,
  `changeItemInvalid`, `changesMalformed` and the seven embedded codes.
- The DocSpecs pattern matcher reads `\d`, `\w`, `\s` and their negations
  inside a bracket class; the constrained YAML reader takes `- 1.0.1:X` as a
  scalar item (a key needs a colon followed by a space).
- The conformance harness replays every case of `embedded_cases.json`,
  `release_check_cases.json`, `release_mark_cases.json` and
  `change_write_cases.json`, writing `golden/<area>/c.log` byte-identical to
  `dart.log` (`UPDATE_EMBEDDED=1`, `UPDATE_RELEASE=1`,
  `UPDATE_CHANGE_MARKS=1` rewrite them; tom_specs 14_rcy2).

## 1.27.0

- A `lookup` derivation reads the optional argument `newest`
  (`SpecDerivation.newest`, written in the canonical JSON after `map`): the
  matching row holding the highest version wins, whatever the list order (a
  tie: the later row), and several matching rows are then no
  `derivedLookupMiss`, so the header follows the newest revision entry after
  a take-in appended an older one.
- New `spec_compare_versions`: trimmed versions split at `.`, `-` and `+`,
  numeric parts compared as numbers and others byte-wise as text, a prefix
  lower than the longer version, an empty value lower than any other.
- The link checker lists the places a lookup with `newest` derives in
  `SpecLinkValidator.history_places`: they follow the revision history.

## 1.24.1

- A rendition's DocSpecs header declares the schema id the shipped schema
  folder has: the id of a `@Document` title turns every run of characters
  other than letters and digits into one dash and drops dashes at the ends,
  the generator's rule. A title holding `&` (`Architecture & Technology
  Specification`) gave `architecture--technology-specification` before,
  which no schema folder holds. Pinned by the corpus's
  `schema_id_cases.json`.
- The query engine searches a container node's own text: a wrapper
  section's narrative (SOM §11.6), held at the section's own path with no
  `content` child, is now among the node's searchable strings and found by a
  `text` query at the section's path (SOM §9, *The query tier*); before, a
  filled wrapper section matched no text query.
- URL fields (`Field(url: true)`, the meta's `url`): stored bare and never
  normalized as value Markdown; a rendition writes a value that is one URL
  as an autolink and reads it back bare (SOM §11.3, §11.4). New
  `specValueIsUrl`, `specUrlAutolink`, `specNormalizeUrlValue`,
  `specCanonicalValue`; the editor stores a URL field bare. The normalizer
  no longer autolinks a schematic URL (`…` or a `{placeholder}` in it).
- The rendition's lint scope turns off only MD024 (SOM §11.1),
  `<!-- markdownlint-disable MD024 -->`: the values are canonical Markdown
  (SOM §11.3), so every other rule of the shared configuration holds.
- `specValueIsMarkdown` also names a section's own body and a form's
  preamble (every value but a typed scalar, an enum value, a scalar list
  item and an embedded member), and `specCanonicalValues(model, doc)` is a
  copy of a document with every Markdown value canonical: what reading its
  rendition stages (SOM §11.3, §11.7).
- The canonical form of value Markdown (SOM §11.3, *Markdown inside a
  value*), as in the Dart reference: the normalizer, which values it
  applies to, values staged canonically when a rendition is read, a stored
  `[ID]` rendered as a link to its heading and read back as `[ID]`, the
  editor storing the canonical form, and `setMarked` / `markAgainst` with
  the model marking it so that a reformatting is no change mark;
  `value_markdown_cases.json` replayed byte-identically.
- Rendering answers lists the inline comment threads with the render option
  `include_comment_threads`: each thread one entry under `### Comment threads`, its
  passage (or change, and its state) and each comment with its author and
  time, without the change marks (SOM §11.9.7).
- `markChangeText` marks a stretch of a line when the line's text around it
  is given (`before`, `after`): its marks are checked in the line, other
  authors' marks there taken or undone with them, and it is never marked with
  whole-line marks (SOM §11.9.3).
- The generated Markdown passes the workspace's Markdown lint: every table
  row in the compact style (`specMarkdownTableRow`, an empty cell `| |`), a
  blank line between a `records` or `derived` div's fences and its table, a
  rendition and an extract view ending in one newline, the rendition's lint
  scope after its header (SOM §11.1; the parser skips it), a link to a heading
  of the same document naming the anchor the rendition has (a qualified
  `A/B/ID` too) or written as the id alone, the extract view's delimiter row
  `| --- | --- |` and `<` outside a code span escaped.
- The model 1.24.1, regenerated with it: the release document's dependency
  changes are checked against dependency-change 1.3, whose `spec.neededBy`
  may name the later release that needs an entry (`release`).
- `markChangeText` marks a change from or to a value of white space alone
  (each line of the other side one mark, its white space outside, `exact`),
  and words inserted before leading punctuation alone (the punctuation split
  off when whole words do not round-trip); the shared corpus holds the
  cases.

## 1.24.0

- The model 1.24.0, regenerated with it: the protocol features
  `saml2ServiceProvider`, `sharedSignals` and `openId4VpVerifier`.
- The document set (`tom_specs_model_rules.md` §9.7): a value or an element
  only the Blueprint holds (`sharedValueOnlyInBlueprint`,
  `sharedElementOnlyInBlueprint`) has resolution `agent`, and its message no
  longer claims the Phase 3 document emptied or removed it; `backfill` never
  clears or removes it. A differing value is reported as
  `sharedValueDiffersInWhitespace` when it differs in line wrapping only, and
  as `sharedValueDiffersInNotation` when it holds the same words in the same
  order (the legacy provenance note, a link's target, a section path's
  ancestors, marks, punctuation and whitespace set aside); both resolve as
  `sharedValueDiffers`. The conformance tiers `document_set_cases.json` and
  `backfill_cases.json` hold the cases.
- The document set (`tom_specs_model_rules.md` §9.7): a text value the
  Phase 3 document holds whose Blueprint text says more than the Phase 3
  document's — longer, and not contained in it, a leading label up to ` — `
  aside, the link rows' rule — is reported as `sharedValueBlueprintSaysMore`
  with resolution `agent`, and `backfill` never overwrites it. Numbers,
  booleans and enums are not text; a value the Blueprint holds (heldHere) is
  the agent's already.
- Deprecated form fields (`tom_specs_model_rules.md` §6.2, `Field.deprecated`):
  the form field spec and the form field meta carry the reason (the meta
  bridge copies it, the meta diff compares it); `spec_editor_set_form_value`
  refuses a non-empty value for a deprecated field with a message naming the
  field, the path and the reason, and writes nothing (clearing stays allowed);
  `spec_deprecated_field_findings` lists the filled ones, in path order and then field
  order, as warnings, never as findings of the validator. The generated
  facade's meta carries the key. The conformance tier
  `deprecated_field_cases.json` holds the cases.

## 1.23.0

- Released with the TomSpecs set at model 1.23.0 (the model's version
  follows the Dart runtime, released past 1.19.0 without a model change):
  the release part's owed replays `owedReplays` (`OWEREP-OWED-LST`, `OwedReplay`
  `OWEREP`) in the meta. The replay (`replay`, `oweReplay`,
  `owedReplayStates`) is in the Dart and TypeScript runtimes; this runtime
  takes it over with 14_rcy3_alfj-round-end-section-history-diff-merge.
- The impact walk reads a release folder's `documents/` first, and the
  phase layout only without one, as the Dart reference does
  (`impact_walk_cases.json`).

## 1.19.0

- Released with the TomSpecs set at model 1.19.0: the dependency changes
  (`DEPCH`) checked against `dependency-change` 1.1, whose todo entries mark
  their prose fields (`contentMediaType: text/markdown`, todo schema 1.2).
  Embedded sections, the release area, release change marks, release folders
  and the round end are in the Dart and TypeScript runtimes; this runtime
  takes them over with 14_rcy2_alfj-embedded-sections-prm-checks-change-marks.

## 1.18.0

- The meta's content-type record carries the embedded content type's four
  fields (`mediaType`, `schema`, `shape`, `itemKey`, SOM §11.3); the bridge
  reads them and the meta diff compares them.
- Released with the TomSpecs set at model 1.18.0: the release document `PRM`
  (`D14ProductReleaseManagement`), its embedded dependency changes, the
  examples-and-criteria facet, the shared sections register, the change-marks
  notation and the deprecated release fields of the Blueprint; the document-set
  conformance count is 133 pairs.
- Reads a form field's `deprecated` key and does not act on it yet.

## 1.13.9

- `som_write_stamp(generated, document_version, keep_stamp)` (`NULL` when
  the document may not be written; the answer is one of the arguments, never
  freed): the model version a write stamps a document with (SOM §4.2), as
  the Dart runtime; the conformance runner asserts the editability corpus'
  `writeStamp` / `keepWriteStamp` columns (writestamp1).

## 1.13.8

- No change of its own: released with the TomSpecs set at 1.13.8
  (`somWriteStamp` in the Dart, TypeScript and JavaScript runtimes).

## 1.13.7

- `backfill` derives its Phase 3 copies on the run's date, as the Dart
  runtime does (sauvoc11).

- `make memcheck` runs every unit test and the conformance harness under the
  platform's leak checker (`leaks --atExit` on macOS, else valgrind; without
  either it says it skipped), and `./run_tests.sh` runs it (fix2). It found the
  one leak: the DR-7 test released a loaded document with
  `spec_document_free` but not `free`, which `spec_document.h` asks for.

- The document set's report lists each change a marked dry run of
  `deriveFields` would write in a document as `derivedChangePending`,
  resolution `deriveFields` (sauvoc7); the finding names the step, the kind
  and the place, not the marked value. Conformance: `document_set_cases.json`
  and `backfill_cases.json` regenerated.

- `@SummaryOf` is checked against the detail list of the summary's own
  instance (uamsau12): a summary inside a repeated parent is held to that
  parent's details, not to every instance in the document. Conformance: two
  new `link_validation_cases` (a repeated parent, clean; a row naming a
  sibling parent's detail, `summaryNotInDetail`).

- `countOf` targets may be written `../<SECTIONID>…`: they count the entries
  beneath the parent of the section holding the form (sauvoc3); `where:`
  filters do not take `../`. Conformance: `parentScopedCountMatches` /
  `parentScopedCountMismatch`.

- **Set renditions** (sauvoc1a), as in the Dart runtime: `spec_render_document_set` renders
  the documents of a set (member: file, document, root) in two passes — the
  first collects each rendition's anchors (`spec_rendition_anchors`), the second writes
  every link into another document only when that document is in the set
  and has the anchor, else its text stays plain. The Markdown writer takes
  the anchors as `link_targets (SpecLinkTargets)`, and the strip passes them to the readable
  rendition. The conformance runner replays `set_rendition_cases.json`.

- The reading view's form and section tables are read with the field column
  headed `TomSpecField` or `DocSpecsField`, any case (05c_rdv2), by the
  Markdown parser and the DocSpecs validator alike; a value line shaped like
  either header is escaped on emit and unescaped on parse. The writer keeps
  writing `TomSpecField`.

- Conformance (rvclose2): `answer_cases.json` and `codespecs_gate_cases.json`
  carry one `expect`, the table layout; the runner reads it directly (no
  `expectTables`). `expected.tomspecs.md` stays as the parse-only fixture of
  the older `Field:` layout.

- The conformance runner reads `docspecs_cases.json`'s cases with
  `tomSpecs: true` with the DocSpecs validator in TomSpecs mode (rvclose1),
  and takes the rule coverage from that table alone (no longer from
  `notation_cases.json`'s `validatorCases`).

- **Derived rows store generated ids, single-reference inverses,
  required-field gaps, Markdown item numbering** (uamsau8), as in the Dart
  runtime. A row `spec_derive_fields` adds stores the list's generated id
  (`<prefix><two-letter date><n>`, dated `at`, else today; a list without a
  section-id pattern stays anonymous), and each required form field of it that
  no source gives is listed in `unresolved` (`missingRequiredField`). An
  inverse end is written back only into a multiple field or an empty single
  reference; a single reference naming another id keeps it and the
  `inverseMissing` stays reported. `spec_backfill` dates its closing
  derivation with the run's date, and `spec_prefill`
  (`SpecPrefillOptions.date`) takes a `date` it passes as `at`. The Markdown
  reader reads every id but the `<member>-<n>` fallback as stored on the next
  item, a pattern-numbered one included: the path is the item's position. The
  conformance runner passes the prefill cases' `date` and checks the derive
  intents `storedIds`, `missingRequiredField` and `inverseMissing`.

- **Backfill scope, unbacked ids kept, author kept, product precision,
  `@SameAs` copies filled only** (uamsau7), as in the Dart runtime. A product
  is rounded to the sum of its factors' fraction digits (a derived factor
  counts its own, an enum 0; at most 15), so 0.7 x 3 is 2.1.
  `spec_derive_fields` gains `SpecDeriveOptions.baseline` and `.scope`:
  outside the scope paths no fix and no derived number is written; without
  proposed rows an unbacked id stays in the value, is reported
  (`derivedValueUnbacked`, listed in `unresolved` inside the scope) and gets
  no row, unless the baseline's derived value named it (its row was removed by
  the caller), and then it follows the rows. A `@SameAs` copy is filled, never
  overwritten: no element only it holds is removed, no value it holds is
  replaced or cleared; `sameAsMismatch` says so when the copy holds the
  differing value. `spec_backfill` snapshots the Blueprint as the baseline,
  scopes the closing derivation to the selected pairs' Blueprint anchors (cut
  to the path) or the path, and names the newest revision entry's author when
  the caller names none. The conformance runner reads the derive cases'
  `proposeUnbackedRows`, `baseline` and `scope`.

- **A Blueprint link row matched by type first** (uamsau6), as in the Dart
  runtime: a row with no partner of its type at its end whose converse in the
  Phase 3 document has its own type is that converse
  (`sharedLinkRowConverse`, judged against those rows), not a row of another
  type paired at this end; then a second row at this end, a row at neither
  end, and any converse, as before.

- **Link rows compared across the document set** (uamsau4), as in the Dart
  runtime. Four sync codes after `sharedElementMayBeAdded`:
  `sharedLinkRowDiffers`, `sharedLinkRowMissing`,
  `sharedLinkRowOnlyInBlueprint`, `sharedLinkRowConverse`. The rows of a list
  carrying `@ExtractsLinks` are compared by the element they belong to and the
  id they name, across the pairs of each Phase 3 document, and a row may be
  held at the other end (its converse); a Blueprint text is covered when the
  Phase 3 row's proposed text contains it or the Blueprint text is no longer
  (a leading label up to ` — ` aside). The report runs the comparison after
  the pairs, before the cross checks. A pair's side leaves link-row lists out
  like derived lists, and now leaves out the items of both (they are siblings
  of the list in the path), unless the pair is written whole (prefill).
  `spec_backfill` removes a covered converse or second row, writes a differing
  type or text, and adds a row held in the Blueprint only at the other end
  with every value of the Phase 3 row, before its other writes; the
  `spec_derive_fields` it runs afterwards no longer proposes rows for unbacked
  ids (`SpecDeriveOptions.no_unbacked_rows`, read by the links validator as
  `no_unbacked_rows`): the value follows the rows.

- **Unbacked derived ids and per-item derived lists** (uamsau3), as in the
  Dart runtime. A reference list derived by `@DerivedFrom.rows` whose stored
  value names registry ids no source row gives is reported as
  `derivedValueUnbacked` (no longer `derivedValueMismatch`): the value is left
  as it is and one step-1 `addRow` is proposed per id, the id in the first
  `take` place that refers to the registry, the `where` filter's field set to
  its first value and, for a derivation with `key` and `by`, the key field set
  to this element's `by` value (nothing proposed when the key place does not
  resolve or the `by` value is empty). A row is proposed once per check: a
  link unbacked at both ends yields one row, not two. A list derived by `@DerivedFrom.rows` with `map` is checked
  item by item: `derivedItemMissing` at the list once per row whose item is
  missing, `derivedItemUnbacked` at each item no row gives (an item holding
  none of the mapped values is not derived yet and is skipped), in place of
  the one whole-list `derivedValueMismatch`; the `list` fix is unchanged.
  `spec_derive_fields` repeats step 1's additions (not its removals) up to four
  more rounds until nothing changes, so the other end of a proposed symmetric
  row is added in the same run. `SPEC_VALIDATION_ALL_CODES` holds the three
  new codes after `derivedLookupMiss`.

- **Extracted links resolve a requirement number** (the start of its
  headline, `FR-74`) to its id; a number shaped like the registry's numbers
  that no entry carries is a `danglingReference`.

- **`spec_backfill` and `spec_derive_fields` end with every list numbered
  positionally** (`<list>-1 ... <list>-n`, its counter at n), as in the Dart
  and TypeScript runtimes, so the result is the document its YAML reads back
  as: no gap after a removed item, no fresh path in a short list. A
  `@SameAs` copy's lists take their holder's order. The paths they report
  are the new ones; `SpecDeriveResult.renamed` maps old item paths to new
  (not part of its JSON form). The shared numbering is
  `src/spec_list_order.c` (internal); backfill's own reorder is gone. The
  conformance runner checks the backfill intents `positional` and
  `copyInHolderOrder`.

- **The link checks join `validate_document`** (SOM §9), as in the Dart and
  TypeScript runtimes: `validate_document` runs `spec_validate_links` as its
  phases 9 (derivations) and 10 (summaries, extracted links, inverse ends,
  `@SameAs` copies) after phase 8, the two reported together as
  `spec_validate_links` returns them (sorted by path, then by code), before
  the review-annotation findings. `spec_validate_links` stays callable on its
  own. `spec_sync_report`'s `document_findings` and `spec_prefill`'s
  `findings` call `validate_document` alone, so no link finding is reported
  twice; a document whose values break a link annotation now fails
  `validate_document`, and with it every check built on it.
- The conformance runner compares `link_validation_cases.json`'s
  `documentErrors` (`instanceErrors` is gone from the table) and checks that
  it ends with `errors`, then the document's review-annotation findings; the
  derive cases' `findingsAfter` is `validate_document` alone.

- **Section automation, third part** (SOM §11.2, §11.11, §11.12): the
  rendition's navigation (`src/spec_document_markdown_linked.c`): the
  qualified anchors from one anchor walk, the `linked` marker after a
  markable heading with its entries in SOM §11.11 order (`Also in`,
  `Summary of`, `Summarised in`, `Derived from`, `Extracted from`, `Copy of`,
  `Copied to`), the empty marker `[]{.linked}` before a value that begins
  with a `linked` span, and a summary row's `Id` cell linking the detail
  element it names; the generated parts
  (`src/spec_document_markdown_generated.c`): the four requirement views'
  tables (traceability, coverage, relationships, use-case traceability) in a
  `derived` block at the start of their section, the headings a block forces
  written even without a value, the empty block before a value that begins
  with a `derived` block. `SpecMarkdownExportOptions` gains `file_stem` and
  `document_files` (the file a link to another document root names) and
  `no_linked_markers` / `no_generated_parts` (a zeroed struct writes both);
  `SpecDocumentStripOptions` and `SpecStripMergeOptions` pass the file stem
  and document files through, and a strip dropping or unmarking `linked` /
  `derived` turns the marker / the generated parts off. The parser removes
  the marker and a closed `derived` block at their place, and an empty value
  under a generated block is no `missingValue` (in the kept-block import
  too). The DocSpecs validator reads the marker and the generated block as no
  text (the text-length rules, a `refs` / `records` div beside them). The
  conformance runner replays `link_rendition_cases.json` (markdown, given,
  rejections, parseMatches, reemitMatches, keys and the intent tokens) and the
  schema tier over the real model's renditions with and without navigation
  (`uam_requirements_cut.json` with the `tom_som_dart_v0` schemas;
  `tests/conformance_rendition.h`; 4513 → 4689 checks);
  `tests/spec_document_markdown_linked_test.c` and
  `tests/spec_document_markdown_generated_test.c` hold the codec's surface
  around the rendition and the modules' helpers.

- **Section automation, second part** (`tom_specs_model_rules.md` §9.7): the
  document set (`spec_document_set.h` / `.c`): `SpecDocumentSet` built from
  documents (`spec_document_set_new`), from fragments assembled per root
  (`spec_document_set_from_fragments`) or from YAML and SOM Markdown files
  (`spec_document_set_load`), refused as `SpecDocumentSetError` (`sameRoot`,
  `noRoot`, `twoRoots`, `projection`, `overlap`, `unpairable`); its
  `blueprint_root`, the anchor pairs (`SpecSyncPair`), the accessors (by type
  name or section id) and `spec_document_set_put`. `spec_sync_report`
  compares every pair element by element and value by value, checks the
  summaries and inverses across two documents and lists pending and
  unmarkable values (`SpecSyncReport` with `SpecSyncFinding`,
  `SpecSyncPlace`, `SpecSyncCode`, `SpecSyncResolution`, `SpecSyncHolder`,
  the counts by code and by resolution, `documentFindings`, `notStarted`,
  `notStartedPairs`); `spec_rename_id` renames an id in every document at
  once (`SpecRenameChange`, `SpecRenameError`). `spec_derive_fields`
  (`spec_derive_fields.h` / `.c`) applies the link fixes in their recorded
  write order in three steps, plain or as marks, in place or as a dry run
  (`SpecDeriveResult`, `SpecDeriveChange`; the checker reads the document as
  it is written, as in the reference). `spec_backfill` (`spec_backfill.h` /
  `.c`) carries the accepted Phase 3 end state into the Blueprint with a
  revision entry (`SpecBackfillResult`, `SpecBackfillChange`,
  `SpecBackfillLeft`, `SpecBackfillError`: `setHasMarks`, `noBlueprint`;
  `spec_backfill_bump`); `spec_prefill` (`spec_prefill.h` / `.c`) starts a
  Phase 3 document from the Blueprint (`SpecPrefillResult`,
  `SpecPrefillError`: `noBlueprint`, `unknownRoot`).
  `spec_link_validator_subtree` reads a `@SameAs` copy's values. The
  conformance runner replays `document_set_cases.json` (with DSC4: the real
  model gives 132 pairs, `D00SolutionBlueprint` the Blueprint root),
  `derive_cases.json`, `prefill_cases.json` and `backfill_cases.json`
  (`tests/conformance_document_set.h`; 4277 → 4513 checks);
  `tests/spec_document_set_test.c`, `tests/spec_derive_fields_test.c` and
  `tests/spec_prefill_backfill_test.c` hold the accessors, refusals, typed
  results, loading files, the dry runs and the revision entry.

- **Section automation, first part** (`tom_specs_model_rules.md` §9.7): the
  typed link readers (`spec_model_links.h` / `.c`: `SpecSync` with its
  `SpecListRelation`s, `SpecSummaryOf`, `SpecDerivation`, `SpecInverseOf`,
  `SpecExtractsLinks`, `SpecSameAs`, read with
  `spec_annotations_synced_with`, `_summary_of`, `_derived_from`,
  `_extracts_links`, `_same_as` over a class's or a field's annotations;
  `FormFieldSpec` carries the qualifiers `derived_from` / `inverse_of` /
  `summary_of`; `spec_class_is_code_specs_projection`; a string → string
  argument keeps the meta's order as `SpecStringPairs`). The place and filter
  grammar (`spec_place.h` / `.c`): `SpecPlace`, `SpecPlaceFilter` with `|`
  alternatives, `SpecPlaceResolution`, `SpecPlaceError` with the
  `SPEC_PLACE_PROBLEM_*` and `SPEC_PLACE_KIND_*` strings,
  `spec_same_as_bindings`, `spec_section_positions`. The typed inline marks:
  `som_typed_reading` / `som_is_typed_field`, the typed parsers and the
  instance tier read a typed value, a reference or the `@OneOf` discriminator
  under review as its old value; a marked headline is a review value under
  `SPEC_HEADLINE_FIELD` (listed, part of the revision, decided), and a
  comment or question block in a headline is refused. `countOf` reads its
  targets as `SpecPlaceFilter`s (`X.f=a|b`). The validator's eleven link codes
  (`derivedLookupMiss` … `linkValuePending`, `unmarkable`;
  `spec_validation_code_index`), `spec_validation_errors_push` and
  `spec_derived_numbers`. The link checks (`spec_links_validator.h` / `.c`):
  `spec_validate_links`, `SpecLinkValidator` with its value readers and the
  `SpecLinkFix` each finding carries (an `addRow`'s values and a derived
  list's tuple places in their write order), `spec_expand_pattern`,
  `spec_resolve_place_at`, `spec_resolve_link_place`, `spec_link_ids`,
  `spec_link_field_of`. The conformance runner replays
  `link_reader_cases.json` (with LR1–LR4 and CO1–CO2),
  `link_validation_cases.json` and the `typedCases` of
  `inline_mark_cases.json` / `change_mark_cases.json`
  (`tests/conformance_links.h`; 3996 → 4277 checks);
  `tests/spec_place_test.c` and `tests/spec_links_validator_test.c` hold the
  errors, defaults, meta order, fixes, derived numbers and the headline field.
  Findings, messages, fixes and derived numbers agree with the Go and Rust
  runtimes on all 23 link-validation cases, reviewed and proposed.

- **The merge back** (SOM §11.10, stripped renditions): `spec_document_merge.h`
  / `.c`. `spec_merge_stripped_value` merges the edited text of one value
  onto its original, every piece of the strip put back where the edit left
  its neighbours, after an edited run (`placed`, for an author to check), or
  refused as a conflict (`crossesBoundary`, `sentenceRemoved`,
  `stripTextEdited`, `unplaceable`, `notation`, `annotations`;
  `SpecStripValueMerge`, `SpecStripMergePlaced`, `SpecStripMergeConflict`,
  `spec_strip_merge_label`). `spec_strip_merge` merges an edited readable
  rendition onto its document: the switches from the readable header (or
  given beside it, and then agreeing with it), a stale original merged three
  ways from the original at the export (given, or loaded from the header's
  commit; `spec_strip_merge_git_show_file`), structural edits refused
  (`SpecStripMergeRefusal`), the merged document checked to strip back to the
  edited text and to add no finding (`changedBothSides`, `notStrippedBack`,
  `newFinding`); `SpecStripMergeResult` with its report and
  `spec_strip_merge_result_exit_code`. `spec_annotation_issues_text` lists a
  value's malformed review annotations. The conformance runner reads
  `strip_merge_cases.json` (`valueCases`, `documentCases`);
  `tests/spec_document_merge_test.c` holds the merge of values beyond ASCII to
  the TypeScript reference and reads a base from git.

- **The strip of a document** (SOM §11.10, stripped renditions):
  `spec_document_strip` strips every value of a document (content, form
  fields, stored headlines) into a copy and, given a model, applies the
  emptying rule (`kept`), removes the list items left empty
  (`removed_items`), numbers the appendix through the rendition and writes the
  readable rendition with its *Notes* after `<!-- readable-appendix -->`,
  checked to read back and to add no instance, schema or notation finding
  (`SpecStripResult`, `SpecStripValueRef`, `SpecStrippedValue`,
  `SpecStripKept`, `SpecStripFinding`, the report). The readable header
  (`SpecReadableHeader`, `SpecReadableSource`,
  `spec_readable_header_format` / `_parse`) follows the docspec line; the
  Markdown parser and the DocSpecs validator skip it and stop at the appendix
  marker, and the parse result carries it as `readable_header`.
  `spec_markdown_export_root_with_options` writes sections deeper than level
  six as styled-div headings (`<div class="heading7" …>`, the title
  HTML-escaped) and a value line shaped like one escaped; the parser reads
  both back. `spec_review_annotations_stripped` is the strip with `drop:
  [comments]`, headlines included. The conformance runner reads
  `strip_cases.json`'s `headerCases` and `documentCases` and the reading-view
  cases of `markdown_import_cases.json` with the readable header and the
  styled-div headings; `tests/spec_document_strip_test.c` covers the
  styled-div export, the header and the appendix over a model nine sections
  deep.

- **The strip of a value** (SOM §11.10, stripped renditions): `spec_document_strip.h`
  / `.c` with `spec_strip_notation_text` (comments first, then the notation
  from the outside in, then the whitespace the removals leave; a value with
  an error finding is refused unchanged), `SpecStripOptions` and
  `spec_strip_options_from_names` (`drop`, `unmark`, `appendix`, `all`, the
  usage errors), `SpecStripTextResult` with its pieces (UTF-16 offsets),
  appendix entries, per-kind counts and `marks_dropped`,
  `SPEC_STRIP_KIND_NAMES` / `SPEC_STRIP_NOTATION_KINDS`, and
  `spec_count_annotations_text` beside `spec_strip_annotations_text`. The
  conformance runner reads `strip_cases.json`'s `cases` and `usageCases`.

- **Rejected blocks kept for review** (SOM §11.7, DocSpecs RN-11): the parse
  result carries `kept_content`, and an apply that accepts rejections
  (`spec_document_apply_markdown_result` with `allow_rejections`, which
  `spec_document_from_markdown` uses) keeps each rejected block as a
  `::: {.rejected reason=… line=… label=…}` div in the text of the section it
  stood in, else its parent, at its place: an unknown section (nested unknown
  sections in order), a row naming no field (with `field` when it is one edit
  from a declared field), a field given twice (with `field` and `kept`, the
  form holding the kept value), a table without its delimiter row, a records
  div or row that does not read, an unclosed records fence (escaped), text
  before the root heading, a child heading under a value leaf. The validators
  report each kept block as `rejectedBlock`. The conformance runner runs the
  `readingView` cases of `markdown_apply_cases.json`.

- **The Markdown emitter writes the reading view's tables** (SOM §11.4,
  §11.5), as Dart and TypeScript do: a form's cell values as
  `| TomSpecField | Value |` tables between `Field:` paragraphs, a list of
  single-form items as a `::: {.records}` table (with `Title` when any item
  has a stored headline), a list of references as a `::: {.refs}` line, a
  section of single-form children as one `| Section | TomSpecField | Value |`
  table, and an anchor after every heading's id comment (`<a id="ID"></a>`,
  qualified below a list item or a `@SameAs` copy, SOM §11.2). A value that is
  no table cell (`multiParagraph`, several paragraphs, a block, `\|`, `<!--`)
  stays a `Field:` paragraph; a wrapped one-paragraph value is one cell
  (rule 13); a reference id of a `refersTo` field is written as a link to its
  section (`[ID](#ID)`, or `[ID](<root id>.tomspecs.md#ID)` in another
  document). The export equals `expected.tables.md`; the conformance runner's
  emitted layout is `tables`, and it reads `expectTables` in
  `answer_cases.json` and `codespecs_gate_cases.json`.

- **The DocSpecs validator reads the reading view's forms** (SOM §14, the
  DocSpecs specification's *List Bodies* and *Styled-div headings*), the C
  port of the Dart and TypeScript validators. It walks parsed and virtual
  sections:
  - form tables give a form's fields beside `Field:` paragraphs, a field's
    findings point at its row, and a field given twice keeps the first
    (`malformedBlock`), a row naming no field is `unknownField`;
  - a list container's `refs` line or `records` table becomes virtual items
    that count towards `min-count` / `max-count`, its body counts as empty
    (`max-text-length: 0`), and a records table is read against the item
    type's own form;
  - section tables rebuild child sections and list items at their rows
    (`unknownSection` for a cell naming no child);
  - `<div class="heading<N>">` lines with N >= 7 are headings of level N, a
    lower level is content, and a heading's own anchor (its id or the
    qualified form) is no part of its title.
  Two new rules, `DOCSPECS_RULE_MALFORMED_BLOCK` and
  `DOCSPECS_RULE_UNKNOWN_FIELD` (`DOCSPECS_ALL_RULES` holds 24). The
  pattern-check subset gains groups, alternation, `(?:...)`, `{n}` / `{n,}` /
  `{n,m}` and the `\d` / `\w` / `\s` classes (a pattern such as
  `^(Yes|No)$` matched nothing before). The conformance runner runs every
  `readingView` case of `docspecs_cases.json`.

- **The Markdown parser reads the reading view's table layout** (SOM §11.4,
  §11.5), the C port of the Dart and TypeScript parsers: form tables
  `| TomSpecField | Value |` (between `Field:` paragraphs, a code span holding
  `\|`, a reference field's links read as their texts, the prose around a
  table as the preamble, a slot marker before a form table), records tables in
  a `::: {.records}` div (an `Id` column, a `Title` column or none, `<br>`
  titles), reference lines in a `::: {.refs}` div, section tables
  `| Section | TomSpecField | Value |` rebuilding child forms and list items,
  and heading anchors equal to the section id or to its qualified form (SOM
  §11.2) removed from the title. Two new rejection reasons,
  `SPEC_MARKDOWN_REJECT_UNKNOWN_FIELD` (`unknownField`) and
  `SPEC_MARKDOWN_REJECT_MALFORMED_BLOCK` (`malformedBlock`): a table without
  its delimiter row or with a row of another cell count, a field given twice
  (in either layout; the first value is kept), a malformed `refs` / `records`
  div. The `Field:` layout reads as before. The emitter escapes a value line
  shaped like a layout table header with one space, and the parser removes it.
  The conformance runner runs the reading view's import cases (all but the
  readable header's and the styled-div headings') and lands
  `expected.tables.md` into the document `expected.tomspecs.md` lands.

- **The reading notation's scanner** (DocSpecs specification, Reading
  Notation RN-1 to RN-13), the C port of Dart's `spec_notation.dart`:
  `spec_notation.h` / `.c` with `spec_scan_notation`, `SpecNotationScan`,
  `SpecNotationElement` (byte and UTF-16 offsets, nesting),
  `SpecNotationFinding`, `SpecNotationFindingCode`, `spec_notation_severity`
  and `SPEC_REGISTERED_NOTATION_KINDS`, and the corpus forms
  (`spec_notation_scan_elements_json`, `spec_notation_scan_findings_json`).
  The DocSpecs validator reports its nine findings as rules (`unclosedDiv`,
  `strayClosingFence`, `unclosedSpan`, `divWithoutKind`, `unknownKind`,
  `markAcrossNotation`, `annotationInsideDiv`, `divInsideAnnotation`,
  `rejectedBlock`), one value per section's own body, and with the new
  `tom_specs` mode (`docspecs_validator_new_with`) one per form field's value;
  `validate_spec_document` validates in that mode, as Dart does. The
  conformance runner reads both tables of `notation_cases.json`.
- **`multiParagraph` in the form-field meta**: `SomFormFieldMeta.multi_paragraph`
  (and `FormFieldSpec.multi_paragraph`) is read from the meta's
  `multiParagraph` key and written by the bridge; the generated `tom_som_c_v0`
  meta tree carries it. `som_meta_node_diff` compares a form field's `code`
  and `multiParagraph` flags (`tests/spec_meta_diff_test.c`).

- **Section order and unique id paths in the DocSpecs validator** (SOM §14,
  the DocSpecs specification's Validation Rules 3 and 5): two new rules,
  `sectionOutOfOrder` (the root's children follow `document: sections:`; a
  slot declared `position: any`, new on the schema's document sections, stands
  anywhere, and any other `position` is refused at load) and `duplicateIdPath`
  (a section whose id repeats an earlier sibling's; the same id under two
  parents is valid). The conformance corpus covers both.

- SOM documents are named `*.tomspecs.yaml` / `*.tomspecs.md`: the YAML encoder's
  header line names `*.tomspecs.yaml`, and the impact walk discovers
  `*.tomspecs.yaml` documents in a spec root's `phase*` folders.
- `spec_impact_walk.h` / `.c`: the impact walk of the `tom_specs` change mode —
  `spec_impact_walk`, `spec_impact_level`, `spec_impact_document_files`,
  `spec_impact_walk_markdown`, with `spec_impact_walk_to_json` /
  `spec_impact_level_to_json` and a `*_free` for every result
  (`impact_walk_cases.json`). The routing verdict is shared with the extractor
  as the public `spec_codespecs_class_routing` / `spec_codespecs_field_routing`.
- `SPEC_VALIDATION_ALL_CODES` (`SPEC_VALIDATION_ALL_CODES_COUNT`): every
  `SPEC_VALIDATION_CODE_*` define, in declaration order — the enumerable
  vocabulary Dart has from its enum, as `DOCSPECS_ALL_RULES` is for the §14
  rules. `tests/spec_validation_all_codes_test.c` reads the defines and fails
  when a code is missing from the list.
- `markdown` is a standard emitter (`SPEC_STANDARD_EMITTERS`: `openapi`, `jsonschema`,
  `icu`, `asyncapi`, `markdown`): a generation unit may name it, and the
  validator no longer reports it as unknown. It is the IR's Markdown rendering
  (`tomspecs :ir-emit --standard markdown`, DocSpecs `irspecs-md/1.0`).
- Public, as TS exports them; each header states who owns the result:
  `spec_serialization_order_order_key` (TS `orderKey`; a `free()`-able array),
  `spec_yaml_write_header`, `spec_yaml_key`, `spec_yaml_review_scalar`
  (`write_header` / `review_scalar` were `static`),
  `spec_markdown_code_spec_of` / `spec_markdown_units_of` (were the `static`
  `md_code_spec_of` / `md_units_of`), `docspecs_document_all_sections` (TS
  `allSections`; a `free()`-able array of borrowed sections), and the
  borrowing reflection lookups `spec_reflection_roots`, `_classes`,
  `_class_named`, `_fields_of`, `_annotations_of`, `_field_annotations`.
- `SpecModel.classes_in_order`: the classes in the meta-data's order, which
  `spec_reflection_classes` returns (TS and Dart `classes`); `classes` stays
  sorted by name for lookup.
- `tests/public_helpers_test.c` (37 checks) covers the above.
- Typed values follow the canonical TypeScript reading (tspubnondart20): `som_parse_int` / `som_parse_double` / `som_parse_num` trim the text and refuse NaN, Infinity, hex, digit separators and literals overflowing to infinity (`1e400`); `som_format_double` lays out 1e3 as `1000.0`.
- `som_list_add_content_with_id(list, content, section_id, out_item_path, err)`: the
  explicit-id form of `som_list_add_content`, as TS `addContent(content, sectionId)`.
- `som_list_add_with_id` on a list without a `@SectionIdPattern` ignores the id
  and appends plainly, as TS and Dart do; it used to store it.

## 1.12.0

- `spec_review_merge_documents`: the question proposing a guest reviewer offers three answers —
  (a) yes, from now on (recommended), (b) yes, the next round only, (c) no
  (SOM §11.9.9), as in the eight other runtimes and the review-merge corpus.
- Moves in lockstep with `tom_specs_model` 1.12.0 (an entity's datasource,
  schema and tenancy in `DAENT-IDEN`; `TDIP` routed to dataAccess as well).

## 1.11.0

- The generation units carry the standard emitters they ship
  (`SpecGenerationUnit.emitters`, `SPEC_STANDARD_EMITTERS`), and validation
  phase 8 reports `unitEmitterUnknown` for an emitter that is none of
  `openapi`, `jsonschema`, `icu`, `asyncapi`, as in `tom_som_dart_runtime`
  1.11.0.

## 1.10.0

- The generation-unit register reader and the CodeSpecs extract's default
  units, as in `tom_som_dart_runtime` 1.10.0: an entry with no stored `units`
  carries every unit whose mappings hold its area.
- Moves with `tom_specs_model` 1.10.0 (no model change). Additive.

## 1.9.0

- Moves with `tom_specs_model` 1.9.0 (the generation-unit register and
  `RevisionEntry.changeId`).
- The `units` member of every section (SOM §11.2), beside `codeSpec`: the
  generation units that take the section where that differs from its area's
  default. `spec_document_units`, `spec_document_set_units` (empty clears),
  `spec_document_units_paths`; `som_node_units` / `som_node_set_units`. The
  heading comment carries it after `codeSpec` (`units="a,b"`), the YAML node a
  `units:` key after `codeSpec:`, the snapshot a `units` key after
  `codeSpecs`; Markdown apply, list moves, prefix purge, assembly and review
  merge carry it as they carry `codeSpec`.
- Validation phase 8 (generation units): `unknownUnit`, `unitsUnrouted`,
  `duplicateUnitId`, `unitBuildsNothing`, `unitAreaMalformed`. The register is
  recognised by `@NoArtifact(generation)` with the form field `unitId` (a
  mapping by `area`), never by class name.
- CodeSpecs extract entries carry `units`, the nearest stored units at the
  entry's section or above: `units: [..]` after `routingNote` in the YAML, a
  `- units:` line after the routed-by line in the Markdown, each only when
  set; the reader reads it back. `formatVersion` stays 3.
- The `codeSpec` heading key is read as its pattern reads it: a quote that is
  never closed is a bare value, and an occurrence with no value is passed over
  (both used to give no value).
- The snapshot JSON writes the comma after `codeSpecs` when a key follows it.

## 1.8.1

- No change of structure: the chain moves with `tom_som_dart_runtime` 1.8.1
  (the Dart-only process-check library `spec_checks.dart`). This runtime is
  unchanged.

## 1.8.0

- The YAML encoder decides plain scalars by an explicit rule (SOM §12.5), a
  port of the Dart reference: `spec_yaml_is_plain_scalar` (public) is the decision, and a non-text
  value is written plain exactly when it holds — no more re-parse with this
  port's own lenient YAML reader, which let through plain scalars standard YAML
  rejects (`a: b`, a leading backtick, a space followed by `#`). The rule: no control character
  (tested on decoded UTF-8 code points), no space at either end, no leading
  indicator (`-` only alone or before a space), no `---` / `...` start, no
  a colon followed by a space or a space followed by `#`, no trailing `:`, no YAML 1.1 boolean word or sexagesimal
  number, and a core-schema null/bool/number only in its canonical print
  (`true`, `false`, integers up to 15 digits but not `-0`, fractions up to 15
  significant digits without trailing zero, exponent or a value below
  0.000001, not `-0.0`). Every runtime now writes the same bytes; the corpus
  case "plain scalars follow the YAML 1.2 rule" pins it.
- Question and team-answer change times (SOM §11.9.2, §11.9.10), a port of
  the Dart reference: a question header may carry its time,
  `**❓ <ID> (<time>) — <topic>:**` (a parenthesis without a change time is a
  malformed header), and `**Answer (<time>):**` is the team answer with its
  time. Listings report `changed_at` (header) and the new
  `answer_changed_at` on questions, written to JSON as `changedAt` /
  `answerChangedAt` when set. `spec_format_question_block` takes a
  `changed_at`; `spec_review_annotations_insert_question`,
  `_insert_question_after_comment` and `_set_answer` take an `at` and write the
  time (from `at` or the clock); reopening writes `**Answer:**` without one.
  New `spec_review_team_answer_times` (and `_free`); merging carries a copy's
  team-answer time into the member's individual answer.

## 1.7.4

- Change times (SOM §11.9.10), a port of the Dart reference: comment headers,
  attribution tokens and individual answers carry the time of their last
  change next to the author (`(Alexis, 2026-11-07T14:05+01:00)`,
  `{@alice 2026-11-07T14:05+01:00}`,
  `**Answer (alice, 2026-11-07T14:05+01:00):**`). The writes record it from
  `at` or the new clock of `SpecReviewAnnotations` (`SpecReviewClock`,
  `spec_review_annotations_make_with_clock`); `set_marked` keeps the token of
  a mark it writes again unchanged. `changed_at` on `SpecReviewAnnotation`,
  `SpecMarkEntry`, `SpecIndividualAnswer`, `SpecReviewPiece` and
  `SpecReviewMark`; `spec_review_merge_*` carries a copy's times over. New:
  `spec_review_normalize_time`, `spec_review_is_time`,
  `spec_review_system_time`, `spec_review_format_attribution_token`.

- **Changed signatures:** an `at` argument (`NULL`: the clock) on
  `spec_review_annotations_insert_comment`, `_edit_comment`,
  `_set_member_answer`, `_comment_change` and `_edit_mark_comment`;
  `spec_review_annotations_set_marked` and `_mark_against` take `author` and
  `at`, return `int` and write the `SpecMarkedChange` into an `out` argument,
  refused (0, `*err` filled, nothing changed) for an author that is not a
  member id or an `at` that is not a time; `spec_format_comment_block` takes
  `changed_at` and `spec_review_set_individual_answer_text` a change time.

- Edge spaces after punctuation (SOM §11.9.3), a port of the Dart reference:
  whitespace written inside a change mark beside the text a decision keeps is
  kept as one space after `.,;:!?)]}` and before a word or `(` / `[`, so
  accepting `sentence.{++ Next sentence.++}` gives `sentence. Next sentence.`
  rather than `sentence.Next sentence.`. A mark written without it stays
  joined.

## 1.7.3

- No change. The chain moves with `tom_specs_model` 1.7.3, whose shipped
  tests are corrected.

## 1.7.2

- Comments on changes (SOM §11.9.3), a port of the Dart reference: a comment
  mark that starts with a quote of the change before it
  (`{~~ 30 ~> 15 ~~}{>> [~~ 30 ~> 15 ~~] why? <<}`) is that change's
  comment. `spec_review_annotations_list_marks` reports `quoted_change`
  (`SpecQuotedChange`), `comment_id` and `change_id` on `SpecMarkEntry`;
  deciding the change leaves the comment with the outcome in its quote;
  accept all / reject all leave change comments and remove all removes them;
  `spec_review_annotations_set_marked` keeps them. New:
  `spec_review_annotations_comment_change`,
  `spec_review_annotations_edit_mark_comment`, `spec_decide_all_marks_text`.
  A malformed quote is an `annotationMalformed` finding.

## 1.6.2 – 1.7.1

- Team reviews (SOM §11.9.8), a port of the TypeScript reference: the
  annotation listing reads attribution tokens after marks (`authors` and
  `votes`, `SpecMarkVote`, on `SpecReviewAnnotation` and `SpecMarkEntry`; the
  token goes with its mark on every decision), individual answers (`answers`,
  `SpecIndividualAnswer`; the question's text ends before them), conflict
  blocks (`SPEC_REVIEW_ANNOTATION_CONFLICT`, `SpecConflictAlternative`,
  `spec_review_annotation_decision_letter`; `paragraphs` marks them) and
  `open:` answers and decisions (`spec_review_annotation_is_unresolved`).
  The counts add `unresolved_questions`, `conflicts` and `open_conflicts`.
  `spec_review_annotations_set_member_answer` writes a member's individual
  answer by the grouping rules. `spec_review_annotations_validate` reports the
  team findings. The `*_to_team_json` forms give the members the team cases
  pin. New: `spec_review_format_conflict_block`, `spec_review_is_member_id`.
  `spec_extract_answers` skips conflict blocks. Conformance:
  `team_annotation_cases.json`.

- **Changed signature:** `spec_review_annotations_remove_all_annotations(r,
  out, err)` now returns `int` and takes a `SpecReviewAnnotationError`. It
  applies every decided conflict (`SpecMarkReport.conflicts`, `has_conflicts`,
  `SpecConflictOutcome`) and is refused — 0, nothing changed — while one is
  open, unresolved or malformed.

- Merging reviewed copies (SOM §11.9.9), a new module `spec_review_merge`
  ported from the TypeScript reference: `spec_review_merge_documents` merges a
  `SpecDocument` (by model path, list items by section id; added items,
  structural conflicts and the draft revision entry included) and
  `spec_review_merge_markdown` a plain annotated Markdown string (by heading
  path), both with a `SpecReviewMergeReport`
  (`spec_review_merge_report_to_json`, `spec_review_merge_report_free`). A copy
  that does not fit the base is refused (`SpecReviewMergeError`).
  Conformance: `review_merge_cases.json`.

- Listing a value's paragraphs (SOM §11.9.1, annot8), a port of the Dart
  reference: `spec_review_annotations_paragraphs(r, path, field, out, err)`
  fills a `SpecParagraphList` of `SpecParagraph` (`index`, `start_line`,
  `end_line`, `text`, and the `annotation` kind when the paragraph opens an
  annotation block; `spec_paragraph_to_json`, `spec_paragraph_list_free`).
  The index is exactly what `after_paragraph` of the inserts takes; a value
  the document does not hold is refused. Conformance: the `paragraphs` op of
  `annotation_cases.json`.

- Question options (SOM §11.9.2, annot7), in `spec_review_annotations`, a
  port of the Dart reference: a listed question carries its options
  (`SpecQuestionOption`: `letter`, `text` with continuation lines joined,
  `bold`; `spec_question_option_to_json`) and its `recommended` letter (the
  bold option, else the option that says "recommended", else the letter of a
  `*Recommendation:*` line); `spec_review_annotation_answer_letter` reads the
  `(b)` / `**(b)**` an answer starts with. The question JSON gains `options`,
  `recommended` and `answerLetter`. `SpecQuestionDraft.recommended` makes
  `spec_format_question_block` write that option bold, `- **(b)** …`.

- Extracting answers for a step folder (SOM §11.9.7, annot6), a new module
  `spec_answers` ported from the Dart reference: `spec_extract_answers(model,
  doc, label, path, ...)` fills a `SpecAnswerExtract` (`label`, `qualifier`,
  `SpecAnswerEntry` entries with kind, id, section-id chain and rendition line,
  in rendition order; `spec_answer_extract_counts`,
  `spec_answer_extract_to_json`, `spec_answer_extract_free`), and
  `spec_render_answers(extracts, len, options)` writes the `answers.md` text
  (`SpecAnswerRenderOptions`: `include_open`, `include_marks`, `title`). The
  conformance harness runs `answer_cases.json`. Guide:
  `doc/review_annotations.md`, "Extracting answers for a step folder".

- Writing changes as inline marks (SOM §11.9.3, annot5), in
  `spec_review_annotations`, a port of the Dart reference:
  `spec_mark_change_text(old, new)` diffs by line, then by word, merging
  changes at most two words apart, so accepting all marks gives `new` and
  rejecting all gives `old`; words are never split and code is never marked.
  It returns a `SpecMarkedChange` (`text`, `exact`;
  `spec_marked_change_free`, `spec_marked_change_to_json`).
  `spec_review_annotations_set_marked` (a second edit updates its mark) and
  `spec_review_annotations_mark_against` (against an earlier version) apply it
  to a value. The conformance harness runs `change_mark_cases.json`. Guide:
  `doc/review_annotations.md`, "Writing changes as marks".

- Inline-mark review (SOM §11.9.3, annot4), in `spec_review_annotations`, a
  port of the Dart reference: `spec_review_annotations_revision` (FNV-1a
  64-bit, 16 hex digits), `spec_review_annotations_list_marks`
  (`SpecMarkEntryList` of `SpecMarkEntry`, ids `M-<n>`,
  `spec_mark_entry_to_json`), `spec_review_annotations_decide_marks`
  (`SpecMarkDecisionItem` array, refused on a stale revision or an unknown
  id), `spec_review_annotations_accept_all_marks` / `_reject_all_marks`
  (optional path), `spec_review_annotations_remove_all_annotations`, and the
  text-level `spec_apply_inline_marks_text`. New enum `SpecMarkDecision`
  (`spec_mark_decision_name`, `spec_mark_decision_parse`); every operation
  fills a `SpecMarkReport` of `SpecMarkOutcome`s and `SpecMarkIssue`s
  (`unclosed`, `nested`, `noArrow`; `spec_mark_report_to_json`,
  `spec_mark_report_free`). Accepting or rejecting a mark (also
  `spec_review_annotations_apply_mark`) now follows the full whitespace rules:
  tabs count as spaces, `]` and `}` join the punctuation set, and a mark that
  was a whole line takes its line with it. The conformance harness runs
  `inline_mark_cases.json`. Guide: `doc/review_annotations.md`, "Reviewing
  inline marks".

- Review annotations (SOM §11.9, annot2). New module `spec_review_annotations`
  (`include/spec_review_annotations.h`, in the umbrella header), a port of the
  Dart `spec_review_annotations.dart`: `SpecReviewAnnotations`
  (`spec_review_annotations_make`) lists comment blocks, question blocks and
  CriticMarkup inline marks in document order
  (`spec_review_annotations_list` → `SpecReviewAnnotationList` of
  `SpecReviewAnnotation`, `spec_review_annotation_to_json`), counts them
  (`SpecReviewAnnotationCounts`), hands out comment ids
  (`next_comment_id`, `assign_comment_ids`), inserts comments and questions
  (`insert_comment`, `insert_question`, `insert_question_after_comment`, with
  `SpecQuestionDraft`), answers and edits them (`set_answer`, `edit_comment`),
  removes them (`resolve`), accepts or rejects marks (`apply_mark`) and strips
  a copy (`stripped`, `spec_strip_annotations_text`). Enums
  `SpecReviewAnnotationKind` and `SpecMarkKind`; a missing comment, question,
  paragraph or mark fills a `SpecReviewAnnotationError` and changes nothing.
  Positions are 0-based line numbers within a value. Three new validation
  codes after `multipleReferences`: `SPEC_VALIDATION_CODE_ANNOTATION_MISPLACED`
  (`"annotationMisplaced"`), `SPEC_VALIDATION_CODE_ANNOTATION_MALFORMED`
  (`"annotationMalformed"`) and `SPEC_VALIDATION_CODE_DUPLICATE_ANNOTATION_ID`
  (`"duplicateAnnotationId"`), reported by `validate_document` as its last
  group (`spec_review_annotations_validate`), stable-sorted by path. The
  conformance harness runs `annotation_cases.json`; the four new validation
  cases pin the codes. Guide: `doc/review_annotations.md`.

- Single-reference check (uamtc17). `FormFieldSpec` gains `multiple` (int, read from the meta's `formFields[].multiple`, absent = 0). New validation code
  `SPEC_VALIDATION_CODE_MULTIPLE_REFERENCES` (`"multipleReferences"`), after `missingRequiredField`. In the
  reference phase of `validate_document`, a `refersTo` field not marked
  `multiple` whose value splits (on `,`, trimmed, empty parts dropped) into
  more than one id reports one `multipleReferences` at the form path, before
  the registry-scope test; every id is still resolved, so dangling ones still
  report `danglingReference`. Pinned by the `multipleReferencesInSingleField`
  and `everyDanglingIdOfAList` validation cases.

- Required form fields (uamtc16). New validation code `SPEC_VALIDATION_CODE_MISSING_REQUIRED_FIELD`
  (`"missingRequiredField"`), after `derivedValueMismatch`. In the form phase
  of `validate_document`, every form path that resolves to a form reports, in
  declared order, each model field marked `required` whose stored value is
  absent or empty after trimming, at the form path. It runs on every form the
  document holds (class-level `content` forms and member forms, in list items
  or not). Pinned by the `requiredFieldsFilled`,
  `missingRequiredFieldInListItemForms` and `missingRequiredFieldInMemberForm`
  validation cases and the extended `unknownFormField` case; the conformance
  model's class count is now 15 (`RequiredEntry`).

- Derived values (uamtc10). `FormFieldSpec` gains `product_of` (a
  `SomStrList`, read from the meta's `formFields[].productOf`) and `rank_of`
  (owned string or NULL, from `rankOf`), both freed with the model.
  `validate_document` gains phase 7, after the count check: a `productOf`
  field must hold the product of its operands (`name` of the same form or
  `FORMSID.name` of the sibling form; an enum operand counts as its 1-based
  position), held to the precision the value is written in; a `rankOf` field
  must rank the instances of its form 1 to n, each once, highest score first.
  Either is reported as `SPEC_VALIDATION_CODE_DERIVED_VALUE_MISMATCH`
  (`"derivedValueMismatch"`) at the form path; the phase's findings are
  stable-sorted by path. Such fields are no longer reported as
  `valueTypeMismatch`. A `countOf` target written `./X` (or `./X.f=v`) now
  counts only the entries beneath the section holding the form. Pinned by the
  `derivedValuesMatch`, `productMismatch`, `rankOutOfOrder`, `rankDuplicate`
  and `scopedCountMismatch` validation cases.

- Exact markdown round trip (SOM §11.2, §11.3, §11.6, §11.7, §12.4). In a
  heading's body region the emitter writes a slot marker
  `<!-- slot: <rel> -->` (rel relative to the owner, `.` for the owner itself)
  before text that would otherwise bind elsewhere — text after anything
  already written, text or a form preamble that is not the region's default
  target (first content slot; else the `content` form; else the first form),
  and a form whose labels another form of the region shares — and the parser
  (`finalize_body_slots`) routes the text after a marker to that slot, joining
  repeated targets with a blank line; a marker naming no slot stays text. In a
  region with any form every label-shaped text line carries one escape space,
  which import strips. A headline's line breaks are written as `<br>` in the
  heading and read back as `\n`. Blank lines inside a value are no longer
  collapsed: neither `prepare_value` nor the YAML encoder applies the
  `\n{3,}`→`\n\n` normalisation (`spec_yaml_dedup_empty_lines` stays as a
  helper). Pinned by the regenerated corpus (the new `Mixed` class at
  `Demo.mixed`, the new marker import case) and `rt.emptyLineDedup`, which
  now asserts the blank lines are kept.

- `spec_document_has_values_under` answers from a lazily built prefix index —
  every key of the content, form, list, headline and codeSpec stores plus
  every prefix of one that ends right before a `/` or a `-` — instead of
  scanning every stored key per call. The index is built on the first query,
  dropped by every mutator and freed by `spec_document_free`; answers are
  unchanged. The markdown emitter, the validator and the query engine ask once
  per model node, so rendering a large document is no longer quadratic.
  `SpecDocument` gains an opaque `value_index` member. Pinned by the new
  `tests/value_index_test.c` (VI-1 agreement with a full scan after every
  mutator, VI-2 complexity guard).

## 1.6.1

- Code fields (SOM §11.4 rule 8): a form field whose meta carries `code: true`
  (`FormFieldSpec.code`, `SomFormFieldMeta.code`, set by the bridge and by the
  generated C facade meta) is written as an inline code span when its value is
  on one line — delimited by one backtick more than the longest run inside it,
  padded with a space when the value begins or ends with a backtick or a
  space — and the markdown import unwraps the span again, on both the
  id-bearing form path (`finalize_form`) and the transparent form-slot path
  (`finalize_body_slots`). A value written without a span is kept as written;
  a multi-line value keeps the plain rendering. Pinned by the regenerated
  corpus (`expected.md`, the new `Demo.details.pattern` and
  `Card.content.selector` fields, and the new `markdown_import_cases.json`
  cases).

## 1.5.0

- Released in lockstep with `tom_specs_model` 1.5.0. Two changes break a caller: the YAML decode's `review` is null when the file has no `review:` key (check for null where it was read as a map), and the model renames two section ids (see `tom_specs_model` 1.5.0).

- The CodeSpecs gate record carries Stage B's gap lines: an `insufficient` entry may hold `gaps:`, each a `CodeSpecsGateGap` with `sectionId`, `required` and `carrier` (`<section-id>.<field>`) and its `codespecs_prompt.md` §6.3 `line`. The reader refuses gaps on any other verdict, an unknown key in a gap, an empty field and a malformed carrier; the writer puts `gaps:` after `resolution`. Additive, so `formatVersion` stays 1. Pinned by new `codespecs_record_cases.json` cases.
- Markdown import stores a pattern-list item's heading id even when it equals the positional pattern default (`UCE-USER-1`), so the id survives a later move or insert and a document's `.md` imports to the same memory as its `.yaml` (SOM §11.5). A pattern-less list's `<member>-<n>` id stays positional. Pinned by the regenerated corpus (`state.json`, `expected.docspecs.yaml`) and each v0 package's Meridian import test.
- `CodeSpecsExtractor` refuses a root that is a generation projection (D13, `CGP`) with a `CodeSpecsExtractError` naming the root, instead of answering every area with an empty extract (`codespecs_prompt.md` §5). New `spec_model_is_generation_input` answers that from the root class's `@CodeSpecsProjection` marker, never from a type name. Pinned by two new `codespecs_extract_cases.json` root cases.
- DocSpecs findings carry their document path (SOM §14): `spec_markdown_export_root_with_map` / `spec_document_to_markdown_with_map` return a `SpecMarkdownRendition` (markdown identical to the plain export, plus a 1-based heading line → document path map; `spec_markdown_rendition_path_at_line`, `spec_markdown_rendition_free`), and the new `validate_spec_document` (`spec_schema_validation.h`) renders, validates and fills each violation's `path`; conformance replays `docspecs_path_cases.json`.
- A typed field (`int` / `double` / `num` / `bool`, nullable too) holding non-empty text its type cannot read (SOM §9): `spec_editor_set_value` / `spec_editor_set_form_value` refuse such a string (return 0 with `*err`), `spec_editor_value` / `spec_editor_form_value` now return 0 with `*err` on such stored text instead of answering SOM_VALUE_NONE, and `validate_document` reports the new `valueTypeMismatch` (`SPEC_VALIDATION_CODE_VALUE_TYPE_MISMATCH`) for a scalar leaf and for a non-enum, non-`countOf` form field; new helpers `som_scalar_base` / `som_typed_text_readable`.
- `encode_yaml`: a document with no values encodes as `document:` + `<root key>: {}` (indented two spaces), keeping the root key (the file's only record of its document root), never `document: {}`; decode still accepts `document: {}` (SOM §12.3 rule 4).
- Query engine (`section_id_of`): a list item (`listItemComplex` / `listItemScalar`) is known by its own effective section id — stored id, else the list's `@SectionIdPattern` with its 1-based position, else `<member>-<position>` — for `sectionIdExact` / `sectionIdPrefix` and the projected `sectionId`; other nodes keep the model `@SectionId` (llm_and_d4rt_tools.md §6).
- `decode_yaml`: `SpecYamlContents.review` is NULL when the file has no `review:` key and an (owned, possibly empty) YAML_MAP when it has one (a bare `review:` included), so a document without a review pass round-trips without gaining `review: {}` (SOM §12.1).
- Markdown import (`finalize_body_slots`): prose under a heading whose owner has no content slot but has form slots (a class-level `@Form` on `content`) is that form's preamble (SOM §11.6) — bound to the `content` form slot, else the first, with a label-shaped line's escape space stripped — instead of landing on the owner's own path (kindMismatch).
- `spec_codespecs_area_catalog_from_json` now returns `int` and takes a `char **err`: a slice/step row without a numeric `number`/`slice` or an area without a non-empty `code`/`part` fails with a message naming the row (as Dart does) instead of reading 0 / empty.
- Review-pass scalars are typed by the YAML 1.2 core schema (SOM §12.5):
  `0o` / `0x` ints, `.inf` / `-.inf` / `.nan`, an empty value as null, and a
  decimal integer beyond 64 bits as a float rather than saturated; floats are
  written in canonical form (`3.0`, `1e+300`, `.nan`), a whole float at or
  above 2^53 with its shortest digits.

## 1.4.1

- No change of its own: released in lockstep with `tom_specs_model` 1.4.1.

## 1.4.0

- Moving a list item (vsctsa44). `spec_document_move_list_item` moves the
  item at a path to an index of its own list or, given `to_list`, of another
  list of the same element class. A path is a position, the section id is the
  identity: every affected list is renumbered to `<list>-1..n` (seq = n, an
  emptied list dropped), every store key at or under an old item path —
  content, forms, headlines, codeSpecs, item ids, list keys and items, seq
  keys — is re-keyed to the new path, and an anonymous item whose positional
  id changes stores its old one (the moved item is not pinned when it crosses
  lists). Refusals leave the document unchanged and fill a
  `SpecListMoveError` — `SPEC_LIST_MOVE_ARGUMENT` (not a live item, not a
  model list, another element class, a stored id not fitting the
  destination's `@SectionIdPattern`), `SPEC_LIST_MOVE_COLLISION` (the stored
  id is taken in the destination) or `SPEC_LIST_MOVE_RANGE`. The result,
  `SpecListItemMove` (`path`, `renamed_from`/`renamed_to`,
  `pinned_paths`/`pinned_ids`, released with `spec_list_item_move_free`),
  feeds `spec_yaml_rekey_review`, which returns a review map re-keyed the
  same way, and `spec_rekey_path`. The conformance runner checks every case
  of `list_move_cases.json` (`listMove[...]`).

- Stated counts (vsctsa43). `FormFieldSpec.count_of` (a `SomStrList`, read
  from the meta's `formFields[].countOf`; empty when absent, freed with the
  model) names the entries a form field's value counts — `X` for every list
  item whose element class carries `@SectionId(X)`, `X.f=v` for those whose
  own form holds `v` in form field `f`. `validate_document` gains phase 6,
  after the reference check: a non-empty value that is not a whole number, or
  not the summed count, is reported as `SPEC_VALIDATION_CODE_COUNT_MISMATCH`
  (`"countMismatch"`) at the form path, with the Dart reference's messages;
  a field with any target outside the document's registry scope is skipped.
  The conformance runner checks the `countMatches` / `countMismatch`
  validation cases.

- Assembling one document from fragments written in parallel
  (`spec_document_assembly.h`). `spec_document_assemble` takes an ordered
  array of `SpecAssemblyFragment` (borrowed `name` + `document`) and fills a
  `SpecDocumentAssembly` — the assembled `document` (owned) or, when any place
  is written by two or more fragments, no document and every
  `SpecAssemblyOverlap` (`store`, `path`, `field` for forms, `fragments` in the
  given order; `spec_assembly_overlap_message` renders the Dart reference's
  message). Content, headlines and codeSpecs overlap per path, forms per
  (path, field) — two fragments may fill different fields of one form — and
  lists per list path. Overlaps come in store order content, forms, lists,
  headlines, codeSpecs, then path order. Released with
  `spec_document_assembly_free`. The conformance runner checks every case of
  `assembly_cases.json` (`assembly[...]`).

- CodeSpecs: the Stage-A gate (`codespecs_prompt.md` §4, A1–A5) as one
  `CodeSpecsGate` (`spec_codespecs_gate.h`). `spec_codespecs_gate_make`
  borrows a model, document, catalogue, optional DocSpecs schema and optional
  root type; `spec_codespecs_gate_run` fills a `CodeSpecsGateReport` — one
  `CodeSpecsGateCheckResult` per check (`ran`, `not_run_reason`, the
  `CodeSpecsGateFinding`s with `code` / `location` / `message`), the
  extraction run's `extracts` when A3 passed, `passed`, findings in check
  order — released with `spec_codespecs_gate_report_free`. Every check runs;
  a check that cannot run (no schema, no gate tables, no extraction run) is
  reported not run, with the Dart reference's reason, and fails the gate. A1
  renders the document to Markdown and validates it with the DocSpecs
  validator; A2 is `validate_document`; A3 collects every unrouted class of the
  routing walk (or the root-resolution error) before extracting; A4 checks the
  catalogue's required marker arguments against the extracts; A5 checks its
  carriers against the model. The area catalogue reads the optional `gate`
  block: `CodeSpecsFieldRef` (`spec_codespecs_field_ref_source`),
  `CodeSpecsRequiredArgument` (with optional `resolves_to` / `when` +
  `when_equals`), `CodeSpecsCarrier`, and `CodeSpecsAreaCatalog`'s
  `required_arguments`, `carriers` and `has_gate_tables`, all released by
  `spec_codespecs_area_catalog_free`. The conformance runner checks every case
  of `codespecs_gate_cases.json` (`codespecsGate[...]`).

- CodeSpecs: reading Phase-4 output back (`spec_codespecs_records.h`).
  `spec_codespecs_extract_from_yaml` parses a `<CE-CODE>.extract.yaml` — the
  inverse of `spec_codespecs_extract_to_yaml`, byte-identical on the round
  trip — refusing an unknown `formatVersion`, a missing `area` / `area.code`,
  a wrongly typed key and a `document.entryCount` that disagrees with the
  entries; the read extract owns its area (new `CodeSpecsExtract.owned_area`,
  released by `spec_codespecs_extract_free`; `spec_codespecs_area_free` frees a
  standalone area). The Stage-B gate record: `CodeSpecsGateVerdict` (word /
  parse), `CodeSpecsGateEntry`, and `CodeSpecsGateRecord` built
  (`spec_codespecs_gate_record_make`) or read
  (`spec_codespecs_gate_record_from_yaml`) only in the checked shape, with
  `verdict_for`, `check_against` (a catalogue's active areas), `with_verdict`
  and the byte-stable `to_yaml`. `CodeSpecsExtractSet` reads an ordered list of
  `CodeSpecsRecordFile` name/text pairs
  (`spec_codespecs_extract_set_from_files`) or a directory
  (`spec_codespecs_extract_set_from_directory`) and scopes it by the gate
  record — in scope iff `sufficient`, excluded areas kept visible as
  `CodeSpecsExcludedArea` — with `by_area`, `entries_for_section` and
  `entries_at_path`. Failures fill a `CodeSpecsRecordError` whose message is
  the Dart reference's. `spec_codespecs_yaml_string` exposes the extract's
  string escaper. The conformance runner checks every case of
  `codespecs_record_cases.json` (`codespecsRecords.*`).
- CodeSpecs: the area catalogue carries the `codespecs_mapping.md` §4.4.6
  authoring-step table. `CodeSpecsStep` (`number`, `title`, `slice`,
  `placed_by`, `area_codes`) and `CodeSpecsAreaCatalog.steps` / `steps_len`,
  read from the catalogue's `steps` array — absent in an older catalogue,
  which loads with no steps — and released by
  `spec_codespecs_area_catalog_free`. `spec_codespecs_catalog_step_numbered`
  returns the step with a number or NULL; `spec_codespecs_catalog_steps_for`
  returns an area's steps in its `authoring_steps` order as an owned array of
  borrowed pointers, skipping numbers the catalogue does not carry. The
  conformance runner recomputes `stepCases` from `codespecs_extract_cases.json`
  (including the legacy catalogue with `steps` removed) and compares it with
  the committed table (`codespecs.stepCases`).
- DocSpecs: `docspecs_replace_section_body` replaces the own body of the one
  section (any level) whose id is given and keeps every other byte; it
  refuses an id naming no section or several (listing their lines), a body
  with a heading outside a fence, and a body that leaves a fence open. The
  conformance runner checks the shared `docspecs_replace_cases.json` table
  (`docspecsReplace[...]`).
- YAML codec: the `review:` pass is written back. `encode_yaml_with_review`
  encodes with a review value (NULL: no pass, exactly `encode_yaml`) and
  appends it through `spec_yaml_write_review_pass` — entries sorted by path
  (JSON-quoted keys), fields sorted by name, `review: {}` when empty; null,
  booleans, numbers and identifier-like strings plain, any other string as a
  self-verified block scalar, lists as JSON flow. `decode_yaml` now types the
  review pass's plain scalars as a YAML core-schema reader does (new
  `YAML_BOOL` / `YAML_NULL` / `YAML_FLOAT` kinds, a `plain` flag on
  `YamlValue`), so decode followed by encode is byte-identical;
  `yaml_value_from_json` builds a review in code. `spec_yaml_stale_review_paths`
  lists the review paths that no longer resolve (unknown to the model, or
  through a removed list item). The conformance runner checks the shared
  `yaml_review_cases.json` table (`yamlReview[...]`).
- Markdown codec: a member's heading id and its transparency are read from its
  meta node (`sectionId`, then `classSectionId`), no longer by looking up the
  node's class name. A wrapper section (`TextSection`, …) carries its owner's
  class name, so the lookup returned the owner's id: the text rendered under a
  heading the DocSpecs schema rejects (the owner nested in itself). It is now
  transparent (SOM §11.6) and its text goes into the owner's body.
- Validator: content stored on a wrapper section (a `section` member that
  resolves to no class) is accepted, as the YAML codec writes it there; it was
  reported as `kindMismatch`.
- Both were found authoring a real Solution Blueprint, where such sections
  could not be written in any form that passed every tier. A new corpus case
  (`Notes.remarks`) pins them in all nine runtimes.
- Markdown import: `spec_document_apply_markdown_result` applies a parse result
  as a full overwrite of the roots it covers (SOM §11.7) — values under each
  root prefix are removed, then the parsed content, forms, lists (seq, items
  and stored ids), headlines and codeSpecs are written; other roots are kept.
  A result with rejections is refused, leaving the document unchanged, unless
  rejections are allowed. `spec_document_from_markdown` does parse + apply in
  one call and returns the document with the parse report
  (`SpecMarkdownImport`, freed with `spec_markdown_import_free`). The
  conformance runner checks the shared `markdown_apply_cases.json` table
  (`mdApply[...]`), and `md.land.memory` now lands through the one-call import.

## 1.3.3

- Markdown export (SOM §11.4 rule 2): consecutive `@Form` field groups are now
  separated by one blank line, also after a multi-line value, so a markdown
  viewer renders each `FieldName: value` group as its own paragraph and a
  markdown list ending a value no longer swallows the next `Field:` line as a
  lazy continuation. Parse and the DocSpecs validator accept the layout with
  or without the separator; values round-trip unchanged. Exported `*.md` files
  gain blank lines inside form blocks — nothing else about the format moves.

## 1.0.0

- Generic TomSpecs object-model runtime for C: section-path grammar, meta-data
  model loader, reflection/resolution, sparse document, validator, the typed
  store boundary (`spec_typed_values`), the generic meta-driven editing API
  (`spec_editor`), and the YAML/Markdown codecs, plus a hand-rolled JSON
  reader/encoder and a small C utility module (growable buffer / list /
  byte-sorted map).
- Zero external dependencies (C standard library only); validated against the
  shared language-agnostic conformance corpus.
- Packaged with a `Makefile` that builds a static (`.a`) and a shared (`.so`)
  library, emits a `pkg-config` file (`tom_som_c_runtime.pc`) whose `Version`
  tracks the model version, and provides `make install` and `make dist`
  (source tarball) targets.
- The version tracks the TomSpecs model version; the runtime is hand-authored
  and its `Makefile` `VERSION` is realigned by
  `tom_specs_clitool/bin/generate_som.dart`.
