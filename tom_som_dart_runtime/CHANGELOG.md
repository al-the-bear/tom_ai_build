# Changelog

## Unreleased

- `sectionExtract(model, doc, path, set: …)` takes the release's
  `SpecDocumentSet`: an id the section's own document holds no entry of is
  taken from the first other document that holds it (the Blueprint last),
  each such document a `SpecExtractFragment` of its own root in
  `SpecSectionExtract.fragments`; `external` lists only the ids no document
  holds. `extractBodyDocuments` splits an extract's multi-document text; the
  dependency check compares a body's first document only (SOM §12.9;
  tom_specs rcyfin2).
- The candidates sync (`planCandidatesSync`) reads what blocks a candidate
  from the release documents' dependency changes, no longer from the
  Blueprint (model 1.32.0 removes its `dependencyChanges` fields): an entry
  of a release that is not withdrawn blocks the candidate of every feature
  it names in `neededBy.features`, of every feature whose target stage it
  names in `neededBy.stages`, and of every deferred item it names in
  `neededBy.deferred`, by its generated todos (`generated`) that are still
  open; an entry that has none is the finding `unfiledDependency`, named
  `<product>@<version>#DEP-<n>`.
- `SpecDependencyChange.neededByDeferred` reads `spec.neededBy.deferred`
  (dependency change 1.5, bundled); the release checks refer it into the
  Blueprint's deferred scope (`DFSCP`, `prmReference`), and the dependency
  check counts a deferred item of the Blueprint as a need (`depUnneeded`).

- The dependency update (`planDependencyUpdate`, `applyDependencyUpdate`):
  a filed todo's tracking flow takes its entry's state mapped onto the flow's
  statuses (`kDepTrackingStatusOfState`: `agreed` is `accepted`, `available`
  is `delivered`, `to-file` writes nothing); a group is never an entry's todo:
  the group of a provider's `change` entries takes the status derived from
  every entry its members serve (`depGroupTrackingStatus`). A member the
  provider added, or a todo listed under the wrong entry, is placed under its
  own entry — by its `source`, the todo whose work filed it (`filed_by.todo`),
  or the one entry its `blocked_by` / `dependencies` name — and gets that
  entry's `source`; only a member nothing attributes is a `memberAdded`
  proposal, which now names its `group`. `SpecDepTodo` reads `filed_by.todo`
  (`filedByTodo`) and `dependencies`.

## 1.43.0

- The bundled schemas gain `todo` 1.4 and `dependency-change` 1.4 (the todo
  id pattern written without a regex lookahead), and the model names
  dependency-change 1.4 for a release's dependency changes (tom_specs
  14_rcy2a). The bundle is written by
  `tom_som_conformance/tool/bundle_embedded_schemas.dart`.
- The usage check (`checkUsage`): a glossary term names an entity's name, its
  name as words or an actor when both are read alike — case folded, hyphens
  and other punctuation taken as word breaks, runs of spaces collapsed — so
  `Long-running task` names `LongRunningTask`; an entry's headline, term and
  acronym are each matched on their own (tom_specs checksplit13b).
- The interface extract (`sectionExtract`) drops only the trailing items a
  list does not keep: an item before the section stays, empty, so an item of
  a scalar list keeps the position its path names. `alignExtract` places the
  item of an extract taken before that back at its position by its section
  id; the dependency check aligns a body with it before comparing, so such a
  body no longer reports a `depBodyDrift` nobody made (tom_specs
  checksplit14).

## 1.42.0

- A set rendition's pair note for an element the other document of the set
  lacks (its rendition has no such anchor) reads `Held only here, not in
  <ROOT>` instead of `Also in <ROOT> <id>, held there`: it names no copy
  there, linked or plain (SOM §11.11; tom_specs specauthz3).

## 1.41.0

- The candidates sync (`planCandidatesSync`): a feature a release in work
  has in its scope (its delivery record lists it with another status than
  `Not in this release`) is no candidate; its candidate is cancelled with
  the note *it is in the scope of `<release>`, in work*. A deferred item that
  names the feature of the register it is (`DFSCP.feature`, tom_specs_model
  1.31.0) gives no candidate of its own while the feature is one: the
  feature's candidate carries its text and dependency changes; delivered or
  in work, it follows the feature; a `feature` naming no feature of the
  register is the finding `unknownFeature` (tom_specs specauthz2).

## 1.40.0

- The authorization cross-check reads a document set
  (`crossCheckAuthorizationSet`): each list from the document that holds it,
  a Phase 3 document before the Blueprint (operations from the Information
  Model, screens from the Experience Design Specification, use cases from the
  Interaction Scenarios, roles, entitlements, role matrix and step-up list
  from the Security & Access Specification). `CrossCheckReport.sources` names
  the document each list came from.
- Check J (`J screen access`): every operation with an entitlement
  requirement has a caller screen whose access admits a holder of that
  entitlement (another access kind, or a pattern sharing the key path).
- `CrossCheckReport.nothingToCheck`: an input holding none of the lists the
  checks read is reported as such, never as clean.

## 1.39.1

- Tests on tom_specs_model 1.30.0: the real model declares no `@SameAs`
  any more (LR4); the real-model backfill case derives the feature–stage
  matrix's stages from its features (a lookup whose `take` place is in a
  member section of the matched row, `FESTAS.targetStage`) and keeps the
  acceptance-criteria summary's own words (`stagesDerived`, `summaryKept`);
  the copy put in its holder's order is a links-fixture case
  (`copyInHolderOrder`). `spec_model_feature_and_acceptance_test.dart`
  (SMF-1..4) checks the three changed places of the model.

## 1.39.0

- The document set's `crossReferenceDangling`: a reference field whose
  registry the document's own roots do not reach (so its instance tier passes
  the value over) is resolved against the declarations of every document of
  the set, ids and headlines alike, and a value no document declares is
  reported where it stands; a place a pair gives the document alone
  (`detailOnly`) is left to it. The validator's declaration step is shared by
  both (`specReferenceDeclarations`, `specReferenceValues`,
  `specRegistryScope`, kept out of the barrel). Tom UAM's finding F11
  (tom_specs uamdep100_34).
- `crossCheckAuthorization` reads an operation's callers from its controls:
  the screens from `callerScreens` (the reference field) and the use cases
  from `callers`, the preamble's "Called by" line only where they are empty
  (F12).
- A place's positions (`spec_place.dart`) are kept per model rather than per
  reflection: every validation makes a reflection of its own, so the second
  validation of a document walked every scope again. No output changes.

## 1.38.0

- `checkOperations`' `errorCodeNotListed`: a code an operation's text names
  counts as listed when it is in the operation's `errorCodes` or among the
  codes it reports per item (`SVOIE`, model 1.29.0).

## 1.37.1

- No code change. `test/release_derive_validation_test.dart` stays out of the
  archive with the other tests whose subject is the unpublished conformance
  corpus: it reads the corpus's derive case and link model, which a hosted
  install does not have.

## 1.37.0

- `checkDataModel`'s `uuidNotForeignKey`: a relationship whose foreign-key
  location is its source or target counts only that entity's attribute as a
  foreign key. Attribute ids are unique per entity, so another entity's
  uuid attribute of the same id is no longer silenced.
- `SpecDocumentYaml.decodeParsed`: `decode` of a text already parsed, for a
  caller that parsed it to tell its root.
- The set and document checks are faster on a large document set, their
  findings unchanged: `SpecPlace` keeps the positions of each scope per
  reflection and `SpecReflection.resolve` its answers per model (both read
  only the model); the rendition looks up an anchor by its tail instead of
  scanning every anchor; `deriveFields` reuses its link check while nothing
  changed; `syncReport` and `backfill` read the paths under an anchor or a
  link row from an index while nothing writes; `checkOperations` sorts a
  document's paths once; `buildInventory` searches a name only in the values
  holding its rarest word.
- A `lookup` derivation with `newest` (`SpecDerivation.newest`) reads the
  matching row holding the highest version (`specCompareVersions`), whatever
  the list order, and several matching rows are then no `derivedLookupMiss`:
  the header follows the newest revision entry after a take-in appended an
  older one.
- `deriveFields` in a release in work (`changes`) writes a place derived by a
  lookup with `newest` plain, not as a release change mark: it follows the
  revision history, whose entry is the change of record.
- A reference to an `@sectionId` registry also resolves by the number the
  entry's headline starts with and by its unique whole headline
  (`tom_specs_model_rules.md` §6.2, rule 8), in the reference check and in the
  inverse and symmetric link checks.
- `validateDocument` reads the section ids a value's prose names (phase 12,
  `danglingProseReference`): a same-document `[ID]`, or a bare id of a
  registry the document reaches, that names no section of the document
  (`tom_specs_model_rules.md` §6.2.8). `syncReport` resolves the bare ids of
  another document's registries and the links into another document across
  the set (`crossProseReferenceDangling`).
- `validateDocument` checks the shape of a use case (phase 13): its step
  numbers run 1 … n (`useCaseStepNumbering`), an extension's label names its
  branch step and is unique (`extensionLabelMismatch`), its branch and resume
  steps are its own use case's (`extensionTargetForeign`), and it names a
  resume step exactly when it resumes (`resumeStepMissing`).
- `spec_checks.dart`: `checkMessageKeys`, the message-key registry — no key
  twice, default copies and their placeholders, copy keys of enum values and
  error codes, every named key registered (`tomspecs :spec-message-keys`).
- `crossCheckAuthorization` gains three checks reported by document path:
  G the role lists (actors, user categories, stakeholders; role definitions,
  role groups, matrix columns, `roleKeys`) and I the process roles as
  warnings (`CrossCheckReport.warnings`), H the entitlements as findings; the
  role model's optional `notEntitlements` lists keys a text names as no key.
  `SbpNode` reads the Blueprint's YAML tree with document paths.
- `spec_checks.dart`: `checkUsage`, the registry entries nothing reaches per
  kind, as warnings with reviewed exceptions (`UsageException`,
  `usage_exceptions.yaml`; `tomspecs :spec-usage`), and `criterionCitations`.
- `spec_checks.dart`: `buildInventory`, the inventory a consistency round
  works from — per element kind every entry, where it is defined, how often
  each section and document names it (`Inventory.toMarkdown`;
  `tomspecs :spec-inventory`).
- `spec_checks.dart`: `checkDataModel`, the data model against itself —
  keys' columns and foreign keys, enumeration attributes' enums, business
  objects' key states, relationship summaries and uuid attributes
  (`tomspecs :spec-data-model`).
- `spec_checks.dart`: `checkOperations`, the operation registry against
  itself — ids and names, the screens' primary actions, idempotency keys, the
  error codes the texts name, the business-object twins, members typed
  unlike their entity's attributes (`tomspecs :spec-operations`).
- `spec_checks.dart`: `checkTextReferences`, the identifiers a set's texts
  write in code spans, the use-case extensions they name and REST shapes in
  operations and interfaces that are not REST, as warnings
  (`tomspecs :spec-text-references`).

## 1.36.0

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

## 1.35.0

- `rewriteValues` (`:spec-import-answers`, `:spec-fill-frem`) and the
  in-place rewrite of `:spec-mark-secondary` accept a value's literal block
  scalar with any header — `|`, `|-`, `|+`, with or without an indentation
  indicator, in either order — and write it back as `|2-`; before, a value
  stored as `|-` was refused (`line N is not a key: |2- block scalar
  header`).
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
- Value Markdown is normalized where values are read, written and
  compared (SOM §11.3, *Markdown inside a value*):
  `specValueIsMarkdown` names the Markdown values; the rendition parser
  stages them in their canonical form; `SpecEditor.setValue` /
  `setFormValue` store it; `SpecReviewAnnotations(model:)` marks the
  canonical form, so a reformatting is no change mark; `changeMarkText`
  (`canonical`, passed by `SpecChangeWriter`), `compareSpecVersions` with
  the model and the answer import take a reformatting as no change. A stored
  `[ID]` is rendered as a link to its heading and read back as `[ID]`
  (`specLinkValueReferences`). The conformance fixture's two non-canonical
  values became canonical.
- `specNormalizeValueMarkdown(text)` writes a value's Markdown in its
  canonical form (SOM §11.3, *Markdown inside a value*): compact tables,
  `*` emphasis, same-document references as `[ID]`, a bold line heading a
  paragraph as its lead-in, `{name}` placeholders, autolinked URLs, single
  blank lines and two-space list nesting; fenced code, code spans,
  blockquotes, review marks and the reading notation pass through. It is a
  fixed point; `value_markdown_cases.json` pins it.
- `renderAnswers` lists the inline comment threads with
  `SpecAnswerRenderOptions(includeCommentThreads: true)`: each thread one
  entry under `### Comment threads` — its passage (or change, and its state),
  then each comment with its author and time — without the change marks,
  which stay with `includeMarks` (SOM §11.9.7). `extractAnswers` adds the
  thread entries (`SpecAnswerKind.thread`, `SpecThreadComment`) and
  `SpecAnswerCounts.threads`.
- `changeMarkText` keeps a release change mark the write leaves alone on a
  line it changes: the mark is held while the line is marked again and put
  back as written, its items with it, and the write's own change gets a mark
  of its own beside it (SOM §11.9.3, *What a write leaves alone*).
- `markChangeText(old, new, before:, after:)` marks a stretch of a line:
  its marks are checked in the line, the marks of other authors in `before`
  and `after` taken or undone with them, and it is never marked with
  whole-line marks (words typed after another author's mark before `…` stay
  in their line). When no word mark round-trips the whole stretch is one
  mark, padded or tight against closing punctuation (SOM §11.9.3).
- The generated Markdown passes the workspace's Markdown lint: every table
  row in the compact style (the new `specMarkdownTableRow`, an empty cell `| |`), a
  blank line between a `records` or `derived` div's fences and its table, a
  rendition and an extract view ending in one newline, the rendition's lint
  scope after its header (SOM §11.1; the parser skips it), a link to a heading
  of the same document naming the anchor the rendition has (a qualified
  `A/B/ID` too) or written as the id alone, the extract view's delimiter row
  `| --- | --- |` and `<` outside a code span escaped.
- The impact walk's and impact set's tables, the section history's form
  tables and the question register's status table are written the same way.

## 1.34.0

- The reading notation's reading modes (`spec_notation_reading.dart`):
  `NotationReadingMode` (shown, collapsed, compact, marker, dimmed — the MD
  Browser's names), the kind table `notationKindReadings` with each kind's
  block and span modes (the default first; an unknown kind is shown), and
  `NotationReadingModes`, a reader's choice per kind with the *show all marked
  text* switch, the mode of a kind or a scanned element (`modeOf`,
  `modeOfElement`) and its JSON form.

## 1.33.0

- In a release in work, accepting a reviewer's proposal writes it as a
  release change mark (SOM §11.9.3): `SpecReviewAnnotations` with a
  `changeWriter` rejects the proposal and writes its value through the writer
  as it reads with the proposal accepted, so the writer marks it against the
  round original, keeps the other proposals and adds the change items to the
  heading change ids. This holds for `decideMarks`, `acceptAllMarks` and
  `removeAllAnnotations`; a rejection, and a comment or highlight removed, are
  applied as before. `removeAllAnnotations` with a writer keeps the release
  change marks and refuses a conflict block. Without a writer nothing
  changes. The conformance tier `release_mark_cases.json` gains the cases.

## 1.32.1

- `markChangeText` marks a change from or to a value of white space alone:
  `markChangeText(' ', ' each')` gives `' {++ each ++}'` and
  `markChangeText(' each ', ' ')` gives `' {-- each --} '`, each line of the
  other side one mark with its white space outside, and `exact` is true. They
  were written unmarked with `exact: false`. A mark alone on its line is a
  whole line (SOM §11.9.3), so the white-space side comes back empty; a value
  of white space alone reads as empty, as `SpecMarkedChange.exact` now says.

## 1.32.0

- The document set (`tom_specs_model_rules.md` §9.7): a text value the
  Phase 3 document holds whose Blueprint text says more than the Phase 3
  document's — longer, and not contained in it, a leading label up to ` — `
  aside, the link rows' rule — is reported as
  `SpecSyncCode.sharedValueBlueprintSaysMore` with resolution `agent`, and
  `backfill` never overwrites it (it is listed under `left`). Numbers,
  booleans and enums are not text; a value the Blueprint holds (heldHere) is
  the agent's already. The conformance tiers `document_set_cases.json` and
  `backfill_cases.json` gain the cases.

## 1.31.0

- The document set (`tom_specs_model_rules.md` §9.7): a value or an element
  only the Blueprint holds (`SpecSyncCode.sharedValueOnlyInBlueprint`,
  `sharedElementOnlyInBlueprint`) has resolution `agent`, and its message no
  longer claims the Phase 3 document emptied or removed it; `backfill` never
  clears or removes it (it is listed under `left`). Two codes classify a
  differing value: `SpecSyncCode.sharedValueDiffersInWhitespace` (equal once
  every run of ASCII whitespace is one space, the ends trimmed) and
  `SpecSyncCode.sharedValueDiffersInNotation` (the same words in the same
  order, read after the legacy provenance note, a link's target and a section
  path's ancestors are set aside); both resolve as `sharedValueDiffers`, so
  `countsByCode` sizes the content work apart. The conformance tiers
  `document_set_cases.json` and `backfill_cases.json` gain the cases.

## 1.30.1

- No code change. The test fixture `test/fixtures/change_marks/change_marks.meta.json`
  follows the conformance corpus again: the release document's dependency
  changes name `schemas/dependency-change/1.2`. Released with the TomSpecs set
  at model 1.24.0.

## 1.30.0

- The candidates sync (`tom_specs_release_cycles.md` §RCY-CAN-PRO;
  `tomspecs :spec-candidates-sync`): `planCandidatesSync` plans what keeps a
  product's candidates group level with the Solution Blueprint's open scope —
  a candidate (category C, the candidate process at `accepted`) per deferred
  feature and per feature of the stage plan no released `PRM` delivered, one
  group per stage and one for the deferred features, a changed feature's
  content carried over, a moved feature moved to its stage's group, a removed
  or delivered feature's candidate cancelled with a note, `blocked_by` from
  the open generated todos of its dependency changes; a taken candidate (its
  `change_item`, or its group's) is left alone. `SpecCandidatesSyncPlan`
  (format `candidates-sync-plan/1.0`), `candidatesSyncIdStem`,
  `candidatesFileOf`. `SpecDepTodo` carries `title`, `description`,
  `groupKind`, `product` and `blockedBy`. Conformance tier
  `candidates_sync_cases.json`, replayed by the TypeScript runtime too.

## 1.29.1

- The archive ships the package's tests again (1.29.0 was published from a
  staged copy that left `test/` out).

## 1.29.0

- The dependency double check (`tom_specs_release_cycles.md`, the
  dependency changes): `checkDependencies` compares a release document's
  dependency changes and change set (`SpecRelease`) with a snapshot of the
  todo files (`SpecDepTodo`, `SpecDepTodoProcess`) and answers
  `SpecDepCheckResult` with `SpecDepCheckFinding`s of the codes
  `SpecDepCheckCode`: `depNotFiled`, `depOrphanTodo`, `depStateMismatch`,
  `depBodyDrift` (with the side that changed), `depAddedTodo`,
  `depNotAvailable` (by gate, `phaseAfterGate`), `depUnneeded`, `depMissing`
  (an `IIS` interface naming a provider), `depRefDeleted`, `ciNoTodo`,
  `ciTodoNotInSet`, `ciStateMismatch`, `ciTwoTodos`, `todoFileUnreadable`.
  The conformance tier `dep_check_cases.json` holds it to the TypeScript
  port.
- The dependency changes' planning state (schema `dependency-change` 1.2,
  bundled beside 1.0 and 1.1): `SpecDependencyChange.state`,
  `plannedAvailability`, `providerRelease` and `providerReleaseStatus`, read
  from the entry's `spec` and carried in `toJson`.
- The dependency update (`tom_specs_release_cycles.md` §RCY-DEP-UPD):
  `planDependencyUpdate` plans what is to be filed per provider kind
  (`create`, `place`), back-syncs the filed todos into the entries
  (`spec.generated`, `spec.state`, `spec.plannedAvailability`, a candidate's
  `spec.providerRelease` and `spec.providerReleaseStatus`), runs the double
  check on the release as written, derives the takeable features and ready
  stages, and lists the proposals (`SpecDepProposalKind`); it answers a
  `SpecDepUpdatePlan` (format `dependency-update-plan/1.0`) and the entries,
  which `SpecDepUpdateResult.writeTo` writes with `setEmbedded`, no change
  marks. `applyDependencyUpdate` reads the extension's record of what it
  created into `spec.generated` first; `SpecDepUpdateRefusal` refuses a block
  that does not read or is no list. `SpecDepTodo.due` carries a todo's `due`.
  The conformance tier `dep_update_cases.json` holds it to the TypeScript
  port.
- `dependencyChangeAvailable` reads the planned availability from
  `spec.plannedAvailability`, else the entry's `due`.
- The round end lists the dependency update's planning writes apart
  (`tom_specs_change_report.md`, planning writes): a change of a `DEPCH`
  entry confined to `spec.generated`, `spec.state`,
  `spec.plannedAvailability`, `spec.providerRelease` and
  `spec.providerReleaseStatus` (`specPlanningWrites`, `kDepPlanningPlaces`)
  is never unattributed. `roundEnd` and `baseToReleaseReport` answer them as
  `SpecRoundEnd.planningWrites` (`SpecPlanningWrite`); a value holding only
  them is no change, one holding others too marks them `planning`. A report
  listing them declares `change-report/1.2` (`kChangeReportPlanningDocSpec`)
  with the section `PLANNING` and the data's `planningWrites`; the embedded
  section is read against JSON Schema `change-report/1.1`
  (`kChangeReportSchemaId`, bundled beside 1.0), under which every 1.0 value
  is valid. `SpecChangeReport.planningWrites` reads them back; the release
  report's index counts them per file.
- The model 1.23.1: an external interface names its provider (`EIE-IDEN`
  `provider`, `providerOffersAsIs`). The runtime is released past the model
  (a new API needs no model change), so `tomspecs :som-generate` leaves its
  version as it is.

## 1.28.0

- The defect tools' document side (`tom_specs_release_cycles.md`
  §RCY-DEF-CLA): `specCriteria` answers every criterion and example of a
  document set (`SpecCriterion`: document, path, section id, kind, item,
  `origin`; a clarification when it has one) over the lists
  `kCriterionLists` names — the examples-and-criteria facet and the places
  that count as it.

## 1.27.0

- Release views and traces: `releaseViewFeatures` and `releaseView` (a
  release's documents filtered by the features it delivers: items of later
  features marked or omitted, deferred ones marked deferred, restricted to a
  path), `releaseNotes` (the change set, delivered and not, the diff summary
  per document), `specTrace` (from a change item or a section to its
  sections, routed areas and IR documents, extract entries, code and tests,
  with the trace strip `specified` / `codeSpecs` / `test` / `implemented` /
  `verified`, each `yes`, `no`, `notApplicable` or `notAvailable`).
- `codeSpecsIrDocument`: an area's IR document name, public (it was the
  impact set's private helper).

## 1.26.0

- The history reset at a major (`tom_specs_release_cycles.md` §RCY-MAJ):
  `majorBaseline` writes the baseline entry `RVENT-REVS-BASELINE-<major>`
  into every document's revision history and drops the previous major's
  entries, each only when its `changeId` is reachable at the previous
  major's tag (the check the caller's); no change mark is written, and a
  document with the entry already is left as it is (`SpecMajorBaseline`,
  `SpecBaselineDocument`, `SpecDroppedRevision`, `SpecBaselineStatus`,
  `SpecMajorBaselineRefusal`); `revisionListPath`, `baselineEntryId`,
  `releaseMajorOf`, `specItemIdOf`.
- The clarification merge at a major (`tom_specs_release_cycles.md`
  §RCY-DEF-MRG):
  `clarificationWorklist` (each item holding clarifications with its main
  text, the clarifications with their origins and mapped tests, the
  overlaps), `testMappingsOfBacklinks` and `checkClarifications` (folded,
  combined, kept or not folded; the findings `clarificationTestUnmapped`,
  `clarificationNotFolded`).

## 1.25.0

- The consolidation of a major (`tom_specs_release_cycles.md`
  §RCY-PRM-DLV): `consolidate` over the releases as read answers, from the
  released releases' delivery records, what delivered each feature,
  requirement and stage, each change item's releases and lines (replays and
  take-ins counted once), what was planned and not delivered, the open
  dependency changes of the newest release, and the findings
  `deliveredWithoutRelease`, `deliveredTwice`, `notReleased`, `baseMissing`
  (`SpecConsolidation`, `SpecConsolidatedEntry`, `SpecConsolidatedItem`,
  `SpecNotDelivered`, `SpecConsolidationFinding`); `releaseMinorLine`,
  `kTakenItemStatuses`.
- `releaseRegistryIds`: the ids each registry's entries declare, one helper
  for the release checks, the change set and the consolidation.

## 1.24.0

- The cross-product check over shared sections (`tom_specs_release_cycles.md`
  §RCY-SYN-CHK): `syncCheck` over two products' document sets and the agreed
  versions, one `SpecSyncVerdict` per shared section (`equal`,
  `changedHere`, `changedThere`, `conflict`, `oneSided`, `notComparable`,
  `partnerUnavailable`) with its differences and both copies' heading change
  ids (`SpecSyncResult`, `SpecSyncSectionResult`, `SpecSyncDiffEntry`); the
  register reader `sharedSectionsOf` (`SpecSharedSection`),
  `resolveSharedSection` (a list item by position or by section id),
  `sharedSectionValues` and `sectionExtract` (`SpecSectionExtract`, the
  section with the entries it references, one level).

## 1.23.0

- The model 1.23.0: the release part's owed replays `owedReplays`
  (`OWEREP-OWED-LST`, `OwedReplay` `OWEREP`: version, date), read as
  `SpecReleasePart.owedReplays` (`SpecOwedReplay`).
- The replay (`tom_specs_release_cycles.md` §RCY-PAR-REP), a part of the team
  review merge's library beside the take-in: `replay` sets up a released
  release of another line as a new patch release on a released release — the
  folder `createReleaseFolder` creates, one proposed change item per item
  replayed (title, category and links copied, `replaces`), the version in its
  `replays` (`SpecReplayResult`, `SpecReplayedItem`); `oweReplay` records in a
  release in work that it owes that replay (`SpecOweReplayResult`,
  `alreadyOwed`); `owedReplayStates` settles each owed replay by the
  product's `replays` (`SpecOwedReplayState`). Refusals: `SpecReplayRefusal`
  (`SpecReplayRefusalCode`). The take-in writes its `takenIn` entry through
  the same release-list helper.

## 1.22.0

- The three-way merge of two specification versions against their common
  base (`tom_specs_release_cycles.md` §RCY-PAR-TAK), a part of the team
  review merge's library on its engine: `mergeThreeWay` (list items added,
  removed and moved by section id, within a list and to another parent;
  values merged per section; embedded values as data by item key; heading
  change ids as sets; marks kept; every difference both sides made written
  as an `X-<n>` block) answering a `SpecThreeWayResult`, and
  `splitIntoFragments`. Its options `view`, `conflictKeepsOurs` and
  `mergeChangeIds` serve the take-in. `mergeReviews` is unchanged.
- A decision on a conflict whose text is `<path> codeSpec` or `<path> units`
  now sets that heading marker (SOM §11.9.8).
- The take-in: `takeIn` merges another line's released release into a
  release in work as release change marks naming the qualified items of the
  released folder's sections, records `takenIn`, runs `syncReport` and sets
  the taken-in paths against the impact set (`SpecTakeInResult`,
  `SpecTakeInRefusal`); `takeInFlowsForward`.
- Held to the TypeScript runtime by `three_way_merge_cases.json` and
  `take_in_cases.json`.

## 1.21.0

- The change set of a release written (`tom_specs_release_cycles.md`
  §RCY-MOD): `applyChangeSetOps` applies `SpecChangeSetOp`s — `add` (the
  next number after the highest id, links sorted into features,
  requirements and stages), `take`, `remove`, `drop`, `move` — to a `PRM` in
  order and all or nothing, answering a `SpecChangeSetResult` (each
  operation's item, status and `confirm` flags `fixSized` and `urgent`, or
  its `SpecChangeSetRefusalCode`; the new document; `featureCheck`). No
  change marks are written. Held to the TypeScript runtime by
  `change_set_cases.json`.

## 1.20.0

- A section's history through a release, from its round change reports
  (`tom_specs_release_cycles.md` §RCY-MRK-HIS): `SpecChangeReport.read`
  reads a change report back (`SpecSectionHistoryRefusal` `reportInvalid`),
  `sectionHistory` follows one section through a release's round reports by
  its path and section-id chain (`notRound`, `mixedReleases`), with
  `specSectionChain`, `specListItemSectionId`, `releaseChangeMarksOf` and
  `conflictBlocksOf`.
- The semantic diff of two specification versions (RC-T1): `specDiff`
  compares two document sets document by document and section by section
  (`SpecDiffMarks` accept, reject, keep; `SpecDiffRefusal`) and
  `specDiffMarkdown` writes its report.
- The impact set of a release's change set (RC-T4): `impactSet`,
  `SpecImpactVerdicts.read`, `readImpactTestsMap`,
  `impactEvaluationMarkdown`; the impact walk reads a release folder's
  `documents/` (`specImpactDocumentFiles`) and round-trips through its JSON
  (`SpecImpactRootWalk.fromJson`).
- The change report of a release (BP-9, `tom_specs_release_cycles.md`
  §RCY-MRK-REP): `releaseReport`
  (the round reports in order, the completeness check with
  `SpecEscapedChange` `escapedChange`, the index `change-report/1.1` with
  `SpecReleaseArtefactPart`) and `baseToReleaseReport` (`kind:
  base-to-release`, attributed by the heading change ids).
- All four are held to the TypeScript runtime by the conformance tables
  `section_history_cases.json`, `diff_cases.json`, `impact_set_cases.json`,
  `impact_walk_cases.json` and `release_report_cases.json`.

## 1.19.1

- The shipped tests run from the pub.dev archive again:
  `spec_embedded_test.dart` writes the embedded-section schemas it needs from
  the case runner's generator into a folder of its own instead of reading the
  conformance corpus, and `spec_change_marks_test.dart`, whose subject is the
  corpus's writer cases, is no longer shipped (`.pubignore`). No code change.

## 1.19.0

- The end of a review round (`tom_specs_release_cycles.md` §RCY-MRK-RND;
  the report's format, `tom_specs_change_report.md`):
  `lib/src/release/spec_version_compare.dart` — `compareSpecVersions(from,
  to, {model, view, schemas})` compares two versions of a document value by
  value (content values, form fields by name, headlines, `codeSpec`,
  `units`; list items matched by section id, added, removed, renamed,
  reordered; embedded values by their entries' item key) and answers a
  `SpecVersionComparison` of `SpecVersionChange`s (`SpecVersionChangeKind`,
  `SpecVersionValueKind`, `SpecEmbeddedChange`); `SpecCompareView` (the
  release view: marks accepted, proposals and annotation blocks no change),
  `specCompareViewText`, `specRoundOriginalText`, `diffEmbeddedValues`,
  `embeddedValuesEqual`, `specListOfItem`. `lib/src/release/spec_round_end.dart`
  — `roundEnd(model, {prm, from, to, round, step, fromCommit, toCommit,
  reportOnly, schemas})`, pure: the round's changes with their change items
  and attribution (`SpecRoundChange.unattributed`: changed without a mark),
  the changed sections as they stood and stand (`SpecRoundSection`), the
  change report (DocSpecs `change-report/1.0`, `kChangeReportDocSpec`, its
  embedded section `kChangeReportSchemaId`, `kChangeReportMediaType`), and
  the documents with every release change mark removed (`SpecRoundEnd`,
  `SpecRemovedMarks`); `specRoundEndRelease`; `SpecRoundEndRefusal`
  (`SpecRoundEndRefusalCode`: `prmInvalid`, `notInWork`, `fromDocuments`,
  `toDocuments`); the initial development's changes are recorded, none
  unattributed (`tom_specs_release_cycles.md` §RCY-MRK-BND). Conformance:
  `round_end_cases.json` (Dart; the TypeScript runtime follows).
- A release folder created from its base (`tom_specs_release_cycles.md`
  §RCY-FLD-CRE), `lib/src/release/spec_release_folder.dart`:
  `createReleaseFolder` — pure, over the base's documents and `PRM`
  (`SpecReleaseFolderBase`) — answers a `SpecReleaseFolder`: the documents
  (fragments included) with every heading change id stripped, and a new
  `PRM` with its release part (status `planned`, the base's version as
  base), an empty change set and the base's open state (its providers, the
  dependency changes not finished, the synchronization points not yet
  reached, copied with their ids). `SpecReleaseFolderRefusal`
  (`SpecReleaseFolderRefusalCode`) refuses a bad kind, product or version,
  an initial development with a base and another kind without one, a base
  that is not released, a version not above the base's or whose step does
  not fit the kind, and — given the product's other releases — a version in
  use and a second release in work on a line (`releaseLineFindings`).
  `compareReleaseVersions`, `releaseVersionBump`,
  `kFinishedDependencyChangeStatuses`, `kOpenSyncPointStates`,
  `kNewReleaseStatus`. Conformance: `release_folder_cases.json` (Dart and
  TypeScript).
- Release change marks (SOM §11.9.3 *Release change marks*, SOM §11.9.5):
  `SpecReviewAnnotations` reads the change-item token `{#CHI-ITEM-3,…}`
  after a mark (and its attribution token): `SpecMarkEntry`,
  `SpecReviewAnnotation` and `ReviewMark` gain `releaseChange` and
  `changeItems`, and their JSON lists such a mark as the kind `change`;
  `validate` reports `changeTokenWithoutMark`, `changeTokenMalformed` and
  `changeItemInvalid` (new `SpecValidationCode`s; `{#n1}` of the reading
  notation is no token). A review never decides one: `acceptAllMarks`,
  `rejectAllMarks` and `decideAllMarksText` leave it and report it in
  `SpecMarkReport.skipped` (`SpecMarkSkip`, `changeMark`); an explicit
  decision (`decideMarks`, `applyMark`) is refused; `removeAllAnnotations`
  and `stripAnnotationsText` accept it, keeping its change; the readable
  renditions take its tokens with it. `applyInlineMarksText` still reads
  every mark (`skipReleaseChanges: true` decides as a review does;
  `:spec-accept-marks` uses it). Text helpers: `hasReleaseChangeMarks`,
  `acceptReleaseChangesText`, `rejectReleaseChangesText`,
  `releaseCleanText`, `changeTokenProblem`, `formatChangeToken`,
  `removeAnnotationBlocksText`, `replaceAnnotationBlocksText`.
- The write path of a release in work, `lib/src/release/spec_change_marks.dart`:
  `changeMarkText` (a value written as release change marks against its
  round original, the items of every release change mark a mark overlaps
  merged in, a reviewer's proposal kept as a mark of its own or the write
  refused), `SpecChangeContext(changeItems, author:, at:)`,
  `SpecChangeWriter(document, context, model:, schemas:)` — `setValue`,
  `setContent`, `setFormField`, `setHeadline`, `markAgainst`, `setEmbedded`
  (prose fields marked, other keys recorded on the heading), `addListItem`,
  `removeListItem`, `moveListItem`, `setItemSectionId`, `clearSection`,
  `recordChange`, `releaseView`, `adopt` — `specChangeMode(release,
  allowReleased:)` (`SpecChangeMode`), `specReleaseOfPrm`,
  `specChangeSectionOf`, and `SpecChangeRefusal`
  (`SpecChangeRefusalCode`: `releasedFolder`, `noActiveChangeItems`,
  `changeItemInvalid`, `reviewMarkInTheWay`).
- The writers on it: `SpecEditor(changes:)` (and its new `moveListItem`),
  `SpecReviewAnnotations(changeWriter:)` for `setMarked` / `markAgainst`
  (without a writer, a proposal on a value holding release change marks
  keeps them), `deriveFields`, `backfill`, `prefill` and `renameId`
  (`changes:` a `SpecChangeContext`), `SpecStripMerge.merge(changes:)` and
  `AnswerImporter(changes:)`. `SpecBackfillResult.renamed`;
  `MarksInPlaceResult.changeMarks`.
- `spec_json_schema.dart`: `contentMediaType` is an annotation keyword;
  `SpecSchemaView.contentMediaType` / `isProse` (`kSpecProseMediaType`,
  `text/markdown`, TD-20).
- The release document `PRM` read with its release's Blueprint and checked
  (`tom_specs_model_rules.md` §2.7), `lib/src/release/`: `SpecRelease.read`
  (typed views of the release, the change items with their defect details,
  the providers, the dependency changes through `embedded()`, the
  synchronization points, the impact set and the delivery record),
  `releaseChecks(set, atGate:)` (`SpecReleaseFinding`:
  `prmReference`, `prmCategory`, `prmBlockedFeature`, `prmUnnamedChange`,
  `prmUnchangedItem`, `prmDefectDetail`, `prmClarificationOrigin`,
  `prmDelivery`; severity finding or info), `releaseLineFindings`
  (`prmVersion`, `prmBase`, `prmLineInWork`), the category table
  `kReleaseCategoryTable` and the change-item forms (`SpecChangeItemRef`,
  `kChangeItemPattern`, `changesProblem`).
- The heading change ids of a release (SOM §11.2 `changes`, SOM §12.3 rule 6):
  `SpecDocument.changes(path)`, `setChanges(path, items)`, `changesPaths`;
  the Markdown codec reads and writes `changes="…"` after `codeSpec` and
  `units` (`SpecDocumentMarkdown.changesOf`, `SpecMarkdownResult.changes`),
  the YAML codec a `changes:` list beside `units:` (in the collision guard);
  the snapshot, undo state, list moves, purge, assembly, review merge and
  strip merge carry them as they carry `units`. `validateDocument` reports
  `changesMalformed` (SOM §11.9.5).
- Embedded sections (SOM §11.3 rule 7, §12.3 rule 8), `spec_embedded.dart`:
  `SpecDocument.embedded`, `setEmbedded` (canonical YAML, refusing a value its
  schema does not accept and a stored block that does not parse) and
  `embeddedEntry`; the `*.tomspecs.yaml` codec reads and writes an embedded
  member as YAML structure, the Markdown codec as its one fenced `yaml` block;
  `SpecEditor.setValue` writes an embedded member through `setEmbedded`.
- `spec_json_schema.dart`: `SpecSchemaResolver` (override folders, the
  bundled copies, paths relative to the DocSpecs schema file; never the
  network) and `SpecJsonSchemaChecker`, a dependency-free checker of the
  keywords the bundled schemas use; any other keyword is a finding.
- `spec_bundled_schemas.g.dart`: the published `dependency-change` 1.0 and
  `todo` 1.0 / 1.1 schemas, generated by
  `tom_som_conformance/tool/bundle_embedded_schemas.dart`.
- `validateDocument(model, doc, schemas:)`: phase 11, the embedded members —
  `embeddedMissing`, `embeddedParse`, `embeddedSchema`,
  `embeddedDuplicateKey`, `embeddedSchemaNotFound`,
  `embeddedSchemaUnsupported` and the warning `embeddedComments`;
  `SpecValidationError` gains `line` and `isWarning`.
- `DocSpecsSchema` reads a section type's `content:` block, and
  `DocSpecsValidator(schema, schemas:)` checks embedded YAML sections under
  the same rules (`DocSpecsViolation.isWarning` covers `embeddedComments`);
  `validateSpecDocument` takes `schemas:`.
- Every writer of an embedded member goes through the canonical writing:
  `SpecDocument.embeddedBinding` (`SpecEmbeddedBinding(model)` or
  `.ofTree(tree)`; `SpecDocument.fromYaml` binds a tree holding an embedded
  member) makes `setContent` — typed facade setters, the review operations —
  write an embedded member canonically or refuse it
  (`SpecEmbeddedException`); a review decision on a bound document is
  refused for the embedded value alone and listed in
  `SpecMarkReport.refused` (`SpecMarkRefusal`); `renameId`, the review merge
  and the strip keep an embedded member canonical while it reads
  (`embeddedCanonicalText`).

## 1.18.0

- The meta's content-type record carries the embedded content type's four
  fields (`mediaType`, `schema`, `shape`, `itemKey`, SOM §11.3); the bridge
  reads them and the meta diff compares them.
- Released with the TomSpecs set at model 1.18.0: the release document `PRM`
  (`D14ProductReleaseManagement`), its embedded dependency changes, the
  examples-and-criteria facet, the shared sections register, the change-marks
  notation and the deprecated release fields of the Blueprint; the document-set
  conformance count is 133 pairs.
- A form field's `deprecated` reason (`Field.deprecated`): `FormFieldSpec`
  and the form-field meta carry it (bridge, diff), `SpecEditor.setFormValue`
  refuses a non-empty value for a deprecated field (clearing stays allowed),
  and `deprecatedFieldFindings(model, doc)` lists the filled ones as warnings.

## 1.13.9

- README: the `som_facade.dart` row names `somWriteStamp`. No code change.

## 1.13.8

- `somWriteStamp(generated, documentVersion, keepStamp:)`: the model version a
  write stamps a document with (SOM §4.2) — `null` when it may not be written,
  the document's own stamp with `keepStamp` (qr28).

## 1.13.7

- `backfill` derives its Phase 3 copies on the run's date (`date`, else
  today), the date its own Blueprint derivation and revision entry use
  (sauvoc11). Conformance: a backfill case whose Phase 3 input is not derived
  beforehand.

- `somMetaNodeDiff` compares a form field's `code` and `multiParagraph` flags
  (tspubnondart41): a generated meta tree that drops either no longer compares
  equal. The seven other runtimes already did.
- The section-link conformance builder derives the backfill and set-report
  cases' Phase 3 inputs on the cases' date (2026-11-24): an added row's
  generated id carries a date code, so `backfill_cases.json` changed with the
  day it was built (BFC1 failed from the next day on). Conformance:
  `backfill_cases.json` regenerated (`PRE-KX1`).

- `AnswerImporter` takes a `section` (a document path, or the anchor of a
  heading of the rendition) and imports the edits of that section (sauvoc8):
  its text, form fields, list items added, removed or reordered, and
  headlines, matched by section id rather than position, each field on its
  own so a value the edit left alone keeps its line breaks. An edit outside
  the section is refused; the result is verified by decoding.
  `ImportPlan.sectionPath` / `sectionEdits` report it.
  `SpecDocumentMarkdown.itemStemOf` (the default item-title stem) is public.
- The document set's report lists each change a marked dry run of
  `deriveFields` would write in a document as `derivedChangePending`,
  resolution `deriveFields` (sauvoc7): the resolution the vocabulary named
  without a finding now has its own. The finding names the step, the kind
  and the place, not the marked value (which carries the run's time). The
  enum guard's waiver for `SpecSyncResolution.deriveFields` is gone.
  Conformance: `document_set_cases.json` and `backfill_cases.json`
  regenerated, their fixtures holding their own derived places.

## 1.13.6

- `@SummaryOf` and a field's `summaryOf` are checked against the detail list
  of the summary's own instance (uamsau12): the detail place's list items the
  summary's path passes are bound to the summary's, so a summary inside a
  repeated parent (a process's workflow summary) is held to that parent's
  details, not to every instance in the document. Conformance: two
  `link_validation_cases` (a repeated parent, clean; a row naming a sibling
  parent's detail, `summaryNotInDetail`).

## 1.13.5

- Process checks (sauvoc4): `checkRequiredFields` also holds the ISO/IEC
  25010 cross-map (`Iso25010Coverage`) complete — every characteristic named
  by exactly one entry, read with pending marks accepted
  (`RequiredFieldsReport.iso25010`, `isClean`); it starts at the class the
  document's root key names, and its paths at that root's id.

- countOf's parent scope (sauvoc3): a target written `../<SECTIONID>…`
  counts the entries beneath the parent of the section holding the form
  (`SpecPlaceFilter.tryParseCount`, `parent`, `within`), in the
  `countMismatch` check, the numbers `deriveFields` writes
  (`specDerivedNumbers`) and the generated-part source links. `where:`
  filters do not take `../`. Conformance: `parentScopedCountMatches`,
  `parentScopedCountMismatch` (a summary section `RGS` beside a list in the
  corpus model).

## 1.13.4

- Set renditions (sauvoc1a): `renderSpecDocumentSet` renders the documents
  of a set (`SpecSetRenditionMember`: file, document, root) in two passes —
  the first collects each rendition's anchors (`specRenditionAnchors`), the
  second writes every link into another document only when that document is
  in the set and has the anchor, else its text stays plain (`render` limits
  the second pass). `SpecDocumentMarkdown` takes the anchors as
  `linkTargets`, `SpecDocumentStrip.strip` passes them to the readable
  rendition, and `AnswerImporter.forYaml` takes the `render` a caller writes
  its rendition with. Conformance: `set_rendition_cases.json`.

## 1.13.3

1.13.1 and 1.13.2 were not published; their changes are part of this release.

- Markdown (05c_rdv2): a form table or section table headed `DocSpecsField`
  (any case) is read like one headed `TomSpecField`, by the parser and the
  DocSpecs validator; a value line of that shape is escaped on emit. The
  writer keeps writing `TomSpecField`.

- Conformance (rvclose2): `answer_cases.json` and `codespecs_gate_cases.json`
  carry one `expect`, the table layout; the runner reads it directly (no
  `expectTables`). `expected.tomspecs.md` stays as the parse-only fixture of
  the older `Field:` layout.

- Conformance (rvclose1): `docspecs_cases.json` holds a case for each of the
  nine reading-notation rules (`test/notation_docspecs_cases.dart`); a case
  flagged `tomSpecs` is validated as a TomSpecs rendition. The enum-coverage
  waiver of the notation rules is gone.

- deriveFields and the markdown reader (uamsau8): a row `deriveFields`
  adds stores a generated id (`<prefix><two-letter date><n>`, dated `at`),
  which no position can mean, so its YAML key is that id rather than the
  anonymous `<member>-<n>`; a required field no source gives is listed in
  `unresolved` (`missingRequiredField`). A derived inverse is not written
  into a single-reference field naming another entry (the `inverseMissing`
  stays). `prefill` takes a `date` for those ids; `backfill` passes its
  own. The markdown reader puts an item carrying a stored id on the next
  position, whatever number its id holds, so a stored `FDE-ITEM-1` on the
  13th item no longer lands on the first and paths agree with the YAML's.
  `checkRequiredFields` types a value under review with its marks accepted
  and rejected.

- Backfill and deriveFields (uamsau7): `deriveFields` takes `scope` (paths;
  outside every one nothing is written, derived numbers included) and
  `baseline` (the document before the caller's change). With
  `proposeUnbackedRows: false` an id a derived reference list names and no
  row gives stays in the value and is listed in `unresolved`
  (`derivedValueUnbacked`); only an id a row of the baseline gave follows the
  rows. A `@SameAs` copy is filled, never overwritten: a value it holds and an
  element only it holds stay, reported as `sameAsMismatch`. A product is
  written with the precision of its factors (0.7 × 3 = 2.1). `backfill`
  scopes its derivation to the selected pairs and path, passes the Blueprint
  before the run as the baseline, and its revision entry keeps the newest
  entry's author when the caller names none.

- Link rows (uamsau6): a Blueprint row is matched to the Phase 3 row of its
  own type first, the converse at the other end included, and judged against
  that row's text; a converse copy beside a row of another type is no longer
  taken for a second row.

- Document set (uamsau4): link rows (lists carrying `@ExtractsLinks`) are
  compared across the pairs by the element they belong to and the one they
  name, at the same end or as the converse: `sharedLinkRowDiffers`,
  `sharedLinkRowMissing`, `sharedLinkRowOnlyInBlueprint`,
  `sharedLinkRowConverse`. `backfill` levels the Blueprint's rows (types,
  texts, rows held only at the other end, converse copies) and leaves a row at
  neither end, or one saying more than the Phase 3 row, for the agent; its
  closing `deriveFields` runs with `proposeUnbackedRows: false`. A list
  excluded from the comparison (derived, or link rows) now excludes its items
  too. `deriveFields` gains `proposeUnbackedRows`.

- Link checks (uamsau3): a stored reference list derived by `rows` naming
  ids no source row gives is `derivedValueUnbacked`, not a plain mismatch;
  `deriveFields` leaves the value and proposes one source row per id (typed
  by the derivation's `where`, carrying the element as its key with `key` and
  `by`, marked under review; a link unbacked at both ends is proposed once). A list derived with `map`
  is reported item by item (`derivedItemMissing`, `derivedItemUnbacked`);
  an item that stays keeps its own subsections. Step 1 of `deriveFields`
  repeats its additions until nothing moves, so the other end of a proposed
  symmetric row comes in the same run.
- `spec_checks.dart`: `checkBlueprintCoverage`, the Blueprint's upper-level
  lists (in-scope items, access handler registry, screen actions) held to the
  lower levels they sum up.

- **Extracted links resolve requirement numbers** (1.13.1): an
  `@ExtractsLinks` text names an entry by its id or by the number its headline
  starts with — `FR-74` for the entry headed `FR-74 — Item sharing` (a letter,
  letters or digits, a hyphen, digits, then a space or the end); a number two
  entries carry names neither, and an id always wins over a number. Tom UAM's
  texts name requirements by number, so every `namedInText` row was
  `extractedLinkStale` and `deriveFields` removed it (uamsau1). A word shaped
  like the registry's numbers (one of their prefixes, a hyphen, digits) that
  no entry carries is reported as `danglingReference` at the text.
  `link_validation_cases.json` and `derive_cases.json` hold requirements named
  by number with and without their row, and an unknown number.

- **Backfill and `deriveFields` end with positional lists** (SOM §12): both
  remove and add list items, and in memory an item keeps the path it was
  created at, so their result held gaps (`…-LST-7` after `-4`), fresh paths
  (`…-LST-12` in a list of three) and a `seq` above the item count — content
  its YAML holds, numbered differently, so a write's check
  (`decode(encode(doc)) == doc`) refused it; any backfill write of Tom UAM's
  Blueprint was refused (04_sau16). Both now end with every list numbered
  `<list>-1 … <list>-n`, `seq` = n, values, nested lists and stored ids
  travelling along (`spec_list_order.dart`, not exported; backfill's own
  reorder is folded into it); the paths they report are the new ones, and
  `SpecDeriveResult.renamed` maps old item paths to new. A `@SameAs` copy's
  lists take their holder's order (they were rewritten in id order).
  `backfill_cases.json` holds a real-model case of the shape (Tom UAM's
  acceptance-criteria copy, a Blueprint-only requirement in mid-list) with the
  intents `positional` (the Blueprint's YAML reads back as itself) and
  `copyInHolderOrder`; the backfill and derive expectations moved with it.

- **The link checks join `validateDocument`** (SOM §9): `validateDocument` runs
  `validateLinks` as its phases 9 (derivations) and 10 (summaries, extracted
  links, inverse ends, `@SameAs` copies) after phase 8, the two reported
  together as `validateLinks` returns them (sorted by path, then by code),
  before the review-annotation findings. `validateLinks` stays callable on its
  own. `syncReport`'s `documentFindings` and `prefill`'s `findings` call
  `validateDocument` alone, so no link finding is reported twice; a document
  whose values break a link annotation now fails `validateDocument`, and with
  it the CodeSpecs gate's A2 and the instance tier of every check built on it.
- `link_validation_cases.json` holds `documentErrors` (`validateDocument` with
  its link phases) in place of `instanceErrors`; the runner checks that it ends
  with `errors`, then the document's review-annotation findings.

## 1.13.0

- **Section order and unique id paths in the DocSpecs validator** (SOM §14,
  the DocSpecs specification's Validation Rules 3 and 5): two new rules,
  `sectionOutOfOrder` (the root's children follow `document: sections:`; a
  slot declared `position: any`, new on the schema's document sections, stands
  anywhere, and any other `position` is refused at load) and `duplicateIdPath`
  (a section whose id repeats an earlier sibling's; the same id under two
  parents is valid). The conformance corpus covers both.

## 1.12.3

- Version follows the TomSpecs model 1.12.3.

- **The links between places are displayed** (`tom_specs_model_rules.md`
  §9.7): `SyncedWith`, `SummaryOf`, `DerivedFrom` and `ExtractsLinks` join
  `kRenderedAnnotations`, and `linkChips(node)` gives a node's chips —
  `sync→ <document>`, `summary→ <list>`, `derived ← <source>`,
  `extracts <field>` (one per use) — which `fieldChips` appends. The showcase
  fixture (`spec_display_fixture.dart`) carries the four, a repeated
  `@ExtractsLinks` included.

## 1.12.2

- **A wrapped paragraph is one table cell** (SOM §11.4 rule 13): a form-field
  value that is one paragraph wrapped over several lines (no blank line, no
  block line, no hard break) is written in its table cell on one line, its
  soft line breaks as spaces, and parse stages the joined line; such a value
  is stored joined on the next import. `SpecDocumentMarkdown.
  wrappedParagraphJoined(value)` gives the joined text, or null. The strip's
  read-back and `SpecStripMerge.merge` count a value differing only by these
  breaks as unchanged.
- **The marker tool** (`package:tom_som_dart_runtime/spec_checks.dart`):
  `markSecondaryInPlace(yamlText, tree, kinds:, reflow:, under:)` writes a
  document's secondary prose in the reading notation in place — provenance
  notes, trace citations, the provenance-notes preamble, section references —
  with the candidates, skips and unknown id families it reports, verified
  before it is returned (`verifyMarkSecondary`). `locateAllValues` also
  locates form fields and headlines.
- **The merge back** (SOM §11.10): `mergeStrippedValue(o, b, e, pieces)`
  merges the edited text of one value back onto its original, every piece the
  strip removed put back where the diff of the stripped text against the edit
  moves its anchor (`SpecStripValueMerge` with the text, the pieces put back,
  the `PLACED` ones and the conflicts); `SpecStripMerge.merge(original,
  edited, model: …)` merges an edited `.readable.md` onto its document: the
  switches from the readable header, values matched by path, structural edits
  refused, a stale original merged three ways from a given `base` or the
  header's commit (`loadBase`, `SpecStripMerge.gitShowFile`), all or nothing,
  verified before the document is returned (`SpecStripMergeResult` with the
  report and exit code). `annotationIssuesText(value)` lists a value's
  malformed review annotations.
- **Stripped renditions** (SOM §11.10): `stripNotationText(value, options)`
  strips one value and `SpecDocumentStrip.strip(document, options, model: …)`
  a document — content, form fields, scalar list items and headlines — with
  `SpecStripOptions.fromNames(drop:, unmark:, appendix:, appendixReferences:,
  headingDivs:)` over the kinds `provenance`, `trace`, `editorial`, `aside`,
  `comments` and `all`. The result holds the stripped copy, the pieces per value
  anchored in the stripped text, the values the emptying rule kept, the
  appendix, the counts, the readable header (`SpecReadableHeader`), the
  `.readable.md` and the validity findings. `SpecReviewAnnotations.stripped()`
  is the strip with `drop: [comments]` and now strips headlines too.
- `SpecDocumentMarkdown(…, headingDivs: true)` writes sections deeper than
  level 6 as styled-div headings, and `readableHeader:` writes a readable
  header after the `docspec` line (SOM §11.1, §11.2). The parser reads
  `heading<N>` divs (N ≥ 7) as headings, skips a readable header before the
  root heading (`SpecMarkdownResult.readableHeader`) and stops at
  `<!-- readable-appendix -->` after one; a content line shaped like a heading
  div is written `\<div …`. The DocSpecs validator skips the header and stops at
  the appendix marker too. `SpecDocument.rootToExport` names the root an export
  renders; `countAnnotationsText` counts a value's annotations.
- The Markdown export no longer scans every stored key once per list item when
  it decides a table form: the keys are sorted once per export and searched.
  Rendering `tom_uam.sbp` (305,708 lines) went from 120 s to under 1 s.
- **Rejected blocks are kept for review** (SOM §11.7, DocSpecs RN-11):
  `SpecDocument.applyMarkdownResult` with `allowRejections` (and so
  `SpecDocument.fromMarkdown`) no longer drops a rejected block. It stands as a
  `rejected` div (`reason`, `line`, `field` / `section` / `kept` where a
  resolution needs them, `label`) in the text of the section it stood in, else
  its parent, at its place; the parse result's new `keptContent` holds these
  values, and an import refusing rejections never reads it. The validator
  reports each div as `rejectedBlock`; a kept document re-imports clean.
- The DocSpecs validator reads a `records` table's columns against the item
  type's own form only (the DocSpecs specification, *The record table*); an item
  type with no form of its own takes them as unchecked body lines. It no longer
  falls back to a child's one-field form, the redirection only a `refs`
  reference takes, which reported every records table of an item with a body
  form and one reference child (`GOLDE-ITEM-LST` of the Solution Blueprint) as
  `unknownField`.
- The Markdown parser reads the table layout (SOM §11.4, §11.5): form tables
  headed `| TomSpecField | Value |` (the header alone makes the table layout;
  rows bind like `Field:` labels, cells unescaped, code spans decoded,
  reference links read as their texts), several tables and `Field:` paragraphs
  in one form, section tables (`| Section | TomSpecField | Value |`) rebuilding
  child forms and list items, `refs` divs as reference items, `records` divs as
  items, and heading, `Id` and `Section` anchors equal to the section id. Two
  rejection reasons join §11.7: `unknownField` and `malformedBlock` (a broken
  table, a field given twice in either layout, a misplaced or broken `refs` /
  `records` div). The emitter's `tables` layout writes the `TomSpecField`
  header, and a value line shaped like a layout header carries one escape space
  in both layouts.
- `scanNotation(text, tomSpecs:)` (`spec_notation.dart`): the reading
  notation's scanner. One call per text value returns its fenced divs,
  bracketed spans and citation shapes (`(-> ids)`, `(<- source)`,
  `(<~ source)`) with kind, classes, id, attributes, offsets, lines and
  nesting, and the RN-10 findings (`NotationFindingCode`). Code spans, fenced
  code and the escapes `\:::` and `]\{.` are literal; an unknown kind passes
  through. `DocSpecsValidator(schema, tomSpecs:)` reports the nine findings as
  `DocSpecsViolationRule` entries with their lines, per section body and, for a
  TomSpecs rendition, per form-field value; `unknownKind` is a warning
  (`DocSpecsViolation.isWarning`) that `SbpValidation.isClean` does not count.
  `validateSpecDocument` and `SpecRootDefinition.validate` validate as a
  TomSpecs rendition. Pinned by `notation_cases.json`.
- **The Markdown emitter writes the reading-view layout** (SOM §11.4, §11.5);
  the `Field:`-line layout is no longer emitted, and the parser still reads it.
  A form's declared fields in order, each run of values that fit a cell one
  `| TomSpecField | Value |` table, a `multiParagraph` field or a value that
  cannot be a cell a `Field:` paragraph at its place; a content table that
  would read as the form table escaped with one leading space; every heading
  carries `<a id="<ID>"></a>`. `SpecDocument.toMarkdown`, `toMarkdownWithMap`
  and `validateSpecDocument` write it too; the conformance golden of this
  layout is `expected.tables.md`.
- The emitter also writes the list and section forms, each all or
  nothing: a list of single references as one `refs` div of links, a list of
  single-form items as one `records` table (`Id` with its anchor, `Title` when
  an item has a stored headline), and a section whose children are single
  forms as one `| Section | TomSpecField | Value |` table. A `refersTo` value in a table
  cell is a link `[ID](<stem>.<root id>.tomspecs.md#ID)`, or `[ID](#ID)` within
  the document (`fileStem`, `documentFiles`).
- `FormFieldSpec.multiParagraph` and `SomFormFieldMeta.multiParagraph`, read from
  the meta's `multiParagraph` key (`Field.multiParagraph`): a field whose values
  hold paragraphs or blocks. `formFieldChips` shows it as the `¶ paragraphs`
  chip (`kRenderedAnnotations` lists `multiParagraph`).
- SOM documents are named `*.tomspecs.yaml` / `*.tomspecs.md`: the YAML encoder's
  header line names `*.tomspecs.yaml`, and the impact walk discovers
  `*.tomspecs.yaml` documents in a spec root's `phase*` folders.
- `spec_impact_walk.dart`: the impact walk of the `tom_specs` change mode — `specImpactWalk`, `specImpactLevel`, `specImpactDocumentFiles`, `specImpactWalkMarkdown` (`impact_walk_cases.json`). The routing verdict is shared with the extractor as `codeSpecsClassRouting` / `codeSpecsFieldRouting`.
- `markdown` is a standard emitter (`kSpecStandardEmitters`: `openapi`, `jsonschema`,
  `icu`, `asyncapi`, `markdown`): a generation unit may name it, and the
  validator no longer reports it as unknown. It is the IR's Markdown rendering
  (`tomspecs :ir-emit --standard markdown`, DocSpecs `irspecs-md/1.0`).
- A double literal that overflows to infinity (`1e400`) reads as no value, as
  `NaN` and `Infinity` do (`typed_value_cases.json`).
- Typed values follow the canonical SOM reading: `somParseInt`,
  `somParseDouble` and `somParseNum` trim the text and refuse hexadecimal,
  `NaN` and `Infinity`.

## 1.12.0

- `mergeReviews`: the question proposing a guest reviewer offers three
  answers — (a) yes, from now on (recommended), (b) yes, the next round only,
  (c) no (SOM §11.9.9), as in the eight other runtimes and the review-merge
  corpus.
- Moves in lockstep with `tom_specs_model` 1.12.0 (an entity's datasource,
  schema and tenancy in `DAENT-IDEN`; `TDIP` routed to dataAccess and
  serverConfiguration as well).

## 1.11.0

- The generation-unit register's emitters: `SpecGenerationUnit.emitters` holds
  the standards a unit ships besides its code (`openapi`, `jsonschema`, `icu`,
  `asyncapi`; `kSpecStandardEmitters`), read like its mappings.
- Validation phase 8 reports an emitter that names no standard emitter as
  `unitEmitterUnknown` (SOM §11.2).
- Moves with `tom_specs_model` 1.11.0 (`GenerationUnitEntry.emitters`).
  Additive.

## 1.10.0

- `spec_generation_units.dart`: `specGenerationUnits` reads a document's
  generation-unit register (`GENUN-UNIT-LST`) and `specDefaultUnits` gives the
  units whose mappings hold an area — a new public API.
- The CodeSpecs extract's default units: an entry with no stored `units`
  carries every unit whose mappings hold its area.
- Moves with `tom_specs_model` 1.10.0 (no model change). Additive.

## 1.9.0

- Moves with `tom_specs_model` 1.9.0 (the generation-unit register and
  `RevisionEntry.changeId`).
- The `units` member of every section (SOM §11.2), beside `codeSpec`: the
  generation units that take the section where that differs from its area's
  default. `units(path)`, `setUnits(path, value)` (empty clears),
  `unitsPaths`; the facade's `$units`. The heading comment carries it after
  `codeSpec` (`units="a,b"`), the YAML node a `units:` key after `codeSpec:`,
  the snapshot a `units` key after `codeSpecs`; Markdown apply, list moves,
  prefix purge, assembly and review merge carry it as they carry `codeSpec`.
- Validation phase 8 (generation units): `unknownUnit`, `unitsUnrouted`,
  `duplicateUnitId`, `unitBuildsNothing`, `unitAreaMalformed`. The register is
  recognised by `@NoArtifact(generation)` with the form field `unitId` (a
  mapping by `area`), never by class name.
- CodeSpecs extract entries carry `units`, the nearest stored units at the
  entry's section or above: `units: [..]` after `routingNote` in the YAML, a
  `- units:` line after the routed-by line in the Markdown, each only when
  set; the reader reads it back. `formatVersion` stays 3.

## 1.8.1

- A new library, `package:tom_som_dart_runtime/spec_checks.dart`: the TomSpecs
  process checks as functions over a document's text, the project's own data
  passed in (`doc/spec_checks.md`). `SpecRootDefinition` bundles what a root's
  checks need (model, metadata tree, root type, DocSpecs schema), so the
  library needs no facade. The checks: the answer import from the markdown
  rendition into the YAML in place (`AnswerImporter`; an answer keeps the label
  it was written with, untimed or the owner's time), accepting every inline
  mark in place with a value-for-value check against `acceptAllMarks`
  (`acceptMarksInPlace`, for documents a whole-file re-encode cannot handle),
  required fields, the question register (its prefixes, count columns and
  statuses now a `QuestionRegisterConfig`), the feature register, the Project
  Idea coverage, the authorization cross-check and the model coverage table.
  `tom_som_dart_runtime.dart` is unchanged.

## 1.8.0

- YAML plain scalars by one rule (SOM §12.5): a non-text value is written plain
  exactly when the new public `isPlainYamlScalar` holds — no indicator first,
  no `: `, ` #` or trailing `:`, no control character or edge space, no YAML <!-- markdownlint-disable-line MD038 -- the spaces in the code span are its content -->
  1.1 special, and a core-schema null/bool/number only in a canonical form
  (`true`/`false`, decimal ints up to 15 digits, canonical decimal fractions).
  The decision no longer re-parses with package:yaml, so all nine runtimes
  write the same bytes; Dart's own output is unchanged (the Tom UAM Blueprint
  and the Meridian sample re-encode identically).
- Question and team-answer times (SOM §11.9.2, §11.9.10): a question header
  may carry its time after the id, `**❓ BQ-1 (2026-11-07T14:05+01:00) —
  topic:**`, and the team answer in its label, `**Answer
  (2026-11-07T14:05+01:00):**` (a parenthesis holding only a time is the team
  answer). `insertQuestion` and `insertQuestionAfterComment` take `at` and
  write the header time; `setAnswer` without an author writes the team answer
  with a time (reopening writes `**Answer:**`); `formatQuestionBlock` takes
  `changedAt`. A question lists `changedAt` (header) and `answerChangedAt`;
  `reviewTeamAnswerTimes` is new, and `mergeReviews` gives a copy's team
  answer its time when it writes it as an individual answer. A header
  parenthesis holding no time is malformed.

## 1.7.4

- Change times (SOM §11.9.10): comment headers, attribution tokens and
  individual answers carry the time of their last change next to the author
  (`(Alexis, 2026-11-07T14:05+01:00)`, `{@alice 2026-11-07T14:05+01:00}`,
  `**Answer (alice, 2026-11-07T14:05+01:00):**`). `insertComment`,
  `editComment`, `commentChange`, `editMarkComment`, `setMarked`,
  `markAgainst` and `setAnswer` (with an author) write it, from `at` or the
  new `clock` of `SpecReviewAnnotations`; `setMarked` keeps the token of a mark
  it writes again unchanged, and `setMarked` / `markAgainst` take an `author`.
  `changedAt` on `SpecReviewAnnotation`, `SpecMarkEntry` and
  `SpecIndividualAnswer`; `mergeReviews` carries a copy's times over. New:
  `normalizeReviewTime`, `isReviewTime`, `systemReviewTime`.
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
  is that change's comment. `listMarks()` reports `quotedChange`,
  `commentId` and `changeId`; deciding the change leaves the comment with the
  outcome in its quote; accept all / reject all leave change comments and
  remove all removes them; `setMarked` keeps them. New: `commentChange`,
  `editMarkComment`, `decideAllMarksText`. A malformed quote is an
  `annotationMalformed` finding.

## 1.7.1

- Team reviews (SOM §11.9.8): `SpecReviewAnnotations` reads attribution
  tokens after marks (`authors` and `votes`, `SpecMarkVote` with `SpecVote`,
  in `list()` and `listMarks()`; the token goes with its mark on every
  decision), individual answers (`answers`, `SpecIndividualAnswer`; the
  question's text ends before them), conflict blocks (kind
  `SpecReviewAnnotationKind.conflict`, `SpecConflictAlternative`,
  `decisionLetter`; `paragraphs()` marks them) and `open:` answers and
  decisions (`unresolved`). `counts()` adds `unresolvedQuestions`,
  `conflicts` and `openConflicts`. `setAnswer(id, answer, author:)` writes a
  member's individual answer. `removeAllAnnotations()` applies every
  conflict's decision (`SpecMarkReport.conflicts`, `SpecConflictOutcome`) and
  refuses while one is open, unresolved or malformed. `validateDocument`
  reports the §11.9.8 findings. The `toJson` methods take `team: true` for the
  team form; without it their output is unchanged.
- `mergeReviews` (SOM §11.9.9) merges a round's reviewed copies of a
  `SpecDocument` (by model path, list items by section id) or of a Markdown
  string (by heading path) into one document in the team notation, with a
  `SpecReviewMergeReport`; a copy that does not fit the base throws
  `SpecReviewMergeError`. Conformance: the driver runs
  `team_annotation_cases.json` and `review_merge_cases.json`.

## 1.7.0

- No runtime change. The chain moves with `tom_specs_model` 1.7.0, which adds
  review teams and the reviewers of a revision (additive; 1.6 documents stay
  valid).

## 1.6.20

- `SpecReviewAnnotations.paragraphs(path:, field:)` lists a value's
  paragraphs (`SpecParagraph`: index, start and end line, text, and the
  annotation kind when the paragraph is an annotation block). The index is
  exactly what `afterParagraph` of the inserts takes, by the one rule of SOM
  §11.9.1 "Paragraphs". Conformance: a new `annotation_cases.json` case.

## 1.6.19

- Question options (SOM §11.9.2): a question annotation lists its `options`
  (`SpecQuestionOption`: letter, text with continuation lines joined, bold),
  its `recommended` letter (the bold option, else the option that says
  "recommended", else the letter of a `*Recommendation:*` line) and its
  `answerLetter` (`(b)` or `**(b)**` at the start of the answer).
  `SpecQuestionDraft.recommended` writes that option bold. Conformance: a new
  `annotation_cases.json` case.

## 1.6.18

- Answers for a step folder (SOM §11.9.7): `extractAnswers` collects a
  document's (or a subtree's) answered and open questions, comments and inline
  marks, in rendition order, each with its section-id chain and its line in
  the Markdown rendition. `renderAnswers` writes them as a deterministic
  `answers.md`, grouped per document, with optional open questions and inline
  marks. `SpecAnswerExtract.counts` gives the counts. Conformance:
  `answer_cases.json`.

## 1.6.17

- Writing changes as inline marks (SOM §11.9.3): `markChangeText(old, new)`
  diffs by line, then by word, merging changes at most two words apart, so
  accepting all marks gives `new` and rejecting all gives `old`. Words are
  never split and code is never marked. `SpecReviewAnnotations.setMarked`
  (a second edit updates its mark) and `markAgainst` (against an earlier
  version) apply it to a value. Conformance: `change_mark_cases.json`.

## 1.6.16

- Reviewing inline marks (SOM §11.9.3): `revision`, `listMarks`,
  `decideMarks` (accept / reject / leave in one write, refused on a stale
  revision), `acceptAllMarks` / `rejectAllMarks` under a path,
  `removeAllAnnotations`, `applyInlineMarksText`. Each returns a
  `SpecMarkReport` for the decision log. Accepting and rejecting follow
  whitespace rules: words never join, no double space or space before
  punctuation, and a whole-line mark leaves no blank line. Malformed marks are
  left as written and reported.
- Conformance: `inline_mark_cases.json` (27 text cases, 5 scripted cases).

## 1.6.15

- Review annotations (SOM §11.9): `SpecReviewAnnotations` lists, counts,
  inserts, answers, edits, resolves and strips comment blocks
  (`> ⬆️ **C-12** (Alexis): …`), question blocks (`> **❓ BQ-81 — topic:**`
  … `**Answer:**`, single and combined) and CriticMarkup inline marks in content
  and form-field values. It also assigns missing `C-<n>` comment ids, gives the
  next free id (with a floor), returns the qualified form `SBP C-12`, and
  accepts or rejects one inline mark. Every edit is byte-stable outside the
  annotation it touches.
- `validateDocument` reports `annotationMisplaced`, `annotationMalformed` and
  `duplicateAnnotationId` as its last group.
- Conformance: `annotation_cases.json` (12 scripted cases) and four validation
  cases. Guide: `doc/review_annotations.md`.

## 1.6.14

- `multipleReferences`: a reference field without `multiple` that holds a
  comma-separated list is reported; every id of a list is still resolved on
  its own. `FormFieldSpec.multiple` reads the meta flag. Conformance:
  `multipleReferencesInSingleField`, `everyDanglingIdOfAList`.

## 1.6.13

- `missingRequiredField`: every form the document holds must fill its
  `required` fields — class-level forms and forms declared on a section
  member, in list items or not. The schema tier checked class-level forms of
  the rendition only. Conformance: `requiredFieldsFilled`,
  `missingRequiredFieldInListItemForms`, `missingRequiredFieldInMemberForm`
  (the corpus model gains `RequiredEntry`).

## 1.6.8

- Version aligned with the TomSpecs model (1.6.8); no library change.
- Conformance: `decisionStateOpenValues`, `decisionStateRejectsBool`,
  `enumValueIsCaseSensitive` — an enum field accepts its open states like any
  other value and rejects a bool or a token in the wrong case
  (`enumValueUnknown`). The corpus model's `RegistryEntry` form gains the
  `decided` field for them.

## 1.6.7

- Derived values are checked (`derivedValueMismatch`): a `productOf` field
  holds the product of its operands — numbers, or an enum's 1-based position,
  in the same form or a sibling form — to the precision it is written in, and
  a `rankOf` field ranks the instances of its form by their score, 1 to n,
  highest first.
- `countOf` targets written `./…` count only the entries beneath the section
  holding the form.
- `FormFieldSpec.productOf` / `FormFieldSpec.rankOf` read from the meta.

## 1.6.6

- Version aligned with the TomSpecs model (1.6.6); no library change.
- Conformance: `referenceAcrossRegistries` / `referenceAcrossRegistriesDangling`
  hold a reference field that names registries of two different classes — an
  id either declares resolves, one neither declares is a `danglingReference`.
  The corpus model's `RegistryLink` form gains the `crossRefs` field for it.

## 1.6.3

- The markdown codec round-trips exactly: `parse(toMarkdown(doc))` stages every
  content value, form field, list and headline at its own path (SOM §11.6,
  §11.7). For the tom_uam Solution Blueprint that was 86 form values, 703
  content values and 20 headlines read back elsewhere or merged.
  - **Slot markers.** Where the parser could not tell an owner's id-less body
    slots apart, the emitter writes `<!-- slot: <rel> -->` before the slot: text
    after anything else in the region, a form preamble that is not the default
    target, a form whose labels another form shares. The parser routes the
    following text to that slot and ends any open field. A body that reads back
    without markers gets none, so most documents render unchanged.
  - In a region with forms, label-shaped lines of a content slot carry the
    escape space too, and parse strips it.
  - A line break in a stored headline is written as `<br>` and read back.
  - Blank lines inside a value are kept, in the markdown and the YAML codec
    alike (SOM §11.3, §12.4); `SpecDocumentYaml.dedupEmptyLines` stays as a
    helper but the codec no longer applies it.
- Pinned by the regenerated corpus: a `Demo.mixed` (`MIX`) section with an
  id-less form and preamble, two id-less content slots, a second form sharing
  a label, a two-line headline and a value with two blank lines; and a
  `markdown_import_cases.json` case for a marker, an unknown marker and `<br>`.

## 1.6.2

- `SpecDocument.hasValuesUnder` answers from a prefix index (every stored key
  plus each prefix ending before a `/` or `-`), built on the first question and
  dropped by every mutator, instead of scanning every stored key per call. The
  markdown emitter, the validator and the query engine ask it once per model
  node, so rendering a large document was quadratic: the tom_uam Solution
  Blueprint (about 10,000 values) took 299 s to render and `validate_spec` 6 min
  41 s; they now take about 2 s and 10 s, with a byte-identical rendition.
  Guarded by `spec_document_values_index_test.dart` (VI-1: agreement with a full
  scan after every mutator; VI-2: 20,000 values and 20,000 queries under 2 s).

## 1.6.1

- Code fields (SOM §11.4 rule 8): a form field whose meta carries `code: true`
  (`FormFieldSpec.code`, `SomFormFieldMeta.code`) is written as an inline code
  span when its value is on one line — delimited by one backtick more than the
  longest run inside it, padded with a space when the value begins or ends with
  a backtick or a space — and the markdown import unwraps the span again. A
  value written without a span is kept as written; a multi-line value keeps the
  plain rendering. Pinned by the regenerated corpus (`expected.md`, the new
  `Demo.details.pattern` and `Card.content.selector` fields, and two new
  `markdown_import_cases.json` cases).

## 1.5.0

- Released in lockstep with `tom_specs_model` 1.5.0. Two changes break a caller: the YAML decode's `review` is null when the file has no `review:` key (check for null where it was read as a map), and the model renames two section ids (see `tom_specs_model` 1.5.0).

- The CodeSpecs gate record carries Stage B's gap lines: an `insufficient` entry may hold `gaps:`, each a `CodeSpecsGateGap` with `sectionId`, `required` and `carrier` (`<section-id>.<field>`) and its `codespecs_prompt.md` §6.3 `line`. The reader refuses gaps on any other verdict, an unknown key in a gap, an empty field and a malformed carrier; the writer puts `gaps:` after `resolution`. Additive, so `formatVersion` stays 1. Pinned by new `codespecs_record_cases.json` cases.
- Markdown import stores a pattern-list item's heading id even when it equals the positional pattern default (`UCE-USER-1`), so the id survives a later move or insert and a document's `.md` imports to the same memory as its `.yaml` (SOM §11.5). A pattern-less list's `<member>-<n>` id stays positional. Pinned by the regenerated corpus (`state.json`, `expected.docspecs.yaml`) and each v0 package's Meridian import test.
- `CodeSpecsExtractor` refuses a root that is a generation projection (D13, `CGP`) with a `CodeSpecsExtractError` naming the root, instead of answering every area with an empty extract (`codespecs_prompt.md` §5). Keyed on `SpecModel.isGenerationInput`, the root class's `@CodeSpecsProjection` marker, never on a type name. Pinned by two new `codespecs_extract_cases.json` root cases.
- DocSpecs schema findings on a SOM document name the document path to fix:
  `SpecDocument.toMarkdownWithMap` / `SpecDocumentMarkdown.exportRootWithMap`
  return the rendition with its heading-line → path map
  (`SpecMarkdownRendition.pathAtLine`), and `validateSpecDocument` renders,
  validates and fills `DocSpecsViolation.path` (SOM §14). Pinned by
  `docspecs_path_cases.json`.
- A typed field (`int`, `double`, `num`, `bool`) holding text its type cannot
  read is no longer read as unset. `validateDocument` reports it with the new
  code `valueTypeMismatch`; `SpecEditor.value` / `formValue` throw a
  `FormatException` on it; `setValue` / `setFormValue` refuse such a string
  (SOM §9). Enum fields keep their forgiving read and `enumValueUnknown`.
  Pinned by `validation_cases.json` and `editor_cases.json`.
- An empty document encodes as `document:` with its root key and an empty
  mapping (`  SBP D00SolutionBlueprint: {}`) instead of `document: {}`, so the <!-- markdownlint-disable-line MD038 -- the spaces in the code span are its content -->
  file still records which document root it is (SOM §12.3 rule 4). Decode still
  accepts `document: {}`. Pinned by a new `yaml_review_cases.json` case.
- A list item is known by its own section id in `SpecQueryEngine`: the
  `sectionIdExact` / `sectionIdPrefix` filters and the projection's `sectionId`
  use the item's stored id, else its positional id — the id its markdown heading
  carries — instead of the list field's id (llm_and_d4rt_tools.md §6). A list's
  own id now matches the list, not its items. Pinned by four new
  `query_cases.json` cases and the regenerated `projection_cases.json`.
- **Breaking:** `SpecYamlContents.review` is `null` when the file has no
  `review:` key and a map — possibly empty — when it has one, so decode → encode
  no longer adds `review: {}` to a document that never had a review pass
  (SOM §12.1). Pinned by a new `yaml_review_cases.json` case.
- Markdown import binds the prose of a section whose only body member is a form
  — the class-level `@Form` on `content` — as that form's preamble, where the
  YAML codec keeps it, instead of on the section's own path (SOM §11.6). A
  SOM-rendered Solution Blueprint now imports back clean on all three tiers.
  Pinned by a new `markdown_import_cases.json` case.
- The review pass follows one scalar rule in every port (SOM §12.5): plain
  scalars typed by the YAML 1.2 core schema on decode, and
  `SpecDocumentYaml.reviewScalar` writing a float that reads back as itself —
  `.inf`, `-.inf` and `.nan` for the non-finite values, which were written as
  `Infinity` and `NaN` and read back as strings. Pinned by two new
  `yaml_review_cases.json` cases.

## 1.4.1

- No change of its own: released in lockstep with `tom_specs_model` 1.4.1.

## 1.4.0

- `SpecDocument.moveListItem(model, itemPath, toIndex, {toList})` reorders a
  list item, or moves it to another list of the same element class; the
  section id is the identity and the path the position (SOM §9). Values travel
  with the item, an anonymous item keeps its old id, and a cross-list stored id
  must fit the destination pattern. `SpecDocumentYaml.rekeyReview` re-keys the
  review pass with the move's path map. Pinned by `list_move_cases.json` in all
  nine runtimes.

- `validateDocument` reports `countMismatch` when a `countOf` form field
  (`FormFieldSpec.countOf`) states a number that is not a whole number or not
  the number of entries the document holds (SOM §9, phase 6). Pinned by the
  `countMatches` / `countMismatch` validation cases in all nine runtimes.

- `SpecDocument.assemble(fragments)` (`spec_document_assembly.dart`) builds one
  document from fragments of the same root, merging their stores field by
  field and refusing any place two fragments both write
  (`SpecAssemblyOverlap`). Pinned by `assembly_cases.json` in all nine
  runtimes (SOM §12.9).

- `CodeSpecsGate` runs Stage A of `codespecs_prompt.md` §4 — A1 to A5 — as one
  gate over (model, document, catalogue, schema), reporting each check's
  findings and never stopping at the first; a check that could not run is
  reported as not run, and the gate does not pass. A4 (required marker
  arguments have populated sources) and A5 (structured carriers still offered)
  are new; their tables come from the catalogue's new `gate` block
  (`CodeSpecsRequiredArgument`, `CodeSpecsCarrier`, `CodeSpecsFieldRef`).
  Pinned by `codespecs_gate_cases.json` in all nine runtimes.

- Reading Phase-4 files back (`spec_codespecs_records.dart`):
  `CodeSpecsExtract.fromYaml` (the inverse of `toYaml`, byte-stable;
  refuses an unknown `formatVersion` and a disagreeing `entryCount`);
  `CodeSpecsGateRecord` reads and writes `gate.verdicts.yaml` in a checked
  shape, with `withVerdict` and `checkAgainst(catalog)`; and
  `CodeSpecsExtractSet.fromFiles` / `fromDirectory` read a run's extracts
  scoped by its gate record. Errors are `CodeSpecsRecordError`. Pinned by
  `codespecs_record_cases.json` in all nine runtimes.

- `CodeSpecsAreaCatalog.steps` carries the `codespecs_mapping.md` §4.4.6
  authoring-step table as `CodeSpecsStep` rows (`number`, `title`, `slice`,
  `placedBy`, `areaCodes`), with `stepNumbered` and `stepsFor(area)`. A
  catalogue without `steps` still loads, with none. Pinned by
  `codespecs_extract_cases.json`'s `stepCases` in all nine runtimes.

- `DocSpecsDocument.replaceSectionBody(text, sectionId, body)` replaces one
  DocSpecs section's own body by id and keeps every other byte (SOM §14). It
  refuses an unknown or duplicated id and a body that would add a heading or
  leave a fence open. `DocSpecsDocument.allSections` walks the section tree.
  Pinned by `docspecs_replace_cases.json`.
- `SpecDocumentYaml.encode(..., review:)` writes the `review:` pass back, so a
  runtime load followed by a save keeps a reviewed document's review state
  (before, the pass was decoded and silently dropped on save). The writer
  (`writeReviewPass`) is a canonical pass-through: entries by path, fields by
  name, decode followed by encode byte-identical. `staleReviewPaths(model,
  document, review)` reports review entries whose path no longer resolves.
  The TomSpecs editor's own review writer is replaced by it. Pinned by
  `yaml_review_cases.json`.
- `SpecDocument.applyMarkdownResult(result, {allowRejections})` applies a parsed
  Markdown import as a full overwrite of the roots it covers (SOM §11.7): purge,
  then write content, forms, lists, headlines and codeSpecs through the
  installed path normalizer. A result with rejections is refused unless
  allowed. `SpecDocument.fromMarkdown(text, model)` loads a fresh document and
  returns it with the parse report (`SpecMarkdownImport`). Pinned by the
  `markdown_apply_cases.json` corpus table. Every consumer that loads a spec
  from Markdown used to carry its own copy of this step.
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

## 1.3.3

- Version follows the TomSpecs model to 1.3.3, which the generated
  `tom_som_dart_v0` facade pins.
- Markdown export (SOM §11.4 rule 2): consecutive `@Form` field groups are now
  separated by one blank line, also after a multi-line value, so a markdown
  viewer renders each `FieldName: value` group as its own paragraph and a
  markdown list ending a value no longer swallows the next `Field:` line as a
  lazy continuation. Parse and the DocSpecs validator accept the layout with
  or without the separator; values round-trip unchanged. Exported `*.md` files
  gain blank lines inside form blocks — nothing else about the format moves.

## 1.3.2

- Version realigned to TomSpecs model 1.3.2 (lockstep with `tom_som_dart_v0`).
- No behavioural change to the runtime itself: 1.3.2 carries a test-only fix in
  `tom_specs_model`, whose shipped tests read a workspace sibling and crashed in
  a hosted install.

## 1.3.1

- Version realigned to TomSpecs model 1.3.1 (lockstep with `tom_som_dart_v0`).
- No behavioural change to the runtime itself; 1.3.1 corrects dependency
  constraints across the release set so the published chain resolves to a set
  that actually compiles together.

## 1.3.0

- Version realigned to TomSpecs model 1.3 (lockstep with `tom_som_dart_v0`).
- No behavioural change to the runtime itself: the model-side work in this
  release (`ImportanceBand`, and the three-band risk entries moved onto the
  five-band matrix) reaches consumers through the regenerated facade and
  metadata, both of which this runtime reads generically.

## 1.2.0

- Version realigned to TomSpecs model 1.2 (lockstep with `tom_som_dart_v0`).
- No behavioural change to the runtime itself: the model-side work in this
  release (the four value enums bound to 20 form fields) reaches consumers
  through the regenerated facade and metadata, both of which this runtime reads
  generically.

## 1.1.0

- The CodeSpecs extractor (`spec_codespecs_extract`) emits extract format 3:
  entries additionally carry the enclosing section instance's `headline`
  (format 2) and the nearest enclosing list-item instance's stored
  `instanceId` (format 3). Both fields are copy-only and additive.
- Version realigned to TomSpecs model 1.1 (lockstep with `tom_som_dart_v0`).

## 1.0.0

- First packaged release of the generic Dart SOM runtime.
- Version tracks the TomSpecs model version; the typed `tom_som_dart_v0` facade
  pins the same version.
