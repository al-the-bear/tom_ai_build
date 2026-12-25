# Validating a project's spec document

`tomspecs :spec-validate` checks one TomSpecs document — a project's
`*.tomspecs.yaml`, or its SOM-rendered `*.tomspecs.md` — against the object model the
package ships, on three tiers. A project needs no runner of its own.

## Running it

```bash
dart run tom_specs_clitool:tomspecs :spec-validate path/to/project.sbp.tomspecs.yaml
dart run tom_specs_clitool:tomspecs :spec-validate path/to/project.sbp.md
dart run tom_specs_clitool:tomspecs :spec-validate doc.tomspecs.yaml --markdown-out doc.md
dart run tom_specs_clitool:tomspecs :spec-validate doc.tomspecs.yaml --json
```

| Option | Meaning |
| --- | --- |
| `--root <type or section id>` | The document root. Default: detected — the key under `document:` in a YAML file (`SBP D00SolutionBlueprint`), the id of the title heading in a markdown rendition (`# <!--[SBP]--> …`). Every one of the fourteen roots is accepted. |
| `--assembled-out <file>` | Write the assembled document as a `*.tomspecs.yaml` — with one input, that document re-encoded. |
| `--markdown-out <file>` | Also write the document's markdown rendition — the text the schema tier checks, in the table layout (SOM §11.4, §11.5). |
| `--json` | One JSON report on stdout instead of the text report. |

Exit codes: `0` all three tiers clean, `1` at least one finding, `2` bad usage
(no document, an unknown `--root`, a file that is not YAML).

## A document in fragments

A document authored in parallel is often several files — each a complete
`*.tomspecs.yaml` (or rendered `*.tomspecs.md`) of the **same root**, holding a subset of
the sections. Validated alone, a fragment reports every reference into another
fragment as `danglingReference`; those findings are not real. Give all the
fragments at once:

```bash
dart run tom_specs_clitool:tomspecs :spec-validate part_a.tomspecs.yaml part_b.tomspecs.yaml \
    --assembled-out whole.tomspecs.yaml
```

Each fragment is decoded, then they are assembled (SOM §12.9) and the schema
and instance tiers judge the assembly. Assembly is **refusing**: a place two
fragments both write — a content path, a form field, a list — is a decode-tier
`overlap` finding naming the place and every fragment that writes it, and then
the other tiers do not run. Two fragments may fill different fields of one form.
`--assembled-out` writes the assembled document; fragments of different roots
are bad usage (exit 2).

## The three tiers

They ask disjoint questions, so all three run every time; a tier that cannot
run — schema and instance after a failed decode — is reported as not run, and
the document does not pass.

| Tier | Question | What reports it |
| --- | --- | --- |
| `decode` | Does the file load against the model? A YAML key the model does not have, a markdown block that resolves to no section. | `SpecDocument.fromYaml` / `SpecDocument.fromMarkdown` |
| `schema` | Is the document **complete**? Required sections and required form fields, against the generated DocSpecs schema of its root (SOM §13). | `DocSpecsValidator` over the rendition |
| `instance` | Are its **values** valid? Field kinds, enum values, list minima, references into registries, and the link checks of the document — derived values, summaries, link ends, `@SameAs` copies (SOM §9, phases 9 and 10). | `validateDocument` |

Neither of the last two implies the other. Removing a required form field moves
the schema tier and not the instance tier — an absent value is not an invalid
one — and a reference into an empty registry passes the schema tier and fails
the instance tier. That is why both run.

## Warnings beside the tiers

Two things are reported as warnings, on stderr as `WARNING  [code] location:
message` with a count line on stdout. A warning never fails the run and never
changes the exit code (SOM §9, *Warnings beside the tiers*):

- `deprecatedField` — a filled form field the model declares deprecated; the
  message says where its value belongs now.
- `preambleProse` — a form whose preamble, the free text before its first
  field, holds prose beside its review annotations. Prose there is legal: it
  may say what no field holds, or qualify what the fields say. The warning says
  the form says more than its fields, so the prose is read with them.

## Reading the report

The text report names the root and schema, writes each finding to stderr as
`TIER [code] line location [sectionId]: message`, and ends with one count per
tier:

```text
spec-validate doc.tomspecs.yaml — root D00SolutionBlueprint (SBP), schema solution-blueprint
SCHEMA   [missingRequiredField] line 1213 SBP/informationAndDataModel/dataModel/DAENT-ENTI-LST-1/DAENT-CLAS [DAENT-CLAS]: required form field "aggregateRoot" of "daent-clas-form" is missing
decode   0 finding(s)
schema   1 finding(s)
instance 0 finding(s)
spec-validate: 1 finding(s) — decode 0, schema 1, instance 0
```

A schema finding's line is a line of the **rendition**, not of the YAML; write
it out with `--markdown-out` to follow it. Its location is the **document
path** of the section that line belongs to, which is what an editing tool
takes: a section id alone repeats across a document (every entity has a
`DAENT-CLAS`), so the id is shown beside the path rather than instead of it.

The `--json` report (format `spec-validation`, version 1) has the shape
`tomspecs :codespecs-validate --json` uses, so a tool reads both the same way: `inputs`,
`root` (type, section id, title, schema id), `passed`, `summary`, `tiers` (per
tier whether it ran and its finding count), `notRun`, and `violations` — per
finding its `tier`, `code`, `severity`, `file`, `line`, `location` (the
document path), `sectionId` (a schema finding's section id) and `message`.
`warnings` lists each warning with its `code`, `severity` `warning`,
`location` and `message` (a deprecated field also its `field` and `value`).

## What it checks against

The model and the fourteen DocSpecs schemas embedded in `tom_som_dart_v0`, at
the version this package resolves. A document written against a newer model
than the one installed reports keys the model does not have; upgrade the
package rather than editing the document.
