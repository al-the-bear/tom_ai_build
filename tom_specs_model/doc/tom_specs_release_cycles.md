# TomSpecs Release Cycles — How a Specified Application Lives

**Quest:** tom_specs
**Status:** Normative — the authority for the release model
**Audience:** teams that build and run an application with the `tom_specs` process; the agents that work its releases

---

## RCY-DOC About This Document

### RCY-DOC-PUR Purpose

An application specified with TomSpecs does not stop changing once it runs.
Defects are found, features of later stages become due, other products need
changes from it, and it needs changes from them. This document states how that
life is organised: **releases**. It is the authority for

- the release kinds and the paths a release takes through the `tom_specs`
  process;
- release folders, and the release document `PRM`;
- change items, candidates and change sets;
- change marks and change reports;
- defects closed through the specification;
- releases in work at the same time;
- the changes a product needs from other products, their timing, and the
  sections two products share;
- who owns a change, and how issues enter a release;
- where each part of the release model lives in the extension that carries the
  process: products, processes on todos, lanes, the release todo, the views and
  the agents' tools.

### RCY-DOC-AUD Audience

It is written for people: the team that builds an application with TomSpecs,
the product owner who decides what goes into a release, and the reviewers who
pass its gates. Agents that work a release read it for the method; their short
rules are in the shared guideline for phases and releases.

### RCY-DOC-REL The Authorities Around It

This document owns the release model and nothing else. It relies on three
neighbours and cites them for their subjects:

| Subject | Authority |
| --- | --- |
| The phases, the gates and their criteria, roles | `tom_specs_project_flow.md` §PF-PHA (the phases), `tom_specs_project_flow.md` §PF-GAT (the gates) |
| The classes of the model, the document roots, links between places | `tom_specs_model_rules.md` §2.5 (the roots), `tom_specs_model_rules.md` §9.7 (links between places) |
| Which tool does what, and the files every tool shares | `tom_specs_tooling.md` §5 (the processes), `tom_specs_tooling.md` §8 (the shared files) |

They cite this document for releases: the project flow for the release paths
and the dependency gate, the model rules for the `PRM` root and the
synchronized sections, the tooling for the release folders.

### RCY-DOC-HOW How to Read It

The chapters build on each other. [RCY-MOD](#rcy-mod-a-release-is-one-change-set-run-once)
to [RCY-MRK](#rcy-mrk-change-marks-and-change-reports) describe one release:
what it is, where it lives, what records it and how its changes are marked.
[RCY-DEF](#rcy-def-defects-through-the-specification) to
[RCY-EMG](#rcy-emg-the-emergency-release) cover defects and releases that run
side by side. [RCY-DEP](#rcy-dep-changes-we-need-from-other-products) to
[RCY-OWN](#rcy-own-ownership-and-issues) cover other products.
[RCY-PTH](#rcy-pth-the-release-paths-of-tom_specs) puts it all into the
process, [RCY-MAJ](#rcy-maj-a-major-release-starts-clean) and
[RCY-AUT](#rcy-aut-what-runs-on-its-own) close it,
[RCY-EXT](#rcy-ext-releases-in-the-extension) shows where each part lives in
the extension, and [RCY-GLO](#rcy-glo-glossary) gives every term in one
sentence.

Examples use Tom UAM, a product specified with TomSpecs, and the products it
depends on.

---

## RCY-MOD A Release Is One Change Set, Run Once

### RCY-MOD-RUN One Change Set, One Run

![A release is one change set, run through the process once](images/release_run.svg)

A release is **one change set run through the specification process once**:

1. **Plan.** The change set is a list of **change items**, gathered in the
   release's `PRM` ([RCY-PRM](#rcy-prm-the-release-document-prm)). The release
   kind decides which categories of change item it accepts.
2. **Specify.** The `tom_specs` process changes the specification for the whole
   change set at once, with its consistency checks over the whole document set.
   Every changed section names the change items that changed it
   ([RCY-MRK](#rcy-mrk-change-marks-and-change-reports)).
3. **Realize, cumulatively.** One change of the CodeSpecs IR for the change set,
   one generation of the code, one derivation of the tests, one implementation,
   one acceptance.
4. **Release.** The tag, the delivery record, the binaries, the updated
   documentation and the hand-over to the product's deployment.

So the specification of a release is consolidated by construction: it is the
specification the process produced and checked, never a combination of changes
made separately.

### RCY-MOD-CAT Where Change Items Come From

Every change item has one of six categories:

| Category | What it is | Typical source |
| --- | --- | --- |
| **A. Requests from other products** | A change another product needs from us. | Another product's dependency change; a partner's request. |
| **B. Internal changes** | Changes from inside the product that the specification does not hold yet. | The team, the product owner, an issue that adds behaviour. |
| **C. Features of later stages and deferred features** | Features the specification already holds: deferred, or meant for a later stage. | The Blueprint's feature register, stage plan and deferred list. |
| **D. Fixes and minimal changes** | Specification defects and changes too small to name: a text, a limit, a validation. They may still touch an interface or add a small capability. | Issues. |
| **E. Core ideas of a new major** | The new major's intended outcome; can be far-reaching, and brings migration and compatibility planning with it. | The product owner. |
| **F. Defects** | The implementation does not do what the specification says ([RCY-DEF](#rcy-def-defects-through-the-specification)). | Issues, testing, operations. |

A change item has two halves: its entry in the `PRM`'s change set and the
todo it is planned as. `tomspecs :spec-change-set` writes the `PRM` half —
items added, taken, removed, dropped and moved, refused where the release's
kind does not take the category, a feature is still blocked or the item's
status does not allow it (`tom_specs_clitool`'s `doc/release_tools.md`); the
extension's planning tool keeps the todo half level with it. Removing an
item is for one never specified; one that has changed sections is dropped or
moved and keeps its id.

### RCY-MOD-KND The Four Release Kinds

A release is one of four kinds, and the kind decides the categories it takes:

| Kind | A | B | C | D | E | F | Path |
| --- | --- | --- | --- | --- | --- | --- | --- |
| **Emergency** | — | — | — | urgent only | — | urgent only | the emergency path |
| **Patch** | fix-sized only | — | — | yes | — | yes | the short path, or the full path |
| **Minor** | yes | yes | if no longer blocked | yes | — | yes | the short path, or the full path |
| **Major** | yes | yes | yes | yes | yes | yes | the full path, starting clean |

"Urgent" and "fix-sized" need judgement: an item taken into an emergency, and an
A item taken into a patch, is confirmed by a person in the planning review. A
category C feature can be taken only when none of the changes it needs from
other products is still unavailable for this release; a blocked feature waits
for a later release.

An emergency is a kind of its own because it runs a path of its own: it collects
nothing, starts from the production release, may fix the code before the
specification and must close the gap everywhere
([RCY-EMG](#rcy-emg-the-emergency-release)). Patch and minor releases take the
short or the full path as the impact evaluation of their Phase 0 decides
([RCY-PTH](#rcy-pth-the-release-paths-of-tom_specs)). Before the first release
there is the **initial development**, which specifies the whole system and
works like a release without a change set.

### RCY-MOD-SPC One Specification per Release

Every release has one complete, checked specification: its own copy of the
documents in its release folder
([RCY-FLD](#rcy-fld-release-folders)). The specification says **what the
system is** and holds its whole intended scope, released or not: its features,
its stage plan and its deferred features. It is stable, even across major
releases; a release changes some sections and leaves most as they are. What a
release does and when is said by its `PRM`.

The current specification of a product is the newest released folder of its
main line.

### RCY-MOD-LIN Lines and the Stage Plan

- **Lines.** A line is a major version and its patch, minor and emergency
  releases (`1.x`). The **production line** is the latest released major. While
  the next major is specified, it has a line of its own. On one line, one
  release is in work at a time, with an emergency beside it when one is needed
  ([RCY-PAR](#rcy-par-releases-in-parallel)).
- **The stage plan across lines.** A major's stage plan says which stages the
  production line delivers as minor releases. When the next major starts, its
  own stage plan takes over the stages the production line does not deliver.
  A stage the next major takes over is never also delivered as a minor of the
  production line. When the production line ends with stages still open, the
  next major takes each one over, moves it or drops it, with its reason
  ([RCY-MAJ](#rcy-maj-a-major-release-starts-clean)).
- **Committed and speculative.** The release in work and its change set are
  committed. Later releases and later stages are speculative: a provider slips,
  an agreement changes, a feature is dropped.

---

## RCY-FLD Release Folders

### RCY-FLD-PRD Products and Product Folders

A **product** is what has a specification and releases: Tom UAM is a product. A
**project** is a code package: a Dart or TypeScript package, a library. A
product consists of projects, a project may belong to several products, and a
quest may hold several products. A product is addressed as `<product>@<quest>`
across quests and a release as `<product>@<version>`.

Every product has a **product folder**, which can be any folder; only the
structure below it is fixed. It holds the product's `README.md` with its table
of releases, and `releases/<version>/`, one folder per release.

### RCY-FLD-LAY What a Release Folder Holds

![Release folders: one folder per release, in the product folder](images/release_folders.svg)

A release folder holds the release's **whole working state**:

```text
<product-folder>/releases/<version>/
  <product>.prm.tomspecs.yaml      the PRM (+ its .md rendition)
  documents/                       the release's own copy of the specification
  ideas/                           the idea documents it starts from (an
                                   initial development and a major only)
  checks/                          the project's data for the process checks
  <phase folders>/<step folders>/  the process's working folders
  quality/                         the gate reports and their evidence, and
                                   tests_map.yaml, the Phase 5 test mapping
  impact/                          the impact set and its evaluation
  change_report/                   the release change report, written at the release
  sync/<partner>/                  the agreed versions of shared sections
```

**The test mapping.** `quality/tests_map.yaml` maps every test to the sections
it tests, in the shape `tests: [{test, sections: [<document path or section
id>]}]`, each `test` written `<package>/<test file>#<test name>`. Phase 5.1's
derivation steps write it as they write the tests, Phase 6 moves the entries
of the tests it inverts and archives, and G5.1 checks it. The impact set reads
it to name the tests a change affects, as do the trace and the defect checks.

**The idea documents.** An x.0.0 release starts from new ideas: the initial
development and every major release keep the idea documents their
specification starts from in `ideas/`, beside `documents/`. They are drafted
in the quest folder (an idea run's `ideas/<idea>/`) or come from elsewhere,
and the process copies them into the release's `ideas/` when the release takes
them up. A major release has its own: the idea documents of an earlier major
stay in that major's folder and are never copied. A minor, patch or emergency
release has no `ideas/`.

Each release folder is what the tools call a spec root. Its `PRM` exists from
the moment the release is prepared, before its run starts; starting the release
adds the documents and the step folders.

### RCY-FLD-CRE Creating a Release Folder

A release folder is created from its **base release's** folder:

- the documents, `checks/`, `sync/` and the test mapping
  `quality/tests_map.yaml` are copied from the base: the base's tests still
  test the code the release starts from, so Phase 0's impact set can name
  them. The rest of `quality/`, the gate reports and their evidence, stays the
  base's record;
- the copy is **stripped of every heading change id**
  ([RCY-MRK-HDG](#rcy-mrk-hdg-heading-change-ids));
- a new `PRM` is written with its release part filled in;
- a major release gets an empty `ideas/` of its own (its `README.md`); the
  base's `ideas/` is not copied;
- the **open state** of the base `PRM` is carried over: the dependency changes
  not yet finished move to the `PRM` of the release that now needs them, and so
  do the synchronization points not yet reached.

Creating a folder is not a change of the release and is never marked.

`tomspecs :spec-release-create` creates the folder (`tom_specs_clitool`'s
`doc/release_tools.md`, creating a release folder). The **release start** runs
it as its first step and goes on to create the release todo, the release's lane
and its lease, all or nothing: *Start release…* (`tomAi.startRelease`) or the
agents' `tomAi_startRelease`
([RCY-EXT-RTD](#rcy-ext-rtd-the-release-todo)).

### RCY-FLD-REC A Released Folder Is the Record

A released folder is the record of its release. It is not written again, it
keeps its heading change ids and its change reports, and it is never the base
of a release that is withdrawn. A withdrawn release keeps its folder with the
status `withdrawn`.

Two releases on different lines work in two folders **on the same branch**: the
specification needs no branch of its own. A take-in is a three-way merge from
one folder into the other against their common base folder
([RCY-PAR](#rcy-par-releases-in-parallel)).

### RCY-FLD-INI The Initial Development

The initial development works in `releases/1.0.0/` like every other release.
Its folder is created without a base, with an empty `documents/` and an empty
`ideas/`.

### RCY-FLD-ARG Paths Are Arguments

Every tool takes each document, folder and git reference it works on as an
argument and assumes no layout. Only the tools of the VS Code extension follow
the `releases/<version>/` convention, so an agent never passes a wrong path.
Where each shared file lives is listed in `tom_specs_tooling.md` §8.

---

## RCY-PRM The Release Document `PRM`

### RCY-PRM-WHA What It Is

![The specification and the PRM, one copy per release folder](images/documents.svg)

The **product and release management** document `PRM` is a document root of
its own beside the specification's roots (`tom_specs_model_rules.md` §2.5).
There is one per release, in its release folder, for every kind and for the
initial development. It says **what that release does and when**, while the
specification says what the system is. It is updated all the time while its
release is in work and never needs merging: each release has its own.

### RCY-PRM-PRT Its Parts

| Part | Holds |
| --- | --- |
| **Header** | The common document header with its revision history. At a major it carries the baseline entry ([RCY-MAJ](#rcy-maj-a-major-release-starts-clean)). |
| **Release** | The product; the version, unique in the product; the kind (`initial`, `emergency`, `patch`, `minor`, `major`); the line; the path the release takes; the status (`planned`, `in-work`, `released`, `withdrawn`); the base release (none for the initial development); the dates; the tag once released; the releases of other lines taken in, and the releases it replays. |
| **Change set** | The change items `CHI-ITEM-<n>`: title, category, the todo the item is ([RCY-CAN](#rcy-can-candidates-and-change-sets)), its source (request, issue, feature, stage, team), its links to the Blueprint's features, requirements and stages, its status (`proposed`, `taken`, `specified`, `realized`, `delivered`, `dropped`, `moved`) with the reason when dropped or moved, and for a replay the items it replays. |
| **Defect detail** | On a category F item: the root cause, the clarifications, the regression tests, the red-green evidence and the escape note ([RCY-DEF](#rcy-def-defects-through-the-specification)). |
| **Providers** | The products this release depends on, each with its kind, its quest or organisation, its repository or fork ([RCY-DEP](#rcy-dep-changes-we-need-from-other-products)). |
| **Dependency changes** | The changes needed from providers, as embedded todos ([RCY-DEP-ENT](#rcy-dep-ent-dependency-changes-are-todos-in-the-prm)). |
| **Synchronization points** | The shared sections and the process positions both products must reach ([RCY-SYN](#rcy-syn-synchronized-sections)). |
| **Impact set** | The reference to the impact set of the change set in the release folder's `impact/`. |
| **Delivery record** | Written at the release: per change item, delivered or not; the features switched off after a late slip; the stages delivered; the release change report. |

A change item dropped during a release keeps its id, which is never reused.

The specification keeps what belongs to the system: features, the stage plan,
the deferred features, the scope of each stage, the dependencies between
features. What belongs to one release lives in its `PRM`: whether a feature has
been delivered, what a release does with a stage, and the history of changes,
which lives in the change reports. A feature's dependency on another product
refers to a dependency change of a `PRM`, so whether it is still blocked is
computed, never written by hand.

### RCY-PRM-CHK Checked Together With the Blueprint

A release's `PRM` is loaded into one model with that release's own copy of the
Solution Blueprint and checked with it:

1. every reference from the `PRM` resolves: features, requirements, stages,
   providers, interface sections, replayed items, the base release;
2. a change item's category is accepted by the release's kind, and an emergency
   holds only urgent D and F items;
3. a category C item names a feature none of whose dependency changes is still
   unavailable for this release;
4. every heading change id names an item of this release's change set, or a
   qualified item of a release taken in (`1.4.1:CHI-ITEM-2`); every item that is
   `specified` or later has changed at least one section, except an item that
   changes only code;
5. a category F item at a gate has its root cause, clarification, regression
   test, red-green evidence and escape note;
6. the version is unique in the product, the base exists and is released, and
   at most one release that is not an emergency is in work per line;
7. an item is `delivered` only when the delivery conditions hold, and a
   `released` release has its delivery record and its release change report.

### RCY-PRM-DLV When Something Counts as Delivered

A change item is **delivered** when

- it is part of a released version: the tag's specification and the release's
  `PRM` say so;
- its acceptance passed in that release;
- every change it needs from another product is in production at that product;
- it is enabled for its users, not behind a switch that is off;
- its documentation is updated.

A stage is delivered when each of its features is delivered, moved or dropped.
Because every release has its own `PRM`, what has been delivered is spread over
many files; the **consolidation** (`tomspecs :spec-consolidate`) reads the
released folders and answers it per feature, requirement, stage and change item,
with what was planned and not delivered.

---

## RCY-CAN Candidates and Change Sets

### RCY-CAN-GRP The Candidates Group

![Candidates and change sets](images/candidates.svg)

A release's change set is chosen from todos. Everything a release might take waits as a
**candidate** in the product's **candidates group**: one group todo per
product, kept in the quest's file `candidates.<quest>.todo.yaml`. A todo is a
member of at most one candidates group.

**A candidate is a change item not yet released.** It stays a candidate while it
waits, while a release has taken it and while the release is in work, until it
is implemented and released; it may drop out of a release.

### RCY-CAN-SRC Its Four Sources

| Source | How it enters | Starts as |
| --- | --- | --- |
| **The quest's own todos** | added to the candidates | accepted, category B unless given |
| **Requests from other quests** | proposed by the other quest, as an existing todo of theirs or as text; the record stays with the requester, the group holds a reference | proposed, category A |
| **The specification's open scope** | synced from the Blueprint: one group per stage with its features, and one group for all deferred features | accepted, category C |
| **Accepted issues** | filed by the issue evaluation ([RCY-OWN](#rcy-own-ownership-and-issues)) | accepted, the proposed category F, D or B |

A request carries what it needs and why, its category, the requesting release
with its needed-by dates, and for a TomSpecs requester the interface extract as
its body ([RCY-DEP-ENT](#rcy-dep-ent-dependency-changes-are-todos-in-the-prm)).

### RCY-CAN-PRO Proposed and Accepted

A request runs the candidate process on its todo: **proposed**, then
**accepted**, **refused** or **withdrawn**. Accepted sets the todo to
`not-started`, so it waits for planning; refused and withdrawn cancel it. The
requester hears back through that process. Agents may accept a request for
consideration and recommend; what goes into a release is always decided by a
person.

The synced open scope (`tomspecs :spec-candidates-sync`, `tom_specs_clitool`'s
`doc/release_tools.md`; the agents' `tomAi_syncSpecTodos`) is one way, from
the specification to the todos: a feature
removed from the specification, delivered by a released release, or in the
scope of the release in work (its delivery record lists the feature with any
status other than *Not in this release*) cancels its candidate with a note;
it is never deleted. A deferred item that names the feature of the register
it is (`DFSCP.feature`) gives no candidate of its own while the feature is
one: the feature's candidate carries it. A blocked feature's candidate names the todos that
block it in `blocked_by` and returns to `not-started` by itself when they are
done.

### RCY-CAN-SET Change Sets

Planning takes candidates into a **change-set group** per release
(`<product>@<version>`), which lives inside the candidates group until the
release is released. Releases prepared ahead have change-set groups of their
own, so the candidates of several coming releases can be arranged side by side.

Taking a candidate checks that

- the release's kind accepts its category;
- a category C feature is no longer blocked;
- it is in no other release's change set;
- it is accepted.

**Only a person finalises a change set.** Taking an item out is undone on both
sides while the item is `proposed` or `taken`. From `specified` on, the item has
changed sections, so taking it out is a **drop** or a **move** to a later
release, with its reason, and a person decides it. When the release is
released, its change-set group and its members are completed and archived.

The planning tools do each step and leave the decisions to a person:
`tomAi_planReleaseCandidates` lists what a release can take and why not,
`tomAi_planChangeSet` adds, removes, moves and confirms (an agent's add is only
proposed, and its confirm asks you), `tomAi_proposeChangeItem` files a request
and `tomAi_decideCandidate` accepts it or recommends a refusal. The page
**RELEASE PLANNING** (`@T: Release Planning`) shows the candidates beside the
change sets of the coming releases; the view **CANDIDATES** in @TOM PRODUCT
lists the product's candidates group (`tom_ai/vscode/tom_vscode_extension/doc/releases_and_collaboration.md`,
candidates and release planning; `doc/llm_tools.md` § 4.23e).

### RCY-CAN-LEV Change Items Kept Level With Their Todos

Every taken candidate is a change item twice: `CHI-ITEM-<n>` in the `PRM` with the id
of its todo, and `change_item: <product>@<version>#CHI-ITEM-<n>` on the todo. Both are
written in one operation and undone in one; neither is edited by hand. The
`PRM` records the item's status, the todo records the work. A double check
reports an item whose todo does not resolve, a todo naming an item the `PRM`
does not have, states that disagree, and two todos naming one item.

A product worked with todos only, without a specification, plans the same way:
its release folder holds a `PRM` with the release part, and its change items are
counted from its release's todos.

---

## RCY-MRK Change Marks and Change Reports

### RCY-MRK-WHY Why Changes Are Marked

![Change marks within a release, and the change reports](images/change_marks.svg)

A release must be able to say, for every section it changed, which change item
changed it, and to show exactly what changed. It does so inside one release,
with marks that come and go, and keeps the record in reports beside the
documents. The documents themselves never accumulate history.

### RCY-MRK-INL Inline Change Marks

Every change a release makes to its documents is marked. An **inline change
mark** records the old and the new text of a passage, or the old and new value
of a form field. Its notation is the review notation's insert, delete or
substitute mark followed by a change-item token naming the items it serves,
with its author and time:

```text
The limit is {~~30~>15~~}{#CHI-ITEM-3} days{++ and every export is logged++}{#CHI-ITEM-7}.
```

A mark with a change-item token is a change mark: it is not decided in a
review, it is removed at the round's end. Prose fields of embedded YAML get
change marks in their text like any other text. Two items changing one sentence
in one round give one mark naming both.

### RCY-MRK-HDG Heading Change Ids

The heading of a changed section accumulates the ids of the items that changed
it, in its key-value region: `changes="CHI-ITEM-3,CHI-ITEM-7"`. They are written to the
section the value belongs to, not to its parents. A section renamed or moved
keeps its ids, and the rename is a change of its item. The heading change ids
stay for the whole release: they lead to every section the release changed.

### RCY-MRK-RND The Round End

At the end of every review round:

1. the **round change report** is written into the review round's folder
   (`<review step folder>/<NN>_Review round <n>/`, one folder per round):
   every changed section as original and with all its markers, heading change
   ids included, plus the round's start and end commits. The round covers the
   release's documents and its release document (`PRM`): an intent, a take-in
   or a defect detail written in the round is reported like the
   specification's changes;
2. a change found **without a mark** is recorded as unattributed in the report;
   the round does not stop, and the gate lists it as a finding. The planning
   status the dependency update writes into the `PRM` (RCY-DEP-UPD) is no
   such change: the report lists it in a section of its own, **Planning
   Writes**, apart from the specification's changes, and never as
   unattributed;
3. then **every inline change mark is removed**, and the documents are written
   back.

So the next round starts on clean text, and a change to a change is simply a
new mark. A round report is a DocSpecs document with an embedded YAML section,
one per round. Its format — the file, its sections, the data of every change
and how a change is found and attributed — is
[tom_specs_change_report.md](tom_specs_change_report.md); the release change
report uses the same format.

`tomspecs :spec-round-end` ends a round: it writes the round report and then
removes the marks (`tom_specs_clitool`'s `doc/release_tools.md`, ending a review
round; the agents' `tomAi_specRoundEnd`). The first step after every review
runs it ([RCY-PTH-RUL](#rcy-pth-rul-the-release-rules)).

### RCY-MRK-WHO Which Changes Are Marked

Every writer of specification text marks in a release that is in work: the
agents' edits, the operations that keep the document set level, a take-in
(whose marks name the qualified items of the release taken in), answers taken
over from a rendition, the specs editor. Never marked are what is not a change
of the release: creating a folder, the round end, the baseline of a major, and
the planning status the dependency update writes into the `PRM`. A hand edit is
not marked when written; the round end finds it.

### RCY-MRK-REP The Release Change Report

At the release, its **change report** is written into `change_report/`:

- the round reports of the release, in order;
- the **base-to-release report**: the semantic difference between the base
  folder and the released folder, every changed section original and final
  with its heading change ids, and a check that every change in it is covered
  by some round report; the dependency update's planning writes since the
  base are listed apart, as in a round report, and are never an escaped
  change;
- a part for the generated artefacts: the comparison of the CodeSpecs extracts
  per area, and the differences of IR, code and tests between the base tag and
  the release;
- an index naming the files, the completeness result and what the part for
  the generated artefacts covers.

A change of the base-to-release report that no round report covers is an
escaped change: listed, never hidden, and the report is still written. An
initial development has no base: it is compared against nothing and not
checked. `tomspecs :spec-release-report` writes the report (`tom_specs_clitool`'s
`doc/release_tools.md`).

Compact forms are generated from this comprehensive report, never the other way
round.

The semantic difference is `tomspecs :spec-diff` (`tom_specs_clitool`'s
`doc/release_tools.md`): two versions of the documents — files, a folder, a
git version or nothing — compared document by document and section by
section, every change added, removed, moved or changed, with no
whole-document text diff.

### RCY-MRK-HIS The Section History

A section's history inside one release is generated from the round reports on
demand: the section as it stood at the base with every change of the release
marked, conflicts from take-ins included, and below it the changes round by
round, each with its round, step and change items. It is generated, not kept:
`tomspecs :spec-section-history` writes it (`tom_specs_clitool`'s
`doc/release_tools.md`), following the section by its section-id chain, which
a move keeps, and through the renames the reports record.

In the MD Browser each heading of a release's document carries the
**section-history badge**, the change items that changed the section; a click
opens the section's history in a new panel (`tomAi_sectionHistory`;
`tom_ai/vscode/tom_vscode_extension/doc/quick_reference.md`).

### RCY-MRK-BND Bounds

- **Within one release.** Change marks live inside one release. A history
  across releases is the sequence of release change reports in the released
  folders; the documents never carry it.
- **The next base.** When a folder becomes the next release's base, the copy is
  stripped of its heading change ids ([RCY-FLD-CRE](#rcy-fld-cre-creating-a-release-folder)).
- **The initial development** has no base and no change set: it carries no
  change marks, its review rounds keep the review marks, and it writes no
  heading change ids. Its release report holds its round reports.

---

## RCY-DEF Defects Through the Specification

### RCY-DEF-WHY A Defect Changes the Specification

![A defect is closed through the specification](images/defect.svg)

A defect is behaviour of the implementation that the specification does not
allow. The specification may say the right thing, but the defect still shows
that it did not hold: a test it implied was missing or wrong. Often the issue
also shows that the requirement itself was not precise enough. So a defect is a
change item of category F, and it changes the specification: the requirement
or section it violated is **clarified**, and the regression test is derived
from the clarification like every other test (`tom_specs_project_flow.md`
§PF-PHA-P5-1).

A test that lives only in the code is not known to the next derivation, so it
can be lost or go stale when the requirement changes, and nothing checks that
it still tests what it was written for. A clarification puts the knowledge
where it belongs: the requirement says precisely what was unclear, and the test
follows from it.

### RCY-DEF-FAC The Examples-and-Criteria Facet

Every kind of item tests are derived from has a place where its behaviour is
stated precisely enough for a test: the **examples-and-criteria facet**, with

- **criteria** in Given / When / Then form, with verification method, test
  type, priority and status;
- **examples** with scenario, input, expected outcome and kind (positive,
  negative, edge case, boundary, error).

| Item | Where its criteria and examples are |
| --- | --- |
| Functional requirement | its acceptance criteria and its test cases |
| Technical, security and organizational requirement | its acceptance criteria and its test cases |
| Business rule | its rule examples |
| Interaction scenario, and the flows of a use case | the facet, beside the narrative validation |
| External interface | its interface test scenarios |
| Server operation | its preconditions and postconditions, and the facet |
| Error code | what raises it (the operations and the condition), and the facet's examples |
| Screen | the facet; a criterion may name a state or an action |
| Security model and its rules | the facet, for what the access matrix cannot express |

Each criterion and example is a list item with its own section id, so a test
names exactly what it was derived from. Phase 5 derives **at least one test per
criterion and per example**, and a check confirms that every criterion and
example has a mapped test and every mapped section exists.

### RCY-DEF-ROO Why It Escaped: the Root Cause

| Root cause | What happened | What the specification gets |
| --- | --- | --- |
| **F1 Test not derived** | The specification states the behaviour; no test was derived from it. | A clarification that makes the expectation explicit, so the derivation cannot miss it again. |
| **F2 Test wrong** | A test exists but asserts too little, or the wrong thing. | The clarification of what exactly is expected; the test is derived again. |
| **F3 Specification implicit** | The behaviour follows only by reading between the lines: a boundary, an error case, an order nobody wrote down. | The requirement made precise, and its criterion or example. |
| **F4 Test type missing** | The test strategy has no test of this kind at all: concurrency, locale, time zones, load. | A change of the test strategy in the quality acceptance plan, and the tests the new type derives. |
| **F5 Provider behaves otherwise** | Another product does not behave as the interface specification says. | A dependency change, or a corrected interface specification stating the provider's real behaviour, with its interface test scenario. |

### RCY-DEF-CLA The Clarification and Its Origin

A criterion or example added or made precise to close a defect is a
**clarification**. It carries a lasting `origin`: the release and the defect's
change item. The origin stays across releases and across a major's start; the
change marks of its release say in addition which round wrote it.

### RCY-DEF-RED Red, Then Green

The regression tests derived from the clarification run against the release's
base and against the release:

- they must **fail on the base**, reproducing the defect, and **pass on the
  release**;
- both runs are recorded with their commit, date and result, in the release
  folder, and named in the change item;
- a run that alternates is no evidence: it is repeated and must be stable;
- a test that cannot compile on the base counts as red only when the failure is
  in the test itself and the gate's reviewer confirms it;
- a base that passes the test means the defect is not reproduced: the item does
  not pass its gate until the test is corrected.

### RCY-DEF-ESC The Escape Note and the Gap Closed Everywhere

A defect is finished when its change item holds its root cause, its
clarification (for F4 the strategy change, for F5 the dependency change), its
regression tests with their red-green evidence, and an **escape note**: why the
derivation missed it, and every other place where the same gap exists. **The gap
is closed everywhere it exists, in the same release**, each place by a change
item of the release.

An **F4** defect is closed in the defect's own area in its release. Full
coverage of the new test type across the system is decided at the gate: in this
release, in a second emergency release, or in the next patch.

The gates check every category F item for all of it. In every later release the
regression run still runs each test mapped to a clarification; a clarification
that a later change removes takes its tests with it, and says so. The escape
notes are reviewed with each release's test planning, so a pattern of escapes
improves the derivation rules rather than only adding clarifications.

The defect tools check each part: `tomspecs :spec-red-green` runs an item's
regression tests on the base and on the release and records the evidence,
`tomspecs :spec-derivation-check` checks that every criterion, example and
clarification has a mapped test, `tomspecs :spec-suite-check` that the tests
mapped to clarifications are in the suite and pass, and
`tomspecs :spec-regression` compares a run with the base release's frozen
baseline (`tom_specs_clitool`'s `doc/process_checks.md`, the defect tools; the
agents' `tomAi_defectRedGreen` and `tomAi_defectCheck`).

### RCY-DEF-MRG The Clarification Merge at a Major

Clarifications accumulate. When a major starts, they are merged into the main
text of their item as a change item of the major: the clarification keeps its
section id, its origin and its tests, the main text is rewritten around it, and
overlapping clarifications are combined. A person reviews the result like any
change. `tomspecs :spec-major-baseline --clarifications` writes the worklist of
the merge (each item with its clarifications, their tests and overlaps), and
`--check-clarifications` checks the result against it.

---

## RCY-PAR Releases in Parallel

### RCY-PAR-ONE One Release per Line, Plus an Emergency

![Releases in work at the same time: take in or replay](images/lines.svg)

At most one release that is not an emergency is in work per line of a product.
An emergency runs beside the line's release. A new major creates its own line,
and the previous line goes on as the production line's maintenance line. No
other release of the product starts while an emergency's specification is still
owed ([RCY-EMG](#rcy-emg-the-emergency-release)).

So while a minor is specified, a patch or an emergency of the same line may be
released; while a major is specified, the production line goes on releasing.
The release in work receives the released result of the other one in one of two
ways, decided by how far it is.

### RCY-PAR-TAK Take-In, Up to the End of Phase 3

While the release in work is still specifying:

1. **Merge in.** The released folder of the other release is merged into the
   release's folder three-way, against their common base folder. Values only one
   side changed merge on their own; values both changed differently are a
   conflict a person decides. The merged changes carry change marks naming the
   other release's qualified items (`1.4.1:CHI-ITEM-2`). The merge itself is
   `tomspecs :spec-merge` (`tom_specs_clitool`'s `doc/release_tools.md`): per
   document and per section, list items matched by section id, conflicts left
   as blocks decided as a review round's are. Each line numbers the items it
   adds per list, so two lines can give different new items the same id: an
   item the other line added under an id this release gave a different item
   is taken beside it under a new id, and the references inside the items
   taken in follow; an item both added alike is one item. A derived value
   (the header from the newest revision entry) is no conflict: it follows the
   merged sources. `tomspecs :spec-take-in` does
   the whole take-in: the merge, the marks naming the qualified items, the
   record in the `PRM`, the checks and the overlap with the impact set.
2. **Recheck.** The consistency checks run over the merged document set.
3. **Re-evaluate the overlap.** Where the taken-in changes touch sections the
   release's impact set writes or relies on, the release's own items are
   re-evaluated there: a conflict of meaning shows no textual conflict, only the
   impact set reveals it.
4. **Redo what it invalidates.** The steps already passed for the overlapping
   sections are repeated, from the earliest one that overlaps.
5. **Continue.** The taken-in items are recorded in the release's `PRM`.
6. **The code is owed.** A take-in carries the specification only: the other
   release's code changes are recorded as an owed code merge (the release, its
   tag, its items, the repositories) and carried into the release's branch by
   its code step — Phase 6, or S2 on the short path — with their tests, which
   name their items qualified (`1.4.1:CHI-ITEM-2`), never by the other
   release's bare id.

A take-in is offered at the next step boundary after the other release is
tagged, and a person starts it; on the short path up to the start of S2.

**By hand.** When the tool cannot take a release in, its changes may be written
by hand: the version recorded in the `PRM`'s `takenIn` first (with the items
taken in, how and why, and any amendment), then each change
written with the qualified item `<version>:CHI-ITEM-<n>` as its change item —
the write tools accept a qualified item of a version the `PRM` names in
`takenIn` — and the owed code merge recorded as above.

### RCY-PAR-REP Replay, Once Phase 3 Is Passed

From CodeSpecs on, a take-in would reopen generated IR, code and tests. So the
other release is **replayed** instead: once the release in work is released, the
other release's change items (not its edits) run again as a new patch release on
it, each item naming the item it replays. The patch is released twice, once on
each line, and its items trace to both.

While the release is in work, the other release received after Phase 3 is
recorded in its `PRM` as an **owed replay** (`owedReplays`: version, date).
The debt is settled once a `PRM` of the product names the version in its
`replays`; nothing is written into a released folder. At the release,
`tomspecs :spec-replay` sets the replay up: the patch's folder created from the
released release, one change item per item replayed (title, category and links
copied, `replaces: <version>:CHI-ITEM-<n>`, status `proposed`), and the version
in its `replays`. An item whose category a patch does not take is refused by
name, to be planned by hand.

### RCY-PAR-FWD Results Flow Forward Only

Results flow forward only: from a patch or an emergency into the minor in work,
from the production line into the major in work. A major's result reaches the
production line only as a change item deliberately taken there, never by
merging the major back. Taking in each release of the other line as it comes
keeps the lines close; waiting makes every take-in larger and pushes more of
them past Phase 3, into replays.

A candidate wanted by two releases on different lines goes into the earlier
line's release; the later one receives it by take-in or replay. A take-in from a
release that took in a third one keeps the qualified items of their original
release, so nothing is counted twice.

### RCY-PAR-COD The Code

The specification of parallel releases needs no branches; the code does. From
Phase 4 on, the code of each release in work is on a branch of its own
(`release/<version>`, cut from its base release's tag), merged into its line's
branch at the release. When a product is worked in `main` mode, without
branches, there is no parallel development of its code: releases of its code
follow one another.

When git merges two branches of an application repository, the specification
documents in them are merged as documents, not as lines: the merge driver
`tomspecs :spec-merge-driver` runs the three-way merge of `:spec-merge` on the
three versions git passes it, and a value changed differently on both sides
becomes a conflict block decided later. It is registered per clone by hand
(`tom_specs_tooling.md` §4.4).

---

## RCY-EMG The Emergency Release

### RCY-EMG-STE Its Steps

![The emergency release](images/emergency.svg)

An emergency is a defect, a security hole or a provider's failure in production
that cannot wait for the next patch. Only a person starts one.

1. **E1 Contain.** From the production release: the items that cannot wait, and
   no collection of others; root cause and impact; a workaround if there is one.
   A person may decide here that the item can wait after all; it then returns to
   the candidates, and the emergency ends without a release.
2. **E2 Fix.** The code fix and its regression test, red on the production tag
   and green on the fix; the regression over the whole suite.
3. **E3 Specify.** The clarification of the violated requirement, the escape
   note, the gap closed everywhere it exists, the trace. The clarification maps
   the tests E2 wrote.
4. **Gate GE and E4 Release.** The fix, the tests red and green, the
   regression, the synchronization points before the release, and E3 done or
   owed within its deadline; then the release phase's steps with the rollback
   ready.
5. **E5 Propagate.** Into every open release of the product: a take-in for each
   release up to the end of its Phase 3, a replay for each one past it.

### RCY-EMG-ORD The Order and the Deadline

In an emergency the code fix comes first. After E2, a person decides the order:
**specify first** (E3, then E4) when the urgency allows, or **release first**
(E4, then E3). Released first, E3 must finish within the product's deadline (a
number of days in its `PRM`), and no other release of the product starts while
it is owed; its expiry raises an event to a person. E3 is never skipped, so the
specification of every later release contains the clarification.

### RCY-EMG-DIF How It Differs From a Patch

An emergency collects no change set; it starts from the production release, not
from a release prepared in planning; its fix may come before its specification;
it must close the gap everywhere; and it always propagates into every open
release, so neither the next minor nor the next major can bring the defect back.
Two emergencies at once are two runs and two folders; the second takes in the
first once that one is tagged.

---

## RCY-DEP Changes We Need From Other Products

### RCY-DEP-KND Five Kinds of Provider

![Five kinds of provider](images/providers.svg)

Every product a release depends on is one of five kinds. The kind decides how a
change is obtained, what may be assumed about the other side, and how the change
is tracked.

| Kind | What it is | How we get a change | What we may assume |
| --- | --- | --- | --- |
| **Internal, TomSpecs** | A product in our reach that is itself specified with `tom_specs`. | We specify the change; it reaches the provider as a candidate for its own release planning; both specifications hold the interface, and both meet at synchronization points. | Everything: the same documents, process and checks. |
| **Internal, other process** | A product in our reach worked with a lighter process: an idea-to-todos run, or todos worked one by one. | We write the change as todos; it runs them in its own lane, may modify them and add more. | That it adapts to what we need; not how it plans. |
| **Open source** | A project outside our organisation whose code we may fork. | We change our fork; a person files the change upstream as a pull request. We may stay on the fork. | Only our fork. |
| **External, influenceable** | A product of another division or a partner. | We negotiate: we propose what we need, the owner decides what and when. | Only what the agreement says, once it is made. |
| **External product** | A product its maker keeps for many customers. | We do not. We may ask, and we design around its released versions. | Nothing beyond its released versions and their documentation. |

An internal TomSpecs provider is the strongest case: two specifications are kept
consistent by the same tooling that keeps one consistent. An external product is
the weakest: a fact to design around.

### RCY-DEP-SPC They Are Part of the Specification

The changes we need are part of our specification, not a list beside it. The
interface each one needs is specified in our integration specification, and the
change itself is a **dependency change** in the release's `PRM`: its provider,
the interface section, the change items, features and stages that need it, and
its deadlines. Only so can the specification be checked as a whole: every
interface we use has a provider that delivers it, every feature taken into a
release has its dependency changes available, every dependency change is needed
by something.

An external interface names the provider that offers it in its identification
(`EIE-IDEN` `provider`, a provider of the release's `PRM`, `PRV-PROV-<n>`).
When that provider already offers the interface as specified, a person who
knows, or has found out, records it there (`providerOffersAsIs`), and no
dependency change is needed. An interface naming a provider with neither a
dependency change nor that record is a finding of the dependency check
(`depMissing`, `tomspecs :spec-dep-check`).

### RCY-DEP-ENT Dependency Changes Are Todos in the `PRM`

The dependency changes are an **embedded YAML section** of the `PRM`
(`DEPCH`): a list whose entries are checked against the schema
`dependency-change`, each entry **a todo in the todo model's own format** of
item type `dependency-change`, its id `DEP-<n>` the entry's key and the
specification's fields under its `spec:` key. The same structure lives in the
specification and in the todo system, with no translation between them. Every todo carries a `spec:` link back to the entry it
came from, and the entry lists the todos it was filed as, with their state.

A dependency todo carries an **interface extract** as its body: the interface
section with the closure of what it references (data entities, error codes,
operations), as a self-contained fragment of the specification with the source,
path, model version and commit it was taken at. An entry another document of
the release holds — an entity of the information model, a feature of the
Blueprint — travels in a fragment of that document after the interface's own
(SOM §12.9). The todo is the whole message;
no separate document needs tracking, and readers see it rendered as the
specification shows it.

### RCY-DEP-FRM What Each Kind Receives

![Dependency changes: tracked twice, kept in step](images/dependency_sync.svg)

| Provider kind | What is filed | Where its record lives |
| --- | --- | --- |
| **Internal, TomSpecs** | A **candidate** in the provider's candidates group, category A, the interface extract as its body. The provider's planning takes it into one of its releases or refuses it; it is never an implementation todo. | The provider's quest; the owner holds a reference todo. |
| **Internal, other process** | **Change todos** written in detail: what to build against the interface, and when it is done. They are always created in the owner's quest and reach the partner as **reference todos**, which the partner's quest master places in its own lane; the partner runs them in its own context and may modify them and add todos. | The owner's quest. |
| **Open source** | The change to our fork, a todo for a person to file the pull request upstream, and a dated todo that re-checks what upstream did. | The owner's quest. |
| **External, influenceable** | A **negotiation todo** for a person, carrying the proposed interface; the agreed result becomes the entry's interface. | The owner's quest. |
| **External product** | No change: its released behaviour is a constraint. A **watch todo** checks its releases; a request to its maker may be recorded without expectation. | The owner's quest. |

A dependency change that a release does not finish moves to the `PRM` of the
release that now needs it, keeping its filed todos.

### RCY-DEP-PRC Processes on Todos

![One todo, its core status, and the processes on it](images/todo_flows.svg)

A dependency todo runs through work the core statuses cannot express: a
negotiation, a pull request, a candidate's acceptance. Such work is a
**process whose state lives in a todo**: the todo's `processes` list holds one
entry per process started on it. A process with prompts keeps its position, its
variables and its lane; a **state-only process**, such as the negotiation, keeps
its status and history only, and its states, transitions and end mapping are
the flow facet of its process definition. The state-only processes of the
release model are `negotiation`, `pull-request`, `candidate` and `tracking`
(the requester's view of a request), each a flow facet in
`_ai/processes/<id>/<id>.flow.yaml`; a move is made with `tomAi_setFlowStatus`,
and `tomAi_getTodoProcesses` reads the processes a todo carries.

While a process runs, the core status is `in-progress`. When it ends, its end
mapping sets the core status: a negotiation that is agreed completes its todo, a
modified one asks for a review (`decision-needed`), a refused one has
**failed**. A todo blocked by a failed todo stays blocked, and the release that
waits for it is told.

The owner follows work in another quest without a duplicate: through the
reference todo, and through `blocked_by` on its own todos that wait for it. A
todo that completes removes itself from every todo it was blocking, and a todo
whose last blocker is gone returns to `not-started` by itself.

### RCY-DEP-BAC Back-Sync and the Double Check

The dependency changes are tracked twice on purpose: in the `PRM`, where the
specification's checks see them, and in the todo system, where the providers
work on them. The second copy is how the work happens outside our
specification, and the double tracking with its checks keeps it under control.

**Back-sync** reads every filed todo and brings into the entry its status, its
process status, its due date (the provider's expected availability), and for a
TomSpecs provider the release that took the candidate and that release's
status. From these the entry's state is derived: to be filed, filed, accepted,
agreed, in work, **available** (in production at the provider), refused,
withdrawn.

All of it is stored in the entry itself (`dependency-change` 1.2): each filed
todo's status and process status on its item of `spec.generated`, the state in
`spec.state`, the expected availability in `spec.plannedAvailability`, and for
a candidate a TomSpecs provider took (a candidate entry files one candidate)
the release that took it in `spec.providerRelease`, with that release's status
in `spec.providerReleaseStatus`.

The **double check** compares both sides and reports:

- a dependency change without its todo after the step that created it, or a
  todo whose entry no longer exists;
- states that disagree;
- an interface in a todo's body that differs from its section, and which side
  changed it;
- a todo the provider added that no entry lists;
- a feature taken into the release whose dependency is not available, or not
  expected in time;
- an entry nothing needs, or an interface of our specification that uses a
  provider and has no dependency change;
- a reference to a deleted todo.

It runs in every dependency update, at planning and before every gate.

### RCY-DEP-UPD What the Update Writes, and What It Asks

The **dependency update** files what is to be filed, back-syncs, double-checks,
and then:

- **writes on its own** what is planning status only and changes no statement
  of the specification about the system: the entries' states and expected
  availability, and the provider's release, in the fields named above. These
  writes are not change marks; the round report lists them in its section
  **Planning Writes**, apart from the specification's changes and never
  unattributed, and the release report carries them through
  ([tom_specs_change_report.md](tom_specs_change_report.md), planning writes);
- **derives, never stores**, what follows from them: a feature becomes
  **takeable** when every dependency change it needs is agreed, and a stage is
  **ready** when every feature of it is takeable. The update shows them in its
  plan, and the views show them;
- **asks a person** about everything else, while the process runs: a changed
  interface, a todo the provider added, an agreed interface that differs from
  ours. It never applies such a change itself. When nobody can answer in time,
  the question is written down: as an open question in the specification for a
  question on text, as a decision on the todo for a question on a todo.

It never refiles what a provider deleted, never overwrites a provider's edit,
and never cancels a candidate the provider has not taken: those need a person.

`tomspecs :spec-dep-update` computes the update and `tomspecs :spec-dep-check`
the double check (`tom_specs_clitool`'s `doc/release_tools.md` and
`doc/process_checks.md`); the agents run the whole update with
`tomAi_syncDependencies`, file single entries with `tomAi_addDependencyChange`
and `tomAi_fileDependencyChanges`, and run the double check alone with
`tomAi_checkDependencies`.

---

## RCY-TIM When a Dependency Must Be Ready

![When a dependency must be ready](images/dependency_timing.svg)

A release can rely only on what its providers have delivered, yet the changes
it needs are found while it is specified. Filed when the specification is
finished, they cannot be ready when implementation starts. Five rules keep the
gap small.

### RCY-TIM-TWO Two Moments, Not One

A dependency is needed **by contract** before our Phase 4: the interface is
agreed, so CodeSpecs, IR and code are generated against it, and tests run
against a mock or the provider's sandbox. It is needed **by implementation**
only before our acceptance (Phase 7) and release. The provider's implementation
runs in parallel with our Phases 4 to 6.

### RCY-TIM-ASP File as Soon as Known

A step that writes a section needing another product writes the dependency
change into the `PRM` at once, and it is filed at once: in Phases 1 and 2 for
what the Blueprint already shows, in Phase 3 for what the detail adds. No step
collects dependencies for a gate. The earlier the provider knows, the likelier
its implementation is there by our Phase 7.

### RCY-TIM-NXT Prepare the Next Release in This One

The stage plan names the features of the next releases. Their dependency
changes are filed during the current release, at the latest in its Phase 4, when
its own specification is settled. They are written into the current `PRM` with
the next release as the one that needs them (`spec.neededBy.release`, its
version or `<product>@<version>`; dependency-change schema 1.3 and later), and the next
release's folder takes them over when it is created, as its own entries
without that key. Until then they are filed like the others, but count for
the next release's dependency gate rather than this one's, and their todos
take no due date from this release's phases. The provider's lead time then overlaps our
implementation, and only what is found on the way starts late.

### RCY-TIM-GAT The Dependency Gate Always Asks

The gate before Phase 4 requires every feature taken into the release to have
its dependency changes agreed, and expected available before our Phase 7
(`tom_specs_project_flow.md` §PF-GAT-G3). For every feature that does not meet
it, the gate **always asks a person**, never a deputy, because a person may be
able to get the dependency done in time. The question is asked per feature, with
its dependency's state, the provider's answers and dates, and the consequence of
each answer:

- **ready in time**: the person takes it on, and the gate records the name, the
  date and the reason; the person also decides whether the feature gets a switch,
  or whether the release waits should it slip;
- **a later release**: the feature's change item moves there, and so does its
  dependency change; its sections stay as they are;
- **reduce**: a new change item rewrites the feature's sections to what is
  available, before Phase 4;
- **the release waits**: the gate stays open.

### RCY-TIM-SLP The Late Slip

When an agreed dependency misses its implementation deadline after Phase 4, the
person is asked the same way. The answers are **switch the feature off** for
this release, or **the release waits**. A feature switched off is recorded in the
delivery record as not delivered; its code stays, and it is delivered with the
release in which the dependency arrives.

---

## RCY-SYN Synchronized Sections

### RCY-SYN-REG Two Copies of One Interface

![Synchronized sections between two TomSpecs products](images/sync_points.svg)

Two TomSpecs products that share an interface each hold it in their own
specification. Tom UAM and tom_secrets_manager, for example, share the tenant
key service (wrap, unwrap, rotate, revoke). A **synchronized section** declares
the two copies to be one interface. It is declared on both sides, in the
**Shared sections** register of each integration specification, one entry per
shared section:

- the local section, by its path;
- the partner product, and the partner's section by its path;
- the **relation**: `equal` (every value both hold agrees) or `subset` (our copy
  holds only the part we use; an element only on our side is a finding);
- the **role**: provider or consumer.

The declaration belongs to the specification, not to a release, so it is copied
with the documents into every release folder. Its comparison rules follow the
links between places of one product (`tom_specs_model_rules.md` §9.7): values are
compared by section id, ids are never changed, a derived place is never shared.

### RCY-SYN-AGR The Agreed Version

"Which side changed" needs a common base. When a synchronization point passes,
the **agreed version** of each shared section is stored in the release folder,
under `sync/<partner>/`, as an interface extract. Creating a release folder
copies it, so the agreed versions carry over. An extract is self-contained, so
the comparison never needs the partner's git history and works across
repositories.

### RCY-SYN-CHK The Cross-Product Check

The check compares both copies with the agreed version and gives each shared
section one verdict:

| Verdict | Meaning |
| --- | --- |
| `equal` | Both copies agree (under `subset`: ours is contained in theirs). |
| `changedHere` | Only our copy differs from the agreed version: the partner has to follow. |
| `changedThere` | Only the partner's copy differs: we have to follow. |
| `conflict` | Both differ from the agreed version, and differently. |
| `oneSided` | The section is declared on one side only, or the partner's path does not resolve. |
| `notComparable` | A value exists in one model version only; reported, not counted as a difference. |
| `partnerUnavailable` | The partner's folder is not readable here; the point cannot pass, and it is shown, never skipped. |

Without an agreed version yet, the first check compares the two copies directly:
`equal`, or a `conflict` to be settled once. The check only reads
(`tomspecs :spec-sync-check`); its `--plan-out` writes the candidates a
difference files (RCY-SYN-DIF), and `tomspecs :spec-sync-agree` writes the
agreed versions when a point passes, or the decision a person took.

### RCY-SYN-PTS Synchronization Points

A synchronization point is an entry of the `PRM`. It names the shared sections it
covers, the partner and the partner's release it syncs with (the partner's
release in work that holds the change, else its newest released folder), and our
position:

- **before Phase 4**, entered by a release that writes or relies on the shared
  section: a criterion of the gate before Phase 4, beside the dependency gate,
  because code, IR and CodeSpecs must not be generated against an interface the
  two products disagree on;
- **before the release**, which every release holding a shared section has: a
  criterion of the release gate.

All `equal` passes the point and writes the agreed versions. Anything else leaves
the point open, and the point asks a person with the dependency gate's answers:
the partner follows in time, go on against the agreed version, move the feature,
or wait.

### RCY-SYN-DIF A Difference Becomes a Change Item

- **`changedHere`**: our change already has its change item. The partner
  receives a candidate in its candidates group with the extract as its body;
  when it takes it and changes its copy, the next check is `equal`.
- **`changedThere`**: mirrored, a candidate in our own candidates group.
- **`conflict`**: a candidate in both products, each naming the other's change.
  A person decides at the synchronization point where it shows: the two sides
  side by side with both change items; ours, theirs or a merged text; both
  candidates then aim at that version.

A dependency change filed to an internal TomSpecs provider **creates** the
shared section: our declaration is written with the dependency change, and the
provider takes the extract into its specification and declares the share back.
With three products on one interface, declarations are pairwise with the
provider.

---

## RCY-OWN Ownership and Issues

### RCY-OWN-ONE Every Change Has One Owning Product

![Every change has one owning product](images/ownership.svg)

Every issue, feature and change item is owned by **one product**: the product
whose repository it reached, or which its evaluation names. From there it enters
every other involved product as **that product's input**, through that product's
own planning and process. The owner tracks the involved products' work and
re-plans its own side; it never plans or edits their work. An involved product
may answer with more (added todos, a modified interface, a refusal), and the
owner takes that in through its dependency update.

There is no coordination quest. **Every quest coordinates its own releases**:
its releases plan, specify and implement themselves, its planning answers the
requests of other quests, and the issues of its repositories come in through it.
In a one-developer setup the same person acts as every quest's owner in turn; in
a group of teams, ownership makes clear who decides and who answers.

### RCY-OWN-INC Issues Arrive in a Quest

Every quest names the repositories whose issues it accepts: by default those of
its products' projects. Every repository is owned by at most one quest, so every
issue has exactly one evaluator. The quest **evaluates** each issue: accept,
reject, or analyse and then decide. Only a person accepts or rejects.

An accepted issue is recorded with its owning product and filed as a
**candidate** in that product's candidates group
([RCY-CAN](#rcy-can-candidates-and-change-sets)), carrying its text, a proposed
category (F, D or B), for a defect a proposed root cause, and the link to the
original report. A duplicate is linked to the existing candidate or change item
instead. Planning confirms the category when it takes the candidate; the root
cause is settled where the clarification is written.

An issue that cannot wait starts an **emergency** instead
([RCY-EMG](#rcy-emg-the-emergency-release)); only a person starts one.

### RCY-OWN-TST Its Tests Become Specification

A defect issue is closed through the specification
([RCY-DEF](#rcy-def-defects-through-the-specification)): its change item gets a
clarification, its regression test is derived from it, and the red-green
evidence shows it failing on the base and passing on the release. The issue's
tests are not written beside the specification; they are derived from it, so the
same test is reachable from the issue and from the requirement. A D or B item is
specified like any change item, and its tests are linked the same way.

### RCY-OWN-FIX Fixed at Delivery

An issue counts as fixed when its change item is **delivered**
([RCY-PRM-DLV](#rcy-prm-dlv-when-something-counts-as-delivered)). Then its
closing steps run in the release: the issue's tests are verified, a person
confirms the fix, the issue is resolved and closed, and the reporter of an
outside issue is asked to confirm. Confirmed closes it; *not fixed* reopens it
and files a new candidate referring to the change item (its likely root cause:
the test was wrong); no answer within 14 days closes it as fixed. A regression
found later becomes a new candidate referring to the old change item.

### RCY-OWN-SPR The Spread to Other Products

When other products are involved, the owning product keeps the issue, and the
release that takes its change item files **dependency changes**
([RCY-DEP](#rcy-dep-changes-we-need-from-other-products)): a TomSpecs provider
gets a candidate and specifies and tests it in its own release; a todo-based
partner runs the owner's todos in its lane; an external provider gets a
negotiation. A root cause F5 always spreads this way. In an emergency, the
dependency change carries the emergency's deadline as its due date; the
provider's release is the provider's decision, so the owner's fix may need a
workaround meanwhile.

---

## RCY-PTH The Release Paths of `tom_specs`

### RCY-PTH-ONE One Process, Four Paths

![One process, tom_specs: Phase 0, four paths, one release phase](images/process_paths.svg)

Releases are by far the more common case than a new application, so they belong
in the `tom_specs` process itself. It is **one process for every run of an
application's life**, and each run follows one of four paths:

- **initial development**: Phases 1 to 8, working in `releases/1.0.0/`;
- the **full path**: the Phases 1 to 7 the change set touches;
- the **short path**: Phase S, for small change sets;
- the **emergency path**: Phase E.

Every run starts in Phase 0 and ends in the **release phase R**, which every path
shares. The process runs on the release's **release todo**: its position, its
variables and its lane are that todo's `processes` entry
([RCY-EXT-PRC](#rcy-ext-prc-process-state-lives-in-todos)). The phases and gates themselves are described in
`tom_specs_project_flow.md` §PF-PHA and `tom_specs_project_flow.md` §PF-GAT; this chapter states how a release
runs through them.

### RCY-PTH-P0 Phase 0 — Release Start, Planning and Impact

| Step | What it does |
| --- | --- |
| **00 Start** | Asks what the run is: the initial development, or a release of a kind. Proposes the version, the line and the base (the newest released version of the line; for an emergency the production release) and checks the start conditions. Creates the release folder. |
| *Kind decision* | The initial development goes on to Phase 1, an emergency to Phase E; a patch, minor or major goes on in Phase 0. |
| **01 Baseline** (major only) | The major starts clean ([RCY-MAJ](#rcy-maj-a-major-release-starts-clean)). |
| **02 Stage Plan Across Lines** (major only) | Over the previous major's released folders: each stage the production line does not deliver is taken over, moved or dropped with its reason; a person decides. |
| **03 Planning**, then its review | Finalises the change set: the candidates the release takes, the categories its kind accepts, the features no longer blocked, the dependency update and its check. The change set is usually prepared before the run starts, so this step mostly confirms it and passes quickly. A person reviews it: take, drop or move items. |
| **04 Intent Rounds** (repeatable) | Per change item: its intended effect, exclusions and user-visible outcome, written into the item. An item that is already clear passes without a round. |
| **05 Impact Walk** | Over the whole change set: every section, CodeSpecs and IR area, test and code unit is *affected*, *needed* or *unaffected*, with verdicts per subtree. It walks the base release's code and tests with the documents, and writes the impact set (sections written, sections relied on, their areas, the tests from the test mapping and the code from the back-link index the folder carries from the base, and the size measure: the subtrees written, one per `affected` verdict, the sections and documents written, the new documents) and its evaluation, one file `impact/evaluation.md`: the generated part, then reductions, completions, level, principles kept or broken and effort. |
| **06 Impact Result and Path Proposal**, then its review | Proposes the path with its reasons, citing the computed measure: short when the change set is small (at most 12 subtrees written, no new document, no new entity or interface operation, no assumption broken), otherwise full; a major is always full. Lists the synchronization points the change set touches. A person accepts the impact set and confirms or changes the path; the path decision writes the `PRM` completions accepted, before G0. |
| *Path decision* | Records the path confirmed at 06 and writes the `PRM` completions accepted there; after G0 the full path goes to Phase 1, the short path to Phase S. |
| **Gate G0 — Release Planned** | The `PRM`'s checks pass; the change set is non-empty and accepted; the impact set is written and accepted; the path is decided; the dependency update ran without unhandled findings; the synchronization points are listed. |

### RCY-PTH-FUL The Full Path

The Phases 1 to 7 of the project flow, worked as a change: each step changes
only what the impact set names for its phase and reads every section; an item
outside the impact set is an **amendment** a person decides. Phase 3 keeps its
waves, and Phases 3 to 6 their two halves. Dependency changes are filed as soon
as known, and Phase 4.1 files those of the next release
([RCY-TIM-NXT](#rcy-tim-nxt-prepare-the-next-release-in-this-one)). From Phase 4
on, the code is worked as [RCY-PAR-COD](#rcy-par-cod-the-code) says.

### RCY-PTH-SHO The Short Path — Phase S

| Step | What it does |
| --- | --- |
| **S1 Update the Specification** (repeatable), then its review | Every document of Phases 1 to 3 the impact set names, in one walk without waves, with change marks; amendments are asked. |
| *Escalation decision* | Continue on the short path, or **move to the full path**, keeping the folder, the `PRM` and every mark and report. A full path that turns out small simply passes its steps quickly. |
| **S2 Delta, Tests and Implementation** | The CodeSpecs and IR delta, the tests the change set makes false, the implementation; left out when the change set has no code. |
| **Gate GS — Short Path Complete** | The criteria of the gates of the specification phases, of the test derivation and of acceptance for what the short path changed, plus the synchronization points before Phase 4. |

### RCY-PTH-EMG The Emergency Path — Phase E

E1 Contain, E2 Fix, the order decision, E3 Specify with its review when the
order is *specify first*, and gate GE, as [RCY-EMG](#rcy-emg-the-emergency-release)
describes. E4 Release is the release phase R, with the rollback ready. With
*release first*, E3 and its review run after the release, in **Phase E.2**,
within the product's deadline, followed by **E5 Propagate**, which sets the
release `released` and raises its tag event. E3 is the short path's update for
the emergency's items.

### RCY-PTH-INI The Initial Development

Phases 1 to 8 of the project flow, in `releases/1.0.0/`, with no change set and
no change marks, ending in the release phase. Its scope is the whole
specification, so the candidates play no part in it.

### RCY-PTH-REL The Release Phase R

| Step | What it does |
| --- | --- |
| **R1 Regression** | The regression against the base release's frozen baseline (a test that passed there and fails now is a regression; planned inversions and new tests are not), the check that every test mapped to a clarification still runs, and the run frozen as the release's own baseline (`quality/baseline/`). |
| **R2 Final Documents and Release Report** | Revision entries; the last round's end; the release change report with its completeness check. |
| **R3 Delivery Record**, then the release review | What the release delivers against what was planned, the requirements and artifacts it delivers, what it does not; per change item ready for the release (delivered once released, in R4); the features switched off; the stages delivered; the rollback; then the dependency update. A person accepts the release: its change set against its delivery record, and its report. |
| **Gate GR — Release Ready** | The synchronization points before the release; the release report written and complete; the delivery record complete; the suite check passed; no emergency specification of the product overdue. |
| **R4 Tag, Merge and Hand Over** | In this order: the versions of the packages the release changed; the `PRM` set to `released` (the release document frozen); the code's merge into its line, tested on the merged state; then the release tag on the merged head, so it holds the code, the documents and the released `PRM`; the **binaries** built from it and the **documentation updated**; the hand-over to the product's deployment process, or to a person while the product has none; the candidates sync and the todos of the delivered change items completed; the issue closing steps of every change item that came from an issue (verify, the confirmation of the fix, resolve and close, the outside reporter asked to confirm). The tag is an event that offers a take-in or a replay to the product's other open releases, and the replays this release owes start. |

The release run ends with the binaries and the updated documentation. Bundling
and deployment belong to the deployment process. A product that is never
deployed, such as a library, leaves the hand-over out.

### RCY-PTH-RUL The Release Rules

Every agent step of every path follows the same rules:

- **The folder.** Every document, step folder, report and gate record is in the
  release folder. Nothing is written into another release's folder, and a
  released folder is never written.
- **The scope.** A step changes only the items of its phase that the impact set
  names, and reads every section. Anything else is an amendment a person
  decides.
- **The active change items.** Before writing, a step names the change items it
  works on; every change it makes is marked with them.
- **Passing quickly.** When a step's part of the impact set is empty, it records
  "no change in this step", leaves out the review that would follow it, and
  ends. A phase none of whose items is in the impact set is left out; a gate of a
  phase that changed nothing records "no change in this phase". The long work is
  the passes with many changes across the documents, not the steps between them.
- **The round end.** The first step after every review ends the round
  ([RCY-MRK-RND](#rcy-mrk-rnd-the-round-end)) before anything else, after taking
  in the review's answers.
- **Dependencies.** A section that needs another product gets its dependency
  change at once; the dependency update runs at planning and before every gate.
- **Traceability.** Revision entries carry the release version and its change
  items; commit messages start with `<product>@<version>:`.

### RCY-PTH-GAT What the Gates Add

| Gate | What it adds for a release |
| --- | --- |
| **G0** | As in Phase 0. |
| **Every gate of a phase that changed the specification** | Every changed section carries heading change ids; a round report exists for every review round of the phase; no change was found without a mark, or each is decided. |
| **The gate before Phase 4** | The dependency gate, asking a person per feature; the synchronization points before Phase 4; no dependency change left unfiled. |
| **The gate of the test derivation** | Every criterion and example has a mapped test; every category F item's regression test is derived from its clarification. |
| **The gate of acceptance** | The late-slip question for every dependency that missed its implementation deadline; every category F item complete with root cause, clarification, regression test, red-green evidence and escape note. |
| **GS, GE, GR** | As in their phases. |

Their criteria are written in `tom_specs_project_flow.md` §PF-GAT.

### RCY-PTH-STA Starting a Release

- At most one release that is not an emergency in work per line; a release
  claims its line for its whole life, so two starts cannot race.
- An emergency claims no line and runs beside the line's release.
- No release starts while an emergency's specification is owed.
- A patch or minor is started from its prepared change set; an emergency or a
  major is started by hand.
- A release withdrawn during its run keeps its folder with the status
  `withdrawn`; its open dependency changes move to the release that now needs
  them, or are cancelled with the provider told.

---

## RCY-MAJ A Major Release Starts Clean

![A major release starts clean](images/history.svg)

If history stayed in the documents, they would grow with every release and never
shrink, and the part a reader needs (what the system is now) would drown in the
part nobody reads (how it got there). Change marks never outlive their release,
and heading change ids are stripped at every new base, so no section traces
accumulate. What grows within a major is the documents' revision entries.

So **a major starts clean**. Its Phase 0 writes, as its first step:

- **one baseline entry** in each document's revision history: the release the
  major starts from, its tag, and the delivery record of the previous major, as
  the consolidation of its released folders gives it;
- the **previous major's revision entries are dropped**, each only after it is
  confirmed reachable at its tag.

`tomspecs :spec-major-baseline` writes both, without a change mark, and leaves
a document that has the baseline entry already as it is.

Then the major's first update round runs the **clarification merge**
([RCY-DEF-MRG](#rcy-def-mrg-the-clarification-merge-at-a-major)), and Phase 0's
next step takes over the **stage plan across lines**
([RCY-MOD-LIN](#rcy-mod-lin-lines-and-the-stage-plan)).

What is **state**, not history, is carried over by the folder's creation: open
dependency changes, synchronization points not yet reached, deferred features,
stages not yet delivered, the section ids and their meaning. Nothing is lost:

- git keeps every release's specification at its tag, and the semantic
  difference reads what changed between any two;
- the previous major's released folders keep their `PRM`s, round reports and
  release change reports;
- the clarifications defects added stay in their requirements: they are
  specification, not history.

---

## RCY-AUT What Runs on Its Own

![The processes: what starts them, what runs on its own](images/processes.svg)

| Process | Started by | Runs on its own | Needs a person |
| --- | --- | --- | --- |
| **Release planning** | a person; the quest's planning | listing the candidates, what a kind and the dependencies allow | what goes into a change set |
| **Release run** | a person | the checks over the document set; the generation of IR, code and derived tests | every review and gate |
| **Emergency path** | an incident; a person | the red-green runs, the regression, the propagation offers | containment, the order, gate GE, the clarification by its deadline |
| **Take-in or replay** | the tag of a release of another line | the merge of values only one side changed, the checks, the overlap report, setting up a replay | conflicts and overlaps; starting it |
| **Dependency update** | a change on a filed todo; planning; every gate | filing, back-sync, the double check, planning status in the `PRM` | a changed interface; an added todo |
| **Negotiation, pull request** | the dependency update | keeping the state on the todo, reading it back | the negotiation; filing the pull request |
| **Candidates** | a request, the specification's open scope, an issue | syncing the open scope as candidates | accepting a request; finalising a change set |
| **Synchronization point** | a release reaching the gate before Phase 4 or the release gate | the cross-product check; writing the agreed versions | a difference; a conflict |
| **Issue evaluation** | an issue arrives | the analysis, a proposed category and root cause | accept or reject; starting an emergency |
| **Consolidation** | a release tag; the start of a major | the delivery ledger over the released folders | nothing |

**What may run on its own** is only what a tool can decide without judgement:
reading the todo system back, comparing, updating planning status, running
checks, setting up a take-in or a replay for a person to start. **Nothing that
changes what the specification says about the system runs without a person.**

**What always needs a person**, however a tool is called:

- what goes into a **change set**: an agent's add is only proposed, and
  confirming it asks a person;
- a **changed interface**, and a todo a provider added: the dependency update
  asks and never applies them;
- a **drop or a move** of a change item that is already specified;
- an **emergency or a major** release an agent starts: the release start asks a
  person first, and so does a start an agent makes outside the `planning` lane.

**What starts it** are events the tools themselves raise: a todo's status or a
process status on it changes, a member is added to a group, a release is tagged,
an issue arrives. Nothing is scheduled: a check that must be repeated is started
by a person or by such an event. The process stack and the processes the tools
run are described in `tom_specs_tooling.md` §5.

---

## RCY-EXT Releases in the Extension

![A quest, its products and lanes, the release todo and the side bars](images/quest_runs.svg)

The release model is carried by the VS Code extension. This chapter says where
each part of it lives there; how each view, page and tool behaves is the
extension's own documentation, cited here and not restated:
`tom_ai/vscode/tom_vscode_extension/doc/releases_and_collaboration.md` (the
mechanisms, each by hand and with a process), `doc/quick_reference.md` (the
views, pages and status bar items) and `doc/llm_tools.md` (the agents' tools by
family), all in that folder.

### RCY-EXT-PRD Products

A **quest holds products**, each an entry of the quest's record `quest.yaml`
under `products`: its `id`, `name`, `description`, `folder` (the product folder,
with `releases/<version>/`) and `projects` (the code packages, as the build
tools name them). A project is one code package; a product may share projects
with another. A product is addressed `<product>@<quest>`, a release of it
`<product>@<version>`. A quest may hold several products or none, and there is
no default product: a todo's `product` key names the product it belongs to, and
a todo without it belongs to the quest itself.

The todo panel's **quest/product picker** shows the whole quest, the quest's own
todos, or one product's; its move button offers *Move to product…* and *Move to
quest (no product)*. **PRODUCT MANAGEMENT** in @TOM MANAGEMENT creates, edits,
moves and removes products, edits their projects, and starts their releases and
release planning. The agents' product tools are `tomAi_listProducts`,
`tomAi_createProduct`, `tomAi_updateProduct`, `tomAi_moveProduct` and
`tomAi_moveToProduct` (`doc/releases_and_collaboration.md`, products).

### RCY-EXT-PRC Process State Lives in Todos

**Every process runs on a todo.** Its position, its whole process stack, its
variables and the lane its queue items go to are the todo's **process entry**,
an item of its `processes` list, the same in every window and on every machine.
A state-only process ([RCY-DEP-PRC](#rcy-dep-prc-processes-on-todos)) keeps its
status and history there instead.

- *Start process…* on a todo in the todo panel, or the agents'
  `tomAi_startProcess`, puts a process on the todo at its first position, in a
  lane, with the variables it declares; nothing is queued.
- **Proceed** in the PROCESS view queues the current step; queuing the todo
  with that process leads to the same queue items, and a process item runs the
  whole process step after step.
- Queuing a todo, a group or a walk into a lane asks which process runs it (the
  work type preselected), and the choice can be remembered as the todo's
  `work_type` (*remembers it as the todo's work type*).
- The process tools are addressed by quest and todo: `tomAi_getProcessState`,
  `tomAi_getProcessStack`, `tomAi_setProcessState`, `tomAi_resetProcess`, and for
  a state-only process `tomAi_setFlowStatus` and `tomAi_getTodoProcesses`.
- Process state written by earlier versions of the extension into run state
  files is moved into todos by the automatic `_ai` format migration
  (`@T: Migrate _ai Formats`).

(`doc/releases_and_collaboration.md`, processes on todos and the work type;
`doc/user_guide.md`, the process picker when queuing a todo, a group or a
walk.)

### RCY-EXT-LAN Runs Are Lanes

A quest's **runs are lanes** of the prompt queue: a queue with its settings, its
sessions (`<session>@<run>`), its chat variables and its default role. A lane has
no position of its own; one lane can carry several todos' processes, each with
its own position, and lanes send in parallel.

- The **standard lanes** of every quest: `default` (prompts and chat, never a
  process), `planning` (turning ideas, issues and requests into todos and
  change sets), `quest-keeper` (what changed, and the heartbeat) and
  `quest-master` (coordinating the quest and its partners).
- Every release in work has its **release lane**
  `rel-<product>-<x>_<y>_<z>` in the quest that holds the product, made only by
  the release start. Its message, event and check items run as
  `release_master`, which hears the release's events and answers, acts or
  escalates; its work type is locked to the release.

(`doc/releases_and_collaboration.md`, runs as lanes, the standard runs, a
release's lane and the release master.)

### RCY-EXT-RTD The Release Todo

A release has exactly **one release todo** (`group_kind: release`) in the quest
that holds the product, and the release's `tom_specs` process runs on it: its
process entry holds the release's position. Its members are **release phase
todos** (`group_kind: release_phase`), one per release phase that needs work,
ordered by the release todo's `phases`; each holds the groups and todos of its
phase.

- The **release start** creates the release folder, the release todo, the
  release lane and the release lease together.
- A release phase todo is queued with its **work type**: a release-todo
  process (one process item walking its groups phase by phase) or none (group
  walks and notifications); the phase hold makes each phase wait for the
  earlier ones in every quest.
- Members live where they live: a group of another quest is named by a
  **reference todo** (`{id, ref: <quest>/<id>}`), and a member can be placed
  with a todo-based partner quest, whose quest master queues it in one of its
  **partner lanes** and whose walk writes back to the owner's record.

(`doc/releases_and_collaboration.md`, release todos and release phase todos,
reference todos and partner lanes; `doc/llm_tools.md`, the release model in the
todo tools.)

### RCY-EXT-PRV The PROCESS View

The PROCESS view (@TOM) shows one todo's process, the **focus process**:

- it follows the lane the window has selected: the process whose item is
  sending, else the next, else the one shown last; picking a todo pins the view
  to it, and the pin button releases it again;
- the **header** names the todo, its quest, product, process and lane, its
  light (needs you, error, running, waiting, idle) and the pin, with the
  **todo picker**: the todo processes in progress, grouped by lane;
- the **body** shows the process with its position, *Proceed* and the user's
  own moves;
- the **lane part** lists the focus process's items in its lane, with their
  stage and how many items are ahead.

Every queue item of a todo process shows the process and its position with
*Open process*, the todo panel shows a process badge on every todo with a
process, and the status bar item `tomAi.processFocus` names the focus process
and its light (`doc/quick_reference.md`, sidebar views).

### RCY-EXT-RTE The RELEASE TODOS Editor

**RELEASE TODOS** (`@T: Release Todos`) is a page per release. On top it names
the release, its kind, line, light and position; below it shows the tree
release todo → release phase todos → groups → todos, each with its status, work
type and process badge, a member of another quest marked read-only. It adds and
removes release phase todos, adds, moves, reorders and removes members, sets
work types and queues a release phase todo. In the todo panel the release todo
is **one row**; a click on it opens this page (`doc/quick_reference.md`, RELEASE
TODOS; `doc/user_guide.md`, release todos).

### RCY-EXT-BAR The Side Bars

| Side bar | Views | What they are for |
| --- | --- | --- |
| @TOM | PROCESS, QUEST TODOS, SESSIONS, SESSION TODOS, RUNS | the quest: the focus process, its todos, sessions and runs |
| @TOM TODO | TODO, QUEST TODOS, PRODUCT TODOS | the todo panel on its own, the window quest's todos, the selected product's |
| @TOM PRODUCT | PRODUCT, PRODUCT TODOS, CANDIDATES, INCOMING REQUESTS, INCOMING ISSUES, ACCEPTED ISSUES | the selected product: its releases, todos, candidates, requests from other quests and issues |
| @TOM RELEASE | RELEASES, RELEASE, CHANGE SET, DEPENDENCIES, RELEASE TODOS, ISSUE VERIFICATION | every release of the workspace, and the selected release with its change set, providers, release todos and issue tests |
| @TOM COLLAB | AGENT COLLABORATION, RESOURCE LEASES, BRANCHES, BRANCH LOG | agent groups and exchanges, leases (the release leases among them), release branches |
| @TOM MANAGEMENT | QUEST MANAGEMENT, PRODUCT MANAGEMENT, WORKSPACES | managing quests, products and workspaces |
| @TOM QUEST | DEFAULT RESOURCES | the window quest's default resources |
| @TOM WS | VS CODE NOTES, WORKSPACE NOTES, WORKSPACE TODOS, QUEST NOTES, WORKSPACE REPOS | the workspace |
| @TOM VSC | RESOURCES, PREREQUISITES, TOOL USE | this window and this machine |
| @TOM INFO | USER NOTIFICATIONS, NOTIFICATIONS | what is directed at you, and the events |

Each window has a **selected product and release** (`@T: Select Product`,
`@T: Select Release`; kept per window, the quest's only product by default). The
product and release views follow it, and the status bar item
`tomAi.releaseSelection` names it (`doc/quick_reference.md`, sidebar views).

### RCY-EXT-PAG The Editor Pages, Events and Tools

| Page | What it shows |
| --- | --- |
| **RELEASE EXPLORER** (`@T: Release Explorer`) | one release: its state, path and gates, change set, documents, release todos and dependencies, with the buttons that run the release's tools |
| **RELEASE TODOS** (`@T: Release Todos`) | the release todo's tree ([RCY-EXT-RTE](#rcy-ext-rte-the-release-todos-editor)) |
| **RELEASE PLANNING** (`@T: Release Planning`) | a product's candidates beside the change sets of its coming releases |
| **RELEASE LINES** (`@T: Release Lines`) | a product's lines over time, with every take-in and replay |
| **WORKSPACE RELEASE MAP** (`@T: Release Map`) | the releases in work of every quest of the workspace, with the dependency changes, synchronization points and partner placements between them |

**Release events** (a dependency gate waiting for a decision, a flow changed, a
take-in or replay owed, a request received, a release run at its end) go to
USER NOTIFICATIONS in @TOM INFO, and the status bar item
`tomAi.releasesNeedYou` counts the releases of the workspace that need you. In
the MD Browser every heading of a release's document carries the
**section-history badge** ([RCY-MRK-HIS](#rcy-mrk-his-the-section-history))
(`doc/releases_and_collaboration.md`, the side bars and the release views).

The agents' **release tools**, by family (`doc/llm_tools.md`, tools by family):

| Family | Tools |
| --- | --- |
| Start and lease | `tomAi_startRelease`, `tomAi_createReleaseFolder`, `tomAi_claimReleaseLease` |
| Release todo | `tomAi_createReleaseTodo`, `tomAi_updateReleaseTodo`, `tomAi_queueReleaseTodo`, `tomAi_releaseTodoAction`, `tomAi_getReleaseState` |
| Planning | `tomAi_planReleaseCandidates`, `tomAi_planChangeSet`, `tomAi_proposeChangeItem`, `tomAi_decideCandidate`, `tomAi_listIncomingRequests`, `tomAi_syncSpecTodos` |
| Dependencies | `tomAi_addDependencyChange`, `tomAi_fileDependencyChanges`, `tomAi_syncDependencies`, `tomAi_checkDependencies` |
| Release-wide | `tomAi_listReleases`, `tomAi_getReleaseMap`, `tomAi_checkSyncPoints`, `tomAi_consolidate`, `tomAi_majorBaseline`, `tomAi_defectCheck`, `tomAi_defectRedGreen`, `tomAi_specTrace`, `tomAi_releaseView`, `tomAi_releaseNotes`, `tomAi_migrateSpecRoot` |
| Release documents | `tomAi_releaseImpact`, `tomAi_releaseReport`, `tomAi_specRoundEnd`, `tomAi_sectionHistory`, `tomAi_takeIn`, `tomAi_replay`, `tomAi_specDiff` |
| Issues | `tomAi_acceptIssue`, `tomAi_reviseIssueCandidate`, `tomAi_issueClosingSteps`, `tomAi_issueConfirmation` |

---

## RCY-GLO Glossary

| Term | Meaning |
| --- | --- |
| **Product** | What has a specification and releases: an entry of its quest's `quest.yaml` with its folder and projects, addressed `<product>@<quest>`. |
| **Project** | One code package, as the build tools name it; a product names its projects, and two products may share one. |
| **Product folder** | The folder a product's specification lives in, holding one release folder per release under `releases/<version>/`. |
| **Release** | One change set of a product run once through `tom_specs` on one path, from its Phase 0 to its tag. |
| **Line** | A major version with its patch, minor and emergency releases, such as `1.x`. |
| **Base** | The released release a release starts from; its folder is copied to create the new one. |
| **Change item** | One entry `CHI-ITEM-<n>` of a release's change set, with its category and the todo it is. |
| **Candidate** | A change item not yet released, waiting in or taken from its product's candidates group. |
| **Change set** | The change items one release takes, held in its change-set group and its `PRM`. |
| **Change mark** | An inline mark recording an old and a new text or value and naming the change items it serves; removed at the round's end. |
| **Heading change id** | A change item named in a section heading's `changes="…"`, kept for the whole release and stripped at the next base. |
| **Round report** | The change report of one review round: every changed section original and marked, with the round's commits. |
| **Release report** | The release change report: the round reports, the base-to-release report and the part for the generated artefacts. |
| **Provider kind** | One of the five kinds of product a release depends on, from internal TomSpecs to external product. |
| **Dependency change** | A change a release needs from a provider, written in its `PRM` as an embedded todo with its interface and deadlines. |
| **Flow** | The facet of a process definition that gives its states, transitions and end mapping, for a process whose state lives in a todo. |
| **Take-in** | The three-way merge of another line's released folder into a release in work, up to the end of its Phase 3. |
| **Replay** | Running another release's change items again as a new patch release, once the release in work is past Phase 3. |
| **Synchronization point** | A position before Phase 4 or before the release at which two products' copies of a shared section must agree. |
| **Reference todo** | An entry in one quest's todo file that points to a todo recorded in another quest, so both quests see and run the one record. |
| **Release todo** | The group todo of a release, holding the release's process and its release phase todos, which hold the work of every quest involved. |
| **Release phase todo** | A member of a release todo, one per release phase that needs work, holding that phase's groups and todos of every quest involved. |
| **Lane** | A run of a quest's prompt queue: a queue with its settings, sessions and role, carrying the queue items of the processes that name it; it has no position of its own. |
| **Process entry** | An item of a todo's `processes` list: one process on that todo with its position, stack, variables and lane, or a state-only process's status and history. |
| **Focus process** | The todo process the PROCESS view shows: the one of the window's lane that is running or next, or the one picked and pinned. |
| **Release view** | What a release's documents say for that release, with the items of features it does not deliver marked or left out (`tomspecs :spec-release-view`). |
| **Release map** | The page that shows the releases in work of every quest of a workspace and the dependencies, synchronization points and placements between them. |
| **Section history** | One section's changes through a release, generated from the round reports: the section at the base with every change marked, then round by round. |
| **Impact set** | The sections, CodeSpecs and IR areas, tests and code units a release's change set affects or relies on, written in Phase 0 and accepted before gate G0. |
| **Work type** | The process that runs a group todo when it is queued, set on the group or by the run that queues it. |
