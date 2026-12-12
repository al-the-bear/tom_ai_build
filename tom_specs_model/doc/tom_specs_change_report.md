# TomSpecs Change Reports — The Record of a Release's Changes

**Quest:** tom_specs
**Status:** Normative — the authority for the change report format; implemented for the round report (`tomspecs :spec-round-end`)
**Audience:** the tools that write and read change reports; reviewers and agents that read them

---

## CRP-DOC About This Document

### CRP-DOC-PUR Purpose

A release marks every change it makes to its documents and removes the marks
at the end of each review round, so the documents never accumulate history
(`tom_specs_release_cycles.md` §RCY-MRK-RND). What the round changed is kept
in a **change report** beside the documents. This document states the
format of that report: where it is written, what it holds, the schema it is
checked against, and how the changes in it are found and attributed.

The release model itself — when a round ends, what a change mark is, what the
release change report is made of — is `tom_specs_release_cycles.md`
§RCY-MRK; the mark notation is `SOM §11.9.3` (release change marks) and the
heading change ids `SOM §11.2`. This document cites them and does not restate
them.

### CRP-DOC-KND Two Kinds, One Format

| Kind | Written by | Compares |
| --- | --- | --- |
| `round` | `tomspecs :spec-round-end`, at the end of every review round of a release in work | the documents at the round's start commit with the documents as they stand at its end |
| `base-to-release` | `tomspecs :spec-release-report`, at the release (`tom_specs_release_cycles.md` §RCY-MRK-REP) | the base release's documents with the release's |

Both use the same DocSpecs schema and the same embedded schema; the kind is
the first field of both. A report that lists the dependency update's planning
writes (CRP-CMP-PLN) declares `change-report/1.2`, which adds their section
`PLANNING`; every other report declares `change-report/1.0`. A base-to-release report attributes each change by
the change ids of the heading it is under, since its marks were removed
round by round; an initial development's compares against nothing and
names its base `-`.

The release's change report is a folder of them: its round reports in order,
the base-to-release report, the generated artefacts and an **index**
(`index.md`, kind `release`). The index declares `change-report/1.1`, which
adds to `1.0` the kind `release` and the index's sections `FILES` (the files
in order), `COMPLETENESS` (the changes from the base no round report covers,
`escapedChange`) and `ARTEFACTS` (what the generated artefacts cover); it has
no `SECTIONS` or `CHANGES`. The folder and each file: `tom_specs_clitool`'s
`doc/release_tools.md`, § The change report of a release.

A release's round reports are read back as its history: `tomspecs
:spec-section-history` follows one section through them (by its path and
its section-id chain, the `chain` each changed section and change records)
and writes the section at the release's base with every change of the
release marked, then round by round (`tom_specs_clitool`'s
`doc/release_tools.md`). It reads the embedded section and the changed
sections' parts as they stood and stand, so those are the report's contract
with its readers as much as with the gate.

---

## CRP-FIL The File

### CRP-FIL-LOC Where It Is Written

A round report is written into the review's **step folder**, one file per
round for all documents of the release: `<step folder>/<round>.change-report.md`,
the round named `round-<n>` (`--round <n>`), by default after the step
folder. A round that has a report already is refused (`reportExists`): a
round is ended once.

### CRP-FIL-SCH Its Schemas

| What | Schema | Owner and source |
| --- | --- | --- |
| The Markdown document | DocSpecs `change-report/1.0` (`<!-- docspec: change-report/1.0 -->` on its first line) | `tom_specs_clitool`, `schemas/change-report/1.0/change-report.1.0.docspecs-schema.yaml`, bundled in the `tomspecs` binary |
| A release's index | DocSpecs `change-report/1.1`, the `1.0` schema with the kind `release` and its sections | `tom_specs_clitool`, `schemas/change-report/1.1/change-report.1.1.docspecs-schema.yaml`, bundled in the `tomspecs` binary |
| A report with planning writes | DocSpecs `change-report/1.2`, the `1.1` schema with the section `PLANNING`, its `CHANGES` checked against JSON Schema `1.1`; every `1.0` and `1.1` document is a valid `1.2` document | `tom_specs_clitool`, `schemas/change-report/1.2/change-report.1.2.docspecs-schema.yaml`, bundled in the `tomspecs` binary |
| Its embedded section `CHANGES` | JSON Schema `change-report/1.0` (`$id` `https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/change-report/1.0/change-report.schema.json`), and `1.1` (`…/change-report/1.1/change-report.schema.json`), which adds the planning writes; every `1.0` value is valid under `1.1`, against which a report is read back. Media type `application/vnd.tom.tomspecs.change-report+yaml` | `tom_specs_clitool`, `schemas/change-report/<version>/change-report.schema.json`, bundled in the binary and published into `tom_binaries` with the clitool's release |

The report is checked against both before it is written; a report that does
not pass is a defect of the writer and is refused (`reportInvalid`).

---

## CRP-STR The Document

### CRP-STR-SEC Its Sections

```text
<!-- docspec: change-report/1.0 -->
# <!--[CHANGE-REPORT]--> Change Report <round>: <product> <version>
## <!--[REPORT]--> Report                      the release, the round, the commits (a form)
## <!--[SECTIONS]--> Changed Sections          one subsection per changed section
### <!--[CS-<n>]--> <document>: <section-id chain>
#### <!--[START-<n>]--> At the Round Start     the section as it stood (fenced markdown)
#### <!--[NOW-<n>]--> Now                      the section as it stands (fenced markdown)
## <!--[PLANNING]--> Planning Writes          (1.2) the dependency update's planning writes
## <!--[CHANGES]--> Changes                    the embedded YAML: every change as data
```

- **`REPORT`** is a form: `Kind` (`round` or `base-to-release`), `Product`,
  `Version`, `Round`, `Step` (left out when none is named), `FromCommit`,
  `ToCommit` (the commit the round ended at, `HEAD` when the report was
  written — the next round starts there), `Documents` (the documents
  compared) and `Summary` (the counts of changes, sections and unattributed
  changes, and of planning writes when there are any). A base-to-release report names its `Base` instead of the round.
- **`CS-<n>`**, one per changed section, in the order of its first change:
  a form with `Document`, `Path` (the section's document path),
  `ChangeItems` (`-` when none), `Unattributed` (a count) and `Changes` (each
  change in words, its change items in brackets, `unattributed` where it
  is).
- **`START-<n>`** and **`NOW-<n>`** hold the section's own part of its
  document's Markdown rendition (SOM §11): its heading with the key-value
  region — the heading change ids included — and its own body up to the next
  heading, every marker as written, in a fenced `markdown` block. A section
  without a heading of its own (an item of a record table) shows the part of
  its nearest heading. `START` is left out for a section the round added,
  `NOW` for one it removed.
- **`PLANNING`** (`1.2`, only when there are any) lists the dependency
  update's planning writes (CRP-CMP-PLN), one line each: the document, the
  entry's address, the place, and the value before and after.
- **`CHANGES`** is the embedded YAML section (CRP-DAT).

### CRP-STR-CHN The Section-Id Chain

A changed section is named by its **section-id chain**: the ids of the
headings from the document's root down to it, joined by ` > `
(`SBP > REQS > FRE-REQU-LST > FRE-REQU-1`), as the rendition writes them —
a list item by its section id. An item without a heading of its own adds its
id to its nearest heading's chain.

---

## CRP-DAT The Embedded Section

### CRP-DAT-TOP The Report's Fields

| Key | Value |
| --- | --- |
| `kind` | `round` or `base-to-release` |
| `product`, `version` | the release |
| `round`, `step` | the round (`round-2`) and the review's step folder or null; `round` is required with `kind: round` |
| `fromCommit`, `toCommit` | the commits compared; required with `kind: round` |
| `base` | with `kind: base-to-release`: the base release's version |
| `documents` | the documents compared, by name (a fragmented document by its first fragment's file name) |
| `summary` | `changes`, `sections`, `unattributed`: counts; `planningWrites` (1.1) when there are any |
| `changes` | every change (CRP-DAT-CHG), document by document |
| `planningWrites` | (1.1, only when there are any) every planning write (CRP-CMP-PLN): `document`, `path` (the embedded member's), `section` (`DEPCH`), `key`, `address`, `pointer`, `kind`, `old`, `new` |

### CRP-DAT-CHG A Change

| Key | Value |
| --- | --- |
| `document` | the document |
| `path` | the value's document path now (an item's; a list's for an order), the earlier path for a removal |
| `fromPath` | the same place's path at the start; null when added |
| `section` | the path of the section whose heading change ids record the change (SOM §11.2): a body's parent, a headline's, `codeSpec`'s and `units`' own section, an item's own path |
| `chain` | the section's section-id chain |
| `kind` | `added`, `removed`, `changed` |
| `what` | `content`, `formField`, `headline`, `codeSpec`, `units`, `item` (added or removed with everything under it), `itemId` (a kept item's section id changed), `order` (a list's kept items in another order) |
| `field` | a form field's name; `@headline`, `@codeSpec`, `@units`; else null |
| `sectionId` | an item's section id, else null |
| `changeItems` | the change items the change serves (CRP-CMP-ATT) |
| `unattributed` | whether the change was made without a mark (CRP-CMP-ATT) |
| `old`, `new` | the text before and after as written, marks included; null when added or removed; for `itemId` the two ids, for `order` the two orders of section ids, comma-joined |
| `embedded` | for an embedded value: its changes as data (CRP-DAT-EMB) |

### CRP-DAT-EMB Embedded Values

An embedded value (rule 7 of SOM §11.3) changes as data, not as text: its
changes are listed by entry. Entries of a list with an item key are matched by that key: an
entry of one side only is `added` or `removed` whole (`pointer` empty), a
matched entry is compared place by place. A place is a mapping's key; a list
that is not keyed is compared whole, as a scalar is. Each change carries
`kind`, `key` (the entry's item-key value), `address` (`<SECTION-ID>#<key>`,
`DEPCH#DEP-2`), `pointer` (a JSON Pointer inside the entry, `/spec/form`),
`old` and `new` (any JSON value), and (1.1) `planning: true` for a planning
write of a value that holds other changes too (CRP-CMP-PLN).

---

## CRP-CMP How the Changes Are Found

### CRP-CMP-VAL Value by Value

The two versions of each document — matched by their root, each assembled
from its fragments first — are compared value by value, never as whole
texts:

- **List items** are matched by their section id (stored, else the
  positional id their list's pattern gives them — the id the YAML and the
  rendition show), then an unmatched item by its path. An item of one side
  only is one change; the values under it are not listed again.
- **Values** of the matched items and of every other section are compared
  one by one: content values, form fields by name, headlines, `codeSpec`,
  `units`. An empty value is no value. Heading change ids are the record of
  a change, never a change.
- **Reading a value.** A value is compared as the release has it: every
  release change mark accepted, every review mark rejected, every comment,
  question and conflict block removed (SOM §11.9). A reviewer's proposal,
  an answer or a comment is review state, not a change of the specification.

### CRP-CMP-ATT Attribution

Each change names the change items it serves, and is **unattributed** when
it was made without a mark (`tom_specs_release_cycles.md` §RCY-MRK-RND):

| Change | Change items | Unattributed when |
| --- | --- | --- |
| a text value (content, form field, headline) | the tokens of its release change marks | its text with every mark rejected differs from its text at the round start with every mark rejected |
| an embedded value | its marks' tokens and its section's heading change ids | a prose string (`contentMediaType: text/markdown`) changed without a mark, or another key changed while the section's heading holds no change id |
| an item added | its own heading change ids | its heading holds none |
| an item removed | its list's heading change ids | the list's heading holds none |
| an item's section id, `codeSpec`, `units` | the section's heading change ids | the heading holds none |
| an order | the list's and its items' heading change ids | none of them holds one |

An unattributed change is recorded, and the round goes on; the gate lists it
as a finding. The initial development marks no change
(`tom_specs_release_cycles.md` §RCY-MRK-BND): its rounds end with a round
report too — its release report holds them — and no change in it is
unattributed.

### CRP-CMP-PLN Planning Writes

The dependency update (`tom_specs_release_cycles.md` §RCY-DEP-UPD) writes the
planning state of the release document's dependency changes on its own, with
no mark. Such a write is no change of the specification:

- **What one is.** A change of an entry of the dependency changes (`DEPCH`,
  media type `application/vnd.tom.tomspecs.dependency-changes+yaml`) confined
  to its planning places — `spec.generated`, `spec.state`,
  `spec.plannedAvailability`, `spec.providerRelease`,
  `spec.providerReleaseStatus` — the entry's other fields unchanged. An entry
  whose interface (or anything else) changed too, or one added or removed
  whole, holds no planning write: all its changes are changes.
- **Where it goes.** Into the report's `planningWrites` and its section
  `PLANNING`, never into the attribution: it is never unattributed. A value
  holding nothing but planning writes is no change and changes no section;
  one holding other changes too stays a change, its planning writes marked
  `planning` in its `embedded` list.
- **The release report** carries them through: the round reports as they
  were written, its base-to-release report listing those from the base, and
  its index counting them per file. Not being changes, they are never an
  escaped change.

The change items' statuses are not among them: the update writes none.

### CRP-CMP-RMV Then the Marks Go

Once the report is written, every release change mark in the release's
documents is removed — its change kept, the new text staying — and the
documents and their renditions are written back. The review marks without a
change-item token stay (a proposal is decided by its review), and the
heading change ids stay for the whole release
(`tom_specs_release_cycles.md` §RCY-MRK-HDG). Removing marks is no change of
the release and is never marked.
