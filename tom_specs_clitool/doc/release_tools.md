# The release tools: `tomspecs :spec-release-create`, `:spec-round-end`, `:spec-section-history`, `:spec-diff`, `:spec-impact-set`, `:spec-release-report`, `:spec-change-set`, `:spec-merge`, `:spec-merge-driver`, `:spec-take-in`, `:spec-replay`, `:spec-dep-update` and `:spec-candidates-sync`

The release tools work on a product's **release folders**: one folder per
release, each holding the release's own copy of the specification and its
release document `PRM` (`tom_specs_release_cycles.md` §RCY-FLD-LAY). What a
release folder is, and why it is created the way it is, is decided in
`tom_specs_release_cycles.md` §RCY-FLD; the `PRM` and its checks in
`tom_specs_model_rules.md` §2.7. This page says how to run the commands.

```bash
dart pub global activate tom_specs_clitool
dart pub global run tom_specs_clitool:tomspecs :spec-release-create <options>
dart pub global run tom_specs_clitool:tomspecs :spec-round-end <options>
dart pub global run tom_specs_clitool:tomspecs :spec-section-history <options>
dart pub global run tom_specs_clitool:tomspecs :spec-diff <options>
dart pub global run tom_specs_clitool:tomspecs :spec-impact-set <options>
dart pub global run tom_specs_clitool:tomspecs :spec-release-report <options>
dart pub global run tom_specs_clitool:tomspecs :spec-change-set <options>
dart pub global run tom_specs_clitool:tomspecs :spec-merge <options>
dart pub global run tom_specs_clitool:tomspecs :spec-merge-driver <options>
dart pub global run tom_specs_clitool:tomspecs :spec-take-in <options>
dart pub global run tom_specs_clitool:tomspecs :spec-replay <options>
dart pub global run tom_specs_clitool:tomspecs :spec-dep-update <options>
dart pub global run tom_specs_clitool:tomspecs :spec-candidates-sync <options>
```

Inside this repository, `dart run tom_specs_clitool:tomspecs` from the
package folder does the same.

Every document, folder and release a command works on is an argument: the
commands assume no layout (`tom_specs_release_cycles.md` §RCY-FLD-ARG). The
`releases/<version>/` convention is the VS Code extension's, which passes the
paths.

## The commands

| Command | Arguments | What it does |
| --- | --- | --- |
| `:spec-release-create` | `--to <folder> --version <version> --kind <kind> [--from <folder>] [--product <product>] [--line <line>] [--releases <dir>] [--stage-folder <dir>] [--date <date>] [--author <id>] [--dry-run] [--json]` | Creates a release folder from its base release's folder; see [Creating a release folder](#creating-a-release-folder). |
| `:spec-round-end` | `--release <folder> --from-commit <commit> --out <step folder> [--round <n>] [--step <step>] [--prm <file>] [--report-only] [--stage-folder <dir>] [--expected-revision <file>=<revision>]... [--dry-run] [--json]` | Ends a review round: the round change report, then the release change marks removed; see [Ending a review round](#ending-a-review-round). |
| `:spec-section-history` | `--release <folder> --section <path> --out <file> [--reports <file>]... [--document <name>] [--if-stale] [--json]` | Writes one section's history through the release from its round reports; see [A section's history](#a-sections-history). |
| `:spec-diff` | `(--from <file\|folder>... \| --from-ref <ref>:<path> \| --from-empty) (--to <file\|folder>... \| --to-ref <ref>:<path>) [--repo <dir>] [--path <document path>] [--marks accept\|reject\|keep] [--json] [--out <file.md>]` | Compares two versions of the specification: every change added, removed, moved or changed; see [The semantic diff](#the-semantic-diff). |
| `:spec-impact-set` | `--walk <file> --verdicts <file> --documents <folder> --out <file> [--extracts <folder>] [--backlinks <file>] [--tests-map <file>] [--prm <file>] [--evaluation <file.md>] [--stage-folder <dir>] [--dry-run] [--json]` | Writes the release's impact set from the impact walk and the verdicts; see [The impact set](#the-impact-set). |
| `:spec-release-report` | `--release <folder> (--base <folder> \| --from-empty) --out <folder> [--reports <file>]... [--prm <file>] [--base-ref <ref>] [--release-ref <ref>] [--extracts <folder>] [--ir <folder>] [--code <folder>]... [--tests <folder>]... [--max-diff-lines <n>] [--overwrite] [--stage-folder <dir>] [--dry-run] [--json]` | Writes the release's change report; see [The change report of a release](#the-change-report-of-a-release). |
| `:spec-change-set` | `--prm <file> [--blueprint <file>] (--ops <file> \| <shorthand>) [--stage-folder <dir>] [--expected-revision <rev>] [--dry-run] [--json]` | Writes the release's change set: change items added, taken, removed, dropped and moved; see [The change set](#the-change-set). |
| `:spec-merge` | `(--base <set> \| --base-ref <ref>:<path>) (--ours <set> \| --ours-ref <ref>:<path>) (--theirs <set> \| --theirs-ref <ref>:<path>) [--repo <dir>] [--out <folder>] [--path <document path>] [--report <file.md>] [--stage-folder <dir>] [--expected-revision <file>=<rev>]... [--dry-run] [--json]` | Merges two versions of a specification against their common base; see [The three-way merge](#the-three-way-merge). |
| `:spec-merge-driver` | `<base> <ours> <theirs> <path>`, or `(--install \| --install-hook \| --check \| --uninstall \| --render-merged [--from <rev>]) --repo <dir> [--json]` | The git merge driver of `*.tomspecs.yaml`: merges the three versions git passes with the three-way merge, or registers the driver in a clone, checks, uninstalls, or regenerates the renditions of the merged documents; see [The git merge driver](#the-git-merge-driver). |
| `:spec-take-in` | `--release <folder> --from <folder> --base <folder> [--impact <file>] [--phase <n>] [--releases <dir>] [--report <file.md>] [--date <date>] [--author <id>] [--stage-folder <dir>] [--expected-revision <file>=<rev>]... [--dry-run] [--json]` | Takes another line's released release into a release in work; see [The take-in](#the-take-in). |
| `:spec-replay` | `--items <folder> --onto <folder> --to <folder> --version <version> [--line <line>] [--select <item>]... [--releases <dir>] [--stage-folder <dir>] [--dry-run] [--json]`, or `--owe --release <folder> --items <folder> [--date <date>] [--stage-folder <dir>] [--dry-run] [--json]` | Sets up another line's released release as a new patch release, or records in a release in work that it owes that replay; see [The replay](#the-replay). |
| `:spec-dep-update` | `--prm <file> --quests-root <dir> --owner-quest <quest> [--blueprint <file>] [--integration <file>] [--document <file>…] [--prm-set <file>…] [--provider-prm <file>…] [--root <dir>] [--prm-source <path>] [--phase-date <phase>=<date>…] [--gate <id>] (--plan-out <file> \| --applied <file>) [--stage-folder <dir>] [--expected-revision <rev>] [--dry-run] [--json]` | The dependency update: plans what is to be filed, back-syncs the filed todos, checks, writes the planning state into the `PRM` and lists what a person decides; see [The dependency update](#the-dependency-update). |
| `:spec-candidates-sync` | `--blueprint <file> --quests-root <dir> --quest <quest> --product <product> [--prm <file>…] [--root <dir>] [--blueprint-source <path>] [--plan-out <file>] [--json]` | Plans what keeps a product's candidates group level with the specification's open scope: the deferred features and the features of stages not delivered; see [The candidates sync](#the-candidates-sync). |

Exit codes: `0` done (or a dry run, a fresh history, no history), `2` a
usage error or a refusal; `:spec-diff` answers `0` when the two versions are
equal and `1` when they differ, `:spec-impact-set` `1` when the verdicts
have findings, `:spec-release-report` `1` when a change from the base is in
no round report, `:spec-change-set` `1` when an operation is refused,
`:spec-merge` and `:spec-take-in` `1` when conflicts are left,
`:spec-merge-driver` `1` when conflict blocks or the text fallback are left,
a `--check` finds something missing or `--render-merged` skips a document,
`:spec-dep-update` `1` when the double check after the writes has findings,
`:spec-candidates-sync` `1` when the plan has findings. With
`--json` a refusal is printed as `{"refused": {"code": …}}`.

## Creating a release folder

```bash
tomspecs :spec-release-create \
  --from products/tom_uam/releases/1.1.0 \
  --to products/tom_uam/releases/1.2.0 \
  --version 1.2.0 --kind minor \
  --releases products/tom_uam/releases
```

A release folder is created from its **base release's** folder
(`tom_specs_release_cycles.md` §RCY-FLD-CRE). The base is a released
release; the new release is `planned` until its run starts.

### What it reads

In the base folder (`--from`):

- the release document `<product>.prm.tomspecs.yaml` (`--product` names the
  product; without it, the one `*.prm.tomspecs.yaml` of the folder);
- every `*.tomspecs.yaml` directly in `documents/` — the files of one root
  are fragments of one document;
- `checks/` and `sync/`, when it has them;
- the Phase 5 test mapping `quality/tests_map.yaml` and the back-link index
  `impact/backlinks.json`, when it has them.

Under `--releases`, the `<product>.prm.tomspecs.yaml` of every folder
directly below it: the product's other releases, for the version and line
checks.

### What it writes

Into `--to`, which must not exist:

| What | How |
| --- | --- |
| `documents/<file>` | Every base document read, every heading change id stripped (`tom_specs_release_cycles.md` §RCY-MRK-HDG), written canonically with the current model's stamp, decoded again to verify it. A fragment is written back to a file of its own name. |
| `documents/<file>.md` renditions | Regenerated, never copied: the documents link one another. |
| Other files of `documents/`, `checks/`, `sync/`, `quality/tests_map.yaml` and `impact/backlinks.json` | Copied as they are. The test mapping and the back-link index let the new release's Phase 0 impact set name the base's tests and code; the rest of `quality/` (gate reports, evidence) and of `impact/` stays the base's. |
| `ideas/README.md` | For a major release only: its own, empty idea folder. The base's `ideas/` is never copied: a major starts from new ideas, and the earlier major's stay in its folder. |
| `<product>.prm.tomspecs.yaml` and its rendition | A new release document; see below. |

Step folders, `impact/` and `change_report/` are not copied: the process
creates its own. The base folder is never written.

The new release document holds:

- the **release part**: the product (`--product`, default the base's), the
  version, the kind, the line (`--line`, default `<major>.x` of the version),
  the status `planned` and the base (the base's version); no tag, no dates;
- its **first revision entry** (`RVENT-REVS-1`): the version, the date
  (`--date`, default today), the author (`--author`, default
  `tomspecs :spec-release-create`) and a summary naming the release and its
  base. Every document of the release starts with the base's revision
  history; the release document starts with its own;
- an **empty change set** — the planning fills it;
- the **open state of the base** (`tom_specs_release_cycles.md`
  §RCY-FLD-CRE, §RCY-MAJ): its providers, its dependency changes not yet
  finished (every status but `completed` and `cancelled`) and its
  synchronization points not yet reached (state `open` or `differences`),
  copied as they are with their ids. The others stay in the base. A
  dependency change the base filed for this release (`spec.neededBy.release`
  naming its version, `tom_specs_release_cycles.md` §RCY-TIM-NXT) becomes
  this release's own: it is copied without that key. One for a release after
  it keeps the key.

The **initial development** (`--kind initial`, no `--from`;
`tom_specs_release_cycles.md` §RCY-FLD-INI) gets an empty `documents/`, an
empty `ideas/` and a release document without a base; `--product` is
required.

**Every document has a YAML of record.** A release folder's documents are
`<project>.<abbr>.tomspecs.yaml`, each with its rendition
`<project>.<abbr>.tomspecs.md` beside it, and a rendition links the others
by those names. A rendition without its YAML cannot be written by the
tools, is not covered by the release report (`notCovered`, below) and
cannot be the base of a release (`notYaml`): the documents written into an
initial development come with their YAML. A rendition alone is imported
first (the extension's `tomAi_specConvert` with `import: true`).

### What it refuses

Every refusal exits `2` and writes nothing.

| Code | When |
| --- | --- |
| `targetExists` | `--to` exists. |
| `kindInvalid` | The kind is none of `initial`, `emergency`, `patch`, `minor`, `major`. |
| `versionInvalid` | The version is not semantic (`major.minor.patch`, an optional pre-release and build part). |
| `initialWithBase` | `--kind initial` with `--from`. |
| `baseMissing` | Another kind without `--from`. |
| `basePrmMissing` | The base folder holds no release document, or several and `--product` names none. |
| `basePrmInvalid` | The base's release document holds no release. |
| `productMismatch` | The base is a release of another product. |
| `baseNotReleased` | The base is not released; a withdrawn release is never a base (`tom_specs_release_cycles.md` §RCY-FLD-REC). |
| `baseVersionInvalid` | The base's version is not semantic. |
| `versionNotAbove` | The version is not above the base's (semver precedence). |
| `versionBump` | The step does not fit the kind: a major raises the major (minor and patch `0`), a minor the minor (patch `0`), a patch the patch. An emergency is a patch of the production release (`tom_specs_release_cycles.md` §RCY-EMG-DIF). |
| `versionUsed` | With `--releases`: another release of the product has the version. |
| `lineInWork` | With `--releases`: a release that is not an emergency is in work on the line already (`tom_specs_release_cycles.md` §RCY-PAR-ONE); an emergency runs beside it. |
| `baseDocuments` | The base's documents do not form a document set (two documents of one root that overlap, a document of no root). |
| `baseDependencyChanges` | The base's dependency changes do not read. |
| `notEditable` | A document's model stamp is newer than the installed model, or of another major (SOM §4.2). An older stamp is read and written with the current one. |
| `notYaml` | `documents/` holds a `*.tomspecs.md` without its YAML. |
| `noRoot`, `unreadable`, `releaseUnreadable`, `verification` | A file names no root, does not decode, a release under `--releases` holds no release, or a written YAML does not decode to its document. |

The line checks are the ones `tomspecs :spec-sync-report` runs over a
product's releases (`tom_specs_model_rules.md` §2.7, check 6), with the new
release taken as in work.

### How it writes

The folder appears complete or not at all. It is staged first — in
`--stage-folder` when given (and kept there), else in a scratch folder
`.<name>.stage` beside `--to` — and renamed to `--to` only when every file is
written.

`--dry-run` prints what it would write and writes nothing. `--json` prints
the result:

| Key | Holds |
| --- | --- |
| `prm` | The release document's file name |
| `release` | The release part written |
| `documents` | The documents written, by file name |
| `stripped` | Per document, the paths whose heading change ids were stripped |
| `carried`, `left` | The dependency changes, synchronization points (and providers, carried) by id |
| `to`, `from`, `dryRun` | The arguments |
| `written` | The files written from documents, relative to `--to` |
| `copied` | The files copied as they are, relative to the base folder |

The decisions are the runtime's `createReleaseFolder`
(`tom_som_dart_runtime`, `lib/src/release/spec_release_folder.dart`), the
same function the TypeScript runtime implements; this command reads and
writes the files around it.

## Ending a review round

```bash
tomspecs :spec-round-end \
  --release products/tom_uam/releases/1.2.0 \
  --from-commit 4f2a9c1 \
  --out "products/tom_uam/releases/1.2.0/phase2_solution_blueprint/03_review/02_Review round 2" \
  --round 2
```

Every review round of a release in work ends here, as the first step after
the review, once its answers are taken in (`tom_specs_release_cycles.md`
§RCY-MRK-RND): the **round change report** is written into the review
round's folder (`<review step folder>/<NN>_Review round <n>/`, one per round:
a folder holding a round's report refuses a second, `reportExists`), and then
**every release change mark** is removed from the documents and the release
document. The report's format is `tom_specs_change_report.md` (in
`tom_specs_model/doc/`).

### What the round end reads

- The release document: `--prm`, else the one `*.prm.tomspecs.yaml` of the
  release folder. The release must be in work. The initial development
  ends its rounds too: it marks no change, so its report records the changes
  and attributes none (`tom_specs_release_cycles.md` §RCY-MRK-BND).
- The documents as they are now: every `*.tomspecs.yaml` directly in the
  release folder's `documents/`, the files of one root fragments of one
  document, and the release document when it lies in the release folder (its
  intent, take-ins, defect details and dependency changes are written in
  rounds too) — unless `documents/` holds a fragment of its root already.
- The documents as they were at the round start: the same folder at
  `--from-commit`, its file list through `git ls-tree` and each file through
  `git show <commit>:<path>` — never a checkout, so the working tree is not
  touched. Both sides are read with the installed model, which reads older
  stamps.

### What the round end writes

| What | Where |
| --- | --- |
| The round change report | `<out>/<round>.change-report.md`: `round-<n>` from `--round` (`--round 2` or `--round round-2`), by default the step folder's name. It holds the release, the round, the step (`--step`, default the step folder's name), the start commit and the end commit (`HEAD`; the next round starts there); per changed section its section-id chain and the section as it stood and as it stands, with all its markers and heading change ids; and the embedded YAML section listing every change as data. |
| The documents | Every document holding a release change mark, written back with each mark removed and its change kept, with its rendition: in its own layout and stamp, verified by decoding it again. Review marks without a change-item token (a reviewer's proposal) and heading change ids stay. |

The report is checked against its DocSpecs schema `change-report/1.0` and the
JSON Schema of its embedded section (both bundled in the binary) before
anything is written. A change made without a mark — a value whose text with
every mark rejected differs from its text at the round start, an item or a
section changed while its heading holds no change id — is listed as
**unattributed** (`UNMARKED` lines; `unattributed` in the report); the round
goes on and the gate lists it.

The planning state the dependency update writes into the release document
(`:spec-dep-update`, below) is no change of the specification. A change of a
dependency change entry confined to its planning places — `spec.generated`,
`spec.state`, `spec.plannedAvailability`, `spec.providerRelease`,
`spec.providerReleaseStatus`, the entry's other fields unchanged — is a
**planning write**: it is never unattributed, and the report lists it in its
section `PLANNING` (*Planning Writes*) and its data's `planningWrites`. An
embedded value holding only planning writes is no change and changes no
section; one holding others too stays a change, its planning writes marked
`planning`. A report that lists planning writes declares `change-report/1.2`
(and its embedded section the JSON Schema `change-report/1.1`); every other
report declares `change-report/1.0`. The format is
`tom_specs_model/doc/tom_specs_change_report.md`.

`--report-only` writes the report and removes no mark. `--dry-run` writes
nothing. Each document written back is staged first — in `--stage-folder`
(kept there, its rendition relinked to the documents of record) or beside the
document (removed) — then copied over the document of record.
`--expected-revision <file>=<revision>` (repeatable; the file a path or a
file name under `documents/`, the revision the sha256 of its bytes in hex)
refuses the run when the document moved since it was read; a document that
changes while the command runs is refused too.

`--json` prints the result: `release`, `round`, `step`, `fromCommit`,
`toCommit`, `documents`, `changes` (each as in the report), `sections`,
`unattributed` (the count), `planningWrites` (when there are any), `removed`
(per file, the values whose marks were removed), `report` (its path),
`reportOnly`, `dryRun` and `written`.

### What the round end refuses

Every refusal exits `2` and writes nothing.

| Code | When |
| --- | --- |
| `prmMissing` | Without `--prm`, the release folder holds no `*.prm.tomspecs.yaml`, or several. |
| `prmInvalid` | The release document holds no release. |
| `notInWork` | The release is not in work. |
| `reportExists` | `--out` holds this round's report already. |
| `notInGit`, `commitMissing`, `pathMissing` | The release folder is in no git repository; `--from-commit` names no commit; the commit holds no `documents/` folder of the release (each named in the message). |
| `fromDocuments`, `toDocuments` | The documents at the round start, or now, do not form a document set. |
| `revisionConflict` | A document moved since it was read (`--expected-revision`, or while the command ran). |
| `reportInvalid` | The report does not pass its schemas (a defect of the writer). |
| `notEditable`, `noRoot`, `unreadable`, `verification` | A document's stamp may not be read or written, a file names no root or does not decode, or a written YAML does not decode to its document. |

The decisions are the runtime's `roundEnd` and `compareSpecVersions`
(`tom_som_dart_runtime`, `lib/src/release/spec_round_end.dart` and
`spec_version_compare.dart`); this command reads the documents, validates
and writes around them.

## A section's history

```bash
tomspecs :spec-section-history \
  --release products/tom_uam/releases/1.2.0 \
  --section SBP/introductionAndScope/requirements/functionalRequirements/FRE-REQU-LST-1 \
  --out ~/.cache/tom/history/FRE-REQU-1.md \
  --if-stale
```

One section's history through a release, read from the release's round
change reports (`tom_specs_release_cycles.md` §RCY-MRK-RND; the report
format, `tom_specs_change_report.md`). It is a view, generated on demand:
the VS Code extension keeps the file in a cache outside git and opens it from
the MD Browser's badge on a heading's change ids; the command takes the path
it is given and assumes no place for it.

### What the history reads

- The round reports: every `*.change-report.md` below `--release` whose
  embedded section says `kind: round` (a `base-to-release` report is passed
  over), or the files of `--reports` (repeatable; a report of another kind
  is refused). Each is read through its embedded section, checked against
  `change-report/1.0`, and its changed sections as they stood at the round's
  start and end. Only one release's reports are read: history across
  releases is not this command's.
- The order: by the reports' recorded end commits, a report before one
  whose end commit descends from its own (`git merge-base --is-ancestor`, in
  the release folder's repository); ties, and commits git does not know, by
  the reports' paths.
- The section: `--section`, a document path with the root's section id
  first, as the other commands take it. With `--release`, the release's
  `documents/` name the section as it is now: its section-id chain, which a
  move keeps — so the history follows the section, not whichever section
  holds the path today. A rename of its section id is recorded in the
  reports (an `itemId` change) and followed too. Without documents (only
  `--reports`), the section is found by its path in the newest report
  holding it, then by its chain. `--document` keeps the changed sections of
  one document (its file name).

### What the history writes

`--out`, one Markdown document:

| Part | What it holds |
| --- | --- |
| The header | The product and version, the document, the section's path and section-id chain, the reports read (`round (report)`), the newest end commit (so a caller can tell a stale file) and the rounds that changed the section. |
| *Through the Release* | The section as it stood at the release's base — the start of the earliest round that changed it — with every change of the release marked (`{++ ++}`, `{-- --}`, `{~~ ~> ~~}`), each mark naming the change items of the round marks it overlaps (`{#CHI-ITEM-3,CHI-ITEM-5}`; a change no round marked names none). Compared line by line and, within a changed line, word by word; an item that was a row of its list's table at the base is shown as its own section. Then the conflict blocks of take-ins as the rounds recorded them, and the removal, when a round removed the section. |
| *Round by Round* | Each round that changed the section: its report, step, the two commits, the section's path then, its change items, its changes with the unattributed ones flagged, and the section as the report holds it at the round's end, with all its markers (as it stood, for the round that removed it). |

A section shown inside the history has its heading as a `**Heading:**` line
and no anchors: the history's own headings frame it.

`--if-stale` writes only when `--out` is missing or older than the newest
report read, and otherwise answers `fresh` (exit `0`). A section no report
holds answers `noHistory` (exit `0`) and writes nothing. `--json` prints the
result: `section`, `document`, `chain`, `reports`, `newestCommit`, `rounds`
(each with its report, round, step, commits, path, chain, change items,
unattributed count, `added`, `removed`), `noHistory` and `written`; or
`{"fresh": true, "file": …}`.

### What the history refuses

Every refusal exits `2` and writes nothing.

| Code | When |
| --- | --- |
| `reportInvalid` | A report has no `CHANGES` block, its block does not read, or it fails `change-report/1.0`. |
| `notRound` | A report given with `--reports` is no round report. |
| `mixedReleases` | The reports are of more than one release. |
| `documents` | The release's `documents/` do not form a document set. |
| `notEditable`, `noRoot`, `unreadable` | A document of `documents/` may not be read. |

The decisions are the runtime's `SpecChangeReport.read`, `sectionHistory`
and `specSectionChain` (`tom_som_dart_runtime`,
`lib/src/release/spec_section_history.dart` and `spec_round_end.dart`); this
command finds, orders and reads the reports and writes the file.

## The semantic diff

```bash
tomspecs :spec-diff \
  --from-ref v1.1.0:products/tom_uam/releases/1.1.0/documents \
  --to products/tom_uam/releases/1.2.0/documents \
  --out reports/diff-1.1.0-1.2.0.md
```

Two versions of a specification compared document by document and section
by section, never as whole-document text: the base for the double check, the
cross-product check, take-in, the base-to-release report and the release
notes (`tom_specs_release_cycles.md` §RCY-MRK-REP). It writes no document.

### What the diff reads

Each side is given once:

| Side | What is read |
| --- | --- |
| `--from` / `--to` (repeatable) | Document files — `*.tomspecs.yaml`, or SOM-rendered `*.tomspecs.md` imported — or a folder, of which every `*.tomspecs.yaml` directly in it is read (a rendition beside a document is never read). The files of one root are fragments of one document, assembled. A release's `documents/` folder brings the release document beside it (`../*.prm.tomspecs.yaml`). |
| `--from-ref` / `--to-ref` `<ref>:<path>` | The path (a file or a folder, relative to `--repo <dir>`, default the current folder) at a git version: the folder's files listed with `git ls-tree`, each read with `git show` — never a checkout. A ref not available locally is refused, naming it (fetch it first). A release's `documents/` brings the release document beside it at the same version. |
| `--from-empty` | Nothing: every document of the later side is added — an initial development's base-to-release report. |

Both sides are read with the installed model, which reads older stamps: a
field one side holds only is added or removed, never a conflict. A document
stamped newer than the model is refused (`modelTooNew`). Documents are
matched by their root; a document of one side only is compared with
nothing.

### What the diff reports

Per document path, each change is one of:

| Kind | What |
| --- | --- |
| `added` / `removed` | A value (content, a form field by name, a headline, `codeSpec`, `units`) or a list item one side holds only; the values of an item added or removed are not listed again. |
| `moved` | A list item standing at another path, matched by its section id (`from`, `to`); an item of one list whose stored section id the other side holds in another list is moved there, its values compared by their place inside it. Moved and changed is both. |
| `changed` | A value both hold, different (`old`, `new`), a changed text with its word diff `textDiff` — the later text with its differences marked as review marks render them; a list item's section id (`@sectionId`). |

An embedded value is compared as data, by its entries' item key: each entry
added, removed or changed key by key is a change of its own, its `field`
`#<key><pointer>` (`#DEP-2/status`). Beside each change stand the heading
change ids of its section (`changeIds`); they are never a change themselves.
`--path <document path>` keeps the changes at or below a subtree (a move by
either of its paths).

Inline marks are read first as `--marks` says: `accept` (the default; every
mark accepted and every comment, question and conflict block removed — the
clean new state), `reject` (every mark rejected, blocks removed), `keep` (as
written).

### What the diff writes

| Option | Output |
| --- | --- |
| `--json` | `{from, to, documents: [{document, root, changes: [{path, kind, field?, from?, to?, old?, new?, textDiff?, changeIds?}]}], counts}` — a key without a value is left out; `counts` per kind and `total`. |
| `--out <file.md>` | A Markdown report: the two sides and the counts, then per document and per section its changes, each with its old and new value and the text diff. |
| neither | A summary on stdout: the counts, then one line per change. |

Exit `0` when the sides are equal, `1` when they differ, `2` on a usage error
or a refusal (`refMissing`, `pathMissing`, `notInGit`, `modelTooNew`,
`invalidVersion`, `noRoot`, `unreadable`, `fromDocuments` / `toDocuments` —
fragments that overlap; `{"refused": …}` with `--json`).

The decisions are the runtime's `specDiff` and `specDiffMarkdown`
(`tom_som_dart_runtime`, `lib/src/release/spec_diff.dart`), built on
`compareSpecVersions`; this command reads the sides and writes the output.

## The impact set

```bash
tomspecs :spec-impact-walk \
  --documents products/tom_uam/releases/1.2.0/documents \
  --json --out products/tom_uam/releases/1.2.0/impact/walk.json
tomspecs :spec-impact-set \
  --walk products/tom_uam/releases/1.2.0/impact/walk.json \
  --verdicts products/tom_uam/releases/1.2.0/impact/verdicts.yaml \
  --documents products/tom_uam/releases/1.2.0/documents \
  --out products/tom_uam/releases/1.2.0/impact/impact_set.yaml \
  --evaluation products/tom_uam/releases/1.2.0/impact/evaluation.md \
  --prm products/tom_uam/releases/1.2.0/tom_uam.prm.tomspecs.yaml
```

The impact set of a release's change set (RC-T4; Phase 0's impact walk,
`tom_specs_release_cycles.md` §RCY-PTH-P0): which sections the release
writes and relies on, and what they reach — the CodeSpecs areas and IR
documents, the tests, the code. Every later step reads its part of it; an
item outside it is an amendment.

### The impact walk of a release's documents

`:spec-impact-walk` lists every section of every document root of the model
(its README row says what each row holds). Its documents are those of a spec
root's `documents/` folder — or, in the older layout, those directly in its
`phase*` folders — unless `--documents <folder>` names the folder, as for a
release folder's own `documents/`; `--spec-root` is then not needed, and the
project's level is read from the folder's parent. Its `--json` output is the
impact set's `--walk`.

### The verdicts

The change analyst gives verdicts **per subtree** in the release folder's
`impact/verdicts.yaml`: a verdict on a path applies to everything below it
(and to a list's items) unless a deeper path overrides it — over Tom UAM's
95,381 rows a minor release needs some ten to twenty verdicts, not a verdict
per row.

```yaml
changeItems: [CHI-ITEM-1, CHI-ITEM-3]   # the change set judged
verdicts:
  - path: SBP                           # the whole Blueprint ...
    verdict: unaffected
  - path: SBP/introductionAndScope/requirements/functionalRequirements/FRE-REQU-LST-2
    verdict: affected                   # ... except this requirement
    changeItems: [CHI-ITEM-3]           # default: every item above
    reason: The export gains an audit.  # carried into evaluation.md
```

`affected`: the change items write the section; `needed`: they read it
without writing it; `unaffected`: they do not touch it. Every row of the
walk needs a verdict for every change item, the roots a project never
created included (one `unaffected` on the root covers them).

`--evaluation <file.md>` writes the generated part of `impact/evaluation.md`,
the release's one evaluation file: the verdicts with their reasons, per
change item what it writes and relies on, and the size measure. The part
stands between two lines, `<!-- generated by tomspecs :spec-impact-set:
begin -->` and `<!-- … end -->`; a second write replaces it and keeps the
rest of the file, the change analyst's evaluation of record below it. A file
without the lines is kept below the new part (an older generated evaluation
alone is replaced). The verdicts are edited, not the generated part.

### What the impact set reads

| Option | What | Needed |
| --- | --- | --- |
| `--walk` | The impact walk's `--json` output. It must be a walk of `--documents`: the roots present in both agree, else `walkMismatch`. | always |
| `--verdicts` | `impact/verdicts.yaml`. | always |
| `--documents` | The release's `documents/`. | always |
| `--extracts` | The release's CodeSpecs extracts (`CE-*.extract.yaml`): each entry counts for the area of the deepest section above its value. | from Phase 4 |
| `--backlinks` | The back-link index of the generated code (`:codespecs-validate --backlinks`): a declaration cites a section when a token it cites names an extract entry of the section, or the section id of an item or root. | from Phase 4 |
| `--tests-map` | The Phase 5 test mapping, `quality/tests_map.yaml` of the release folder: `tests: [{test, sections: [<document path or section id>]}]`, `test` written `<package>/<test file>#<test name>` (or `<package>/<test file>` for a whole file); a test counts for a section when a section it names is the section, holds it, or is the item's or root's section id. | from Phase 5 (a new release carries its base's) |
| `--prm` | The release document: its product and version name the set, and its impact set reference is set to `--out`. | optional |

A release before Phase 4 has no extracts and no back-links: the areas come
from the walk's routing alone (a row routed `feedsCode` counts for the areas
of its parts), and the code and tests are left empty; each absence is
written as a `notes` entry.

### What the impact set writes

`--out` (`impact/impact_set.yaml`), the set as YAML:

```yaml
format: impact-set
formatVersion: 1
product: tom_uam
version: 1.2.0
changeItems: [CHI-ITEM-1, CHI-ITEM-3]
written:                    # rows some change item affects
  - path: SBP/.../FRE-REQU-LST-2
    root: SBP
    chain: SBP > INSC > RO > FR > FRE-REQU-LST > FRE-REQU-EXPORT
    kind: item
    routing: feedsProcess
    routingValues: [doc]
    changeItems: [CHI-ITEM-3]
reliedOn: []                # rows some item needs and none affects
areas:                      # CodeSpecs areas in catalogue order
  - area: CE-DB
    part: dataAccess
    ir: irspecs/CE-DB_data_access.ir.yaml
    written: [<paths>]
    reliedOn: [<paths>]
    changeItems: [CHI-ITEM-3]
tests:                      # [{test, written, reliedOn, changeItems}]
code:                       # [{locus, package, name, file, line, written, reliedOn, changeItems}]
byChangeItem:               # per item: paths, area codes, tests, file:line
  CHI-ITEM-3: {written: [...], reliedOn: [...], areas: [...], tests: [...], code: [...]}
measure:                    # the size measure of the path proposal
  subtrees: 1               # one per affected verdict
  subtreePaths: [SBP/.../FRE-REQU-LST-2]
  sections: 1               # the rows written
  documents: [SBP]          # the roots written
  newDocuments: []          # roots written the project does not have yet
notes: []                   # an input not given, and what is left empty
```

**The size measure** counts the subtrees written as the verdicts state them:
one per `affected` verdict, so the change analyst sets a verdict on the item
a change writes (a requirement, an entity, an operation), not on each of its
fields. The short path takes at most 12 subtrees and no new document
(`tom_specs` process, step 06).

Rows with the verdict `unaffected` are left out; a row both written by one
item and needed by another is written (and relied on by that item in
`byChangeItem`). Every row carries its change items, so a step narrows to
its part.

With `--prm`, the release document's impact set reference
(`PRM/impactSet/content`, field `path`) is set to `--out`, relative to the
release document's folder (`impact/impact_set.yaml`): a plain write, not a
change mark — the `PRM` is the release's management, not its specification.
Every file is written through a stage (`--stage-folder`, kept; else beside
the file, removed); `--dry-run` writes nothing; `--json` prints `{findings,
set, written, dryRun}`.

### Findings and refusals

A finding on the verdicts writes nothing and exits `1` (the evaluation, when
asked for, lists them): `missingVerdict` (a section without a verdict for a
change item — the topmost one named, not each below it), `unknownPath` (a
verdict on a path the walk does not hold), `invalidVerdict`,
`unknownChangeItem` (a verdict naming an item the file does not judge),
`duplicateVerdict` (two verdicts on one path for one item), `noChangeItems`.

Refused, exit `2`: `verdictsInvalid`, `testsMapInvalid`, `walkInvalid`,
`walkMismatch`, `extractsInvalid`, `backlinksInvalid`, `prmInvalid`,
`notEditable`, `revisionConflict` (the release document moved while the
command ran).

The decisions are the runtime's `impactSet`, `SpecImpactVerdicts.read`,
`readImpactTestsMap` and `impactEvaluationMarkdown` (`tom_som_dart_runtime`,
`lib/src/release/spec_impact_set.dart`); the area catalogue is
`tom_specs_model`'s.

## The change report of a release

```bash
tomspecs :spec-release-report \
  --release products/tom_uam/releases/1.2.0 \
  --base products/tom_uam/releases/1.1.0 \
  --out products/tom_uam/releases/1.2.0/change_report \
  --prm products/tom_uam/releases/1.2.0/tom_uam.prm.tomspecs.yaml \
  --base-ref tom_uam-1.1.0 \
  --extracts products/tom_uam/releases/1.2.0/generated-doc/codespecs_extracts \
  --ir products/tom_uam/releases/1.2.0/irspecs \
  --code packages/tom_uam_server/lib --tests packages/tom_uam_server/test
```

The change report of a release (BP-9, `tom_specs_release_cycles.md`
§RCY-MRK-REP): everything the release changed, from its base release's
specification to its own, round by round and as a whole, and what that
changed in the generated artefacts. It is written at the release, into the
release folder's `change_report/`; the extension's tool passes the paths. Both
sides read the folder's documents and its release document; the release
document's own facts (`PRM/release`: version, base, kind, status), which the
release tools write, are no escaped change.

### The folder it writes

| File | Content |
| --- | --- |
| `rounds/<nn>_<round>.change-report.md` | The release's round reports, copied as the rounds wrote them, numbered from `01` in order. They are the `*.change-report.md` files below `--release` of `kind: round` (none below `--out`, so a report written before is not read as a round), or the `--reports` given, ordered by their end commits as `:spec-section-history` orders them. |
| `base-to-release.change-report.md` | The base-to-release report (stamped like the index, `Kind: base-to-release`, `Base: <version>`): the base's `documents/` against the release's, each changed section as it stood in the base and stands in the release, with its heading change ids, and every change as data. Its changes are attributed by the change ids of the heading they are under; a change under no change id is listed as unattributed. The dependency update's planning writes since the base are listed apart, as in a round report (`change-report/1.2`), and are never an escaped change. |
| `generated-artefacts.md` | Part two: the generated artefacts from `--base-ref` to `--release-ref` (default `HEAD`). |
| `index.md` | The index (`change-report/1.1`, `Kind: release`): the release, its base, the documents, the files in order with their round, commits, number of changes and, when there are any, of planning writes, the counts of the semantic diff (added, removed, moved, changed), the completeness result and part two's coverage. |

`change-report/1.1` adds the release's index to `change-report/1.0`: the kind
`release` and its sections `FILES`, `COMPLETENESS` and `ARTEFACTS`;
`change-report/1.2` adds the section `PLANNING`. Each version reads every
earlier one, so the files the report writes carry **one stamp**: the index and
the base-to-release report declare `1.1`, or `1.2` when the base-to-release
report lists planning writes. The round reports are copied as their rounds
wrote them (`1.0`, or `1.2` with planning writes).

### The completeness check

Every change of the base-to-release report must be covered by a change of
some round report of the same document, path (a round's path or the path its
item came from) and field — or of the same section, by its section-id chain,
and the same place below it: an item a later round moved within its list keeps
its id, so the round that changed it still covers it. A change that is not — an edit made without a
review round, or after the last one — is an **escaped change**
(`escapedChange`): listed in the index's completeness section and in
`--json`, exit `1`. The report is still written; the escaped change is
reviewed, not hidden.

A rendition in the base's or the release's `documents/` without its YAML of
record cannot be read, so the report cannot cover it: it is named as
**not covered** (`notCovered`) in the index's summary, in `--json` and on
stdout, exit `1`. The report is still written.

An initial development (`--from-empty`, no `--base`) compares against
nothing: its base-to-release report lists every section as added, and the
check does not run, because its documents were written before its first
round (`tom_specs_release_cycles.md` §RCY-MRK-BND). Its round reports are copied when there are any.

### The generated artefacts

| Part | Option | Rendered as |
| --- | --- | --- |
| Extracts | `--extracts <folder>` | The release's `*.extract.yaml` on disk against the same folder at `--base-ref` (`git ls-tree` and `git show`, never a checkout), per CodeSpecs area: each entry (its path, field and form field) added, removed or changed with its old and new value, or the area unchanged. |
| IR | `--ir <folder>` | The `git diff` of the folder. |
| Code | `--code <folder>`, repeatable | The `git diff` of each folder. |
| Tests | `--tests <folder>`, repeatable | The `git diff` of each folder. |

A `git diff` is rendered per folder: the files changed with the lines added
and removed, then one fenced `diff` block per file headed by its size. A file
whose diff is longer than `--max-diff-lines` (default 400) is cut there, with
a note naming the `git diff` command that shows it whole; a binary file is
named, not rendered. A part whose option is not given is listed as not given
— in `generated-artefacts.md` and in the index — never left out.

Part two needs `--base-ref` unless the release is an initial development,
which compares from git's empty tree. The folders must lie in the git
repository of `--release`.

### Writing and refusals

The folder appears complete or not at all: it is staged (`--stage-folder`,
kept; else a scratch folder beside `--out`, removed) and moved into place.
An existing `--out` that is not empty is refused unless `--overwrite`, which
replaces it. With `--prm`, the release document's delivery record
(`PRM/deliveryRecord/content`, field `changeReport`) names the index,
relative to the release document's folder (`change_report/index.md`): a
plain write, as for the impact set. `--dry-run` writes nothing; `--json`
prints `{release, rounds, baseToRelease, diff, completeness, artefacts, out,
files, written, dryRun}`.

Refused, exit `2`: `outNotEmpty`, `baseNotReleased` (the base's release
document is not `released`), `prmMissing`, `prmInvalid`, `documentsMissing`
(a folder without `documents/`), `reportInvalid` (a round report that does
not read), `notRound` (a given report of another kind), `fromDocuments` /
`toDocuments` (documents that do not form a set), `notInGit`, `refMissing`,
`extractsInvalid`, `notEditable`, `revisionConflict`.

The decisions are the runtime's `releaseReport` and `baseToReleaseReport`
(`tom_som_dart_runtime`, `lib/src/release/spec_release_report.dart` and
`spec_round_end.dart`); this command finds the reports, reads the folders,
renders part two from git and writes the folder.

## The change set

```bash
tomspecs :spec-change-set \
  --prm products/tom_uam/releases/1.2.0/tom_uam.prm.tomspecs.yaml \
  --blueprint products/tom_uam/releases/1.2.0/documents/tom_uam.sbp.tomspecs.yaml \
  --add tom_uam/exp2_alfj-export-audit --category C --title "Export audit" \
  --source stage --link FPE-ITEM-2 --link STAGE-STAG-2 --json
```

The change set of a release written (`tom_specs_release_cycles.md` §RCY-MOD):
the `PRM` half of a change item. The todo half — `change_item` on the todo —
is the extension's planning tool's, which keeps the two level; this command
never writes a todo.

### The operations

`--ops <file>` is a YAML or JSON list, applied in order, all or nothing:

```yaml
- {op: add, todo: tom_uam/exp2_alfj-export-audit, category: C,
   title: Export audit, source: stage, links: [FPE-ITEM-2, STAGE-STAG-2]}
- {op: take, item: CHI-ITEM-6}
- {op: remove, item: CHI-ITEM-3}
- {op: drop, item: CHI-ITEM-1, reason: The export is out of scope.}
- {op: move, item: CHI-ITEM-2, to: 1.3.0, reason: Its test waits.}
```

| Operation | Shorthand | What it writes |
| --- | --- | --- |
| `add` | `--add <quest>/<id> --category <c> --title <t> [--source <s>] [--link <id>]... [--status <s>]` | A new item with the next number after the highest id of the change set: its title as the headline, its category (`A` to `F`), todo, source (`request`, `issue`, `feature`, `stage`, `team`), links sorted by prefix into `features` (`FPE-`), `requirements` (`FRE-`, `TERQ-`, `SECRQ-`, `ORRQ-`) and `stages` (`STAGE-`), and status `proposed` (or `taken`). |
| `take` | `--take <item>` | A `proposed` item `taken`. |
| `remove` | `--remove <item>` | Deletes a `proposed` or `taken` item. It was never specified, so its id was never in a change mark and may be given again. |
| `drop` | `--drop <item> --reason <r>` | An item from `specified` on `dropped`, the reason in `statusReason`; the item and its id stay for ever. |
| `move` | `--move <item> --to <version> --reason <r>` | An item from `specified` on `moved`, `statusReason` `to <version>: <reason>`; the item and its id stay. |

### Refusals and flags

Each operation is checked against the change set as the operations before
it left it, and answered with its item, its new status and its flags, or a
refusal. When one is refused nothing is written (exit `1`); the others are
still answered.

| Code | Refused when |
| --- | --- |
| `invalidOp` | The operation does not read: an unknown `op`, a todo that is not `<quest>/<id>`, a category that is not A to F, a source or status out of its domain, a `drop` or `move` without a reason, a `move` without a version. |
| `releaseClosed` | The release is `released` or `withdrawn`. |
| `initialDevelopment` | The release is the initial development, which has no change set. |
| `kindRefusesCategory` | The kind does not take the category: an emergency takes D and F, a patch A, D and F, a minor A, B, C, D and F, a major all. |
| `featureBlocked` | A C item links a feature that a dependency change of the `PRM` needs while it is still unavailable for the release (its todos not completed and due after the planned release). Needs `--blueprint`; without it the answer says `featureCheck: notRun`. |
| `todoInSet` | The todo is named by an item of the change set already. |
| `wrongStatus` | `remove` from `specified` on, `drop` or `move` before `specified` (or of an item dropped or moved already), `take` of an item that is not `proposed`. |
| `unknownItem` | No item of the change set has the id. |
| `unknownLink` | A link has none of the prefixes; with `--blueprint`, one no entry of its registry declares. |

"Urgent" and "fix-sized" need judgement and are not refused: every A item of
a patch is flagged `confirm: fixSized` and every item of an emergency
`confirm: urgent`, and the planning review confirms them.

### The write

The new `PRM` and its rendition are staged (`--stage-folder`, kept; else
beside the document, removed) and copied over the document of record, its
model stamp and YAML layout kept. It is refused (`revisionConflict`, exit
`2`) when the document's revision — the sha256 of its bytes — is not
`--expected-revision`, or when it moved while the command ran. The write is
planning state, not a specification change: no change marks and no heading
change ids are written. `--dry-run` answers the operations and writes
nothing. `--json` prints `{applied, featureCheck, ops: [{index, op, item,
status, confirm, refused}], revision, newRevision, written, dryRun}`.

Refused, exit `2`: `revisionConflict`, `prmInvalid` (the document holds no
release), `opsInvalid` (`--ops` is no list of operations), `notEditable`.

The decisions are the runtime's `applyChangeSetOps`
(`tom_som_dart_runtime`, `lib/src/release/spec_change_set.dart`); this
command reads the documents and the operations and writes the result.

## The three-way merge

```bash
tomspecs :spec-merge \
  --base-ref tom_uam-1.4.0:products/tom_uam/releases/1.4.0/documents \
  --ours products/tom_uam/releases/1.5.0/documents \
  --theirs products/tom_uam/releases/1.4.1/documents \
  --report products/tom_uam/releases/1.5.0/take_in/1.4.1.merge.md --json
```

The three-way merge of two versions of a specification against their common
base (`tom_specs_release_cycles.md` §RCY-PAR-TAK): a take-in merges another
line's released folder into a release in work this way.

### The sets

Each side is a set of documents:

| Option | What |
| --- | --- |
| `--base`, `--ours`, `--theirs` | `*.tomspecs.yaml` files or a folder (its `*.tomspecs.yaml` directly in it); repeatable. |
| `--base-ref`, `--ours-ref`, `--theirs-ref` | `<ref>:<path>`: a file or a folder at a git version, read through `git ls-tree` and `git show`, never by checking out the working tree. A ref git does not know is refused naming it (`refMissing`). |
| `--repo <dir>` | The folder a `--<side>-ref` path is relative to, in its git repository; default the current directory. |

A merge reads the YAML of record only: a rendition is refused as an input,
never merged as text. Files of one root are fragments of one document,
assembled first (`fragmentsOverlap` when they overlap). Every document is read
with the installed model; a value one side holds only because its model
version differs is added or removed like any other, never a conflict.

### What is merged

The merge works per document and per section, never as one text:

| What | Merged |
| --- | --- |
| List items | Matched by section id. Added on one side: taken, after the item that precedes it there. Added on both under one id with different content — two lines numbering their new items per list —: theirs taken beside ours under a new id (the same stem, numbered above every id of it), listed in the report's `renamed`, the references inside the items taken from them following it; added on both alike: one item. An item they added that only shares its id with an item of ours in another list is taken. Removed on one side and unchanged on the other: removed. Removed on one side and changed (or moved) on the other: kept, with an `Item removed` block naming both. |
| Moves | Within a list or to another parent (an item keeps its id): a move on one side is applied; different moves on both stay where ours put the item, with an `Item moved` block; a move and a change are both applied. |
| Content values | Paragraph by paragraph; the whole value as one unit when the paragraph counts differ. A paragraph both changed differently keeps the base's, followed by a `Conflicting changes` block. |
| Form fields | By name; both changed differently: the base value, and a block at the form. A typed field (a number, an enum) is compared as a value: `Value changed`. A derived field (`derivedFrom`, the header from the newest revision entry) both changed is no conflict: ours stands, and `:spec-derive-fields` recomputes it. |
| Headlines, `codeSpec`, `units` | As values: `Headline changed`, or `Value changed` naming the marker. |
| Embedded values | As data: a keyed list's entries by the section type's item key, a mapping's entries by key. A place both changed differently keeps the base's, and one block at the nearest ancestor's content offers the three whole values. |
| Heading change ids | As sets: an id one side added is added, one it removed is removed. |
| Marks | Taken as each side wrote them. |

Only their changes at or below `--path <document path>` are taken; its root's
document alone is merged.

### Conflicts and the result

A conflict is an `X-<n>` block, numbered after the highest id ours holds,
naming `ours` and `theirs`. It is decided with `tomAi_specDecideConflicts`
and applied as a review round applies one (`tomAi_specRemoveAllAnnotations`):
a field's, a value's or a heading marker's decision writes the chosen text;
a structural one (`Item removed`, `Item moved`, `Headline changed`) is
recorded, and the change is a person's.

The result is written over `--ours` — a document assembled from fragments
back to its fragments, each value to the fragment that holds it or its
nearest ancestor, the model stamp kept — through the staged write
(`--stage-folder`, kept; else beside the document, removed), refused when a
document moved since `--expected-revision <file>=<rev>` or while the command
ran. With `--out <folder>` it is written there and ours is left as it is
(needed when ours is a git version). Only the documents the merge changed
are written, each with its rendition regenerated.

`--report <file.md>` writes, per document, the conflicts (base, ours, theirs),
the merged values and the items added, removed and moved, each with the side
it came from. `--json` prints `{clean, conflicts, documents: {<name>: {clean,
merged, conflicts, added, removed, moved}}, written, dryRun}`. `--dry-run`
merges and reports, and writes nothing.

Refused, exit `2`: `refMissing`, `pathMissing`, `notInGit`, `noRoot`,
`fragmentsOverlap`, `revisionConflict`, `notEditable`, `verification`.

The decisions are the runtime's `mergeThreeWay` and `splitIntoFragments`
(`tom_som_dart_runtime`, `lib/src/release/spec_three_way_merge.dart`, on the
team review merge's engine); this command reads the sets and writes the
result.

## The git merge driver

```bash
tomspecs :spec-merge-driver --install --repo products/tom_uam
tomspecs :spec-merge-driver --check --repo products/tom_uam
```

The git merge driver of `*.tomspecs.yaml` (`tom_specs_tooling.md` §4.4):
when git merges a branch, a document both sides changed is merged by the
three-way merge of `:spec-merge`, per section, list item, form field and
value, instead of line by line.

### The merge

Git calls the driver with the four files it passes a merge driver (`%O %A %B
%P`): `tomspecs :spec-merge-driver <base> <ours> <theirs> <path>`. The three
versions are merged as [The three-way merge](#the-three-way-merge) merges
them — list items by section id, form fields by name, values paragraph by
paragraph, embedded YAML by key — and the result is written into `<ours>`,
the file git takes as the merged one:

| What | How |
| --- | --- |
| The sides | Each read with its own model stamp; an empty side (a file added on both sides has no base) is an empty document. All sides populate one root. |
| The result | Written with the newer side's stamp, in the layout of ours where its values did not change, and read back before it is written: YAML that does not decode to the merged document is not written. |
| Marks | Change marks and their change-item tokens stay as each side wrote them; heading change ids are merged as sets. |
| Conflicts | A value both sides changed differently keeps its base, with a conflict block `X-<n>` carrying both, decided later as a review round's are (`tomAi_specDecideConflicts`). |
| The text fallback | A side that holds leftover conflict markers, names no root of the model, does not parse or carries a stamp the installed model does not read, or sides populating different roots: merged as text by `git merge-file`, conflict markers where the sides overlap, the reason on stderr. |

One line on stderr says what was merged: the values merged, the items added,
removed and moved, and the conflict blocks by id. Exit `0` clean, also a
text fallback that `git merge-file` merged without a conflict; `1` with
conflict blocks or with the text fallback's conflict markers, which leave the
file for a person to resolve before the merge is committed; `2` when
`git merge-file` could not run (its error on stderr, our side left
unmerged). Git takes every exit but `0` as a conflict.

### Registering the driver

The driver is registered per clone, by hand; nothing is installed globally
and nothing is scheduled. Each run takes `--repo <dir>` (any folder inside
the clone) and runs alone; `--json` prints its result as JSON.

| Option | What it does |
| --- | --- |
| `--install` | Adds `*.tomspecs.yaml merge=tomspecs` and `*.tomspecs.md merge=ours` to the clone's `.gitattributes` (commit it), and writes `merge.tomspecs.name`, `merge.tomspecs.driver = tomspecs :spec-merge-driver %O %A %B %P` and the `merge.ours` driver (`true`) into the local git config. Idempotent; a `merge.ours` driver another tool set is left as it is. |
| `--check` | Reports what is missing: the attributes, the local config (a registration in the global or system config is not the clone's and counts as missing), `tomspecs` on `PATH`; and whether the hook is installed. Exit `1` when something is missing (the hook is optional). |
| `--uninstall` | Removes the local config the driver wrote and its `post-merge` hook; `.gitattributes` is left as committed. |
| `--install-hook` | Writes the opt-in local `post-merge` hook that runs `--render-merged` after every merge. A hook that is not the driver's is refused (`hookExists`), never overwritten. |
| `--render-merged [--from <rev>]` | Regenerates the renditions of the `*.tomspecs.yaml` files added or changed between `--from` (default `ORIG_HEAD`) and `HEAD`. A document that does not read is skipped, named, and the run exits `1`. |

Renditions are never merged: `merge=ours` keeps our side of every
`*.tomspecs.md`, and the hook or `--render-merged` writes them again from the
merged YAML; commit them with the merge.

Refused, exit `2`: `notInGit` (`--repo` in no git repository), `hookExists`;
two runs in one call, a merge without the four files, or a run without
`--repo` are usage errors.

The merge is the runtime's `mergeThreeWay` (`tom_som_dart_runtime`), the one
`:spec-merge` runs; this command reads the files git passes and writes the
result.

## The take-in

```bash
tomspecs :spec-take-in \
  --release products/tom_uam/releases/1.5.0 \
  --from products/tom_uam/releases/1.4.1 \
  --base products/tom_uam/releases/1.4.0 \
  --impact products/tom_uam/releases/1.5.0/impact/impact_set.yaml \
  --report products/tom_uam/releases/1.5.0/take_in/1.4.1.md --json
```

A take-in merges another line's released release into a release in work, up
to the end of its Phase 3 (`tom_specs_release_cycles.md` §RCY-PAR-TAK); after
it, the release replays the other's results instead (`:spec-replay`). Each of
the three is a release folder: its release document `*.prm.tomspecs.yaml` and
its `documents/` (files of one root are fragments, assembled first).

### What a take-in writes

1. **The merge.** Each document of the release is merged three-way with the
   released one against the base's, as [the three-way merge](#the-three-way-merge)
   does, the release's own change marks accepted for the comparison and kept
   in the result.
2. **The marks.** Every change taken in is written as release change marks
   naming the **qualified items** of its section in the released folder: the
   heading change ids that section holds there, each qualified with the
   released version (`{#1.4.1:CHI-ITEM-2}`). An item the released release
   took in itself from a third release keeps its own qualifier
   (`1.3.2:CHI-ITEM-1`), so nothing is counted twice. A section naming no
   item takes its nearest ancestor's; with none, the change is written plain
   and reported so. The items join the heading change ids of the section the
   value belongs to; an item taken in carries them on its own heading, a
   removal on its list's.
3. **The conflicts.** A value both changed differently keeps the release's
   value, marks and all, followed by an `X-<n>` block naming `release` and
   `take_in`; the take-in subprocess asks each one, and the decision applies
   as a review round's does.
4. **The record.** The release document's `takenIn` gets an entry with the
   version and `--date` (default today).
5. **The checks.** The document-set checks (`:spec-sync-report`'s) run over
   the merged set; their findings are in the answer.
6. **The overlap report.** Every taken-in path is set against the release's
   impact set (`--impact`): each that meets a section it lists as *written*
   or *relied on* is reported with its document root and the kind of
   overlap, for the take-in subprocess to map to the steps to repeat. Without
   `--impact` (a release before its impact walk) the report says so and lists
   the taken-in paths only. `--report <file.md>` writes it as Markdown.

The changed documents (back to their fragments) and the release document are
written through the staged write (`--stage-folder`, kept; else beside each
file, removed), refused when a file moved since `--expected-revision
<file>=<rev>` or while the command ran; their renditions are regenerated.
`--dry-run` takes in and reports, and writes nothing. `--json` prints
`{version, alreadyTakenIn, changed, merges, marks, conflicts, checks,
overlap: {impactChecked, changedPaths, overlaps}, written, dryRun}`.

### The refusals of a take-in

Refused, exit `2`, nothing written:

| Code | When |
| --- | --- |
| `noBase` | The release is the initial development. |
| `pastPhase3` | `--phase` is above 3; the message names `:spec-replay`. The release document records no phase, so the phase is an argument. |
| `notReleased` | The release taken in is not `released`. |
| `wrongDirection` | Results flow forward only: an earlier patch or emergency of the same major into the minor in work, an emergency of the same line into the patch in work, an earlier major's line into the major in work. |
| `baseMismatch` | The base is not in the base chains of both releases, walked through their release documents and those of `--releases <dir>` (the product's release folders). |
| `prmInvalid` | A release document holds no release, or the merged documents do not form a set. |
| `revisionConflict`, `documentsMissing`, `prmMissing`, `impactInvalid`, `notEditable`, `verification` | As for the other commands. |

A version the release has taken in already answers `alreadyTakenIn` (nothing
new, exit `0`).

The decisions are the runtime's `takeIn` (`tom_som_dart_runtime`,
`lib/src/release/spec_take_in.dart`, on `mergeThreeWay` and the release mark
write path); this command reads the folders and writes the result.

## The replay

```bash
tomspecs :spec-replay \
  --items products/tom_uam/releases/1.4.1 \
  --onto products/tom_uam/releases/1.5.0 \
  --to products/tom_uam/releases/1.5.1 --version 1.5.1 \
  --releases products/tom_uam/releases
```

Past Phase 3 a release in work no longer takes in another line's release
(`tom_specs_release_cycles.md` §RCY-PAR-REP): its change items, not its edits,
run again as a new patch release on it once it is released. The release
received is recorded as an owed replay while the release is in work, and the
replay is set up at its release.

### What a replay sets up

`--items` is the other line's released folder, `--onto` the released folder
the patch is set up on. The new folder `--to` is created from `--onto` as
[`:spec-release-create`](#creating-a-release-folder) creates one: the
documents copied with their heading change ids stripped, the base's other
files copied, a new release document of kind `patch` with base the version of
`--onto` and its line (`--line` to name another), status `planned`. Its change
set holds one item per replayed item of `--items` — every item it did not drop
or move, or the items `--select` names (`CHI-ITEM-<n>`, repeatable or
comma-separated, each once, in the order named) — each with the title, the
category and the links to features, requirements and stages copied,
`replaces: <items version>:CHI-ITEM-<n>`, status `proposed` and no todo: the
process files the todos when it runs the items again. Its `replays` gets the
version of `--items`. The folder is staged (`--stage-folder`, kept; else
beside `--to`, removed) and renamed into place; `--dry-run` writes nothing.
`--json` prints `{folder, replayed, items, to, itemsFolder, ontoFolder,
dryRun, written, copied}`.

### An owed replay

```bash
tomspecs :spec-replay --owe \
  --release products/tom_uam/releases/1.5.0 \
  --items products/tom_uam/releases/1.4.1
```

When a release of another line is tagged while a release is past Phase 3,
the release in work records the debt: its release document's `owedReplays`
gets the version of `--items` and `--date` (default today). A version owed
already answers `alreadyOwed` and writes nothing. The release document and
its rendition are written through the staged write. Nothing is ever written
into a released folder: the debt is settled once some release document of
the product names the version in its `replays` (the runtime's
`owedReplayStates`), which the replay above does. `--json` prints `{version,
entry, alreadyOwed, release, date, dryRun, written}`.

### The refusals of a replay

Refused, exit `2`, nothing written:

| Code | When |
| --- | --- |
| `notReleased` | `--items` or `--onto` is not `released`. |
| `productMismatch` | The two are releases of different products. |
| `alreadyTakenIn` | The release replayed onto (with `--owe`, the release in work) took the version in already. |
| `wrongDirection` | Results flow forward only, as for a take-in. |
| `unknownItem` | A `--select` item is no item of `--items`, or one it dropped or moved. |
| `nothingToReplay` | No item is left to replay. |
| `kindRefusesCategory` | A replayed item's category is one a patch does not take; the item is named so it can be planned by hand. |
| `notInWork` | With `--owe`: the release is `released` or `withdrawn`. |
| `prmInvalid` | A release document holds no release. |
| `targetExists` and the release folder's refusals (`versionUsed` with `--releases`, `versionBump`, …) | As for `:spec-release-create`. |

The decisions are the runtime's `replay`, `oweReplay` and `owedReplayStates`
(`tom_som_dart_runtime`, `lib/src/release/spec_replay.dart`, on
`createReleaseFolder`); this command reads the folders and writes the result.

## The dependency update

```bash
dart run tom_specs_clitool:tomspecs :spec-dep-update \
  --prm products/tom_uam/releases/1.1.0/tom_uam.prm.tomspecs.yaml \
  --quests-root _ai/quests --owner-quest tom_uam \
  --blueprint products/tom_uam/releases/1.1.0/documents/tom_uam.sbp.tomspecs.yaml \
  --integration products/tom_uam/releases/1.1.0/documents/tom_uam.iis.tomspecs.yaml \
  --plan-out ztmp/dep_update.plan.json
```

The dependency update keeps a release's dependency changes (the `PRM`'s
`DEPCH`, `tom_specs_release_cycles.md` §RCY-DEP-ENT) level with the todos
filed for them (`tom_specs_release_cycles.md` §RCY-DEP-BAC,
`tom_specs_release_cycles.md` §RCY-DEP-UPD). `tomspecs` writes only the
`PRM`; everything on the todo side is a **plan** the extension applies through
its todo writers, which know ids, locks and events. One run:

1. **Files** what is to be filed: every entry not withdrawn and with nothing
   filed gets its todos in the plan's `create` list, always in the owner's
   quest (`--owner-quest`), per provider kind (the entry's `spec.form`). An
   entry a later release needs (`spec.neededBy.release`) is filed too, but
   its todos take no `due` from this release's phase dates: its phases are
   that release's.
2. **Back-syncs** every filed todo into its entry: its status, its flow
   status, its `due` (the provider's expected availability) and, for a
   candidate, the provider release that took it with that release's status.
3. **Double-checks** both sides, as `:spec-dep-check` does
   ([`doc/process_checks.md`](process_checks.md#checking-dependencies-against-the-todos)),
   on the `PRM` as it is after the writes.
4. **Writes the planning state** into the entries (dependency change 1.2 on):
   `spec.generated`, `spec.state`, `spec.plannedAvailability`,
   `spec.providerRelease`, `spec.providerReleaseStatus`. The write goes through
   `setEmbedded` and the staged write; it carries no change mark. The change
   items' statuses are not written: the `PRM` is their record, and no status
   of theirs follows from a todo (the release writes `delivered`).
5. **Proposes the rest** for a person and applies none of it.

### What is filed, per provider kind

| Form (`spec.form`) | Provider kind | `create` (roles) | `place` |
| --- | --- | --- | --- |
| `candidate` | Internal, TomSpecs | `candidate`: category A, the interface extract as its body, `due` from the date of its `byContract` phase. | `candidatesGroup`: a reference todo to it in the provider product's candidates group, through its candidates write path. |
| `change` | Internal, other process | `group`, once per provider and release (`phases`: one per synchronization point with the provider, by position, each member in the first one at or after its `byContract` phase), and per entry a `change` member with its interface body, `due` from its `byImplementation` phase. An entry whose provider has a filed group gets only its member, into that group. | `questMaster`: a reference todo to the group in the partner's quest, delivered as a request to its quest master. |
| `fork` | Open source | `change` (our fork's change, the body), `pullRequest` (`user_action`, flow `pull-request`), `recheck` (`due` from the `byImplementation` phase with a reminder a week before; without a date a weekly reminder). | — |
| `negotiation` | External, influenceable | `negotiation` (`user_action`, the proposed interface as its body, flow `negotiation`). | — |
| `product` | External product | `watch` (a monthly reminder), and `request` (`user_action`, `optional`: the extension asks before creating it). | — |

Every created todo has the plan's `key` (`DEP-<n>/<role>`, a group
`group/<provider>`), the quest and file it goes into, the id stem of the
release (`stem`, `uamdep110` for `tom_uam@1.1.0`; the extension generates each
id from it), `source: tomspecs:<prm>#DEP-<n>`, its processes with the owner's
tracking flow `tracking@<owner quest>` first, and
`on_event: [{when: status, action: dependency_update}, {when: flow, action:
dependency_update}, {when: member_added, action: dependency_update}]`.
`primary` marks the todo whose state the entry follows.

The interface extract is the section the entry names in `--integration`, as a
fragment of type `application/vnd.tom.tomspecs.fragment+yaml`: a `fragment:`
header (source file, section path, model stamp, the commit `git rev-parse`
reads, the entries referenced, the ids no document holds as `external`) and
the section with the entries it references, one level deep — the extract
`:spec-sync-check` writes. Without `--integration` todos are filed without a
body.

An entry the integration specification does not hold is taken from another
document of the release (SOM §12.9): every `*.tomspecs.yaml` beside
`--integration`, `--blueprint`, and each `--document <file>`, read as one set
(a folder whose files form no set, or hold one that does not read, leaves the
named files alone; named files that form none are refused, `setRefused`). The
first document that holds the id gives the entry, the Blueprint looked in last:
a Phase 3 document holds the full entry of an id the Blueprint summarises. The
body is then a YAML stream: the interface's own fragment, its header listing
the other documents (`documents`), and after a `---` line one fragment per
other document, in the set's order, each of its own root with its own header —
its `source` file, the section it serves (`referencedBy`), its model stamp and
commit, and the entries it holds (`referenced`). `external` lists only the ids
no document holds. The dependency check compares a body's first fragment with
the section; the later ones only carry the entries to the provider.

`--prm-source` is the `PRM` as a `source` names it (default: `--prm` relative
to `--root`, the folder holding `_ai`). `--phase-date phase<n>=<date>` gives
our phases their dates; a phase without one files no `due`.

### The entry's state

| State | When |
| --- | --- |
| `withdrawn` | The owner cancelled the entry (its status `cancelled`). Every todo filed for it gets the tracking flow `withdrawn` (`update`) and the provider's quest master a message (`messages`). |
| `to-file` | Nothing is filed. |
| (kept) | No filed todo is live (one was deleted): the recorded state stays, and a `todoDeleted` proposal asks. |
| `refused` | A filed todo failed or was cancelled, or its flow is `refused` or `rejected`. |
| `available` | A candidate's provider release is `released`; for the other forms every filed todo that does the work is completed. |
| `in-work` | A candidate's provider release is `inWork`; for a change or a fork a filed todo is in progress or completed. |
| `agreed` | A candidate is taken into a provider release (its `change_item`); for the other forms a flow at `agreed`. |
| `accepted` | A flow at `accepted`. |
| `filed` | Otherwise. |

The work todos are an entry's filed todos other than its group; for a form
other than `change` only the first (the primary). `spec.plannedAvailability`
is the latest `due` of the live work todos (else what was recorded). A
candidate's provider release is read from its `change_item`
(`<product>@<version>#…`); its status from the provider's `PRM`: one given with
`--provider-prm`, else the `PRM` in `<root>/<specRoot>/releases/<version>/`
(its `documents/`, or the folder itself), `specRoot` being the provider's
product folder. A release whose `PRM` is not found keeps the status recorded.

**Derived, never written** (`derived`): a feature is takeable when every
entry it needs (by `neededBy.features`, or through a change item that links it)
is `agreed`, `in-work` or `available`; a stage is ready when every feature of
it (the change items naming it, its `includedFeatures` in the Blueprint) is
takeable and every entry it needs directly is agreed.

### Proposals

| Kind | From | `concerns` | `options` |
| --- | --- | --- | --- |
| `interfaceChanged` | `depBodyDrift` `theirs`, `both` or `unknown`: the provider edited the body. | `text` | `adopt`, `keep` |
| `negotiationOutcome` | The same on a todo whose negotiation ended `agreed` or `modified`: the agreed interface differs from ours. | `text` | `adopt`, `keep` |
| `bodyRefresh` | `depBodyDrift` `ours`: our section changed since the body was filed; the refreshed body goes to the provider as a proposal. | `text` | `send`, `keep` |
| `memberAdded` | `depAddedTodo`: the provider added a member to a filed group that nothing attributes to an entry (see below); `group` names the group. | `todo` | `newEntry`, `addToEntry`, `ignore` |
| `todoDeleted` | `depRefDeleted`: a filed todo was deleted. It is never refiled on its own. | `todo` | `refile`, `markRefused` |

Each carries both versions side by side (`ours`: the current extract or the
filed todo; `theirs`: the todo's body or the added todo). `update` sets only
what the owner holds on a filed todo — its tracking flow, and the `source` of
an entry that moved here from another `PRM` of the product (it keeps its
filed todos) or of a member placed under its entry — never the provider's title, description or body.

**The tracking flow** of a filed todo takes its entry's state mapped onto the
flow's statuses (`tracking.flow.yaml`: filed, accepted, in-work, delivered,
refused, withdrawn): `agreed` is `accepted`, `available` is `delivered`,
`to-file` writes nothing. **A group is never an entry's todo**: the group the
update files for a provider's `change` entries is listed by the first of them
but shared; its tracking status is derived from every entry its members serve
— `withdrawn` when every entry is, `refused` when every one left is,
`delivered` when every one left has ended, `in-work` while one is in work or
delivered, else `accepted` or `filed`.

**Placing added members.** A todo of a listed group, or listed under an entry,
is attributed to its own entry, in this order: its `source` (an entry of this
`PRM`; a `tomspecs:` source naming another document leaves it alone); the todo
whose work filed it (`filed_by.todo`) when that is an entry's filed todo; the
one entry its `blocked_by` / `dependencies` name a todo of. Attributed todos
count in turn for the todos filed by or linked to them. An attributed todo is
added to its entry's `generated` (a planning write), moved there when listed
under another entry, and gets the entry's `source` (`update`). Only a member
nothing attributes is a `memberAdded` proposal.

### The plan and the applied record

`--plan-out <file>` writes the plan as JSON: `format`
`dependency-update-plan`, `formatVersion` `1.0`, `release`, `prm`,
`ownerQuest`, `idStem`, `create`, `update`, `place`, `proposals`, `messages`,
`derived`, `prmWrites` (`{entry, field, old, new}`: what this run wrote) and
`check` (`{outcome, findings}`). Every entry of `create`, `update` and `place`
names its quest and file. Its JSON Schema,
`schemas/dependency-update-plan/1.0/dependency-update-plan.schema.json`
(`$id`
`https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/dependency-update-plan/1.0/dependency-update-plan.schema.json`),
is bundled with `tomspecs`, and every plan is checked against it before it is
written.

`--applied <file>` takes the extension's record of what it created
(`$defs/applied` of the same schema): `{format: dependency-update-applied,
created: [{key, entry, todo, flow?, flowStatus?, status?}]}`. The created
todos are written into their entries' `spec.generated` (in plan order, the
primary first), and the update runs again — back-sync, check, writes — so its
plan's `create` no longer lists them. Running the command again after a
proposal is applied re-checks.

### Writing and refusals

The `PRM` and its rendition are written through the staged write
(`--stage-folder` keeps the staged copy), only when a value changed;
`--dry-run` writes neither the `PRM` nor the plan. `--json` prints `{release,
revision, newRevision, written, dryRun, plan}`. Refused, exit `2`, nothing
written:

| Code | When |
| --- | --- |
| `embeddedParse` | The dependency changes do not read as YAML (a block a person edited); the line is named. |
| `embeddedSchema` | The dependency changes read, but are no list of entries. |
| `revisionConflict` | The `PRM` moved since it was read (`--expected-revision`), or while the command ran. |
| `appliedInvalid` | The applied record is of another format, names an entry the `PRM` lacks, or a created todo without its entry or todo. |
| `planInvalid` | The plan does not meet its schema (a defect of the command). |
| `setRefused`, `prmInvalid`, `unreadable` | As for the other release commands. |

The decisions are the runtime's `planDependencyUpdate` and
`applyDependencyUpdate` (`tom_som_dart_runtime`,
`lib/src/release/spec_dep_update.dart`, with a byte-identical TypeScript
port); this command reads the files and writes the result.

## The candidates sync

```bash
dart run tom_specs_clitool:tomspecs :spec-candidates-sync \
  --blueprint tom_uam/releases/1.1.0/documents/tom_uam.sbp.tomspecs.yaml \
  --quests-root _ai/quests --quest tom_uam --product tom_uam \
  --prm tom_uam/releases/1.0.0/tom_uam.prm.tomspecs.yaml \
  --plan-out ztmp/candidates_sync_plan.json
```

A product's candidates group holds what its releases may take
(`tom_specs_release_cycles.md` §RCY-CAN-GRP). Its source *the
specification's open scope* is kept level by this command
(`tom_specs_release_cycles.md` §RCY-CAN-PRO): it reads the release's working copy of the Solution
Blueprint (`--blueprint`), the product's release documents (`--prm`,
repeatable: the released ones and the one in work) and every quest's todo
files (`--quests-root`, with
`tom_todo_model`, archived and deleted siblings included), and writes a plan
the extension applies through its todo writers (`tomAi_syncSpecTodos`). It
writes nothing else.

### What becomes a candidate

- **Every deferred feature** (`DFSCP`, the scope's deferred items), unless
  it is a feature of the register: a deferred item whose `feature` names a
  feature (`FPE-…`) is no candidate of its own while that feature is one. The
  feature's candidate then carries the deferred item's text (*Deferred item
  `<id>`: …*) and its dependency changes. When the feature is delivered or in
  the scope of the release in work, the deferred item follows it. Linked to a
  feature outside the stage plan, it stays a candidate. A `feature` naming no
  feature of the register is the finding `unknownFeature`, and the item stays
  a candidate.
- **Every feature of the stage plan** (`FPE` with a target stage — its
  `targetStage`, else the stage whose `includedFeatures` names it) whose
  target stage no released `PRM` delivered (`stagesDelivered`), that no
  released `PRM` delivered (its delivery status `Delivered`, or a change item
  linking it that is `delivered` or recorded delivered), and that no release
  in work has in its scope: the delivery record of a `PRM` with status
  `inWork` lists the feature (`FEDLST`) with any status other than `Not in
  this release` (compared ignoring case, spaces and punctuation). Such a
  feature is taken by that release, so its candidate is cancelled with the
  note *it is in the scope of `<product>@<version>`, in work*. A feature in
  no stage is not a candidate.

They are grouped as DP-part-dependency-sync-3 decided: one group per stage,
its features as members, and one group for all deferred features, all inside
the product's candidates group (`group_kind: candidates`). A new candidate
gets the feature's headline as its title, a description from the feature
entry (a feature's description; a deferred feature's description, target
phase and deferral reason), `source: tomspecs:<blueprint>#<feature id>`
(`<blueprint>` is `--blueprint` relative to `--root`, or
`--blueprint-source`), `product`, category C and the candidate process
`candidate@<product>` at `accepted`. New todos go into
`candidates.<quest>.todo.yaml` under the id stem `<product>cand` (`tom_uam` →
`uamcand`).

### One way, and what is left alone

- **Specification to todo:** a changed feature updates its candidate's
  title and description, and a Blueprint of the next release folder its
  `source`. A feature whose target stage changed moves to that stage's
  group. Nothing else of a todo is written.
- **Back from the todo** only what planning wrote: a candidate with a
  `change_item`, or one inside a group with one (a stage taken with its
  group), has been taken into a release. It is never touched, moved or put
  back, and its feature gets no new candidate. A completed candidate is left
  alone too.
- **Removed, delivered or in work:** a feature removed from the
  specification, out of the stage plan, delivered, or in the scope of the
  release in work gets its candidate cancelled with a note
  (`Cancelled by the candidates sync: …`), never deleted. A group left without
  an open member is cancelled the same way.
- **Blocked:** the dependency changes of the product's releases given with
  `--prm` (a withdrawn release's left out) name what waits for them in
  `neededBy`: a feature in `features`, a stage in `stages` (every feature
  whose target stage it is), a deferred item in `deferred`. The Blueprint
  names none. An entry's generated todos (`generated`) that are not
  completed or cancelled go into the candidate's `blocked_by`, and the
  candidate is `blocked`; when they are done, the next sync clears
  `blocked_by` and sets it `not-started` (the blocked-todo mechanism does the
  same on its own). An entry with no generated todo yet is the finding
  `unfiledDependency`, naming it `<product>@<version>#DEP-<n>`.

A second run on an unchanged specification plans nothing.

### The plan

The plan is JSON `candidates-sync-plan/1.0`, checked against
`schemas/candidates-sync-plan/1.0/candidates-sync-plan.schema.json`, which
`tomspecs` bundles:

| List | Each entry |
| --- | --- |
| `ensureGroups` | A group to create: `key` (`candidates`, `stage/<stage id>`, `deferred`), `kind`, quest, file, title, description, `source`, and the group it belongs in. The candidates group comes first, made through the candidates write path. |
| `create` | A candidate: `key`, the feature (`item`), quest, file, title, description, `source`, `product`, `category`, its `group` (a key above or a filed group), `status` (`not-started` or `blocked`), `blocked_by`, `processes`. |
| `update` | The fields to set on a filed candidate or group (`title`, `description`, `source`, `blocked_by`, `status`), with its quest, file and source. |
| `move` | A filed candidate or group to move: `from` and `to`. |
| `cancel` | A todo to cancel with its `note`. |
| `findings` | `unfiledDependency`, `unknownStage` (a target stage the stage plan does not have), `duplicateCandidate` (a second live candidate of one feature, not kept level). |

`--plan-out` writes the plan; `--json` prints `{blueprint, quest, product,
written, plan}`; without it a summary line and a line per entry. Exit `0`
without findings, `1` with findings, `2` on bad usage or a refusal:
`notBlueprint` (the file holds no Solution Blueprint), `setRefused`,
`prmInvalid` (a `--prm` without a release document), `planInvalid` (a defect
of the command).

The decisions are the runtime's `planCandidatesSync`
(`tom_som_dart_runtime`, `lib/src/release/spec_candidates_sync.dart`, with a
byte-identical TypeScript port); this command reads the files and prints the
plan.
