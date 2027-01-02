# Changelog

## Unreleased

- `section_extract(model, doc, path, set=...)` takes the release's document
  set: an id the section's own document holds no entry of is looked up in the
  other documents of the set, in the set's name order with the Blueprint's
  document last, passing over the document identical to `doc`; the first
  that holds it gives the entry. Each document that gives entries becomes a
  `SpecExtractFragment` (`name`, `root_type`, `document` with only those
  entries kept, `referenced`) in `SpecSectionExtract.fragments`, in the set's
  name order; `external` lists only the ids no document holds. Without `set`
  the extract is as before. `extract_body_documents(text)` splits an
  extract's text at each line that is `---` alone (the first part always,
  later parts when not blank); the dependency check reads the body drift from
  the first part, the interface's own fragment. Both exported, with
  `SpecExtractFragment`. The conformance runner replays the new tier
  `section_extract_cases.json` and the dep_check case
  `depBodyDrift-none-with-a-fragment-of-another-document`;
  `tests/spec_section_extract_test.py` covers the set lookup and the split
  (tom_specs rcyfin2).
- The document codec's YAML reading is `read_yaml_text` (exported): the load
  `decode` uses (PyYAML, the YAML 1.2 core schema; an empty text reads as
  `{}`). Text it cannot read — a line of a mapping without a key, text left
  after the top-level node — raises `SpecYamlSyntaxError` (a
  `SpecYamlFormatException`, exported) naming the 1-based line (PyYAML's
  context mark when set, else its problem mark) as
  `line <n> cannot be read: <why>: <text>`; `decode` raised PyYAML's own error
  before, which named no line in the runtime's terms. No YAML reading path of
  the runtime reads such text as a shorter document.
  `tests/yaml_reader_test.py` pins YR-1..5 of the TypeScript runtime's
  `tests/yaml_test.ts`; the conformance runner replays the new tier
  `yaml_reader_cases.json` (tom_specs yamlstrict1).
- The candidates sync (`plan_candidates_sync`) reads what blocks a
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

- The candidates sync, as the Dart and TypeScript runtimes have it, in
  `tom_som_runtime.release.spec_candidates_sync`: `plan_candidates_sync` over
  the Solution Blueprint with its model, the product's releases
  (`SpecRelease`; the released ones count, those in work for their scope) and
  a todo snapshot (`SpecDepTodo`; options `quest`, `product`,
  `blueprint_source`), answering a `SpecCandidatesSyncPlan`
  (`candidates-sync-plan/1.0`) with `is_empty`; `candidates_sync_id_stem`,
  `candidates_file_of` and the constants. The runner
  `tests/candidates_sync_case_runner.py` replays `candidates_sync_cases.json`;
  its log equals the Dart reference (tom_specs 14_rcy4c).
- The dependency update, as the Dart and TypeScript runtimes have it, in
  `tom_som_runtime.release.spec_dep_update`: `plan_dependency_update` and
  `apply_dependency_update` over a `SpecRelease` and a todo snapshot
  (`SpecDepTodo`; options `owner_quest`, `prm_source`, `interface_bodies`,
  `provider_releases`, `phase_dates`), answering a `SpecDepUpdateResult`
  with its `SpecDepUpdatePlan` (`dependency-update-plan/1.0`) and `write_to`;
  `SpecDepUpdateRefusal`, `SpecDepProposalKind`, `dep_update_id_stem` and the
  constants. `spec_planning_writes` with the dependency changes' media type
  and the planning places moved there from the round end, which uses it. The
  runner `tests/dep_update_case_runner.py` replays `dep_update_cases.json`;
  its log equals the Dart reference (tom_specs 14_rcy4b).
- The dependency double check, as the Dart and TypeScript runtimes have it,
  in `tom_som_runtime.release.spec_dep_check`: `check_dependencies` over a
  `SpecRelease` and a todo snapshot (`SpecDepTodo`, `SpecDepTodoProcess`;
  options `other_releases`, `excused_entries`, `gate`, `prm_file`,
  `integration_at`), answering a `SpecDepCheckResult` of
  `SpecDepCheckFinding`s with a `SpecDepCheckCode`; `phase_after_gate`. The
  runner `tests/dep_check_case_runner.py` replays `dep_check_cases.json`; its
  log equals the Dart reference (tom_specs 14_rcy4).
- The document-level release tools (`tom_specs_release_cycles.md`), as the
  Dart and TypeScript runtimes have them, in `tom_som_runtime.release`:
  `compare_spec_versions` and `spec_diff` (the semantic diff of two document
  sets by document path, `spec_diff_markdown`); `merge_three_way` and
  `split_into_fragments` on the review merge engine; `round_end` (the round
  change report, `change-report/1.0` with its embedded YAML section, then the
  release change marks removed), `base_to_release_report`, `section_history`
  and `release_report`; `take_in` (marks naming qualified items, the overlap
  with an impact set); `create_release_folder`, `impact_set` (with its size
  measure), `apply_change_set_ops`; `replay`, `owe_replay`,
  `owed_replay_states`; `sync_check` and the shared-section helpers;
  `consolidate` and `release_minor_line`; `major_baseline` and the
  clarification merge; `release_view_features`, `release_view`,
  `release_notes`, `spec_trace`; `spec_criteria`. `release_registry_ids`
  answers its groups in declared order. Runners for the sixteen corpus
  tables (`diff`, `three_way_merge`, `round_end`, `section_history`,
  `take_in`, `release_folder`, `impact_set`, `release_report`, `change_set`,
  `replay`, `sync_check`, `consolidate`, `major_baseline`, `clarification`,
  `release_views`, `defect_criteria`); each Python log equals the Dart
  reference (tom_specs 14_rcy3).
- The bundled schemas gain `todo` 1.4 and `dependency-change` 1.4 (the todo
  id pattern written without a regex lookahead), and the model names
  dependency-change 1.4 for a release's dependency changes (tom_specs
  14_rcy2a). The bundle is written by
  `tom_som_conformance/tool/bundle_embedded_schemas.dart`.

## 1.31.1

- Embedded sections, the SOM side (SOM §11.3 rule 7, SOM §12.3 rule 8), as
  the Dart and TypeScript runtimes have it: `SpecDocument.embedded` /
  `set_embedded` / `embedded_entry` read, write canonically and address an
  embedded member (the content node is the YAML list or mapping itself);
  `write_embedded_yaml` / `embedded_yaml_lines` write a value canonically
  (keys in the schema's order, block style, quoting only where YAML needs
  it); `SpecEmbeddedBinding` (`SpecDocument.embedded_binding`, set by
  `from_yaml` when the tree holds an embedded member) checks every write of
  an embedded member or refuses it (`SpecEmbeddedException`);
  `embedded_canonical_text` keeps a carried-over value canonical (rename,
  strip, merges). The YAML codec writes and reads the member as YAML
  structure (`encode` / `decode` take `schemas=`), the Markdown codec as its
  section's one fenced `yaml` block. `validate_document(model, doc,
  schemas=...)` checks the embedded members as phase 11 against the schema
  found by `$id` and version (`SpecValidationError.line`, `is_warning` for
  `embeddedComments`).
- The published `change-report`, `dependency-change` and `todo` schemas are
  bundled (`spec_bundled_schemas.py`, `SPEC_BUNDLED_JSON_SCHEMAS`), resolved
  after the override folders; `SpecSchemaView` is the schema view the
  canonical writing orders keys by.
- The heading change ids of a release (SOM §11.2 `changes`):
  `SpecDocument.changes` / `set_changes` / `changes_paths`, the Markdown
  heading key `changes="…"`, the YAML list `changes:`, and `changesMalformed`
  in `validate_document`.
- The release document `PRM` and its checks (`tom_specs_model_rules.md`
  §2.7): the new package `tom_som_runtime.release` with
  `spec_change_items.py`, `spec_release.py` (`SpecRelease.read`) and
  `spec_release_checks.py` (`release_checks`, `release_line_findings`,
  `release_registry_ids`).
- Release change marks (SOM §11.9.3, §11.9.5): the change-item token
  `{#CHI-ITEM-3}` after an insert, delete or substitute mark and its
  attribution token is read, listed (`release_change`, `change_items`),
  validated (`changeTokenWithoutMark`, `changeTokenMalformed`,
  `changeItemInvalid`) and never decided in a review (`SpecMarkSkip`, an
  explicit decision refused); `change_mark_text`,
  `accept_release_changes_text`, `reject_release_changes_text`,
  `release_clean_text`, `has_release_change_marks`, `format_change_token`,
  `change_token_problem`. The write path `release/spec_change_marks.py`
  (`SpecChangeWriter`, `SpecChangeContext`, `spec_change_mode`,
  `spec_release_of_prm`, `SpecChangeRefusal`) is taken by `SpecEditor`
  (`changes=`, now with `move_list_item`), `SpecReviewAnnotations`
  (`change_writer=`: `set_marked`, `mark_against`, and an accepted proposal
  in `decide_marks`, `accept_all_marks` and `remove_all_annotations` written
  as a release change mark), `derive_fields`, `backfill`, `prefill`,
  `rename_id` and `SpecStripMerge.merge` (`changes=`). A document holding
  release change marks validates in phases 1–10 as the release has it.
- The conformance runner replays every case of `embedded_cases.json`,
  `release_check_cases.json`, `release_mark_cases.json` and
  `change_write_cases.json` (`tests/embedded_case_runner.py`,
  `tests/release_case_runner.py`, `tests/change_mark_case_runner.py`); their
  logs `golden/<area>/python.log` (`embedded`, `release`, `release_marks`,
  `change_write`) are byte-equal to `dart.log`.

- A set rendition's pair note for an element the other document lacks reads
  `Held only here, not in <ROOT>` (SOM §11.11; tom_specs specauthz3).
- The document set's `crossReferenceDangling`, as the Dart runtime has it: a
  reference field whose registry the document's own roots do not reach (so its
  instance tier passes the value over) is resolved against the declarations
  of every document of the set, ids and headlines alike, and a value no
  document declares is reported where it stands; a place a pair gives the
  document alone (`detailOnly`) is left to it (tom_specs uamdep100_34).

- Embedded YAML sections in DocSpecs (DocSpecs specification, *Embedded
  YAML*; SOM §11.3 rule 7): a section type with `format: yaml` takes a
  `content:` block (`media-type`, `schema`, `shape`, `item-key`;
  `DocSpecsSectionType.content`, refused without `format: yaml`), and the
  validator checks its one fenced `yaml` block under the seven new rules
  `embeddedMissing`, `embeddedParse`, `embeddedSchema`,
  `embeddedDuplicateKey`, `embeddedSchemaNotFound`,
  `embeddedSchemaUnsupported` and the warning `embeddedComments`
  (`DocSpecsViolation.is_warning`). `DocSpecsValidator` takes the resolver
  of the JSON Schemas (`schemas=`).
- New `spec_embedded` (the block finder, the YAML 1.2 core-schema reading
  with node lines by JSON Pointer, the shape, item-key and schema checks)
  and `spec_json_schema` (`SpecSchemaResolver`: override folders, paths,
  `file:` URIs, `$id` lookup, the bundled copies; `SpecJsonSchemaChecker`:
  the keywords the bundled schemas use, unsupported ones reported).

## 1.27.0

- A `lookup` derivation with `newest` (`SpecDerivation.newest`, read from the
  annotation and written in its canonical JSON after `map`) reads the
  matching row holding the highest version, whatever the list order (a tie:
  the later row); several matching rows are then no `derivedLookupMiss`, only
  none is. The link validator lists the places such a lookup derives in
  `history_places` (`<path>#<field>`).
- New `spec_compare_versions(a, b)`: two version strings split at `.`, `-` and
  `+`, numeric parts compared as numbers, others as text; a prefix is the
  lower and an empty value is lower than any other. Pinned by the corpus's
  `newestVersion` derive and validation cases.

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
  bridge copies it, the meta diff compares it); `SpecEditor.set_form_value`
  refuses a non-empty value for a deprecated field with a message naming the
  field, the path and the reason, and writes nothing (clearing stays allowed);
  `deprecated_field_findings` lists the filled ones, in path order and then field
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

- `som_write_stamp(generated, document_version, keep_stamp=False)`: the
  model version a write stamps a document with (SOM §4.2), as the Dart
  runtime; the conformance runner asserts the editability corpus'
  `writeStamp` / `keepWriteStamp` columns (writestamp1).

## 1.13.8

- No change of its own: released with the TomSpecs set at 1.13.8
  (`somWriteStamp` in the Dart, TypeScript and JavaScript runtimes).

## 1.13.7

- `backfill` derives its Phase 3 copies on the run's date, as the Dart
  runtime does (sauvoc11).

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

- **Set renditions** (sauvoc1a), as in the Dart runtime: `render_spec_document_set` renders
  the documents of a set (member: file, document, root) in two passes — the
  first collects each rendition's anchors (`spec_rendition_anchors`), the second writes
  every link into another document only when that document is in the set
  and has the anchor, else its text stays plain. The Markdown writer takes
  the anchors as `link_targets`, and the strip passes them to the readable
  rendition. The conformance runner replays `set_rendition_cases.json`.

- The Markdown codec and the DocSpecs validator read a form or section table
  whose field column is headed `DocSpecsField` (any case) as well as
  `TomSpecField`; the writer keeps writing `TomSpecField` (05c_rdv2).

- The conformance runner validates a `docspecs_cases.json` case flagged
  `tomSpecs` with the DocSpecs validator in TomSpecs mode, and takes the
  rule coverage from that table alone (rvclose1).

- **Derived rows store generated ids; single-reference inverses; required
  gaps; markdown item numbering** (uamsau8, as in the Dart runtime): a row
  `derive_fields` adds to a list with a section-id pattern stores the list's
  generated id (dated `at`, else today) instead of taking a positional one,
  and each required form field of it no source gives is listed in
  `unresolved` as `missingRequiredField`. An `inverseOf` end is written back
  only when its field is multiple or still empty (a single reference naming
  another id keeps it; `inverseMissing` stays reported). `backfill` passes its
  run date to the closing `derive_fields`; `prefill` takes `date`. The
  Markdown reader takes a stored id shaped like a position as the next item,
  carrying the id.

- **Backfill and deriveFields keep to their scope and lose nothing**
  (uamsau7, as in the Dart runtime): `scope` and `baseline` on deriveFields;
  with unbacked rows not proposed an unbacked id stays in the value and is
  reported (`derivedValueUnbacked`) unless a row of the baseline gave it; a
  `@SameAs` copy is filled, never overwritten (`sameAsMismatch` reports the
  difference); a product is written with the precision of its factors
  (0.7 × 3 = 2.1); backfill scopes its derivation to its pairs and path and
  keeps the newest revision entry's author when none is named.

- **A Blueprint link row is matched to its converse by type first**
  (uamsau6, as in the Dart runtime): a leftover Blueprint row whose converse
  end in the Phase 3 document holds a row of its own type is that converse
  (`sharedLinkRowConverse`, judged against the same-type rows), not a row of
  another type at this end; only then the second-row and neither-end
  findings, else any converse.

- **Link rows compared across the documents** (uamsau4, as in the Dart
  runtime): four new `SpecSyncCode` values after `sharedElementMayBeAdded` —
  `sharedLinkRowDiffers`, `sharedLinkRowMissing`,
  `sharedLinkRowOnlyInBlueprint`, `sharedLinkRowConverse`. A list carrying
  `@ExtractsLinks` is no longer compared inside a pair: `sync_report` and
  `backfill` compare its rows by the element they name, across the pairs of
  each Phase 3 document (`SpecSetCheck.compare_link_rows`, after the pairs and
  before the cross checks), a row held at the other end (its converse) judged
  against the Phase 3 row's proposed text. `collect` leaves such lists and
  their items out (derived lists now leave their items out too) unless
  `with_link_rows=True`, which `prefill` passes. `backfill` applies the row
  findings first (converses and second rows removed, row type and text
  written, rows held only at the other end added with every value the Phase 3
  row holds) and runs `derive_fields` with the new
  `propose_unbacked_rows=False`, which makes a derived reference list follow
  its rows instead of proposing rows for it.

- **Unbacked derived ids and per-item derived-list findings** (uamsau3, as
  in the Dart runtime): a reference list derived by `@DerivedFrom.rows` whose
  stored value names registry ids no source row gives is reported as the new
  `derivedValueUnbacked` (not `derivedValueMismatch`); the value is left as it
  is and `derive_fields` proposes one step-1 source row per id (the id in the
  first `take` place that refers to the registry, the `where` filter's field
  set to its first value). A list derived with `map` is checked item by item:
  `derivedItemMissing` at the list once per row whose item it lacks,
  `derivedItemUnbacked` at each item no row gives, in place of the one
  whole-list `derivedValueMismatch`. `derive_fields` repeats step 1's
  additions (not its removals) up to four more rounds until nothing changes,
  so the other end of a proposed symmetric row is added in the same run.

- **Extracted links resolve a requirement number** (`@ExtractsLinks`, as in
  the Dart runtime): a text may name an entry by the number its headline
  starts with (`FR-74` for the entry whose headline is `FR-74 — Item
  sharing`), not only by its id; a word shaped like the registry's numbers
  that no entry carries is a `danglingReference`.

- **`backfill` and `derive_fields` end with every list numbered
  positionally** (`<list>-1 … <list>-n`, the counter at n), as in the Dart and
  TypeScript runtimes, so the result is the document its YAML reads back as; a
  `@SameAs` copy's lists take their holder's order, and
  `SpecDeriveResult.renamed` maps the old item paths to the new
  (`spec_list_order.py`, internal). The conformance runner checks the backfill
  intents `positional` and `copyInHolderOrder`.

- **The link checks join `validate_document`** (SOM §9), as in the Dart and
  TypeScript runtimes: `validate_document` runs `validate_links` as its phases
  9 (derivations) and 10 (summaries, extracted links, inverse ends, `@SameAs`
  copies) after phase 8, the two reported together as `validate_links` returns
  them (sorted by path, then by code), before the review-annotation findings.
  `validate_links` stays callable on its own. `sync_report`'s
  `document_findings` and `prefill`'s `findings` call `validate_document`
  alone, so no link finding is reported twice; a document whose values break a
  link annotation now fails `validate_document`, and with it every check built
  on it.
- The conformance runner compares `link_validation_cases.json`'s
  `documentErrors` (`instanceErrors` is gone from the table) and checks that
  it ends with `errors`, then the document's review-annotation findings; the
  derive cases' `findingsAfter` is `validate_document` alone.

- **The rendition's navigation and generated parts** (SOM §11.2, §11.11,
  §11.12), the third part of section automation, as Dart, TypeScript and
  JavaScript have them: below a list item or a `@SameAs` copy a heading's
  anchor is qualified (`<A>/…/<id>`); a markable heading is followed by its
  `linked` marker (`Also in`, `Summary of`, `Summarised in`, `Derived from`,
  `Extracted from`, `Copy of`, `Copied to`), a summary row's `Id` cell links
  the detail element it names, and the requirement views open their sections
  with a generated table in a `derived` block
  (`spec_document_markdown_linked.py`, `spec_document_markdown_generated.py`).
  `SpecDocumentMarkdown` takes the keyword options `linked_markers` and
  `generated_parts` (default true); a stripped rendition dropping or
  unmarking `linked` / `derived` turns them off. The parser removes the marker
  and the generated block, and an empty value under a generated block is no
  missing value. The conformance runner replays `link_rendition_cases.json`
  and the schema tier over the real model's renditions with and without them
  (`uam_requirements_cut.json`; 2233 -> 2409 checks);
  `spec_document_markdown_linked_test.py` (34 checks) and
  `spec_document_markdown_generated_test.py` (27) are new. `parity_gate.sh`
  over `python_runtime` sends all eight section-automation mutations red.

- **Section automation, second part** (`tom_specs_model_rules.md` §9.7), the
  port of the Dart runtime as TypeScript and JavaScript have it: the document
  set (`spec_document_set.py`: `SpecDocumentSet` — one document per root,
  built from documents, fragments (`from_fragments`) or files (`load`),
  refused with `SpecDocumentSetError` / `SpecDocumentSetRefusal`; its anchor
  pairs `SpecSyncPair`), `sync_report` (`SpecSyncReport` of `SpecSyncFinding`s
  with their `SpecSyncPlace` sides, `SpecSyncCode`, `SpecSyncResolution`,
  `SpecSyncHolder`, the counts per code and resolution, the pairs not started)
  and `rename_id` (`SpecRenameChange`, `SpecRenameError`); `derive_fields`
  (`spec_derive_fields.py`: the derived places of one document written plain
  or as marks from the `SpecLinkFix`es, `SpecDeriveChange`,
  `SpecDeriveResult`); `prefill` (`spec_prefill.py`: a Phase 3 document
  started from the Blueprint, `SpecPrefillResult`, `SpecPrefillError`) and
  `backfill` (`spec_backfill.py`: the accepted Phase 3 end state carried into
  the Blueprint with a revision entry, `SpecBackfillChange`,
  `SpecBackfillLeft`, `SpecBackfillResult`, `SpecBackfillError`). The
  conformance runner replays `document_set_cases.json`, `derive_cases.json`,
  `prefill_cases.json` and `backfill_cases.json` (1997 -> 2233 checks);
  `spec_document_set_test.py` (60 checks), `spec_derive_fields_test.py` (19)
  and `spec_prefill_backfill_test.py` (43) are new.

- **Section automation, first part** (`tom_specs_model_rules.md` §9.7), the
  port of the Dart runtime as TypeScript and JavaScript have it: the typed
  link readers in `spec_model.py` (`SpecSync` with `SpecListRelation`,
  `SpecSummaryOf`, `SpecDerivation`, `SpecInverseOf`, `SpecExtractsLinks`,
  `SpecSameAs`; `synced_with`, `summary_of`, `derived_from`,
  `extracts_links`, `same_as` on classes and fields; the form-field
  qualifiers `derived_from`, `inverse_of`, `summary_of`;
  `SpecClass.is_code_specs_projection`); the place and filter grammar
  (`spec_place.py`: `SpecPlace`, `SpecPlaceResolution`, `SpecPlaceFilter`
  with `|` alternatives, `SpecPlaceProblem`, `SpecPlaceException`,
  `spec_same_as_bindings`, `spec_section_positions`), which `countOf` now
  reads too; `validate_links` (`spec_links_validator.py`: derived copies,
  rows, lookups and lists, inverses named back, ids named in a text with
  their rows, summaries against their details, `@SameAs` copies against their
  holders, pending changes read with every mark rejected) with eleven new
  `SpecValidationCode`s and the fixes `deriveFields` will read
  (`SpecLinkFix`); `spec_derived_numbers` (the values `countOf`, `productOf`
  and `rankOf` give). Typed values and references holding inline marks read
  as their old value until decided (`som_typed_reading`, `som_is_typed_field`;
  the parsers, the instance tier and the `@OneOf` discriminator, SOM
  §11.9.3), and a headline takes inline marks under the reserved field
  `K_SPEC_HEADLINE_FIELD` (never a comment or question block). The
  conformance runner replays `link_reader_cases.json`,
  `link_validation_cases.json` and the `typedCases` of
  `inline_mark_cases.json` / `change_mark_cases.json` (1776 -> 1997 checks);
  `spec_place_test.py` (59 checks) and `spec_links_validator_test.py` (32
  checks: the fixes, `read_proposed`, the derived numbers, the typed reading,
  the headline field) are new.

- **The merge back** (SOM §11.10), as Dart, TypeScript, C, JavaScript, C++
  and Java have it: `merge_stripped_value(original, stripped, edited, pieces)`
  merges the edited text of one value onto its original, each piece the
  strip removed put back where the edit left its neighbours, after an edited
  run (`SpecStripMergePlaced`, for an author to check) or refused as a
  conflict (`SpecStripMergeConflict`: `crossesBoundary`, `sentenceRemoved`,
  `stripTextEdited`, `unplaceable`, `notation`, `annotations`,
  `changedBothSides`, `notStrippedBack`, `newFinding`), into a
  `SpecStripValueMerge`. `SpecStripMerge.merge(original, edited, *, model,
  schema=None, root_type=None, options=None, current_revision=None,
  base=None, load_base=None, file_stem=None, document_files=None)` merges a
  whole edited `.readable.md`: the readable header names the switches, a
  stale original (`current_revision`) merges three ways from the original at
  the export (`base`, or `load_base`; `SpecStripMerge.git_show_file` reads it
  from git with `subprocess`, refusing a commit that starts with `-`),
  structural edits are refused (`SpecStripMergeRefusal`), a wrapped
  one-paragraph value read back on one line is no edit (SOM §11.4 rule 13),
  and the merged document must change only the merged values, strip back to
  the edited text and add no finding (`SpecStripMergeResult` with `merged`,
  `ok`, `report` and `exit_code`; `SpecStripMergedValue`;
  `spec_strip_merge_label`). Offsets count UTF-16 code units, as the strip's.
  `annotation_issues_text` lists a value's malformed review annotations. The
  conformance runner reads `strip_merge_cases.json` (`valueCases`,
  `documentCases`; 1731 -> 1776 checks); `spec_document_merge_test.py` is new
  (112 checks: the merge over the strip corpus, text beyond ASCII and the base
  read from a scratch git repository).

- **The strip of a document** (SOM §11.10): `SpecDocumentStrip.strip(document,
  options, *, model=None, schema=None, root_type=None, file_stem=None,
  document_files=None, source=None)` strips every value — content, form-field
  values and stored headlines — into a copy. Given a model (and, optionally,
  its DocSpecs schema, the root type, the file names references link to and a
  `SpecReadableSource`) it applies the emptying rule (a value whose strip
  would add an instance or schema finding is stripped with
  `SpecStripOptions.keeping` instead, or left as it was: `SpecStripKept`),
  removes the list items left with nothing (`removed_items`), numbers the
  appendix through the rendition (each `SpecAppendixEntry` with its `value`, a
  `SpecStripValueRef`), renders the readable rendition with the appendix
  *Notes* after `<!-- readable-appendix -->` (links back under
  `appendix_references`) and checks that it reads back and adds no finding
  (`SpecStripFinding`). `SpecStripResult` carries the stripped document, the
  changed values (`SpecStrippedValue`), the counts, `readable_header`,
  `readable`, `ok` and `report`. `SpecReviewAnnotations.stripped()` is the
  strip with `drop: [comments]`, headlines included; a value whose notation
  has an error finding is now left as it is there, annotations and all.
  `SpecDocument.root_to_export` names the root an export takes. Dropping or
  unmarking `linked` / `derived` turns the rendition's linked markers
  (SOM §11.11) and generated parts (SOM §11.12) off.

- **The readable header and styled-div headings** (SOM §11.1, §11.2):
  `SpecReadableHeader.format` / `parse` write and read `<!-- readable:
  drop=…; unmark=…; appendix=…; appendix-references; headings=divs;
  of=<file>@<revision>; commit=<sha>[+dirty] -->` (`SpecReadableSource`).
  `SpecDocumentMarkdown` takes the keyword options `heading_divs` and
  `readable_header`: the header is written after the docspec line and every
  section deeper than level six as a `<div class="heading<N>" …>` line, its
  title HTML-escaped (`heading_div_indent`); a value line shaped like such a
  div is written escaped, `\<div …` (`escapable_div`). The parser skips the
  readable header before the root heading (`SpecMarkdownResult.readable_header`),
  reads no further than the appendix marker (`appendix_marker`) after one, and
  reads styled-div headings (`heading_div`); `DocSpecsDocument.parse`, and
  with it the DocSpecs validator, skips the header and the appendix too. The
  conformance runner reads `headerCases` and `documentCases` of
  `strip_cases.json` and runs the last three `readingView` import cases (the
  readable header and the styled-div headings): no `readingView` skip is left
  (1708 -> 1731 checks). `tests/spec_document_strip_test.py` covers the div
  writer, the readable header, the appendix, a refused value, the report and
  `stripped()` (25 -> 80 checks).

- **The strip of one value** (SOM §11.10, the reading view's stripped
  renditions): `strip_notation_text(value, options)` in the new module
  `spec_document_strip` removes the comments first, then the notation from the
  outside in, then the whitespace the removals leave, and answers a
  `SpecStripTextResult` — the stripped `text`, the `dropped` / `unmarked` /
  `appended` counts per kind, `marks_dropped` (the review marks that went
  inside a dropped element), the `appendix` entries (`SpecAppendixEntry`,
  numbered from 1) and the `pieces` (`SpecStripPiece`: anchor in the stripped
  text and origin in the value, both UTF-16 code units, removed and inserted
  text, labels), which put back give the value. A value with an error finding
  of the notation (other than `rejectedBlock`) is refused and returned
  unchanged. `SpecStripOptions` holds what happens to each kind (`drop`,
  `unmark`, `appendix`, `appendix_references`, `heading_divs`,
  `writes_no_linked_markers`, `writes_no_generated_parts`, `keeping`,
  `ordered`, `to_json`); `SpecStripOptions.from_names` is the checked form a
  user's names go through (comma-joined items, `all`) and raises
  `SpecStripUsageError`; `spec_strip_kind_names` and
  `spec_strip_notation_kinds` list the kinds, `linked` and `derived` among
  them. `count_annotations_text` counts what `strip_annotations_text`
  removes. The conformance runner runs the `cases` and `usageCases` of
  `strip_cases.json`, each case's pieces restoring the value
  (1624 -> 1708 checks); `tests/spec_document_strip_test.py` covers UTF-16
  offsets around supplementary characters.

- **Rejected blocks kept for review** (SOM §11.7, DocSpecs RN-11): the parse
  result carries `kept_content`, and an apply that accepts rejections
  (`apply_markdown_result(result, allow_rejections=True)`, which
  `SpecDocument.from_markdown` uses) keeps each rejected block as a
  `::: {.rejected reason=… line=… label=…}` div in the text of the section it
  stood in, else its parent, at its place: an unknown section (nested unknown
  sections in order), a row naming no field (with `field` when it is one edit
  from a declared field), a field given twice (with `field` and `kept`, the
  form holding the kept value), a table without its delimiter row, a records
  div or row that does not read, an unclosed records fence (escaped), text
  before the root heading, a child heading under a value leaf. The DocSpecs
  validator reports each kept block as `rejectedBlock`. The conformance runner
  runs the 15 `readingView` cases of `markdown_apply_cases.json` with their
  `rejectedBlocks`; `tests/spec_document_markdown_rejected_kept_test.py`
  covers the re-import of a kept document.

- **The Markdown emitter writes the reading view's tables** (SOM §11.4,
  §11.5), as Dart and TypeScript do: form tables `| TomSpecField | Value |`
  between `Field:` paragraphs, record tables in a `::: {.records}` div,
  reference lines in a `::: {.refs}` div (reference ids as links to their
  section), section tables `| Section | TomSpecField | Value |`, and an HTML
  anchor in every heading (`<a id="ID"></a>`, qualified below a list item and
  in a `@SameAs` copy, SOM §11.2). A value that cannot be one table cell (a
  `multiParagraph` field, several paragraphs, a block, a line shaped like a
  layout header) stays a `Field:` paragraph; a wrapped one-paragraph value is
  one cell (`SpecDocumentMarkdown.wrapped_paragraph_joined`, SOM §11.4 rule
  13). `SpecDocumentMarkdown(model, document, file_stem=None,
  document_files=None)` names the files a reference to another root links
  to. The conformance runner's emitted layout is `tables`: the export is held
  to `expected.tables.md`, and `answer_cases.json` /
  `codespecs_gate_cases.json` carry the table layout as their one `expect`
  (`expected.tomspecs.md`, the `Field:` layout, is parsed only).
- **The DocSpecs validator reads the reading view** (DocSpecs specification,
  List Bodies): form tables give a section's fields (a field missing from table
  and paragraphs is `missingRequiredField`, a pattern mismatch points at its
  row), `refs` lines and `records` tables become a list's virtual items
  (counted towards `min-count`, the container passes `max-text-length 0`; a
  record table reads the item type's own form only), section tables give
  children's fields at their rows (`unknownSection` for a row naming no
  child), styled-div headings `<div class="heading7">` count at their level and
  a `heading6` div is content; a heading's own anchor is stripped from its
  title (`DocSpecsDocument.strip_own_anchor`). Two new rules:
  `DocSpecsViolationRule.MALFORMED_BLOCK` (`malformedBlock`) and
  `UNKNOWN_FIELD` (`unknownField`). A leading `linked` marker and `derived`
  block of a body are not read as text, and an empty body passes the
  text-length bounds (only `text-required` asks for text). The conformance
  runner runs the 25 `readingView` cases of `docspecs_cases.json`.
- **The Markdown parser reads the reading view's table layout** (SOM §11.4,
  §11.5): form tables `| TomSpecField | Value |` (a code span holding `\|`,
  reference links read as their link texts, the prose before and after a
  table as the form's preamble, a slot marker before a form table), record
  tables in a `::: {.records}` div (an `Id` column, a `Title` column or none,
  `<br>` titles), reference lines in a `::: {.refs}` div, section tables
  `| Section | TomSpecField | Value |`, and heading anchors `<a id="ID">`
  equal to the id or its qualified form removed from the title. Two new
  rejection reasons in `SpecMarkdownRejectReason`, `UNKNOWN_FIELD`
  (`unknownField`: a row or a records column naming no field) and
  `MALFORMED_BLOCK` (`malformedBlock`: a table without its delimiter row, a
  row of another cell count, a field given twice, the malformed `refs` and
  `records` divs); the older `Field:` layout reads as before.
  `SpecDocumentMarkdown.layout_table_header` is the pattern of a layout
  table's header line. The emitter escapes a value line shaped like a layout
  table header with one space, which the parser removes. The conformance
  runner reads the 28 `readingView` cases of `markdown_import_cases.json`
  that are not the readable header's or the styled-div headings', and lands
  `expected.tables.md` in the document the `Field:` golden lands.
- **The reading notation's scanner** (DocSpecs specification, Reading
  Notation RN-1 … RN-13): `spec_notation.py` with `scan_notation(text,
  tom_specs=False)` returning a `NotationScan` — the value's fenced divs,
  bracketed spans and citation shapes as `NotationElement`s (kind, classes,
  id, attributes, UTF-16 ranges, lines, nesting) and its `NotationFinding`s
  (`NotationFindingCode`, `notation_severity`), with
  `registered_notation_kinds`. Offsets are UTF-16 code units as in every
  other runtime, although Python strings index by code point. The embedded
  DocSpecs validator reports its nine notation rules (`unclosedDiv`,
  `unclosedSpan`, `strayClosingFence`, `divWithoutKind`, `unknownKind`,
  `annotationInsideDiv`, `divInsideAnnotation`, `markAcrossNotation`,
  `rejectedBlock`) per value: a section's own body, and with the new
  argument `DocSpecsValidator(schema, tom_specs=True)` (which
  `validate_spec_document` passes) each form field's value apart; a div
  without a class and an unregistered kind are reported only then. The
  conformance runner reads both tables of `notation_cases.json`, and the
  DocSpecs case `readingView: rejected block` runs.
- **The form-field meta's `multi_paragraph` flag** (`Field.multiParagraph`, a
  value of paragraphs or blocks): read from `spec_model.meta.json` into
  `FormFieldSpec` and `SomFormFieldMeta` beside `code`, carried by the
  bridge, written into the generated `_v0` meta tree, and compared — with
  `code`, which it did not compare before — by `som_meta_node_diff`.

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
- `spec_impact_walk`: the impact walk of the `tom_specs` change mode —
  `spec_impact_walk`, `spec_impact_level`, `spec_impact_document_files`,
  `spec_impact_walk_markdown` (`impact_walk_cases.json`). The routing verdict
  is shared with the extractor as `code_specs_class_routing` /
  `code_specs_field_routing`.
- `som_format_double` writes a finite double in the one layout of every
  runtime (`1e-7`, `100000000000000000000.0`; it wrote `1e-07`, `1e+20`)
  (`typed_value_cases.json`).
- `markdown` is a standard emitter (`K_SPEC_STANDARD_EMITTERS`: `openapi`, `jsonschema`,
  `icu`, `asyncapi`, `markdown`): a generation unit may name it, and the
  validator no longer reports it as unknown. It is the IR's Markdown rendering
  (`tomspecs :ir-emit --standard markdown`, DocSpecs `irspecs-md/1.0`).
- A double literal that overflows to infinity (`1e400`) reads as no value, as
  `NaN` and `Infinity` do (`typed_value_cases.json`).
- Typed values read as the TypeScript runtime does (canonical, decision
  tspubnondart20 (a)): the text is trimmed, `nan`, `inf`, `1_000` and other
  text outside the int / decimal literal grammar read as `None`.
- Exported from the package root, as TS `index.ts` does: `node_key`,
  `yaml_key`, `plain_key`, `dedup_empty_lines`, `write_scalar`,
  `write_header`, `format_conflict_block`, `som_model_version_string`.
- `SpecDocumentYaml` with static `stale_review_paths` / `rekey_review`, as TS
  and Dart name them (the module functions stay).
- `code_specs_yaml_string`, the extract / gate-record string encoding, is
  public (was the private `_yaml_string`).

## 1.12.0

- `merge_reviews`: the question proposing a guest reviewer offers three answers —
  (a) yes, from now on (recommended), (b) yes, the next round only, (c) no
  (SOM §11.9.9), as in the eight other runtimes and the review-merge corpus.
- Moves in lockstep with `tom_specs_model` 1.12.0 (an entity's datasource,
  schema and tenancy in `DAENT-IDEN`; `TDIP` routed to dataAccess as well).

## 1.11.0

- The generation units carry the standard emitters they ship (`emitters`,
  `K_SPEC_STANDARD_EMITTERS`), and validation phase 8 reports an emitter that
  is no standard emitter as `unitEmitterUnknown`, as in `tom_som_dart_runtime`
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
  default. `units(path)`, `set_units(path, value)` (empty clears),
  `units_paths`; the facade's `spec_units`. The heading comment carries it
  after `codeSpec` (`units="a,b"`), the YAML node a `units:` key after
  `codeSpec:`, the snapshot a `units` key after `codeSpecs`; Markdown apply,
  list moves, prefix purge, assembly and review merge carry it as they carry
  `codeSpec`.
- Validation phase 8 (generation units): `unknownUnit`, `unitsUnrouted`,
  `duplicateUnitId`, `unitBuildsNothing`, `unitAreaMalformed`. The register is
  recognised by `@NoArtifact(generation)` with the form field `unitId` (a
  mapping by `area`), never by class name.
- CodeSpecs extract entries carry `units`, the nearest stored units at the
  entry's section or above: `units: [..]` after `routingNote` in the YAML, a
  `- units:` line after the routed-by line in the Markdown, each only when
  set; the reader reads it back. `formatVersion` stays 3.
- The YAML decoder no longer fails on a `units` key.

## 1.8.1

- No change of structure: the chain moves with `tom_som_dart_runtime` 1.8.1
  (the Dart-only process-check library `spec_checks.dart`). This runtime is
  unchanged.

## 1.8.0

- Plain scalars (SOM §12.5): whether a non-text value (int/double/bool, enum
  member name, scalar list item) is written as a plain one-line scalar is now
  an explicit rule, `is_plain_yaml_scalar` (exported), the same as Dart's
  `isPlainYamlScalar`, instead of a re-parse with PyYAML. A value holding
  a colon followed by a space or a space followed by `#`, ending with `:`, starting with an indicator (a backtick
  included), or a core-schema null/bool/number not in its canonical print
  (e.g. `True`, `007`, `1e3`, `1.10`, `-0`, more than 15 digits) is written
  as a block scalar; every runtime writes the same bytes. `decode` now reads
  the whole file, the `document:` pass included, with the YAML 1.2 core
  schema, so a plain `no`, `on` or `1:30` in a document stays the string it
  is (PyYAML's 1.1 resolver had read `no` as `false`).
- Question and team-answer times (SOM §11.9.2, §11.9.10): a question header
  may carry its time after the id, `**❓ BQ-1 (2026-11-07T14:05+01:00) —
  topic:**`, and the team answer in its label, `**Answer
  (2026-11-07T14:05+01:00):**` (a parenthesis holding only a time is the team
  answer). `insert_question` and `insert_question_after_comment` take `at=`
  and write the header time; `set_answer` without an author writes the team
  answer with a time (reopening writes `**Answer:**`); `format_question_block`
  takes `changed_at`. A question lists `changed_at` (header) and
  `answer_changed_at` (`changedAt` / `answerChangedAt` in `to_json`);
  `review_team_answer_times` is new, and `merge_reviews` gives a copy's team
  answer its time when it writes it as an individual answer. A header
  parenthesis holding no time is malformed.

## 1.7.4

- Change times (SOM §11.9.10): comment headers, attribution tokens and
  individual answers carry the time of their last change next to the author
  (`(Alexis, 2026-11-07T14:05+01:00)`, `{@alice 2026-11-07T14:05+01:00}`,
  `**Answer (alice, 2026-11-07T14:05+01:00):**`). `insert_comment`,
  `edit_comment`, `comment_change`, `edit_mark_comment`, `set_marked`,
  `mark_against` and `set_answer` (with an author) write it, from `at` or the
  new `clock` of `SpecReviewAnnotations`; `set_marked` keeps the token of a
  mark it writes again unchanged, and `set_marked` / `mark_against` take an
  `author`. `changed_at` on `SpecReviewAnnotation`, `SpecMarkEntry` and
  `SpecIndividualAnswer` (`changedAt` in `to_json`); `merge_reviews` carries
  a copy's times over. New: `normalize_review_time`, `is_review_time`,
  `system_review_time`.
- Edge spaces after punctuation (SOM §11.9.3): whitespace written inside a
  change mark beside the text a decision keeps is kept as one space after
  `.,;:!?)]}` and before a word or `(` / `[`, so accepting
  `sentence.{++ Next sentence.++}` gives `sentence. Next sentence.` rather than
  `sentence.Next sentence.`. A mark written without it stays joined.

## 1.7.3

- No change. The chain moves with `tom_specs_model` 1.7.3, whose shipped
  tests are corrected.

## 1.7.2

- Comments on changes (SOM §11.9.3): a comment mark that starts with a quote
  of the change before it (`{~~ 30 ~> 15 ~~}{>> [~~ 30 ~> 15 ~~] why? <<}`)
  is that change's comment. `list_marks()` reports `quoted_change`,
  `comment_id` and `change_id` (`quotedChange`, `commentId`, `changeId` in
  `to_json`); deciding the change leaves the comment with the outcome in its
  quote; accept all / reject all leave change comments and remove all
  removes them; `set_marked` keeps them. New: `comment_change`,
  `edit_mark_comment`, `decide_all_marks_text`. A malformed quote is an
  `annotationMalformed` finding.

## 1.6.2 – 1.7.1

- Team reviews (SOM §11.9.8): `SpecReviewAnnotations` reads attribution
  tokens after marks (`authors` and `votes`, `SpecMarkVote` with `SpecVote`,
  in `list()` and `list_marks()`; the token goes with its mark on every
  decision), individual answers (`answers`, `SpecIndividualAnswer`; the
  question's text ends before them), conflict blocks (kind
  `SpecReviewAnnotationKind.CONFLICT`, `SpecConflictAlternative`,
  `decision_letter`; `paragraphs()` marks them) and `open:` answers and
  decisions (`unresolved`). `counts()` adds `unresolved_questions`,
  `conflicts` and `open_conflicts`. `set_answer(id, answer, author=...)`
  writes a member's individual answer. `remove_all_annotations()` applies
  every conflict's decision (`SpecMarkReport.conflicts`,
  `SpecConflictOutcome`) and refuses while one is open, unresolved or
  malformed. `validate_document` reports the §11.9.8 findings. The `to_json`
  methods take `team=True` for the team form; without it their output is
  unchanged.
- `merge_reviews` (SOM §11.9.9) merges a round's reviewed copies of a
  `SpecDocument` (by model path, list items by section id) or of a Markdown
  string (by heading path) into one document in the team notation, with a
  `SpecReviewMergeReport`; a copy that does not fit the base raises
  `SpecReviewMergeError`. Conformance: the runner runs
  `team_annotation_cases.json` and `review_merge_cases.json`.
- `SpecReviewAnnotations.paragraphs(path, field=None)` lists a value's
  paragraphs (`SpecParagraph`: index, start and end line, text, and the
  annotation kind when the paragraph is an annotation block). The index is
  exactly what `after_paragraph` of the inserts takes, by the one rule of SOM
  §11.9.1 "Paragraphs". New export: `SpecParagraph`. Conformance: the
  `paragraphs` op of `annotation_cases.json`.

- Question options (SOM §11.9.2): `SpecReviewAnnotations.list()` reads a
  question's options (`- (a) …`, the recommended one bold, `- **(b)** …`,
  continuation lines joined) into `options`, its `recommended` letter (the
  bold option, else the option that says "recommended", else the letter of a
  `*Recommendation:*` line) and `answer_letter` (a leading `(b)` or `**(b)**`
  of the answer); the JSON form carries `options`, `recommended` and
  `answerLetter`. `SpecQuestionDraft.recommended` makes `format_question_block`
  write that option bold. New export: `SpecQuestionOption` (`letter`, `text`,
  `bold`).

- Extracting answers for a step folder (SOM §11.9.7): the new module
  `spec_answers` ports the Dart reference. `extract_answers(model, doc, label,
  path=None)` lists every question (answered or open), comment and inline
  mark of a document or subtree with its section-id chain and its line in the
  Markdown rendition, in rendition order; `render_answers(extracts, options)`
  writes the step folder's `answers.md`. New exports: `SpecAnswerKind`,
  `SpecAnswerEntry`, `SpecAnswerCounts`, `SpecAnswerExtract`,
  `SpecAnswerRenderOptions`, `extract_answers`, `render_answers`. The
  conformance runner runs `answer_cases.json`.

- Writing changes as inline marks (SOM §11.9.3): `mark_change_text(old, new)`
  diffs by line, then by word, merging changes at most two words apart, so
  accepting all marks gives `new` and rejecting all gives `old`. Words are
  never split and code is never marked. `SpecReviewAnnotations.set_marked`
  (a second edit updates its mark) and `mark_against` (against an earlier
  version) apply it to a value. New exports: `SpecMarkedChange` (`text`,
  `exact`), `mark_change_text`. The conformance runner runs
  `change_mark_cases.json`.

- Reviewing inline marks (SOM §11.9.3): `SpecReviewAnnotations` gains
  `revision`, `list_marks`, `decide_marks` (accept / reject / leave in one
  write, refused on a stale revision or an unknown id), `accept_all_marks` /
  `reject_all_marks` under a path and `remove_all_annotations`; the module
  gains `apply_inline_marks_text`. Each operation returns a `SpecMarkReport`
  for the decision log. New exports: `SpecMarkDecision`, `SpecMarkEntry`,
  `SpecMarkOutcome`, `SpecMarkIssue`, `SpecMarkReport`,
  `apply_inline_marks_text`. Accepting and rejecting (also `apply_mark`)
  follow the whitespace rules: words never join, no double space or space
  before punctuation, and a whole-line mark leaves no blank line. Malformed
  marks are left as written and reported. The conformance runner runs
  `inline_mark_cases.json`.

- Review annotations (SOM §11.9): the new module `spec_review_annotations`
  ports the Dart reference. `SpecReviewAnnotations` lists the comment blocks,
  question blocks and CriticMarkup inline marks of a document's content and
  form-field values in document order (`list`, `counts`) and edits them in
  place, byte-stable outside the annotation it touches (`next_comment_id`,
  `assign_comment_ids`, `insert_comment`, `insert_question`,
  `insert_question_after_comment`, `set_answer`, `edit_comment`, `resolve`,
  `apply_mark`, `stripped`). Positions are 0-based lines within the value. New
  exports: `SpecReviewAnnotation`, `SpecReviewAnnotationKind`, `SpecMarkKind`,
  `SpecQuestionDraft`, `SpecReviewAnnotationCounts`,
  `SpecReviewAnnotationError`, `strip_annotations_text`,
  `format_comment_block`, `format_question_block`. `validate_document` gains a
  last group, ordered by path, with three new codes:
  `SpecValidationCode.ANNOTATION_MISPLACED` (`annotationMisplaced`),
  `ANNOTATION_MALFORMED` (`annotationMalformed`) and `DUPLICATE_ANNOTATION_ID`
  (`duplicateAnnotationId`). The conformance runner runs
  `annotation_cases.json`; the guide is `doc/review_annotations.md`.

- Single-reference fields (uamtc17): `FormFieldSpec.multiple` reads the meta's
  `formFields[].multiple` (absent → false). In the reference phase of
  `validate_document`, a `refersTo` field that is not `multiple` and holds more than
  one comma-separated id gives the new `SpecValidationCode.MULTIPLE_REFERENCES`
  (`multipleReferences`) at the form path, checked before the registry-scope
  test; every id is still resolved, so dangling ones are also
  `danglingReference`. Verified by the `multipleReferencesInSingleField` and
  `everyDanglingIdOfAList` validation cases.

- Required form fields (uamtc16): `validateDocument` reports the new
  `SpecValidationCode.MISSING_REQUIRED_FIELD` (`missingRequiredField`) in its
  form-section step: for every form path the document holds that resolves to
  a form, each field the model declares `required` (in declared order) whose
  value is absent or empty after trimming gives one error at that form path.
  Verified by the `requiredFieldsFilled`,
  `missingRequiredFieldInListItemForms`, `missingRequiredFieldInMemberForm`
  and `unknownFormField` validation cases; the conformance model now has 15
  classes.

- Derived values (uamtc10): `FormFieldSpec.product_of` and `rank_of` read the
  meta's `formFields[].productOf` / `rankOf` (absent → empty / `None`), and
  `validate_document` gains a seventh, instance-tier step after the count
  check. A `product_of` field must hold the product of its operands (a field
  of the same form, or `FORMSID.field` of the sibling form at
  `<owner>/FORMSID`; an enum operand counts as its 1-based position), to the
  precision the stated number is written in; a stated value that is no number
  is reported even when an operand is empty. A `rank_of` field ranks the
  instances of its form by the named score, highest first: over the instances
  with both filled the ranks are 1 to n, each once, and no instance ranks
  below one with a lower score. Both report the new
  `SpecValidationCode.DERIVED_VALUE_MISMATCH` (`derivedValueMismatch`),
  ordered by form path, and such fields are no longer reported as `valueTypeMismatch`. A `count_of`
  target written `./X` now counts only the entries beneath the section holding
  the form. The corpus cases `derivedValuesMatch`, `productMismatch`,
  `rankOutOfOrder`, `rankDuplicate` and `scopedCountMismatch` pin it.
- `SpecDocument.has_values_under` answers from a lazily built prefix index
  (every stored key plus each of its prefixes ending before a `/` or `-`),
  built on the first query and dropped by every mutator; rendering a large
  document is no longer quadratic. Results are identical to the former scan.
- Exact markdown round trip (SOM §11.3, §11.6, §11.7, §12.4). A heading's body
  region writes a slot marker `<!-- slot: <rel> -->` before any text the
  parser would otherwise bind elsewhere: text after something already written,
  text or a form preamble that is not the region's default target (first
  content slot, else the `content` form, else the first form), and a form
  whose field labels another form of the region shares. The import honours a
  marker naming `.` or a body slot of the owner (it ends any open field and
  sends the following text there; parts for one target join with a blank
  line); a marker naming no slot stays text. In a region with any form slot,
  every label-shaped text line gains one escape space on emit and loses it on
  import. A headline's line breaks are written as `<br>` in the heading and
  read back as `\n`. Blank lines inside a value are kept: neither the markdown
  emitter nor the YAML encoder collapses runs of empty lines any more
  (`dedup_empty_lines` stays as a helper the codec no longer calls).

## 1.6.1

- Code fields (SOM §11.4 rule 8): a form field whose meta carries `code: true`
  (`FormFieldSpec.code`, `SomFormFieldMeta.code`) is written as an inline code
  span when its value is on one line — delimited by one backtick more than the
  longest run inside it, padded with a space when the value begins or ends with
  a backtick or a space — and the markdown import unwraps the span again, on
  both the id-bearing form section and the transparent form-slot path. A value
  written without a span is kept as written; a multi-line value keeps the plain
  rendering. Pinned by the regenerated corpus (`expected.md`, the new
  `Demo.details.pattern` and `Card.content.selector` fields, and two new
  `markdown_import_cases.json` cases).

## 1.5.0

- Released in lockstep with `tom_specs_model` 1.5.0. Two changes break a caller: the YAML decode's `review` is null when the file has no `review:` key (check for null where it was read as a map), and the model renames two section ids (see `tom_specs_model` 1.5.0).

- The CodeSpecs gate record carries Stage B's gap lines: an `insufficient` entry may hold `gaps:`, each a `CodeSpecsGateGap` with `sectionId`, `required` and `carrier` (`<section-id>.<field>`) and its `codespecs_prompt.md` §6.3 `line`. The reader refuses gaps on any other verdict, an unknown key in a gap, an empty field and a malformed carrier; the writer puts `gaps:` after `resolution`. Additive, so `formatVersion` stays 1. Pinned by new `codespecs_record_cases.json` cases.
- Markdown import stores a pattern-list item's heading id even when it equals the positional pattern default (`UCE-USER-1`), so the id survives a later move or insert and a document's `.md` imports to the same memory as its `.yaml` (SOM §11.5). A pattern-less list's `<member>-<n>` id stays positional. Pinned by the regenerated corpus (`state.json`, `expected.docspecs.yaml`) and each v0 package's Meridian import test.
- `CodeSpecsExtractor` refuses a root that is a generation projection (D13, `CGP`) with a `CodeSpecsExtractError` naming the root, instead of answering every area with an empty extract (`codespecs_prompt.md` §5). New `SpecModel.is_generation_input` answers that from the root class's `@CodeSpecsProjection` marker, never from a type name. Pinned by two new `codespecs_extract_cases.json` root cases.
- DocSpecs findings carry their document path (SOM §14): the Markdown renderer records the path behind every heading — `SpecDocumentMarkdown.export_root_with_map` / `SpecDocument.to_markdown_with_map` return a `SpecMarkdownRendition` (the markdown plus a 1-based heading line → path map, with `path_at_line`) — and the new `validate_spec_document(model, document, schema, root_type)` renders, validates and sets each violation's `path` from it. Pinned by the new `docspecs_path_cases.json`.
- A typed field (`int`, `double`, `num`, `bool`, nullable too) holding non-empty text its type cannot read is never read as unset (SOM §9): the new `somScalarBase` / `somTypedTextReadable` helpers (`som_scalar_base` / `som_typed_text_readable`) decide it, the editor's typed setters refuse such a string with an `ValueError`, the typed `value` / `formValue` reads throw naming the path, text and type, and `validateDocument` reports it as the new `valueTypeMismatch` code (scalar leaves; form fields without enum values or `countOf`). Pinned by the new `validation_cases.json` case and the `setRawFormField` / `valueUnreadable` / `formValueUnreadable` ops of `editor_cases.json`.
- The YAML codec encodes a document with no values as `document:` followed by `<root key>: {}` (indented two spaces) — the same root key a non-empty document writes — instead of `document: {}`, because the root key is the file's only record of which document root it is (SOM §12.3 rule 4); decode still accepts `document: {}`. Pinned by the new `yaml_review_cases.json` round-trip case.
- Query engine: a list item (`listItemComplex` / `listItemScalar`) is known by its own effective section id — its stored id, else the list's `@SectionIdPattern` with the 1-based position, else `<list field>-<position>` — for the `sectionIdExact` / `sectionIdPrefix` filters and the projection's `sectionId`; a list's own id now matches only the list (llm_and_d4rt_tools.md §6). Pinned by the new `query_cases.json` cases and `projection_cases.json`.
- The YAML codec's decode returns the `review:` pass as `None` when the file has no `review:` key (an explicit `review: {}` or a bare `review:` still gives an empty map), so decode-then-encode no longer adds `review: {}` to a file without a review pass (SOM §12.1). Pinned by the new `yaml_review_cases.json` round-trip case.
- Markdown import: prose in a section whose owner has only form slots (a class-level `@Form` on the `content` member) is that form's preamble (SOM §11.6) — it binds to the `content` form slot, else the first form slot, with a label-shaped line's escape space stripped — instead of the owner's own path, which the model rejected. Pinned by the last `markdown_import_cases.json` case.
- A malformed CodeSpecs area catalogue row (a slice or step without a numeric `number`/`slice`, a string where a number belongs, an area without a non-empty `code`/`part`) now raises a `ValueError` that names the row, as the Dart reference does, instead of a bare `KeyError` or a coerced value. Pinned by the six `catalogErrorCases` of `codespecs_extract_cases.json`.
- Review-pass scalars keep their YAML 1.2 type (SOM §12.5): the `review:` pass is re-read with a core-schema PyYAML loader (`0o`/`0x` ints, `1e+300`, `.inf`/`.nan`, `TRUE`, `~`; `yes`/`on` stay strings; an integer beyond 64 bits reads as a float), and the new `review_scalar` writes floats so they read back as floats (`3.0`, `1e+300`, `1e-7`, `-.inf`). Pinned by two new `yaml_review_cases.json` cases.

## 1.4.1

- No change of its own: released in lockstep with `tom_specs_model` 1.4.1.

## 1.4.0

- Moving a list item (vsctsa44): `SpecDocument.move_list_item(model,
  item_path, to_index, to_list=None)` moves an item to position `to_index` of
  its list, or of `to_list`, another list of the same element class, and
  returns a `SpecListItemMove` (`path`, `renamed` old → new item paths,
  `pinned_ids` new path → id). A path is a position, the section id is the
  identity: every affected list is renumbered to `<list>-1..n` (seq = n, an
  emptied list is dropped), every store key at or under an old item path is
  re-keyed, and an anonymous item whose positional id changes has its old id
  stored. Refusals change nothing: `ValueError` (not a live list item, not a
  model list, another element class, a stored id not fitting the destination
  `@SectionIdPattern`), `SpecSectionIdCollision` (the stored id is taken in
  the destination), `IndexError` (`to_index` out of range).
  `rekey_review(review, renamed)` (in `spec_document_yaml`) returns the
  `review:` pass re-keyed the same way. The `list_move_cases.json` corpus table
  pins both.
- Stated counts (vsctsa43): `FormFieldSpec.count_of` reads the meta's
  `formFields[].countOf` (absent → empty), and `validate_document` gains a
  sixth, instance-tier step after the reference check. A form field with
  `count_of` must hold a whole number equal to the entries the document holds:
  a target `X` counts every list item whose element class carries
  `@SectionId(X)`, `X.f=v` only those whose own form holds `v` in `f`, summed
  over the targets. A blank value, or a target outside the document's registry
  scope, is skipped; anything else that does not match is reported under the
  new `SpecValidationCode.COUNT_MISMATCH` (`countMismatch`). The corpus cases
  `countMatches` and `countMismatch` pin it.
- Document assembly: a new module `spec_document_assembly` merges fragments
  written in parallel into one document. `SpecDocument.assemble(fragments)`
  (also `assemble_spec_documents`) takes an ordered sequence of
  `(name, SpecDocument)` pairs (or a mapping) and merges the plain-data stores
  of `to_json()`: content, headlines and code-spec locations one value per
  path, forms field by field, lists whole. The merge is refusing — a place two
  fragments both write is a `SpecAssemblyOverlap` (`store`, `path`, `field`,
  `fragments`, `message`) and the `SpecDocumentAssembly` then carries no
  `document` (`ok` is false). Overlaps are reported in store order, then path
  order. The `assembly_cases.json` corpus table pins it.
- CodeSpecs gate: a new module `spec_codespecs_gate` runs Stage A of
  `codespecs_prompt.md` §4 as one `CodeSpecsGate(model, document, catalog,
  schema=None, root_type=None).run()`, returning a `CodeSpecsGateReport` with
  one `CodeSpecsGateCheckResult` per check A1–A5 (`ran`, `not_run_reason`,
  `findings`, `passed`), the extraction run's `extracts` when A3 passed, and
  `report[check]` lookup. A1 validates the rendered Markdown against the
  DocSpecs schema, A2 runs `validate_document`, A3 reports every unrouted
  section of the non-strict walk (or the root-resolution error), A4 holds each
  required marker argument of a used area to a populated source (with the
  `when` filter and `resolves_to` check), A5 checks every carrier still exists
  in the model. A check that cannot run is reported not run, with its reason,
  and fails the gate. `CodeSpecsAreaCatalog.from_json` reads the optional
  `gate` key into `required_arguments` (`CodeSpecsRequiredArgument`),
  `carriers` (`CodeSpecsCarrier`) and `has_gate_tables`; field references are
  `CodeSpecsFieldRef`. The `codespecs_gate_cases.json` corpus table pins it.
- CodeSpecs records: a new module `spec_codespecs_records` reads back what a
  Phase-4 run wrote. `CodeSpecsExtract.from_yaml(text, source)` (also
  `parse_code_specs_extract_yaml`) is the inverse of `to_yaml` — byte-stable
  for every extract the extractor writes; it requires `formatVersion` 3 and a
  non-empty `area.code`, reads every other absent key as empty, refuses a
  present key of the wrong type and a `document.entryCount` that disagrees
  with the entries. `CodeSpecsGateRecord` reads, checks and writes the Stage-B
  gate record `gate.verdicts.yaml` (`from_yaml`, `to_yaml`, `verdict_for`,
  `check_against(catalog)`, `with_verdict`), with `CodeSpecsGateVerdict` and
  `CodeSpecsGateEntry`. `CodeSpecsExtractSet.from_files(pairs)` /
  `from_directory(path)` read a tree of extracts scoped by its gate record
  (`extracts`, `sources`, `excluded`, `gate`, `by_area`,
  `entries_for_section`, `entries_at_path`). Errors are
  `CodeSpecsRecordError`. The YAML is read through a PyYAML loader narrowed to
  YAML 1.2 booleans, without implicit timestamps and refusing duplicate keys,
  so it reads what `package:yaml` reads. The `codespecs_record_cases.json`
  corpus table pins it.
- CodeSpecs catalogue: `CodeSpecsAreaCatalog.steps` carries the
  `codespecs_mapping.md` §4.4.6 authoring-step table as `CodeSpecsStep` rows
  (`number`, `title`, `slice`, `placed_by`, `area_codes`); a catalogue without
  a `steps` key loads with none. `step_numbered(n)` finds one step and
  `steps_for(area)` returns the steps of `area.authoring_steps` in that order,
  skipping numbers the catalogue does not carry. `CodeSpecsStep` is exported
  from `tom_som_runtime`. The `stepCases` table of
  `codespecs_extract_cases.json` pins it.
- DocSpecs: `DocSpecsDocument.replace_section_body(text, section_id, body)`
  returns the markdown with one section's own body region replaced and every
  other byte kept; it raises `ValueError` when the id names no section or
  several, or when the body holds a heading outside a fence or leaves a fence
  open. `DocSpecsDocument.all_sections` lists every section depth-first. The
  `docspecs_replace_cases.json` corpus table pins it.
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
- Markdown import: `SpecDocument.apply_markdown_result(result,
  allow_rejections=False)` applies a parsed import as a full overwrite of the
  roots it covers, keeping every other root; a result with rejections raises
  `RuntimeError` and changes nothing unless `allow_rejections` is set.
  `SpecDocument.from_markdown(text, model)` parses and applies in one call and
  returns a `SpecMarkdownImport` (document, result, rejections). Pinned by the
  corpus table `markdown_apply_cases.json`.
- YAML codec: `encode(..., review=...)` writes the `review:` pass back after
  the document pass (`write_review_pass`): entries sorted by path with
  JSON-quoted keys, fields sorted by name, identifier-like strings, booleans
  and numbers plain, other strings as self-verified block scalars, lists as
  JSON flow, an empty map as `review: {}`; a decoded reviewed file now
  round-trips byte for byte. `stale_review_paths(model, document, review)`
  lists (sorted) the review entries that no longer resolve — unknown paths and
  paths through a removed list item. Pinned by the corpus table
  `yaml_review_cases.json`.

## 1.3.3

- Markdown export (SOM §11.4 rule 2): consecutive `@Form` field groups are now
  separated by one blank line, also after a multi-line value, so a markdown
  viewer renders each `FieldName: value` group as its own paragraph and a
  markdown list ending a value no longer swallows the next `Field:` line as a
  lazy continuation. Parse and the DocSpecs validator accept the layout with
  or without the separator; values round-trip unchanged. Exported `*.md` files
  gain blank lines inside form blocks — nothing else about the format moves.

## 1.0.0

- First packaged release of the generic Python SOM runtime.
- Version tracks the TomSpecs model version; the typed `tom_som_python_v0` facade
  pins the same version.
