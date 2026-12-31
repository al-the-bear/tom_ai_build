# Changelog

## 0.5.11

- `@SameAs`'s documentation no longer names the acceptance criteria as its
  example: the model's acceptance-criteria summary names its criteria by
  reference (`@SummaryOf`) since tom_specs_model 1.30.0. A summary that
  states its elements in short and names them is a `@SummaryOf` list, not a
  copy.
- Its `buildkit.yaml` switches on buildkit's `dart.format-package`.

## 0.5.10

- `DerivedFrom.lookup(newest: '<row field>')`: the row whose field holds the
  highest version wins, whatever the list order (the header's version, date
  and author follow the newest revision entry); several matching rows are
  then no finding. A place derived with `newest` follows the revision history
  and is written plain in a release in work.

## 0.5.9

- `Field(url: true)`: the field's value is a URL — stored bare, never
  normalized as value Markdown (SOM §11.3), written by the markdown rendition
  as an autolink and read back bare (SOM §11.4). Only on a `String` field, not
  with `code` or `refersTo`.

## 0.5.8

- `Field(deprecated: '<why and where the value belongs now>')`: a form field
  kept in the model so documents that fill it still read, but closed to new
  values. The writers refuse a non-empty value for it, and the validation of a
  document reports a filled one as a warning.

## 0.5.7

- Two class markers for the examples-and-criteria facet of `tom_specs_model`:
  `@TestBasis()` marks an item kind tests are derived from, `@TestFacet()` a
  place that states behaviour precisely enough to derive a test. The model's
  static validator requires every `@TestBasis` class to carry a member whose
  class (or list element class) is a `@TestFacet` (invariant `TEST-FACET`).

## 0.5.6

- `@ContentType` gains the named arguments `mediaType`, `schema`, `shape`
  (`list`, `map`, `value`) and `itemKey`, used with `type: 'Embedded'`: the
  section's content is a YAML value checked against a JSON Schema (SOM §11.3).
  The model's static validator allows them only there and requires
  `mediaType` and `schema`. `ContentType.embedded` and
  `ContentType.embeddedShapes` name the type and the shapes.

## 0.5.5

- `NoArtifactReason.release`: a section of the record of one release, the
  product and release management document `PRM` of `tom_specs_model`; it
  describes a release, not the system, so no artifact is generated from it.

## 0.5.4

- No code change. `buildkit.yaml` records the project's identity
  (`project_id`, name and natures; build_tom 01b_cex3); released with the
  TomSpecs set at model 1.13.7.

## 0.5.3

- The link annotations of section automation (`tom_specs_model_rules.md`
  §9.7): `@SyncedWith` with `ListRelation` and the enum `LinkRelation`,
  `@SummaryOf`, `@DerivedFrom` (`.copy`, `.rows`, `.lookup`) with
  `DerivationKind`, `InverseOf` (with `.symmetric`), and `@ExtractsLinks` with
  `ExtractMode`. `Field` gains the qualifiers `derivedFrom`, `inverseOf` and
  `summaryOf`. `DerivedFrom.lookup` takes `key` and `by` both or neither;
  without them the value is read from the last row (the header from the newest
  revision entry). `DerivedFrom.rows` takes `key` and `by` too: only the rows
  whose `key` equals this element's `by` count.
- `countOf`'s filter grammar documents `|` alternatives; the runtimes do not
  split them in `countOf` yet.

## 0.5.2

- `Field.multiParagraph`: a field whose values hold paragraphs or blocks. The
  markdown rendition writes such a value as a `Field:` paragraph, never as a
  row of the form table. The model flags 170 fields with it (tom_specs_model 1.12.2).

## 0.5.1

- Packaging only: the archive no longer ships `tom_build_state.json`, a
  build-tool artefact. No code or documentation change.

## 0.5.0

- `NoArtifactReason.generation`: a section the CodeSpecs generator reads to
  decide where what it emits goes (the generation-unit register); it becomes
  no artifact of its own.

## 0.4.0

- `Field.multiple`: a reference field that holds several ids, written
  comma-separated. Without it a reference field holds one id, and the
  instance tier reports a list there as `multipleReferences`.

## 0.3.1

- Documentation only: `CodeSpecPart.backgroundJob` names the interval trigger
  beside cron, calendar and event.

## 0.3.0

- `Field.productOf`: a value stated as the product of other fields (numbers,
  or an enum's 1-based position), checked by the instance tier
  (`derivedValueMismatch`).
- `Field.rankOf`: a value stated as a rank by another field of the same form,
  highest first, checked over every instance of the form.
- `Field.countOf` targets may start with `./` to count only the entries
  beneath the section holding the form.

## 0.2.3

- `Field.code`: a form field whose value is code, not prose — a regular
  expression, a CHECK expression, a formula. The markdown rendition writes it
  as an inline code span and the import unwraps it, so `](` in a regex stays
  literal instead of becoming a link.

## 0.2.2

- `Field.countOf`: a form field stating a count of entries the document holds
  names them (`<SECTIONID>` or `<SECTIONID>.<formField>=<value>`, summed), so
  the instance tier can hold the stated number to the lists (`countMismatch`).

## 0.2.1

- Documentation only. The README and `doc/` pages link to the CodeSpecs mapping
  and derivation contract at their new home in `tom_core_codespecs`, so the
  links resolve for a reader of the published package.

## 0.2.0

The annotation catalogue grew with the model it annotates: 43 files, +2400
lines since 0.1.0.

- **New annotations.** `@CodeSpecKind` / `CodeSpecPart` (the type-level
  DocSpecs↔CodeSpecs routing), `@FollowUpKind` / `FollowUpProcess`,
  `@NoArtifact` / `NoArtifactReason` — the three routing verdicts that make the
  `ROUTE-TOTAL` structural invariant checkable — plus `@CodeSpecsProjection`,
  `@AccessKey`, `@AllowedTags`, `@Case`/`@CaseOf`, `@ValidationPrompt` and the
  `refersTo` target on `Field`, which turns a free-text id contract from hint
  prose into something both validation tiers can enforce.
- **`DocSpecsSection` gains `codeSpec`**, the concrete forward link from a
  section to the CodeSpecs code it was realised as.
- The package is documented: `doc/annotations.md`, `doc/sections.md` and
  `doc/index.md`, with the README as the annotation catalogue itself.
- No behaviour to break — these are annotations — but the catalogue is larger,
  so a consumer pinned to 0.1.0 sees none of it.

## 0.1.0

Initial development release (pub.dev 0.x channel, BSD-3-Clause).

- csra8: `CodeSpecPart.reporting` (CE-RP) is **active**, not deferred. Its doc
  comment now carries the live mapping — the grouped projection built on
  `TomReportDefinition` / `TomReportResult` (`tom_core_codespecs`) over the
  `tom_core_server` query and rendering substrate, marked by `@CsReport`,
  `@CsReportColumn`, `@CsReportChart` and `@CsReportParameter` — and records why
  CE-RP is not a composition of `serverApi` + `dataAccess` + `form`. The enum is
  unchanged at **28 values**; only the readiness split moves, to 26 active /
  1 deferred (`workflow`, deferred permanently).

- csm2r8: reserve the 9 deferred CodeSpecs element candidates
  (`codespecs_mapping.md` §4.3) in the `CodeSpecPart` enum — `identity`,
  `schemaMigration`, `workflow`, `notification`, `backgroundJob`, `auditLog`,
  `featureFlag`, `fileStorage`, `reporting`. Mapping-only: a SOM section may
  carry `@CodeSpecKind` with these now, but each has no `Cs*` annotation,
  built-on `tom_core` class or generated code until promoted into
  `codespecs_mapping.md` §4.1. Enum now holds 29 values (20 active + 9
  deferred).
