# Release cycles and dependencies

How an application specified with the `tom_specs` process lives once it runs:
emergency, patch, minor and major releases in parallel, each with one
consolidated specification, and features that need changes in other projects
we control to very different degrees. This document states the working model:
how a release is planned and run, how defects are closed through the
specification, how releases in work take in each other's results, how the
changes we need from other projects are kept in the specification and tracked
in the todo system at the same time, and which processes this needs. What the
SOM, DocSpecs, the todo model, the tooling and the processes lack for it is the
companion document
[release_cycle_support_tomspecs.md](release_cycle_support_tomspecs.md).

## 1. The working model

### 1.1 Who we depend on

Every project our system depends on is one of five kinds. The kind decides how
we get a change, what we may assume about how the other side works, and how
the change is planned and tracked.

![Five kinds of provider](images/providers.svg)

| Kind | What it is | How we get a change | What we may assume about it |
| --- | --- | --- | --- |
| **Internal, TomSpecs** | A project in our reach (a quest, a team we talk to directly) that is itself specified with the `tom_specs` process. | We specify the change we need; both specifications hold the interface; both processes meet at synchronization points. | Everything: it has the same documents, the same process and the same checks as ours. |
| **Internal, other process** | A project in our reach run with a lighter process: an idea-to-todos run, or change todos worked one by one. | We hand it the change as todos in a group; it plans and reviews them and gives them back, possibly modified or with more todos. | That it adapts to what we need; not how it plans or specifies. |
| **Open source** | A project outside our organization whose code we may fork. | We fork it and adapt the fork. A person files our changes upstream as pull requests when they see fit. We may stay on the fork. | Only our fork. |
| **External, influenceable** | A project of another part of the company (another division) or of a partner. We can influence it, slowly, and only after an agreement with its owner. | We negotiate: we propose what we need; the owner decides what and when. | Nothing about its process or how it is specified. Only what the agreement says, once it is made. |
| **External product** | A product its maker maintains for many customers. We cannot influence it, or only over its long-term release cycle and with no commitment. | We do not. We may ask; we plan only on what its released versions do. | Nothing beyond its released versions and their documentation. |

An internal TomSpecs project is the strongest case: two specifications can be
kept consistent with each other by the same tooling that keeps one consistent.
An external product is the weakest: it is a fact we design around.

### 1.2 Two kinds of document: the specification and the release plans

![The specification and one PRM per release](images/documents.svg)

- **The specification**: the Solution Blueprint (`SBP`) and the Phase 3
  documents. It says what the system is. It is relatively stable, even across
  major releases: a release changes some sections and leaves most as they are.
  Its features, **stage plan** and deferred features describe the system's
  whole intended scope, released or not. The stage plan stays in `SBP`: every
  minor release adapts it, and a major release has its own.
- **Project and release management** (`PRM`), a new document with its own
  root. There is **one `PRM` per release**, in its own file. It says what that
  release does and when: its change set, the dependencies on other projects
  and the changes we need from them, their state and planning, and in the end
  what the release delivered. A `PRM` is updated all the time while its
  release is in work and never needs merging: each release has its own.

A release's `PRM` is parsed into one model with `SBP`, so the two are checked
together: the plan points to `SBP`'s features, stages and deferred features,
and the checks see whether what it points to exists and whether it may be
taken (a feature still blocked by a dependency may be planned for a later
release, not taken into the release in work).

Since every release has its own `PRM`, what has been delivered so far is spread
over many files. A **consolidation** over the released `PRM`s answers it: per
feature, requirement and change item, the release that delivered it, and what
is still open.

> ⬆️ **C-1** (al_the_bear, 2026-12-04T15:09+01:00): Well, what is open should also be in the specification itself. We can consider aligning the PRMs with the specification, to ensure consistency here, too.

### 1.3 A release is one change set, run once

![A release is one change set, run through the process once](images/release_run.svg)

A release is **one change set run through the specification process once**:

1. **Plan.** The change set is a list of **change items**, gathered in the
   release's `PRM` from the categories of § 2. The release kind decides which
   categories it accepts.
2. **Specify.** The `tom_specs` process (its full path, or its short path when
   the change set is small, § 7) changes the specification for the
   whole change set at once, with its consistency checks over the whole
   document set. Every changed section traces back to the change items that
   changed it.
3. **Realize, cumulatively.** One change of the CodeSpecs IR for the change
   set, one generation of the code, one derivation of the tests, one
   implementation, one acceptance, one release.

So the specification of a release is consolidated by construction: it is the
specification the process produced and checked, not a combination of
separately made pull requests. A pull request is how the release reaches the
main branch, not how a release is assembled.

### 1.4 Releases, lines and the stage plan

- **Lines.** The *production line* is the latest major with its patch, minor
  and emergency releases; while the next major is specified, it has its own
  line. A minor release in work and a patch release can overlap the same way,
  on one line.
- **One consolidated specification per release.** Every release has one
  complete, checked specification: the documents of record at its tag.
- **The stage plan across lines.** The major's stage plan says which stages
  the production line delivers as minor releases. When the next major starts,
  its own stage plan takes over the stages the production line will not
  deliver. Releases are timed so that this is known beforehand: a stage the
  next major takes over is not also delivered as a minor release of the
  production line. When the production line ends with planned stages still
  open, the next major's stage plan consolidates them: each is taken over,
  moved or dropped, with its reason.
- **Committed and speculative.** The release in work and its change set are
  committed; later releases and later stages are speculative: a provider
  slips, an agreement changes, a feature is dropped.

### 1.5 History is reset at each major release

![History is reset at each major release](images/history.svg)

The documents of record carry history: revision entries, the trace of each
section to the change items that changed it, dependency changes long done. If
it all stays, the documents grow with every release and never shrink, and the
part a reader needs (what the system is now) drowns in the part nobody reads
(how it got there).

So **a major release starts clean**. When the next major starts, its
documents keep the current state of every section and **one baseline entry**:
the release it starts from, that release's tag, and the delivery record of the
whole previous major (the consolidation's result). The revision entries and
section traces of the previous major are dropped from the documents.

Nothing is lost:

- **git** keeps every release's specification at its tag, and the semantic
  diff reads what changed between any two;
- the previous major's **`PRM`s** stay as files, archived with it, and the
  consolidation reads them;
- the **content** a release added stays where it belongs: a requirement
  clarified after a defect keeps its clarification, because it is
  specification, not history.

What is **state**, not history, is carried over: open dependency changes,
deferred features, stages not yet delivered, the section ids and their
meaning. Within a major, history grows release by release and is bounded by
the major's lifetime.

My opinion: this is right, with one condition. The reset must happen at a
defined step (the start of a major's Phase 0), done by a tool that writes the
baseline entry and checks that what it drops is reachable at the tag. A reset
by hand would lose the link between the documents and their history.


## 2. Change sets

### 2.1 Where change items come from

| Category | What it is | Typical source |
| --- | --- | --- |
| **A. Requests from other projects** | A change another project needs from us: a todo or change request filed to us. | An internal project's dependency todos, a partner's request. |
| **B. Internal changes** | Changes from inside the project not yet in the specification: what the team or the product owner wants. | The team, the product owner, a request from the issue pipeline that adds behaviour. |
| **C. Planned and deferred features** | Features the current major's specification already holds: deferred, or planned for a later stage. | `SBP`'s feature register, stage plan and deferred list. |
| **D. Fixes and minimal changes** | Specification defects and changes too small to name: a text, a limit, a validation. They must be really small; they may still touch an interface or add a small capability. | The issue pipeline. |
| **E. Core ideas of a new major** | The new release's intended outcome; can be far-reaching. Brings migration and backwards-compatibility planning with it. | The product owner. |
| **F. Defects** | The implementation does not do what the specification says (§ 2.6). | The issue pipeline, testing, operations. |

### 2.2 The four release kinds

| Release | A | B | C | D | E | F | Process |
| --- | --- | --- | --- | --- | --- | --- | --- |
| **Emergency** | — | — | — | urgent only | — | urgent only | the emergency path (§ 3) |
| **Patch** | only fix-sized | — | — | yes | — | yes | the short path |
| **Minor** | yes | yes | yes, if no longer blocked | yes | — | yes | the short path, or the full path by size |
| **Major** | yes | yes | yes | yes | yes | yes | the full path, with migration and compatibility planning |

An emergency release is a release kind of its own, because it runs through a
process of its own: it collects nothing, starts from the production tag, may
fix the code before the specification, and must close the gap everywhere
(§ 3).

### 2.3 Planning a change set

The planning step of each release (not of an emergency) builds its change set
in its `PRM`:

1. the candidates of the accepted categories: requests filed to us (A), the
   team's list (B), the features of `SBP` that are deferred or planned for a
   later stage and **no longer blocked** (C), the issue pipeline's fix-sized
   items (D), the core ideas (E), the open defects (F);
2. for C, the dependency check: a feature is takeable when every change it
   needs from another project is available by the release (§ 4). A blocked
   feature can be planned for a later release, not taken into this one;
3. the user's choice; each chosen item gets an id in the change set, its
   category, its source (the todo, issue or feature it came from) and its
   links to the `SBP` features, requirements and stages it concerns;
4. the size check, which proposes the short path or the full path (§ 7).

What is taken leaves its source: a deferred feature taken becomes a feature of
the release; a stage taken becomes the release's scope; a request taken is
answered with the release. What is not taken stays with its reason. A minor
release that takes a stage updates `SBP`'s stage plan as part of its change
set.

### 2.4 Traceability

Every change of the specification names the change items it serves, section
by section. From a change item one finds the sections it changed, the IR areas
and the code those sections generate (the CodeSpecs back-links), the derived
tests, and the release that delivered it. From a section one finds why it
changed in each release of the current major (§ 1.5).

### 2.5 When something is delivered

A change item is **delivered** when it is part of a released version (the
tag's specification and the release's `PRM` say so), its acceptance passed in
that release, every change it needs from another project is in production at
that project, it is enabled for its users (not behind a switch that is off),
and its documentation is updated. A stage is delivered when all its features
are delivered, moved or dropped.

### 2.6 Defects are closed through the specification

![A defect is closed through the specification](images/defect.svg)

A defect is behaviour of the implementation the specification does not allow.
The specification may say the right thing, but the defect still shows that it
did not hold: a test it implied was missing or wrong. And often the issue
shows that the requirement itself was not precise enough. So a defect is a
change item (category F) and it changes the specification: the requirement or
section it violated is **clarified**, and Phase 5 derives the regression test
from the clarification.

**Why the test belongs in the specification, as a clarification.** A test that
lives only in the code has two problems: the next derivation of tests from the
specification does not know it, so it can be lost or go stale when the
requirement changes; and nothing checks that it still tests what it was written
for. A test registered beside the specification (in the quality plan) would
keep it, but it would separate the test from the requirement it is about. A
clarification puts it where it belongs: the requirement says precisely what was
unclear, and the test follows from the requirement like every other test.

**What a clarification is.** Whatever states the behaviour precisely enough
for a test to be derived from it, in the place the item is specified:

- for a functional requirement, an **acceptance criterion** in Given / When /
  Then form (the requirement's acceptance criteria list), or an entry of its
  **test cases** (test data and expected result, with the category: boundary,
  error, negative);
- for a business rule of the information model, a **rule example** (input,
  expected outcome, and whether it is positive, negative, an edge case or a
  boundary): the model's only true examples list today;
- for an interaction scenario, its validation (acceptance criteria, test
  scenarios, sample data);
- for an interface, an interface test scenario (preconditions, steps,
  expected result).

The SOM already has these places for some kinds of item and lacks them for
others: technical, security and organizational requirements have acceptance
criteria but no test cases; service operations have no preconditions,
postconditions or examples; error codes do not say what raises them; screens
and the security model have no acceptance criteria. The companion document
(RC-S8) lists them; closing them is part of this model, since a defect in such
an item has nowhere to put its clarification.

**Why it escaped.** The root cause decides what the specification gets:

| Root cause | What happened | What the specification gets |
| --- | --- | --- |
| **F1 Test not derived** | The specification states the behaviour; no test was derived from it. | A clarification that makes the expectation explicit (an acceptance criterion or test case), so the derivation cannot miss it again. |
| **F2 Test wrong** | A test exists but asserts too little, or the wrong thing. | The clarification of what exactly is expected; the test is derived again. |
| **F3 Specification implicit** | The behaviour follows from the specification only by reading between the lines: a boundary, an error case, an order nobody wrote down. | The requirement itself made precise, and its acceptance criterion or example. |
| **F4 Test type missing** | The test strategy has no test of this kind at all: concurrency, locale, time zones, load, a browser. | A change of the test strategy in the quality acceptance plan (`QAP`), and the tests the new type derives across the system. |
| **F5 Provider behaves otherwise** | Another project or product does not behave as the interface specification says. | A dependency change (§ 4) or a corrected interface specification, and its interface test scenario. |

**(a) That it gets done.** A defect is finished when its change item in the
release's `PRM` has: its root cause; the clarification (or, for F4, the test
strategy change, for F5, the dependency change); the regression test derived
from it; and an **escape note**: why the derivation missed it, and every other
place where the same gap exists. **The gap is closed everywhere it exists, in
the same release**: a defect that showed a kind of gap is not fixed while the
same gap is open elsewhere. The release's gate checks every category F item
for these.

**(b) That it is verified.**

1. **Red, then green.** The derived regression test fails against the
   release's base (the defect reproduced) and passes on the release (the
   defect fixed). Both runs are recorded with the change item.
2. **The derivation holds it.** The test is mapped to the clarified
   requirement like every derived test; a later release's derivation keeps it
   as long as the clarification stands, and a release that changes the
   requirement changes the test with it.
3. **The suite keeps it.** The regression run of every later release runs it;
   a test mapped to a clarification that disappears from the suite is a
   finding.
4. **The escape notes are reviewed** with the release's test planning, so a
   pattern of escapes leads to better derivation rules, not only to more
   clarifications.

The issue workflow's own test step stays: its test is the regression test, its
triage gives the root cause. What changes is where the knowledge ends up: in
the requirement, through the change item, rather than only in the issue's close
record.

## 3. The emergency release

![The emergency release](images/emergency.svg)

An emergency is a defect (or a security hole, or a provider's failure) in
production that cannot wait for the next patch release. Its release is the
fourth kind, with its own short process:

1. **E1 Contain.** From the production tag: the items that cannot wait, no
   collection of others; root cause and impact; a workaround if there is one.
2. **E2 Fix.** The code fix and its regression test, red on the tag, green on
   the fix; the regression over the whole suite.
3. **E3 Specify.** The clarification of the violated requirement (§ 2.6), the
   escape note, and the gap closed everywhere it exists; the release's `PRM`
   and the trace.
4. **E4 Release.** Its gate (GE): the fix, the tests, the regression; the tag,
   the delivery record, the deployment with its rollback ready.
5. **E5 Propagate.** The release is carried into every open line (the minor in
   work, the major in work, the maintenance lines) by take-in or replay (§ 4).

**The specification may follow the fix.** In an emergency the code fix comes
first. When the urgency allows, E3 runs before E4; otherwise it finishes right
after E4, within a number of days the project sets and at the latest before
the next release of any line starts, whichever comes first. It is never
skipped: the next release of any line waits until it is done, so the
specification of every later release contains the clarification.

**How it differs from a patch release:** no change set is collected; it starts
from the production tag, not from a planned `PRM`; the fix may come before the
specification; it must close the gap everywhere; and it always propagates into
every open line, so no later release brings the defect back.

## 4. Releases in work at the same time

![Releases in work at the same time: take in or replay](images/lines.svg)

While a minor release is specified, a patch or emergency release of the same
line may be needed; while a major is specified, the production line goes on
releasing. The release in work receives the released result of the other line
in one of two ways, decided by how far it is.

**Take in, up to the end of Phase 3.** While the release in work is still
specifying:

1. **Merge in.** The released specification of the other line is merged into
   the release's working specification, three-way against the common base
   (the release both started from). Sections only one side changed merge on
   their own; sections both changed are a conflict a person decides.
2. **Recheck.** The consistency checks run over the merged document set.
3. **Re-evaluate the overlap.** Where the taken-in change touches sections in
   the release's own impact set, or sections the release's changes relied on,
   the release's own change items are re-evaluated there: a conflict of
   meaning shows no textual conflict, only the impact sets reveal it.
4. **Redo what it invalidates.** The steps already passed for the overlapping
   sections are repeated for them.
5. **Continue.** The taken-in change items are recorded in the release's `PRM`
   as delivered by the other release; the release in work goes on.

**Replay, once Phase 3 is passed.** From CodeSpecs on, a take-in would reopen
generated IR, code and tests. Instead, the other line's release is
**replayed** after the release in work is released: its change items (not its
edits) run again as a new patch release on the new release, with its own
`PRM`. The patch is then released twice, once on each line; its change items
trace to both.

Results flow forward only: from a patch or emergency into the minor in work,
from the production line into the major in work. A major's result reaches the
production line only as a change item planned there on purpose (category B or
C of a minor), never by merging the major back. Taking in each release of the
other line as it comes keeps the lines close; waiting makes every take-in
larger and pushes more of them past Phase 3, into replays.

## 5. Changes we need from other projects

### 5.1 They are part of the specification

The changes we need from other projects are part of our specification, not a
list beside it. The interface each needs is specified in our integration
specification; the change we need is a **dependency change** in the release's
`PRM`: its provider, the interface section it concerns, what is needed and why,
the release of ours that needs it, and its state. Only then can the
specification be checked as a whole: every interface we use has a provider
that delivers it, every feature taken into a release has its dependency
changes available, every dependency change is needed by something.

The dependency changes are written in the `PRM` **as todos in the todo model's
own format**, embedded as a section of YAML that the specification tooling
reads and checks against the todo schema. The same structure then lives in
the specification and in the todo system, and no translation stands between
them. Embedding YAML is a section type of its own in DocSpecs ("embedded
YAML", naming the type and the schema of its content), so the todo embedding is
one use of a general mechanism other embeddings can use later.

How the dependency change is worded depends on the provider:

- for an **internal** project, a **change todo** written in detail: what to
  build, against the interface section, done when;
- for an **external influenceable** project, a **negotiation todo**: what we
  would need, with an open outcome; the agreement, when reached, replaces it
  with what was agreed;
- for an **open-source** project, our change to our fork, plus a todo for the
  user to file the pull request upstream and a dated todo to re-check it;
- for an **external product**, no change: the product's released behaviour is
  a constraint of our specification. A request to its maker, if we make one,
  is recorded with no expectation, and a todo watches the product's releases.

Each dependency change says which release of ours needs it; a feature that
needs it is planned for that release. A dependency change that a release does
not finish moves to the `PRM` of the release that now needs it.

### 5.2 Tracked twice, kept in step

![Dependency changes: tracked twice, kept in step](images/dependency_sync.svg)

The dependency changes are tracked twice on purpose: in the `PRM`, where the
specification's checks see them, and in the todo system, where the providers
work on them. The second copy is not a convenience: it is how the work happens
outside our specification, and the double tracking with its checks is what
keeps it under control.

1. **Generate.** For every provider project, **one group todo per release of
   ours**, its phases the release's synchronization points, in the provider's
   quest or, for an external provider, in ours. Its members are the change or negotiation
   todos, each carrying the interface section it concerns, extracted into the
   todo's body: the todo is the whole message, and no separate document needs
   tracking.
2. **The provider works its own way.** An internal TomSpecs project runs the
   change through its own process; an internal project with another process
   plans and reviews the todos, may modify them and **adds todos to the group**
   when it finds that more is needed; an external provider negotiates.
3. **Back-sync.** The group's todos come back into the `PRM`: states, flow
   states (§ 5.3), edits, added todos, dates.
4. **Double check.** The `PRM` and the todo system are compared: a dependency
   change without its todo or a todo without its change; states that
   disagree; an interface in a todo's body that differs from the
   specification's section; todos the provider added and the `PRM` does not
   hold yet; a feature taken into the release whose dependency is not
   available.
5. **Update.** What only changes **planning status** is written automatically:
   a dependency change's state, a feature that becomes takeable, a stage's
   readiness, dates. What changes the **specification's details** (a changed
   interface, a todo the provider added) is written as marked changes for a
   person to decide; then the checks run again.

### 5.3 Status flows: one todo, several workflows

![One todo, its core status, and the status flows it runs through](images/todo_flows.svg)

A dependency todo runs through workflows the core todo statuses cannot express:
a negotiation (drafted, sent, in negotiation, agreed, modified, refused), a
provider's own process, our tracking of a todo that lives in another project's
quest. So the todo model gets **flows** (the field `flows`): besides the
fixed core status, a todo may run through additional named flows, each naming
its flow definition, the statuses the flow allows, and its current status in
that flow. (The VS Code collaboration plan's setting of the same name, how
work is run, becomes the *work type*.)

- While a flow runs, the core status is `in-progress`; when the flow ends,
  its definition says what the core status becomes (agreed → completed,
  refused → cancelled, modified → a review first).
- Flows are named per owner, so one todo can carry the provider's flow and our
  tracking flow at once: we track a todo in the provider's quest through our
  flow on it, **without a duplicate todo**.
- Every provider kind may have its own flow definition; an internal project
  without TomSpecs may need none of its own, but our tracking flow still runs
  on its todos.
- A flow status change is an event the dependency update reacts to (§ 6).

### 5.4 Per kind of provider

- **Internal, TomSpecs.** The interface is the same on both sides, so it is a
  **synchronized section** between the two specifications: the same section,
  held in both, kept equal by a check across the two projects. Both processes
  meet at **synchronization points**: the shared sections must agree before
  either project enters Phase 4, and at the latest before either releases a
  version that uses or changes the interface. A change of the interface is a
  change item in both projects' change sets, and both run it.
- **Internal, other process.** We emit the group todo with its change todos
  and their interface bodies. The project runs them its way and gives them
  back through the group: states, modifications, the todos it added.
- **Open source.** We fork, adapt the fork, and pin our specification to the
  fork. For each change we want upstream, a todo for the user to file the
  pull request when they see fit; a dated todo checks what upstream did. When
  upstream accepts, moving back to the upstream release is a change item of a
  later release; when it refuses, we keep the fork.
- **External, influenceable.** The negotiation is manual, run by a person
  through the negotiation flow: we send the negotiation todos with their
  interface bodies, record the answers, and move each to agreed, modified or
  refused. Until a change is agreed, the feature that needs it stays deferred
  or planned for later; what is agreed becomes the interface of our
  integration specification. No standard for negotiating an interface between
  organizations is in use here.
- **External product.** We specify against its released behaviour. A request
  to its maker is a todo with no expectation; a watch todo checks its
  releases, and a new release of the product that adds what we need is a
  change item for us.

### 5.5 What replaces the `phaseoq*` todos

Today the changes needed from other quests are `phaseoq<phase>*` todos in our
own quest, collected per phase and filed into the target quest at a gate, for
Tom UAM at the end of Phase 3. They are not part of the specification, so
nothing checks them against it, they do not carry the interface, and they
reach the provider late. In this model they become dependency changes in the
release's `PRM`, generated into the provider's quest **as soon as they are
known** (§ 5.7), with their interface in the body, tracked through flows and
synchronized back.

### 5.6 Every change has one owning project

![Every change has one owning project](images/ownership.svg)

Every issue, feature and change item is owned by **one project**: the project
whose tracker it arrived in, or which triage assigns it to. From there it
enters every other involved project as **that project's input**, a dependency
change run through that project's own planning and process. The owning
project tracks the involved projects' work and re-plans its own side; it never
plans or edits their work. An involved project may answer with more (added
todos, a modified interface, a refusal), and the owner takes that in through
its dependency update.

There is no coordination quest. **Every quest coordinates its own
releases**: its release runs plan, specify and implement them, its planning
run answers the requests of other quests, and the issues of its repositories
come in through it. In a one-developer setup the same person acts as every
quest's owner in turn; in a group of teams, ownership is what makes it clear
who decides and who answers.

### 5.7 When a dependency must be ready

![When a dependency must be ready](images/dependency_timing.svg)

A release can rely only on what its providers have already delivered, yet the
changes it needs are found while it is being specified. If they are filed when
the specification is finished (today: at the end of Phase 3), they cannot be
ready when implementation starts, and the specification has to be rewritten
around what is missing. Five rules make the gap small:

1. **Two moments, not one.** A dependency is needed **by contract** before our
   Phase 4: the interface is agreed, so CodeSpecs, IR and code are generated
   against it, and tests run against a mock or the provider's sandbox. It is
   needed **by implementation** only before our acceptance (Phase 7) and
   release. The provider's implementation runs in parallel with our Phases 4
   to 6.
2. **File as soon as known.** A dependency change is created in the `PRM` and
   generated into the provider's group the moment a section needs it: in
   Phases 1 and 2 for what the Blueprint already shows, in Phase 3 for what
   the detail adds. The earlier the provider knows, the likelier its
   implementation is there by our Phase 7.
3. **Prepare the next release in this one.** The stage plan names the features
   of the next releases; their dependency changes are filed during the current
   release, at the latest in its Phase 4, when its own specification is
   settled. The provider's lead time then overlaps our implementation, and
   only items collected on the way start late.
4. **A dependency gate before Phase 4** (a criterion of G3): every feature
   taken into the release has its dependency changes at least agreed, and
   planned available before our Phase 7. For a feature whose dependency is
   not, the gate **always asks the user**, since the user may be able to get
   the dependency done in time; the answers are:
   - **the dependency will be ready**: the user takes it on (for example by
     agreeing it with the provider), and the gate records it;
   - **move it to a later release**: with one specification across stages
     this changes the `PRM` and the feature's stage, and its sections stay as
     they are;
   - **is reduced** to what is available (a workaround, the provider's existing
     capability): its sections are rewritten before Phase 4;
   - or **the release waits**.
5. **A late slip.** When a provider's implementation slips after our Phase 4,
   the feature is switched off for the release (so not delivered, § 2.5) or
   the release waits; its code stays and is delivered with the release in
   which the dependency arrives.

## 6. The processes, and what runs on its own

![The processes: what starts them, what runs on its own](images/processes.svg)

The model needs these processes. Some exist today in part (the release run is
the change mode and the small change process; the issue workflow is the
intake); the others are new.

| Process | Started by | Runs automatically | Needs a person |
| --- | --- | --- | --- |
| **Release planning** | a person, at the start of a release | the candidates: requests, the team's list, takeable features, issues, open defects | the choice of change items; the release kind |
| **Release run** (patch, minor, major) | the planning | the checks, the generation of IR, code and derived tests | every review and gate |
| **Emergency release** | an incident | red-green runs, the regression, the propagation offers | containment, the fix, gate GE, the clarification by its deadline |
| **Take-in or replay** | a release of an earlier line is tagged | the merge of sections only one side changed, the checks, the overlap report, the replay set-up | conflicts and overlaps; accepting the take-in |
| **Dependency update** | a dependency todo or its flow status changes; release planning; gates | back-sync, the double check, planning status in the `PRM` | a changed interface; a todo the provider added |
| **Negotiation** | the dependency update, per negotiation todo | the interface extract in the body; the flow status kept and synced back | the negotiation itself |
| **Synchronization point** | either TomSpecs project reaching Phase 4 or a release | the comparison of the shared sections | a difference: a change item in both projects |
| **Consolidation** | a release tag | the delivery ledger | nothing |
| **Issue intake** | a new issue | a draft change item with its category | triage: defect or change, the root cause |

**What may run automatically.** Only what a tool can decide without judgement:
reading the todo system back, comparing, updating planning status, running
checks, setting up a take-in or replay for a person to accept. Nothing that
changes what the specification says about the system runs without a person.

**What starts it.** Events the tools themselves raise: a todo or flow status
changes, a release is tagged, an issue arrives. The todo model already has
`on_done`, which reacts when a todo is completed; status flows add the flow
status change. Nothing is scheduled: a check that must be repeated is started
by a person or by such an event.

## 7. The release kinds in the `tom_specs` process

![The release kinds as paths of one tom_specs process](images/process_paths.svg)

Changes are by far the more common case than a new project, so the release
kinds belong in the `tom_specs` process itself, as its main use, with initial
development as one path among them.

**Recommendation: one process, `tom_specs`, with four paths.**

- **The start of every run** decides what the run is: initial development,
  or a release (emergency, patch, minor, major) of an existing application.
  For a release it opens the release's `PRM`; the planning step builds the
  change set (except for an emergency), and the size check proposes the path.
- **Full path**: what the change mode is today: Phase 0 (intent and impact),
  the Phases 1 to 7 the change set touches, Phase 8C. Every major release;
  minor releases whose change set is large.
- **Short path**: what the separate process `tom_specs_small_change` is today
  (S1 intent and impact, S2 update, implementation and close), as a path of
  `tom_specs`. Patch releases, and minor releases that are small,
  particularly those that only pick up content the major already specified
  ahead (a stage whose features are specified and whose dependencies are
  available: the work is mostly realization). The size check can move a run
  to the full path before S2, as the hand-over does today, but as a decision
  inside one process instead of a switch between processes.
- **Emergency path**: E1 Contain and E2 Fix, then the short path's update and
  close steps (E3), before E4 Release when the urgency allows, otherwise right
  after it within the deadline (§ 3); then E5 Propagate.
- **Initial development**: Phases 1 to 8, as today.

> ⬆️ **C-2** (al_the_bear, 2026-12-04T16:41+01:00): We have noted some differences (e.g. history reset for major releases) and also the need for the impact-evaluation for minor releases and probably also patch releases to decide the correct path. How is that reflected/where is that in the process? It might need more branches.

**Why one process.** The small change process already reuses the change
mode's prompts and rules, and its hand-over already keeps the run's
variables so a run can continue in the full change mode: the two are one
method with two depths. One process keeps one place for the method, one
release planning and one `PRM` for every path, the same run variables, and the
path decisions visible in one process definition. Nothing is lost:
`tom_specs_small_change` is archived once its steps are a path of
`tom_specs` (its last state in the archive repository first, as the retiring
rule requires).

**Each release is a run.** A release in work is a run of the quest following
`tom_specs` on its path; an emergency or a major release is started by hand as
a run of its own. Which releases must take in or replay another's results
follows from the quest's open release runs (their line, base and phase).
