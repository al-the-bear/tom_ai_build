# Running the process checks: the `tomspecs :spec-*` commands

The `tomspecs :spec-*` commands run the TomSpecs process checks on any project's specification
document: what a project runs at a gate beyond the three validation tiers. Each
check is a command; the checks themselves are library functions of
`package:tom_som_dart_runtime/spec_checks.dart`, and these commands are the thin
CLI over them.

```bash
dart pub global activate tom_specs_clitool
dart pub global run tom_specs_clitool:tomspecs :<check> <arguments>
```

Inside this repository, `dart run tom_specs_clitool:tomspecs` from the
package folder does the same.

## The checks

| Check | Arguments | What it answers |
| --- | --- | --- |
| `:spec-render` | `<doc.tomspecs.yaml> [<rendition.md>] [--force]` | Decode, DocSpecs schema and instance tiers; with a second path also writes the markdown rendition, unless that rendition holds review annotations the YAML lacks ([A rendition holding review annotations](#a-rendition-holding-review-annotations)). Findings go to stderr, the summaries to stdout. |
| `:spec-readable` | `<doc.tomspecs.yaml> [<out.readable.md>] [-drop:<names>] [-unmark:<names>] [-appendix:<names>] [--appendix-references] [--heading-divs]` or `--merge-onto <doc.tomspecs.yaml> <edited.readable.md> [--base <file>] [switches] [--write]` | Writes a readable rendition with the chosen kinds dropped, unmarked or moved to an appendix, or merges an edited one back onto the document; see [Readable renditions and the merge back](#readable-renditions-and-the-merge-back); `tom_md_export` turns it into a PDF or an HTML page ([Exporting it as PDF or HTML](#exporting-it-as-pdf-or-html)). |
| `:spec-import-answers` | `[--dry-run] [--allow-other-edits] [--section <path\|anchor>] [--prm <prm.tomspecs.yaml> --change-items <ids>] [--allow-released] <doc.tomspecs.yaml> <rendition.md>` | Imports the answers typed into the rendition into the YAML, in place and verified, then validates and regenerates the rendition. A rendition that differs in more than answers is refused (exit 2). An answer keeps the label it was written with: `**Answer:**`, or the owner's `**Answer (<time>):**`. With `--section` (a document path, or the anchor of a heading of the rendition) it imports the edits of that section instead: its text, its form fields (typed per the model), list items added, removed or reordered, and headlines, each listed as `EDIT <store> <path>` (an item named `<list>@<section id>`, since items are matched by their id, not their position). An edit anywhere else is refused (exit 2); the YAML keeps its layout wherever its values did not change. The MD Browser's *Edit with the holder* imports this way. |
| `:spec-accept-marks` | `<doc.tomspecs.yaml> [--under <ID>/<ID>] [--write]` | Accepts every inline change mark in place, keeping the file's layout, and checks every value against the runtime's `acceptAllMarks` before `--write` writes. `--under` limits it to one section (the section ids of the YAML keys). A release change mark (a mark followed by a change-item token, SOM §11.9.3) is left as written and counted. For a document too large for a whole-file re-encode. |
| `:spec-mark-secondary` | `<doc.tomspecs.yaml> [--under <ID>/<ID>] [--kinds provenance,trace,editorial,references] [--reflow] [--all] [--write]` | Writes the secondary prose (provenance notes, trace citations, the provenance-notes preamble, section references) in the reading notation, in place; a dry run without `--write`. See [Marking secondary prose](#marking-secondary-prose). |
| `:spec-normalize` | `<doc.tomspecs.yaml>... [--dry-run] [--worklist <file.md>] [--stage-folder <dir>] [--json]` | The one-time pass to canonical value Markdown: the provenance notes in the reading notation, the review flags as comment marks, every Markdown value in its canonical form, written with its rendition; reports what it changed per case and lists what is left as a worklist. See [Normalizing a document's values](#normalizing-a-documents-values). |
| `:spec-lint` | `<doc.tomspecs.yaml>... [--config <.markdownlint-cli2.yaml>] [--markdownlint <command>] [--spec-root <dir>] [--strict] [--json]` | Every Markdown value of the documents, in its canonical form, checked against the shared Markdown lint rules with MD024 left out; each finding named by its document path and its line in the value. Placeholders left in values (`TBD`, `TODO`, …, and the project's `checks/placeholders.yaml`) as warnings. For gates and the quality manager. See [Linting a document's values](#linting-a-documents-values). |
| `:spec-required-fields` | `<doc.tomspecs.yaml>` | Every form holds the fields the model marks required (`MISSING`); its int, bool and enum fields hold values of their type (`TYPE`); and the ISO/IEC 25010 cross-map (`I25CV`, the Blueprint's quality model) has exactly one entry per characteristic (`ISO25010`). See [The ISO/IEC 25010 cross-map](#the-isoiec-25010-cross-map). |
| `:spec-question-register` | `<doc.tomspecs.yaml> <index.md> [--write]` | A question index file against the document's question blocks; `--write` rewrites its status counts, the sentence below them and the id range. |
| `:spec-feature-register` | `<sbp.tomspecs.yaml>` | Every functional requirement linked by exactly one feature; every linked id and prototype feature resolving; the stated total matching. |
| `:spec-blueprint-coverage` | `<sbp.tomspecs.yaml>` | The upper-level lists held to the lower levels they sum up, without deriving them: every requirement (`FRE`, `TERQ`, `SECRQ`, `ORRQ`) named by exactly one in-scope item (`scopeUnassigned`, `scopeAssignedTwice`); every handler a custom authorization requirement names declared in the access handler registry, and every declared one named (`handlerUndeclared`, `handlerUnused`); every operation naming a screen among its caller screens (`SVOCT.callerScreens`) named by an action of that screen (`SCRAC.operations`), and the other way round (`actionMissing`, `callerScreenMissing`). |
| `:spec-idea-coverage` | `<project_idea.md> <sbp.tomspecs.yaml> [--exclusions <yaml>] [--all]` | Every Project Idea id cited by a requirement's source, carried by a covered id, or excluded by a record. `--all` lists the covered ids too. |
| `:spec-authorization` | `<document.tomspecs.yaml>...` or `--spec-root <dir>` | Operations, the role matrix, screens and use cases agree, each list read from the document of the set that holds it; every operation's caller screens admit a holder of its entitlement (check J); the role lists, the entitlements and the process roles agree (checks G, H and I, below). An input holding none of the lists is refused (`nothingToCheck`, exit 2). |
| `:spec-coverage` | `<sample.tomspecs.yaml> <sbp.tomspecs.yaml> [<old.tomspecs.yaml>] [--tsv <out.tsv>]` | How much of the model the document fills, per configured row, and the class of every empty section. |
| `:spec-text-references` | `<doc.tomspecs.yaml>... [--json]` | The identifiers the documents' texts name — code spans, use-case extensions — against the set's registries, and REST shapes in operations and interfaces that are not REST, as warnings by document path; see [References written in a text](#references-written-in-a-text). Exits `0`. |
| `:spec-operations` | `<doc.tomspecs.yaml>... [--json]` | The operation registry agrees with itself: ids and names, the screens' primary actions, idempotency keys, the error codes the texts name, the business-object twins (findings, exit `1`); members typed unlike their primary entity's attributes (warnings); see [The operation registry](#the-operation-registry). |
| `:spec-data-model` | `<doc.tomspecs.yaml>... [--json]` | The data model agrees with itself: keys' columns and foreign keys are attributes of their entity, enumeration attributes name their enum, business objects' key states are their entity's states (findings, exit `1`); relationship summaries and uuid attributes against the relationships (warnings); see [The data model](#the-data-model). |
| `:spec-message-keys` | `<doc.tomspecs.yaml>... [--json]` | The message-key registry: no key twice, every key with its default copy and the placeholders it declares, a copy key on every enum value and error code, every key a field or text names registered; all findings (exit `1`); see [The message keys](#the-message-keys). |
| `:spec-usage` | `<doc.tomspecs.yaml>... [--json]` | The registry entries nothing reaches, per kind — external systems, interfaces, screens, operations, rules, acceptance criteria, entities, actors —, as warnings (exit `0`); reviewed leads in `checks/usage_exceptions.yaml` stay quiet; see [What nothing reaches](#what-nothing-reaches). |
| `:spec-inventory` | `<doc.tomspecs.yaml>... [--out <file.md>] [--json]` | The inventory a consistency round works from: per element kind every entry, where it is defined and how often each top-level section and each document names it, a zero marked as a lead; a checklist, always exit `0`; see [The inventory](#the-inventory). |
| `:spec-check` | `<doc.tomspecs.yaml>... [--spec-root <dir>] [--config <file>] [--rounds <n>] [--strict] [--json]` | The project's scripted checks: D4rt scripts over the document set, configured in `checks/scripted_checks.yaml`, run in one process on one warm interpreter; findings by check and path, a `finding` sets exit `1`, a `warning` only with `--strict`; see [Scripted checks](#scripted-checks). |
| `:spec-fill-frem` | `<doc.tomspecs.yaml> [--dry-run] [--rendition <doc.tomspecs.md>]` | Fills every functional requirement's `FREM` (version, last modified, modified by) from the document's git history; see [Filling FREM from git](#filling-frem-from-git). |
| `:spec-sync-report` | `<doc.tomspecs.yaml>… [--pairs <ids>] [--at-gate] [--json]` | The document-set validation; a set holding a release document `PRM` is checked with its Blueprint too; see [Checking a release document with its Blueprint](#checking-a-release-document-with-its-blueprint). |
| `:spec-prm-migrate` | `--blueprint <sbp.tomspecs.yaml> [--detail <doc.tomspecs.yaml>…] --prm <prm.tomspecs.yaml> [--expected-revision <rev>] [--stage-folder <dir>] [--dry-run] [--json]` | Moves the Blueprint's deprecated release fields into a release document (`PRM`) and lists the texts a person moves; see [Moving the release fields into the PRM](#moving-the-release-fields-into-the-prm). |
| `:spec-sync-check` | `(--release <folder> \| --files <file>…) [--partner <folder>] [--partner-product <id>] [--agreed <folder>] [--point <id>] [--out <file.md>] [--result <file>] [--plan-out <file>] [--filed <file>] [--json]` | One verdict per shared section against the partner product and the agreed versions; see [Shared sections between products](#shared-sections-between-products). Exits `1` on differences. |
| `:spec-sync-agree` | `--release <folder> --partner <folder> --point <id> [--decision <file>] [--date <date>] [--expected-revision <rev>] [--stage-folder <dir>] [--force-released] [--dry-run] [--json]` | Writes the agreed versions of a synchronization point that passes, the point `agreed` or `decided`; see [When a point passes](#when-a-point-passes-spec-sync-agree). |
| `:spec-consolidate` | `(--releases <folder>… \| --tag <tag>:<folder>…) [--repo <dir>] [--major <n>] [--out <file.md>] [--json]` | What the released releases of a major delivered; see [Consolidating a major](#consolidating-a-major). Exits `1` with findings. |
| `:spec-dep-check` | `--prm <file> --quests-root <dir> [--blueprint <file>] [--integration <file>] [--prm-set <file>…] [--since <commit>] [--gate <id>] [--json]` | The release document's dependency changes and change items against the todo files, read-only; see [Checking dependencies against the todos](#checking-dependencies-against-the-todos). Exits `1` with findings. |
| `:spec-dep-update` | `--prm <file> --quests-root <dir> --owner-quest <quest> … (--plan-out <file> \| --applied <file>)` | The dependency update: files, back-syncs, runs this check and writes the planning state into the `PRM`; see [`release_tools.md`, The dependency update](release_tools.md#the-dependency-update). Exits `1` with findings. |
| `:spec-derivation-check` | `(--release <folder> \| --files <file>…) --backlinks <file> [--tests-map <file>] [--out <file.md>] [--result <file>] [--json]` | Every criterion and example has a mapped test, every test a section, every mapped id exists, every category F item's clarification its regression test; see [The defect tools](#the-defect-tools). |
| `:spec-red-green` | `--release <folder> --item <id> --repo <dir> --base-ref <tag> [--release-ref <ref>] [--worktrees <dir>] [--package <path>] [--repeat <n>] [--runner testkit\|command] [--test-command <template>] [--tests <id>…] [--backlinks <file>] [--tests-map <file>] [--dry-run] [--json]` | A defect item's regression tests on the base and on the release, the evidence recorded; see [The defect tools](#the-defect-tools). |
| `:spec-suite-check` | `(--release <folder> \| --files <file>…) --backlinks <file> --suite <baseline>… [--result <file>] [--json]` | Every test mapped to a clarification is in the suite and passes; see [The defect tools](#the-defect-tools). |
| `:spec-regression` | `[--baseline <frozen baseline>] --run <suite>… [--release <folder>] [--inverted <file>] [--final] [--freeze <release folder>] [--out <file.md>] [--result <file>] [--json]` | Today's run against the base release's frozen baseline: regressions, planned inversions, new tests; the run frozen as the release's baseline; see [The regression and the frozen baseline](#the-regression-and-the-frozen-baseline). Exits `1` with findings. |
| `:spec-root-migrate` | `--spec-root <folder> --version <version> --product <id> [--refs <folder>…] [--providers <file>] [--commit] [--dry-run] [--json]` | Moves a spec root in today's layout into `releases/<version>/` with its release document, the references rewritten, then relinks the links out of the moved folders as a second step; see [Moving a spec root into the release layout](#moving-a-spec-root-into-the-release-layout). |
| `:spec-release-view` | `--release <folder> [--later marked\|omitted] [--path <doc path>] [--out <file.md>] [--json]` | The release's documents filtered by the features it delivers; see [Release views, notes and traces](#release-views-notes-and-traces). |
| `:spec-release-notes` | `--release <folder> [--base <folder>] [--out <file.md>] [--json]` | The release's change set, delivery and diff summary (DocSpecs `release-notes/1.0`); see [Release views, notes and traces](#release-views-notes-and-traces). |
| `:spec-trace` | `--release <folder> (--item <id> \| --section <path>) [--extracts <dir>] [--backlinks <file>] [--tests-map <file>] [--evidence <dir>] [--phase <n>] [--out <file.md>] [--json]` | From a change item to its sections, areas, code and tests, with the trace strip; see [Release views, notes and traces](#release-views-notes-and-traces). |
| `:spec-major-baseline` | `--release <folder> (--previous <folder> --repo <dir> [--consolidation <file>] [--date <date>] [--author <id>] [--expected-revision <file>=<rev>] [--stage-folder <dir>] [--dry-run] \| --clarifications <file.md> [--change-item <id>] \| --check-clarifications <worklist.md>) [--backlinks <file>] [--tests-map <file>] [--json]` | The history reset at a major, and the clarification merge's worklist and check; see [The history reset at a major](#the-history-reset-at-a-major). The check exits `1` with findings. |

Exit codes: `0` clean, `1` findings, `2` usage error (or a refused import).
The model is the one the installed `tom_som_dart_v0` embeds; the document's
root is read from the document.

## A rendition holding review annotations

A reviewer answers questions and writes comments in a document's rendition
(`*.tomspecs.md`); they reach the YAML only through `:spec-import-answers`.
So no command overwrites a rendition that holds review annotations its YAML
lacks. Before it writes a rendition, a command compares it with the YAML of
record as it stands on disk, read as `:spec-import-answers` reads them:

- an answer to a question (the team answer, or a member's individual answer)
  the YAML does not hold, or holds differently;
- a comment block the YAML does not hold;
- an inline comment, a reply in a comment thread, the YAML does not hold.

When it finds one, it writes nothing for that document and refuses with
`renditionHoldsReview` (exit `2`), naming each annotation (its kind, the
question or comment id, the section it stands in) and the remedy. Import them first with
`tomspecs :spec-import-answers <doc.tomspecs.yaml> <rendition.md>`, or pass
`--force` to discard them on purpose. With `--json` the refusal lists them
under `losses`.

The guard holds for every command that writes a rendition: `:spec-render`,
`:spec-readable --merge-onto --write`, `:spec-fill-frem`,
`:spec-import-answers` (against the document it is about to write), the
document-set writers (`:spec-backfill`, `:spec-prefill`,
`:spec-derive-fields`, `:spec-normalize`, `:spec-rename-id`,
`:spec-prm-migrate`) and the release tools that write documents or their
`PRM` (`:spec-round-end`, `:spec-impact-set`, `:spec-release-report`,
`:spec-change-set`, `:spec-merge`, `:spec-take-in`, `:spec-replay`,
`:spec-sync-agree`, `:spec-major-baseline`, `:spec-red-green`,
`:spec-dep-update`); each takes `--force`. A command writing several
documents checks every rendition before it writes any. `:spec-normalize`, a
batch pass, reports each refused document and writes the others, then exits
`2`.

What a command removes on purpose, such as a resolved comment, is never a
loss: the YAML of record still held it when the rendition was made.

## What backfill leaves to the reader

`:spec-backfill` reviews what it carried into the Blueprint before it writes
(`lib/src/backfill_review.dart`):

- **A citation of the Blueprint by its file** — a code span naming the
  Blueprint's YAML, its rendition or the older `<stem>.md`, followed by a comma
  (`` (`tom_uam.sbp.tomspecs.md`, *Business Goals*, `INSC > GOALS`) ``) — loses
  the file element, since the citation now names a place of the same document
  (`REWROTE`).
- **Every other mention of the Blueprint** — its file outside a citation, the
  word "Blueprint" — is listed for the reader to reword (`SELFREF`): changing
  prose is a person's decision.
- **The sections to reread**: for each place the run wrote, the nearest
  section above it that holds text of its own, once, unless the run wrote that
  text itself (`REREAD`). A summary or scope text that a decided change below
  it may have outdated needs judgement, not a count.

With `--json` they are the `review` object: `rewritten`, `selfReferences`
(`path`, `field`, `kind` `fileName` or `blueprint`, `excerpt`) and `reread`.

## References written in a text

A text names far more than its reference fields. Two checks resolve what it
names:

- **Section ids, a finding.** `:spec-validate` (the instance tier, every
  runtime) reports `danglingProseReference` for a same-document reference
  `[ID]`, or a bare section id of a registry the document reaches
  (`INEN-INTE-UC-12`), that names no section of the document. In a document set
  (`:spec-sync-report`) a bare id of another document's registry and a link
  `[ID](<file>#ID)` resolve against every document of the set
  (`crossProseReferenceDangling`). The rule: `tom_specs_model_rules.md`
  §6.2.8. A reference field the instance tier passes over because its
  registry is another document's is resolved against the set the same way
  (`crossReferenceDangling`; `tom_specs_model_rules.md` §6.2.1).
- **Identifiers and REST shapes, warnings.** `:spec-text-references` reads the
  code spans of every value's prose (fenced code and blockquotes left out), and
  the whole text for use-case extensions and REST shapes, and lists what a
  person judges:

| Warning | When |
| --- | --- |
| `unknownSectionId` | A code span holds a section id of a registry the set reaches, and no document of the set holds that section. |
| `unknownAttribute` | A code span `Entity.attribute` names an entity of the set, and the entity has no such attribute (its attributes' headlines and column names, its keys' columns). |
| `unknownEnumValue` | A code span `EnumName.value` names a domain enum, and it has no such value (`DMEVA.valueId`). |
| `unknownIdentifier` | A code span matches a pattern of a kind in `checks/text_references.yaml`, and none of the matching kinds' registries declares it. |
| `unknownUseCase`, `unknownExtension` | A text names `UC-12 extension 2a`, and no use case is `UC-12` (its id, the number its headline starts with, or its id after `INEN-INTE-`), or it has no extension headed `2a`. |
| `restShape` | A text of an operation whose API style is not `rest` (no style is Tom's POST contract), or of an external interface whose stated style is not `rest`, holds an HTTP method with a path (`GET /users/{id}`), problem details (`application/problem+json`, RFC 7807 / 9457) or content negotiation. |

The kinds a project names by pattern, and the registries each resolves against:
`operation` (`SVOPE.operationName`), `member` (the request and response
members' headlines), `attribute` (every entity's attributes), `enumValue`
(every enum value), `messageKey` (`MSGKE.key`), `handler`
(`AZHAN.handlerName`), `role` (`AZRO.roleName`), `entitlement`
(`ENT.entitlementName`, `RESKEY.resourceKey`), `errorCode`
(`SYERCO.errorCode`, `ERCEN.code`), `setting` (the `settingKey` of the four
setting registries), `job` (`SCJOB`), `rule` (`BIRU`) and `requirement` (`FRE`,
`TERQ`, `SECRQ`, `ORRQ`; the last three by id, headline number or headline). A
code span matching the patterns of several kinds resolves when any of them
declares it. Without the file only the section ids, the qualified names, the
extensions and the REST shapes are read. Tom UAM's file:

```yaml
# <spec-root>/checks/text_references.yaml
kinds:
  messageKey: ['^uam\.[a-z]']
  entitlement: ['^uam\.[a-z]']
  errorCode: ['^UAM-[0-9]{3}-[A-Z]']
  operation: ['^[a-z][a-z0-9]*[A-Z][A-Za-z0-9]*$']
  member: ['^[a-z][a-z0-9]*[A-Z][A-Za-z0-9]*$']
  attribute: ['^[a-z][a-z0-9]*[A-Z][A-Za-z0-9]*$']
  enumValue: ['^[a-z][a-z0-9]*[A-Z][A-Za-z0-9]*$']
  handler: ['^[a-z][a-z0-9]*[A-Z][A-Za-z0-9]*$']
  setting: ['^[a-z][a-z0-9]*[A-Z][A-Za-z0-9]*$']
  requirement: ['^(FR|TR|SR|OR)-[0-9]+$']
  rule: ['^BR-[0-9]+$']
exceptions: []
```

A warning is a lead: a reviewed one that is right as written goes into
`exceptions`, a convention the registries do not declare (a key built from two
names) into `ignore` as a pattern. `--json` prints the report as `spec-text-references`: `values`,
`identifiers`, `counts` per warning and the `warnings`, each with its document,
path, field, identifier and message.

## The operation registry

`:spec-operations` reads each document of the set on its own: its server
operations (`SVOPE`), its screens (`SCREN`) and its business-object operations
(`OBOP`). The error codes a text may name (`ERCEN.code`, `SYERCO.errorCode`)
and the entities with their attributes are the whole set's.

| Code | Kind | When |
| --- | --- | --- |
| `operationIdMismatch` | finding | An operation's item id is not `SVOPE-OPER-` and the kebab form of its `operationName` (`createTenant` → `SVOPE-OPER-CREATE-TENANT`). A positional id (`SVOPE-OPER-3`) carries no name and is not read. |
| `operationNameDuplicate` | finding | Two operations of one document have one `operationName` (reported at the second). |
| `primaryActionNotCalled` | finding | A screen's primary action (`SCETR.primaryAction`) is an operation none of the screen's actions calls (`SCRAC.operations`). |
| `idempotencyKeyMismatch` | finding | The idempotency (`SVOCT.idempotency`) is `idempotentWithKey` and the request has no idempotency-key member (headed `idempotencyKey`), or the request has one and the idempotency is another. |
| `errorCodeNotListed` | finding | A text of the operation — any value below it, its members' included — names a declared error code that neither its `errorCodes` nor its item error codes (`SVOIE-CODE-LST`, the codes it reports for an item it leaves undone while the call succeeds) list. |
| `twinIdempotencyMismatch` | finding | A business-object operation (headed with the operation's name, or carrying its kebab form in its id) states an idempotency (`OOEG.idempotent`: `With an idempotency key …`, `Yes …`, `No …`) other than its server operation's. |
| `twinAuthorizationMismatch` | finding | The business-object operation's authorization text names keys in code spans of which none is, or is a dotted sub-key or parent key of, the server operation's entitlement patterns, resource key or roles (a custom handler's keys are not compared); or it says the operation is public (it starts with `public` or `none`) while the server operation is not. A text in prose alone is not compared. |
| `memberTypeMismatch` | warning | A member named like an attribute of the operation's primary entity has another type; compared only when both types are of the model's data types (`string`, `integer`, `decimal`, `date`, `dateTime`, `binary`, `boolean`, `uuid`, `json`, `enumeration`). |

`--json` prints `spec-operations`: `operations`, `screens`, `twins`, `counts`
and the `findings`, each with its code, `warning`, document, path, field and
message. The paging of `list*` operations is a project's convention and not
checked.

## The data model

`:spec-data-model` reads each document of the set on its own: its entities
(`DAENT`) with their attributes (`DAATT`: named by headline and column name)
and keys (`KEATT`), its relationships (`ENRLE`), its domain enums (`DMENE`)
and its business objects (`BJOEN`). Every entity holds its primary key `id`
without declaring it.

| Code | Kind | When |
| --- | --- | --- |
| `keyColumnUnknown` | finding | A key's column (`KEATT.keyColumns`, comma-separated) is no attribute of its entity. |
| `foreignKeyAttributeMisplaced` | finding | A relationship's foreign-key attribute (`ENRLE-NAVI.foreignKeyAttribute`) is no attribute of the entity on the side `foreignKeyLocation` names: the source or the target (its entity reference, else its participants' entity names); a junction table names no side. |
| `enumerationWithoutEnum` | finding | An attribute of data type `enumeration` names no domain enum (`DAATT-DTEN.domainEnum`). |
| `keyStateUnknown` | finding | A business object's key state (`BJOEN-LIFE.keyStates`, comma-separated) is no value (`DMEVA.valueId`) of its entity's state enum: the entity of the object's name, its enumeration attribute `state` (else `status`), that attribute's domain enum. Without them nothing is checked. |
| `relationshipSummaryMismatch` | warning | An entity's relationship summary (`DAENT-RELA`: parent, child and referenced entities, prose) names an entity — its name as a whole word — that no relationship links it to, or a relationship links an entity the summary does not name. |
| `uuidNotForeignKey` | warning | An attribute of data type `uuid` that is not its entity's own key (`id`, or a column one of its keys names) is the foreign-key attribute of no relationship. A relationship whose foreign-key location is its source or target counts only that entity's attribute (attribute ids are unique per entity); a junction table counts the attribute wherever it lies. |

`--json` prints `spec-data-model`: `entities`, `relationships`,
`businessObjects`, `counts` and the `findings`, each with its code,
`warning`, document, path, field and message.

## The message keys

`:spec-message-keys` reads each document's message-key registry (`MSGKE`) on
its own; what is registered is the whole set's. A key's default copy
(`defaultCopy`) is its text for the document's default locale; the copies of
other locales (`MSGLV`) are no part of the specification and are not read.

| Code | When |
| --- | --- |
| `messageKeyDuplicate` | Two entries of one document register one key (reported at the second). |
| `defaultCopyMissing` | A key has no default copy. |
| `placeholderMismatch` | The default copy uses a placeholder (`{name}`, or an ICU argument's name, `{count, plural, …}`) the key does not declare (`placeholders`, comma-separated), or the key declares one the default copy leaves out. |
| `copyKeyMissing` | An enum value (`DMEVA`) or an error code (`ERCEN`) carries no copy key (`copyKey`). |
| `messageKeyUnregistered` | A field referring to a key (`refersTo: MSGKE.key`: a copy key, a label, a description key) names a key no document of the set registers; or a text writes one as a code span — a dotted name of three segments or more whose first two segments are a prefix registered keys use (`uam.error.` of `uam.error.validation`), and no entitlement or resource key nor a name below one. |

`--json` prints `spec-message-keys`: `keys`, `references`, `counts` and the
`findings`, each with its code, document, path, field and message. The
synthetic coverage sample (`exercise_full_model.tomspecs.yaml`) fills required
fields only and so lists its copy keys as missing.

## The authorization cross-check

`:spec-authorization` reads a document set with the project's role model
(`checks/authorization_cross_check.yaml`): the files named, or with
`--spec-root` and no file every `*.tomspecs.yaml` of `<spec-root>/documents/`.
Each list is read from the document that holds it, a Phase 3 document before
the Blueprint: the operations from the Information Model, the screens from the
Experience Design Specification, the use cases from the Interaction Scenarios,
the roles, entitlements, role matrix and step-up list from the Security &
Access Specification; the Blueprint answers what no document of the set holds,
and alone it is read whole. The output's `LISTS` line names the document each
list came from. An input holding none of the lists (operations, screens, use
cases, roles, entitlements, the role matrix) is refused with `nothingToCheck`
and exit `2`: the checks would compare nothing, and a clean result would read
like a pass.

Checks A to F hold the operation registry, the role matrix, the screens and
the use cases to each other, and J holds the screens to the operations they
call. Three more hold the lists of people, roles and entitlements to each
other and report by document path; H reports findings, G and I report
warnings, which leave the exit code alone.

| Check | Kind | When |
| --- | --- | --- |
| G role lists | warning | A human actor (`ACEN`, `actorKind` human or unset) has no user category (`UCE`) of its name, or a user category no human actor; an actor or user category is not in the stakeholder register (`STKRE`); a role group (`AZGR`) names a role no role definition (`AZRO`) defines, or a defined role is in no group (when groups exist); a column of the role matrix's table (`ROMA`) is no defined role, or a defined role has no column and the matrix's text does not name it; a defined role is not in the role model's `roleKeys`, or a `roleKeys` role is not defined. Names are compared ignoring case. |
| H entitlements | finding | An entitlement key an authorization requirement names (`AZREQ-ENTL` of an operation or screen), or a key the role matrix's text writes as a code span, is no entitlement of the list (`ENT`) nor a sub-key of one; a key of the matrix's key table (the first column of its first table) is not in the list, or an entitlement of the list is not in the key table. A key the role model lists under `notEntitlements` (a rejected design the text names) passes. Without an entitlement list nothing is checked. |
| J screen access | finding | An operation with an entitlement requirement has caller screens in the set (its controls' `callerScreens`, and the screens whose actions call it), and none admits a holder of its entitlement: every caller screen has an entitlement requirement none of whose patterns shares a key path with the operation's keys (equal, or one a sub-key of the other; a trailing `.*` read as its key). A caller screen of another access kind admits every holder. An operation no screen of the set calls is left to F. |
| I process roles | warning | A process role's title (`PCROL`) names no actor, user category, stakeholder (register, primary or secondary) or role: none of their names, or of the parts of an `A / B` name, is the title or a whole word or phrase of it (a plural `s` allowed). |

## What nothing reaches

`:spec-usage` reads the document set and lists, per element kind, the entries
no reference field, link row or text names. A reference field is a form field
whose model declaration names its target (`refersTo`); a text is any other
value, read with every inline mark accepted (a reference field's value is read
as text too, for the ids its prose names, except where a screen's reach is
judged). A lead can be right — a screen opened by a link in a mail — so every
code is a warning, and a kind is read only when the set holds its registry.

| Code | When |
| --- | --- |
| `externalSystemUnused` | An external system (`EXSYCO`) no reference field names and no interface (`EIE`) names in its text. |
| `interfaceUnmentioned` | An external interface (`EIE`) the architecture (`SOAT`) or the quality model (`QACM`) names neither by its id nor by its title; the message names which. |
| `screenUnreached` | A screen (`SCREN`) no navigation reaches: a navigation item, utility item, deep link, tab, drill-down, element or action navigating to it, the landing screens of the navigation overview, a report shown on it, or a transition, action or client entry targeting one of its routes (`SCRTEN` with its `screenId`); nor another screen, the information architecture, the navigation model or the screen flow naming its id or its key as a code span (`` `USERS` `` of `SCREN-ITEM-USERS`). The route map's own `screenId` leads nowhere. |
| `operationUnused` | An operation (`SVOPE`) no use-case step performs (`serverOperation` of a main, extension, alternative or scenario step) and no requirement (`FRE`, `TERQ`, `SECRQ`, `ORRQ`) names. |
| `ruleUnnamed` | A business rule (`BIRU`) no reference field and no text outside the rule names, by its id or the number its headline starts with (`BR-12`). |
| `ruleTitleDuplicate` | Two rules of one document carry one title (its leading number left out, case ignored); reported at the second. |
| `criterionUncited` | An acceptance criterion (`ACE`) of a requirement no test scenario (`TSSC`) or end-to-end design (`ETETS`) cites: `FR-12 AC-3`, lists (`FR-12 AC-1, AC-2 and AC-4`), ranges (`AC-1 to AC-5`, `AC-1 … AC-5`, `AC-1–AC-5`) and `` FR-12 `ACE-CRIT-3` ``; the requirement's number is the one its headline starts with, the criterion's the last of its id. Read only when the set holds a test scenario or design. |
| `entityWithoutFunctionRow` | An entity (`DAENT`) no function-to-data row (`FNDMX.entityName`) names. |
| `entityWithoutBusinessObject` | An entity no business object (`BJOEN`) names, in its headline or text. |
| `entityWithoutGlossaryEntry` | An entity no glossary entry (`GLENT`: its headline, term or acronym, each on its own) names, by its name or its name as words (`UserAccount`, `user account`); a plural counts. Both sides are read alike: case folded, hyphens and other punctuation taken as word breaks, runs of spaces collapsed, so the term `Long-running task` names `LongRunningTask`. |
| `actorWithoutGlossaryEntry` | An actor (`ACEN`) no glossary entry names: its headline without a leading number (`ACT-01` of `ACT-01 Order Clerk`), each part of an `A / B` title, a title without its `(detail)`; read alike as an entity's name is (`Order-clerk` names `ACT-01 Order Clerk`). |

A reviewed lead goes into `<spec-root>/checks/usage_exceptions.yaml`, each
with the warning's code, the entry (its section id or its name) and why it is
right as it stands:

```yaml
exceptions:
  - code: screenUnreached
    entry: SCREN-ITEM-DEVICE-VERIFICATION
    reason: Opened at the address the device shows, not by navigation.
```

An exception without its entry or reason, or with an unknown code, is a usage
error (exit `2`). An exception no lead matches is printed as `STALE`: the lead
was fixed, or the entry renamed. `--json` prints `spec-usage`: `entries` (per
class section id), `counts`, the `warnings` (code, document, path, entry,
name, message), `quieted` and `unusedExceptions`.

## The inventory

`:spec-inventory` writes the inventory a consistency round works from (the
process `tom_specs` writes it to `inventory.md` of the step folder with
`--out`; without it the Markdown goes to standard output). It is a checklist,
not a check: per element kind every entry of the document set, where it is
defined, and how often each top-level section and each document names it
outside the entry itself.

| Kind | Classes (name) |
| --- | --- |
| Entities | `DAENT` (`entityName`) |
| Roles and rights | `AZRO` (`roleName`), `AZGR`, `ENT` (`entitlementName`) |
| Actors | `ACEN`, `EAE` |
| Screens | `SCREN` |
| Screen actions | `SCRAC` (`actionId`) |
| Operations | `SVOPE` (`operationName`) |
| Interfaces and external systems | `EIE`, `DIE`, `EXSYCO` |
| Services | `EXSDE` |
| Functions | `FUNCT` |
| Processes | `BPREN` |

An entry is named by its section id or its name: the name field the table
gives, else its headline without a leading number (`ACT-01` of
`ACT-01 Order Clerk`). A name of one token (`listUsers`, `tenant-top-admin`,
`UserAccount`) counts as a whole token; a name of several words as a phrase,
ignoring case. Texts are every form field value and content, read with every
inline mark accepted; a place naming an entry by id and by name counts once.

Each kind's table gives the entry's id, name and document path, the counts
per top-level section (`<root> <section>`, e.g. `SBP INDM`, the sections that
name it), the counts per document (every document of the set, a zero written
`**0**`), and **lead** where nothing names it. An entry two documents hold is
listed once per document. `--json` prints `spec-inventory`: the documents and,
per kind, the entries with `bySection`, `byDocument` and `lead`.

## Scripted checks

`:spec-check` runs a project's own checks: D4rt scripts over its document set,
for what is the project's convention rather than the model's (the identifiers
its business rules name, its operation preamble, its key prefixes). The checks
are configured in `<spec-root>/checks/scripted_checks.yaml` (`--config` names
another file):

```yaml
checks:
  - id: operation-prefix          # the check's id, in every finding
    script: scripted/operation_prefix.d4rt   # relative to this file
    severity: finding             # finding (exit 1) or warning (default)
    documents: [ifm]              # root section ids, lower case; default all
    params:                       # passed to the script's main(Map params)
      prefix: app.op.
```

A script imports the check API and reports through the `specSet` global:

```dart
import 'package:tom_specs/checks_api.dart';

void main(Map params) {
  for (final op in specSet.items('SVOPE')) {
    final name = specSet.field(op['doc'], op['path'], 'content', 'operationName');
    if (!name.startsWith(params['prefix'])) {
      specSet.report(op['doc'], op['path'], '`$name` lacks the prefix');
    }
  }
}
```

The API (`items`, `field`, `text`, `names`, `find`, `report`,
`documentNames`) is `tom_som_dart_scripting`'s, and the SOM runtime's bridges
are registered beside it (`package:tom_som_dart_runtime/tom_som_dart_runtime.dart`
may be imported too); see that package's `doc/check_api.md`. A script may
import those two and what tom_aibuild_base allows (its scripting library,
`package:path`, `package:tom_dcli`); it runs read-only.

The command decodes the documents once and builds the API's indexes once,
then runs every check in configuration order on tom_aibuild_base's
`ScriptEngine`: one interpreter for the process, each script parsed once. The
output is one line per finding (`FINDING` / `WARNING`, the check, the
document, the path and the message), an `ERROR` line per check that could not
run (a missing script, an import it may not use, a failure in the script; the
other checks still run, the exit code is `1`), and a summary without times,
so the same call gives the same output. `--rounds <n>` runs the set n times in
the process and prints each run's time and the load's (`TIMING` lines; the
findings are the first round's); `--json` prints `spec-check` with the findings, the
errors and the timings (load, indexes, the interpreters created, the scripts
parsed, the warm calls, each run). A project without the configuration file
is clean.

### Rule sets

tomspecs brings checks that hold for any project writing its specification
the same way, as **rule sets**: a set is a list of checks with their default
severities, documents and parameters, bundled with the binary and versioned
with tomspecs (`rule_sets/<set>/` of this package, `<set>.rule-set.yaml` and
its scripts). A project's configuration takes, beside its own `checks`:

| Key | What it does |
| --- | --- |
| `extends` | The sets whose checks run, `tomspecs:<set>`, in order |
| `overrides` | Per check of a set (or of the project): `params` (each parameter given replaces the set's; a parameter the set does not declare is refused), `severity` and `documents` |
| `disabled` | The checks not run |
| `checks` | The project's own checks, as above; an id of an extended set's check is refused (change it under `overrides`) |

```yaml
extends:
  - tomspecs:registry-identifiers
  - tomspecs:operation-conventions
overrides:
  description-keys:
    documents: [ifm]
    params: {prefix: app.op., keyPattern: '`?(app\.op\.[A-Za-z.]+[A-Za-z])'}
  audit-events:
    severity: finding
disabled: [tenant-suspended-list]
checks:
  - id: operation-prefix
    script: scripted/operation_prefix.d4rt
```

A parameter a set gives no default (`required` below) is the project's to
give; a check left without one is refused, unless it is disabled. A set's
checks read every document unless `documents` narrows them. The sets:

| Set | Check | Severity | What it checks | Parameters (default) |
| --- | --- | --- | --- | --- |
| `tomspecs:registry-identifiers` | `rule-identifiers` | warning | The identifiers a business rule names exist: operations (and backticked words that look like one, by `operationVerbs`), message keys, error codes, jobs, rules, requirements | `messageKeyPattern` (required, group 1 the key), `errorCodePattern` (required), `requirementPattern` (`FR-`, `TR-`, `SR-`, `OR-` ids), `operationVerbs` |
| | `description-keys` | finding | An operation's description key is `<prefix><operationName>`, and every key its text names is registered | `prefix` (required), `keyPattern` (required, group 1 the key) |
| | `key-working-assumptions` | warning | No message key's description names a working assumption | `phrase` (`working assumption`) |
| | `interface-core-dependency` | warning | Every interface cites a dependency entry that exists, and every dependency cited exists | `dependencyPattern` (`DEPRE-DEPS-…` ids) |
| `tomspecs:operation-conventions` | `operation-preamble` | warning | An operation's controls are filled, its preamble's **Audit event**, **Rate-limit class** and **Called by** say what the controls say, and it mentions the idempotency key exactly when the operation takes one | `keyMention` (`idempotency key`), `withKey` (`idempotentWithKey`) |
| | `audit-events` | warning | An audit event names events of the configured shape, each category in parentheses a value of the category enum | `categoryEnum` (`AuditCategory`), `eventPattern`, `ignoreWords` |
| | `list-paging` | warning | A list operation takes `page` and answers `nextPage`; no other operation answers `nextPage` | `listPrefix` (`list`), `pageType` (`json`), `nextPageType` (`string`), `nextPageAllowed` (`query`, `search`, `read`) |
| | `tenant-suspended-list` | warning | The operations naming the suspended tenant's code are the ones the registry's convention lists, and those that must name it do | `code` (required), `convention` (`**Suspended tenants**`), `mustName` (none) |
| `tomspecs:data-model-conventions` | `entity-summary-table` | warning | An entity's attribute summary table and its attribute sections agree: rows and sections, type, required, class | `rowPattern` (five columns), `standardColumns` (`id`, `tenantId`, `createdAt`, `updatedAt`, `version`), `levelPrefix` (`DCLSE-ITEM-`) |
| `tomspecs:interaction-conventions` | `action-safeguard-wording` | warning | A screen action says the step-up and four-eyes its operations' **Safeguards** name, and claims none they lack | `screenListSegment`, `stepUpPattern`, `fourEyesPattern`, `fourEyesActionPattern` |
| | `responsive-screen-rule` | warning | A responsive screen rule names every screen, bar the inventory's rows matching `exemptRowPattern` while the document says `exemptPhrase` | `exemptRowPattern` (`Server page` rows), `exemptPhrase` (empty: none exempt) |
| | `use-case-actors` | warning | A use case's primary and supporting actors list it among their interactions, and back | — |

Tom UAM's `tom_specs/checks/scripted_checks.yaml` extends all four with its
own parameters; `test/scripted_rule_sets_test.dart` holds this table against
the bundled sets. A change to a set is made in `rule_sets/` and bundled with
`dart run tool/bundle_rule_sets.dart`.

## The ISO/IEC 25010 cross-map

The Blueprint's quality model maps the quality goals onto the eight ISO/IEC
25010:2023 product-quality characteristics (`Iso25010Coverage`, list
`I25CE-CHAR-LST`). The map is authored, not derived: what addresses each
characteristic is the author's statement. So nothing in the validator holds it
complete, and `:spec-required-fields` does. Wherever the document holds the
cross-map, every value of the entries' `characteristic` enum
(`Iso25010Characteristic`: functional suitability, performance efficiency,
compatibility, interaction capability, reliability, security, maintainability,
flexibility) must be named by exactly one entry:

```text
ISO25010  SBP/qualityAndAcceptanceModel/iso25010Coverage/characteristics: compatibility has no entry
ISO25010  SBP/qualityAndAcceptanceModel/iso25010Coverage/characteristics: security has 2 entries (I25CE-CHAR-SECURITY, I25CE-CHAR-7)
```

A value under review is read with its pending marks accepted, as it is
proposed. A document without the cross-map reports nothing; one whose cross-map
has no entries reports all eight. The summary line counts the findings as
`iso25010 <n>`. The paths start with the document's root id, from its root key,
which also selects the class the walk starts at.

## Filling FREM from git

Every git revision of a document has its own document revision: a commit that
changes the document adds its entry to the revision list (`RVENT-REVS-LST`). The
list therefore maps document revisions to git revisions; an entry's git revision
is the commit that added it. `:spec-fill-frem` reads that mapping:

1. It walks the document's commits (`git log --follow`), oldest first, and the
   working tree last when it differs from the last commit.
2. For each functional requirement it compares the requirement's section, found
   by its section id in each version's YAML, and takes the last version that
   changed it. Key order and the requirement's own `FREM` are left out of the
   comparison, so a reordered model or an earlier fill is not a change.
3. It writes that version's document revision into `FREM`: `version`,
   `lastModified` (the entry's date) and `modifiedBy` (its author).

The write is staged: the new text goes to a sibling `<doc>.fill-frem.stage`,
is read back and renamed over the document. The values are rewritten in place
when every `FREM` already holds its three fields as block scalars; otherwise the
document is re-encoded. Before anything is written, the new text is decoded and
compared with the document plus the fills, so no other value can change.
`--dry-run` reports and writes nothing; `--rendition` also writes the markdown
rendition.

Each requirement gets one report line: `FREM` when its values change, `same`
when they are already right. Findings exit `1`; the fills are written all the
same:

- `REVISION`: a commit changed the document without adding a revision entry.
  Its changes are attributed to the newest entry it holds.
- `NOREVISION`: a requirement's last change is in a version without a revision
  list. Its `FREM` is left as it is.
- `DUPLICATE`: a requirement's section id occurs more than once.

A file that is not committed to a git repository is a usage error (exit `2`).

## Readable renditions and the merge back

`:spec-readable` (the check `render`) writes a **readable rendition**: the
document's Markdown with the reading notation and the review annotations
stripped as asked (SOM §11.10). Stakeholders read and correct it, and the
corrections are merged back into the document of record.

```text
tomspecs :spec-readable <doc.tomspecs.yaml> [<out.readable.md>] [-drop:<names>] [-unmark:<names>]
         [-appendix:<names>] [--appendix-references] [--heading-divs]
tomspecs :spec-readable --merge-onto <doc.tomspecs.yaml> <edited.readable.md> [--base <file>]
         [switches] [--write]
```

**The switches.** The names are the notation kinds `provenance`, `trace`,
`editorial` and `aside`, `linked` for the navigation markers (SOM §11.11),
`derived` for the generated tables (SOM §11.12), plus `comments` for the
review annotations; `all` stands for every one of them. Several names are comma-separated
(`-drop:trace,comments`), and `--drop=<names>` is the same as `-drop:<names>`.

| Switch | Does |
| --- | --- |
| `-drop:<names>` | Removes the marked blocks and spans of those kinds, text included. `comments` accepts the inline marks and removes the comment and question blocks. |
| `-unmark:<names>` | Removes the markers and keeps the text (`(-> C2.1)` reads `(C2.1)`). `comments` cannot be unmarked; `linked` and `derived` are removed as by `-drop:`. |
| `-appendix:<names>` | Moves the blocks and spans of those kinds into an appendix *Notes* at the end, numbered, under the title of their section. |
| `--appendix-references` | Leaves a link `[n]` in each place, to its appendix entry (only with `-appendix:`). |
| `--heading-divs` | Writes sections below level 6 as styled divs instead of headings. |

A name in two lists, an unknown name, `comments` in `-unmark:` or `-appendix:`,
`linked` or `derived` in `-appendix:`, and `--appendix-references` without
`-appendix:` are usage errors. Dropping `linked` writes no navigation marker
and dropping `derived` no generated table; the anchors stay.
`refs`, `records` and the tables are content and never stripped.

**The stakeholder preset** is `-drop:all --heading-divs`: the text alone, without
provenance, traces, editorial notes, asides, navigation markers, generated
tables or review annotations, and with deep sections as styled divs.

```text
tomspecs :spec-readable tom_uam.sbp.tomspecs.yaml tom_uam.sbp.readable.md -drop:all --heading-divs
```

### Writing the rendition

The first form writes the rendition to the path given, or to stdout without one.
Its second line is the **readable header**, which records the switches and the
document it was made from:

```text
<!-- readable: drop=provenance,trace,editorial,aside,linked,derived,comments; headings=divs; of=tom_uam.sbp.tomspecs.yaml@<revision>; commit=<sha> -->
```

`<revision>` is the sha256 of the document's text. `commit` is the last commit
that changed the document, with `+dirty` when the file differs from it; it is
left out when the document is not in a git repository.

The report gives the header, one line per kind (`trace: 4 dropped, 0 unmarked,
0 moved`), the values kept unstripped because stripping them would add a
finding (the emptying rule), and a summary line. Without an output path the
report goes to stderr, so stdout holds the rendition alone. Writing over the
document or over its own `<doc>.tomspecs.md` is a usage error: the readable
rendition is a separate file, by convention `<doc>.readable.md`.

### Exporting it as PDF or HTML

A stakeholder gets a PDF or an HTML page, made in two commands: the readable
rendition with the stakeholder preset, then the export of the package
[tom_md_export](../../tom_md_export/README.md), which reads it as it stands and
adds nothing:

```text
tomspecs :spec-readable <doc>.tomspecs.yaml <spec-root>/exports/<doc>.readable.md -drop:all --heading-divs
dart run tom_md_export:md_export <spec-root>/exports/<doc>.readable.md -o <spec-root>/exports/<doc>.pdf
dart run tom_md_export:md_export <spec-root>/exports/<doc>.readable.md -o <spec-root>/exports/<doc>.html
```

`-drop:all` drops the four secondary kinds and the review annotations;
`--heading-divs` writes the headings below level six as styled divs, which both
exports turn into headings. Other switch sets are the reader's choice:
`-unmark:` keeps the notes as plain text, every kind kept shows each in its
style (smaller and muted in the PDF, a collapsed `<details>` in the HTML).

The PDF is set by Typst, the HTML by the MD Browser's own renderer in Node; how
to get Typst and what the export needs is in the package's README. Tom UAM's
Information Model (about 146,000 lines readable) takes about 22 seconds to PDF
and 14 seconds to HTML.

**Where an export is written:** where the caller names it. The documented place
is `<spec-root>/exports/`, which the project gitignores: an export is rebuilt
from the document of record whenever it is needed (the readable header names
the source and its commit), and the user decides which exports to archive. A
person starts it, or an agent asked to; nothing runs it on its own.

### Merging it back

The second form reads the edited rendition and merges its changed values onto
the document. The switches come from the readable header; switches given on the
command line must agree with it, or stand in for a missing header. A rendition
with neither is a usage error.

- **Only text is merged.** Each changed value (content, a form field, a
  headline) is merged with the pieces the strip removed put back in place
  (`MERGED <path> [/ <field>] — n pieces put back`; a piece placed next to an
  edit adds a `PLACED` line). An added, removed or moved section, a changed
  list, `codeSpec` or `units` is refused (`REFUSED`): structure is changed in
  the document of record.
- **A stale document** is one whose revision moved since the export. The merge
  then reads the document as it was at the export, from git
  (`git show <commit>:<path>`, the header's commit), or from the file given with
  `--base`, and merges three ways. A value changed both in the document and in
  the rendition is a conflict. Without the header's commit (no git repository,
  or `+dirty`) and without `--base`, the stale merge is refused.
- **All or nothing.** Any conflict (`CONFLICT`, with the three excerpts O / B /
  E) or refusal writes nothing.
- **Dry run by default.** Without `--write` the merge is planned and reported,
  and nothing is written. With `--write`, the YAML is rewritten in place (only
  the block scalars of the merged values, the writer `:spec-import-answers`
  uses) through a staged sibling `<doc>.render.stage` that is read back and
  renamed over the document. The document's `<doc>.tomspecs.md` is then
  regenerated. A value with no block scalar of its own yet, such as a form
  field the reader filled in, makes the whole document re-encoded instead; the
  `yaml` line says which. Either way the new text must decode to the merged
  document before it is written.

The merge itself is the runtime's `SpecStripMerge.merge`
(`package:tom_som_dart_runtime`, in TypeScript too), so the same rules apply
wherever the rendition is merged.

Exit codes: `0` merged, or nothing to merge; `1` conflicts or refusals (nothing
written), or a rendition that could not be made; `2` usage.

## Marking secondary prose

`:spec-mark-secondary` (the check `mark-secondary`) writes a document's
secondary prose in the reading notation (the DocSpecs specification's *Reading
Notation*), so that every rendition, the MD Browser and `:spec-readable` can fold
or drop it. It is run once per document, when the document is brought into the
new layout; text written afterwards is marked by its author.

```text
tomspecs :spec-mark-secondary <doc.tomspecs.yaml> [--under <ID>/<ID>]
         [--kinds provenance,trace,editorial,references] [--reflow] [--all] [--write]
```

It works on the YAML in place, like `:spec-accept-marks`: only the block scalars
it changes are rewritten, and every other byte of the file stays. A one-line
scalar it changes becomes a `|2-` block scalar, and so does a block scalar
written with any other header (`|`, `|-`, `|+`, `|4-`, ...). The rendition is regenerated
afterwards with `:spec-render`, which the report names.

**The patterns** are fixed rules of the tool, with no project file:

| Kind | Pattern | Becomes |
| --- | --- | --- |
| `provenance` (P1) | a paragraph whose whole text is `_Extrapolated — see <target>._`, `<target>` a path or a round reference | `(<~ <target>)` |
| `trace` (T1) | a parenthesised run of ids, `(FR-12)`, `(FR-07, BQ-405)`, every id of a family in the list below, standing after text in its value | `(-> FR-07, BQ-405)`; runs separated by single spaces become one: `(FR-54) (C16.3)` → `(-> FR-54, C16.3)` |
| `editorial` (E1) | a paragraph of the document root's own content that opens with `**The provenance notes.**` | the paragraph in a `::: {.editorial}` div |
| `references` (R1) | ``(`<doc>.md`, `A > … > B`)`` | `[B](<doc>.tomspecs.md#B)` |
| `references` (R1) | a code span `` `A > … > B` `` whose ids are sections of the document | `[B](#B)` |

An id is a family prefix, an optional `-`, a number, optional `.number` parts and
an optional letter; a decision's id may carry the option taken, one space and
the option's letter in parentheses: `(DQ-115 (b))` → `(-> DQ-115 (b))`. The
families are `FR`, `C`, `BQ`, `RC`, `D`, `N`, `SR`, `UC`, `TR`, `TD`, `DQ`, `G`,
`CL`, `OR`, `X`, `S`, `PR`, `AC`.

**What it never marks**, and how the report names it:

- a run that is the whole value of a form field or a list item (skip
  `wholeValue`) or a whole table cell (skip `wholeCell`), or that has no text
  before it (skip `noTextBefore`): there the ids are the content;
- a run with an id of another family: `(SHA-256)`, `(RS256, ES256)` (skip
  `unknownFamily`; the families are listed with their counts, so the list can be
  extended where one is missing);
- a run directly after `see`, `per`, `under` or `cf.` (candidate
  `afterPreposition`): there the citation is the sentence's object;
- a worded run, `(Project Idea 1.1, C1.2)`, `(DQ-157(a))` (candidate `worded`),
  and a run holding a code span (candidate `codeSpanInRun`);
- a provenance note followed by more text in its paragraph (candidate
  `moreText`) or quoted in a code span (skip `inCodeSpan`);
- another bold-led paragraph of the root's content (candidate `boldLed`);
- a section path naming an id the document does not have (candidate
  `noSuchSection`);
- anything in a headline, a code span or fenced code (skip `inCode`), a question
  or comment block, or text already inside a div, a span or a citation (skip
  `alreadyMarked`; a reference there is skip `protected`), so a second run
  marks nothing new.

`--kinds` applies only the patterns named (default all four); `--under` limits
the run to the values under a section-id path (the ids of the YAML keys, each
nested in the one before). `--reflow` joins the soft-wrapped lines of
one-paragraph values (no blank line, list, table, quote, fence or hard break
inside); given alone it only reflows, given with `--kinds` it does both.

**The report** gives per kind the number marked, the candidates and the skips by
reason; each change with its section-id path, its YAML line and a before/after
excerpt (ten per kind; `--all` lists every one); every candidate; the id families
not in the list; and every reflowed value.

**Before anything is written**, every changed value is verified: undoing the
run's edits gives back the stored value byte for byte, each edit is the one its
pattern makes, a reflow changed only line breaks, and the value has no notation
finding it did not have. The rewritten YAML must decode to the document with
exactly the changed values changed. Any failure is named (`VERIFY`) and nothing is
written. With `--write` the file goes through a staged sibling
`<doc>.mark-secondary.stage`, read back and renamed over the document.

Exit codes: `0` nothing to mark, or written; `1` changes proposed (a dry run), or
the verification failed; `2` usage.

## Normalizing a document's values

`:spec-normalize` brings the values of existing documents to their canonical
form (SOM §11.3, *Markdown inside a value*) once; from then on every write keeps
them so.

```bash
tomspecs :spec-normalize <doc.tomspecs.yaml>... [--dry-run] \
  [--worklist <file.md>] [--stage-folder <dir>] [--json]
```

Per document, in this order:

1. **Provenance notes** (`_Extrapolated — see <target>._`) are written in the
   reading notation, `(<~ <target>)`, as `:spec-mark-secondary --kinds
   provenance` writes them, with its verification.
2. **The review flag** `___check here___ <why>` becomes the comment mark
   `{>> check here: <why> <<}` (`{>> check here <<}` without a reason).
3. **Every Markdown value** — content, a section's body, a form's preamble and
   a `String` form field that is no code, URL, enum or reference field — is
   written in its canonical form: compact tables, `*` emphasis, same-document
   references as `[ID]`, a bold line heading a paragraph as its lead-in,
   `{name}` placeholders, autolinks (a schematic URL excepted), single blank
   lines, two-space list nesting.
4. **A URL field** (`url: true`) is no Markdown: a value that is one autolink
   is unwrapped to the bare URL it holds; nothing else changes.

**The write** goes through the staged write of the document-set commands: the
YAML (its layout kept) and its rendition staged, then copied over the document
of record and `<stem>.tomspecs.md`. It is always plain — never a change mark, in
a release in work too: a normalization is no edit, and release change marks
already in a value are kept as written.

**The report** names per document the count of values each case changed
(`provenance`, `checkHere`, `table`, `emphasis`, `reference`, `leadIn`,
`placeholder`, `url`, `spacing` for blank lines and list nesting, `urlField` for
a URL field's autolink unwrapped to its bare URL) and each
changed value with its cases (`CHANGE`); `--json` adds the values before and
after.

**The worklist** is what the normalizer leaves for an agent, each item with its
value and line (`WORK`, and with `--worklist` a Markdown file grouped by
document and kind):

| Kind | What is left |
| --- | --- |
| `boldLine` | a bold line that heads no paragraph (a list or nothing after it) |
| `codeSpanSpaces` | a code span with spaces inside |
| `html` | an HTML-shaped tag the normalizer kept, directly after a letter or digit (`List<String>`) |
| `underscoreRun` | a run of underscores |
| `schematicUrl` | a URL holding `…` or a `{placeholder}`, which is not autolinked: write it as a code span |

A second run changes nothing and lists the same worklist. `--dry-run` writes
nothing.

Exit codes: `0` nothing left (written or nothing to write); `1` a worklist
left, or changes proposed by a dry run; `2` usage or a refused document.

## Linting a document's values

A rendition turns off one lint rule, MD024 (repeated headlines; SOM §11.1):
every other rule of the shared `.markdownlint-cli2.yaml` holds for the values
it writes. `:spec-lint` checks the values themselves, without writing a
rendition, so a gate and the quality manager see a value that breaks a rule by
its place in the document.

```bash
tomspecs :spec-lint <doc.tomspecs.yaml>... [--config <.markdownlint-cli2.yaml>] \
  [--markdownlint <command>] [--spec-root <dir>] [--strict] [--json]
```

- **The values** are the document's Markdown values (SOM §11.3: content, a
  section's body, a form's preamble, a `String` form field that is no code,
  URL, enum or reference field), each in its canonical form, so a finding is
  one the normalizer cannot fix; and every URL field's value as the rendition
  writes it (one URL as its autolink), so a URL field holding prose with a
  bare URL in it is a finding.
- **The rules** are the `config` of the shared configuration (`--config`, by
  default the nearest `.markdownlint-cli2.yaml` above the first document), with
  MD024 left out as in a rendition, and MD041 too: a value is no document and
  starts with no heading.
- **The run.** Each value is written to a file of its own in a scratch folder
  of the system's temporary directory, with the configuration beside it, and
  markdownlint-cli2 runs once over them (`--markdownlint`, default
  `npx --yes markdownlint-cli2`; the folder is removed afterwards).
- **The report** names per document the number of values and findings, and
  each finding as `FINDING <path>[ / <field>] line <n>[:<column>]: <rule>
  <description>`, the line counted in the value; `--json` lists them per
  document.

- **Placeholders** left in values are warnings, apart from the findings:
  every value of the document (content and form fields, Markdown or not, with
  inline marks accepted) is read, fenced code and code spans left out. The
  shared markers are the words `TBD`, `TODO`, `FIXME`, `TBC` and `XXX`
  (case-sensitive, whole words), the phrases "to be defined", "to be
  determined", "lorem ipsum" and "placeholder" (case-insensitive, whole words:
  "placeholders" is none), and a whole value of `n/a`, `…`, `-` or `?`. A
  project adds markers in `<spec-root>/checks/placeholders.yaml` (`words`,
  `phrases`, `wholeValues`, each a list; the spec root is `--spec-root`, by
  default the nearest folder above the first document holding `checks/`),
  and lists there the reviewed places where a marker is the wording meant
  (`exceptions`: `place` — the value's path, ` / ` and its field for a form
  field —, `marker`, `reason`; each required). Each other one is reported as
  `PLACEHOLDER <path>[ / <field>] line <n>: <marker>`; `--json` lists them per
  document under `placeholders`.

Exit codes: `0` no finding; `1` a finding, or with `--strict` a placeholder;
`2` usage (an unreadable `placeholders.yaml` among it), a document that does
not decode, or a markdownlint-cli2 that does not run.

## Moving the release fields into the PRM

The Solution Blueprint keeps the system's whole intended scope; what a release
plans and delivers belongs to that release's document, the `PRM`
(`tom_specs_model_rules.md` §2.7). The Blueprint fields that held release
facts are deprecated: they still read, `:spec-validate` warns about a filled
one (`WARNING [deprecatedField]`), and no writer takes a new value.
`:spec-prm-migrate` moves the values:

```bash
tomspecs :spec-prm-migrate --blueprint documents/shop.sbp.tomspecs.yaml \
  --detail documents/shop.drm.tomspecs.yaml \
  --prm releases/1.0/shop-1.0.prm.tomspecs.yaml --dry-run
```

| What moves | Where to |
| --- | --- |
| The stage overview's baseline: version, approval date, approver, last revision, revision count | A revision entry of the `PRM` (version, date — the approval date, else the last revision's —, author; the last revision and the count in its summary); a baseline without a version, a date or an approver stays where it is and is listed (`REVISION`), since the `PRM` would not validate |
| The baseline's planned start, planned end and next review | The release part: `plannedStart`, `plannedRelease`, `nextReview` |
| Each feature's delivery status | The delivery record's `featureStatus`, one entry per feature |
| Each feature's change history | Nowhere: cleared and listed (`DROPPED`); history is in the change reports and git |

The detail documents (`--detail`, the Delivery Roadmap) give up the same fields;
a baseline both documents hold alike becomes one revision entry. The `PRM` is
created with its release part when it does not exist; its required fields the
migration cannot fill (product, version, kind, status) are listed (`RELEASE`).

**What it leaves for a person.** A stage's `featureScope` states the stage's
scope, and may also say what a particular release delivers; the two cannot be
told apart mechanically, so every non-empty one is listed (`SCOPE`) and stays.
The free-text dependencies of a feature (`externalDependencies`) and of a
deferred item (`dependencies`) are listed too (`DEPENDS`): a dependency change
of a release is an entry of the `PRM`'s dependency changes, which names the
feature (`neededBy.features`) or the deferred item (`neededBy.deferred`) it
is needed by.

**Conflicts.** A value the `PRM` already holds differently is reported
(`CONFLICT`) and both documents keep their value; the run exits `1`. A value the
`PRM` holds alike is no conflict, so a second run changes nothing.

**Writing.** The `PRM` is written first, then each document the values left,
each staged as the document-set commands stage a write (beside the document,
or in `--stage-folder`) and copied over the document of record with its
rendition. `--expected-revision` takes the Blueprint's revision as last read,
the sha256 of its bytes in hex; a Blueprint that moved since is refused
(`revisionConflict`, exit `2`) and nothing is written. `--dry-run` reports
everything and writes nothing.

Exit codes: `0` done (or nothing to move), `1` conflicts, `2` usage or a
refusal.

## Checking a release document with its Blueprint

A release's `PRM` is loaded into one model with the release's copy of the
Solution Blueprint and checked with it (`tom_specs_model_rules.md` §2.7, *the
seven checks*; `tom_specs_release_cycles.md` §RCY-PRM-CHK). Give both to
`:spec-sync-report` with the rest of the release's documents:

```bash
dart run tom_specs_clitool:tomspecs :spec-sync-report \
  releases/1.1.0/tom_uam.sbp.tomspecs.yaml \
  releases/1.1.0/tom_uam.prm.tomspecs.yaml --at-gate
```

Each finding is a `RELEASE FINDING` (or `RELEASE INFO`) line with its code,
the `PRM` path, the field and what it concerns; `--json` lists them under
`releaseFindings` and counts them in `countsByCode`. A finding makes the run
exit `1`; an info entry does not.

| Code | What it says |
| --- | --- |
| `prmReference` | A reference does not resolve: a feature (`FPE`), requirement (`FRE`, `TERQ`, `SECRQ`, `ORRQ`) or stage (`STAGE`) in the set's documents, a provider of the `PRM`, an interface path of a dependency change, a shared section (`SHSEC`), a change item, an item a change item `replaces` of a replayed release, the base release's version (its form only: other releases are not loaded). Without a Blueprint in the set, the references into it are not checked (info). |
| `prmCategory` | A change item's category is not one the release kind takes (`tom_specs_release_cycles.md` §RCY-MOD-KND): the initial development takes none, an emergency only D and F, a patch A, D and F, a minor A to D and F, a major A to F. An emergency's D and F items (urgent only) and a patch's A items (fix-sized only) are info: a person confirms them in the planning review. Dropped and moved items are not checked. |
| `prmBlockedFeature` | A category C item names a feature a dependency change needs (`spec.neededBy.features`) while it is still unavailable: not every todo it filed (`spec.generated`, at least one) is `completed`, and its `due` is absent or later than the release's planned release date. |
| `prmUnnamedChange` | A heading change id (`changes`, in any document of the set) names no item of the change set, or a qualified item of a release that is not taken in. |
| `prmUnchangedItem` | An item `specified`, `realized` or `delivered` that no heading names, except a category F item of root cause F1 or F2, which may change only code. |
| `prmDefectDetail` | A category F item lacks its root cause, clarification, regression test, red-green evidence (a base run that fails, a release run that passes) or escape note: info before a gate, a finding with `--at-gate`. |
| `prmClarificationOrigin` | A clarification's `origin` names this release (`<version>:CHI-ITEM-<n>`) but no category F item of its change set. |
| `prmDelivery` | An item is `delivered` without a delivery record entry holding all five conditions, or a `released` release lacks its delivery record or the path of its change report. |

The model rules' check 6 — the version unique in the product, the base
released, one release that is not an emergency in work per line — needs the
product's other releases; the runtime's `releaseLineFindings` runs it over a
list of releases.

## Writing in a release

Once a release is in work, every change a writer makes to its documents is a
release change mark naming the change items it serves (SOM §11.9.3, *Release
change marks*): an insert, delete or substitute mark followed by its
attribution token and the change-item token,

```markdown
Sessions expire after {~~ 30 ~> 15 ~~}{@agent_spec_author 2026-12-05T10:00+01:00}{#CHI-ITEM-3} minutes.
```

and the section the changed value belongs to — not its parents — collects
the items in its heading change ids (`changes="CHI-ITEM-3"`, SOM §11.2). The
writing commands take the release from its `PRM`:

| Option | What it does |
| --- | --- |
| `--prm <file>` | The release document of the release the documents belong to. Without it nothing is marked. |
| `--change-items <ids>` | The change items the write serves, comma-separated: `CHI-ITEM-<n>` of the release, or `<version>:CHI-ITEM-<n>` of a release taken in. Required when the `PRM` marks its writes. |
| `--allow-released` | Write the documents of a released or withdrawn release anyway, plain. |

They are `:spec-backfill`, `:spec-prefill`, `:spec-derive-fields`,
`:spec-rename-id` and `:spec-import-answers`:

```bash
dart run tom_specs_clitool:tomspecs :spec-derive-fields \
  releases/1.1.0/tom_uam.sbp.tomspecs.yaml \
  --prm releases/1.1.0/tom_uam.prm.tomspecs.yaml --change-items CHI-ITEM-3 \
  --author agent_spec_author
```

When the `PRM` records the release `inWork`, its kind is not `initial` and
its change set holds an item, the command writes:

- **a changed value** as release change marks against the value's round
  original (its release change marks rejected), so a second change of the
  same passage updates its mark instead of nesting one, and a mark
  overlapping another item's names both items;
- **a reviewer's proposal** (a mark without a token) beside the change as a
  mark of its own; a write that would change the passage the proposal holds
  is refused (`reviewMarkInTheWay`);
- **an embedded value** (SOM §11.3 rule 7) with the marks inside its prose
  fields only — a string whose schema declares
  `contentMediaType: text/markdown` — and every other changed key recorded
  through the heading change ids of its section;
- **a new list item** with its values plain and the items in its own
  heading's change ids; a removed one puts them on its list's heading; a
  moved or renamed item keeps its change ids and gets the items.

`:spec-derive-fields` writes release change marks instead of review marks
(`--unmarked` does not apply to them); `:spec-backfill` reads the set as the
release has it, its release change marks accepted, so they do not refuse it;
`:spec-prefill` writes a document it creates plain, its root carrying the
items; `:spec-import-answers` writes the answers plain and marks only the
other edits, and writes the YAML whole (its layout kept wherever its values
did not change). The initial development, a planned release and a release
without a change set write plain, as without `--prm`. A released or
withdrawn release refuses every write (`releasedFolder`) unless
`--allow-released`; a release that marks its writes refuses a write without
`--change-items` (`noActiveChangeItems`) or with an item of neither form
(`changeItemInvalid`). A refusal exits `2`; with `--json` it is printed as
`{"refused": {"code": …, "path": …, "field": …, "message": …}}`.

A release change mark is never decided in a review: `:spec-accept-marks`
leaves it as written and says how many it left, and the round's end removes
it with its change kept.

## Shared sections between products

Two TomSpecs products that share an interface each hold it in their own
specification, and each declares the share in its shared sections register
(`tom_specs_model_rules.md` §9.7.1; `tom_specs_release_cycles.md` §RCY-SYN):
our section, the partner product, the partner's section, the relation
(`equal` or `subset`) and our role (`provider` or `consumer`). A path names
a list item by its position (`EXTINT-ITEM-LST-1`) or by its section id
(`EXTINT-ITEM-1`).

### Checking them: `:spec-sync-check`

```bash
dart run tom_specs_clitool:tomspecs :spec-sync-check \
  --release products/tom_uam/releases/1.1.0 \
  --partner ../tom_core/products/tom_core/releases/2.3.0 \
  --agreed products/tom_uam/releases/1.1.0/sync/tom_core \
  --point SYNPOI-SYNC-1 --out products/tom_uam/releases/1.1.0/sync/check.md
```

Each of our entries naming the partner is paired with the partner's entry
naming us, the two paths crossed; a pair needs one provider and one consumer,
so three products on one interface are checked pairwise, each consumer
against the provider. The two copies are compared value by value — list items
by stored section id, whatever their position; derived places left out; texts
as the release has them, release change marks accepted — and with the agreed
version when there is one. One verdict per section:

| Verdict | When |
| --- | --- |
| `equal` | Both copies are the agreed version (both changed the same way counts too); without one, the copies agree. Under `subset`, our copy is contained in the partner's. |
| `changedHere` | Only our copy differs from the agreed version: the partner follows. |
| `changedThere` | Only the partner's copy differs: we follow. |
| `conflict` | Both differ, and differently; without an agreed version, the copies differ — settled once. |
| `oneSided` | Declared on one side only, two declarations that do not pair a provider with a consumer, or a path that holds nothing. The partner's entries no entry of ours pairs with are listed too. |
| `notComparable` | The comparable values agree, but a place exists in one side's model version only. Never a difference. |
| `partnerUnavailable` | The partner's folder was not given or cannot be read. |

The command reads both sides with the model the binary carries; a side stamped
with an older model version is read with it, so `notComparable` comes from the
runtime's `syncCheck` when a caller hands each side its own model (the
conformance table `sync_check_cases.json` has such cases).

The differences come as place, old and new value (agreed → ours for
`changedHere`, agreed → partner's for `changedThere`, ours → partner's for
`conflict`), with the heading change ids of both copies. The command only
reads; it writes what it is told to: `--result <file>` (the result and its
time), `--out <file.md>` (the report) and `--plan-out <file>`.

**The candidate plan.** `--plan-out` writes the candidates the differences
file (`tom_specs_release_cycles.md` §RCY-SYN-DIF), for the extension to apply
through each product's candidates write path:

| Verdict | Candidates |
| --- | --- |
| `changedHere` | One in the partner's candidates group, its body our interface extract, `source` our change items. |
| `changedThere` | One in ours, its body the partner's extract. |
| `conflict` | One in each product, each with `otherChange`, the other side's change items. |

An entry is `{quest, product, kind: candidate, category: aRequest, title,
body, spec, section, verdict, source, otherChange}`, `spec` being
`tomspecs:<our product>#<section id>`. `--filed <file>` (a list, or a plan's
`create`) names the entries filed already: one with the same `spec`, section
and product is listed under `alreadyFiled`, not planned again.

### When a point passes: `:spec-sync-agree`

```bash
dart run tom_specs_clitool:tomspecs :spec-sync-agree \
  --release products/tom_uam/releases/1.1.0 \
  --partner ../tom_core/products/tom_core/releases/2.3.0 \
  --point SYNPOI-SYNC-1 --decision decision.yaml   # --decision: only when sections differ
```

When every section of the point is `equal`, it writes each section's agreed
version to `<release>/sync/<partner>/<section id>.agreed.tomspecs.yaml`, sets
the point `agreed` with the date in the `PRM` and the register entries'
`agreedVersion` to our release's version. The extract's path follows from the
version and the section id, so the `PRM` records no file name. An agreed
version is an extract of the media type
`application/vnd.tom.tomspecs.fragment+yaml` (SOM §12.9):

```yaml
version: 2
modelVersion: '1.23'
fragment:
  mediaType: application/vnd.tom.tomspecs.fragment+yaml
  source: "products/tom_uam/releases/1.1.0/documents/tom_uam.sbp.tomspecs.yaml"
  path: "SBP/…/EXTINT-ITEM-LST-1"
  modelVersion: "1.23"
  commit: "4f2a9c1…"
  referenced: []
  external: []
document:
  …
```

The section and, one level deep, the entries of its document its reference
fields name; `external` lists the ids named that the document holds no entry
of. A difference is not settled by the tool but by a person, at the point
where it shows, both copies side by side with their change items. The
decision is a YAML file:

```yaml
sections:
  SHSEC-SHAR-1: ours            # or theirs
  SHSEC-SHAR-2:
    merged: merged.agreed.tomspecs.yaml   # an extract holding the merged text
by: product owner
note: Agreed in the interface review of 2027-03-04.
```

The chosen text becomes the agreed version, the point is `decided` with the
decision written, and the result's `aim` lists, for both products, the
version each must now aim at, `mustChange` for the side whose copy differs
from it, so both candidates are pointed at that version.

Refused, nothing written: `differences` (a section differs and no decision
settles it), `notAgreeable` (a section `oneSided`, or one the point names that
is no share of ours with the partner), `partnerUnavailable`, `released` (the
release is released; `--force-released` writes anyway), `unknownPoint`,
`noSections`, `decisionInvalid`, `revisionConflict` (`--expected-revision`, or
the `PRM` moved while it ran). The `PRM` and the Blueprint go through the
staged write (`--stage-folder`); `--dry-run` reports and writes nothing.

### Renaming a shared section's id

The partner compares by section id, so `:spec-rename-id` refuses (`shared`) to
rename an id in a shared section. With `--shared-ok` it renames it, updates
our register entry's `localSection` where it names the id, and answers, under
`plan` in `--json`, a candidate for the partner naming the old and the new id.
Until the partner follows, `:spec-sync-check` reports the section `oneSided`.

## Consolidating a major

```bash
dart run tom_specs_clitool:tomspecs :spec-consolidate \
  --releases products/tom_uam/releases/1.0.0 \
  --releases products/tom_uam/releases/1.0.1 \
  --releases products/tom_uam/releases/1.1.0 \
  --major 1 --out products/tom_uam/consolidation/major-1.md
```

Delivery is recorded only in each release's `PRM`, in its delivery record
(`DLR`): per change item delivered or not with its conditions, the features
switched off after a late slip, the stages delivered
(`tom_specs_release_cycles.md` §RCY-PRM-DLV). The Blueprint holds no delivery
status, so the consolidation is the one place the delivered state of a major
is read. Its result is the input to the next major's baseline (the reference
to the previous major's delivery, `tom_specs_release_cycles.md` §RCY-MAJ) and to the step of a major that
takes over, moves or drops each stage the production line will not deliver.

Each folder is a release folder: its release document and `documents/` with
the release's Blueprint copy. `--tag <tag>:<folder>` reads a folder as it was
at a git tag (`git show`, never a checkout), relative to `--repo`; the command
assumes no layout of the release folders and only reads. A release whose
`PRM` is not `released` is reported and left out.

| Part | What it holds |
| --- | --- |
| Features, requirements, stages | Per id (the newest Blueprint's and the ones change items name): the release that delivered it first, every release that did, the releases that switched a feature off, whether it is planned. A feature is delivered by a delivered change item linking it, or by its delivery status `Delivered`, unless the release switched it off; a requirement by a delivered item linking it; a stage by the record's `stagesDelivered`. |
| Change items | Per item, at its original release (`1.4.1:CHI-ITEM-2`): its status, the releases and lines (`<major>.<minor>`) it was delivered on, the items replaying it. A replay delivers the item it replays on its own line; a taken-in item counts once, at its original release. |
| Not delivered | Items `taken` or later that the record does not say delivered (`recorded`: whether it has an entry), features switched off and delivered by no release, stages planned and delivered by none. |
| Open dependency changes | The dependency changes of the newest released `PRM` not completed nor cancelled. |
| Findings | `deliveredWithoutRelease` (a record names an item delivered while its release is not released), `deliveredTwice` (one feature or item delivered by two releases of one line, a replay excepted), `notReleased`, `baseMissing` (a release whose base is not among the ones given and that is not the major's first). |

`--out <file.md>` writes the report, a DocSpecs document `consolidation/1.0`
(summary, delivered, not delivered, findings, and the embedded YAML section
`RESULT` checked against `schemas/consolidation/1.0/consolidation.schema.json`),
and the same result as `<file>.yaml` beside it.

## Checking dependencies against the todos

```bash
dart run tom_specs_clitool:tomspecs :spec-dep-check \
  --prm products/tom_uam/releases/1.1.0/tom_uam.prm.tomspecs.yaml \
  --quests-root _ai/quests \
  --blueprint products/tom_uam/releases/1.1.0/documents/tom_uam.sbp.tomspecs.yaml \
  --integration products/tom_uam/releases/1.1.0/documents/tom_uam.iis.tomspecs.yaml \
  --gate G3.2
```

Every dependency change and every change item is recorded twice: in the
release document (`PRM`: its dependency changes `DEPCH` and its change set) and
in the todo system (the todos a dependency update filed, the todos planned into
the change set). The double check compares the two and changes nothing
(`tom_specs_release_cycles.md`, the dependency changes). It runs at release
planning, before every gate and inside every dependency update
([`release_tools.md`, The dependency update](release_tools.md#the-dependency-update)),
and a finding at a gate is a gate finding.

The todo files are every quest folder's `*.todo.yaml` under `--quests-root`,
archived and deleted siblings included (a live record wins over an archived
one, an archived one over a deleted one), read with `tom_todo_model`'s codec.
A pointer carries the fields of the record it resolves to. A file that does not
parse is a finding, and its todos are left out.

| Option | What it does |
| --- | --- |
| `--blueprint` | The release's Blueprint: the features and stages an entry is needed by. |
| `--integration` | The integration specification (`IIS`): the interface sections a filed todo's body (its interface extract) is compared with, and the interfaces that name a provider. Without it `depBodyDrift` and `depMissing` are left out. |
| `--prm-set <file>…` | The product's other open `PRM`s: one todo named by entries of two releases is accepted when both name the same interface and its body shows no drift. |
| `--since <commit>` | Entries the `PRM` did not hold at that commit (`git show`) are being written by the running step and are not reported unfiled. |
| `--gate <id>` | The gate the check runs before. A gate `G<n>.1` stays in phase `n`, `G<n>` and `G<n>.2` lead to phase `n + 1`, `GS`, `GE` and `GR` past every phase. An entry needed by a taken item is due agreed before its `byContract` phase (default 4) and available before its `byImplementation` phase (default 7). Without a gate it is due available, or planned available (its `spec.plannedAvailability`, which the dependency update writes, else its `due` date) by the release's planned release date. |

**Agreed and available** are read from the todos the entry filed: available
when every one is completed, agreed when available or when a filed todo's flow
stands at `agreed` (a negotiation) or `accepted` (a candidate, a pull request).

The codes, which the gate checklists name:

| Code | Finding |
| --- | --- |
| `depNotFiled` | A dependency change with no filed todo that resolves to a live record; an entry absent at `--since` is excused. |
| `depOrphanTodo` | A todo whose `source` (`tomspecs:<…>/releases/<version>/<prm file>#DEP-<n>`) names an entry this `PRM` does not have. |
| `depStateMismatch` | The status or flow status the entry records for a filed todo differs from the todo's; the entry records a flow the todo does not run; or the todo's `source` names another entry and is not accepted as shared (`--prm-set`). |
| `depBodyDrift` | A filed todo's body (an interface extract, `application/vnd.tom.tomspecs.fragment+yaml`) differs from the current interface section. `side`: `ours` (the section changed since the extract's commit: the body is to be refreshed), `theirs` (the provider edited the body: a proposal), `both`, or `unknown` when the section at that commit could not be read. |
| `depAddedTodo` | A member of a filed group that no entry lists. |
| `depNotAvailable` | A taken item needs the entry (by change item or feature), and it is not agreed or available by the gate, or not planned available by the release. |
| `depUnneeded` | No change item still in the set, feature or stage needs the entry. |

An entry a later release needs (`spec.neededBy.release` naming another
version, `tom_specs_release_cycles.md` §RCY-TIM-NXT) is checked as filed like
every entry, but neither `depNotAvailable` nor `depUnneeded` applies to it: it
counts for that release's dependency gate, not this one's.
| `depMissing` | An interface of the `IIS` naming a provider (`EIE-IDEN` `provider`) with no dependency change for it and not recorded as offered as is (`providerOffersAsIs`), or naming a provider the `PRM` does not have. |
| `depRefDeleted` | A filed todo resolving to a deleted record. |
| `ciNoTodo` | A change item still in the set whose `todo` is empty or does not resolve to a live record. |
| `ciTodoNotInSet` | A todo whose `change_item` names an item of this release the change set does not have, or one dropped or moved. |
| `ciStateMismatch` | An item taken or later whose todo is cancelled, or one delivered whose todo is open. |
| `ciTwoTodos` | Two todos naming one change item. |
| `todoFileUnreadable` | A todo file that does not parse. |

A withdrawn entry (its todo status `cancelled`) is not checked. `--json`
answers `{outcome, findings: [{code, entry, item, todo, side, detail}]}`, each
part present when it applies.

## Moving a spec root into the release layout

A spec root in today's layout holds `documents/`, the phase folders with their
step folders, `gates/`, `quality/`, `checks/` and `README.md`. Its first
release, the initial development, moves it once into `releases/<version>/`
(`tom_specs_tooling.md` §4.5):

```bash
dart run tom_specs_clitool:tomspecs :spec-root-migrate \
  --spec-root tom_uam/tom_specs --version 1.0.0 --product tom_uam \
  --refs _ai/quests/tom_uam --dry-run
```

- **Moves** with `git mv`, so the history follows: `documents/`, every phase
  folder, `gates/`, `quality/` and `checks/`. Idea documents are not moved:
  the release folder gets an empty `ideas/` (its `README.md`, named in the
  layout table and printed as `IDEAS`), into which the specification's idea
  documents are moved by hand, once. The project's check data in
  `checks/` moves with the documents: each release folder holds its own copy,
  which the next release copies from its base.
- **Writes** the release document `<product>.prm.tomspecs.yaml` and its
  rendition into the release folder: kind and path `initial`, status
  `inWork`, no base and no change set; the providers of `--providers`,
  numbered `PRV-PROV-<n>` as the dependency-change schema requires of a
  provider (an id of that form is kept; any other becomes the provider's
  headline when it has no name); and the values the Blueprint still fills in
  the fields that moved into the release document. The stage overview's
  baseline becomes a revision entry when it has the version, date (the
  approval date, else the last plan revision's) and author the model
  requires; otherwise its values stay in the Blueprint and are listed. The Blueprint keeps them until `:spec-prm-migrate`
  clears them in a change of its own.
- **Rewrites** the references to the moved paths: in the spec root's own
  files that stay (the README, which also gets a layout table naming
  `releases/` between its markers) and in every file under each `--refs`
  folder — Markdown links and plain path mentions. `revision.md` files record
  commits and are left alone.
- **Checks** before and after: `:spec-validate` on every document and
  `:spec-sync-report` over `documents/` give the same findings; every moved
  file is a pure rename (`git diff --cached -M100%`); no reference to an old
  path is left. A failed check exits `1` and leaves the moves staged for you
  to inspect or undo by path.
- **Relinks**, as a second step once the checks pass, the links of moved
  Markdown files that leave the moved folders (to the README, another
  repository, `_ai`): the moves stay pure renames, so these links are written
  relative to the moved file, to the same target, in a change of their own.
  `--dry-run` lists them (`relinked`) and writes nothing.
- **Commits** with `--commit`: the moves, the release document and the
  rewritten references first (every moved file a pure rename), then the
  relinked files, each by path in each repository it changed. Without it the
  first step is staged and the second left in the working tree: commit the
  staged changes, then the relinked files. A failed check writes no second
  step and commits nothing.

## The defect tools

A defect closes through the specification (`tom_specs_release_cycles.md`
§RCY-DEF-CLA, §RCY-DEF-RED): the criterion or example that makes the
expectation explicit carries an `origin` — the release and the defect's change
item — and is a **clarification**; its regression tests fail on the release's
base and pass on the release; and every later release still runs them. A test
is **mapped** to a criterion or example through its back-link: the `@DocSpec`
tokens of the CodeSpecs code, read by `tomspecs :codespecs-validate
--backlinks`.

The criteria and examples are the examples-and-criteria facet (`FACRIT`,
`FAEXM`) and the places that count as it: a requirement's acceptance criteria
(`ACE`) and test cases (`RQTSC`), a business rule's examples (`RULEXM`), an
interface's test scenarios (`INTESC`).

```bash
dart run tom_specs_clitool:tomspecs :spec-derivation-check \
  --release products/tom_uam/releases/1.1.0 --backlinks backlinks.json
dart run tom_specs_clitool:tomspecs :spec-red-green \
  --release products/tom_uam/releases/1.1.0 --item CHI-ITEM-2 \
  --repo ../tom_uam_code --base-ref v1.0.0 --backlinks backlinks.json
dart run tom_specs_clitool:tomspecs :spec-suite-check \
  --release products/tom_uam/releases/1.2.0 --backlinks backlinks.json \
  --suite ../tom_uam_code/tom_uam_server
```

| Command | When | Findings or verdicts |
| --- | --- | --- |
| `:spec-derivation-check` | Gate G5.1, every release's Phase 5, S2 and gate GS on the short path, an emergency's E3 (the clarification maps the tests E2 wrote) | `criterionWithoutTest`, `testWithoutSection` (a test of the test mapping with no section), `mappedIdMissing`, `clarificationWithoutRegressionTest` (a category F item of the `PRM`), `itemKindWithoutFacet` (a test derived from an item kind with no criterion place) |
| `:spec-red-green` | A category F item's evidence, before its gate; an emergency red on the production tag, green on the fix | `red-green`, `notReproduced`, `redByCompileFailure` (`needsReviewerConfirmation`), `stillRed`, `unstable` |
| `:spec-suite-check` | Every later release's regression run (R1) and gate GR | `clarificationTestMissing`, `clarificationWithoutTest`, `clarificationTestFailing` |

**The red-green run** checks the base out with `git worktree add` beside the
clone (`--worktrees`, default the folder holding the clone) and removes it
afterwards; the release is the clone at `--release-ref` (default `HEAD`). The
clone's working tree is never checked out to another ref. Each side runs
`--repeat` times (default 3); results that differ between runs are `unstable`
and are no evidence. The runner is testkit (`testkit :test --no-update
--test-args="{tests}"`), or any command (`--runner command --test-command
'<cmd with {tests} and {dir}>'`). The evidence — per side the ref, the commit,
its date, the command and each run's result — goes to
`<release>/evidence/<item>/red_green.yaml` with a Markdown rendering, and the
item's defect detail in the `PRM` names it in its `evidence` entries (a
second run replaces them).

**The suite check** reads testkit's baselines (`testlog/baseline_*.csv`, `doc/`
as fallback): a test's latest result is the last column's first part (`OK`,
`X`, `--`). A test is found by its id, its description, its groups and
description, and — since testkit moves a leading `<ID>:` prefix of the test's name
into the `ID` column — by `<ID>: <description>`, alone and after its groups.
A package without testkit gives a `dart test --reporter json` run instead
(`dart test --reporter json > run.json`, `--suite run.json`): passed is `OK`,
failed or errored `X`, skipped `--`, each test found by its full name and its
name below its group. The back-link index may be empty (an empty file or
`{}`): a release whose code has no CodeSpecs back-links is checked on its test
mapping (`--tests-map`) alone. A clarification that a change item of the release removed or
rewrote takes its tests with it: when the item's defect detail lists the
clarification's id, a test still mapped to it is no finding.

**The test mapping** (`--tests-map`, `quality/tests_map.yaml`, `tests:
[{test, sections}]`) gives each test the sections it tests; a test mapped to
no section is a finding (`testWithoutSection`). An entry may carry
`greenGuard: <reason>`: a test of the change set that passes on the old code
already; the checks read it like any other entry.

**F4 defects** (a test type missing from the strategy) are closed in the
defect's own area in its release; full coverage is your decision at the gate.
The derivation and suite checks report each F4 item with the places of its
escape note (`sameGapElsewhere`) covered by a change item and not, so the gate
can offer those answers; they decide nothing.

## The regression and the frozen baseline

`:spec-regression` compares today's test run with the base release's
**frozen baseline** — the run the base release's R1 passed on, kept in
`quality/baseline/` of its release folder. `--baseline` takes that release
folder, a folder of baselines, or one file; `--run` each package's run (a
testkit `baseline_*.csv`, a `dart test --reporter json` run, or a project
folder: its newest `testlog/baseline_*.csv`). Both name a test alike: a
baseline's groups and `<ID>: <description>`, a JSON run's full name, the
expectation suffix (`(FAIL …)`) taken off.

```bash
dart run tom_specs_clitool:tomspecs :spec-regression \
  --baseline products/tom_uam/releases/1.0.0 \
  --run ../tom_uam_code/tom_uam_server --release products/tom_uam/releases/1.1.0 \
  --final --freeze products/tom_uam/releases/1.1.0
```

| Category | Meaning | Finding |
| --- | --- | --- |
| `regression` | passed in the baseline; fails, did not run or is gone now | `regression` |
| `plannedInversion` | a test the change set made false, inverted and archived: `quality/inverted.yaml` of `--release` (or `--inverted`), `inverted: [{test, archived, changeItems}]` | `inversionMissing`, `inversionFailing` (the inverted test), `inversionWithoutChangeItem` |
| `expectedToFail` | marked `(FAIL <change-id>)` | `expectedToFailPasses`; with `--final` also `expectedToFailLeft` |
| `newTest` | not in the baseline | `newTestFailing` (failed or did not run) |
| `fixed`, `stillFailing` | failing or skipped in the baseline, passing or not now | none |

Without `--baseline` (an initial development) every test is a new test and
must pass. `--freeze <release folder>` writes the run into its
`quality/baseline/` (replacing the files there) when there is no finding;
the folder is committed with the release folder, testkit's `testlog/` stays
out of git. Exits `0` without a finding, `1` with findings, `2` on bad usage.

## Release views, notes and traces

Three read-only commands over a release folder (its `PRM` and `documents/`),
each with `--json` and `--out <file>`, every path an argument.

```bash
dart run tom_specs_clitool:tomspecs :spec-release-view \
  --release products/tom_uam/releases/1.1.0 --out ztmp/view-1.1.0.md
dart run tom_specs_clitool:tomspecs :spec-release-notes \
  --release products/tom_uam/releases/1.1.0 \
  --base products/tom_uam/releases/1.0.0 --out notes-1.1.0.md
dart run tom_specs_clitool:tomspecs :spec-trace \
  --release products/tom_uam/releases/1.1.0 --item CHI-ITEM-2 \
  --extracts products/tom_uam/releases/1.1.0/generated-doc/codespecs_extracts \
  --backlinks backlinks.json \
  --tests-map products/tom_uam/releases/1.1.0/quality/tests_map.yaml --evidence runs/
```

**The view** shows what the documents say for this release. The features
(`FPE`) it delivers are those its change items link (an item `dropped` or
`moved` delivers none), and for an initial development also those the stages
its items name include (`includedFeatures`). An item belongs to features when
it is an entry of the feature register or names one in `featureId`; it is
`release` when one of its features is delivered, `deferred` when all of them
have the prioritization status `Deferred`, else `later`. Later and deferred
items are marked after their headline (`--later marked`, the default) or left
out (`--later omitted`); `--path` restricts the view to a subtree. The view is
the documents stripped of their review annotations and rendered, written for
the MD Browser beside the folder, never over a document of record.

**The notes** (DocSpecs `release-notes/1.0`) give the change set with titles,
categories and status, what was delivered and what not (from the delivery
record, once the release is released), and the base-to-release diff summary:
per document the changes counted by kind, as `:spec-diff` counts them, and
the sections changed. An initial development has no base, and its notes list
the change set only.

**The trace** follows a change item — an own `CHI-ITEM-<n>` or a taken-in
`<version>:CHI-ITEM-<n>`, alike — to the sections whose heading change ids
name it, and from there to:

| Column | Read from | `yes` when |
| --- | --- | --- |
| `specified` | the heading change ids | a section names the item |
| `codeSpecs` | `--extracts`, the extract folder | an extract entry lies at or below a section |
| `test` | `--tests-map`, the Phase 5 test map (`quality/tests_map.yaml` of the release folder) | a test is mapped to a section (by path or section id) |
| `implemented` | `--backlinks`, the back-link index | a declaration cites a section id at or below a section, or an extract entry's |
| `verified` | `--evidence`, the release's recorded runs | every mapped test passed in the newest run; for a category F item, red-green evidence in the `PRM` (a `base` run failed, a `release` run passed) |

A column whose input is not given is `notAvailable`, never guessed; with
`--phase` the columns of later phases are `notApplicable` (before Phase 4
`codeSpecs`, before 5 `test`, before 6 `implemented` and `verified`). Each
section carries its `history` (section and document), the input of
`:spec-section-history`; the areas come from the model's routing, each with
its IR document. A run file of `--evidence` is `*.testrun.yaml` (or `.json`):
`date: <ISO date>` and `results: [{test, result}]`, `result` `pass` or
`fail`; the newest by date counts. `--section <path>` traces a section back
to its items: the change ids of its heading and of the headings below it.

## The history reset at a major

```bash
dart run tom_specs_clitool:tomspecs :spec-major-baseline \
  --release products/tom_uam/releases/2.0.0 \
  --previous products/tom_uam/releases/1.4.0 \
  --repo products/tom_uam \
  --consolidation products/tom_uam/consolidation/major-1.md
```

A major starts clean (`tom_specs_release_cycles.md` §RCY-MAJ). Change marks
never outlive their release, so what grows within a major is the documents'
revision entries, and the reset is two things, written by Phase 0 as its first
step into the folder `:spec-release-create` made from the base (which carried
the open state over):

| Part | What it does |
| --- | --- |
| The baseline entry | One entry `RVENT-REVS-BASELINE-<major>` in the revision history of every document of the folder, the release document included: the new version, the date, the author (the document's newest entry's unless `--author`), a summary naming the release the major starts from, its tag and the previous major's delivery record, and the tag as its change. The delivery record is the consolidation report given by `--consolidation` (see [Consolidating a major](#consolidating-a-major)), else the previous release document's `DLR`. The header's derived version, date and author follow the new entry. |
| The dropped entries | Every other revision entry of the document, each only after its revision (its `changeId`, a commit) is confirmed reachable from the previous major's tag in `--repo` (`git merge-base --is-ancestor`). One entry that is not, or that names no revision, refuses the whole write, and every such entry is listed (`unreachableRevision`): git keeps every release's specification at its tag, and only an entry that tag reaches may go. |

It writes no change mark: the reset is not a change of the release. It is
idempotent: a document that has the baseline entry of this major already is
left as it is. It refuses a released `--release`, one not of kind `major`, a
`--previous` that is not released or has no tag, a tag git does not hold, and a
document moved since it was read (`--expected-revision`); the documents are
staged (`--stage-folder`) and their renditions regenerated, and `--dry-run`
writes nothing.

### The clarification merge

A clarification is a criterion or example added to an item's examples and
criteria to clarify a defect; it carries the lasting `origin` field (the
release and the defect's change item) and its regression tests are mapped to
its section id. At a major, clarifications are folded into the main text of
their item (`tom_specs_release_cycles.md` §RCY-DEF-MRG). The merge is a change item of the major, written
with change marks in its first update round by the spec author with the
specification edit tools and reviewed like any change; the command supports
it on both sides:

```bash
# The worklist, before the merge.
dart run tom_specs_clitool:tomspecs :spec-major-baseline \
  --release products/tom_uam/releases/2.0.0 \
  --clarifications products/tom_uam/releases/2.0.0/clarifications.md \
  --tests-map products/tom_uam/releases/2.0.0/quality/tests_map.yaml --change-item CHI-ITEM-7

# The check, after it.
dart run tom_specs_clitool:tomspecs :spec-major-baseline \
  --release products/tom_uam/releases/2.0.0 \
  --check-clarifications products/tom_uam/releases/2.0.0/clarifications.md \
  --tests-map products/tom_uam/releases/2.0.0/quality/tests_map.yaml
```

The worklist is a DocSpecs document `clarification-worklist/1.0` (summary, how
to merge, the items, and the embedded YAML section `WORKLIST` checked against
`schemas/clarification-worklist/1.0/clarification-worklist.schema.json`): per
item that holds clarifications its path and main text, each clarification
with its section id, `origin`, values and mapped tests, and the clarifications
that overlap (same item, same `when`). The mapped tests come from
`--backlinks` (the index `:codespecs-validate --backlinks` writes, each
declaration citing a section id a test) and `--tests-map` (the Phase 5 test
mapping, `tests: [{test, sections}]`).

How the merge is written:

- each clarification entry **stays**, with its section id, its `origin` and
  its tests, and the item's main text is **rewritten around it**;
- clarifications that **overlap** are **combined** into one entry, the tests
  of the others mapped to it;
- a clarification better left as it is gets `decision: kept` and a `reason`
  in the worklist's YAML.

The check answers per clarification `folded` (entry and origin kept, the
item's main text changed), `combined` (gone, an overlapping clarification of
its group kept), `kept` (with a reason) or `notFolded`, and two findings:
`clarificationNotFolded` and `clarificationTestUnmapped` (a test the worklist
maps to a clarification is mapped to no section id the documents hold). It
exits `1` with findings.

## The project's data: `<spec-root>/checks/`

What a check needs that the document does not state as data is the project's,
kept in its spec root's `checks/` folder and reviewed like code:

| File | Read by | Holds |
| --- | --- | --- |
| `authorization_cross_check.yaml` | `authorization` (required) | The role model: `platformOnlyKeys`, `roleKeys`, `handlerRoles`, `actorRoles`, `otherActorOperations`, `pendingQuestions`, and optionally `notEntitlements` |
| `coverage_rows.yaml`, `coverage_reasons.yaml` | `coverage` (required) | The rows of the coverage table and the rules classing an empty section |
| `project_idea_coverage.yaml` | `project-idea-coverage` (optional) | `exclusions`: each Project Idea id not cited, with its `reason` and the `record` that excludes it |
| `text_references.yaml` | `text-references` (optional) | `kinds` (per kind the patterns of its identifiers), `extension` (the use-case extension pattern), `exceptions` (identifiers never reported), `ignore` (patterns of identifiers never reported) |
| `usage_exceptions.yaml` | `usage` (optional) | `exceptions`: the reviewed leads, each `{code, entry, reason}` |
| `placeholders.yaml` | `lint` (optional) | `words`, `phrases`, `wholeValues`: placeholder markers added to the shared ones; `exceptions`: the reviewed places (`place`, `marker`, `reason`) |
| `scripted_checks.yaml` | `check` (optional) | `extends` (bundled rule sets), `overrides`, `disabled`, and `checks`: each own scripted check's `id`, `script` (relative to the file), `severity`, `documents` and `params`; the scripts beside it ([Rule sets](#rule-sets)) |
| `question_register.yaml` | `question-register` (optional) | `prefixes` (the question-id prefixes), `groups` (one count column each: `key`, `label` with `{max}`, `prefix`, `from`, `to`) and `statuses` (`key`, `label`, `waiting`) |

Without `question_register.yaml` every upper-case prefix is a question id, each
prefix has one column, and the statuses are `open` (waiting), `answered`,
`obsolete` and `duplicate`.

The spec root is the nearest folder above the document holding a `checks/`
folder (up to four levels), else the document folder's parent;
`--spec-root <dir>` names it.
