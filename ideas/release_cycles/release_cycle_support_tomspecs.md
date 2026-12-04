# Release cycle support in TomSpecs: the gaps

What the SOM, DocSpecs, the todo model, the tooling and the processes lack for
the way of working in
[release_cycles_and_dependencies.md](release_cycles_and_dependencies.md) (the
*working model* below), and how the VS Code extension's collaboration plan
fits with it.

**How to read a gap.** Each gap has an id for discussion (`RC-S*` the SOM,
`RC-D*` DocSpecs and the todo model, `RC-T*` tooling, `RC-P*` processes) and
five parts:

- **The problem**: what goes wrong without it, in plain words;
- **Example**: one concrete case, mostly from Tom UAM (`tom_uam`);
- **Today**: what exists and where;
- **To build**: what closes the gap;
- **Used by**: which part of the working model needs it.

Nothing is filed as a todo yet. § 7 maps the gaps onto existing todos, § 8
proposes an order.

## 1. What exists today

**Merging specifications.** There is no merge of two versions of a
specification. Three merges exist, each for another problem:

| Merge | What it merges | Why it is not a version merge |
| --- | --- | --- |
| The merge back of a stripped rendition (`SpecStripMerge`, SOM §11.10) | A reader's edits of a readable copy back into its document. | The second side is a stripped copy of the same document, never a second edited version. |
| The team review merge (`tomAi_specMergeReviews`) | N reviewed copies of one base into the team notation, with conflict blocks `X-<n>` decided by `tomAi_specDecideConflicts`. | A copy whose structure differs from the base (a list item added) is refused. It is the closest building block (RC-T2). |
| The document-set operations (`:spec-sync-report`, `:spec-backfill`, `:spec-prefill`, …) | The Blueprint and the Phase 3 documents of one version, kept level. | They align documents of one version; they never compare versions. |

Specification files get git's plain line merge.

**Changes and releases.** A change runs the small change process or the full
change mode on its own branch and ends with a tested pull request; one change
at a time per quest. Grouping pull requests into a release is the process
`change_release`, not designed yet. In the working model, the unit of a
release is a change set, not a set of pull requests (RC-P1).

**Release planning in the model.** The Blueprint holds a full stage plan
(stages, sub-stages, a feature register with target and fallback stage,
feature dependencies, a deferred list, out-of-scope items), and the delivery
roadmap repeats it. There is no release entity, no change set, no provider
kind, no contract or negotiation state, and the links from features to what
they wait on are free text.

**Dependencies on other quests.** The `phaseoq<phase>*` todos, collected in
our quest and filed into the target quest at a gate; outside the
specification.

**Tests and defects.** Phase 5 derives the test suite from the CodeSpecs and
the Phase 3 specification and maps every test to its CodeSpec element and
source requirement. Places that state testable expectations exist for some
items: a functional requirement's acceptance criteria (`ACE`, Given / When /
Then) and test cases (`RQTSC`, test data and expected result), the information
model's rule examples (`RULEXM`, the only true examples list), an interaction
scenario's validation (`SCVA`) and an interface's test scenarios (`INTESC`).
`QAP` holds quality goals, the test strategy and the acceptance plan; its
defect management is policy text, with no defect entries. The issue workflow
writes its test into the code and its close record into
`_ai/quality/evidence/issues/<id>_closed.yaml`.

**Todos.** The todo model has a fixed core status set (`not-started`,
`in-progress`, `blocked`, `decision-needed`, `completed`, `cancelled`,
`group`, …), a `body` with a MIME `body_type`, group todos whose members may
live in other quests, and `on_done`, which acts when a todo is completed
(unblock, notify, a prompt). No workspace tool writes a body yet, and there
are no workflows beyond the core status.

## 2. The SOM

### RC-S1 The document `PRM`: project and release management

![The specification and one PRM per release](images/documents.svg)

**The problem.** The release plan has no home. Part of it sits in the
Blueprint (stages, the feature register's delivery status), part in todos,
part nowhere. A document that changes with every release mixed into one that
should stay stable makes both hard to read and to review.

**Example.** Tom UAM 1.1 takes the stage "tenant self-service" and two
requests from tom_core. Today nothing in the specification says that 1.1 is
a release, which items it contains, or what it waits on.

**Today.** Stages, a feature register with target and fallback stage and
delivery status, a deferred list, all in `SBP` and its delivery roadmap; no
release.

**To build.** A new document root `PRM`, one file per release (emergency,
patch, minor or major), loaded into one model with `SBP`. Its parts:

- **the release**: version, kind, line, status (planned, in work, released,
  withdrawn), dates, its base (the release it starts from), the releases of
  other lines it took in or replays, its git tag;
- **the change set**: the change items (RC-S2);
- **the dependencies**: the providers (RC-S3) and the dependency changes
  (RC-S4);
- **the synchronization points** with internal TomSpecs projects (RC-S6);
- **the delivery record**: what the release delivered.

References from a `PRM` into `SBP` resolve and are checked; they are never one
file. `SBP` keeps the system's scope: features, the stage plan (adapted by
every minor that takes a stage) and the deferred list. Release-specific
content now in `SBP` (the stage overview's baseline form, `featureScope`'s
release text, the feature's delivery status) moves to the `PRM`.

**Used by.** Everything in the working model; it is the base.

### RC-S2 Change items and their trace into the specification

**The problem.** Without change items, a release cannot say what it contains,
a section cannot say why it changed, and a reviewer cannot check that a patch
contains only what a patch may.

**Example.** Patch 1.0.3 holds a defect (F) and a limit change (D). The limit
change touches the requirement `FRE-REQU-012` and the screen `SCREN-007`; a
reader of `FRE-REQU-012` should see "changed in 1.0.3 for item P3-2", and a
check should refuse a category B item in a patch.

**Today.** Revision entries (`RVENT`) carry a `changeId` per document revision,
not per section. No change item, no category.

**To build.**

- a **change item** entry in the `PRM`: id, category (A requests from other
  projects, B internal, C planned or deferred feature, D fix or minimal
  change, E core idea of a major, F defect), source (todo, issue, feature id),
  links to the `SBP` features, requirements and stages it concerns, status
  (proposed, taken, specified, realized, delivered, dropped); for a category F
  item its root cause, escape note and red-green evidence (RC-T10); for a
  replay, the items it replays;
- a **section-level trace**: the change items a section was changed for, in
  the current major (RC-S9 resets it). Stored like the generation units, as a
  heading key (`changes="…"`, SOM §11.2's key-value region), or derived from
  the marked changes of each run;
- **checks**: a release's categories fit its kind (working model § 2.2); a
  category C item names a feature that is not blocked; every changed section
  names at least one change item.

**Used by.** Planning, traceability, delivered, the gate checks.

### RC-S3 Provider kinds

**The problem.** The specification cannot tell how far a dependency can be
trusted. A dependency on tom_core (internal, TomSpecs) and on a payment
product (external, no influence) look alike today.

**Example.** Tom UAM's tenant key service depends on tom_secrets_manager
(internal) and its invoice export on the billing system of another division
(external, influenceable): the first can be planned on the quest's release,
the second only on an agreement.

**Today.** The dependency register entry (`DEPRE`) has a type (System, Team,
Vendor, Deliverable, Framework); external interfaces (`EIE`) have owner, vendor
and contract fields; components (`CMPNT`) have vendor, support model and
licence.

**To build.** A provider entry in the `PRM`: its kind (`internalTomSpecs`,
`internalOther`, `openSource`, `externalInfluenceable`, `externalProduct`);
the quest, the repository (and our fork) or the organization; for an internal
TomSpecs project, where its specification is; the flow definition its
dependency todos run through (RC-D2).

**Used by.** Generation and back-sync (RC-T5), the rules per kind (working
model § 5.4).

### RC-S4 Dependency changes, embedded as todos

![Dependency changes: tracked twice, kept in step](images/dependency_sync.svg)

**The problem.** What we need from other projects is outside the
specification, so nothing checks it against the specification: a feature can
be taken into a release while the change it needs has not even been asked for,
and an interface can change on the other side without our specification
noticing.

**Example.** Tom UAM 1.1 needs tom_core to pool connections per tenant data
source (today the todo `phaseoqthree1_akio-tenant-pool-management` in our own
quest). As a dependency change, it is in the `PRM` of 1.1, names the
integration specification's interface section it concerns, is generated as a
change todo into tom_core's quest, and the feature that needs it cannot be
taken into 1.1 until tom_core's todo is available.

**Today.** Free text in the feature register (`FEDEIN.externalDependencies`,
`FSMD.blockedByExternalDependency`), the stage dependencies (`STDE`) and the
deferred list (`DFSCP.dependencies`); the `phaseoq*` todos outside the
specification.

**To build.** The dependency changes of a release in its `PRM`, **as todos in
the todo model's own format**, in an embedded YAML section (RC-D1) checked
against the todo schema, with the extra fields the specification needs on each
(in the todo's `scope`, or in fields the embedding adds):

- the provider (RC-S3) and the interface section it concerns (a reference
  into the integration specification);
- the release of ours that needs it, and the features and stages that wait on
  it (references, replacing the free text);
- the form by provider kind: change todo, negotiation todo, fork change with
  its upstream pull request todo, or product constraint with an optional
  request and a watch todo;
- the todo ids it was generated into, and their flow states (RC-D2).

**Checks**: every interface we use has a provider and a dependency change or
an existing capability; every feature taken into a release has its dependency
changes at least available; every dependency change is needed by a feature
or a release.

**What is not tracked here.** The history of each dependency change (every
state it went through) is not kept in the `PRM`: the todo system and git hold
it. The `PRM` holds the current state; a done dependency change stays in the
`PRM` of the release that needed it and is not carried into later `PRM`s.

**Used by.** Planning (takeable features), the dependency update (RC-P4).

### RC-S5 Typed deferred and planned features

**The problem.** Whether a deferred feature may be taken is judged by reading
free text. The planning step cannot list what became takeable.

**Example.** The deferred feature "OIDC authorization server" waits on
tom_core; the text says so, but nothing connects it to the dependency change,
so when tom_core delivers, nobody is told.

**Today.** The deferred list (`DFSCP`) and the feature's earliest possible
stage are free text; the target stage is a reference.

**To build.** References from deferred and planned features to the dependency
changes they wait on (RC-S4), so "no longer blocked" is computed.

**Used by.** Release planning (category C).

### RC-S6 Synchronized sections across projects

**The problem.** Two TomSpecs projects that share an interface each hold it in
their specification. Nothing keeps the two equal, so they drift.

**Example.** Tom UAM and tom_secrets_manager share the tenant key service
interface (wrap, unwrap, rotate, revoke). If tom_secrets_manager adds a
parameter in its specification, Tom UAM's must change too, and both must
agree before either generates code.

**Today.** `@SyncedWith` and the other links work between the documents of one
project only.

**To build.** A cross-project link: a section of our integration
specification declared shared with a section of the other project's
specification (the other project and its section path); a check that both hold
the same values (RC-T6); synchronization points in the `PRM` naming the shared
sections and the process positions both projects must reach (before Phase 4;
at the latest before a release).

**Used by.** Internal TomSpecs providers (working model § 5.4).

### RC-S7 The interface extract

**The problem.** A dependency todo must carry the interface it is about, in a
form the other side can read and change, and we can compare when it comes
back.

**Example.** The negotiation todo to the billing division carries interface
I-9 "tenant invoices"; the division sends it back with a field renamed; we
must see exactly that difference.

**Today.** Nothing; a todo has a `body` with `body_type`, unused.

**To build.** A `body_type` for a SOM subtree: the interface section and what
it references, as YAML of the document format (for example
`application/vnd.tom.tomspecs.fragment+yaml`), with a readable rendition for
people; readable by every SOM runtime and comparable with the section it came
from (RC-T1).

**Used by.** Generation and back-sync (RC-T5), negotiation.

### RC-S8 Testable detail where every item is specified

![A defect is closed through the specification](images/defect.svg)

**The problem.** A defect is closed by clarifying the requirement or section
it violated, with an acceptance criterion, an example or a test case, so that
Phase 5 derives the regression test from it (working model § 2.6). That needs
a place for such detail on every kind of item tests are derived from. Several
kinds have none.

**Example.** A defect: deleting a tenant that still has active sessions
returns 500 instead of the error `TENANT_IN_USE`. The violated items are the
service operation "delete tenant" and the error code. Neither can say today
under which condition the error is raised, so the clarification has nowhere
to go.

**Today.** Where testable detail exists, and where it does not:

| Item | Has | Lacks |
| --- | --- | --- |
| Functional requirement (`FRE`) | acceptance criteria (`ACE`: Given / When / Then, verification method, test type); test cases (`RQTSC`: data, expected result, category); fit criterion | examples as such; a link from a criterion to the defect that added it |
| Technical, security, organizational requirement (`TERQ`, `SECRQ`, `ORRQ`) | acceptance criteria (`ACE`) | test cases |
| Business rule of the information model (`BIRU`) | rule examples (`RULEXM`: input, expected outcome, positive / negative / edge / boundary) | — |
| Interaction scenario (`SCNRY`) | validation (`SCVA`: acceptance criteria, test scenarios, sample data) as text | structured examples |
| Use case (`INEN`) | extensions with condition and outcome | acceptance criteria, examples |
| Service operation (`SVOPE`) | purpose, error codes, request and response members | preconditions, postconditions, examples |
| Error code (`ERCEN`) | code, category, severity | the condition that raises it |
| Screen (`SCREN`) | validation rules, example values (help text) | acceptance criteria |
| Security model (roles, permissions) | permissions with conditions | expected outcomes, examples |
| Interface (`EIE`) | test scenarios (`INTESC`: steps, expected result) | — |

**To build.**

- **one examples-and-criteria facet**, the same on every kind of item tests
  are derived from: acceptance criteria (Given / When / Then) and examples
  (input, expected outcome, kind: positive, negative, edge, boundary, error),
  reusing the shapes of `ACE` and `RULEXM`; added where the table shows a
  gap (service operations, error codes, use cases, screens, the security
  model, non-functional requirements' test cases);
- on each criterion or example, the **change item** that added it (empty for
  the original specification), so a reader sees which clarifications came
  from defects;
- the **derivation rule**: Phase 5 derives at least one test from every
  criterion and example, mapped to it, so a clarification always produces its
  test;
- `QAP`'s defect management keeps its policy; no defect register is needed
  there, since defects are change items in the `PRM`.

**Used by.** Defects (category F), the emergency process (E3), test derivation.

### RC-S9 The history reset at a major

![History is reset at each major release](images/history.svg)

**The problem.** Revision entries and section traces grow with every release;
over several majors the documents fill with history nobody reads.

**Example.** After major 2 with twenty releases, every requirement could carry
twenty trace entries. Major 3 needs none of them to be understood.

**Today.** Revision entries accumulate without end; there is no baseline
entry.

**To build.** A **baseline entry** in the document header's revision history
(the release a major starts from, its tag, the reference to the previous
major's delivery ledger), and the rule that a major starts with the baseline
entry only: revision entries and section traces of the previous major are
dropped, state is carried over (open dependency changes, deferred features,
stages not yet delivered). The reset tool is RC-T11.

**Used by.** The start of every major.

Every SOM change goes through the model rules: it carries into all nine
languages through the generator, with a version bump, and needs the user's
consent before it is made.

## 3. DocSpecs and the todo model

### RC-D1 Embedded YAML sections in DocSpecs

**The problem.** A specification should be able to hold structured data whose
format is defined elsewhere (todos in the todo model's format, later perhaps a
flow definition or a test fixture) and have it checked, without the SOM
re-modelling that format field by field.

**Example.** The dependency changes of Tom UAM 1.1 are three todos; the `PRM`
holds them as a YAML list in the todo model's format, and the document checks
fail when one lacks its required `title`.

**Today.** DocSpecs knows section types with text, forms and lists; fenced code
is text. The SOM has `@ContentType` kinds (`description`, `form`,
`aggregation`, `mermaid`, `code-dart`), none for checked data.

**To build.**

- in **DocSpecs**: a section type "embedded YAML" whose schema entry names the
  **content type** (for example `application/vnd.tom.todo+yaml`) and the
  **schema** it is checked against (a JSON Schema id or path), plus optional
  hints (whether it is a list, the key of its items). The Markdown form is a
  fenced `yaml` block under the section's heading; the validator parses it and
  checks it against the schema;
- in the **SOM**: a content type `embedded` on a field, with the media type and
  the schema, so a model class can declare an embedded section; every SOM
  runtime reads and writes it as YAML text and validates it;
- the **todo embedding** as its first use (RC-S4).

**Used by.** Dependency changes; later any embedded format.

### RC-D2 Status flows on todos

![One todo, its core status, and the status flows it runs through](images/todo_flows.svg)

**The problem.** A dependency todo goes through workflows the fixed core
statuses cannot express: a negotiation, a provider's own process, our tracking
of a todo in another quest. Encoding them in tags or notes loses them for the
tools, and making a second todo per workflow creates duplicates to keep level.

**Example.** The negotiation todo DC-2 to the billing division is `drafted`,
then `sent`, then `in-negotiation`, then `agreed`. Meanwhile its core status
must say "work is going on", and when it is agreed, the feature that waits on
it becomes plannable.

**Today.** The core status set is fixed; `on_done` acts on completion only;
the collaboration plan's review rounds use tags.

**To build.** A todo field (named `status_flows`, see § 6) holding a list of
flows, each with:

- `name`: the flow's name, unique per todo, by owner (`negotiation`,
  `tracking@tom_uam`);
- `definition`: the flow definition (a file, e.g.
  `flows/negotiation.flow.yaml`) listing the allowed statuses, the
  transitions, the start status, the end statuses and what each end status
  makes of the core status (agreed → completed; refused → cancelled;
  modified → a review first);
- `status`: the current status in the flow;
- optionally `history`: when each status was entered (the flow's own trail,
  kept short).

Rules: while a flow runs, the core status is `in-progress`; a flow ending sets
the core status by its definition; a flow status change is an event (RC-D4);
the todo tools read, write and validate flows against their definitions; the
todo panel shows them.

**Used by.** Negotiation, tracking todos in other quests without duplicates,
the dependency update.

### RC-D3 Writing todo bodies

**The problem.** The todo model has a body, but no tool writes it, so a todo
cannot carry its interface.

**Example.** Generating DC-1 into tom_core's quest needs its body set to the
extract of interface I-7.

**Today.** `body` and `body_type` exist in the todo schema (todo model 4.0);
the todo tools ignore them.

**To build.** `tomAi_createQuestTodo`, `tomAi_updateQuestTodo` and
`tomAi_getQuestTodo` read and write `body` and `body_type`; the todo panel
shows a body by its type (a TomSpecs fragment through its readable rendition).

**Used by.** Generation and back-sync (RC-T5).

### RC-D4 Todo events beyond completion

**The problem.** The dependency update must react when a dependency todo
changes, not only when it is completed: a negotiation reaching `agreed`, a
provider adding a todo to the group, a todo becoming blocked.

**Example.** The billing division's answer moves DC-2 to `modified`; the
dependency update must run and propose the changed interface for review.

**Today.** `on_done` acts on completion (unblock, notify, a prompt); the
collaboration plan adds done notifications and event items.

**To build.** Events for a core status change, a flow status change and a
member added to a group, with the same kinds of action as `on_done` (notify,
queue a prompt) and a new action that runs the dependency update for the
`PRM` the todo came from. Raised by the todo tools, never scheduled.

**Used by.** The dependency update (RC-P4).

## 4. Tooling

### RC-T1 A semantic diff of specification versions

**The problem.** Nothing says what changed between two versions of a
specification in its own terms (sections, list items, fields); a line diff of
YAML is unreadable and misses moves.

**Example.** Between Tom UAM 1.0.2 and 1.1: "`FRE-REQU-012`: acceptance
criterion ACE-3 added; `SCREN-007`: field `limit` changed from 100 to 500;
list item `SVOPE-…-14` added".

**Today.** The change mode's accumulated copy marks changes value by value
against `git show <base>:<path>`.

**To build.** `spec_diff` in the SOM runtimes, a CLI and an MCP tool: sections,
list items and fields added, removed, moved, changed, by document path.

**Used by.** The merge, take-in, back-sync of interfaces, release notes,
history after the reset.

### RC-T2 A three-way merge of specifications

**The problem.** Taking a patch into a minor in work needs merging two edited
versions of the same specification against their common base; git's line
merge can produce invalid documents and does not see sections.

**Example.** Patch 1.0.3 changed `SCREN-007`'s limit; minor 1.1 in work added
a field to the same screen. The merge takes both; had both changed the limit,
a person decides.

**Today.** The team review merge reads N copies of one base and writes
conflict blocks, but refuses structural differences.

**To build.** `spec_merge(base, ours, theirs)`: by section id and list item id,
by form field, per content value with a three-way text merge; conflicts as
conflict blocks decided with `tomAi_specDecideConflicts`. The team review
merge's engine, extended to added, removed and moved list items, is the likely
base.

**Used by.** Take-in (RC-T3), the git merge driver (RC-T8).

### RC-T3 Take-in and replay

![Releases in work at the same time: take in or replay](images/lines.svg)

**The problem.** A release in work must receive the released results of
another line: merged in while it is still specifying, replayed afterwards.
Doing it by hand is error-prone, and the conflicts of meaning (no textual
conflict, but a changed assumption) are found only by luck.

**Example.** Minor 1.1 is in Phase 2 when patch 1.0.3 is released: the
take-in merges 1.0.3's specification into 1.1's and reports that 1.0.3 changed
`SCREN-007`, which 1.1's impact set also touches. Had 1.1 been in Phase 5, the
tool would have set up 1.0.3's change items as patch 1.1.1, to run after 1.1.

**Today.** Nothing.

**To build.** A take-in tool over RC-T2 for a release up to the end of its
Phase 3: merge, run the checks, compare the taken-in changes with the
release's impact set (RC-T4), and report the sections to re-evaluate and the
steps to repeat for them. Past Phase 3 it refuses and offers the **replay**:
the other release's change items (not its edits) set up as the change set of a
new patch release on the release in work, with its own `PRM`.

**Used by.** Releases in work at the same time; the emergency process (E5).

### RC-T4 The impact set as data

**The problem.** The take-in needs to know which sections a release changes and
which it relies on; `impact_evaluation.md` says so in prose.

**Example.** Minor 1.1's impact set: writes `SCREN-007`, `FRE-REQU-012`;
relies on `IFM` entity `Tenant`. A patch changing `Tenant` is an overlap even
though 1.1 never edits it.

**Today.** `impact_evaluation.md`, prose with tables.

**To build.** A machine-readable impact set per change set, written by Phase 0
(or S1) beside it: sections written, sections relied on, IR areas, tests and
code touched.

**Used by.** Take-in, the size check, overlap between parallel releases.

### RC-T5 Dependency todos: generation, back-sync and the double check

**The problem.** The double tracking (working model § 5.2) is only safe with
tools: generating the todos by hand, reading their states back by hand and
comparing by eye will drift within a release.

**Example.** The `PRM` of 1.1 holds DC-1 (tom_core), DC-2 (billing), DC-3
(lib-y). Generation writes the group todo "deps tom_uam 1.1" into tom_core's
quest with DC-1, its body the extract of I-7; tom_core adds DC-1b. Back-sync
writes DC-1b into the `PRM` as a proposed dependency change for review, and
the double check reports that the feature waiting on DC-1 is still blocked.

**Today.** Nothing; `tomAi_sendItemToQuest` delivers prompts, not todo groups.

**To build.**

- **generation** from the `PRM`: one group todo per provider project (per
  release of ours, or per synchronization point), in the provider's quest or,
  for an external provider, in ours; its members the change or negotiation
  todos with their interface extract in the body (RC-S7, RC-D3), their status
  flow (RC-D2) and a back reference to the dependency change; for forks, a
  user-action todo to file each pull request and a dated re-check todo; for
  products, an optional request todo and a watch todo;
- **back-sync**: read the groups (states, flow states, edits, added members,
  bodies); write planning status into the `PRM` directly; propose interface
  changes and added todos as marked changes in the `PRM` and the integration
  specification;
- **the double check**: dependency change without todo, todo without
  dependency change, states that disagree, a body that differs from the
  specification's section, added todos not in the `PRM`, a feature taken into
  the release whose dependency is not available. Run at every back-sync, at
  release planning and before every gate.

**Used by.** The dependency update (RC-P4), negotiation (RC-P6).

### RC-T6 The cross-project check

**The problem.** Synchronized sections between two TomSpecs projects need a
check that reads both specifications.

**Example.** At Tom UAM's entry into Phase 4, the check compares the tenant
key service interface in Tom UAM's and in tom_secrets_manager's
specifications and reports a parameter only one holds.

**Today.** Nothing.

**To build.** A check over the shared sections of RC-S6: equal, or the
differences with the side that changed them (RC-T1 on each side against the
last agreed version).

**Used by.** Synchronization points (RC-P5).

### RC-T7 Release views and traces

**The problem.** A reader of release 1.1's specification sees the features of
later stages too; and nobody can ask "what did change item P3-2 touch?".

**Example.** The readable specification of 1.1, with the features planned for
1.2 marked as planned; the trace of P3-2: `FRE-REQU-012` → IR area CE-VA →
`validation_rules.dart` → test `fre_requ_012_acc_3_test.dart` → release 1.0.3.

**Today.** Renditions show everything; the CodeSpecs back-links trace code to
sections.

**To build.** A rendition filtered by the `PRM` (features a release delivers,
later ones marked or left out); release notes from the change set and RC-T1;
trace queries from a change item to sections, IR areas, code, tests and
release.

**Used by.** Readers, release notes, reviews.

### RC-T8 A git merge driver

**The problem.** If two branches change a specification file, git merges it by
lines and can produce an invalid document.

**Example.** Two changes add list items at the end of the same list; git
interleaves their lines.

**Today.** No `.gitattributes` rule for `*.tomspecs.yaml`.

**To build.** A merge driver on RC-T2, registered in the application
repository's `.gitattributes`; renditions regenerated, never merged. Less
central in this model, where take-in merges, but it protects against line
merges.

**Used by.** Any git merge of specification files.

### RC-T9 Consolidation over the released `PRM`s

**The problem.** With one `PRM` per release, nothing answers what has been
delivered so far, or in which release.

**Example.** "Since 1.0: which of `SBP`'s features are delivered, in which
release, and which dependency changes are still open?"

**Today.** Nothing.

**To build.** A consolidation over every released `PRM` of a major (read from
the release tags): per feature, requirement, stage and change item the release
that delivered it; replays on several lines; what is planned and not
delivered; open dependency changes. A report, and an input to the checks (a
feature marked delivered that no released `PRM` delivered is a finding) and to
the reset at the next major (RC-T11).

**Used by.** Planning, the stage plan across lines (RC-P10), the history reset.

### RC-T10 Defect verification

**The problem.** Nothing proves that a defect's regression test failed before
the fix and passes after it, or that the clarification produced a test at all.

**Example.** Defect F3 on "delete tenant": the new acceptance criterion
"Given a tenant with active sessions, when it is deleted, then
`TENANT_IN_USE`" derives a test; the tool runs it on 1.0.2 (fails) and on
1.0.3 (passes) and records both.

**Today.** The issue workflow's close record.

**To build.**

- a **red-green run** of the tests derived from a change item's
  clarifications: on the release's base (must fail) and on the release (must
  pass), recorded as the item's evidence;
- a **derivation check**: every acceptance criterion and example has at least
  one derived test mapped to it;
- a **suite check** in every later release's regression run: every test mapped
  to a clarification still runs.

**Used by.** Defects, the emergency process, the release gate.

### RC-T11 The history reset

**The problem.** The reset at a major (RC-S9) must not lose the link between
the documents and their history, so it cannot be done by hand.

**Example.** At the start of major 3: the tool writes the baseline entry
"from 2.4.3", checks that the tag `2.4.3` holds the documents with their full
history and that the consolidation of major 2 exists, then removes major 2's
revision entries and section traces.

**Today.** Nothing.

**To build.** A tool run at the start of a major's Phase 0: the baseline entry,
the checks that what it drops is reachable at the tag, the drop, and the carry
over of open state.

**Used by.** The start of every major.

## 5. Processes

![The processes: what starts them, what runs on its own](images/processes.svg)

### RC-P1 The release run

![A release is one change set, run through the process once](images/release_run.svg)

**The problem.** The process today ends each change with a pull request and
leaves releasing to a process not yet designed (`change_release`), which was
meant to group pull requests. That gives no consolidated specification per
release.

**Example.** Minor 1.1 with eight change items runs once through the full
change mode, produces one IR change, one generation, one test derivation and
one implementation, and is released with its delivery record.

**Today.** The change mode and the small change process, one change at a time;
`tom_spec_change12` (design `change_release`, not started).

**To build.** The release as the unit:

- a **planning** step that builds the change set in the `PRM` from the
  categories the release kind accepts, checks that category C features are no
  longer blocked, takes the user's choice and runs the size check;
- the specification run over the whole change set, every changed section
  traced to its change items;
- **one cumulative** IR change, generation, test derivation and
  implementation, one acceptance, one release with its tag and delivery record;
- the gate checks for category F items (RC-S2, RC-T10).

`tom_spec_change12`'s scope changes accordingly: from grouping pull requests to
running a change set.

**Used by.** Patch, minor and major releases.

### RC-P2 The take-in step

**The problem.** No process position lets a release in work receive another
line's release.

**Example.** When 1.0.3 is tagged, the run of 1.1 (in Phase 2) gets a take-in
offered; the run of 3.0 (in Phase 3) too.

**Today.** Nothing.

**To build.** A take-in step reachable from every step up to the end of
Phase 3 of a release in work (RC-T3), with the rule which earlier steps are
repeated for the overlapping sections; past Phase 3, the replay as a new patch
release after the release in work. One of the two is offered when a release of
an earlier line is tagged.

**Used by.** Releases in work at the same time.

### RC-P3 Parallel releases

**The problem.** One change at a time per quest makes a patch impossible while
a minor runs.

**Example.** 1.1 is in Phase 3; an emergency 1.0.4 must run now.

**Today.** One change at a time per quest; `tom_spec_change10` (parallel
changes, not started).

**To build.** One release in work per line, plus an emergency at any time;
each run knowing its line, its base and its `PRM`.

**Used by.** Every overlap.

### RC-P4 The dependency update

**The problem.** The double tracking needs a process that runs whenever the
other side moves, decides what may be applied directly and asks a person for
the rest.

**Example.** tom_core marks DC-1 completed and released in its 4.2.0: the
dependency update runs, sets DC-1 to available in the `PRM` of 1.1, and the
feature waiting on it becomes takeable for the next planning.

**Today.** The `phaseoq*` post-pass re-checks other quests' todos at a gate, by
hand.

**To build.** A process (or a step reused by planning, gates and the
implementation process), started by the events of RC-D4, by release planning
and before every gate: back-sync and the double check (RC-T5), planning status
written automatically, interface changes and added todos proposed for review,
the checks run again.

**What runs automatically, and why only that.** Reading back, comparing,
updating planning status (a dependency change's state, a feature becoming
takeable, a stage's readiness, dates) and running checks change no statement
of the specification about the system; anything that does (an interface, a
requirement) needs a person.

**Used by.** Every provider kind.

### RC-P5 Synchronization points between TomSpecs projects

**The problem.** Two TomSpecs projects that share an interface must not
generate code against different versions of it.

**Example.** Tom UAM reaches its entry into Phase 4; the sync point checks
the shared sections with tom_secrets_manager and waits until they agree.

**Today.** No process position waits for another project.

**To build.** Synchronization points in the `tom_specs` process before Phase 4
and before a release; the check of RC-T6; a difference becomes a change item
in both projects' change sets.

**Used by.** Internal TomSpecs providers.

### RC-P6 Negotiation, forks and products

**The problem.** Each kind of provider needs its own handling, and only the
internal ones fit a todo workflow without help.

**Example.** The billing division gets DC-2 as a negotiation todo; a person
sends it, records the answers, and moves its negotiation flow until agreed.

**Today.** For forks, the rule that a pull request is never opened against a
repository we forked from; nothing for external providers.

**To build.** The negotiation flow definition and its use as user-action
todos carrying their interface bodies, with the agreed result written back;
the fork's pull request todos (user action) and dated re-checks; a product's
watch todo, a new product release becoming a change item.

**Used by.** External and open-source providers.

### RC-P7 Issue intake into change items

**The problem.** Issues do not reach release planning as change items.

**Example.** An issue about a wrong limit becomes a category D item; an issue
about a crash becomes a category F item with its violated requirement.

**Today.** The issue workflow tells a defect from a specification defect; no
step makes change items.

**To build.** Triage that makes each issue a change item with its source and
category (F with its root cause, D, or B); the issue's test step writes the
regression test derived from the clarification; its close record becomes the
item's evidence.

**Used by.** Planning, defects, emergencies.

### RC-P8 Retiring the `phaseoq*` mechanism

**The problem.** The `phaseoq*` todos are outside the specification and the
model replaces them.

**Example.** Tom UAM's 49 `phaseoq*` todos (most for tom_core, others for
tom_deploy, tom_secrets_manager, vscode_extension, tom_specs).

**Today.** The root guideline `tom_specs_phases_and_todos.md` defines them.

**To build.** Once RC-S4 and RC-T5 exist: the `phaseoq*` todos become
dependency changes in Tom UAM's `PRM`, generated as group todos into the
provider quests; the guideline describes the new mechanism.

**Used by.** Tom UAM first.

### RC-P9 Defects closed through the specification

**The problem.** A defect is closed when its code fix and test pass; nothing
requires the clarification, the escape note or closing the same gap elsewhere.

**Example.** The "delete tenant" defect is closed only when the acceptance
criterion is in the specification, its derived test is red-green, and the
escape note found that "delete role" has the same gap, now clarified too.

**Today.** The issue workflow.

**To build.** The conditions of the working model's § 2.6 (a) as a step of the
release run and the emergency process and a criterion of their gates; the
escape notes reviewed with the test planning; an F4 root cause taken to a
change of `QAP`'s test strategy and the derivation of the new tests across the
system.

**Used by.** Every release with category F items.

### RC-P10 The stage plan across lines

**The problem.** A stage planned by major 2 must not be delivered twice (as a
minor of 2.x and in 3.0), nor fall between them.

**Example.** At the start of major 3: stage "reporting" was planned as 2.5;
the planning decides it moves into 3.0, so 2.x's planning no longer offers it.

**Today.** Nothing.

**To build.** At the start of a major: the stages of the previous major the
production line will not deliver (from RC-T9), each taken over, moved or
dropped with its reason; the production line's planning then no longer offers
the taken-over stages.

**Used by.** Every major.

### RC-P11 The emergency process

![The emergency release](images/emergency.svg)

**The problem.** An emergency cannot wait for a collected change set or a full
specification run, but it must not leave the specification behind or let a
later release bring the defect back.

**Example.** Tenant data leaks through a cache key collision in production
1.0.2: the fix runs from the tag, is released as 1.0.3, the clarification of
the cache key requirement follows within the deadline, and 1.0.3 is taken into
1.1 (in Phase 2) and replayed into 3.0's line if it is past Phase 3.

**Today.** Nothing between a small change and the issue workflow.

**To build.** The process E1 Contain → E2 Fix → E3 Specify → E4 Release (gate
GE) → E5 Propagate (working model § 3), with E3 allowed to finish after E4
within a deadline and blocking the next release of any line until done.

**Used by.** Emergency releases.

## 6. Consolidation with the VS Code collaboration plan

![Every change has one owning project](images/ownership.svg)

The VS Code extension's plan `collab_execution` (vscode_extension, ideas
`collab_execution/`, filed as the `*_cex_alas` todo groups, nothing built yet)
merges two earlier ideas (`collab_and_features`, `process_execution`). It
builds features across quests, coordinating runs and roles, queued processes,
leases, reviews and an issue flow. The two sets of changes are mostly
complementary; where they differ is **who owns a change**.

### 6.1 Ownership: one owning project, never a coordination quest

The collaboration plan runs a feature from one coordination quest
(`agent_coordination`, the coordination feature todo, the feature master):
it creates the groups in every involved quest, re-plans them, and treats a
change by hand in a quest as an exception that pauses the feature. That works
for one developer who is every team at once. It does not work for a group of
teams:

- **every issue and every feature is owned by one project**: the project whose
  tracker it arrived in, or which the triage assigns it to. Its owner decides
  about it and is answerable for it;
- **from the owning project, it enters every involved project as that
  project's input**: a dependency change (working model § 5) that the involved
  project takes into its own planning and runs through its own process, at its
  own pace, with its own reviews. The owning project neither plans nor edits
  the involved project's work; it tracks it (status flows, back-sync) and
  re-plans its own side when the answer comes back;
- **an involved project may answer with more**: it adds todos to the group,
  modifies the interface, or refuses; the owning project takes that in
  through its dependency update;
- **a coordination quest is a view, not an owner**: it may show every
  feature's state across the projects (useful in a one-developer setup, and as
  a dashboard in a group), but it does not plan, create or change another
  project's todos. In a one-developer setup it may still drive the work, as a
  convenience the same mechanisms allow: the user acts as every project's
  owner in turn.

This matches the release model: our `PRM` owns our side of a dependency; the
group todo in the provider's quest is the provider's, run through the
provider's process; nothing else edits it.

### 6.2 What the two have in common, and who carries what

| Release model | Collaboration plan | Consolidated |
| --- | --- | --- |
| An issue or feature owned by one project, entering the involved projects as their input | A feature run from the coordination quest across every quest; the feature master creates and re-plans the groups | **The owning project's feature** creates a dependency group in each involved quest, as that quest's input; the coordination quest shows the state and does not own it |
| One group todo per provider project | Features: groups of groups in phases, a quest feature todo in every quest, a coordination feature todo | A dependency group is **a quest feature todo owned by the involved quest**; the owning project's feature references it, and the feature's phases are the owner's plan, not the involved quest's |
| The `PRM` as the source of truth for our side of a dependency | The feature tools own `feature_id`, `phases`, …; a change by hand pauses the feature and asks the user | The involved quest **may** change its group: that is its work, not a hand change; the owner's dependency update takes it in. Only fields the owner writes (the back reference, our tracking flow) stay the owner's |
| Back-sync of states, edits, added todos | Phase hold and coordination read the other quests' todo files in place; no back-sync | The dependency update reads the same way and writes the owner's `PRM`; added members are proposed, not applied |
| Status flows (`status_flows`) | "Flow setting" = how work is run (todo, queued prompt, chat prompt); review and rework rounds as tags | Different things; the todo field is named **`status_flows`** to keep the flow setting's name; review rounds can become a status flow later |
| Events beyond completion | `on_done` (unblock, notify, instructions, `finished_prompt`), done notifications, event items, heartbeats | Status and flow-status events are **added to the same event machinery**; the dependency update is a new action |
| Synchronization points | Phases with a phase hold; Notify / Wait | A synchronization point is a **phase hold across projects**, each side holding its own run, reusing Notify / Wait |
| Emergency, release run, take-in | Merge todos per repository per phase (role `release_engineer`); revisioning modes; leases | Kept as they are for code; each project's release run uses them for its implementation phase |
| Interface extract in the body | Nothing (no `body` use) | New, in the todo model release (RC-D3) |
| Issue intake into change items | Issue flow from incoming to verified; **Accept** copies the issue into the global repository; reporter confirmation; correlation ids | The issue stays **in the owning project's tracker**; triage creates the owner's change item (RC-P7) and, where other projects are involved, their dependency changes; the correlation ids link them. A global repository is an index, not the issue's home |
| Provider kinds | All parties are internal quests; external people only as issue reporters | External providers are new; they are involved projects that cannot run our tooling, handled by negotiation todos in the owner's quest |
| `TomSpecs` specified components are changed through the specification process (rule from `collab_and_features`) | Not carried into `collab_execution` | **Restored**: a feature that changes a TomSpecs-specified component adds a change item to that component's own next release, through its own process |

### 6.3 What changes in the collaboration plan

1. **Ownership.** A feature belongs to one owning quest. The coordination
   quest and the feature master become a view and, in a one-developer setup,
   an optional driver; they do not own other quests' groups. The feature tools
   create a group in an involved quest as that quest's input (a dependency
   group), and a change the involved quest makes to it is its own work, taken
   in by the owner's dependency update, not a hand change that pauses the
   feature.
2. **The issue flow.** An accepted issue stays in the owning project; the
   global repository indexes it. Involved projects get dependency changes,
   not copies of the issue.
3. **The todo model release.** The plan fixes one `tom_todo_model` minor
   release, consumers first (`01a_cex1`), before any writer writes a new key.
   `status_flows`, the event kinds of RC-D4 and the use of `body` should go
   into that same release, before `01a_cex1` starts; otherwise a second
   consumer-first release is needed.
4. **The TomSpecs rule restored**, as above.
5. **Events**: the done-notification and event-item machinery gains status and
   flow-status changes and the dependency-update action.

### 6.4 What the collaboration plan keeps, unchanged

The consumer-first model release discipline; `phases` with the dependency rule
and the phase hold; Notify / Wait and the notification store; merge and
publish per phase; leases (including `named://`) and the revisioning modes;
review and rework rounds; the issue flow's stages, reporter confirmation and
reminders; done notifications, heartbeats and timer groups; event items,
urgent messages, "user only" decisions and `decidedBy`; manual mode (flow
`none`) for everything; `work_analysis`, `guidelines_text`, `scope.projects`,
and the correlation ids linking issues and features. The coordination
feature todo stays as the owner's overview of a feature across the projects.

### 6.5 Flexibility

Everything in the release model is optional per project: a project that does
not use `PRM`s keeps working with features and todos; a provider that is a
plain quest is handled by a dependency group without a status flow of its own;
manual mode stays available; and the one-developer setup may keep driving
every quest from one place, since that is the same mechanism with one person
as every owner.

## 7. Existing todos that cover part of this

| Todo | Covers |
| --- | --- |
| `tom_spec_change12_akqn-design-change-release-process` | RC-P1; its scope changes from grouping pull requests to running a change set |
| `tom_spec_change10_akip-parallel-changes` | RC-P3 and part of RC-P2 |
| `tom_spec_change13_akqp-accumulated-copy-against-git-ref` | part of RC-T1 |
| `tom_spec_change14_akqp-git-diff-markdown-rendering` | the readable diff of IR, CodeSpecs, tests and code |
| `tom_spec_change6_akin-codespecs-extract-comparison` | the CodeSpecs side of RC-T1 and RC-T3 |
| `tom_spec_change5a_alcw-impact-walk-documents-folder` | the impact walk RC-T4 builds on |
| vscode_extension `01a_cex_alas-foundations-todo-model` | the todo model release RC-D2 to RC-D4 should join (§ 6.2) |

## 8. A proposed order

1. **Decide** the open points of the working model (§ 7 there): the field
   name, the emergency deadline, the group per synchronization point.
2. **The todo model, with the collaboration plan's release** (RC-D2 to RC-D4),
   before `01a_cex1` starts: status flows, events, bodies.
3. **The model** (RC-S1 to RC-S9) and **embedded YAML** (RC-D1), in one model
   release, with the user's consent as every model change.
4. **RC-T1, the semantic diff**, and **RC-T4, the impact set as data**.
5. **RC-P1, the release run**, redesigning `tom_spec_change12` around the
   change set, with RC-P7 (intake), RC-P9 and RC-T10 (defects), and RC-P11
   (emergency).
6. **RC-T2 and RC-T3, merge, take-in and replay**, with RC-P2 and RC-P3
   (`tom_spec_change10`).
7. **RC-T5 and RC-P4, dependency todos and the dependency update**, then
   RC-P6 (negotiation, forks, products) and RC-P8 (Tom UAM off `phaseoq*`).
8. **RC-S6, RC-T6, RC-P5, two TomSpecs projects in sync**; then RC-T9,
   RC-T11, RC-P10 (consolidation, reset, stage plan across lines), RC-T7 and
   RC-T8.
