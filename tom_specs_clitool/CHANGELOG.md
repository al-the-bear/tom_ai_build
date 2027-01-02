# Changelog

## Unreleased

- `:spec-dep-update`: the interface extract takes an entry the integration
  specification does not hold from another document of the release — every
  `*.tomspecs.yaml` beside `--integration`, `--blueprint` and the new
  `--document <file>` — and the body carries one fragment per such document
  after the interface's own (a YAML stream, `---`), each with its header
  (`source`, `referencedBy`, `referenced`); `external` lists only the ids no
  document holds (SOM §12.9; tom_specs rcyfin2).
- `:som-generate`: the packaging hook also rewrites a runtime README's
  `Version **X.Y.Z**` statement to the version its manifest declares
  (`alignReadmeVersionContent`), so the README cannot name an older version.
- `:spec-dep-update`: the tracking flow's statuses only (an entry state
  mapped: `agreed` is `accepted`, `available` is `delivered`); a shared
  dependency group's flow derived from every entry its members serve; a
  member the provider added placed under its own entry by its `source`,
  `filed_by.todo` or links, and given that entry's `source`; only an
  unattributable member is a `memberAdded` proposal (with its `group`). The
  todo snapshot reads `filed_by` and `dependencies`. The plan schema
  `dependency-update-plan` 1.0 names the tracking statuses of `update` and a
  proposal's `group` (both within 1.0: an older reader ignores `group`).

## 0.51.0

### Removed

- `test/scc45_resolution_guard_test.dart`, the repository's frozen-lock
  guard: buildkit's `locks.current` (tom_aibuild_base 0.60.0) with the
  settings `everyLock`, `undeclaredPaths` and `floors`, configured for the
  scope `tom_ai/ai_build` in the workspace's `buildkit_master.yaml`, asks its
  three questions against pub.dev (tom_specs checksplit10).
- The gate `:gate-extension-bundles`, its library `extension_bundles.dart`
  (no longer exported) and its test: buildkit's rule `release.bundled-copies`
  (tom_aibuild_base 0.61.0), configured in the VS Code extension's
  `buildkit.yaml`, reports which of the extension's copies of ai_build are
  behind ai_build's HEAD, with the repack command of each (tom_specs
  checksplit11).

### Changed

- On `tom_aibuild_base: ^0.61.0`.
- On the model 1.31.1: a release's dependency changes name the
  dependency-change schema 1.4 (the todo id pattern without a regex lookahead);
  the bundled schemas carry `todo` and `dependency-change` 1.4, and the parity
  register narrows the embedded, PRM and change-mark gaps to the runtimes that
  still lack them (tom_specs 14_rcy2a, 14_rcy2).

## 0.50.0

### Removed

- The gate `:gate-spec-tree-duplication`, its library and test: buildkit's
  rule `code.duplicated-doc-lines` (tom_aibuild_base 0.56.0), configured in
  `tom_specs_reviewer/buildkit.yaml`, holds the doc lines both spec trees
  state to the baseline, which moved to
  `tom_specs_reviewer/spec_tree_shared_docs.txt`. The barrel no longer
  exports `spec_tree_duplication.dart` (tom_specs checksplit6).
- `test/entrypoint_options_test.dart`: buildkit's rule `docs.cli-options`
  (tom_aibuild_base 0.57.0), configured in this package's `buildkit.yaml`,
  holds the README's command table against `tomspecs --dump-definitions`
  (tom_specs checksplit7).
- The citation gates `:gate-todo-citations`, `:gate-section-citations` and
  `:gate-oe-citations`, their libraries (`todo_citations.dart`,
  `section_citations.dart`, `oe_citations.dart`, `scan_set_coverage.dart`),
  tests, the token vocabulary `tool/todo_citation_vocabulary.txt` and the API
  summary `doc/api/api_summary_gates.md`: buildkit's general rules
  `docs.todo-citations`, `docs.section-refs` (its `index-md` convention, with
  the corpus closure) and `docs.register-ids` (tom_aibuild_base 0.58.0) hold
  the TomSpecs documentation set's citations, configured in the workspace's
  `buildkit_master.yaml` (tom_specs checksplit8).
- The commands `:md-links` and `:md-relink` and their library
  `md_links_cli.dart`: `buildkit :md-links` and `buildkit :md-relink`
  (tom_build_kit 1.120.5) do what they did, on tom_aibuild_base 0.59.0's
  `markdown_links.dart`, whose verdicts are now the link rules' own (an
  anchor is matched without case, as `links.anchor` matches it). The
  clitool's step-folder relinking and `:spec-root-migrate` use that library
  (tom_specs checksplit9).

## 0.49.0

### Removed

- The gates `:gate-release-closure` and `:gate-release-drift`, their
  libraries and the archive-ignore test: buildkit's rules `release.closure`,
  `release.drift` and `release.archive-ignores` (tom_aibuild_base 0.55.0)
  hold the release set, reading `tool/release_set.yaml` through their setting
  `manifest`. The barrel no longer exports `release_closure.dart` and
  `release_drift.dart` (tom_specs checksplit5).

### Added

- `test/release_set_manifest_test.dart`: the manifest loads and names every
  member once, and its crossings let D4rt in while the engine and the
  generator stay out, on tom_aibuild_base's walker.

## 0.48.0

### Changed

- On tom_som_dart_runtime ^1.42.0: a rendition written with its set says
  `Held only here, not in <ROOT>` for a shared element the other document
  lacks, instead of naming a copy there (tom_specs specauthz3).

## 0.47.0

### Changed

- `:spec-candidates-sync` on tom_som_dart_runtime 1.41.0 and
  tom_specs_model 1.31.0: `--prm` takes the release in work too, whose
  delivery record's scope is no candidate; a deferred item linked to its
  feature (`DFSCP.feature`) gives one candidate (tom_specs specauthz2).

## 0.46.0

### Changed

- `:spec-authorization` takes a document set: several files, or
  `--spec-root <dir>` without a file for every `*.tomspecs.yaml` of its
  `documents/`; each list is read from the document that holds it, and the
  output's `LISTS` line names it. Check J reports an operation none of whose
  caller screens admits a holder of its entitlement. An input holding none of
  the lists is refused with `nothingToCheck` (exit 2) instead of a clean
  result (tom_specs specauthz1). On tom_som_dart_runtime ^1.40.0.

## 0.45.0

### Changed

- On tom_specs_model 1.30.0 and tom_som_dart_v0 1.30.0 (Tom UAM's DEP-33,
  tom_specs uamdep100_35): `PFSS.excludedFeatures` names the feature
  register, `FSM.stage` is derived from the feature's target stage, and the
  acceptance-criteria summary (`ACSUM-ITEM-LST`) names each criterion with a
  shortened text instead of holding a copy. The model-json snapshots of the
  reviewer and the document editor are refreshed.
- On tom_aibuild_base ^0.53.0, tom_specs_core ^0.5.11 and
  tom_som_dart_runtime ^1.39.1.

## 0.44.1

### Changed

- `:som-generate` writes `[profile.dev] incremental = false` into the
  generated `tom_som_rust_v0/Cargo.toml`: each change of the large generated
  crate left another set of incremental files behind, and its `target/`
  reached 25 GB on one machine (al_the_bear diskcare5). The generator test
  asserts the setting.

## 0.44.0

### Added

- `:spec-backfill` reviews what it carried into the Blueprint before it writes
  (`lib/src/backfill_review.dart`): a citation of the Blueprint by its own
  file loses the file element (`REWROTE`), every other mention of the
  Blueprint is listed (`SELFREF`), and the nearest section above each changed
  place that holds text of its own is listed for rereading (`REREAD`); with
  `--json` under `review`. Tom UAM's findings F6 and F14 (tom_specs
  uamdep100_34).

### Fixed

- The tests on Tom UAM's real documents read its release layout
  (`tom_uam/tom_specs/releases/1.0.0/`); since its spec root moved they had
  been skipped.

- `:gate-release-closure` and `:gate-release-drift` refuse a `--manifest`
  that does not exist with exit `2` and its path, instead of an uncaught
  `PathNotFoundException`.

### Removed

- The shipped-script path gate `:gate-shipped-paths`
  (`lib/src/shipped_script_paths.dart`, `test/shipped_script_paths_test.dart`):
  whether a published package's shipped scripts read only what it ships is now
  buildkit's rule `dart.shipped-paths`, switched on in each release member's
  `buildkit.yaml` (`buildkit :check --rule dart.shipped-paths`). The last
  state is in tom_archived
  (`code/261230_checksplit3-gate-shipped-paths-tom_specs_clitool`).
- The documentation-coverage gate `:gate-doc-coverage`
  (`lib/src/doc_coverage.dart`, `tool/doc_coverage_manifest.yaml`,
  `test/doc_coverage_test.dart`): public-API documentation coverage is now
  buildkit's rule `dartdoc.coverage`, each measured package stating its floor
  in its own `buildkit.yaml` (`buildkit :check --rule dartdoc.coverage`). The
  last state is in tom_archived
  (`code/261230_checksplit4-gate-doc-coverage-tom_specs_clitool`).

### Dependencies

- `tom_aibuild_base` ^0.52.0 (was ^0.50.1); `tom_som_dart_runtime` ^1.39.0
  (was ^1.38.0).

## 0.43.0

### Fixed

- `:spec-root-migrate` numbers the providers of `--providers` `PRV-PROV-<n>`,
  the pattern the dependency-change schema requires of a provider
  (`spec.provider`); before, an id such as `tom_core` became
  `PRV-PROV-TOM-CORE`, and the first dependency change on it was refused. An
  id already of that form is kept; any other becomes the provider's headline
  when it has no name.
- `:spec-prm-migrate` and `:spec-root-migrate` write the stage overview's
  baseline as a revision entry only with the version, date and author the
  model requires; the date is the approval date, else the last plan
  revision's. A baseline still missing one stays in the Blueprint and is
  listed (`revisionsLeft`, `REVISION`), so the `PRM` validates.

### Changed

- Every § a message, a test name or a document of the package cites names
  its document (`codespecs_derivation_contract.md §2.4`, not a bare `§2.4`):
  the CodeSpecs checks' and the areas catalogue's errors, the validator's and
  the invariant correspondence's messages. A check's `definedIn` and `title`,
  and the texts the catalogue and the mappers emit, are unchanged.

- A rendition holding review annotations its YAML lacks (an answer, a comment,
  a comment-thread reply) is not overwritten: `:spec-render` and every
  command that writes a rendition refuse with `renditionHoldsReview`, naming
  each annotation and the remedy (`:spec-import-answers`, or `--force` to
  discard them). `:spec-normalize` reports the refused documents and writes
  the others.

### Removed

- The formatting gate `:gate-format` (`lib/src/format_check.dart`,
  `tool/format_set.yaml`, `test/format_test.dart`): whether every Dart file of
  a TomSpecs package is what `dart format` writes is now buildkit's rule
  `dart.format-package`, switched on in each package's `buildkit.yaml`
  (`buildkit :check --rule dart.format-package`). The last state is in
  tom_archived (`code/261230_checksplit2-gate-format-tom_specs_clitool`).

### Dependencies

- `tom_aibuild_base` ^0.50.1 (was ^0.49.0).

## 0.42.0

### Changed

- On model and facade 1.29.0 and runtime 1.38.0: a server operation's item
  error codes (`SVOIE-CODE-LST`, one `OperationItemErrorEntry` per code it
  reports for an item it leaves undone while the call succeeds).
- `:spec-operations`: a code an operation's text names counts as listed when
  it is in the operation's `errorCodes` or among its item error codes.

## 0.41.1

- No code change. On `tom_aibuild_base: ^0.49.0` (fixes in buildkit's checks
  and lock assessment); the release set's frozen-lock guard holds the lock to
  the newest compatible release.

## 0.41.0

### Added

- Specification checks: `:spec-text-references` (identifiers a text names),
  `:spec-operations` (the operation registry), `:spec-data-model` (entities,
  attributes, keys and relationships), `:spec-message-keys` (the key
  registry), `:spec-usage` (registry entries nothing reaches),
  `:spec-inventory` (the consistency round's inventory); `:spec-authorization`
  checks G (role lists), H (entitlements) and I (process roles); `:spec-lint`
  reports placeholders left in values.
- `:spec-check`: a project's scripted checks (`checks/scripted_checks.yaml`),
  D4rt scripts run on tom_aibuild_base's warm engine with the check API of
  `tom_som_dart_scripting`, and the rule sets bundled from `rule_sets/`,
  extended, overridden and disabled per project. The commands of one call
  share what they load.
- `:spec-regression` compares a run with the base release's frozen baseline
  and freezes the release's own; `:spec-derivation-check` reports a test
  mapped to no section; `:spec-impact-set` reports the size measure and keeps
  the analyst's part of `impact/evaluation.md`.

### Changed

- On model 1.28.0, runtime 1.37.0 and the facade 1.28.0 (reference fields,
  the actor inverse, the API style, reference aliases; a lookup's newest).
- `:spec-release-create` copies the base's test mapping and back-link index
  and dates the release document's first revision entry (`--date`,
  `--author`); the release tools read the release document with the
  release's documents; renditions declare their YAML's stamp.
- The slow commands are faster, their outputs unchanged.
- SDK minimum `^3.13.0`; `tom_aibuild_base: ^0.47.0`.

### Fixed

- `:spec-merge-driver`: the text fallback honours `git merge-file`'s result
  (exit 0 on a clean merge, 1 on conflicts, 2 when it could not run);
  `--check` reads the repository's local config only.
- `tomspecs :spec-data-model`: `uuidNotForeignKey` resolves a relationship's
  foreign-key attribute in the entity on the side its location names, so a
  uuid attribute sharing its id with another entity's foreign key is
  reported (runtime 1.37.0).

### Removed

- `tomspecs :gate-api-signatures`, with `tool/api_signature_set.yaml` and the
  exports `checkApiSignatures`, `ApiSignatureReport`, `ApiSignatureSet` and
  `apiSignatureSetPath`. The signatures an API summary quotes are held to the
  code by the rule `docs.api-signatures` of `buildkit :check`
  (tom_aibuild_base 0.45.0), over every package with summaries.
- `tool/standards/validate_standard.py`: `test/irspecs_emit_test.dart` checks
  the documents `:ir-emit` writes against the vendored meta-schemas with
  tom_aibuild_base's JSON Schema validator, without Python.
- `tomspecs :gate-dartdoc`, with `tool/dartdoc_build_set.yaml` and the exports
  `buildDartdoc`, `strayDoclinks`, `allowedDoclinkPackages`, `DartdocBuildSet`,
  `DartdocBuildReport` and `dartdocBuildSetPath`. The `dart doc` build of each
  package is the rule `dartdoc.build` of `buildkit :check`, enabled in the
  packages' `buildkit.yaml`.

## 0.40.0

### Changed — on tom_todo_model 8

The constraint is `tom_todo_model: ^8.0.0`. tom_todo_model 8.0.0 removed
`TomTodoScope.project`: a todo's scope names its projects in
`scope.projects` only (the `_ai` corpus was migrated with it, format
version 16).

### Fixed — the generated Dart facade's runtime floor

`:som-generate` writes `tom_som_dart_v0`'s `tom_som_dart_runtime` constraint
as `^<the runtime's own version>`, read from the runtime it is generated
against (`dartPackageVersion`), instead of `^<model version>`. The runtime is
versioned apart from the model, so the old floor let pub pick a runtime that
lacks API the facade calls (the `url` form-field parameter: `^1.25.0` against
a facade needing 1.35.0). A runtime whose pubspec declares no readable version
refuses the generation.

## 0.39.0

- `:spec-import-answers`, `:spec-fill-frem` and `:spec-mark-secondary`
  rewrite a value stored as a block scalar of any header (`|-`, `|`, `|+`,
  `|4-`, ...) in place, written back as `|2-`.
- The model's `Field(url: true)` reaches the meta (`url`) and all nine
  emitters; the static validator accepts it on a plain `String` field only.
  `:spec-normalize` unwraps a URL field's autolink (`urlField`) and lists a
  schematic URL on its worklist (`schematicUrl`); `:spec-lint` checks a URL
  field as the rendition writes it.
- `:spec-lint <doc.tomspecs.yaml>…`: a document's Markdown values, each in
  its canonical form, checked with markdownlint-cli2 against the shared
  `.markdownlint-cli2.yaml` rules (MD024 and MD041 left out), a form field
  after its label as the rendition writes it; each finding named by its
  document path and its line in the value (`FINDING`, `--json`).
- The commands of the document set refuse a document that does not decode
  (`refused` code `decode`, naming the file) instead of throwing.
- The renditions' lint scope is MD024 alone (SOM §11.1).
- `:spec-normalize <doc.tomspecs.yaml>…`: the one-time pass to canonical
  value Markdown (SOM §11.3) — the provenance notes in the reading notation,
  the review flag `___check here___ <why>` as `{>> check here: <why> <<}`,
  every Markdown value canonical — written through the staged write with
  its rendition, plain in a release in work too; a report per case and a
  worklist of what is left (`--worklist <file.md>`).
- `:spec-answers` lists the inline comment threads, each as one entry with
  its passage and each comment's author and time, unless `--no-threads` is
  given; `--counts` prints the threads too.
- A release folder of the initial development or a major has an idea folder
  `ideas/` for the idea documents its specification starts from:
  `:spec-release-create` writes it (its `README.md`) for `--kind initial` and
  `major`, never copying the base's, and `:spec-root-migrate` gives the moved
  release folder one, names it in the layout table and prints `IDEAS`; a spec
  root's idea documents are moved into it by hand, once.
- The generated Markdown passes the workspace's Markdown lint: the model
  outlines start their list at column 0 (`tom_specs_model_rules.md`
  §11.2.1), the IR's Markdown rendering and the facade READMEs write compact
  tables and fence languages, and the renditions and reports come from
  `tom_som_dart_runtime` 1.35.0.

## 0.38.0

- The citation gates' scan sets and the scan-set coverage list take in
  `tom_spec_engine_scripting` (its README, `doc/`, `lib/` and `test/`); the
  format, API-signature, dartdoc and doc-coverage sets name it.
- The release procedure publishes through `_bin/publishing/publish_staged.sh`;
  the exact `dart_style` pin is the clitool's one accepted dry-run warning.

## 0.37.0

- `:spec-root-migrate` relinks the links out of the moved folders as a second
  step: once the after-checks pass, the moved Markdown files' links that leave
  the moved folders are written relative to the moved file, to the same target
  (`relinked`). The first step stays staged as pure renames and the second is
  left in the working tree; `--commit` makes the two commits itself, by path in
  each repository (`commits`). `relinkMarkdown` takes `movedTo`.
- The C, C++, Go, Java, Python and Rust meta emitters write a form field's
  deprecated reason into the generated facades.
- The embedded SDK summary is rebuilt for analyzer 14.8; `tom_analyzer_shared`
  is taken at `^0.16.0`.

## 0.36.0

- Requires `tom_specs_model` and `tom_som_dart_v0` `^1.24.0`: the protocol
  features `saml2ServiceProvider`, `sharedSignals` and `openId4VpVerifier`.
  `:codespecs-validate` checks 40 and 41 read their hooks and reserved paths
  from `tom_code_specs` 0.20.0's catalogue, with the OIDC authorization
  server's nine optional hooks.
- `:model-json --target editor` and step 3 of `:editor-build` write the
  editor's `spec_model.json` into `tom_specs_document_editor`, the package
  that bundles it for every host.
- `:gate-extension-bundles` names `npm run codespecs:build -- --from-head` as
  the `tomspecs` binary's repack.

## 0.35.0

- `:spec-candidates-sync`: the plan that keeps a product's candidates group
  level with the specification's open scope — `--blueprint <file>
  --quests-root <dir> --quest <quest> --product <product>` with `--prm
  <file>…` (the released release documents), `--root`,
  `--blueprint-source`, `--plan-out` and `--json`. The plan is JSON
  `candidates-sync-plan/1.0`, its schema bundled
  (`schemas/candidates-sync-plan/1.0/`); nothing else is written. Exit 0
  without findings, 1 with findings, 2 a usage error or a refusal
  (`notBlueprint`, `prmInvalid`, `planInvalid`); `doc/release_tools.md`, The
  candidates sync.
- The todo snapshot of `:spec-dep-check`, `:spec-dep-update` and
  `:spec-candidates-sync` reads `title`, `description`, `group_kind`,
  `product` and `blocked_by`, and the file each todo is in.
- Requires `tom_som_dart_runtime` `^1.30.0`.

## 0.34.0

- `:spec-dep-check`: the dependency double check of a release, read-only —
  `--prm <file> --quests-root <dir>` with `--blueprint`, `--integration`,
  `--prm-set`, `--since` and `--gate`; the quests' todo files read with
  `tom_todo_model` (pointers resolved, archived and deleted siblings read, a
  file that does not parse a finding). Exit 0 clean, 1 findings, 2 a usage
  error; `--json` answers `{outcome, findings}` (`doc/process_checks.md`,
  Checking dependencies against the todos). New dependency: `tom_todo_model`
  `^7.1.0`, an approved crossing of the release set.
- The model 1.23.2: the release document's dependency changes are checked
  against `dependency-change` 1.2 (the entries' planning state: state,
  planned availability, the provider's release), bundled beside 1.0 and 1.1.
- `:spec-dep-update`: the dependency update of a release — plans what is
  to be filed per provider kind (written with `--plan-out`, JSON
  `dependency-update-plan/1.0`, whose schema `tomspecs` bundles and checks
  every plan against), back-syncs the filed todos, runs the double check,
  writes the entries' planning state into the `PRM` through the staged write
  (no change marks), and lists the proposals; `--applied` reads the
  extension's record of what it created. A candidate's provider release is
  read from `--provider-prm` or the provider's product folder below `--root`.
  Refused: `embeddedParse` (a YAML error inside the dependency changes),
  `embeddedSchema`, `revisionConflict`, `appliedInvalid`
  (`doc/release_tools.md`, The dependency update).
- `:spec-round-end` and `:spec-release-report` list the dependency update's
  planning writes apart from the specification's changes, never
  unattributed: the report's section `PLANNING` and data `planningWrites`. A
  report listing them declares `change-report/1.2`, checked against the
  bundled DocSpecs schema of that version; its data's JSON Schema is
  `change-report/1.1` (`schemas/change-report/1.1/`, published into
  `tom_binaries`, bundled beside 1.0). Every 1.0 report still validates.
- `:gate-shipped-paths` reads a `.pubignore` entry naming a file
  (`readPubignoreFiles`): a single workspace-bound test taken out of the
  archive that way is out of scope, as a `.pubignore`d directory already
  was.
- The model 1.23.1 (an external interface names its provider), regenerated
  into the nine languages. `:som-generate` raises a runtime's version to the
  model's and never lowers it: a runtime released past the model keeps its
  version (`alignManifestVersionContent`).

## 0.33.0

- `:spec-root-migrate`: a spec root in today's layout moved, once, into
  `releases/<version>/` — `documents/`, the phase folders, `gates/`,
  `quality/` and `checks/` with `git mv`; the initial development's release
  document written (kind and path `initial`, status `inWork`, the providers
  of `--providers`, the Blueprint's release values); the references to the
  moved paths rewritten in the spec root's README and under `--refs` (links
  and plain mentions); before- and after-checks (`:spec-validate`,
  `:spec-sync-report`, pure renames, no old reference left); staged, never
  committed.
- `relinkMarkdown` matches a percent-encoded target decoded and keeps its
  spelling and a trailing `/`; `MdRelinkMapping.move` maps one moved file or
  folder.

## 0.32.0

- The defect tools: `:spec-derivation-check` (every criterion and example
  has a mapped test, every mapped id exists, every category F item's
  clarification its regression test, no test derived from an item kind
  without a criterion place; the F4 report of the escape note's places),
  `:spec-red-green` (a defect item's regression tests on the base, in a git
  worktree, and on the release, repeated; the verdicts `red-green`,
  `notReproduced`, `redByCompileFailure`, `stillRed`, `unstable`; the
  evidence in `<release>/evidence/<item>/red_green.yaml` and `.md`, named in
  the `PRM`), `:spec-suite-check` (the tests mapped to clarifications are in
  the suite's testkit baseline and pass; a removal the release lists
  excused).
- Built on `tom_som_dart_runtime` 1.28.0 (`specCriteria`).

## 0.31.0

- `:spec-merge-driver`: the git merge driver of `*.tomspecs.yaml` (`%O %A
  %B %P`) over the three-way merge of `:spec-merge` — clean exit 0, conflict
  blocks `X-<n>` exit 1, change marks kept, heading change ids merged as
  sets, a side that does not parse merged as text by `git merge-file`;
  `--install` (`.gitattributes` and the clone's local git config, the
  renditions `merge=ours`), `--install-hook` (the opt-in local post-merge
  hook), `--check`, `--uninstall`, `--render-merged` (the renditions of the
  merged documents regenerated).

## 0.30.0

- `:spec-release-view`: a release's documents filtered by the features it
  delivers (`--later marked|omitted`, `--path`), rendered for the MD Browser
  beside the folder, never over a document of record.
- `:spec-release-notes`: the change set, delivered and not, and the
  base-to-release diff summary (DocSpecs `release-notes/1.0`, validated);
  an initial development lists the change set only.
- `:spec-trace`: from a change item (`--item`, own or taken-in) or a section
  (`--section`) to the sections, routed areas and IR documents, extract
  entries (`--extracts`), code (`--backlinks`), tests (`--tests-map`) and
  the recorded runs (`--evidence`), with the trace strip; a missing input is
  `notAvailable`, `--phase` makes later columns `notApplicable`.
- The schema `release-notes/1.0` (DocSpecs), bundled.
- Requires `tom_som_dart_runtime` 1.27.0.

## 0.29.0

- `:spec-major-baseline`: the history reset at a major — the baseline entry
  written into the revision history of every document of the new major's
  release folder (the release document included), the previous major's
  entries dropped once each is reachable from the previous release's tag
  (`git merge-base --is-ancestor` in `--repo`), the delivery record named
  from `--consolidation` or the previous `PRM`'s `DLR`; no change mark;
  idempotent; staged with the renditions regenerated. With
  `--clarifications` it writes the clarification merge's worklist (DocSpecs
  `clarification-worklist/1.0`, the mapped tests from `--backlinks` and
  `--tests-map`); with `--check-clarifications` it checks the documents
  after the merge (exit `1` with findings).
- The schemas `clarification-worklist/1.0` (DocSpecs and JSON), bundled.
- Requires `tom_som_dart_runtime` 1.26.0.

## 0.28.0

- `:spec-consolidate`: what the released releases of a major delivered,
  from `--releases` folders or `--tag <tag>:<folder>` read with `git show`
  (`--repo`); `--major` refuses another major's folder; `--out` writes the
  report (DocSpecs `consolidation/1.0`, the result in its embedded YAML
  section) and `<file>.yaml` beside it. Exit `1` with findings.
- The schemas `consolidation/1.0` (DocSpecs and JSON), bundled.
- `:spec-diff` and `:spec-merge` take `--repo <dir>`, the folder a
  `--<side>-ref` path is relative to (default the current directory), so a
  caller need not change the process's working directory; their tests no
  longer do, which raced the suites running beside them.
- `:spec-merge` no longer rewrites a fragment of ours the merge left
  unchanged.
- Requires `tom_som_dart_runtime` 1.25.0.

## 0.27.0

- `:spec-sync-check`: the shared sections checked against a partner
  product's release folder and the agreed versions, one verdict per section;
  `--result` (the result with its time), `--out` (a report), `--plan-out`
  (the candidates a difference files in each product, `--filed` naming the
  ones filed already). Exit `1` on differences.
- `:spec-sync-agree`: a synchronization point passed — the agreed versions
  written as extracts to `sync/<partner>/`, the point `agreed` or, with
  `--decision` (ours, theirs or a merged text per section), `decided`, the
  register entries' `agreedVersion` set, through the staged write; refused
  with differences and no decision, in a released folder (unless
  `--force-released`), or when the `PRM` moved.
- `:spec-rename-id` refuses to rename an id in a shared section unless
  `--shared-ok`, which updates our register entry and plans the partner's
  candidate (`--product` names us).
- Requires `tom_som_dart_runtime` 1.24.0.

## 0.26.0

- `:spec-replay`: another line's released release set up as a new patch
  release on a released release (`--items`, `--onto`, `--to`, `--version`,
  `--line`, `--select`, `--releases`) — the folder created as
  `:spec-release-create` creates one, one proposed change item per replayed
  item with `replaces: <version>:CHI-ITEM-<n>`, the version in its
  `replays`; with `--owe --release <folder> --items <folder>` the debt
  recorded in the release in work's `owedReplays`. Every refusal
  (`notReleased`, `productMismatch`, `alreadyTakenIn`, `wrongDirection`,
  `unknownItem`, `nothingToReplay`, `kindRefusesCategory`, `notInWork`,
  `prmInvalid`, the release folder's) writes nothing.
- The model 1.23.0 (the release part's `owedReplays`): the nine SOM
  languages regenerated, the stamp.
- Requires `tom_som_dart_runtime`, `tom_som_dart_v0` and `tom_specs_model`
  1.23.0.

## 0.25.0

- `:spec-merge`: the three-way merge of two specification versions —
  files, folders or git refs (never a checkout), per document and per
  section, conflicts left as `X-<n>` blocks, written over ours (fragments
  back to their files) through the staged write or into `--out`, with a
  Markdown `--report` and `--json`.
- `:spec-take-in`: another line's released release taken into a release in
  work as marked changes naming its qualified items, `takenIn` recorded, the
  document-set checks run, the overlap with the impact set reported; every
  refusal (`noBase`, `pastPhase3`, `notReleased`, `wrongDirection`,
  `baseMismatch`) writes nothing.
- The documents a merge or a take-in writes are all encoded and verified
  before the first is written.
- Requires `tom_som_dart_runtime` 1.22.0 and `tom_analyzer_shared` 0.15.0.

## 0.24.0

- `:spec-change-set`: the change set of a release written — change items
  added, taken, removed, dropped and moved in its `PRM`, from an `--ops`
  file or one shorthand, all or nothing, refused per operation with a code;
  the staged write, refused when the document moved since
  `--expected-revision`. No change marks are written.
- `doc/index.md`: its tables' delimiter rows are padded (markdownlint
  MD060).
- Requires `tom_som_dart_runtime` 1.21.0.

## 0.23.0

- `:spec-section-history`: one section's history through a release from its
  round reports.
- `:spec-diff`: the semantic diff of two specification versions (files,
  folders, git versions or nothing).
- `:spec-impact-set`: a release's impact set from the impact walk and the
  change analyst's verdicts; `:spec-impact-walk --documents` walks a release
  folder's `documents/`. The clitool depends on `tom_specs_model` for the
  CodeSpecs area catalogue.
- `:spec-release-report`: the change report of a release — its round reports
  in order, the base-to-release report, the completeness check
  (`escapedChange`), the generated artefacts as the git diff from the base
  release (extracts entry by entry, IR, code and tests) and the index. The
  DocSpecs schema `change-report/1.1` (the release's index) is bundled.
- Requires `tom_som_dart_runtime` 1.20.0.

## 0.22.0

- `:spec-round-end --release <folder> --from-commit <commit> --out <step
  folder>`: the end of a review round of a release in work
  (`tom_specs_release_cycles.md` §RCY-MRK-RND). The release's documents are
  read as they are now and as they were at the round start (`git ls-tree`,
  `git show`), compared value by value (`compareSpecVersions`), and the round
  change report `<round>.change-report.md` (DocSpecs `change-report/1.0`) is
  validated and written into the step folder; then every release change mark
  is removed and the documents and their renditions are written back
  (staged, `--expected-revision`). `--round`, `--step`, `--prm`,
  `--report-only`, `--stage-folder`, `--dry-run`, `--json`; refusals
  `notInWork`, `reportExists`, `commitMissing`, `pathMissing`,
  `revisionConflict` among others. The initial development writes its round
  report too, attributing no change (`tom_specs_release_cycles.md`
  §RCY-MRK-BND).
- The `change-report` schemas this package owns, in
  `schemas/change-report/1.0/`: the JSON Schema of the report's embedded
  section (`change-report.schema.json`, published into `tom_binaries`) and
  the DocSpecs schema of the report. `tool/bundle_schemas.dart` takes several
  schema folders and bundles DocSpecs schemas beside the JSON Schemas
  (`tomSpecsBundledDocSpecsSchemas`); `tomSpecsSchemaResolver` resolves over
  the runtime's and the binary's bundled schemas.

## 0.21.0

- Built on tom_specs_model, tom_som_dart_runtime and tom_som_dart_v0 1.18.0
  and tom_specs_core 0.5.8; the model stamp records model 1.18.0.
- The fifteenth root `PRM` in the outliner, the static validator (projection
  invariants concern projections only, `REFERS-TO` counts a root's
  `checkedWith` documents, the invariant `TEST-FACET`) and the generators.
- The embedded content type: checked by the static validator, carried by the
  meta, the schema generator and the nine meta emitters; the
  `dependency-change` schema bundled in the binary.
- `Field.deprecated` in the meta, the model JSON and the Dart, TypeScript and
  JavaScript meta emitters; `:spec-validate` reports filled deprecated fields
  as warnings (`WARNING [deprecatedField]`, the JSON's `warnings`).
- `:spec-prm-migrate`: the Blueprint's deprecated release fields moved into a
  release document, with the texts a person moves listed.
- `tom_doc_specs` ^0.5.2.

## 0.20.5

- Built on tom_som_dart_runtime and tom_som_dart_v0 1.13.9; the model stamp
  (`tool/model_surface.stamp.json`) records model 1.13.9. No change of its own.

## 0.20.4

- Built on tom_som_dart_runtime and tom_som_dart_v0 1.13.8 (`somWriteStamp`).
- `:spec-status <spec-root>` writes the specification status matrix to
  `<spec-root>/quality/status.md` (qr25): every document's place in the
  document quality sequence (draft, review, verification, acceptance) with its
  open annotations, last review round and phase gate, and per phase the
  documents accepted and the latest report of each gate. Derived each run,
  nothing stored; `--summary` prints the lines a commit message carries.
- `:spec-status` counts a step folder of the document's phase holding a
  `revision.md` (the commit the documents stood at when the step began) as a
  round the document went through, besides the older folders holding a copy
  (qr27: step folders hold no copies).
- The document-set writers (`:spec-backfill`, `:spec-derive-fields`,
  `:spec-prefill`, `:spec-rename-id`) take the stamp from `somWriteStamp`: an
  older stamp is kept, a stamp this model may not write is refused
  (`notEditable`) instead of written back (qr28).
- `:gate-extension-bundles`: which of the VS Code extension's bundled copies
  of ai_build (the SOM TypeScript packages, the CodeSpecs resources, the
  `tomspecs` binary) are behind ai_build's HEAD, with the repack command for
  each (qr29).
- `executables: tomspecs`: `dart pub global activate tom_specs_clitool` puts
  the `tomspecs` command on the PATH; the README's Installation section says
  how (qr30).

## 0.20.3

- Built on tom_som_dart_runtime and tom_som_dart_v0 1.13.7 (`derivedChangePending`,
  the section import, the run date of backfill's derived copies,
  `somMetaNodeDiff`'s form-field flags).
- `:spec-import-answers --section <path|anchor>` imports the edits of one
  section — form fields, list items, headlines — and refuses an edit outside
  it (sauvoc8); the YAML keeps its layout where its values did not change
  (`keepYamlLayout`, shared with the document-set writers).

## 0.20.2

- The document-set writers (`:spec-derive-fields`, `:spec-backfill`,
  `:spec-prefill`, `:spec-rename-id`) render the rendition of record within
  the record's set (the given documents plus every `*.tomspecs.yaml` beside
  the record), and write the `--stage-folder` copy relinked to the record's
  folder (uamsau11). `:md-relink`'s help states that locations are paths
  from the working directory.
- `:spec-validate` holds a `@SummaryOf` summary to its own instance's detail
  list (tom_som_dart_runtime 1.13.6, uamsau12).
- Requires tom_som_dart_runtime and tom_som_dart_v0 1.13.6.

## 0.20.1

- `:spec-required-fields` reports `ISO25010` findings: an ISO/IEC 25010
  characteristic the Blueprint's cross-map (`I25CV`) has no entry for, or two
  (sauvoc4); the summary line counts them (`iso25010 <n>`). Documented in
  `doc/process_checks.md`; the G2 gate checklist names it (`G2-NFR-4`).

- The static tier reads a `countOf` target scoped `../` (beneath the parent of
  the section holding the form) beside `./` (`REFERS-TO`,
  `test/count_of_scope_static_test.dart`); model 1.13.5 uses it for
  `DIGRSU.recipientCount` (`../DSRC`) and `WOSUTA.totalWorkflows`
  (`../CUWF`), checked on the real model by `derived_values_test.dart`
  DV-4/DV-5 (sauvoc3).
- `:gate-shipped-paths`: a line ending in `// shipped-path: not a path`
  (`notAPathMarker`) is not scanned — a `../` string naming a document place,
  not a file. The README states the gate's real scope (`test/` included).
- Requires tom_som_dart_runtime and tom_som_dart_v0 1.13.5.

## 0.20.0

- Renditions link their document set (sauvoc1a): every command that writes
  a rendition (`:spec-render`, `:spec-validate --markdown-out`,
  `:spec-readable`, `:spec-import-answers`, `:spec-fill-frem` and the
  document-set writers) renders a document with the other
  `*.tomspecs.yaml` beside it — links by file name alone, and only to
  sections the other document holds (`renderInDocumentSet`,
  `tom_som_dart_runtime`'s `renderSpecDocumentSet`).
- `:md-links [--dead]` lists a Markdown file's links (and the dead ones);
  `:md-relink --map <name>=<location>` or
  `<old-location>/<name>=<location>` moves them when a document moves.
- Model 1.13.4 (uamsau9): a test scenario's `acceptanceCriterionRef` is a
  reference list; `:spec-validate`, `:spec-derive-fields`, `:spec-backfill`
  and `:spec-sync-report` take several criteria
  (`test/acceptance_criterion_refs_test.dart`). The reviewer and editor model
  assets, the D4rt bridges and `tool/model_surface.stamp.json` regenerated.
- Requires tom_som_dart_runtime and tom_som_dart_v0 1.13.4.

## 0.19.0

- Test: `docspecs_readback_test.dart` pins that tom_doc_specs reads the table
  rendition of the Meridian Blueprint as it reads its `Field:`-line rendition
  (the same findings, sections and field values; 05c_rdv4), and the full
  table rendition — qualified anchors, `linked` markers, generated parts — as
  well (tom_doc_specs 0.4.3).
- Requires tom_doc_specs 0.4.3, tom_som_dart_runtime and tom_som_dart_v0
  1.13.3, tom_specs_core 0.5.3.

- `:spec-sync-report` and `:spec-backfill` compare and level the
  requirements' dependency rows between the Blueprint and the RSP (model
  1.13.3, `tom_som_dart_runtime`'s link-row comparison; uamsau4).

- `:spec-blueprint-coverage`: the Blueprint's upper-level lists held to the
  lower levels they sum up — every requirement in one in-scope item, the
  access handlers declared and used, operations and screen actions naming each
  other (`checkBlueprintCoverage`, uamsau3). Model 1.13.2 regenerated
  (`:som-generate`, `tool/model_surface.stamp.json`), the reviewer and editor
  model assets with it.

- The document-set writers (`:spec-derive-fields`, `:spec-backfill`,
  `:spec-prefill`, `:spec-rename-id`) change only the places they derive or
  carry: the new YAML keeps the file's own layout everywhere else — key order,
  scalar styles, comments, empty list headers, the model-version stamp
  (`mergeYamlLayout`, the Dart twin of the extension's `yamlLayoutMerge.ts`). A
  marked derivation on Tom UAM's RSP no longer rewrites the whole document:
  its diff holds the 129 derived rows only, where it reformatted more than
  7,000 lines before (uamsau2).

- Model 1.13.1 regenerated (`:som-generate`, `tool/model_surface.stamp.json`):
  the requirements' `@ExtractsLinks` reads every requirement class's
  description. With `tom_som_dart_runtime` 1.13.1, `:spec-validate` and the
  document-set commands resolve a requirement named by its headline number
  (`FR-74`) in a description, so Tom UAM's `namedInText` rows are no longer
  stale (uamsau1).

- `:spec-validate`'s instance tier, `:spec-sync-report`'s document findings and
  every command reading `validateDocument` report the link checks of the
  document (SOM §9, phases 9 and 10), each finding once.
- The model reader writes a map argument as a JSON object and a constant object
  of a `tom_specs_core` class as a JSON object of its fields (declaration
  order, nulls left out, defaults written), enum values qualified;
  `@Form`'s `fields` stays the empty list. An argument it cannot write stops
  the generation (`UnserializableAnnotationArgument`, naming the class, the
  member and the argument) instead of vanishing from the meta.
- The exporter writes the form-field keys `derivedFrom`, `inverseOf` and
  `summaryOf` after `rankOf` (`FormFieldInfo` gains them), enum values as bare
  constant names. The regenerated metas of the current model are unchanged.
- The static validator checks the link vocabulary of `tom_specs_core`
  (`@SyncedWith`, `@SummaryOf`, `@DerivedFrom`, `inverseOf:`,
  `@ExtractsLinks`): `tom_specs_model_rules.md` §10.2 invariants
  `SYNC-PLACE`, `SYNC-ANCHOR`, `SHARED-COVER`, `SHARED-ONE-HOLDER`,
  `SHARED-ANCHOR`, `SUMMARY-LINK`, `DERIVE-SOURCE`, `DERIVE-ACYCLIC`,
  `INVERSE-PAIR` and `EXTRACT-LINK`, with one place resolver
  (`lib/src/link_invariants.dart`). `SHARED-COVER` is a warning, once per
  `@DetailedIn` without a `@SyncedWith` beside it (132 on the model today).

## 0.18.0

- `tomspecs :spec-mark-secondary <doc> [--under] [--kinds] [--reflow]
  [--all] [--write]`: the marker tool, writing a document's secondary prose in
  the reading notation in place (process_checks.md, *Marking secondary
  prose*).
- `tomspecs :spec-readable <doc> [<out.readable.md>] [-drop:…] [-unmark:…]
  [-appendix:…] [--appendix-references] [--heading-divs]` writes a readable
  rendition, and `--merge-onto <doc> <edited.readable.md> [--base] [--write]`
  merges an edited one back (process_checks.md, *Readable renditions and the
  merge back*).
- `bin/tomspecs.dart` is the package's only entrypoint: every tool is a
  `tomspecs` command (README, "The `tomspecs` binary"), and the old `bin/`
  entrypoints are removed. The run functions and option parsers are in
  `lib/src/commands/`; output and usage lines name the commands
  (`spec-validate: …`, `Usage: tomspecs :codespecs-validate …`). JSON outputs
  are unchanged.
- The generated SOM packages, `spec_ops.g.dart`, the registry test suites and
  the spec-tree baseline name the `tomspecs` command that writes them
  (`tomspecs :som-generate`, `:app-registry-tests`,
  `:gate-spec-tree-duplication`) instead of the old entry points.
- `irspecs map --mapper dart-tom` formats in-process with `dart_style`, linked
  in and pinned to the SDK formatter's version (3.1.13), so a compiled
  `irspecs` maps to Dart with no Dart SDK; the `TOM_DART` / `PATH` lookup is
  gone. `test/dart_style_pin_test.dart` holds the pin to the SDK's
  `dart format --version`.

## 0.17.0

- IR Specs server mappers (Go, Java + Spring Boot, C# + ASP.NET Core,
  TypeScript/Hono): an entity's keys, foreign keys and indexes from
  `@CsTableKey` / `@CsTableIndex` (`irspecs_ir.md` §8, §11.3, §12–§14); tenant
  tables (`@CsTable(tenancy:, tenantField:)`); the CE-CF holders' defaults
  written as the server's own configuration, `tenancy.isolation` included.
- The mappers read a catalogue value written as an enum constant
  (`CsDataClassification.internal`) as well as a string.
- `irspecs map --mapper dart-tom`: a Dart SDK is a prerequisite of generating
  Dart. From a compiled binary the mapper finds `dart` through `TOM_DART` (the
  executable or the SDK folder), else `PATH`; with neither it exits 1 naming
  both.
- `irspecs emit --spec <document> --unit <id>` writes the standards a
  generation unit's register entry names (`emitters`, `irspecs_ir.md` §10).
- `validate_codespecs`: check 45, a `@CsTable` entity binds its table with
  `@TomDbTable` (and a tenant table with `@TomTenantTable`); check 46, a
  repository's key type is its entity's primary key; check 47, every
  `@CsCompletion` names a rule of the register and carries the rule's value
  (AC-1, AC-3 to AC-5; `codespecs_derivation_contract.md` §2.10, §3.3.1,
  §3.3.4). Forty-seven checks.
- Coverage gaps (`codespecs_derivation_contract.md` §2.11): the run's record of
  the facts CodeSpecs has no place for, check 35's `leaveAsIs` exemption and
  `validate_codespecs --record-gaps`.
- Requires `tom_som_dart_runtime` / `tom_som_dart_v0` ^1.12.0.

## 0.16.0

- `irspecs map --spec <document> --unit <id>` writes one generation unit's
  package, and an IR file may carry `units` (`irspecs_ir.md` §8.1).
- `irspecs emit --standard <openapi|jsonschema|icu|asyncapi>`: OpenAPI 3.1,
  JSON Schema 2020-12, ICU MessageFormat and AsyncAPI 3 emitters, each listing
  what its standard cannot express (`irspecs_ir.md` §10).
- Mappers: the TypeScript mappers `ts-shared`, `ts-react-client`,
  `ts-react-native-client` and `ts-hono-server` with a mergeable workspace root
  (§11, §11.2); the Go server mapper `go-server` (§12); the Java + Spring Boot
  server mapper `java-spring-server` (§13); the C# + ASP.NET Core server mapper
  `csharp-aspnet-server` (§14).
- Requires `tom_som_dart_runtime` / `tom_som_dart_v0` ^1.10.0
  (`specGenerationUnits`).
- `validate_codespecs`: checks 42–44 (`codespecs_derivation_contract.md`
  §3.3.11) — every `@CsTableKey` / `@CsTableIndex` column is a `@CsColumn` of
  its table and foreign-key arguments sit on a foreign key; a foreign key's
  target is a `@CsTable` with the referenced columns (or its primary key);
  every `@CsTable` has exactly one primary key. Forty-four checks.
- `codespecs_areas`: the default mapping path follows `tom_core_codespecs`
  into `tom_ai/ai_build`.

## 0.15.0

- IR Specs (`tom_core_codespecs/doc/irspecs_ir.md`): the language-neutral
  intermediate representation of a CodeSpecs trio. `bin/irspecs.dart`:
  `irspecs from-codespecs` writes one `<CE-CODE>.ir.yaml` per area plus
  `package.ir.yaml`; `irspecs map --mapper dart-tom` writes the trio back
  through the Dart + Tom mapper and `dart format`, byte-equal on both Meridian
  trios. The library (`lib/src/irspecs/`, summarised in
  `doc/api/api_summary_irspecs.md`): the document model and its YAML form, the
  step language for form-3b bodies (rules B1–B8, validation S1–S5) and the
  mapper; the JSON Schema is `tool/irspecs_ir.schema.json`.
- `validate_codespecs --ir` runs the forty-one checks on an IR document set
  with the trio's report; `--regenerated-ir` gives check 31 a second IR run.
- The release-drift gate no longer counts dot-named paths, which pub never
  ships.
- The structural accessors reserve `units`, the SOM member every section
  carries from model 1.9.0; the C and C++ facade Makefiles rebuild a facade
  object when a runtime header changes.
- Depends on `tom_som_dart_runtime` and `tom_som_dart_v0` 1.9.0.

## 0.14.1

Fixes found by the first run of the suite on Linux and Windows hosts that had
never built the model.

- Windows paths: `validate_codespecs --backlinks`, its findings and the
  extract keys, the doc-coverage report, the documentation-build link scan
  and the §10.2 citation corpus write `/`-separated paths on every host; the
  analyzer is given normalized paths (doc coverage, model freshness).
- The model-freshness fingerprint hashes the model sources plus the committed
  model version (`tom_specs_model/pubspec.yaml`), no longer the per-host,
  uncommitted `version.versioner.dart`, so it is reproducible on a fresh
  checkout; its file set is sorted by the `/`-separated name. New
  `readCommittedModelVersion`; `readModelVersionStamp` refuses a stamp whose
  version differs from the pubspec (left from an earlier build).
- `check_format` names a package that was never resolved (no package config)
  instead of reporting its files as unformatted, and runs the formatter in
  batches under the Windows command-line limit (`formatBatches`).
- `createAnalysisDriver` refuses a package that declares dependencies but was
  never resolved (`UnresolvedPackageException`): analysing it resolved none
  of its imports, so the generators emitted facades with no document roots
  without saying why.

## 0.14.0

- `bin/spec_checks.dart`: the TomSpecs process checks on any project's
  document, one subcommand each — `validate`, `import-answers`,
  `accept-marks`, `required-fields`, `question-register`, `feature-register`,
  `project-idea-coverage`, `authorization`, `coverage` — over the runtime's new
  `spec_checks.dart` library. A project's data is read from
  `<spec-root>/checks/`; the model is the embedded one of `tom_som_dart_v0`.
  See `doc/process_checks.md`.
- `tom_som_dart_runtime: ^1.8.1`, `tom_som_dart_v0: ^1.8.0`.

## 0.13.0

- `tom_analyzer_shared: ^0.13.0` (from ^0.12.0): a cached bundle is named by
  its dependency closure, so no run deletes a bundle another run links
  against. The CLI uses only `GroupedPackageBundleBuilder` and the embedder
  lookups, which 0.13.0 leaves as they are.
- `tool/dartdoc_build_set.yaml` lists `tom_som_dart_v0`; the README and
  `doc/gates.md` say so.
- `analyzer: ^14.7.0` (from ^14.1.0), with the embedded SDK summary rebuilt
  on Dart 3.13 / analyzer 14.7 (analyzer 14.5 and 14.7 cannot read each
  other's summaries; Flutter 3.47.9). A host still on an older SDK now fails
  at resolution rather than reading a summary it cannot decode.
- `tom_analyzer_shared` 0.12.0 (from ^0.8.0): summaries are built with
  Flutter's `dart:ui`, the summary cache is keyed by the analyzer's data
  version, and a bundle is cached only when it is complete (0.12.0 fixes
  bundles missing types when two processes filled one cache partition).

## 0.12.0

- On analyzer 14: `analyzer: ^14.1.0` and `tom_analyzer_shared: ^0.8.0` (from
  ^10 and ^0.7.2). The model reader, the API-signature and doc-coverage gates
  and the CodeSpecs reader follow analyzer 14's AST (one node per formal
  parameter with its default clause, `NamedArgument`, declaration bodies and
  name parts); the embedded SDK summary is regenerated, since an analyzer-10
  summary cannot be read by analyzer 14. Outlines, the spec-ops registry and the
  SOM generation are byte-identical to the analyzer-10 build.

## 0.11.0

- `extract_answers`: a review round's answers, comments and, optionally, open
  questions and inline marks, written as a step folder's `answers.md`
  (SOM §11.9.7). It takes one or more documents (fragments of one root are
  assembled; roots are grouped in the order given) and options `--path`,
  `--open`, `--marks`, `--counts` and `-o`. It fails on a malformed
  annotation. `resolveSpecDocumentRoot` is public.

## 0.10.1

- The section-citation gate also reads `tom_doc_specs/lib` and
  `tom_doc_scanner/test`, which now cite SOM §11.9 (review annotations).

## 0.10.0

- `generate_registry_tests`: generates the registry part of an application's
  test suite from its specification — operations by role, custom handler,
  error code and control, screens by role with refused actions hidden — as
  committed, formatted Dart test files over an application-owned
  `RegistryTestHarness`; cross-checks the registries in both directions;
  `--check` reports a removed case or a stale suite.

## 0.9.0

- Requires `tom_specs_core` 0.4.0. The model reader and meta export carry
  `Field.multiple`; the static tier rejects `multiple` without `refersTo`.

## 0.8.2

- `validate_codespecs` check 8 knows `@CsJob`'s `interval` arm: `interval`
  and `intervalAnchor` are its slots and no other arm's.

## 0.8.1

- The static tier rejects a form that declares one field name twice; the
  generated accessors of every runtime would otherwise collide.

## 0.8.0

- Requires `tom_specs_core` 0.3.0 and the 1.6.7 model chain.
- The model reader and meta export carry `Field.productOf` / `Field.rankOf`;
  the static tier (invariant `REFERS-TO`) checks that every operand and rank
  key is a numeric or enum field of its form or a sibling form, and accepts
  `./`-scoped `countOf` targets.

## 0.7.0

- Requires the 1.6.1 model chain (`tom_som_dart_runtime`, `tom_som_dart_v0`)
  and `tom_specs_core` 0.2.3.
- `validate_codespecs` checks 38–41: protocol bindings resolve
  (`@CsOperationBinding`), and framework protocol-feature hooks are complete and
  never re-declared as endpoints (`csFeatureHooks` / `csFeatureReservedPaths`,
  read from `--cs-vocabulary`).
- `Field.code` flows into the exported meta (`code: true` on a `formFields[]`
  entry, omitted when false) and into every language's generated form-field
  meta, so each runtime's markdown codec can write the value as a code span
  (SOM §11.4 rule 8). Requires `tom_specs_core` 0.2.3 and the 1.6.1 Dart chain.

## 0.6.0

- Requires the 1.5.0 model chain (`tom_som_dart_runtime`, `tom_som_dart_v0`).
- The exported spec-model meta carries `modelHash`, the sha256 of its canonical
  content without the build keys (`specModelContentHash`), so a consumer can
  tell a changed model under an unchanged version. `validateSpecModelMeta`
  refuses a `modelHash` that does not match the content. A canonical
  `generate_som` run records hash and version in `tool/model_surface.stamp.json`
  and warns when the hash moved but the `tom_specs_model` version did not
  (`modelChangeWithoutVersionBump`).
- `validate_spec` reports a schema finding's document path and section id.
- `tool/verify_published_tests.sh --preflight` runs every release member's own
  suite on the local tree before a publish; the README carries the release
  procedure.
- The schema generator lets a `@Reference` list's container admit the item
  types its element class is owned under elsewhere.
- The default suite gained the archive-ignore gate
  (`lib/src/pub_archive_ignores.dart`): every release member is dry-run
  published, and no tracked file may be dropped from its archive.
- The README records the package as the exception to the `tom_build_base` CLI
  rule.

## 0.5.0

- The model reader and JSON export carry `Field.countOf` into the meta, and the
  static validator checks its targets under invariant `REFERS-TO` (a
  list-element class; a filter field the class declares, an enum value it
  has).

- `validate_spec` takes several fragments of one document: each is decoded,
  they are assembled (`SpecDocument.assemble`; an overlap is a decode-tier
  finding and stops the other tiers), and the schema and instance tiers judge
  the assembly, so cross-fragment references are no longer reported dangling.
  `--assembled-out` writes the assembled document.

- `validate_spec` validates any project's TomSpecs document — a
  `*.docspecs.yaml` or a SOM-rendered `*.md`, any of the fourteen roots,
  detected or named with `--root` — on three tiers that all run: decode, the
  DocSpecs schema over the rendition, and `validateDocument`. `--markdown-out`
  writes the rendition; `--json` gives the report in `validate_codespecs`'
  shape. Depends on `tom_som_dart_v0` for the embedded model and schemas.
  Documented in `doc/validating_a_document.md`.

- `validate_codespecs --json` writes one versioned JSON report (format
  `codespecs-validation`): inputs, unrun checks, excluded areas, and per
  violation its check, title, defining section, severity, file, line, token,
  area and message. `CodeSpecsViolation` gains `token` and `area`, set by checks
  34–36. The text report is unchanged.
- `validate_codespecs --backlinks` writes the trio's back-link index (format
  `codespecs-backlinks`): every declaration with its `@CodeSpec` id and source
  tokens, its `@DocSpec` tokens, locus, file and line.
- The command moved into `lib` (`runValidateCodespecs`) and compiles with
  `dart compile exe` into a standalone binary; a test compiles it and runs it
  with no SDK on `PATH`.

- `bin/codespecs_areas.dart` also transcribes the Stage-A gate tables of
  `codespecs_prompt.md` §4.4.2 (A4's required arguments, with their
  *Resolves to* and *Applies when* columns) and §4.5 (A5's carriers) into the
  catalogue's `gate` block (`--prompt` names the document). A test holds every
  row to the generated model.

- `validate_codespecs` reads extracts and the gate record through the SOM
  runtime's `CodeSpecsExtractSet` instead of a reader of its own. The
  gate-record entry may carry a `note:`; an unknown key in it is now an error.

- `bin/codespecs_areas.dart` transcribes the `codespecs_mapping.md` §4.4.6
  step table into the catalogue's `steps` array, cells verbatim, and checks
  the step ↔ area relation in both directions; `--check` covers it.

- **The TypeScript and JavaScript facades carry a DocSpecs schema accessor**
  (`SomScriptSchemasEmitter`): `somDocSpecsSchema(id)` in
  `<package>_schemas.ts` / `.js`, embedded like Dart's, exported as
  `<package>/schemas`, with `<package>/schemas/*` opening the shipped files.
- **The TypeScript facade takes its runtime as a peer dependency**, linked for
  its own build by a `file:` devDependency. A `file:` dependency travelled into
  the `npm pack` tarball and left a symlink in a consumer's installed tree;
  the two tarballs now install side by side with none.
- **The model JSON export honours a class-level `@Form`.** A class's `content`
  member is exported as a form carrying the class's form fields, as
  `tom_specs_model_rules.md` §5.3 states and the DocSpecs schema generator
  already did. All 73 such classes reached the nine runtimes as plain text, so
  a document could satisfy the schema tier or the instance tier, never both.
- **`@ContentType('description', …)` is prose.** The schema generator gives
  `text` and `description` no `format` (`proseContentTypes`); `description`
  used to become a format, which made the validator demand a fenced code
  block around a sentence.

## 0.4.0

- **`bin/check_som_parity.dart`** — asks whether a capability reached all nine
  SOM planes, not only whether the planes agree, with deliberate asymmetries
  recorded in `tool/som_parity_exceptions.yaml`.
- **Documentation-generator provisioning**: `tool/provision_doc_generators.sh`
  reports (and on `--install` performs) the toolchains the eight API-reference
  generators need, sharing its PATH rules with the reference driver through
  `tool/lib/doc_toolchain_path.sh`. pdoc is required on Python >= 3.13.
- `check_release_drift.dart` honours `.pubignore`: a path that never reaches
  pub.dev is not unpublished change. It also reads a `published_from:` record
  (version + commit) and measures from the commit a version was actually
  published from, so a change that landed between the bump and the publish is
  not reported as unpublished for the life of the version.
- `tool/release_set.yaml` is no longer shipped: it records this workspace's
  releases, and shipping it made every recorded acknowledgement drift the
  package that holds it.
- Section-citation, doc-coverage and invariant-correspondence gates refined;
  `tool/doccov.py`, the documentation campaign's Python counter, is retired.

## 0.3.2

- **`tool/verify_published_tests.sh` — run every release member's shipped tests
  from its pub.dev archive**, against hosted dependencies, in a directory with
  no workspace siblings. It downloads the archive rather than rebuilding one
  from `git ls-files` minus `.pubignore`: a reconstruction re-implements pub's
  packaging rules and would hide the case that motivated it — fixtures
  untracked in git, so absent from the archive while present in the workspace.
- A **release step**, not a standing gate, and it refuses to start while
  `check_release_drift.dart` is red. The archive's tests are only meaningful
  against the archive's dependencies; a local tree run against published
  siblings reports stale-publish drift as a test failure, which teaches a reader
  to ignore the check.
- Its first run found `tom_specs_model` shipping three test groups that read a
  workspace sibling and crashed for a consumer.

## 0.3.1

- `bin/check_release_drift.dart` gains the option surface every entrypoint in
  this package carries (`--manifest`, `--container-root`, `--verbose`,
  `--help`), and the README row documents it. Caught by this package's own
  `entrypoint_options_test`, which requires every entrypoint to declare
  `--help` and every README row to cite only options the entrypoint really
  has — 0.3.0 shipped the tool with no `ArgParser` at all.
- The first thing the new gate reported was this package: 0.3.0 was published
  and then two files changed. That is the loop it exists to close.

## 0.3.0

240 files, +34,604 lines since 0.2.0 — the largest drift in the release set,
and it is mostly gates and generators rather than new surface.

- **Two new generated accessors** (SOM §10.3): `SomDartSchemasEmitter` writes
  the fourteen embedded DocSpecs schemas as `somDocSpecsSchema(id)`, and
  `bin/codespecs_areas.dart` now writes a Dart accessor beside the area
  catalogue JSON. Both close the same defect the whole-model accessor closed:
  a package-relative read returns nothing in an AOT binary and does not say so.
- **The model's value enums are bound**, and the generators carry them through:
  `enums:` and `modelLabel:` reach `DocSpecsSchemaGenerator` from all nine
  language generators, Go emits a defined type over string and Rust a real
  `enum` with `as_str`/`from_token`.
- **`somReachableEnums` and `somEmittedSurface`** consolidate rules that had
  been written out once per emitter — nine byte-identical copies of the
  reachability walk, eighteen of the root filter — and eight of the nine enum
  copies were collecting a field kind the model never declares, so eight
  facades emitted no enum at all.
- **New standing gates**, all in the default `dart test` run: three citation
  gates plus the scan-set coverage check that keeps their subject closed, the
  formatting gate, the release-closure walk, the release-**drift** report added
  in this release, the model-freshness stamp, invariant correspondence, the
  doc-coverage ratchet, the `spec_ops` coverage checks, the spec-tree
  duplication ratchet and the shipped-script path gate.
- **`spec_ops.g.dart`** gains the `connect:` binding for all thirteen
  projection roots, so a projection re-points onto the live document instead of
  serializing default-constructed sections.
- The package is documented, formatted under the tall style, and its README is
  the CLI reference.

## 0.2.0

- SOM generators emit the format-3 CodeSpecs extractor across all nine
  runtimes (headlines + instance ids); the areas catalogue gains CE-EN, the
  `domainEnum` member kind's extract home (27 areas).
- CodeSpecs validator: extract-reading checks extended (`cs_extract`,
  `cs_checks`); packaging updates for the Python, Go, Java and Rust targets.
- Depends on `tom_som_dart_runtime` ^1.1.0.

## 0.1.0

- Initial development release (pub.dev 0.x channel, BSD-3-Clause).
