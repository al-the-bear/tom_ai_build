# TomSpecs Model Rules

**Quest:** tom_specs
**Status:** Normative. The single authority for how a class in the
`tom_specs_model` Dart package is written.
**Audience:** Anyone extending the `tom_specs_model` object model, authoring or
reviewing `@SectionId` / traceability annotations, running the CLI tooling, or
reading a generated outline.

---

## 1. Purpose and scope

This document is the **single, complete answer to "how do I write a class in
`tom_specs_model`"** — how a model class must be written, how section ids are
formed, what the annotations mean for the author, how the outliner renders the
result, and what the surrounding tools do with it. It is deliberately layered:

- **Authoring rules are detailed here.** The universal section structure, the
  legal member shapes, the field classification, the form-decomposition targets,
  the section-ID scheme, the annotation vocabulary, the outline notation, and the
  traceability invariants are stated in full so this document is sufficient to
  design or review a model change without opening the source.
- **Tools, wire formats, and annotation internals are *mentioned* here and
  *specified* elsewhere.** The CLI (`tom_specs_clitool`), the editor
  (`tom_specs_editor`), the reviewer (`tom_specs_reviewer`), the multi-platform
  generated component (`tom_som`), and the individual annotation contracts each
  have their own specification. This document points to those specs rather than
  restating their internals.

For tools and annotations this document is the map, not the territory — but it
**is** the territory for the model-design, section-ID, and outline-notation
rules it details.

### 1.1 What "SOM" means

**SOM = Specification Object Model.** It is the typed object model that
represents TomSpecs specification documents. Two representations coexist and must
be kept consistent:

| Representation | Role |
| --- | --- |
| **Dart object model** (`tom_specs_model`) | The **source of truth**. Typed classes with analyzer support; every structural rule is checked against it. |
| **Markdown templates** (e.g. the SBP template) | The **human-readable rendering** of the same structure. Templates follow the model, not the other way round. |

Everything downstream — DocSpecs schemas, the generated multi-platform access
API, the outliner documentation, the editor tree — is derived from the Dart
model. Change the model first; regenerate the rest.

### 1.2 Boundary — these rules vs. the mapping authority

Two documents cover the same object model from opposite ends and must not
duplicate each other:

| Document | Owns |
| --- | --- |
| **This document** (`tom_specs_model_rules.md`) | **Authoring.** What an author may write and must write: legal member shapes, class style, naming, field categories, form size targets, how to choose a `@SectionId`, which annotations to reach for, what the validator will reject, how the outline renders. |
| **[`som_multiplatform_spec_model.md`](som_multiplatform_spec_model.md)** | **Mapping and mechanics.** How the authored model becomes generated code and bytes: the nine-language generation, the metadata tree, the generated SOM surfaces, md serialization, hierarchical yaml, DocSpecs schema generation, the embedded parse/validate API, packaging, the conformance requirements. |

`som_multiplatform_spec_model.md` is the **single mapping authority**. Where a rule here has
mapping consequences, this document states the rule an author needs and cites the
section there.

Where either document is silent, the Dart reference implementation
(`tom_som_dart_runtime`, `tom_specs_clitool`) is the tiebreaker and the document
must be amended to match it in the same change.

---

## 2. Standards the SOM is based on

The SOM is not an ad-hoc schema. Its document suite, layering, and section
vocabulary are grounded in established software-engineering and
business-analysis standards, and wrapped in the Tom document standards
(DocSpecs).

### 2.1 Public-standards foundation

The 13 documents are organised into six **layers** whose names and structure
follow public requirements-engineering and business-analysis practice. The
suite maps onto ISO/IEC/IEEE 29148, BABOK, ISO/IEC 25010, ISO/IEC/IEEE 42010,
ISO 9241, DAMA-DMBOK, PMBOK, and ISO 27001.

| Layer | Public basis |
| --- | --- |
| **L1 Context & Governance** | ISO/IEC/IEEE 29148 §6 front matter; BABOK Strategy Analysis |
| **L2 Business Analysis** (current + target) | BABOK current-/future-state; DAMA-DMBOK (data) |
| **L3 Requirements** | ISO/IEC/IEEE 29148 (SRS / SyRS); Cockburn use cases |
| **L4 Solution Design** | ISO/IEC/IEEE 42010 (architecture); ISO 9241 (UX); ISO 27001 (access) |
| **L5 Quality & Acceptance** | ISO/IEC 25010; ISO/IEC 25040 |
| **L6 Delivery & Transition** | ISO/IEC/IEEE 29148 transition requirements; PMBOK phasing |

The **Solution Blueprint (D00 / SBP)** is the umbrella concept/summary document
that seeds the layered suite. Its 14 top-level sections lead with
purpose/scope and glossary and consolidate governance, following the public
convention: Document Control, Introduction & Scope, Glossary & Abbreviations,
Stakeholders & Governance, Current Landscape, Assumptions/Constraints/
Dependencies, Target Operating Model, Information & Data Model, Requirements,
Solution Architecture & Technology, Security & Access Model, Experience &
Interface Design, Quality & Acceptance Model, and Delivery/Transition/Rollout.
See `tom_specs_project_flow.md` §PF-FLW for the section-by-section expansion
map and the master process it serves.

### 2.2 Per-document standards anchors

Each of the 12 Phase 3 roots carries a `@SectionId` code, sits in one layer,
and anchors to a named public standard:

| Document root (class) | Code | Layer | Public anchor |
| --- | --- | --- | --- |
| `D01CurrentLandscapeAssessment` | CLA | L2 | BABOK current-state |
| `D02TargetOperatingModel` | TOM | L2 | BABOK future-state |
| `D03InformationModel` | IFM | L2 | DAMA-DMBOK |
| `D04RequirementsSpecification` | RSP | L3 | ISO/IEC/IEEE 29148 SRS |
| `D05InteractionScenarios` | ISC | L3 | Cockburn use cases |
| `D06ArchitectureTechnologySpecification` | ATS | L4 | ISO/IEC/IEEE 42010 |
| `D07IntegrationInterfaceSpecification` | IIS | L4 | ISO/IEC/IEEE 29148 interfaces |
| `D08SecurityAccessSpecification` | SAS | L4 | ISO 27001 |
| `D09ExperienceDesignSpecification` | XDS | L4 | ISO 9241 |
| `D10QualityAcceptancePlan` | QAP | L5 | ISO/IEC 25010 |
| `D11DeliveryRoadmap` | DRM | L6 | PMBOK phasing |
| `D12TransitionRolloutPlan` | TRP | L6 | ISO/IEC/IEEE 29148 transition |

The **ISO/IEC 25010** eight product-quality characteristics form the quality
spine: the Quality & Acceptance model cross-maps each quality area onto the
eight characteristics so compatibility and portability cannot be missed.

#### The `Dxx` ordinal-prefix rule

Document root class names carry a **`D00`–`D13` ordinal prefix**
(`D00SolutionBlueprint`, `D04RequirementsSpecification`). The `Dxx` prefix is a
**sort key for class, file, and outline ordering only** — it **never** appears
in a `@SectionId` value. The section-ID code is the short mnemonic alone
(`SBP`, `RSP`), so ordering and identity stay independent.

### 2.3 Framework-uncovered concerns → public-standard anchors

The model covers what the tom_core framework does *not* provide. Three
cross-cutting concerns each anchor to a public standard and adopt that
standard's wording, appearing as named requirement sub-areas in the
Requirements section (NFR side), cross-referenced from Quality & Acceptance:

| Concern | Public-standard anchor | Wording |
| --- | --- | --- |
| Information for Use / documentation | ISO/IEC/IEEE 26511 / 26514 / 26515 | "Information for Use" / user-documentation requirements |
| Training & enablement | ISO/IEC/IEEE 29148 transition; PMBOK | "Training & Enablement requirements" |
| Localization & translation | ISO/IEC 25010 *Portability*; ISO 29148 i18n | "Localization & Translation requirements" |

Localization additionally cross-maps to the ISO 25010 portability/adaptability
characteristic in the Quality & Acceptance model.

### 2.4 The 8-phase creation process

The SOM exists to serve a defined, gated creation process (authoritative:
`tom_specs_project_flow.md`):

| # | Phase | Key output | Gate |
| --- | --- | --- | --- |
| 1 | Project Idea (PI) | Free-form vision | G1 |
| 2 | Solution Blueprint (D00 / SBP) | Structured overview (DocSpec) | G2 |
| 3 | Detailed Specifications | 12 DocSpec documents (see §2.5) | G3 |
| 4 | CodeSpecs | Skeletal application (compiles) | G4 |
| 5 | Test Derivation | Test cases from specs | G5 |
| 6 | Implementation | Working code + unit tests | G6 |
| 7 | Application Candidate | Business-accepted application | G7 |
| 8 | Release Candidate | Deployed, operable release | G8 |

Roles, quality gates, iteration rules, the issue workflow, and the
post-release upgrade cycle are specified in `tom_specs_project_flow.md`
§PF-ROL, §PF-GAT, §PF-ITR, §PF-ISS and §PF-UPG; the tooling that carries the
process is `tom_specs_tooling.md`.

### 2.5 The document roots: the 12 Phase 3 roots, the CodeSpecs projection and the release document

Phase 3 expands the D00 Solution Blueprint into 12 typed document roots, each a
class annotated with `@Document(..., basedOn: [D00SolutionBlueprint])` and a
`@SectionId('<CODE>')`. Each aggregates existing SBP classes via typed fields
with traceability annotations (§10). The document roots (`D01`–`D12`) and their
section-ID codes are:
`CLA, TOM, IFM, RSP, ISC, ATS, IIS, SAS, XDS, QAP, DRM, TRP`.

A **14th root** completes the set: `D13CodeSpecsProjection` (`@SectionId('CGP')`)
is the flat **CodeSpecs generation projection** — it references the
`@CodeSpecKind`-bearing subtree roots directly (no container classes), grouped by
`@Comment('locus: …')` into the shared / client-only / server-only project split.
Being a projection rather than an authored document, it carries
`@CodeSpecsProjection()`, which exempts it from the validator's per-`@Document`
detail-count check **only** (all other invariants still apply).

A **15th root** stands beside them rather than among them:
`D14ProductReleaseManagement` (`@SectionId('PRM')`), the **release document**
(§2.7). It is a `@Document` of its own — no `basedOn` — because it is not a view
over the Solution Blueprint: there is one per release of a product, in the
release's folder beside the release's copy of the specification, and it owns its
content. It declares `checkedWith: [D00SolutionBlueprint]`, since it is loaded
into one model with that copy of the Blueprint and its references name the
Blueprint's features, requirements and stages. So the outliner and the validator
work over **15 roots**: `SBP` + the 12 Phase 3 codes + `CGP` + `PRM`. The
projection invariants (§10.2 `DETAIL-PRESENT`, `PURE-PROJECTION`) concern the
thirteen projections only.

### 2.6 Tom document standards (DocSpecs)

Every SOM document type has a corresponding **DocSpecs schema**, emitted from the
model (`{id}-{version}.docspecs-schema.yaml`). DocSpecs give validation (required
sections present), programmatic extraction, and traceability. The SOM is the
generator of these schemas, not a consumer of a hand-written one. See the
`doc_specs` quest and workspace DocSpecs documentation for the schema format.

### 2.7 The release document `PRM`

`D14ProductReleaseManagement` (`lib/src/product_release_management/`) is the
**product and release management** document: what one release of a product does
and when. The specification says what the system is; the `PRM` records the
release. The method it serves is `tom_specs_release_cycles.md` §RCY-PRM; this
section states its classes and the rules its instance checks enforce.

**Its classes.** Every class below the root routes
`@NoArtifact(NoArtifactReason.release)`: it describes a release, not the system,
so no artifact is generated from it (§10.2 `ROUTE-TOTAL`).

| Member of the root | Class (`@SectionId`) | Holds |
| --- | --- | --- |
| `header`, `reviewTeam`, `revisionHistory` | `DocumentHeader`, `ReviewTeam`, `RevisionEntry` | The front matter every root has; at a major the revision history carries the baseline entry. |
| `release` | `ReleaseDefinition` (`REL`) | A form: product, version, kind (`initial`, `emergency`, `patch`, `minor`, `major`), line, path (`initial`, `full`, `short`, `emergency`), status (`planned`, `inWork`, `released`, `withdrawn`), base, the planned and actual start and release dates, tag, the next plan review (`nextReview`); the lists `takenIn` (`TakenInRelease`, `TAKREL`: version, date, the change items taken in as `<version>:CHI-ITEM-<n>`, how — by the take-in tool or by hand —, the reason and the amendment), `replays` (`ReplayedRelease`, `REPREL`: version) and `owedReplays` (`OwedReplay`, `OWEREP`: version, date; the releases of other lines it owes a replay of, settled once a release document of the product names the version in its `replays`). |
| `changeSet` (`CHI-ITEM-LST`) | `ChangeItemEntry` (`CHI`) | One entry per change item, `CHI-ITEM-<n>`, its headline the item's title: category (`aRequest` … `fDefect`, the categories A–F), todo (`<quest>/<id>`), source (`request`, `issue`, `feature`, `stage`, `team`), the Blueprint features (`FPE`), requirements (`FRE`, `TERQ`, `SECRQ`, `ORRQ`; the Requirements Specification's where a requirement lives only there) and stages (`STAGE`) it concerns, status (`proposed`, `taken`, `specified`, `realized`, `delivered`, `dropped`, `moved`) with the reason when dropped or moved, `replaces` (`<version>:CHI-ITEM-<n>`), its intent (intended effect, exclusions, user-visible outcome), and for a defect or an emergency its impact (who, what, since when) and the workaround. An item's id is never reused, even when it is dropped. |
| `ChangeItemEntry.defectDetail` | `DefectDetail` (`DEFDET`) | On a category F item: the root cause (`f1TestNotDerived` … `f5ProviderBehavesOtherwise`), the clarifications, the regression tests and the escape note; the red-green evidence (`EvidenceRun`, `EVIRUN`: side, commit, date, result, its path under `evidence/<change item>/`) and every other place with the same gap (`GapClosure`, `GAPCLO`: the place and the change item that closes it). |
| `providers` (`PRV-PROV-LST`) | `ProviderEntry` (`PRV`) | One entry per provider, its headline the provider's name: kind (`internalTomSpecs`, `internalOther`, `openSource`, `externalInfluenceable`, `externalProduct`), quest, repository, fork or organisation, product folder, and the process its dependency todos run through. |
| `synchronizationPoints` (`SYNPOI-SYNC-LST`) | `SyncPointEntry` (`SYNPOI`) | Partner (a provider of this document) and partner release, position (`beforePhase4`, `beforeRelease`), state (`open`, `differences`, `agreed`, `decided`), the agreed date and the decision; the shared sections it covers (`sharedSections`, `SYNPOI-SHAR-REF`, references to the register entries `SHSEC`, §9.7.1). |
| `dependencyChanges` | `DependencyChanges` (`DEPCH`) | The changes this release needs from its providers, as embedded YAML (§5.6): a list keyed by `id`, media type `application/vnd.tom.tomspecs.dependency-changes+yaml`, schema `dependency-change` 1.5 (`schemas/dependency-change/1.5/`; the method: `tom_specs_release_cycles.md` §RCY-DEP-ENT). Each entry is a todo of the todo schema 1.4 (the todo id pattern of 1.3 written without a lookahead, so every runtime's regex engine checks it) of item type `dependency-change`, whose prose fields (`contentMediaType: text/markdown`) are the ones a release writes change marks into: its id `DEP-<n>`, its title, description, status and the other todo fields, `notes` for remarks, and under `spec` the provider (`PRV-PROV-<n>`), the form (`change`, `candidate`, `negotiation`, `fork`, `product`), the interface (a document path), what needs it (`neededBy`: change items, features, stages, the Blueprint's deferred scope items (`deferred`, `DFSCP-…`), `byContract` and `byImplementation` phases, and `release`, the later release that needs an entry filed ahead of it), the change items it changed for in this release, the todos the dependency update generated (`generated`: todo, flow, flow status, status), and the planning state the update writes (`state`: to-file, filed, accepted, agreed, in-work, available, refused, withdrawn; `plannedAvailability`, a date; for a candidate a TomSpecs provider took, `providerRelease` and `providerReleaseStatus`). |
| `impactSet` | `ImpactSetReference` (`IMPSET`) | The path of the impact set file in the release folder, `impact/impact_set.yaml`. |
| `deliveryRecord` | `DeliveryRecord` (`DLR`) | Written at the release: the stages delivered, the path of the exported release change report, what the release delivers against what was planned, the requirements and artifacts it delivers, what it does not deliver, and how it is rolled back; per change item (`DeliveredItem`, `DELITE`) delivered or not with its five conditions, and `readyForRelease` for the record before the release, where every condition but released holds; the features switched off after a late slip (`SwitchedOffFeature`, `SWOFEA`); where each feature the release works on stands (`featureStatus`, `FEDLST-FEAT-LST`, `FeatureDeliveryStatus` `FEDLST`: the feature by reference, its delivery status). |

**What the `PRM` took over from the Blueprint.** The Solution Blueprint keeps
the system's whole intended scope; what a release plans and delivers is the
`PRM`'s. The Blueprint fields that said so are deprecated (§6.2, *Deprecated
form fields*) and `tomspecs :spec-prm-migrate` moves their values:

| Blueprint field (deprecated) | Its home in the `PRM` |
| --- | --- |
| The stage overview's baseline (`SGOVBS`): `baselineVersion`, `baselineApprovalDate`, `baselineApprovedBy`, `lastPlanRevisionDate`, `revisionCount` | A revision entry (`revisionHistory`): version, date (the approval date, else `lastPlanRevisionDate`), author; the last revision and the count in its summary. A baseline that leaves one of the three empty stays in the Blueprint and is listed |
| `SGOVBS` `plannedStartDate`, `plannedEndDate`, `nextScheduledReview` | `REL` `plannedStart`, `plannedRelease`, `nextReview` |
| A feature's (`FPE`, its `FS` form) `deliveryStatus` | The delivery record's `featureStatus` (`FEDLST`) |
| A feature's `changeHistory` | None: history is in the release change reports and git |

The Delivery Roadmap holds the same stage overview and follows the Blueprint. A
stage's `featureScope` stays in the Blueprint: it states the stage's scope, and
a sentence about what a particular release delivers belongs in that release's
`PRM`; the migration lists every non-empty one for a person, since the two
cannot be told apart mechanically. A feature's free-text dependencies
(`FEDEIN` `externalDependencies`) and a deferred item's (`DFSCP`
`dependencies`) stay too: they name what is no dependency change of a
release (external systems, approvals, earlier work). The Blueprint names no
dependency change: an entry of a `PRM`'s dependency changes names the
features, stages and deferred items that need it in `neededBy`, and the
candidates sync blocks their candidates by its open generated todos.

**The deprecated fields stay until the next model major.** The deprecated
fields of the table keep their place in the model, deprecated, until the next
major version of `tom_specs_model`, and are removed there. Removed in a minor
release, a value a document written before the release model still holds would
be a form field the model does not declare: the instance tier reports it
(`unknownFormField`) and the codecs refuse to write the document back (SOM §9,
*Form-field order*), so the document could no longer be edited
until someone deletes the value by hand. Deprecated, the document still reads
and writes, the writers refuse a new value, `tomspecs :spec-validate` warns
about a filled one, and `:spec-prm-migrate` moves it into the `PRM` before the
major removes the field.

The references into the Blueprint are `refersTo` fields (§6.2). They are decided
when the `PRM` is checked with its release's copy of the Blueprint; checked
alone, the instance tier skips them, as it skips every reference whose target
the document does not reach.

**The seven checks.** A `PRM` is checked together with its release's copy of the
Solution Blueprint (`tom_specs_release_cycles.md` §RCY-PRM-CHK). These are rules
of the instance tier, built into the runtimes; a `PRM` that breaks one is
invalid:

1. **References resolve.** Every reference from the `PRM` resolves: features,
   requirements, stages, providers, the interface sections its dependency
   changes name, the shared sections, the replayed items, the base release.
2. **Categories fit the kind.** A change item's category is one the release's
   kind accepts (`tom_specs_release_cycles.md` §RCY-MOD-KND), and an emergency
   holds only D and F items.
3. **Category C features are not blocked.** A category C item names a feature
   none of whose dependency changes is still unavailable for this release.
4. **Change ids name items.** Every heading change id names an item of this
   release's change set, or a qualified item of a release taken in
   (`<version>:CHI-ITEM-<n>`); every item that is `specified` or later has
   changed at least one section, except an item that changes only code.
5. **Defects are complete at a gate.** A category F item at a gate has its root
   cause, clarification, regression test, red-green evidence and escape note.
6. **Version and base.** The version is unique in the product, the base exists
   and is released, and at most one release that is not an emergency is in work
   per line.
7. **Delivery conditions.** An item is `delivered` only when all five conditions
   of its delivery record hold, and a `released` release has its delivery
   record and its release change report.

---

## 3. Object-model layout

The SOM spans five cooperating projects:

| Project | Location | Role |
| --- | --- | --- |
| `tom_specs_core` | `tom_ai/ai_build/` | Annotation library (the `@…` vocabulary) **and** the `DocSpecsSection` / `DocSpecsForm` section base types (§5.2). |
| `tom_specs_model` | `tom_ai/ai_build/` | The typed model itself — the source of truth. |
| `tom_specs_clitool` | `tom_ai/ai_build/` | Analyzer-based tooling: outliner, validator, JSON exporter, multi-language SOM generator. |
| `tom_specs_reviewer` | `tom_ai/ai_build/` | Flutter app for **reviewing the object model** — browses the exported class graph and records structural observations. Not a spec editor. |
| `tom_specs_editor` | `tom_ai/modules_forge/` | The **spec authoring app** — a Tom Forge desktop app for authoring DocSpecs / CodeSpecs / Implementation specifications. |

The base types live in `tom_specs_core`, not in `tom_specs_model`, by design: the
clitool's analyzer-based `ModelReader` scans `tom_specs_model/lib/src` and
reflects **every** class it finds into the document meta tree, so metamodel
infrastructure must stay outside the scanned package.

`lib/src/` of `tom_specs_model` is organised by document: `common/` for shared
types (enums, `Requirement`, `Risk`, `DocumentHeader`, `SectionMeta`),
`solution_blueprint/` for the SBP root, and one folder per Phase 3 document root.
`document_stubs.dart` re-exports so SBP classes can reference target-doc types
with a single import.

---

## 4. The universal section structure

**DocSpecs markdown is the key target format of the object model.** A TomSpecs
specification is a **document for human readers**; the DocSpecs `*.md` file is
the logically primary target format. Everything the model expresses must be
expressible as a DocSpecs document, and a DocSpecs document must be *parseable
back into* the model. That constrains the model to one universal shape. The SOM
document format is compatible with the doc_scanner / doc_specs format and
describable as a DocSpecs schema (the DocSpecs format of
[`tom_doc_specs`](../../tom_doc_specs/README.md)).

Every document is a tree of **sections**. Always, at every level, a section is
exactly:

```text
<headline (with <!--[ID]--> comment)>
<content (optional body text)>
<subsections…>
```

There are no other section kinds. Four rules follow, and an author must
internalise all four:

1. **Every section has a section id and a headline.** Both are first-class
   *stored* values on every section — fixed sections and list items alike —
   persisted in md and yaml, surviving modification through all three
   representations (object model, yaml, md).
2. **A list is always an outer section** containing the entry sections of the
   list. A `List<T>` field is **not** a bare repetition — it is a real section in
   its own right (the `-LST` container, §7.2) that *contains* one subsection per
   item. The content of the outer (container) section has **no meaning defined by
   the tom_specs description** — it may hold free narrative introducing the list,
   but the model assigns it no semantics and it is never data.
3. **Non-list sections and list entries follow the same uniform shape:**
   content (with or without `@Form`) plus optional subsections. A `@Form`
   structures the section's content — it only says *how the content text is laid
   out* (`FieldName: value` lines) and lets the runtime split the text into a
   pre-form narrative plus typed values. A form is never a different kind of
   node.
4. **Nesting depth is unbounded.** A subsection has the same shape as its
   parent, with no depth limit. There is no six-heading-level cap in the md
   format: heading levels beyond `######` are represented by continuing the `#`
   run, which the `tom_doc_scanner` grammar (`#{1,}`) accepts.

Terminology used throughout: *section id* = the `@SectionId` mnemonic
(`INSC`); *member name* = the exact field/class identifier in the model;
*path* = the runtime navigation path (`DEMO/introductionAndScope/GOAL-ITEM-1/content`);
*kind* = one of the seven `SpecFieldKind` values (`list`, `form`, `section`,
`content`, `enum`, `complex`, `scalar`).

### 4.1 Running example

All examples use this miniature model (a document root, a content section, a
nested content child, a form, and a list):

```dart
@Document('Demo Document', 'A miniature document used by the format examples.',
    basedOn: [])
@SectionId('DEMO')
class D99DemoDocument {
  @SerializationOrder(1)
  String? content; // document preamble

  @SerializationOrder(2)
  IntroductionAndScope introductionAndScope = IntroductionAndScope();

  @SerializationOrder(3)
  DocumentControl documentControl = DocumentControl();
}

@SectionId('INSC')
@ContentHelp('Describe what the system covers and what it explicitly '
    'does not cover.')
class IntroductionAndScope {
  @SerializationOrder(1)
  @ContentType('markdown', 'Scope narrative')
  String? content;

  @SerializationOrder(2)
  Goals goals = Goals();
}

@SectionId('GOAL')
class Goals {
  @SerializationOrder(1)
  String? content;

  @SerializationOrder(2)
  @SectionId('GOAL-ITEM-LST')
  @SectionIdPattern('GOAL-ITEM-xxx')
  @Min(1)
  List<GoalEntry> entries = [];
}

@SectionId('GOEN')
class GoalEntry {
  @SerializationOrder(1)
  String? content;
}

@SectionId('DOCO')
@Form([
  Field('version', String, hint: 'e.g. 1.0'),
  Field('approvedBy', String),
  Field('reviewCount', int),
])
class DocumentControl {
  String? version;
  String? approvedBy;
  int? reviewCount;
}
```

---

## 5. The object model

A TomSpecs document *is* a class instance graph. One `@Document` root class is
the top-level document section; each reachable class is a section; each member
is either the section's own content, a child section, or a list of child
sections. Serialization — to yaml or md — is a single depth-first walk of that
tree in `@SerializationOrder` order.

The validator (`tom_specs_clitool/lib/src/validator.dart`) checks every rule in
this section and classifies each violation as an **error** (blocks output) or a
**warning** (reported, does not block).

### 5.1 Canonical member shapes

A model class may contain **only** the following six member shapes — nothing
else. The validator enforces these as hard errors:

| # | Shape | Meaning |
| --- | --- | --- |
| **(1)** | `String? content` (plain) | The section's OWN content. The section id comes from the **class**, not the field. |
| **(2)** | `String? content` with `@Form` | The `content` value is the pre-form narrative, followed by the form's field members. |
| **(3)** | `DocSpecsSection <name>` with a **field-level `@SectionId`** (optionally `@Form`) | An **inline sub-section** whose content IS this field. A `@Reference` field is this shape (its id is required). |
| **(4)** | `<SectionClass> field` | A sub-section class; the class owns the id (a field-level id may still override). |
| **(5)** | `List<SectionClass>` with `@SectionId` + `@SectionIdPattern` | A list of sub-section classes; each element gets a per-instance id from the pattern. |
| **(6)** | `List<DocSpecsSection>` with `@SectionId` + `@SectionIdPattern` (optionally `@Form`) | An **inline list** of content sub-sections. |

Hard error cases:

- **Non-String scalar** — any free `int`/`bool`/`double`/`num`/`DateTime`
  field. Typed scalars are legitimate only as `@Form` field members, never as
  free model fields.
- **Non-`content` section member without a field-level `@SectionId`** — every
  descriptively-named `DocSpecsSection?` field is an inline sub-section (shape
  (3)) and must be addressable.
- **Misused reserved name `content`** — a field named `content` that is not a
  plain `String`/`String?` value, or a `content` field carrying a field-level
  `@SectionId`. The name `content` is reserved for the section's own content;
  its id comes from the class.

Enum fields are outside these rules — neither required to carry an id nor
forbidden.

There is **no such thing as a bare `String` section member**, and `List<String>`
is not a legal section list; shapes (3) and (6) are the object forms those
members take.

### 5.2 `DocSpecsSection` — the section base type

**Every section-bearing member is an object, never a bare `String`.** The base
type is `DocSpecsSection`
(`tom_specs_core/lib/src/sections/docspecs_section.dart`):

```dart
class DocSpecsSection {
  String? headline;          // stored headline (overrides the @Headline default)
  String? id;                // stored section id — the <!--[ID]--> marker
  List<String> codeSpec;     // instance-level DocSpecs → CodeSpecs link
  String? content;           // body text — for a @Form, its preamble
  DocSpecsForm? form;        // parsed @Form field values, once split
}
```

- A `DocSpecsSection` holds **headline, id, content, an optional `codeSpec`
  forward link, and an optional parsed `DocSpecsForm form`** — representing a
  simple section with no subsections. `DocSpecsForm` holds **only** the parsed
  values, one per `@Form` field; a form's free text — the preamble before the
  first field line (SOM §11.4 rule 7) — stays in the section's own `content`,
  exactly where a non-form section's body lives. One home for body text, whether
  or not the section is a form. Typed per-field members are generated onto the
  SOM classes; `DocSpecsForm` is the generic model-side holder.
- **Every model class extends `DocSpecsSection`** — including the section leaves
  in `tom_specs_core` and the `DocSpecsProject` container root — so the whole
  model is an object graph a `*.md` document can actually be **parsed into**:
  headline and id are stored *per node* rather than derived. The validator
  enforces this as a structural invariant.
- **The reserved `content` member stays `String?`**, re-declared with `@override`
  on each class to carry its per-class annotations. It is the section's own body
  text, not a sub-section, so it does not become an object.
- **Home:** both types live in `tom_specs_core`, not `tom_specs_model` — like
  `TextSection` and the other section leaves, the base type is metamodel
  infrastructure and must stay outside the analyzer-scanned package (§3).

**`List<String> codeSpec` — the concrete DocSpecs→CodeSpecs forward link.**
A per-section member recording the CodeSpec code location(s) a concrete section
maps to (e.g. `["CsOrder", "CsOrder.total", "CsOrderRepository"]`). This is the
*instance-level* half of the bidirectional DocSpecs↔CodeSpecs link defined in
`codespecs_mapping.md` §9.2 — the type-level `@CodeSpecKind` SOM annotation
(§9.1 there) is its general counterpart, and the code-side `@DocSpec` annotation
(§9.3 there) is its backward counterpart. It is **sparse and optional** (empty ⇒
no section maps to code), and it serializes exactly parallel to the stored
`headline`: the runtime holds it in a sparse per-section store (comma-joined in
state, fingerprint, json, yaml, md), it has **no effective default** (staged
whenever present), and it is emitted in md and yaml as documented in
`som_multiplatform_spec_model.md` §11.2 and §12.2.

**Meta-tree stability contract:** `DocSpecsSection`-typed members classify as
`content` nodes and report `String`/`String?`/`List<String>` at the
meta/JSON/outline boundary (`ModelField.metaTypeName`), and subclasses stay on
the `complex` expansion path — so the exported meta tree, the DocSpecs schemas,
`spec_model.json`, the outlines and all nine SOM emitter outputs are unaffected
by the object typing. The engine (`spec_ops.g.dart`) is the one consumer that
sees the real types: section members are `SpecSlot.node`/`SpecSlot.list` child
slots, and `DocSpecsSection` itself is registered as a content leaf.

### 5.3 The three member shapes on the serialization walk

Walking a class in serialization order, each member is exactly one of:

1. **`String? content` (the content member).** The section's body text —
   everything between the section's heading and its first sub-section. It is
   *not* a sub-section. Serialized as the `content` yaml key / the prose
   directly under the md heading. `@Form` classes replace the free content with
   `FieldName: value` lines. Always emitted **above** any child sections.
2. **A singleton complex member (`Foo field;`).** One child section. Recurse
   into `Foo`'s class, whose `@SectionId` becomes the child section id. One
   nesting level deeper in both formats.
3. **A list member (`List<Foo> field;`).** A **two-level** section hierarchy
   (§7.5).

### 5.4 Remaining type constraints

| Rule | Severity | Detail |
| --- | --- | --- |
| **No primitive non-String scalars** | error | Form/scalar leaf values are `String`, `String?`, or an enum. No `int`, `double`, `bool`, `num`, `DateTime`. Dates and numbers are `String?` with a type hint on the `@Form` field. |
| **No `List<primitive>`** | error | A repeated section is `List<SectionClass>` or `List<DocSpecsSection>` (shapes 5/6), never a list of raw scalars. |
| **`content: String?` required** | error | Every section class carries a `content: String?` override (§5.2) — the section text between the headline and the next headline. The only exemption is the container root (T1), which is a structural node rather than a section. |
| **`content` documented** | error | That override carries one of the four §5.6 annotations. Same single exemption: the container root has no `content` to document. |

**When a form field takes an enum rather than `String`.** A closed vocabulary is
worth typing: the constants reach the meta with their own doc comments, so every
plane offers the legal set and says what separates two adjacent bands. The rule
is narrow — **a field takes enum `E` when the band set its label and hint
document *is* `E`'s band set**, allowing a documented subset (nothing an author
has written stops being expressible) and a band written under a synonym `E`'s
own constant doc defines identically.

The test is the *scale*, not the words. `Critical / High / Medium / Low` — the
model's most-repeated qualitative scale, a hundred form fields spelling it under
a dozen labels — is not `Impact`, which has no `high`; it is
[`ImportanceBand`](../lib/src/common/enums.dart), an enum of its own. About a
third of those fields document only the lower three bands, and they bind there
too: that is the subset clause, not a second scale.

Where the subset clause does **not** reach is a band the enum does not have.
`Very High`, `None`, `Full`, `Untrusted`, `Blocking`, a numbered `P1`–`P5`
scheme — each of those is a different instrument, and a field documenting one
stays `String` until that instrument has an enum. So does a field that names a
*rating scheme* rather than a rating (`Finding Severity Scale`, `Defect Priority
Scheme`): its value is the name of a scale, not a band on one.

**A yes/no fact that may be open takes `DecisionState`, not `bool`.** A `bool`
form field has two values, so an installation-dependent or undecided answer is
forced to one of them and the nuance hides in a notes field. Where the domain
has an honest third answer — HSTS for subdomains, DNSSEC, mutual TLS, a
gateway's high availability — the field is
[`DecisionState`](../lib/src/common/enums.dart) (`yes` / `no` / `depends` /
`undecided`), and the notes say on what it depends. A fact that is decided by
construction stays `bool`.

Closed vocabularies with a scale of their own get an enum of their own rather
than a borrowed one: an alert's `AlertSeverity` (`critical` / `warning` /
`info`, how fast someone acts) is not an `ImportanceBand` (how much something
matters), and a role rule's `ConstraintEnforcement` (`hard` / `soft`) is how it
is enforced, beside the `ImportanceBand` severity of a violation.

There is exactly **one** risk matrix in the model, `Probability` × `Impact`,
rated on five bands. Three entry types once rated on a 3×3 matrix of their own;
they were moved onto the five-band pair rather than given a second pair of
enums, so two risks from different documents can be compared and an author never
has to work out which instrument an entry uses.

### 5.5 Class style and naming

| Rule | Description |
| --- | --- |
| No constructors | A default constructor is implied; classes are plain data holders. |
| No `final` / `const` | Plain mutable instance fields, like nested records. |
| Non-nullable defaults | Non-nullable fields get a valid default; nullable fields stay null. Lists default to `[]` (each instance owns its own mutable list). |
| No computed properties | Only concrete instance fields are model members — no getters, static fields, or derived properties. |
| Singular match preferred | Singular complex field names should match their type name, lowercase first letter (`SystemOverview systemOverview`). A mismatch (`header` for `DocumentHeader`) is allowed, not an error — the outliner then shows `fieldName:TypeName`. |
| List names always differ | List field names differ from the singular element type and are always shown as `fieldName:TypeName`. The plural field name is **structurally significant**: it names a document section level whose items are subsections. |
| Inheritance | Subclasses fully re-declare their fields (replacement, not augmentation); the structure is what each class declares plus non-redeclared inherited fields. |
| Reachability | Only types reachable from a document root are part of that document's structure. |

### 5.6 Content documentation rules

Every `String? content` field must be documented, by an annotation **on the
field itself**. Four annotations discharge the rule, and exactly one of them
must be present:

| Annotation on `content` | Says |
| --- | --- |
| `@ContentHelp('…')` | What an author should write here. This is the field's user-facing help — the editor shows it beside the input — so it names the decisions the prose has to record, not the section's own title. |
| `@ContentType(type, 'description')` | What shape the text has (`Form`, `DDL`, `SQL`, `Dart`, `ER-Diagram`, `Mermaid`, …) plus a mandatory description. For a `*Section` class (`TextSection`, `DiagramSection`, …) the format is declared here and the human-readable description is the doc-comment on the **using field**. |
| `@Form([Field(…)])` | The content *is* a packed form; the `Field` labels and hints are the documentation. |
| `@Unused()` | The class is a pure structural container and owns no prose at all. |

A class-level `@Form` does **not** discharge the rule: it documents the class's
form fields, not the section text wrapped around them. Most form sections
therefore carry a class-level `@Form` *and* a `@ContentHelp` on `content`.

`@Unused()` is the right answer for a container that genuinely expects no
narrative — it is a statement, not a way to skip writing help.

It says *no prose is expected*, not *no prose is possible*. The slot stays
declared and writable, the section keeps its subsections, and the generated
facades' `canHaveContent` stays `true` (SOM §21) — that predicate answers the
capability question, which every section answers the same way. The annotation
reaches consumers as the content node's `unused` flag in the cross-language
meta; nothing derives behaviour from it, and in particular the DocSpec schema
generator does not drop the section, which would take the subsections with it.

ContentType constraints:

- **`@ContentType('Form')` (default):** the class's other scalar fields are the
  form fields inside the content.
- **Non-Form content** (`DDL`, `SQL`, `Dart`, `ER-Diagram`, `Mermaid`, …): the
  class **must not** have other scalar fields — the content occupies the full
  text. Complex children are still allowed but uncommon (diagrams and code are
  usually leaves).
- **Embedded content (`@ContentType('Embedded', …)`):** the content is a YAML
  value checked against a JSON Schema, written as a fenced `yaml` block in the
  rendition and as YAML structure in the `*.tomspecs.yaml` (SOM §11.3 rule 7,
  §12.3). Four named arguments say what the value must be, and the static
  validator holds them:
  - `mediaType` (the value's media type) and `schema` (the JSON Schema, by its
    `$id` or a path relative to the DocSpecs schema file) are **required**;
  - `shape` is `list`, `map` or `value` (`value` when absent);
  - `itemKey` names the key that identifies a list entry, and is allowed only
    with `shape: 'list'`; one entry is then addressed `<SECTION-ID>#<key>`
    (`DEPCH#DEP-3`);
  - the four arguments are allowed **only** with `'Embedded'`.

  The arguments reach the meta (`tom_specs_model_meta_schema.md`, the field's
  `embedded` block) and the emitted DocSpecs schema (`format: yaml` with its
  `content:` block, SOM §13). The schemas the model's own embedded sections
  name are owned by this package (`schemas/<id>/<version>/<id>.schema.json`),
  bundled in the `tomspecs` binary and published into `tom_binaries` with the
  model release.

### 5.7 Reachability and cycles

- Only types **reachable from a document root** are part of the model;
  unreachable utility types are silently omitted from the outline.
- **Cycles must not exist.** A structural cycle is a hard error naming the types
  involved. `@Reference`-marked links are *not* traversed and therefore never
  count as cycles.

### 5.8 Keep-a-class and keep-a-level criteria

Shapes (3)/(6) let a leaf sub-section be a *field* instead of a class, and a
single-subsection wrapper level can be *collapsed* — but only when safe:

- **A sub-section stays a class** when it is **shared** (referenced by more
  than one parent field across the model — e.g. `DocumentHeader`) or is a
  **form-bearing list element** (a `List<L>` element whose `L` carries
  `@Form`; a scalar list has no place for per-element form fields).
  The validator never flags kept classes — a kept class is the correct shape,
  not a deferred collapse.
- **A wrapper stays a level** when its own content has meaning by itself:
  it (or a field) carries `@Form`; a leaf carries substantive `@ContentHelp` /
  `@StandardReferences` / non-Form `@ContentType`; it is shared; or it declares
  a named leaf besides `content`. Only when *none* of these hold is the
  wrapper pure indirection — the validator emits a
  `tom_specs_model_rules.md §5.8 collapsible-wrapper` **warning** for such
  candidates.

A **pure single-list wrapper** (`{content?}` plus exactly one list) is doubly
redundant under the §4 list-as-outer-section rule, because the list already
provides its own section level; it is kept only when a keep-a-level exemption
above applies to it.

The model is at the steady state, and the steady state is **held by a gate**:
`validator.dart` emits the collapsible-wrapper warning, and a test asserts the
model emits none. So a wrapper level added tomorrow without an exemption fails
the suite rather than waiting for someone to run a survey.

### 5.9 List ownership — a subset is never a second list

A `List<T>` field **owns** its elements: each element is a document sub-section
that exists at exactly one place in the tree. Two same-type sibling lists in one
class must therefore **partition** their elements — no element may appear in
both.

A list holding a *subset* of a sibling list breaks that. It re-states sections
the sibling already owns, and neither the model nor either wire format keeps the
two copies in agreement: the author writes the element twice, then edits one of
them. The duplication is not merely wasteful, it is **unresolvable** — a reader
finding two differing copies has no rule saying which is current.

A subset takes one of two other shapes, chosen by what the subset actually *is*:

| The subset is… | Shape |
| --- | --- |
| **A property of the element** — its members share an attribute the element itself carries (manual, error-prone, deprecated) | An `@Form` field on the element type. The subset is a **view**, computed by filtering; it is not a section. |
| **One end of a relation to a *different* owned collection** — its members are picked out by a link to some other section, not by anything intrinsic | A `@Reference` list (§6.1 **ref**) on the section at the other end. |

**The type boundary tells them apart.** A `@Reference` list points from a section
of type A at sections of type B ≠ A: `WorkflowActorEntry.participatingSteps`
records which steps *this actor* takes part in, a fact about the actor↔step pair
that is stored nowhere else. A subset list points from the owner of a `List<T>`
at part of that same `List<T>` — no second party, and so no fact beyond an
attribute the element can carry itself. Reaching for `@Reference` to express a
subset therefore misapplies it: it borrows the pointer semantics while there is
nothing at the far end to point *from*.

**An aggregate elsewhere does not justify a list.** A roll-up such as
`ProcessPerformanceSummary.errorProneStepsCount` counts a property, so the
property is what must exist per element; the aggregate reads it. A count with no
element-level property behind it is a symptom that a subset list is standing in
for a missing field.

---

### 5.10 The examples-and-criteria facet

Every kind of item tests are derived from has a place where its behaviour is
stated precisely enough to derive a test. That place is the
**examples-and-criteria facet** or one of the existing places that count as
it. Why a defect goes through it is `tom_specs_release_cycles.md` §RCY-DEF-FAC;
this section states its structure.

**The facet** is `ExamplesAndCriteria` (`EXACR`,
`lib/src/solution_blueprint/examples_and_criteria.dart`), with two lists:

| List | Entry (`@SectionId`) | Its form |
| --- | --- | --- |
| `criteria` (`FACRIT-CRIT-LST`) | `FacetCriterionEntry` (`FACRIT`) | Shaped like `AcceptanceCriterionEntry`: given, when, then (required), and, verification method, test type, priority, status; `concerns` (on a screen, the screen state `SCRST` or action `SCRAC` the criterion is about); `origin` |
| `examples` (`FAEXM-EXAM-LST`) | `FacetExampleEntry` (`FAEXM`) | Shaped like `RuleExampleEntry`, generalised: scenario, input, expected outcome (required), kind (`ExampleKind`: `positive`, `negative`, `edgeCase`, `boundary`, `error`); `origin` |

The facet is routed as the acceptance criteria are: the container
`@NoArtifact(container)`, its entries `@CodeSpecKind([validation])`.

**Where it applies.**

| Item | Its place |
| --- | --- |
| `FunctionalRequirementEntry` | Its acceptance criteria and test cases (existing) |
| `TechnicalRequirementEntry`, `SecurityRequirementEntry`, `OrganizationalRequirementEntry` | Their acceptance criteria (existing) and the test cases `RequirementTestCases` (`testCases`), as the functional requirement has them |
| `BusinessRuleEntry` | Its examples, `RuleExampleEntry` (existing) |
| `ExternalInterfaceEntry` | Its test scenarios, `InterfaceTesting` (existing) |
| `ScenarioEntry` | The facet as structured lists; the free-text validation section `SCVA` stays for the narrative |
| `InteractionEntry` | The facet, for the criteria of the main, alternative and exception flows |
| `ServerOperationEntry` | The content sections `preconditions` (`SVOPRE`) and `postconditions` (`SVOPOS`), and the facet |
| `ErrorCodeEntry` | `raisedBy` (`ERRAIS-RAIS-LST`, `ErrorRaisedByEntry`: the operation, a reference to its `ServerOperationEntry`, and the condition under which it raises the code) and the facet's examples (`codeExamples`, `FAEXM-CODE-LST`) |
| `ScreenEntry` | The facet; a criterion may name one of the screen's states or actions (`concerns`) |
| `AccessControlModel`, `RoleDataScopeEntry`, `RoleInheritanceRuleEntry`, `RoleCombinationConstraintEntry` | The facet, for what the call matrix cannot express |

**Marked in the model.** Each item kind of the table carries `@TestBasis()`;
the facet, its two entries and the existing places carry `@TestFacet()`
(`RequirementAcceptanceCriteria`, `AcceptanceCriterionEntry`,
`RequirementTestCases`, `RequirementTestCaseEntry`, `RuleExampleEntry`,
`InterfaceTesting`, `InterfaceTestScenarioEntry`). §10.2 invariant
`TEST-FACET` holds the rule: a `@TestBasis` class has a member whose class, or
whose list's element class, is a `@TestFacet`. A new item kind tests are
derived from is marked `@TestBasis()` and given the facet.

**The lasting origin of a clarification.** The facet's criteria and examples,
and the entries of the existing places (`AcceptanceCriterionEntry`,
`RequirementTestCaseEntry`, `RuleExampleEntry`, `InterfaceTestScenarioEntry`),
carry an optional form field `origin`: `<version>:CHI-ITEM-<n>`, the release and
the defect's change item that added the clarification (`1.4.1:CHI-ITEM-2`). It
is set only on a clarification, the step a defect's escape analysis takes
(`tom_specs_release_cycles.md` §RCY-DEF-CLA), and kept across releases and
the history reset, so a criterion still says why it exists after the release
that added it is gone.

## 6. Field classification and form decomposition

### 6.1 Field categories

Every non-`content` textual field falls into exactly one category:

| Category | Meaning | Modelled as |
| --- | --- | --- |
| **form** | short value (a form field) | `String?` inside a `@Form` — a *value*, not a section |
| **text** | short description, 1–3 sentences | `DocSpecsSection?` with a field-level `@SectionId` (shape (3)) |
| **long** | multi-paragraph narrative | a `TextSection` (its own section class, shape (4)) |
| **ref** | cross-reference to data owned elsewhere | `@Reference` field |

How to choose:

- **form** if the value is a short, atomic datum that belongs *inside* a
  section's content — an id, a name, a date, a status, an enum. It is the only
  category that stays a bare `String?`: a form field is a value inside a
  section's content, not a section of its own.
- **text** if the author will write one to three sentences that deserve their own
  addressable heading. Every other category is an object (§5.1/§5.2).
- **long** if the author will write multiple paragraphs. A `TextSection` gives
  the narrative its own class, so it can carry `@ContentType`, `@ContentHelp`,
  and its own children later without a shape change.
- **ref** if the data is *owned by another section* and this field only points at
  it. A `@Reference` is an inline sub-section keyed by its field-level `…-REF`
  id, typed `DocSpecsSection`, and is never followed in traversal. It holds the
  referenced section id in a one-field `@Form` whose field declares the target
  registry with `refersTo:` (§6.2) — `ref` for one id, `refs` for several,
  comma-separated — so the instance tier resolves it like any reference-valued
  form field and reports a wrong id as `danglingReference`:

  ```dart
  @SectionId('SYDE-SOUR-REF')
  @Reference('Source System')
  @Form([Field('ref', String, 'Source System', refersTo: ['ESENT.@sectionId'])])
  DocSpecsSection? sourceSystem;
  ```

  A reference to several entries of one owned collection is the same shape with
  `refs`; it points at a *different* owned collection and is never a subset of a
  sibling list in the same class (§5.9). Every `@Reference` of the model has
  this shape, so none holds free text; `tom_specs_clitool`'s
  `reference_sections_test.dart` holds the Solution Blueprint's to it.

**`@Reference` marks the section; `refersTo:` carries the contract.**
`@Reference` sits on the member: it says the section is an edge to data owned
elsewhere, which the traversal and the outliner deliberately do not follow. The
id itself is a reference-valued form field inside that section, and the
`refersTo:` parameter on its `Field` (§6.2) names the registry it is drawn from.
A form field may carry `refersTo:` without any `@Reference` — an id written
among other facts of an entry — but a `@Reference` section holds nothing except
its one reference field.

### 6.2 Reference-valued form fields (`refersTo:`)

A form field whose value is an id drawn from another section's registry declares
that contract with `refersTo:` on `Field`:

```dart
Field('sourceRouteId', String, required: true, refersTo: ['SCRTEN.routeId']),
Field('outcomeReference', String,
    refersTo: ['SYERCO.errorCode', 'VMT.@sectionId']),
Field('relatedRequirements', String, refersTo: ['FRE.@sectionId']),
```

Rules:

1. **A target is written `<SECTIONID>.<slot>`.** The section id alone says where
   to look but not what to compare against, so the qualified form is required,
   not optional. A slot is either a **form field name** (rules 4 and 5) or the
   reserved key **`@sectionId`** (rule 6).
2. **The section id names the registry *entry* class, never its `-LST`
   container.** The entries declare the ids; the container merely holds them —
   so the target is `MSGKE.key`, not `MSGKR.key`.
3. **The list is a disjunction.** A value is valid when it resolves in *any*
   listed registry — that is how `SCTREN.outcomeReference` can hold either a
   system error code or a validation message id.

   **One id, unless the field says several.** A reference field holds one id.
   A field meant for several declares `multiple: true` and writes them
   comma-separated; each part resolves independently, so a dangling id inside a
   list is reported on its own. A list in a field without `multiple` is a
   `multipleReferences` finding (`som_multiplatform_spec_model.md` §9).
4. **The named form field must exist and must be `required`.** An optional id
   cannot be a registry key, because entries could omit it.
5. **The target class must be *enumerated*.** It is either a list element type,
   or a singleton subsection of one. A registry entry usually decomposes — the
   list element is `BusinessProcessEntry`, but the id lives one level down in
   its `ProcessIdentification` section, so the target is `PRIDN.processId`.
   That subsection is instantiated exactly once per entry, so its required
   fields enumerate 1:1 with the entries. Naming the outer entry instead fails
   rule 4's existence half: the outer class declares no such form field. A form
   section that exists once per document is not a registry; nothing there ever
   declares a *set* of ids to resolve against.
6. **`@sectionId` targets the entry's own stored section id.** Some registries
   keep their id in no form field at all: a functional requirement's id *is* its
   section id, supplied by the owning list's `@SectionIdPattern` and deliberately
   not restated as a form field (§8 — exactly one storage slot per value).
   Without this slot those registries would be unreachable and every reference to
   them permanently unenforceable. The target still names the **entry class**
   (`FRE.@sectionId`), never the `-LST` container nor the pattern itself, so rule
   2 is unchanged; rules 3 (disjunction) and 4/5's intent carry over. Rules 4 and
   5 are replaced by a **stricter** requirement: the target class must be the
   direct element type of at least one `@SectionIdPattern`-bearing `List<T>`. A
   singleton subsection carries one *fixed* `@SectionId` — it names a single id
   rather than a set — so it cannot back a registry even though rule 5 would
   otherwise admit it. The value resolved against is the item's **effective id**
   (§7.6): its stored id when it has one, otherwise its positional pattern id.
   `@` is a reserved namespace — any other `@`-prefixed slot is a hard error, so
   a future slot can never be misread as a form field that merely does not exist.
7. **A target need only be co-reachable with the referrer from *some* `@Document`
   root.** Most references cross document boundaries by design — a delivery
   acceptance criterion cites a functional requirement, a screen cites an
   authorization role — so the standalone document holding the referrer often
   cannot see the registry at all. That is legal. What is not legal is a target
   reachable from **no** root that reaches the referring class: such a
   declaration is dead, since no document could ever exercise it. See §6.2.1.
8. **An `@sectionId` reference also resolves by its entry's name.** Authors name
   a use case by the number its headline starts with (`UC-01` for
   `UC-01 — Sign in`) and an actor by its headline (`Platform administrator`).
   A value of a field with an `@sectionId` target therefore resolves when it is
   an entry's effective id, the number its headline starts with (letters and
   digits, a hyphen, digits, followed by a space or the end), or its whole
   headline. A name counts only when exactly one entry of the field's
   `@sectionId` targets carries it and it is no entry's id: a name two entries
   share is dangling. A form-field slot (`DAENT.entityName`) compares the field
   value only. In a `multiple` field the parts are split at commas, so a
   headline holding a comma can be named only by its number or its id. The
   inverse check (`inverseOf`, §9.7) reads the names the same way; an inverse
   it writes back is the entry's id.

Both validation tiers read this one declaration. The **static** tier
(`tom_specs_clitool/lib/src/validator.dart`) checks the class graph: the target
section id exists, it is reachable, and — for a form-field slot — it really does
declare that field as required and is enumerated; for `@sectionId`, that it is a
patterned list's element type. The **instance** tier (the runtimes' document
validator) checks a concrete document: every id a reference field holds is
actually declared by some entry of one of the named registries, and reports a
dangling id otherwise. `refersTo` is carried through the meta into all nine
language runtimes, and the instance-tier reference check is implemented in all
nine — like every other instance-tier check, it is part of the mirrored runtime
surface, not a Dart extra (`som_multiplatform_spec_model.md` §9).

#### 6.2.1 Document scope — how a cross-document reference validates

The instance tier resolves an id against the registries present in **one
document**, and a document holds exactly the classes its `@Document` root
reaches. A reference is therefore only *decidable* from a root that reaches both
the referring class and the target registry's owner. Since the majority of
references cross document boundaries, validating a standalone D02/D08/D10/D12 has
to have an answer for the undecidable case.

**The instance tier skips what it cannot decide.** A reference whose targets the
document's own root does not reach is passed over silently, not reported. The
registry is absent from that document *by construction*, not undeclared, and
reporting it would fail a specification the author wrote correctly. The skip is
silent rather than a warning because `SpecValidationError` carries no severity
axis: a second code would still make `validateDocument(...).isEmpty` false, which
is the same false-invalid problem in a new colour — and a standalone-document
author could not act on it anyway. The document's roots are read off the document
itself (every path begins with its root's segment), so a whole-`DocSpecsProject`
validation contributes the union of all roots and sees every sibling registry.

**The skip is all-or-nothing per declaration.** Because rule 3 makes the target
list a disjunction, one absent registry is enough to make "no registry declares
this id" unsound — the id may legitimately be declared by the registry this
document cannot see. So a reference is checked only when **every** one of its
targets is in scope.

**The document set closes the skip.** What a document's instance tier passes
over, the document set decides (`crossReferenceDangling`): a reference whose
targets the document's own roots do not all reach is resolved against the
declarations of every document of the set, ids and headlines alike, when some
document of the set reaches every target. A value that passes in its own
document and would dangle once carried into the Blueprint (prose where an
`ENVEN` id belongs) is reported where it stands, before backfill. A place a
pair gives the document alone (`@SyncedWith` `detailOnly`) is the document's
own and is not resolved against the set.

**The static tier bounds the hole** (rule 7). Every target must be co-reachable
with its referrer from at least one `@Document` root, so no declaration ends up
unverifiable everywhere. The check walks the **whole** class map rather than the
Solution Blueprint subtree: within that subtree the pure-projection invariant
makes `D00SolutionBlueprint` reach both ends of every reference by construction,
so a check confined to it could never fire. The case it exists to catch — a
referring class reachable from no root at all — is only visible from the full map.

#### When *not* to annotate

The instance tier turns a `refersTo` mistake into a validation error on a
*specification the author wrote correctly*. So an id-shaped field is annotated
only when every legal value really is a key of the named registries. Three
classes of field stay bare, and staying bare is the right answer for them:

- **The value is deliberately mixed.** Whenever the field's own label or hint
  admits a non-id alternative — "Scenario IDs **or** categories", "recipient IDs
  **or** addresses", "template ID **or** description" — the field is free text
  by design. Annotating it would red-flag the alternative the field was written
  to allow.
- **The registry is owned outside the blueprint.** Some id families are
  referenced but deliberately not declared here, because the set of entries
  belongs to another system: issue ids to the project's issue tracker, help
  topic ids to the documentation system, user story ids to the delivery
  backlog. There is no register to point at, so there is nothing to check
  against. Such a field must **say so**: its label carries an `(external)`
  marker and its hint names the owning system. "Bare id field with an id-shaped
  name and a hint that says nothing about ownership" is not an outcome — it
  reads as a forgotten contract rather than a decided one.
- **Nothing enumerates the ids.** An entry that stores its id solely in its own
  section id is reachable through `@sectionId` (rule 6) — but only when that
  entry is a patterned list's element type. A section that occurs once, with one
  fixed `@SectionId`, names a single id rather than a set; there is no registry
  to resolve against, so a reference to it stays bare.

A bare id field therefore reads as "no registry contract claimed", which is
accurate, rather than as "contract forgotten".

#### 6.2.2 Count-valued form fields (`countOf:`)

A form field may state **how many entries the document holds** — a summary's
total, a bucket count. Such a total is written by hand, and it drifts from the
list the first time the list changes and the total does not. `countOf:` on
`Field` names what the value counts, and the instance tier holds it to the
document:

```dart
Field('functionalRequirementCount', int, '…', countOf: ['FRE']),
Field('nonFunctionalRequirementCount', int, '…', countOf: ['TERQ', 'SECRQ']),
Field('mustHaveFunctional', String, '…', countOf: ['FRE.priority=must']),
```

- **Targets.** Each element is either `<SECTIONID>` — every list entry of the
  class carrying that section id — or `<SECTIONID>.<formField>=<value>`, only
  the entries one of whose own form members holds that value. The stated
  number must equal the **sum** over the elements.
- **Alternatives.** A filter's value may list alternatives joined by `|`
  (`FRE.priority=must|should`): an entry counts when its field holds any of
  them. The grammar is the one the link annotations' `where:` filters use
  (§9.7), and every runtime counts alternatives in `countOf` as it matches
  them in `where:` (each runtime's `SpecPlaceFilter`; the conformance corpus
  pins it with `RGE.code=ALPHA|BETA`).
- **Scope.** A target written `./<SECTIONID>…` counts only the entries beneath
  the section that holds the form, so a use case's `stepCount` counts its own
  steps (`countOf: ['./MNSST']`) rather than every step in the document. One
  written `../<SECTIONID>…` counts the entries beneath that section's
  **parent**: a summary section that sits beside the list it counts, not above
  it — a distribution group's `recipientCount` (`DIGRSU`, beside the group's
  `DSRC-ITEM-LST`: `countOf: ['../DSRC']`) and a process's `totalWorkflows`
  (`WOSUTA`, beside `CUWF-WORK-LST`: `countOf: ['../CUWF']`). `../` is a
  `countOf` scope only; a `where:` filter does not take it.
- **Static tier** (§10.2 `REFERS-TO`). The grammar parses, the section id names
  exactly one class, that class is the element type of some list, and a
  filter's form field is one of the class's own form fields, with an enum's
  value one of its constants.
- **Instance tier.** A value that is not a whole number, or that differs from
  the count, is a `countMismatch` (`som_multiplatform_spec_model.md` §9). An
  empty value is not checked: that is completeness. A target outside the
  document's scope is skipped, by the same rule as §6.2.1.
- **Still authored.** The value stays in the document, written by the author,
  and the check only holds it to the lists. Deriving it at render time would
  make the stored document differ from what a reader sees, which the codec does
  not do.

The Solution Blueprint declares it on the scale form (`SYSCL`) and on the four
requirement summary forms (`FR-SUMM`, `TR1-SUMM`, `SR1-SUMM`, `OR-SUMM`). The
`OR-SUMM` category buckets stay unchecked, because an organizational
requirement's `category` is free text. `SR1-SUMM` has no low-priority bucket,
so its buckets need not add up to its total.

The Solution Blueprint also declares it on the success-criteria summary
(`SCS`, by `weight` and `category`), a use case's `stepCount` and
`extensionCount` (scoped), the must-pass count (`MUPACR-MUST`) and the feature
dependency totals (`FEDE`).

#### 6.2.3 Code-valued form fields (`code:`)

A form field whose value is **code, not prose** — a regular expression, a CHECK
expression, a formula — declares `code: true`:

```dart
Field('patternRegex', String, 'Pattern/Regex', code: true),
```

The flag changes how the value is **written**, never what it may hold. The
markdown rendition writes a single-line value as an inline code span, and the
import unwraps it (`som_multiplatform_spec_model.md` §11.4 rule 8), so a regex
such as `^[a-z0-9](-?[a-z0-9]){1,62}$` stays literal instead of turning into a
markdown link. The stored value is the bare code; an author never writes the
backticks into the YAML. Nothing checks the value against a language.

Declare it on a field whose value markdown would otherwise interpret: patterns,
expressions, formulas. A field that only *mentions* code in prose stays prose.

#### Multi-paragraph form fields (`multiParagraph:`)

A form field whose values hold **paragraphs or blocks** — a rationale, a
procedure, a list — declares `multiParagraph: true`:

```dart
Field('rationale', String, 'Rationale', multiParagraph: true),
```

Like `code:`, the flag changes how the value is **written**, never what it may
hold. The markdown renderer writes a form's fields in declaration order: runs of
one-line values as a form table, and every field declaring this flag as a
`Field:` paragraph between the tables, since a table cell holds one line. A
value written as a paragraph imports to the same stored text as one written in
a cell. Nothing checks the value against the flag.

Declare it on a field whose values routinely run to more than one paragraph,
and order such fields towards the end of their form, so the one-line fields
stay together in one table.

#### URL-valued form fields (`url:`)

A form field whose value **is a URL** — a repository, a specification, an
environment, a runbook — declares `url: true`:

```dart
Field('repository', String, 'Repository', hint: 'Its repository URL.', url: true),
```

The value is stored bare (`https://github.com/al-the-bear/tom_core`) and is
**no Markdown**: the canonical form of value Markdown never rewrites it
(`som_multiplatform_spec_model.md` §11.3), so a tool that reads the value as
data gets the URL itself. The markdown rendition writes a value that is one
absolute URL as an autolink `<https://…>` and the import reads the autolink
back as the bare URL (§11.4 rule 8); any other value — prose an author wrote
into the field — is written and read as it stands. The static validator accepts
the flag on a plain `String` field only, never with `code`, an enum or
`refersTo`.

Declare it on a field meant to hold one URL. A field whose values are prose
that mentions a URL (`homepage`, a library's site with a note) stays prose.

#### Deprecated form fields (`deprecated:`)

A form field whose values belong somewhere else now declares `deprecated:` with
the reason and the new home:

```dart
Field(
  'deliveryStatus',
  String,
  'Delivery Status',
  deprecated: 'the feature\'s status is in the PRM\'s delivery record',
),
```

The field stays in the model, so a document that fills it still reads and
validates. Nothing new is written to it: the writer of every runtime (the
nine runtimes' `SpecEditor.setFormValue` or its equivalent) refuses a
non-empty value, naming the field, the path and the reason, and still clears
one. Every runtime's `deprecatedFieldFindings` lists the filled fields, in path
order and then field order, as warnings, never as findings of a tier;
`tomspecs :spec-validate` reports them so. The shared conformance cases are
`tom_som_conformance/corpus/deprecated_field_cases.json`. A migration moves
the values to their new home; once every document that filled the field is
migrated, the field is removed from the model.

#### 6.2.4 Derived form fields (`productOf:`, `rankOf:`)

Some values are not counts but are still **derived** from others: a risk score
is probability times impact, and a risk ranking orders the risks by that score.
Kept by hand, they drift the first time an input changes. Two `Field`
qualifiers name the derivation, and the instance tier holds the stated value
to it as `derivedValueMismatch` (`som_multiplatform_spec_model.md` §9):

```dart
Field('riskScore', double, '…', productOf: ['probabilityValue', 'impactValue']),
Field('riskRanking', int, '…', rankOf: 'riskScore'),
Field('riskScore', int, '…',
    productOf: ['MIRIPR.probabilityScore', 'MIRIIM.overallImpactScore']),
```

- **`productOf`.** Each operand is a form field of the same form, or
  `<FORMSECTIONID>.<field>` of the form beside it on the same section. A
  numeric operand contributes its number, an enum operand its 1-based position
  (`medium` × `critical` on the five-band scales is 3 × 5). The stated value is
  held to the precision it is written in: `2.8` matches 0.7 × 4.0. The check
  runs only when the value and every operand are filled; a filled value that
  is no number is a finding.
- **`rankOf`.** Over every instance of the form whose rank and score are
  filled, the ranks are the whole numbers 1 to n, each once, and an instance
  never ranks below one that scores lower; equal scores take their ranks in
  any order.
- **Static tier** (§10.2 `REFERS-TO`). Every operand and rank key resolves to a
  field of its form or of a sibling form, and that field is numeric or an enum.
- **Still authored**, for the reason given for `countOf`.

The Solution Blueprint declares `productOf` on every risk score whose inputs
sit in the same entry (`RIAN`, `CREA`, `GREA`, `SYMIRI`, `SMRPI`, `MIRIQU`) and
`rankOf` on the key-risk ranking (`RIAN`).

#### 6.2.5 One home per fact

A fact the model offers several places for is written several times, and the
copies drift: a document either repeats it or picks one place arbitrarily. The
rule is that **each fact has one home**. Another section that needs the fact
names it with a reference field (§6.2) rather than restating it, and a place
that would only hold a copy of a value the same document already holds is not
modelled at all.

When a new member would restate something the model already holds, add a
reference to the home instead. The homes, and the places that point at them:

| Fact | Home | Places that refer to it |
| --- | --- | --- |
| A risk | the key-risk register (`RISENT`) | goal risks, migration risks, system-migration risks and stage-migration risks (`keyRiskRef`); a stage-migration risk also names its migration risk (`SMRI.migrationRiskRef` → `MGRSK`) |
| An actor's user category | the user categories (`UCE`) | an actor's characteristics (`ACTCHA.userCategoryRef`) |
| A stakeholder | the stakeholder register (`STKRE`, `STKNT`) | an interaction's stakeholders (`STANIN.stakeholderRefs`) |
| A standard-software product | frameworks (`FRREEN`) and third-party libraries (`THPALI`) | component vendor (`CMPVD.libraryRef`), third-party and database compatibility (`THPACO`, `DATCOM` `libraryRef`), a protocol's implementing library (`IPCEI.libraryRef`) |
| A shared library | the component catalogue (`CMPNT`) | both shared-library lists (`SHLIEN`, `SHLCP` `componentRef`) |
| A protocol's compliance | industry-protocol compliance (`INPRCO`) | protocol entries (`PE.protocolComplianceRef`) |
| An environment | the environment register (`ENVEN`) | server environments (`SEE.environmentRef`), deployment targets (`DEPTAR.environmentRef`) |
| A supported client platform | the client requirements (`BROREQ`, `DEOSRE`, `MODERE`) | browser, OS and mobile compatibility (`BROCOM.browserRef`, `OCE.osRef`, `MOBCOM.platformRef`), a client application's `platformTargets` |
| A data classification level | the data classification (`DCLSE`) | data-protection classification (`DAPRCL.classificationLevels`), an attribute's sensitivity (`DAATT-SECU`) |
| A security standard | the IT security standards (`SSE`) | standards compliance (`SESTCO.standardRef`) |
| An alert | the alert rules of system operation (`ALERUL`) | the operations requirements' alert definitions (`ALEDEF.alertRuleRef`), a job's `failureAlert` |
| A design decision | the architecture decision records (`ARDE`) | software design (`SDR-DECI-REF`), the architecture specification (`SYARSP-DECI-REF`) |
| A feature's MoSCoW tier and stage | the feature priority register (`FPE.moscowTier`, `FESTAS`) | the MoSCoW analysis and the feature-stage matrix name the feature (`featureId`) and hold no tier or stage of their own |
| A migration phase's stage | the stages (`STAGE`) and migration milestones (`MGMLS`) | `MIPHID.linkedProjectStage` |

Where two sections describe one *policy* — API versioning (`APVEST`), coding
standards (`CSE`), documentation standards (`DOST`) — the named section is the
home and the others describe only the aspect their own section is about,
pointing at the home in their text. Monitoring is split by ownership: the
operations requirements (`OPRE > MAAS`) state what must be observable, system
operation (`SOAM > MONITO`) how it is, and an alert is defined once, as an
alert rule.

#### 6.2.6 Members considered and not modelled

A member a document asked for and the model deliberately does not offer is
recorded here with the reason, so the next request meets the decision rather
than reopening it.

| Requested | Decision | Why |
| --- | --- | --- |
| A locale variant stated inline on its message key | no | The variant is a list entry with its own section id and review status; an inline copy would be a second home for the same fact (§6.2.5). The repeated locale headings of a long rendition are the renderer's concern, not the model's. |

#### 6.2.7 Required means knowable when the section is written

`required: true` says a filled section is incomplete without the field. The
Solution Blueprint is written in Phase 2, before the system exists and often
for a plan driven by gates rather than dates, so a field is required only when
an author can always answer it then. Dates of stages, milestones, goals and
migration phases, minimum versions, and current user counts and data volume are
therefore optional: an author writes the date or the gate (`Gate G7`), the
version or the version policy, and leaves the field empty while the answer is
not yet known. An empty field is the explicit "not yet known"; a placeholder
such as `TBD` or `gate-driven` is a value no reader can tell from a real one,
and is not written.

#### 6.2.8 Section ids named in prose

A text names sections too: a section of the same document as `[ID]`, one of
another document as `[ID](<file>#ID)` (SOM §11.3, *Markdown inside a value*),
and often an id written bare (`INEN-INTE-UC-12`). The instance tier holds what
it can decide (`danglingProseReference`, SOM §9):

1. **`[ID]` names a section of the document.** It resolves when the document's
   roots reach a section with that id in the model (a fixed section id) or
   when the document holds a list item with that effective id (§7.6). Only a
   section-id shaped id whose first segment is a section id of the model is
   read: `[x]`, `[1]` or `[UTF-8]` name no section.
2. **A bare id of a registry the document reaches names an entry of it.** A
   word starts with the item-id stem of a list the document's roots reach
   (`INEN-INTE-` of `INEN-INTE-xxx`) and is longer than it; it resolves like
   `[ID]`. A word qualified by a release (`1.0.2:CHI-ITEM-7`, after a `:`) names
   another release's item and is not read. A bare id of a registry the
   document does not reach is another document's, and so is a link into another document: the document set
   resolves them against every document of the set
   (`crossProseReferenceDangling`) when some document of the set reaches the
   registry, and leaves them alone otherwise.
3. **Only prose is read.** Content leaves and form preambles that hold prose,
   and the text form fields that are no reference (`refersTo`, checked as
   one), enum, code, URL or stated value; embedded members are no prose. Inside
   a value, fenced code, code spans, blockquotes (the review notation),
   review marks, citations and the divs the codec writes are not read. An id in
   a code span is an identifier `:spec-text-references` resolves, as a warning
   (`tom_specs_clitool/doc/process_checks.md`).

### 6.3 Form decomposition

`@Form` sections target **3–10 fields**. Larger forms are decomposed so the
document stays readable:

| Size | Action |
| --- | --- |
| 3–5 | ideal |
| 6–10 | acceptable, no action |
| 11–15 | **light split** — add a narrative `TextSection`, split into 3–4 sub-classes (one per comment group), parent keeps one field per sub-class |
| 16–35 | **standard decomposition** — each `// --- Group ---` block becomes its own `@Form` class; parent shrinks to one field per sub-class |
| 36+ | **deep decomposition** — apply splitting recursively; very large forms need 2+ levels |

Natural boundaries are the existing `// --- Group Name ---` comment markers. Each
extracted group becomes a new class with `@Form`, `@SectionId`, and
`@ContentHelp`.

---

### 6.4 API style of operations and interfaces

A server operation (in its controls, `SVOCT`) and an external interface
(`EIE-IDEN`) carry `apiStyle`, an `ApiStyle`: `tomPost` (one POST endpoint per operation, the Tom
server's convention), `rest` (resources and HTTP verbs), `standardProtocol` (a
protocol the standard defines, such as SCIM or OIDC) and `other`. The field is
optional. An operation without one is `tomPost`; an external interface without
one states nothing. `tomPost` is the server contract of
`codespecs_mapping.md` §7; an operation of another style says in its
description how it is called.

## 7. Section identity

The section-ID scheme is the load-bearing addressing mechanism of the SOM.
Section ids are short, flat mnemonics identifying the *type* of a section (not
its position), written in uppercase alphanumerics and `-` (`[A-Z0-9-]+`).

### 7.1 Class-level `@SectionId` — the section *type* id

- **Every model class has exactly one `@SectionId`.** It is a globally-unique
  mnemonic of **≤6 uppercase letters** identifying the *type* of a section, not
  its position in the tree.
- Document roots use their short codes (`SBP`, `CLA`, `TOM`, `IFM`, `RSP`,
  `ISC`, `ATS`, `IIS`, `SAS`, `XDS`, `QAP`, `DRM`, `TRP`, `CGP`) — the mnemonic
  only, never the `Dxx` class-name ordinal (§2.2). Top-level section classes may
  use 3–4 letters (`SYOV`, `CURS`, `ORGA`); all others use up to 6 derived from
  the class name (`EXTSY` for `ExistingSystemEntry`).
- **Class-level ids are globally unique** across the whole model. When two class
  names would collide, the class closer to the root takes the shorter/cleaner id.

**The 6-letter cap is an error, not a style note** — the validator rejects a
longer class-level id (§10.2). The cap is what keeps a section id readable at a
glance in a docspecs comment, and since §7.2 derives every list container's
prefix from the element class's id, an over-long class id is not paid for once:
it propagates into every container id that points at the class and into all nine
generated SOM languages.

**The recommended mnemonic algorithm.** Left to judgement, three different
algorithms grow side by side — initials (`BackupPolicyEntry` → `BPE`), two
letters per word (`BAPOEN`), and three letters per word, which would spell
`BrowserRequirementEntry` as the nine-letter `BRO`+`REQ`+`ENT`. The third
overflows the cap on any name of three words, the second on four. Derive the
mnemonic like this instead:

1. Split the class name into its CamelCase words.
2. **Drop filler words** — `Of`, `And`, `For`, `To`, `The`, `A`, `In`, `On`.
   They carry no mnemonic weight and would spend a third of the budget.
3. **Drop a trailing generic suffix word** — `Entry`, `Summary`, `List`, `Spec`,
   `Specification` — when at least two significant words remain. It says what
   the class *is* in the model, not what it is *about*, and the container id
   (`…-LST`, §7.2) already says that.
4. Spend the six letters on the remaining words, front-loaded:
   **1 word → its first 6 letters; 2 words → 3 + 3; 3 or more → 2 + 2 + 2 over
   the first three**, later words not represented.
5. Uppercase.

So `AlertDefinitionEntry` → `ALEDEF`, `ExternalSystemContextEntry` → `EXSYCO`,
`OutOfScopeEntry` → `OUTSCO`, `UiComponentEntry` → `UICOM` (a short word spends
less than its share).

The algorithm is a **default, not a law**: it is what a new class should take
unless there is a reason to differ, and the validator enforces only the cap and
the uniqueness (it cannot know which mnemonic reads best). Where the derived id
is already taken, the existing collision rule above decides — the class closer
to the root keeps it and the other takes a hand-picked ≤6-letter variant. That
is how `PhaseGateReviewEntry` is `PHGREV`: its own derivation is `PHGARE`, which
its parent `PhaseGateReviews` already holds.

### 7.2 List container `@SectionId` — the field-suffixed rule

A `List<T>` field is a distinct document section (§4 rule 2) and needs its
**own** container id, formed as:

```text
<elementId>-<FIELDSUFFIX>-LST     (container @SectionId)
<elementId>-<FIELDSUFFIX>-xxx     (numbering @SectionIdPattern)
```

- `<elementId>` is **not authored — it is derived**. It *is* the class-level
  `@SectionId` of the element type `T`, so the prefix is a key that resolves
  back to a class rather than a mnemonic that merely resembles one. Where `T`
  is the untyped `DocSpecsSection` there is no element class, and the prefix is
  the **owning class's** `@SectionId` — matching §7.3, since such a list holds
  free-text sub-sections of its parent and nothing else. The two cases together
  make the rule total: every list container id has exactly one correct prefix,
  and the validator computes it (§7.4). Renaming an element class's id
  therefore means updating every container id that points at it; the validator
  names each one.
- `<FIELDSUFFIX>` is a **hand-authored 4-character mnemonic for the field**,
  written in uppercase alphanumerics. The default is the first four letters of
  the field name (`systems` → `SYST`, `inScopeProcesses` → `INSC`), and most
  fields take it; where those four letters read badly or clash, a better
  4-character mnemonic is chosen instead (`assumptions` → `ASMP`,
  `revisionHistory` → `REVS`). The length is fixed at 4; the letters are a
  judgement call, following the same philosophy as the class-level `@SectionId`
  mnemonics.

```dart
@SectionId('EXTSY-SYST-LST')
@SectionIdPattern('EXTSY-SYST-xxx')
List<ExistingSystemEntry> systems = [];
```

**The scope is universal:** *every* list field carries a field suffix, not only
those with a same-type sibling. This gives one uniform three-token container-id
form across the model instead of two; there are no two-token `<elementId>-LST`
ids.

The field suffix is what makes the id unique, and it works because Dart forbids
duplicate field names within a class — so two same-type lists in one class (e.g.
`ProcessScopeSummary.inScopeProcesses` and `outOfScopeProcesses`) get **distinct**
container ids (`PRSCEN-INSC-LST` vs `PRSCEN-OUTO-LST`) instead of colliding.
Since the prefix is derived, the suffix carries the whole burden: where two
sibling lists share a prefix *and* their first four letters (`MigrationRisks`'s
`riskCategories` / `riskBasedDecisions`), one of them takes a hand-picked
mnemonic (`MIRI-RISK-LST` / `MIRI-RBDE-LST`). The per-class uniqueness check
(§7.4) is what forces that choice.

**The prefix is machine-verified; the suffix is not.** The validator recomputes
`<elementId>` from the element class — or from the owning class for a
`List<DocSpecsSection>` — and rejects any container id that does not match, so
the prefix cannot drift from the class it names. The 4-character suffix stays an
authoring judgement: the validator checks that it is unique among siblings
(§7.4), not that it reads well.

**`@Reference` list fields are outside this rule, not an omission.** A reference
list points at sections owned elsewhere, so it carries no container/pattern pair
at all (§7.4 list-coverage). Its field-level id is a §7.3 inline sub-section id
with a trailing `-REF` — `WorkflowActorEntry.participatingSteps` is
`WAE-PART-REF`: the *owning* class's `@SectionId` plus the field suffix, with no
`-LST`/`-xxx` twin and no element prefix.

### 7.3 Inline sub-section ids

A field-level `@SectionId` on a shape-(3) `DocSpecsSection` member is an inline
sub-section id, named `<PARENT_CLASS_SECTIONID>-<FIELD4>` — the parent class's
own id plus the same 4-character field suffix. A `@Reference` field takes a
trailing `-REF` (e.g. `KEATT-REFE-REF`).

### 7.4 Uniqueness namespaces (enforced by the validator)

The scheme rests on **sibling-scoped**, not globally-flat, addressing: a section
is addressed by **parent path + local container id**. That is the deliberate
choice (the rejected alternative was flat per-document uniqueness, which would
have needed an extra parent discriminator folded into every container id).

- **Class-level ids:** globally unique. Class-level and container ids live in
  **different namespaces** — a container id is never compared against class-level
  ids.
- **Container ids:** unique **within a class** (per-class uniqueness). The field
  suffix guarantees this by construction; the validator enforces it as a guard,
  so a later-added second list cannot silently collide. Error tag:
  `§10.2 @SectionId per-class uniqueness`.
- **Container prefix:** the `<elementId>` token of a container id **is** the
  element type's class-level `@SectionId` — or, for a `List<DocSpecsSection>`,
  the owning class's (§7.2). Recomputed, not merely shape-checked. Error tag:
  `§10.2 @SectionId container prefix`.
- **Type-consistency:** a given container id maps to **exactly one** element type.
  Error tag: `§10.2 @SectionId consistency`.
- **Pattern pairing:** the `@SectionIdPattern` must mirror the container
  `@SectionId` (`-LST` ↔ `-xxx`). Error tag:
  `§10.2 @SectionId/@SectionIdPattern pairing`.
- **List coverage:** every `List<T>` field of section elements — a complex `T`
  or the untyped `DocSpecsSection` — must carry the container/pattern pair. The
  only exemption is `@Reference` list fields, which are pointers rather than
  owned sub-sections. Error tag: `§10.2 @SectionIdPattern list-coverage`.

**Cross-class sharing is legitimate.** Two *different* classes that each declare a
list of the same element type *with the same field name* share one container id
(e.g. `CurrentWorkflowEntry.outputs` and `WorkflowStepEntry.outputs` → both
`WOOUEN-OUTP-LST`). They sit under different parents, so under sibling-scoped
addressing they never collide. Container ids are unique among **siblings**, not
globally. Sharing *within* one class is the case that is forbidden, and the
per-class uniqueness check is exactly what forbids it.

**Same-type sibling lists are resolved by the field suffix, not by the model
shape.** Two or more lists of the same element type in one class are a
legitimate, supported construct: the differing field suffixes give them distinct
container ids, and nothing further is required — no wrapper class, no
discriminator field, no renamed element type. Where a class holds same-type
sibling lists *and* the element type also carries a field naming which list it
belongs to, that field is redundant with its container id and is dropped in
favour of the list membership.

That redundancy holds only because sibling lists **partition** their elements
(§5.9) — membership determines the property exactly when each element sits in
one list and no other. §5.9 guarantees the partition, so one further condition
decides the field:

- **The field must add no state that is not otherwise expressible** — neither by
  the lists themselves nor by another field of the same element. A scope field
  offering "Deferred" alongside In-/Out-of-Scope adds nothing where the element
  already carries a target-phase field.

A field that survives that test is kept, and its hint is rewritten to describe
the state **intrinsically** rather than by restating which list the element is
in. The same applies where an element type is used by both a grouped and an
ungrouped list: the field carries the grouping only for the ungrouped entries,
and the hint says so.

### 7.5 Lists — the `*-LST` container is a real section

A `List<Foo> field` with `@SectionId('FOO-FLD-LST')` +
`@SectionIdPattern('FOO-FLD-xxx')` maps to **two** nesting levels:

```text
<owning section>
└── FOO-FLD-LST         ← the list CONTAINER section (one per list field)
    ├── FOO-FLD-1       ← item 0, a full Foo sub-tree (1-based)
    ├── FOO-FLD-2       ← item 1
    └── …
```

- The container groups the whole list; a list is a distinct document section
  that must have its own id.
- Each item is a sub-section of the container, numbered from the
  `@SectionIdPattern` with a **plain 1-based counter** (`FOO-FLD-xxx` →
  `FOO-FLD-1`, `FOO-FLD-2`, …) — **not** zero-padded.
- Per §4 rule 2 the container's own content has no model-defined meaning. The
  generated schema pins it as always-empty (min/max-text-length 0), and the
  yaml container mapping holds only the item keys.
- The md heading tree, the yaml tree, and the object model are structurally
  isomorphic: the container is its own nesting level in all three.

### 7.6 Stored per-item section ids

List items can carry **stored** section ids: date-lettered generated ids
(`GOAL-ITEM-GL1`) or explicit overrides (`SpecDocument.setItemSectionId`,
`SomNode.$sectionId`, `SomList.add(sectionId:)`), validated for list-scoped
uniqueness. Items without a stored id are **anonymous** — identified by their
1-based positional pattern id.

Stored ids are persisted by **both** wire formats. The md exporter renders a
stored id in the item's `<!--[id]-->` comment (the positional pattern id is used
only as a fallback for anonymous items); the md parser accepts and keeps stored
ids. Parse-side positional matching of anonymous items is kept: `<member>-<n>`
and the `@SectionIdPattern` with `xxx` as a *number* both resolve to anonymous
item `<n>` (never stored); any other id under the container opens the next item
*with* that stored id.

Schema interaction: the generated `pattern-check-id` compiles the
`@SectionIdPattern` `xxx` to `.+` — a **stem check** (`^FOO-FLD-.+$`). Numbering
and list-scoped uniqueness are runtime-owned, not schema-owned, so surfaced
date-lettered ids and explicit overrides validate against their own schema.

### 7.7 Instance numbering in live documents

The `-xxx` placeholder is replaced at document-edit time by a generated suffix.
This behaviour is owned by the `tom_som_<lang>_runtime` generators and pinned by
the emitter/conformance tests; it is **not** something model authors hand-write.
Authors do, however, need to know the contract, because the editor and every
language binding expose it.

**Suffix format — two-letter date code + within-day sequence number:**

- **Month** → letter `A`…`L` (Jan = A … Dec = L).
- **Day** → `A`–`Z` for days 1–26, then `0`–`4` for days 27–31.
- **Sequence** → `max(existing number for that day) + 1`.

So a metric added on **March 5** yields `…-CE1` (C = month 3, E = day 5), the
next same-day item `…-CE2`, etc.

**The runtime rules (all nine languages behave identically):**

| # | Rule |
| --- | --- |
| 1 | **Max+1 within the day.** A new item takes `max(existing same-day number) + 1`. Ids **never renumber** on delete; deleting the current max frees that number for reuse. |
| 2 | **Section id and sequence path are decoupled.** The stored section id identifies the item; its position in the list is a separate, positional address. Reordering a list changes positions, never ids. |
| 3 | **An explicit id override keeps the pattern prefix.** Callers may supply the numbering suffix, but not a different prefix — the prefix is fixed by the `@SectionIdPattern`. |
| 4 | **The pattern prefix is the pattern minus its trailing `x` run** (`EXTSY-SYST-xxx` → `EXTSY-SYST-`). |
| 5 | **Duplicate ids are rejected**, not silently accepted — the add-with-id path raises a section-id-collision error. |
| 6 | **Serialization order is opt-in.** Emission order follows `@SerializationOrder`; nothing is reordered implicitly. |
| 7 | **Structural accessors never collide with a model member name.** The section id, headline and code-spec accessors are `$`-namespaced (or the nearest per-language equivalent); the plain-named ones (`doc`, `path`, `isEmpty`, `canHaveContent`) are protected by renaming the *generated* accessor instead. See `som_multiplatform_spec_model.md` §10.1. |
| 8 | **Conformance is corpus-pinned** — the numbering behaviour has its own golden corpus files, separate from the document-format corpus. |

**Add API — three variants per language:** a plain add (today's date, next
number), an add-on-date variant taking month + day, and an add-with-explicit-id
variant. Dart: `add` / `addOn` / `addWithId`; Go: `Add` / `AddOn` / `AddWithID`;
Rust: `add` / `add_on` / `add_with_id`; C: `som_list_add` / `som_list_add_on` /
`som_list_add_with_id`; C++: `add()` / `addOn()` / `addWithId()`.

---

## 8. Headlines

Headline storage and rendering are governed by five rules:

1. **Every section stores a headline** (fixed sections and list items),
   persisted in md and yaml. For list entries the headline is per-instance
   free text — those are the sections whose meaning cannot be predetermined.
2. **`@Headline(String text)`** predefines the headline for fixed-meaning
   sections in the model. The predefined headline prefills the editor on section
   creation and is the render fallback; the **stored headline always wins** and
   remains editable.
3. **Render precedence:** `stored headline > @Headline default > name
   derivation`. The derivation fallback is Title-Case of the member name for
   fields and containers (`introductionAndScope` → `Introduction And Scope`),
   and `<ElementTitle> <seq>` for list items, where the element title is the
   Title-Case element class name with a trailing `Entry` dropped.
   A field-level `@Headline` on a scalar list titles the **container** only —
   item stems stay name-derived unless the *element class* carries a class-level
   `@Headline`. The schema `title-format` document name resolves
   `root @Headline > @Document name > split-Pascal fallback`.
4. **No title/id form fields.** The stored section headline and the `@SectionId`
   (or, for list entries, the owning list's `@SectionIdPattern` item id) are the
   **sole authoritative** title and id of a section. Neither is ever duplicated
   inside a `@Form` field, a scalar, or `content`: there is exactly one storage
   slot per value (the heading text; the id comment) and exactly one way to read
   it, so no role marker is needed. A list entry's short human code belongs in
   its heading (e.g. `FR-01 — Capture orders`), not in a form field. Such an id
   is still **referenceable**: `refersTo: ['FRE.@sectionId']` resolves against
   the stored item id directly (§6.2 rule 6), so the single-slot rule costs no
   enforceability. See §8.1 for what the rule does *not* cover — a name-shaped
   field is only a violation when the name it holds is the entry's own — and
   §8.2 for why only the name half of the rule is checked mechanically.
5. **Editor strict mode** — headlines and ids are editable only for list-entry
   sections; fixed sections show their stored/default headline read-only.

The md parser compares parsed heading text against the *effective default*
(stored > `@Headline` > derivation) and stages a stored headline only on
difference, so untouched documents stay byte-stable.

### 8.1 Which name fields rule 4 forbids

Rule 4 bites on **a name-shaped form field holding the name of the list entry
it sits in**. Most name-shaped fields hold something else and are perfectly
legal, and the two look identical in source — so the boundary is drawn
structurally, and the static tier draws it (§10.2 invariant `NO-RESTATED-NAME`).

**Where the rule applies.** Only beneath a **list-entry class**: the element
type of a complex list carrying `@SectionIdPattern`. Such a section's headline
is per-instance free text (rule 1) — it *is* the entry's name, so a form field
holding that same name is a second storage slot for one value. A field on a
**fixed** section is never a violation: its heading is predetermined by
`@Headline` or derivation, so it stores no name and the form field is the only
slot the name has. `SystemSummary.systemName` and `DomainOverview.domainName`
are legal for exactly this reason.

The scope is **transitive**. An entry's identification block is as often an
extracted class (`BusinessProcessEntry.identification` → `ProcessIdentification`)
as an inline `@Form` member (`ActorEntry.identification`), and the two must be
judged alike — otherwise extracting a class defeats the rule. A field is
therefore weighed against the nearest enclosing list-entry class, not against
the class that happens to declare it.

**What counts as name-shaped.** A form field named exactly `name`, `title` or
`label`, or whose name ends in `Name`, `Title` or `Label`.

**When it names the entry itself.** A bare `name`/`title`/`label` can mean
nothing else, so the shape alone decides. Otherwise the field's *stem* — its
name with the trailing `Name`/`Title`/`Label` removed — is compared against the
entry's *subject*, its class name with a trailing `Entry`, `Record`, `Spec`,
`Section`, `Item`, `Ref` or `Details` dropped. `ComponentEntry.componentName`
restates its heading; `ComponentEntry.vendorName` does not.

**Two exemptions**, both read off the field rather than declared, so neither can
drift out of step with what it describes:

- **(b) The field is a registry key** — some `refersTo` elsewhere in the model
  resolves to it (`AZRO.roleName`, `DAENT.entityName`). Its value is then a
  stable identifier other sections are matched against, not merely the entry's
  display title, and the exact-match contract it carries is not one a free-text
  heading can meet.
- **(c) The field is itself a reference** — it declares a `refersTo` of its own,
  so it names the section it points at rather than the one it sits in
  (`RoleReferenceEntry.roleName`). Where such a value reads like the entry's
  heading, the reference field is the authoritative slot and the heading renders
  it, so there is still exactly one authority.

Everything else name-shaped beneath a list entry is a duplicate, and the
headline carries it.

### 8.2 Why the id half of rule 4 is author-enforced

Rule 4 gives a section's id the same single-slot treatment as its headline, but
only the **name** half is checked statically (§10.2 invariant
`NO-RESTATED-NAME`). The id half
is left to the author. That is a decision taken on the model's own evidence, not
an omission: the three discriminators that decide the name half do not transfer,
and one of them is actively **inverted** here.

**A list entry has one name, but may legitimately have two ids.** Its headline
is per-instance free text (rule 1), so a name-shaped field whose stem is the
entry's subject can only be that headline written twice. An id-shaped field has
a second honest reading — the identifier the **specified system** will carry.
`DomainEnumValueEntry.valueId` holds the enum constant (the `@Case` token);
`ScreenElementEntry.elementId` holds `btn-submit`; `NavigationItemEntry.itemId`
holds `nav-customers`; `TabItemEntry.tabId` is unique *within its tab bar*. None
of those is this document's numbering of the entry; each is specification
content the generated code carries.

**The two id namespaces are disjoint by construction**, so the section id cannot
absorb the domain one. §7.7 rule 3 keeps the pattern prefix on an explicit id
override, so a stored item id always reads `<PREFIX>-<suffix>` — `btn-submit`
and `ACTIVE` can never be one. The name half always has a fix available (move
the value into the heading); the id half has one for only *one* of its two
readings.

**Shape cannot tell them apart.** `AssumptionRegisterEntry.assumptionId`
(labelled `ASM-NNN`) and `ScreenElementEntry.elementId` (`btn-submit`) are the
same field shape beneath the same kind of class, with the same stem-to-subject
relation. What separates them is the prose of the label and hint — the author's
intent — not a structural property the validator can read. Binding the check to
that prose would be a heuristic dressed as an invariant.

**And exemption (b) is inverted for ids.** For names a registry key *must* be a
real field: there is no reserved slot for a headline, so a `refersTo` matching on
a name has nowhere else to point. For ids §6.2 rule 6 provides `@sectionId`, so
a registry key never *needs* a field — a reference that wants the entry's
document id points at `<SID>.@sectionId` and the field is redundant. "Something
refers to it" is therefore no evidence that an id field is legitimate: the four
requirement families are referenced from eight sites through
`<FAM>.@sectionId` and carry no id form field at all.

**What the author checks instead.** Would the value still mean something if this
document were thrown away and only the built system remained? If yes, it is the
system's identifier and the field is its only slot — keep it. If it is a serial
number for this document's own register (`ASM-001`, `STK-003`, `RISK-001`), it
is the entry's section id written a second time: it belongs in the heading,
where §6.2 rule 6 keeps it referenceable.

---

## 9. Annotations

The annotation vocabulary lives in `tom_specs_core`. The **per-annotation
reference** is [`tom_specs_core/README.md`](../../tom_specs_core/README.md). This
section catalogues the vocabulary so an author knows what exists and when to
reach for each, and states the mapping semantics of each.

### 9.1 The vocabulary by group

**Identity & structure:** `@Document`, `@SectionId`, `@SectionIdPattern`,
`@Headline`, `@Form`, `@ContentType`, `@Unused`, `@Reference`,
`@SerializationOrder`.

**Cardinality & ordering:** `@Min`, `@Max`, `@Position`, `@ForEach`,
`@AccessKey`.

**Traceability:** `@MapsTo`, `@DetailedIn`, `@StandardReferences`.

**Links between places (section automation, §9.7):** `@SyncedWith` with its
`ListRelation` values and the enum `LinkRelation`, `@SummaryOf`, `@SameAs`,
`@DerivedFrom` (with `DerivationKind`), `@ExtractsLinks` (with `ExtractMode`),
and `InverseOf` — the value classes of the `Field` qualifiers `summaryOf:`,
`derivedFrom:` and `inverseOf:`. They state which places of the model are kept
equal, derived or linked, so the runtimes can keep them so.

**CodeSpecs link:** `@CodeSpecKind(List<CodeSpecPart>)` — the general,
type-level DocSpecs→CodeSpecs mapping on a SOM section class; and
`@CodeSpecsProjection()` — marks a generation-projection `@Document` (§2.5).
The concrete instance-level forward link is the `codeSpec` member on
`DocSpecsSection` (§5.2); the backward code→doc link is `@DocSpec`/`DocRef`,
which lives in `tom_code_specs`, not here.

**Follow-up taxonomy:** `@FollowUpKind(List<FollowUpProcess>)` — tags a SOM
follow-up subtree root with its process taxonomy.

**No artifact:** `@NoArtifact(NoArtifactReason, {note})` — the third routing
verdict beside the two above, for a section that feeds nothing (§10.2
`ROUTE-TOTAL`). Its reason is one of four: `container`, `overview`, `view`, and
`generation` — a section the CodeSpecs generator reads to place what it emits.
The generation-unit register is that section:
`SolutionArchitectureAndTechnology.generationUnits` (`GENUN-UNIT-LST`), each
`GenerationUnitEntry` naming a unit's `unitId`, its `GenerationUnitKind`
(client, server, shared, other), the deployment target (`DEPTAR`) or
architecture component (`ARCM`) it builds — at least one of the two — and its
`mappings` (`GEMAP-MAPP-LST`): per area, the mapper that writes it, several for
one area where it is written for two technologies — and its `emitters`
(`GEEMI-EMIT-LST`): the standards the unit ships besides its code, each an
emitter id (`openapi`, `jsonschema`, `icu`, `asyncapi`, `markdown`; `irspecs_ir.md` §10 in
`tom_core_codespecs/doc/`).

**Validation & authoring guidance:** `@Prefix`, `@PatternCheckId`,
`@PatternCheck`, `@TextRequired`, `@MaxDepth`, `@AllowedTags`,
`@ValidationPrompt`, `@MinLength`, `@MaxLength`, `@ContentHelp`, `@Comment`.

**Form-field qualifiers** (named parameters of `Field`, not annotations):
`required`, `hint`, `refersTo` and `multiple` (§6.2), `countOf` (§6.2.2),
`code`, `multiParagraph`, `url` and `deprecated` (§6.2.3 and the subsections
after it), `productOf` and `rankOf` (§6.2.4), `derivedFrom`, `inverseOf` and
`summaryOf` (§9.7). `code` and `multiParagraph` only shape how a value is
written, `deprecated` closes a field to new values, and the three link
qualifiers relate a field to other places; all six are model-only
(`docSpecsFieldQualifierBindings`).

Two authoring notes with model-wide consequences:

- **`@Headline` supplies a *default* only** — see §8.
- **`@SerializationOrder` is stamped in bulk**, not hand-maintained, by
  `tomspecs :model-stamp-order`.

### 9.2 Mapping semantics

| Annotation | Applies to | Meaning in the mapping |
| --- | --- | --- |
| `@Document(name, description, basedOn:)` | root class | Top-level document section; supplies the schema id (kebab-case `name`) and `major.minor` version. |
| `@SectionId(id)` | class, `List<T>` field, or `DocSpecsSection` field | §7: class id / `-LST` container id / inline sub-section id. |
| `@SectionIdPattern(pattern)` | `List<T>` field | Per-item numbering template, mirrors the container id with `-LST` → `-xxx`; validator enforces the pairing. |
| `@Headline(text)` | class or field | Predefined default headline (§8). |
| `@Form([Field…])` | class or `content` field | Form section: scalar fields serialize as `FieldName: value` lines. `Field(name, type, hint:, required:)`. No field carries the section title or id (§8 rule 4). |
| `@ContentType(type, description)` | `content` field | Content medium (`markdown`, `sql`, `dart`, …). Non-`form` types forbid sibling scalar fields. |
| `@ContentHelp(text)` | class or member | Authoring guidance → schema `description`. |
| `@Comment(text)` | class or field | Inline human note (outliner display; `Seeds → XX` provenance). |
| `@Min(n)` / `@Max(n)` | `List<T>` field | Item-count bounds → schema `min-count`/`max-count`. |
| `@Unused()` | `content` field | Structural container: no prose is *expected* here (§5.6). Carried to consumers as the meta node's `unused`; the section, its slot and its `canHaveContent` are untouched. |
| `@SerializationOrder(n)` | every member | Sibling emission order in every observable surface. Stamped in bulk by `tomspecs :model-stamp-order`. |
| `@Reference(description)` | field | Points at data owned elsewhere; renders as an ordinary content-kind inline sub-section keyed by its field-level `…-REF` id whose *value* is the referenced section id. Never followed in traversal; excluded from ownership/cycle/list coverage. |
| `@MapsTo(Type)` | class | Seed node of a Phase 3 DocSpec in the master model — the whole subtree flows to that document. |
| `@DetailedIn(Type)` | class | Promoted to a top-level entry of a Phase 3 DocSpec; must have a `@MapsTo` ancestor (§10.2). |
| `@StandardReferences(standards, connotation)` | class or field | Public-standard provenance + meaning; carried in the meta-data. |
| `@SyncedWith(Type, detailOnly:, heldHere:, relations:)` | class, or a form member | The section is kept in sync with the section of the same id in the other document (§9.7). |
| `@SummaryOf(detail, document:, match:, relation:, repeats:)` | list field; `Field.summaryOf` | The list (or reference field) summarizes the detail list `detail` (§9.7). |
| `@SameAs(holder:)` | section field | The section is a copy of the section of the same class the document holds at the holder position (§9.7). |
| `@DerivedFrom.copy` / `.rows` / `.lookup` | section or list field; `Field.derivedFrom` | The value is derived from other places of the document (§9.7). |
| `InverseOf(fields)` / `InverseOf.symmetric()` | `Field.inverseOf` | The reference field is one end of a link stored at both ends (§9.7). |
| `@ExtractsLinks(from:, ref:, set:, mode:)` | list field of link rows, repeatable | The rows are kept in step with the ids named in text places (§9.7). |
| `@Prefix`, `@PatternCheckId`, `@PatternCheck`, `@TextRequired`, `@MinLength`, `@MaxLength`, `@MaxDepth`, `@AllowedTags`, `@ValidationPrompt`, `@Position`, `@ForEach`, `@AccessKey` | various | Validation/schema constraints; captured into the meta tree's generic `extra` list and mapped by the schema generator (§9.5). |

### 9.3 Visible vs schema-only

Annotations are split into **visible** (they affect outline rendering) and
**schema-only** (used for schema generation and validation but not shown in the
outline unless `--show-schema-annotations` is passed). The full split is the
table in §11.2.13.

### 9.4 What the model constrains, and what it does not

The model's contract with an author is **structural**: which sections exist,
what nests under what, how many of each (`@Min`/`@Max`), which ids they carry
(`@SectionId`/`@SectionIdPattern`), and — for form sections — which fields are
present and required (`@Form`/`Field`). Prose bodies are **guided, not
constrained**: `@ContentHelp` and `@ValidationPrompt` tell an author what to
write, and `@ContentType` says in what medium, but nothing rejects a body for
its wording.

That is a deliberate boundary, and it is why the model carries **no text-body
regex annotation**. The DocSpecs vocabulary offers one — a section type may
declare `pattern-check-text`, and every SOM runtime's validator enforces it
against the section's text — but TomSpecs never emits it, because there is no
model-side annotation to emit it from. A section's prose is where a human says
something the structure cannot say for them; a regex over that prose checks
spelling, not meaning, and buys a false sense of validation at the cost of
rejecting correct documents.

The wider point: the whole **validation & authoring guidance** group is
currently *available* rather than *exercised* — `tom_specs_model` has no call
site for any of `@Prefix`, `@PatternCheckId`, `@PatternCheck`, `@TextRequired`,
`@MinLength`, `@MaxLength`, `@MaxDepth`, `@AllowedTags` or `@ValidationPrompt`.
Every one of them is nonetheless mapped end-to-end by the schema generator and
covered by a test (§9.5), so a model that *does* reach for one gets a schema
that enforces it — availability here is a wired surface, not an intention. But
the documents themselves lean entirely on structure. An annotation added to
close the `pattern-check-text` gap would have no call site at all, and an
annotation with no call site is speculative (see `clean_code_principles.md`).
Should a document ever have a real text-body pattern to enforce, the annotation
is a small addition — declare it in `tom_specs_core` beside `@PatternCheck`, map
it in the schema generator from the meta tree's `extra` capture exactly as
`@PatternCheck` is mapped today, and give it a binding in the §9.5 table.

### 9.5 Every annotation has a declared destination

The vocabulary is not open-ended: an annotation exists to reach the DocSpecs
schema, or it exists to serve the model's own machinery. Which of the two, and
for the first kind *which schema key*, is declared once — in
`tom_specs_clitool/lib/src/docspecs_annotation_mapping.dart` — and checked
mechanically from both ends:

- **Totality** — every class declared under `tom_specs_core/lib/src/annotations/`
  names a destination. Adding an annotation without deciding where it lands
  fails the test rather than shipping a construct that does nothing.
- **Realisation** — every declared `schemaKey` is actually emitted by
  `docspecs_schema_generator.dart` into a generated schema. A claim that is only
  a claim fails too.

This matters because §9.4's "available but not exercised" state is exactly the
state in which an unwired annotation is invisible: with no call site there is no
generated output to diff, so nothing else in the toolchain can notice that a
documented construct does nothing. The two-sided gate is the substitute for that
missing diff.

A *model-only* binding is a decision, not an omission, and carries its reason:
`traceability` (the master model's own cross-links — `@MapsTo`, `@DetailedIn`,
`@StandardReferences`, `@Reference`, `@CodeSpecKind`, `@FollowUpKind`),
`generation` (drives emission, not document content — `@SerializationOrder`,
`@Comment`, `@OneOf`, `@Case`, `@CodeSpecsProjection`), or `structural`
(`@Unused`).

Three schema-bound annotations are constrained by DocSpecs' own shape rather
than by the model: `access-key` and `for-each` live on `document: sections:`
entries and `position` in `subsection-declarations`, both keyed by
document-section name. So `@AccessKey` and `@ForEach` are only expressible on a
*top-level* section, and `@Position` only one level below the root; deeper
ordering stays declaration order.

Annotations reach the nine language runtimes through the meta tree, which
carries them whether or not they occupy a named slot: `MetaTreeBuilder`'s
slotted set gets a field, and everything else rides `MetaNode.extra` with its
full argument map. An editor built on any runtime therefore sees the whole
vocabulary, not the schema-bound part of it.

### 9.6 Doc comments vs annotation text — who says what

A model declaration carries prose in up to three places, and they are **not**
interchangeable. Each has one job, and writing the same thing twice is the
failure this rule exists to prevent: two copies of a sentence drift, and the
reader cannot tell which one is current.

| Carrier | Answers | Reaches |
| --- | --- | --- |
| the `///` doc comment | *What is this?* — the section's identity, and how it differs from its siblings | the meta as `doc`, and every generated facade in all nine languages |
| `@ContentHelp` | *How do I fill it in?* — procedure, checklists, what good looks like | the meta as `help`; rendered beneath the doc comment under an **Authoring guidance** heading |
| `@Form` `Field(…, 'Label', hint: …)` | *What is this one value?* | the meta as `label`/`hint`, rendered on each generated accessor |

So:

- **A doc comment must not paraphrase its own `@ContentHelp`.** The two are
  rendered together, one after the other, so a paraphrase produces two
  near-identical paragraphs in every language's API reference. Where the help
  already says everything, the doc comment is one sentence of identity and
  stops.
- **A doc comment on a `@Form` member must not list the member's field labels
  or hints.** Those are already carried and already rendered per accessor
  (SOM §10.2). What the member's own comment owes the reader is what the
  *group* is for — the question this band of fields answers, and what belongs
  here rather than in a sibling section.
- **A doc comment must not restate `@Headline` or `@SectionId`.** Both are
  carried, and both are visible in the outline beside the member.

**A `@Form` field name is not a Dart identifier.** `[role]`, `[valueId]`,
`[MessageKeyEntry.key]` — these name entries of a `@Form([...])` annotation,
not members of a class, so a dartdoc `[reference]` to one can never resolve and
makes `dart doc` warn. Write them in backticks. The package enables
`comment_references`, so an unresolvable reference fails `dart analyze` at edit
time rather than surfacing later as a documentation-build warning.

**Use `§` only for a TomSpecs document.** An external standard's clause is
written out — "ISO/IEC 25010:2023, section 4.2", never "ISO/IEC 25010 §4.2".
The section-citation check (buildkit's `docs.section-refs`) reads every `///`
comment in the model and resolves `§N` against the TomSpecs doc set, so a
section mark aimed at an external standard is a check failure. The
`@StandardReferences` entries use `§` freely because they are annotation
*arguments*, which the check does not read — but see
SOM §10.2: text that the emitter renders into generated source *is* read, so
this constraint follows the text, not the carrier.

---

### 9.7 Links between places

Some facts stand at two places: in the Solution Blueprint and in the Phase 3
document that details it, in a summary list and its detail list, at both ends
of a link, or in a value computed from rows. The link annotations of
`tom_specs_core` state which places those are and how they relate, so the
runtimes can keep them so (check them, derive them, carry them across). The
annotations are written into the meta like `@CodeSpecKind`
(`tom_specs_model_meta_schema.md`) and are model-only `traceability`
(§9.5). They link places of one product's documents; a section two products
share is linked by an entry of the shared sections register instead (§9.7.1).

**Places.** Every link annotation names places with one grammar, the one
`refersTo` and `productOf` use:

- **A form field:** `<FORMSECTIONID>.<field>` — the form addressed by its
  section id: the class id for a class's own content form (`FRE.status`), the
  inline sub-section id for a form member (`RETRAR.relatedScreens`,
  `RQDEP-RELA-REF.ref`). A `@Reference` member's form is a place of its own
  class like any other form member; its target is never followed (§9.2).
- **A whole form:** `<FORMSECTIONID>`.
- **A heading:** `<SECTIONID>.@headline` — the section's stored headline.
- **A section's text:** `<SECTIONID>.@content` — its own `content`.
- **A list:** `<LIST-ID>` — the `-LST` container; its elements are matched by
  their stored section ids.
- **A registry id:** `<SECTIONID>.@sectionId`, as in `refersTo`.
- **Scope.** A place resolves inside the subtree of the class that carries the
  annotation. Written `./<…>`, it resolves beneath the nearest list element
  above the annotated member (the requirement a dependency row belongs to).
  Where one section id is reachable twice in that subtree, the place is a
  `/`-joined path from the annotated class (`FRE/REQDEP/RQDEP.description`):
  its segments name every section on the way except the scope's own root and
  the `-LST` containers. An ambiguous short form is an error.
- **Filters** (`where:`) use `countOf`'s grammar,
  `<SECTIONID>.<field>=<value>`, with alternatives joined by `|`
  (`RQDEP.dependencyType=conflict|bidirectional`, §6.2.2).

**The vocabulary.**

| Link | On a class | On a member (section or list) | In a `@Form` `Field` |
| --- | --- | --- | --- |
| A section in sync with another document | `@SyncedWith(…)`, beside `@DetailedIn` or alone | on a form member | — |
| A summary of a detail list | — | `@SummaryOf` on the summary list | `summaryOf:` on a multi-valued `refersTo` field |
| A section reached twice in one document | — | `@SameAs` on the copy's section member | — |
| A derived value | — | `@DerivedFrom` on a section or list | `derivedFrom:` |
| The two ends of one link | — | — | `inverseOf:` (needs `refersTo`) |
| Link rows from text | — | `@ExtractsLinks` on a list of link rows, repeatable | — |

- **`@SyncedWith(document, {detailOnly, heldHere, relations, note})`** — the
  annotated section is kept in sync with the section of the same id in
  `document`. `detailOnly` names the places below this section only the other
  document carries (beyond what `@DetailedIn` cuts); `heldHere` the places
  whose value this document holds (all others are held by `document`);
  `relations` the lists and multi-valued reference fields whose relation is
  not `equal`, each a `ListRelation(place, relation, {where})`.
- **`LinkRelation`** — how the elements of the annotated place relate to the
  other place's, read from the annotated side: `equal`, `subset` (the
  annotated side may hold fewer) or `superset` (it may hold more). A relation
  other than `equal` stands only on a list or a `multiple` reference field.
- **`@SummaryOf(detail, {document, match, relation, repeats, note})`** — the
  annotated list (or reference field) summarizes the list `detail` of
  `document` (this document when null); where the list's id is reached at
  several places, `detail` is a `/` path from a section of the model
  (`FUDI/DSRC-ITEM-LST`, the full distribution's recipients). `match` is the
  field of a summary element naming its detail element (null: the summary
  element carries the detail element's own section id, which a list item can
  only where both lists share their id prefix); `relation` defaults to
  `subset`, since a summary shows a selection; `repeats` maps summary places
  to the detail places whose values the summary repeats. A summary carries
  content: its elements say what each entry is about, and may be of the
  detail list's own class — then every value the summary element fills,
  its `match` field aside, repeats the detail element's (the key metrics'
  `PME.metricRef`, the selected recipients' `DSRC.recipientRef`).
- **`@SameAs({holder, note})`** — the annotated section member holds a copy
  of the section of the same class the same document holds at another
  position, the **holder**. `holder` names it by the section ids of its path
  from the document root, its last ids as far as needed (`ACPLN/ACRITL`);
  null when every document reaching the member reaches the class at one other
  position only, which is then the holder. The two positions always agree,
  the holder's values winning; the copy is not edited where it stands:
  `deriveFields` writes it from the holder, the validator reports a copy that
  differs, and the Markdown rendition marks the copy, so the MD Browser shows
  it read-only and leads to the holder (or edits both through `tomspecs`).
  No member of the model carries it today: a summary that states its
  elements in short and names them is a `@SummaryOf` list (the
  acceptance-criteria summary's `ACSUM-ITEM-LST` names each criterion of
  `DACEN-ITEM-LST` by `criterionId`), not a copy.
- **`@DerivedFrom`** — the value is derived, in one of three shapes
  (`DerivationKind`): `copy(source)` (another place's value); `rows(source,
  {where, key, by, take, map})` (the places `take` of the rows of `source`
  matching `where` and, with `key` and `by`, whose field `key` equals this
  element's `by` — the rows of a list shared by all elements that belong to
  this one; on a list member `map` builds one element per row); `lookup(source,
  {key, by, take, newest})` (the places `take` of the row whose field `key`
  equals this element's `by`; without `key` and `by` every row matches; with
  `newest`, the matching row whose field `newest` holds the highest version
  wins, whatever the list order — a tie goes to the later row —, else the last
  row in list order, and with `key` and `by` exactly one row must match). A
  place derived with `newest` follows the revision history: in a release in
  work `deriveFields` writes it plain, not as a release change mark, the
  revision entry it follows being the change of record.
  One `take` into a multi-valued reference field writes the ids
  comma-separated; several into a text field write one line per row, the
  values joined by ` — `. A field carries at most one of `derivedFrom`,
  `countOf`, `productOf` and `rankOf`.
  A stored reference list naming ids of its registry that no source row
  gives is **unbacked** (`derivedValueUnbacked`, with the ids): deriving it
  would drop them, so `deriveFields` leaves the value and proposes one source
  row per id instead, of the type the `where` names and, with `key` and `by`,
  carrying this element as its key (marked in a document under review); a
  link unbacked at both ends is one row, proposed once. A reviewer who
  rejects a row removes its id from the value.
  A list derived with `map` is held **item by item**: an item a row gives
  that the list lacks is `derivedItemMissing` (at the list, once per row), an
  item no row gives is `derivedItemUnbacked` (at the item, unless it holds
  none of the mapped values yet). `deriveFields` adds the one and proposes the
  deletion of the other; an item that stays keeps everything beneath it — its
  headline, its own subsections, the values the `map` does not set. The
  step-up policy's operations (`SUAP > SUOPE-OPER-LST`) are such a list,
  derived from the operations whose controls ask step-up (`SVOCT.stepUp`).
  A list whose items group or select what the lower levels hold, with prose
  no source gives, is not derived but checked: `tomspecs
  :spec-blueprint-coverage` holds the in-scope items, the access handler
  registry and the screen actions to the requirements, the handlers named and
  the operations' caller screens.
- **`InverseOf(fields, {where})`** — the reference field is one end of a link
  stored at both ends; `fields` names the other ends, one per registry of the
  field's `refersTo` that has a field pointing back. `InverseOf.symmetric()`
  stores the link on both entries in the same field. Both ends declare it,
  each naming the other. An end belongs to its **entries**, the list
  elements it lies beneath: `RT-TRAC.relatedUseCases` to the requirement that
  holds `RT`, which is what `INTR.relatedRequirements` names; a field of a
  link row (`PAPOR1.relatedGaps`) to the pain point that holds the row, which
  is what `GAENDI.relatedPainPoints` names. A symmetric link row
  (`RQDEP-RELA-REF.ref`) names the entry that holds its list: a conflict row
  on requirement A naming B is answered by a conflict row on B naming A.
- **`@ExtractsLinks({from, ref, set, mode, note})`** — the annotated list of
  link rows is kept in step with the ids named in the text places `from`: a
  found id gets a row whose `ref` holds it, with the values `set`;
  `ExtractMode.generate` writes missing rows, `ExtractMode.warn` only reports
  them. An id is found by exact match of a registered section id; the
  element's own id is skipped; an id that already has a row gets no second
  one; only rows whose `set` values match are touched.

**The rules.**

- **Every value both documents hold agrees**, status included.
- **The holder's value wins where both documents hold the place.** Under
  `@SyncedWith` the other document holds every shared place unless this one
  names it in `heldHere`, and `backfill` writes the holder's value into the
  Blueprint.
- **What only the Blueprint holds is the agent's.** A value only the Blueprint
  fills (`sharedValueOnlyInBlueprint`) and an element or id only the Blueprint
  holds (`sharedElementOnlyInBlueprint`) have resolution `agent`: nothing in
  the documents tells whether the Phase 3 document emptied or removed it or
  the Blueprint gained it after the Phase 3 document was written, so
  `backfill` never clears or removes it, and the finding's message claims
  neither. The agent decides, asking the user where the documents do not say.
- **A difference is classified before it is counted.** Where both documents
  hold a value and it differs, the set validation reports
  `sharedValueDiffersInWhitespace` when the two are equal once every run of
  ASCII whitespace (space, tab, line feed, carriage return, form feed,
  vertical tab) is one space and the ends are trimmed — line wrapping —;
  `sharedValueDiffersInNotation` when they hold the same words in the same
  order; and `sharedValueDiffers` otherwise, so `countsByCode` sizes the
  content work apart from the notation. The words of a value are read in four
  steps, the same in every runtime:
  1. a paragraph (text between blank lines) whose whole text, its whitespace
     collapsed, is the legacy provenance note `_Extrapolated — see <x>._` is
     read as `<x>`;
  2. a Markdown link `[text](target)` is read as its text (the target holds no
     whitespace);
  3. a code span holding a section path — two or more non-empty parts without
     whitespace joined by ` > `, `` `A > B > C` `` — is read as its last part,
     any other code span as its content;
  4. a word is a maximal run of ASCII letters and digits and of characters
     above U+007F; everything else — marks, punctuation, whitespace, the
     arrows of a citation (`(-> C5.1)`, `(<~ source)`) — only separates words.

  So `(C5.1)` and `(-> C5.1)`, `(FR-51, FR-57)` and `(FR-51) (FR-57)`,
  `` `DAENT-X > DAATT-Y` `` and `[DAATT-Y](#DAATT-Y)` differ in notation only.
  The three codes resolve alike (`backfill` writes the holder's value, an
  `agent` finding where the Blueprint holds the place).
- **A Blueprint text that says more is the agent's.** Where the Phase 3
  document holds a text value — a content value, a headline, or a form field
  that is neither a number, a boolean nor an enum — and it differs in content
  (not in whitespace or notation only), the set validation reports
  `sharedValueBlueprintSaysMore` with resolution `agent` when the Blueprint's
  text says more than the Phase 3 document's: longer, and not contained in it,
  a leading label up to the first ` — ` aside, as for link rows. The Blueprint
  was most likely written after the Phase 3 document, so `backfill` never
  overwrites it; the agent carries the Blueprint's text into the Phase 3
  document, or keeps the shorter text deliberately.
- **Under `subset`, elements may be added:** an element only on the other side
  is reported as one that may be added, never carried in; an element only on
  the annotated side is a finding. With `where:` the relation applies to the
  matching elements only.
- **Ids are never changed.** Elements are matched by stored section id; an id
  is never changed or reused once assigned, and a rename is one global rename
  across every document of the project, refused when the new id exists
  already.
- **A section reached twice agrees with itself.** Under `@SameAs` the holder
  position holds every value of the section; the copy repeats it and is
  written only from it.
- **A derived place is never shared.** A field carrying `derivedFrom`,
  `countOf`, `productOf` or `rankOf` is computed in each document from that
  document's own sources; when the sources are shared, the derived values agree
  by construction.

**The document set lies in one folder.** A project's documents of record —
the Blueprint and the Phase 3 documents, each its `*.tomspecs.yaml` and its
rendition `*.tomspecs.md` — lie together in `<spec-root>/documents/`; the
phase folders hold the step folders, each the working files of one step and
its `revision.md`, the commit the documents stood at when the step began: a
document as of a step is read from git at that commit (`git show`), and a step's
changes are its diff against it, so a step folder holds no copy. A rendition
links another document of its set by that document's file name alone, and
only to a section the other document holds (SOM §11.4, §11.11): every
command and tool that writes a rendition renders it with its set, the
`*.tomspecs.yaml` beside it. A copy kept elsewhere — a copy an older step
folder holds, a change's accumulated copy — has its links moved to where the documents are with
`buildkit :md-relink` (`<name>=<location>`, or
`<old-location>/<name>=<location>` for one version of a document), after
`buildkit :md-links` has listed them; a document moved to another folder is
followed the same way.

**Where each requirement fact is held.** The requirement entries (`FRE`,
`TERQ`, `SECRQ`, `ORRQ`) show how a fact written at two places gets one holder:

| Fact | Held in | Derived or linked place |
| --- | --- | --- |
| A dependency on another requirement, its kind and description | the requirement's dependency rows `REQDEP` › `RQDEP` (`dependencyType` the enum `RequirementDependencyType`, the far end in `RQDEP-RELA-REF.ref`) | — |
| A limit another requirement sets | the rows of type `constrainedBy` | `FREC.constrainedBy`, `TREC.constrainedBy`: `derivedFrom: DerivedFrom.rows('./RQDEP', where: 'RQDEP.dependencyType=constrainedBy', take: ['RQDEP-RELA-REF.ref', 'RQDEP.description'])`, one line `<ref> — <description>` per row |
| The requirement's own implementation limits | `FREC.constraints`, `TREC.constraints` | — (an id named there without its row is reported, `@ExtractsLinks` in `warn` mode) |
| A conflict | the rows of type `conflict`, at both ends (`InverseOf.symmetric`) | `FREC.conflictsWith`: the ids of the conflict rows |
| What must be met first | the rows of type `prerequisite` | `OREP.dependencies`: the ids of the prerequisite rows; a change that is not a requirement belongs in the Blueprint's dependency register (`ACRG` › `DEPRE-DEPS-LST`) |
| A requirement named in the description | the rows of type `namedInText` | written by `deriveFields` from the description — `FRED.description`, `TRED.description`, or the entry form's `description` of `SECRQ` and `ORRQ` (`@ExtractsLinks`, `generate`); a text names a requirement by its id or by the number its headline starts with (`FR-74` for the requirement headed `FR-74 — Item sharing`) |
| A use case or screen the requirement serves | both ends: `RT-TRAC.relatedUseCases` ↔ `INTR.relatedRequirements`, `RETRAR.relatedScreens` ↔ `SCETR.relatedRequirements` (`inverseOf`) | — |
| Which revision last changed the requirement | `FREM` (stored, filled from git) | — |

The document header follows the same rule: its `version`, `date` and `author`
(`DOCHD`) are held by the revision history and derived from its newest entry,
`derivedFrom: DerivedFrom.lookup('RVENT', take: ['RVENT.version'], newest:
'RVENT.version')` (the entry with the highest version, wherever it stands: a
take-in may append an older release's entry after a newer one), in every
document from its own history; in a release in work they are written plain,
the revision entry they follow being the change of record. `documentId`,
`project` and `status` are the header's own.

A directional dependency (prerequisite, parent-child, refinement, constrained
by) is stored once, on the requirement it applies to; its converse ("required
by", "constrains") is not written as a row on the other requirement, which
reaches it through navigation. A conflict and a bidirectional dependency stand
at both ends. The derived fields are not `required`: a requirement without rows
is valid with them empty.

The dependency rows are shared between the Blueprint and the Requirements
Specification, which holds them (`REQDEP` is no `detailOnly` place). Link rows —
the elements of a list carrying `@ExtractsLinks` — are compared across the
pairs, not by their ids: a row is the element it belongs to and the element it
names, held at the same end or as its converse (on the element it names, naming
this one). The set validation reports a type or text that differs at the same
end, a row the Blueprint holds only as the converse of a Phase 3 row, a second
row at an end the Phase 3 document holds once, and a row only one document
holds at neither end. A Blueprint row is matched to the Phase 3 row of its own
type first, the converse at the other end included, and its text is judged
against that row. `backfill` levels the Blueprint's rows with the Phase 3
document's — its types and texts, the rows held only at the other end added,
the converse copies removed — and loses nothing: a row at neither end, in
either direction, and a Blueprint row whose text says more than the Phase 3
row's (longer, and not contained in it, a leading `<type> —` label aside) are
left for the agent. After it, a derived reference list follows the levelled
rows. `backfill` compares the Blueprint with the Phase 3 documents as derived:
each a copy with its derived places derived and its `inverseOf` ends completed
across the set (an end whose other end another Phase 3 document holds gets the
id that end names), as the Blueprint, holding both ends in one document,
derives them after the write. A second run therefore writes nothing; the
documents themselves are not changed, and a link the two Phase 3 documents
disagree on stays the agent's (`crossInverseMissing`).

The static validator holds the annotations to these rules before anything is
generated: invariants `SYNC-PLACE`, `SYNC-ANCHOR`, `SHARED-COVER`,
`SHARED-ONE-HOLDER`, `SHARED-ANCHOR`, `SUMMARY-LINK`, `DERIVE-SOURCE`,
`DERIVE-ACYCLIC`, `INVERSE-PAIR`, `EXTRACT-LINK` and `SAME-AS` (§10.2).

#### 9.7.1 Shared sections between products

Two TomSpecs products that share an interface each hold it in their own
specification. A **shared section** declares the two copies one interface.
`@SyncedWith` is a type-level link between two documents of one product; a
shared section is an instance-level link to one section of another product, so
it is declared by an entry of its own rather than by an annotation. What a
shared section means for the releases of the two products is
`tom_specs_release_cycles.md` §RCY-SYN; this section states the register and the
rules the check applies.

**The register.** The list `sharedSections` (`SHSEC-SHAR-LST`) of the
Blueprint's system boundaries (`SystemBoundaries`), mapped at the root of the
integration interface specification (`IIS`) — the `IIS` is a projection of the
Blueprint, so the list lives in the Blueprint and the `IIS` reaches it, and
the release document `PRM`, checked with the Blueprint, resolves references to
its entries. One entry per shared section, `SharedSectionEntry` (`SHSEC`), its
headline the share's name:

| Field | Holds |
| --- | --- |
| `localSection` | The document path of our section, usually an `IIS` interface entry or the Blueprint's external interface entry (`EIE`); a list item is named by its position (`EIE-INTE-LST-1`) or by its section id (`EIE-INTE-1`) |
| `partnerProduct` | The partner product's id, as the `PRM`'s providers name it |
| `partnerSection` | The document path of the section in the partner's specification |
| `relation` | `equal` (the default) or `subset`: our copy holds only the part we use, and an element only on our side is a finding |
| `role` | `provider` (we hold the interface) or `consumer` |
| `agreedVersion` | The release whose `sync/<partner>/<section id>.agreed.tomspecs.yaml` holds the last agreed state; empty before the first agreement |

The register belongs to the specification, not to a release, and is copied
with the documents into every new release folder. A synchronization point of
the `PRM` (`SyncPointEntry`, §2.7) names the entries it covers in
`sharedSections` (`SYNPOI-SHAR-REF`).

**The rules.**

- **By stored section id.** The two copies' values are compared by stored
  section id. Ids are never changed except by the global rename
  (`tomspecs :spec-rename-id`, both products' documents); a derived place is
  never shared.
- **Pairwise declarations.** The provider holds the interface; each consumer
  declares a share with it.
- **The agreed version** is a fragment of the media type
  `application/vnd.tom.tomspecs.fragment+yaml` (SOM §12.9) at
  `releases/<version>/sync/<partner>/<section id>.agreed.tomspecs.yaml`; the
  tools take its path as an argument.
- **The cross-product check** compares our copy, the partner's copy and the
  agreed version, and gives one verdict per shared section:

| Verdict | Means |
| --- | --- |
| `equal` | Both copies match the agreed version, or both changed the same way; without an agreed version, the copies agree (for `subset`: our copy is contained in the partner's) |
| `changedHere` | Only our copy differs from the agreed version |
| `changedThere` | Only the partner's copy differs from the agreed version |
| `conflict` | Both copies differ from the agreed version, and from each other; without an agreed version, the copies differ (settled once) |
| `oneSided` | The section is declared on one side only, the two declarations do not pair a provider with a consumer, or a path holds nothing |
| `notComparable` | The comparable values agree, but a place exists in one side's model version only; never a difference |
| `partnerUnavailable` | The partner's specification cannot be read |

  The values are compared under each section, list items by stored section
  id, derived places left out, texts as the release has them (release change
  marks accepted).

- **The point's states and positions.** A synchronization point stands
  `beforePhase4` or `beforeRelease` and is `open`, `differences`, `agreed` or
  `decided` (§2.7). A disagreement is not resolved by a tool: it asks a person,
  with the answers the dependency gate offers, and a conflict is decided side
  by side, both copies and the agreed version shown together. The agreed state
  is then written as the new agreed version and the point recorded `agreed`
  or `decided`.

The check, the agreed-version writer and the candidate filing for a change the
partner must make are the release tooling's (`syncCheck` in the runtimes;
`tomspecs :spec-sync-check` and `:spec-sync-agree`); the model holds the
register and the references. The `PRM` records the point's state, date and
decision and the register entry its `agreedVersion`; the agreed extract's file
follows from them and is not recorded.

## 10. Traceability and structural invariants

### 10.1 Traceability annotations

The 12 Phase 3 documents derive from the SBP, and that derivation is encoded:

- **`@Document(name, description, basedOn: [...])`** marks a class as a document
  root and names its upstream documents.
- **`@MapsTo`** records that a target-document section maps back to an SBP
  section (the shallowest SBP class whose whole subtree flows to one document).
- **`@DetailedIn`** records that an SBP section is elaborated in a downstream
  document; the section itself or an ancestor carries `@MapsTo` of that
  document (invariant `DETAIL-ANCHOR`).

**The Blueprint's level.** A `@DetailedIn` section is where the Blueprint's
level ends: the Blueprint carries the section and what lies above it, and the
section's subsections are the Phase 3 document's detail. Every `@DetailedIn`
class is a top-level section of its Phase 3 document, and every top-level
section of a Phase 3 document (besides its own header, review team and revision
history) is a `@DetailedIn` class of that document: a Phase 3 document is the
set of its pairs. The Blueprint may go deeper where it has a reason — a section
both documents hold is common and kept in sync in full (§9.7) — so a pair's
`@SyncedWith(detailOnly: [...])` names only the exceptions: places below a
section the Blueprint holds that only the Phase 3 document carries. Only the
four requirement pairs have them. The holder of every pair is the Phase 3
document. A `@DetailedIn` on the element class of a list (`CUOPME`, `DAENT`,
`STAGE`, …) makes each element a section of the Phase 3 document.
`AcceptanceCriteriaList` (`ACRITL`) and `AcceptanceCriteriaSummary`
(`ACCRSU`) are pairs of their own, each reached once on each side; the
summary's `ACSUM-ITEM-LST` names every criterion of the list by reference
(`@SummaryOf`, `relation: equal`) and states it in short.

The 133 pairs, by document and by their place in the Blueprint:

| Section | Class | Document | Level in the Blueprint | `detailOnly` |
| --- | --- | --- | --- | --- |
| `CUBUPR` | CurrentBusinessProcesses | CLA | `currentLandscape/currentBusinessProcesses` | — |
| `CUDALA` | CurrentDataLandscape | CLA | `currentLandscape/currentDataLandscape` | — |
| `CUSTRI` | CurrentStateRiskAssessment | CLA | `currentLandscape/currentStateRisks` | — |
| `ESLAN` | ExistingSystemsLandscape | CLA | `currentLandscape/existingSystemsLandscape` | — |
| `CUOPME` | CurrentOperationalMetric | CLA | `currentLandscape/operationalMetrics[]` | — |
| `PPAG` | PainPointsAndGaps | CLA | `currentLandscape/painPointsAndGaps` | — |
| `MIGCON` | MigrationConsiderations | CLA | `introductionAndScope/systemsToReplace/migrationConsiderations` | — |
| `RI` | ReplacementInventory | CLA | `introductionAndScope/systemsToReplace/replacementInventory` | — |
| `CRPRAN` | CrossProcessAnalysis | TOM | `targetOperatingModelConcept/organizationAndProcess/businessProcessDescriptions/crossProcessAnalysis` | — |
| `PDPRI` | ProcessDesignPrinciples | TOM | `targetOperatingModelConcept/organizationAndProcess/businessProcessDescriptions/designPrinciples` | — |
| `DEPRWO` | DetailedProcessWorkflow | TOM | `targetOperatingModelConcept/organizationAndProcess/businessProcessDescriptions/detailedWorkflows[]` | — |
| `PREXHA` | ProcessExceptionHandling | TOM | `targetOperatingModelConcept/organizationAndProcess/businessProcessDescriptions/exceptionHandling` | — |
| `PRIMSU` | ProcessImprovementSummary | TOM | `targetOperatingModelConcept/organizationAndProcess/businessProcessDescriptions/improvementSummary` | — |
| `PRCAT` | ProcessCatalog | TOM | `targetOperatingModelConcept/organizationAndProcess/businessProcessDescriptions/processCatalog` | — |
| `PMAK` | ProcessMetric | TOM | `targetOperatingModelConcept/organizationAndProcess/businessProcessDescriptions/processMetricsAndKpis[]` | — |
| `PROVDI` | ProcessOverviewDiagram | TOM | `targetOperatingModelConcept/organizationAndProcess/businessProcessDescriptions/processOverviewDiagram` | — |
| `PR` | ProcessRelationships | TOM | `targetOperatingModelConcept/organizationAndProcess/businessProcessDescriptions/processRelationships` | — |
| `PRVIZ` | ProcessVision | TOM | `targetOperatingModelConcept/organizationAndProcess/businessProcessDescriptions/processVision` | — |
| `BJOEN` | BusinessObjectEntry | IFM | `informationAndDataModel/businessObjectModel/objects[]` | — |
| `DATCL` | DataClassification | IFM | `informationAndDataModel/dataModel/dataClassification` | — |
| `DADI` | DataDictionary | IFM | `informationAndDataModel/dataModel/dataDictionary` | — |
| `DAENT` | DataEntityEntry | IFM | `informationAndDataModel/dataModel/entities[]` | — |
| `ENREL` | EntityRelationships | IFM | `informationAndDataModel/dataModel/entityRelationships` | — |
| `INCO` | IntegrityConstraints | IFM | `informationAndDataModel/dataModel/integrityConstraints` | — |
| `VACO` | ValidationConstraints | IFM | `informationAndDataModel/dataModel/validationConstraints` | — |
| `DOMEN` | DomainEnumRegistry | IFM | `informationAndDataModel/domainEnumRegistry` | — |
| `ERCRG` | ErrorCodeRegistry | IFM | `informationAndDataModel/errorCodeRegistry` | — |
| `BIRU` | BusinessRuleEntry | IFM | `informationAndDataModel/functionModel/businessRules[]` | — |
| `FUNCT` | FunctionEntry | IFM | `informationAndDataModel/functionModel/functions[]` | — |
| `FNDMX` | FunctionDataMatrixEntry | IFM | `informationAndDataModel/functionModel/matrixEntries[]` | — |
| `MSGKR` | MessageKeyRegistry | IFM | `informationAndDataModel/messageKeyRegistry` | — |
| `RSLTE` | ResultEnvelope | IFM | `informationAndDataModel/resultEnvelope` | — |
| `SCHMG` | SchemaVersioningAndMigration | IFM | `informationAndDataModel/schemaVersioningAndMigration` | — |
| `SVOPR` | ServerOperationRegistry | IFM | `informationAndDataModel/serverOperationRegistry` | — |
| `FR` | FunctionalRequirements | RSP | `introductionAndScope/requirements/functionalRequirements` | `REQDEP`, `RBR`, `RETECA`, `RETRAR.relatedTestCases`, `FREM`, `FREC.assumptions`, `FREC.conflictsWith`, `FRED.requirementType`, `FREV.fitCriterion`, `RT-TRAC.relatedGoals` |
| `OR` | OrganizationalRequirements | RSP | `introductionAndScope/requirements/organizationalRequirements` | `REQDEP`, `ORIP` |
| `REQCOV` | RequirementCoverage | RSP | `introductionAndScope/requirements/requirementCoverage` | — |
| `RERE` | RequirementRelationships | RSP | `introductionAndScope/requirements/requirementRelationships[]` | — |
| `SR1` | SecurityRequirements | RSP | `introductionAndScope/requirements/securityRequirements` | `REQDEP`, `RETRAR.relatedTestCases` |
| `TR1` | TechnicalRequirements | RSP | `introductionAndScope/requirements/technicalRequirements` | `REQDEP`, `RETRAR.relatedTestCases` |
| `ACOV` | ActorOverview | ISC | `targetOperatingModelConcept/processStepsAndActorInteractions/actorOverview` | — |
| `ACREDI` | ActorRelationshipDiagram | ISC | `targetOperatingModelConcept/processStepsAndActorInteractions/actorRelationshipDiagram` | — |
| `ETETS` | EndToEndTestScenario | ISC | `targetOperatingModelConcept/processStepsAndActorInteractions/endToEndTestScenarios[]` | — |
| `INCA` | InteractionCatalog | ISC | `targetOperatingModelConcept/processStepsAndActorInteractions/interactionCatalog` | — |
| `KESC` | KeyScenarios | ISC | `targetOperatingModelConcept/processStepsAndActorInteractions/keyScenarios` | — |
| `PRSTOV` | ProcessStepsOverview | ISC | `targetOperatingModelConcept/processStepsAndActorInteractions/overview` | — |
| `USCATR` | UseCaseTraceability | ISC | `targetOperatingModelConcept/processStepsAndActorInteractions/useCaseTraceability` | — |
| `TEEN` | TechnicalEnvironment | ATS | `introductionAndScope/operatingEnvironment/technicalEnvironment` | — |
| `TRAREQ` | TranslationRequirements | ATS | `requirements/requirementsFollowUp/localizationTranslation/translationRequirements` | — |
| `COMP` | ComponentsAndDependencies | ATS | `solutionArchitectureAndTechnology/architectureFollowUp/componentsToUse` | — |
| `BTREQ` | BasicTechnicalRequirements | ATS | `solutionArchitectureAndTechnology/technicalFramework/basicRequirements` | — |
| `COMREQ` | CommunicationRequirements | ATS | `solutionArchitectureAndTechnology/technicalFramework/communication` | — |
| `HR` | HardwareRequirements | ATS | `solutionArchitectureAndTechnology/technicalFramework/hardware` | — |
| `OPRE` | OperationsRequirements | ATS | `solutionArchitectureAndTechnology/technicalFramework/operations` | — |
| `TSR` | TechnicalSecurityRequirements | ATS | `solutionArchitectureAndTechnology/technicalFramework/security` | — |
| `SDR` | SoftwareDesignRequirements | ATS | `solutionArchitectureAndTechnology/technicalFramework/softwareDesign` | — |
| `SSR` | StandardSoftwareRequirements | ATS | `solutionArchitectureAndTechnology/technicalFramework/standardSoftware` | — |
| `SYARSP` | SystemArchitectureSpec | ATS | `solutionArchitectureAndTechnology/technicalFramework/systemArchitecture` | — |
| `SOAM` | SystemOperationAndMonitoring | ATS | `solutionArchitectureAndTechnology/technicalFramework/systemOperation` | — |
| `BOAS` | BoundaryAssumptions | IIS | `introductionAndScope/systemBoundaries/assumptions` | — |
| `BOINPA` | BoundaryInteractionPatterns | IIS | `introductionAndScope/systemBoundaries/boundaryInteractionPatterns[]` | — |
| `CBEH` | CrossBoundaryErrorHandling | IIS | `introductionAndScope/systemBoundaries/crossBoundaryErrorHandling` | — |
| `EXIN` | ExternalInterfaces | IIS | `introductionAndScope/systemBoundaries/externalInterfaces` | — |
| `INDEAN` | InteractionDependencyAnalysis | IIS | `introductionAndScope/systemBoundaries/interactionDependencyAnalysis` | — |
| `INTES1` | InteractionTestingStrategy | IIS | `introductionAndScope/systemBoundaries/interactionTestingStrategy` | — |
| `MIIN` | MigrationInteractions | IIS | `introductionAndScope/systemBoundaries/migrationInteractions[]` | — |
| `CBOC` | CrossBoundaryOperationalConsiderations | IIS | `introductionAndScope/systemBoundaries/operationalConsiderations[]` | — |
| `OUOFSC` | OutOfScope | IIS | `introductionAndScope/systemBoundaries/outOfScope` | — |
| `SHSEC` | SharedSectionEntry | IIS | `introductionAndScope/systemBoundaries/sharedSections[]` | — |
| `SYLAIN` | SystemLandscapeInventory | IIS | `introductionAndScope/systemBoundaries/systemLandscapeInventory` | — |
| `IDAUT` | IdentificationAndAuthentication | SAS | `securityAndAccessModel/accessControl/authentication` | — |
| `USAU` | UserAuthorization | SAS | `securityAndAccessModel/accessControl/authorization` | — |
| `RESPRO` | ResourceProtection | SAS | `securityAndAccessModel/accessControl/resourceProtection` | — |
| `ROMA` | RoleMatrix | SAS | `securityAndAccessModel/accessControl/roleMatrix` | — |
| `USMGT` | UserManagement | SAS | `securityAndAccessModel/accessControl/userManagement` | — |
| `AUANLO` | AuditAndLogging | SAS | `securityAndAccessModel/auditAndLogging` | — |
| `CF` | ComplianceFramework | SAS | `securityAndAccessModel/compliance/complianceFramework` | — |
| `COMREP` | ComplianceReporting | SAS | `securityAndAccessModel/securityOperations/complianceReporting` | — |
| `SEDAEN` | SensitiveDataEncryption | SAS | `securityAndAccessModel/securityOperations/encryption` | — |
| `ACCESS` | Accessibility | XDS | `experienceAndInterfaceDesign/designFollowUp/accessibility` | — |
| `DEVIZ` | DesignVision | XDS | `experienceAndInterfaceDesign/designFollowUp/designVision` | — |
| `PRLA` | PrintAndExportLayout | XDS | `experienceAndInterfaceDesign/designFollowUp/printLayout` | — |
| `PROTOT` | Prototype | XDS | `experienceAndInterfaceDesign/designFollowUp/prototype` | — |
| `USAS` | UserAssistance | XDS | `experienceAndInterfaceDesign/designFollowUp/userAssistance` | — |
| `WIANMO` | WireframesAndMockups | XDS | `experienceAndInterfaceDesign/designFollowUp/wireframesAndMockups` | — |
| `ERHACO` | ErrorHandling | XDS | `experienceAndInterfaceDesign/experienceCodeSpecs/errorHandling` | — |
| `REDE` | ResponsiveDesign | XDS | `experienceAndInterfaceDesign/experienceCodeSpecs/responsiveDesign` | — |
| `SCFLST` | ScreenFlowStructure | XDS | `experienceAndInterfaceDesign/experienceCodeSpecs/screenFlow` | — |
| `SCRDZ` | ScreenDescriptions | XDS | `experienceAndInterfaceDesign/experienceCodeSpecs/screens` | — |
| `UICO` | UiComponents | XDS | `experienceAndInterfaceDesign/experienceCodeSpecs/uiComponents` | — |
| `LACOSE` | LanguageCountrySelection | XDS | `experienceAndInterfaceDesign/localizationFollowUp/multiLanguageSupport/languageCountrySelection` | — |
| `REDF` | ReportDefinitions | XDS | `experienceAndInterfaceDesign/reportDefinitions` | — |
| `ACPR1` | AcceptanceProcess | QAP | `qualityAndAcceptanceModel/deliveryAcceptance/acceptancePlan/acceptanceProcess` | — |
| `DERE` | DefectResolution | QAP | `qualityAndAcceptanceModel/deliveryAcceptance/acceptancePlan/defectResolution` | — |
| `SIOFPR` | SignOffProcess | QAP | `qualityAndAcceptanceModel/deliveryAcceptance/acceptancePlan/signOffProcess` | — |
| `USACTE` | UserAcceptanceTesting | QAP | `qualityAndAcceptanceModel/deliveryAcceptance/acceptancePlan/userAcceptanceTesting` | — |
| `WATE` | WarrantyTerms | QAP | `qualityAndAcceptanceModel/deliveryAcceptance/acceptancePlan/warranty` | — |
| `ACCRSU` | AcceptanceCriteriaSummary | QAP | `qualityAndAcceptanceModel/systemQualityGoals/acceptanceCriteria` | — |
| `ACRITL` | AcceptanceCriteriaList | QAP | `qualityAndAcceptanceModel/deliveryAcceptance/acceptancePlan/acceptanceCriteria` | — |
| `CMPT` | CompatibilityCharacteristic | QAP | `qualityAndAcceptanceModel/systemQualityGoals/compatibility` | — |
| `DOQUCR` | DocumentationQualityCriteria | QAP | `qualityAndAcceptanceModel/systemQualityGoals/documentationQuality` | — |
| `FLXC` | FlexibilityCharacteristic | QAP | `qualityAndAcceptanceModel/systemQualityGoals/flexibility` | — |
| `QLFWK` | QualityFramework | QAP | `qualityAndAcceptanceModel/systemQualityGoals/framework` | — |
| `FNSU` | FunctionalSuitabilityCharacteristic | QAP | `qualityAndAcceptanceModel/systemQualityGoals/functionalSuitability` | — |
| `INCP` | InteractionCapabilityCharacteristic | QAP | `qualityAndAcceptanceModel/systemQualityGoals/interactionCapability` | — |
| `MNTC` | MaintainabilityCharacteristic | QAP | `qualityAndAcceptanceModel/systemQualityGoals/maintainability` | — |
| `PEEF` | PerformanceEfficiencyCharacteristic | QAP | `qualityAndAcceptanceModel/systemQualityGoals/performanceEfficiency` | — |
| `QUPR` | QualityPrioritization | QAP | `qualityAndAcceptanceModel/systemQualityGoals/prioritization` | — |
| `RELC` | ReliabilityCharacteristic | QAP | `qualityAndAcceptanceModel/systemQualityGoals/reliability` | — |
| `SECC` | SecurityCharacteristic | QAP | `qualityAndAcceptanceModel/systemQualityGoals/security` | — |
| `TEST` | TestStrategy | QAP | `qualityAndAcceptanceModel/systemQualityGoals/testStrategy` | — |
| `DAMIST` | DataMigrationStrategy | DRM | `deliveryTransitionAndRollout/systemStagePlan/dataMigration` | — |
| `FEPR` | FeaturePrioritization | DRM | `deliveryTransitionAndRollout/systemStagePlan/featurePrioritization` | — |
| `DEPO` | DecisionPoints | DRM | `deliveryTransitionAndRollout/systemStagePlan/governance/decisionPoints` | — |
| `PHGARE` | PhaseGateReviews | DRM | `deliveryTransitionAndRollout/systemStagePlan/governance/phaseGateReviews` | — |
| `INDEFL` | InitialDevelopmentFlow | DRM | `deliveryTransitionAndRollout/systemStagePlan/initialDevelopmentFlow` | — |
| `STAGOV` | StageOverview | DRM | `deliveryTransitionAndRollout/systemStagePlan/stageOverview` | — |
| `STAGE` | StageEntry | DRM | `deliveryTransitionAndRollout/systemStagePlan/stages[]` | — |
| `STAGST` | StagingStrategy | DRM | `deliveryTransitionAndRollout/systemStagePlan/strategy` | — |
| `UPCYFR` | UpgradeCycleFramework | DRM | `deliveryTransitionAndRollout/systemStagePlan/upgradeCycleFramework` | — |
| `LOCRP` | LocaleRolloutPlan | TRP | `deliveryTransitionAndRollout/localeRolloutPlan` | — |
| `LOPR` | LocalizationProcess | TRP | `deliveryTransitionAndRollout/localizationTranslationProcess/localizationProcess` | — |
| `TRPR` | TranslationProcess | TRP | `deliveryTransitionAndRollout/localizationTranslationProcess/translationProcess` | — |
| `CUTPRC` | CutoverProcedure | TRP | `deliveryTransitionAndRollout/systemRollout/cutoverProcedures` | — |
| `KNTFR` | KnowledgeTransfer | TRP | `deliveryTransitionAndRollout/systemRollout/knowledgeTransfer` | — |
| `MIGPLN` | MigrationPlan | TRP | `deliveryTransitionAndRollout/systemRollout/migrationPlan` | — |
| `PLTPLN` | PilotPlan | TRP | `deliveryTransitionAndRollout/systemRollout/pilotPlan` | — |
| `RLTPLN` | RolloutPlan | TRP | `deliveryTransitionAndRollout/systemRollout/rolloutPlan` | — |
| `RLTTM` | RolloutTrainingMaterial | TRP | `deliveryTransitionAndRollout/systemRollout/trainingMaterials` | — |
| `USRMAN` | UserManual | TRP | `deliveryTransitionAndRollout/systemRollout/userManuals` | — |
| `WRTSP` | WarrantyAndSupport | TRP | `deliveryTransitionAndRollout/systemRollout/warrantyAndSupport` | — |
| `DOANTR` | UserDocumentationRequirements | TRP | `requirements/requirementsFollowUp/informationForUse/userDocumentation` | — |
| `TRMAT` | TrainingDeliverableRequirements | TRP | `requirements/requirementsFollowUp/trainingEnablement/trainingDeliverables` | — |

**The pairs written.** Every pair carries its `@SyncedWith` (a pair without
one would carry what the `@DetailedIn` level implies, and the validator warns
once for it, invariant `SHARED-COVER`). The 126 pairs outside the requirements
carry a plain `@SyncedWith(<Document>)`: no
`detailOnly`, nothing held in the Blueprint, every list `equal` (an element the
Blueprint lacks is backfilled); a prose-only pair shares its `@content`.
The six requirement pairs of the RSP (`FR`,
`OR`, `SR1`, `TR1`, `REQCOV`, `RERE`) carry theirs: the `detailOnly` of the
table above, and in `FR`, `SR1` and `TR1` the relation `subset` on
`RETRAR.relatedScreens` and `RETRAR.relatedDataEntities` (the Blueprint names a
selection of the screens and entities the RSP names). The derived fields of
these pairs (`FREC.constrainedBy`, `FREC.conflictsWith`, `TREC.constrainedBy`,
`OREP.dependencies`) are never shared: each document derives them from its own
rows (§9.7).

### 10.2 The mechanical structural invariants

Three meta-rules govern this section:

- **A structural rule lives in the validator, not only in a test.** Anything the
  model must satisfy structurally is implemented in
  `validateStructuralInvariants()`, so every consumer of the model — the
  outliner, the JSON exporter, the SOM generator — inherits the check rather
  than each re-deriving it. A test that asserts a structural property without a
  validator check behind it is a gap, not a rule.
- **The validator is the contract; this document follows it.** Where prose here
  and the validator disagree, the validator is right and the prose is corrected.
  Rules stated in this document are statements about what the code enforces
  today, not aspirations for what it should enforce.
- **An invariant is cited by its id, never by its list position.** Each entry
  below opens with a short uppercase **invariant id** (`ID-UNIQUE`,
  `PART-ROUTED`, …); every citation anywhere in the corpus names that id. The
  id is **allocated once and never reused**: an invariant that is deleted takes
  its id out of service, and a new invariant takes a fresh one rather than
  inheriting a retired one. The list's ordinals are therefore free to move —
  reordering, inserting or deleting an entry cannot silently re-point a
  citation at a different rule, which is exactly what a renumbering did the one
  time the invariants were cited by number.

The validator enforces the following structural invariants (implementation:
`tom_specs_clitool/lib/src/validator.dart`). All but one are in
`validateStructuralInvariants()`; **invariant `MEMBER-SHAPE` is enforced in
`validateModel()`** instead, because it is a per-class shape rule that needs no
SBP tree and so must also run for the synthetic fixtures that have no
`D00SolutionBlueprint`.

Each check in the validator is tagged with the invariant it implements
(`// --- Step N — §10.2 invariant <ID>: … ---`), and a test
(`invariant_correspondence_test.dart`) reads both this list and those tags and
fails if either side names something the other does not. The same test resolves
**every** `§10.2 invariant <ID>` citation in the corpus against this list, so a
citation of an id that is not defined here is a failure rather than a dangling
pointer. Together the two make the second and third meta-rules above
enforceable rather than aspirational.

1. **`ID-UNIQUE`** — `@SectionId` **global uniqueness** (class-level namespace)
   and **length** — a class-level id is capped at 6 letters (§7.1). Container
   ids are exempt: they are three-token compounds and carry a `-`.
2. **`PATTERN-PAIR`** — `@SectionIdPattern` uniqueness, container-id
   **type-consistency**, **per-class uniqueness**, and container/pattern
   **pairing** (per §7.4).
3. **`PATTERN-COVER`** — **`@SectionIdPattern` list-coverage** — every list
   field of section elements carries the container/pattern pair; `@Reference`
   lists are the only exemption.
4. **`ID-COVER`** — **`@SectionId` coverage** — every reachable class carries
   one, *except* classes reached only through a `@SectionIdPattern` subtree
   (transitive exemption). This one is reported as a **warning**, not an error:
   it is a completeness signal, so a model with a gap still validates. The
   other warnings are `DETAIL-PRESENT`, `NO-WRAPPER`, `SHARED-COVER` and the
   parts of `REFERS-TO`, `PART-ROUTED` and `CLOSED-CHOICE` their entries name;
   everything else in this list is an error.
5. **`DETAIL-ANCHOR`** — **`@DetailedIn` ⇒ ancestor `@MapsTo`**.
6. **`DETAIL-PRESENT`** — **Per-`@Document` detail presence** — a target document reached by no
   `@DetailedIn` at all has nothing to project, so its root is an empty
   document. Reported as a **warning**: an in-progress root with its entries
   not yet wired up still generates. A root without `basedOn` is a document of
   its own (the release document `PRM`, §2.7), projects nothing and is not
   counted. There is deliberately **no upper or lower
   bound on the count** beyond zero — the twelve Phase 3 roots range from 5 to
   19 entries, because how many top-level sections a document wants is a
   property of its subject matter, not of the model's structure.
   `@CodeSpecsProjection()` roots are exempt from *this check only* (§2.5).
7. **`ID-ROOT-FREE`** — **Root-independent section-id resolution** — a class reachable from more than
   one `@Document` root must resolve to the same id from every root. Both id
   mechanisms are root-independent by construction (a class-level `@SectionId` is
   fixed; a `@SectionIdPattern` list-instance id derives from the *element*
   class's own `@SectionId`, so an element class carrying a class-level
   `@SectionId` — the `<E>` prefix source — is by design, not a conflict). The
   case actually rejected is **structural-mode mixing**, i.e. a class reached
   both as the direct element of a `@SectionIdPattern` list *and* as a standalone
   complex section field (`@Reference` edges excluded).
8. **`MEMBER-SHAPE`** — **§5.1 member-shape legality**, `@ContentType`
   compatibility, and **cycle detection**. The one invariant enforced in
   `validateModel()` rather than `validateStructuralInvariants()` — see the
   note above the list.
9. **`REFERS-TO`** — **The `refersTo`, `countOf`, `productOf` and `rankOf` target contracts** (§6.2, §6.2.2, §6.2.4) — target grammar, existence and
   unambiguity of the named section id, the required/enumerated form-field slot
   or the patterned-list element requirement for `@sectionId`, and
   **co-reachability**: every target must be reachable together with its
   referring class from at least one `@Document` root (§6.2.1), or from a root
   that root declares in `checkedWith` — the documents it is loaded and checked
   with (the release document `PRM` with the Solution Blueprint, §2.7). A non-`String`
   reference field is a warning; the rest are errors. For `countOf`, the target
   must also name a list-element class, and a filter a form field of that class
   (an enum's value one of its constants). A `productOf` operand or `rankOf`
   key must name a numeric or enum field of its own form or of a sibling form.
10. **`NO-RESTATED-NAME`** — **No list entry restates its own headline** (§8 rule 4) — a name-shaped form
    field beneath a list-entry class, whose stem is that entry's own subject, is
    an error unless it is a registry key or carries a `refersTo` of its own
    (§8.1). This is the half of rule 4 that source alone cannot show: a
    self-naming field and a legitimate one are written identically. The rule's
    **id** half is deliberately not checked — see below and §8.2.
11. **`KIND-EXCLUSIVE`** — **Routing-verdict mutual exclusion** — no class carries
    more than one of `@CodeSpecKind`, `@FollowUpKind` and `@NoArtifact`.
    `@FollowUpKind` marks a subtree *root*, and `codespecs_mapping.md`
    §4.3 rules that only a section which must become a generation-projection
    root is hoisted out of a follow-up subtree; so a follow-up root is never
    itself generated. `@NoArtifact` says the section feeds nothing at all. A
    class claiming two of the three is the one shape the CodeSpecs / follow-up
    split cannot express.
12. **`PART-ROUTED`** — **Per-part generation routing** — every *active* `CodeSpecPart` named by any
    `@CodeSpecKind` has at least one **bearer** reachable from a
    `@CodeSpecsProjection()` root. This is what makes a `@CodeSpecKind` *inside*
    a follow-up subtree harmless: the annotation records which part the
    section's material belongs to, and the material reaches generation through a
    reachable bearer of that same part (CE-TX help copy under
    `ExperienceDesignFollowUp` through the shared `MessageKeyRegistry`). A part
    named only from unreachable sections would be specified and never
    generated. Parts listed in `deferredCodeSpecParts` (`tom_specs_core`) are
    exempt — they have no generated surface, so they have no bearer to reach;
    a deferred part that *acquires* a bearer is a warning that the deferral
    entry has gone stale. A model with no projection root is silent.
13. **`REACHABLE`** — **Document reachability** — every class is reachable from at least one
    `@Document` root. The generator emits the whole class map, so an orphan is
    translated into all nine languages, registered in `spec_ops.g.dart` and
    described in nine metas, while no document can ever hold an instance of it.
    The canonical container root is exempt (it *is* the tree root, so nothing
    points at it), and a model with no `@Document` roots is silent, which keeps
    synthetic fixtures unaffected. This invariant exists because the outliner —
    the tool one would expect to surface an unused class — structurally cannot:
    it walks *from* the roots, so an orphan is exactly what it never visits.
    Exported separately as `unreachableClasses()` for callers that want the set
    rather than the message.
14. **`PURE-PROJECTION`** — **Pure projection** (T2, N12) — every type a `@Document` root other than
    `D00SolutionBlueprint` reaches is also reachable from `D00SolutionBlueprint`.
    The twelve Phase 3 roots and the generation projection are *views* over the
    single SBP tree, so a type only they reach is projection-local content with
    no source. The single-tree model depends on this: the global `toYaml` emits
    each section exactly once, and the connect pass
    (`tom_specs_editor_specification.md` §15.1) re-points a projection onto the
    live SBP instance — content with no SBP counterpart would have to be
    invented or dropped. The projection root class itself is excluded (it is the
    view, not content in it), as is the unannotated container root. A
    projection is a root whose `@Document` is `basedOn` the Blueprint; a root
    without `basedOn` is a document of its own (the release document `PRM`,
    §2.7), owns its content and is outside this invariant.
15. **`NO-WRAPPER`** — **No collapsible wrapper** (§5.8, wrapper levels) — the dual of the §5.8
    leaf collapse (a leaf sub-section as a field). A class that is referenced by exactly one complex field
    (never as a list element), has exactly one subsection field, whose every
    other field is a bare `content` leaf, and which carries no `@Form`, no
    substantive `@ContentHelp` / `@StandardReferences` / non-Form `@ContentType`
    and no named scalar, is pure indirection: it adds a heading level that means
    nothing. Reported as a **warning** — it is a design smell and generation
    still proceeds. The keep-a-level cases of §5.8 (a form-bearing, a
    meaningful-content, or a shared wrapper) are canonical §5.1 shape (4)/(5)
    sections and are not flagged. The model yields zero of these and a test
    holds it there, so the wrapper-collapse decision stays enforced rather than
    periodically re-surveyed.
16. **`CLOSED-CHOICE`** — **`@OneOf` / `@Case` closed-choice groups** (`codespecs_mapping.md` §8.2) —
    the discriminator named by `@OneOf` resolves to a `@Form` field of the
    container whose type is a model enum; every `@Case` value is a constant of
    that enum; every `@Case`-bound field is a complex subsection of the same
    container; a `@Case` outside any `@OneOf` container is rejected; and the
    cases **cover** the enum. Coverage admits one declared exception: a kind
    whose whole surface is the common subsections carries no per-kind payload to
    promote, and the group lists it in `@OneOf(noCase: [...])`. An uncovered
    constant that is *not* listed there is a **warning** (a case not yet
    written still generates); a `noCase` entry that is not a constant of the
    discriminator enum, or that a `@Case` does cover, is an **error** — so the
    declaration cannot go stale under a rename or a later-added case. Without
    `noCase`, an attribute-free kind and a forgotten one are indistinguishable
    and the coverage warning has to fire for both, which is how the model came
    to carry six standing warnings that every reader had to re-derive as benign.
17. **`ROUTE-TOTAL`** — **Routing totality** (`codespecs_mapping.md` §8.3) — every
    class the **routing walk** reaches carries a routing verdict of its own: a
    `@CodeSpecKind`, a `@FollowUpKind` or a `@NoArtifact`. The walk starts at
    **every** `@Document` root and **stops descending at a `@FollowUpKind`** — a
    follow-up root is routed, and its subtree belongs to that root's processes
    rather than to any part, so nothing inside it needs a verdict. This is the
    converse of `PART-ROUTED`, and the two together are what make the mapping
    *two-directional*: `PART-ROUTED` says nothing claimed goes ungenerated,
    `ROUTE-TOTAL` says nothing is silently left out. It is load-bearing for
    Phase 4 — the extract generator walks `@CodeSpecKind` to decide what lands in
    which area's extract, so a section routed nowhere is a section the agent
    writing that area never sees. Before `@NoArtifact` existed the check was not
    expressible: "decided to feed nothing" and "nobody got round to it" were
    written identically, so the absence of a marker could not be read as a
    defect. The `@Document` roots are exempt structurally — a root is the
    document, not a section of it, and has no content of its own to route.

    **The walk, not type reachability, is the domain**, and that is the whole of
    the invariant's precision. Exemption is by *path*: a class is covered by a
    follow-up root only where the walk actually passes through that root, never
    merely because some field chain from that root happens to reach its type.
    The two are not the same, and the difference is not academic —
    `GradedAuthorizationRequirement` is type-reachable from
    `ExperienceDesignFollowUp` while its real home is under a `@CodeSpecKind`
    parent in the SBP's authorization subtree, so the type-level reading
    exempted a class that feeds authorization code. Every Phase-3 detail
    document (D01–D12) re-uses SBP classes by its own paths, so the walk must
    start at every root, not at `D00SolutionBlueprint` alone. Both tiers
    implement this walk — `validator.dart`'s `_routingWalk` statically and
    `CodeSpecsExtractor._walk` at runtime — and where they could differ the
    runtime is the authority, because it is the walk the extraction run performs
    (`codespecs_prompt.md` §4.3).

18. **`SYNC-PLACE`** — **The places of a `@SyncedWith`** (§9.7) — every place
    in `detailOnly`, `heldHere` and `relations` resolves, unambiguously, in the
    annotated section's subtree (the class's, or the form member's) to a form
    field, a section or form, a heading, a section's text or a `-LST`
    container; `@sectionId` is never synced, since it is how elements are
    matched. A place found at two positions is written as a `/` path, whose
    segments name every section on the way except the scope's own root and the
    `-LST` containers. A relation other than `equal` stands only on a list or a
    `multiple` reference field, and its `where` names a field of the list's
    element class (of the referred entry class, on a reference field), an
    enum's values among its constants. A place is named once per
    `@SyncedWith`.
19. **`SYNC-ANCHOR`** — **What a `@SyncedWith` is anchored to** — it names a
    `@Document` class; beside a `@DetailedIn` (on the class, or on the member
    that carries both) it names the same document; without one, the section's
    class is reachable from that document's root and from at least one other
    root.
20. **`SHARED-COVER`** — **Every `@DetailedIn` has a `@SyncedWith` beside it**,
    on the class or on the form member that carries it. A **warning**, like
    `DETAIL-PRESENT`, so the model generates while the syncs are written: until
    then the warning lists each section whose shared places are not declared
    yet (none on the model today: every `@DetailedIn` has its `@SyncedWith`).
21. **`SHARED-ONE-HOLDER`** — **One holder per place** — a place is an
    instance, found by its path from the document root, and belongs to the
    pair of the nearest synced anchor above it (a nested `@SyncedWith` ends
    the subtree above it, being a pair of its own). A class type reused
    beneath pairs of two documents (which `PURE-PROJECTION` allows: the access
    requirement `AZREQ` of the XDS screens and of the IFM operations) is two
    sets of places, each held by its own pair's document. Two holders arise
    where one class carries class-level `@SyncedWith` towards two different
    documents: then each place beneath it — every section's headline and text
    and every form field — must be listed in the `heldHere` of one of the two,
    a whole section or list covering what lies beneath it.
22. **`SHARED-ANCHOR`** — **Anchor positions pair** — a class anchored to a
    document by a class-level `@DetailedIn` or `@SyncedWith` is found beneath
    `D00SolutionBlueprint` and beneath that document's root; its positions on
    the two sides must match one to one, keyed by the nearest enclosing anchor
    of the same document and the member path below it, with at most one
    position on each side that no anchor encloses. A class the two sides reach
    a different number of times, or by different paths, cannot be paired, and
    the runtime's sync could not tell its copies apart. A side that does not
    reach the class at all is left to the other invariants.
23. **`SUMMARY-LINK`** — **A summary and its detail list** — the `detail` of a
    `@SummaryOf` (its id, or a `/` path from a section of the model) is a
    `-LST` container of sections that the named `document` reaches (with no document, one root reaches it together with the
    summary). On a list, `match` is a `refersTo` field of the summary element
    whose targets name the detail element class, and every `repeats` pair
    resolves, the summary place in the summary element and the detail place in
    the detail element, both holding one type of value. As the `summaryOf:`
    qualifier it stands on a `multiple` reference field naming the detail
    element class, with no `match` and no `repeats`. The summary element may be
    of the detail element's own class.
24. **`DERIVE-SOURCE`** — **What a derivation reads** — the `source` of a
    `@DerivedFrom` (or `derivedFrom:`) resolves: a `./` place beneath the list
    element nearest above the derived place, any other place by its section id
    from a root that also reaches the derived place. `copy` reads one value;
    `rows` and `lookup` read a list of sections or a list element. `where`
    names a field of the row (an enum's values among its constants); `take`
    places are values of the row; `key` (of the row) and `by` (of this element)
    hold one type; `newest` (a `lookup` only) is a value of the row; `map`
    builds a derived list, each element place from a row
    place of the same type. The taken values fit the target: one reference
    place into a `multiple` reference field, text places into a `String`
    field or a section, one place of its type into any other field. A derived
    field is not `required`, and carries one of `derivedFrom`, `countOf`,
    `productOf` and `rankOf`.
25. **`DERIVE-ACYCLIC`** — **No derivation reads what it writes** — over every
    derived place (`derivedFrom`, `@DerivedFrom`, and the `productOf` and
    `rankOf` operands), no derivation reads, directly or through other derived
    places, the place it writes; reading a whole section or list reads every
    derived place beneath it.
26. **`INVERSE-PAIR`** — **The two ends of a link** — an `inverseOf:` stands on
    a `refersTo` field. Each other end it names is a `refersTo` field (found by
    its form's section id); this field refers to one of the other end's entry
    classes (the list elements its form lies beneath: the entry itself, or the
    entry holding a link row), the other end refers to one of this one's, and
    the other end lists this field in its own `inverseOf` — a one-sided
    declaration is an error. `symmetric` (`@self`) stands alone, on a field
    whose `refersTo` names one of its own entry classes, and a `where` names
    fields of that entry.
27. **`EXTRACT-LINK`** — **Link rows from text** — `@ExtractsLinks` stands on a
    list of link rows. Each `from` place is a text value resolving beneath a
    list element nearest above the annotated list (at least one of them, when
    there are several); `ref` is a `refersTo` field of the row; every `set` key
    is a form field of the row, its value a constant when the field is an enum.
28. **`SAME-AS`** — **A section reached twice in one document** — `@SameAs`
    stands on a member holding one section (not a list, not a value) whose
    class carries a `@SectionId`. In every `@Document` root that reaches the
    member, its holder is one position of the same class that is no copy
    itself: the position whose section-id path ends with `holder`, or, with
    no `holder`, the one other position of the class that root reaches. A copy
    and its holder are not nested in each other.
29. **`TEST-FACET`** — **Every test basis has its facet** — a class marked
    `@TestBasis` (an item kind tests are derived from) has a member whose
    class, or whose list's element class, is marked `@TestFacet`: the
    examples-and-criteria facet or one of the places that count as it (§5.10).

**Deliberately not an invariant:** *"a `@CodeSpecKind`-bearing class must itself
be reachable from the generation projection."* The model has 64 counterexamples
across 13 of its 45 follow-up roots, and `codespecs_mapping.md` §4.3 rules them
legitimate — enforcing it would forbid a follow-up process from recording which
part it produces material for. Invariants `KIND-EXCLUSIVE`, `PART-ROUTED` and
`ROUTE-TOTAL` are what that rule was reaching for, stated so that they hold.

**Deliberately not an invariant:** *"no list entry restates its own section id"*
— the **id** half of §8 rule 4, the counterpart of invariant
`NO-RESTATED-NAME`. Unlike a name,
an id-shaped field beneath a list entry has two honest readings — the document's
numbering of the entry, and the identifier the specified system will carry — and
they are written identically, distinguishable only by the prose of the label and
hint. Widening invariant `NO-RESTATED-NAME`'s `Name|Title|Label` shape test to `Id` would
therefore convict specification content along with duplication. §8.2 states the
reasoning in full, including why the registry-key exemption is *inverted* for
ids rather than merely insufficient. A test pins the decision, so the shape test
cannot be widened by accident.

**What the validator does *not* check:** the two mnemonics themselves. It
recomputes a container id's `<elementId>` prefix from the element class (check
2b(iv)) and caps the class-level id's length, but it does not derive either
mnemonic's *letters* — neither the §7.1 class mnemonic nor the container id's
`<FIELDSUFFIX>`. Which letters read best is authoring judgement; §7.1 states the
recommended algorithm so the judgement starts from a default rather than from
nothing.

The outliner runs the full invariant set before writing; it exits non-zero on any
error, so a clean outline is proof of a valid model.

### 10.3 Cross-cutting requirements

Enforced by the conformance golden harness across all nine runtimes:

1. **Determinism** — same model + same document ⇒ byte-identical output in
   all nine languages.
2. **Sparseness** — nothing emitted for unpopulated subtrees, in any format.
3. **Ordering** — `@SerializationOrder` everywhere sibling order is
   observable.
4. **Naming fidelity** — exact model identifiers and annotation values; no
   case-mangling beyond documented per-language surface rules and headline
   derivation.
5. **Failure discipline** — structured errors everywhere (yaml load errors,
   md rejections, schema violations); nothing silently dropped.

---

## 11. The outliner

The **Specs Model Outliner** is a Dart generator that reads the `tom_specs_model`
source files via the Dart analyzer and produces a human-readable *outline
document* showing the full object-model tree, in a compact indented notation that
is easy to scan and validate.

### 11.1 Input and output

- **Source:** all Dart files under `lib/src/` of the `tom_specs_model` package.
- **Root type:** the root class name is the key parameter of the generator
  besides the Dart project it is in (`--root-type`). All classes in the
  dependency tree of the root class are included; for large projects these may
  live in other Dart projects. The committed set covers the 15 document roots
  (§2.5) plus the whole-model `DocSpecsProject` root.
- **Analyzer:** `package:analyzer` resolves types, enumerates fields, and
  inspects annotations.
- **Output:** a single markdown file containing the full model tree in the
  notation below, written to `generated-doc/outlines/` in the target package —
  deliberately outside `doc/`, so generated outlines never mix with hand-written
  documentation. The default file name is
  `<RootClassName-without-D<nn>>_outline.md`; see
  [`../generated-doc/outlines/index.md`](../generated-doc/outlines/index.md) for
  the committed set and the batch regeneration script.

**Options.** Besides `--package` (mandatory) and `--root-type`:

| Option | Effect |
| --- | --- |
| `--output` / `-o` | Override the output path (defaults as above) |
| `--max-line-length` | Leaf-line wrap width, default `120` |
| `--show-schema-annotations` | Emit schema-only annotations inline (§11.2.14) |
| `--stop-at-detailed-in` / `-c` | Compact mode: do not expand `@DetailedIn` subtrees (§11.3.3) |

### 11.2 Notation

The outline is **markdown**: every model member is a list item, so an outline
renders as a nested bullet list in any markdown viewer while staying readable as
plain text. This section is the specification of that notation; it describes
only what `OutlineWriter` emits today, and each rule below is pinned by a case
in `tom_specs_clitool/test/outline_writer_test.dart`.

#### 11.2.1 Lines and indentation

Every structural line is a markdown list item — `-` and a space — and each nesting level
adds **2 spaces** of indentation. The root class contributes no line of its own;
its members are the outline's top level and start at column 0, under the
`# <Title> Outline` heading, so the list nests as Markdown expects it
(markdownlint MD007).

The only non-bullet lines are the optional schema-annotation comments of
§11.2.14, and those are HTML comments, so they too disappear in a rendered
view.

#### 11.2.2 Singular complex members

A member whose type is a single complex object (zero-or-one / exactly-one
relationship). The type name is rendered in backticks, so it stands out from the
member name:

```text
- header: `DocumentHeader`
```

**Name-match rule:** if the member name equals the type name with its first
character lowercased, only the **type name** is shown — the member name would be
redundant:

```text
- `DocumentControl`
```

Here the member name is `documentControl`, which matches `DocumentControl`, so it
is dropped. `header` does not match `DocumentHeader`, so both are shown. The
comparison is exact after lowercasing the first character only — `header` vs
`DocumentHeader` differ, and no fuzzy or case-insensitive matching applies.

If the member is a `@Reference`, both names are always shown (see §11.2.9).

The **absence** of a `[]` suffix is what makes a member singular: a list always
carries one (§11.2.3), so a line without it is exactly-one or zero-or-one.

#### 11.2.3 List members and count constraints

A member whose type is a `List` (zero-or-many relationship), whether of a complex
type or a leaf one. Both the **member name** and the **type name** are always
shown, because the member name (typically plural) differs from the type name
(typically singular). The member name is structurally significant — it represents
a **section level** in the target document, with each list item as a subsection.

**A `[]` suffix on the type marks every list**, without exception:

```text
- revisionHistory: `RevisionEntry`[]
```

The suffix sits **outside the backticks**, so the backticked span remains exactly
the class name and a type can still be lifted out of an outline by eye or by
grep. It binds to the type rather than to the member — the member is "many
`RevisionEntry`" — and so precedes every trailing annotation (§11.2.10–§11.2.12).

The marker is unconditional because without it the notation loses the very
distinction this section calls structurally significant: a name-mismatched
singular member (§11.2.2) and an unconstrained list render with the same shape,
``- name: `Type` ``. A plural member name is a convention, not a rule a reader
can rely on. Lists of leaf types are marked too — ``- relatedPainPoints:
`String`[]`` — since those are not expanded and would otherwise be a bare
backticked type with nothing beneath it.

**Count constraints are separate.** When a list has `@Min` or `@Max`, the bounds
are shown as a `[min,max]` tag between the bullet and the member name. If there
are no constraints, no tag is emitted. Omitted values mean "no constraint" (min
defaults to 0, max defaults to ∞). The `[]` says *this is a list*; the bracket
tag says *how many*, and only where the model constrains it:

| Notation | Meaning |
| --- | --- |
| ``- name: `T`[]`` | Default: 0..∞ (no constraints) |
| ``- [1,] name: `T`[]`` | At least 1, no upper limit |
| ``- [,5] name: `T`[]`` | At most 5, min 0 |
| ``- [1,5] name: `T`[]`` | Between 1 and 5 items |

<!-- outline-excerpt: SolutionBlueprint_outline.md -->

```text
      - stakeholders: `StakeholdersAndBeneficiaries`
        - content @description
        - [1,] primaryStakeholders: `StakeholderEntry`[]
          - content @Form(stakeholderRef, stakeholderType, expectedBenefits)
```

`stakeholders` is one section; `primaryStakeholders` is a section whose items are
subsections, at least one of them. The suffix alone separates the two — the
bounds tag adds only the count.

#### 11.2.4 Leaf members

All scalar members (`String?`, `String`, enum types) of a class share a
**single bullet**, comma-separated:

```text
  - content, systemName, technology, purpose
```

**Line wrapping:** if the leaf line exceeds the configured max line length
(default **120 characters**, including indentation), it wraps to continuation
lines indented **one level deeper** than the bullet. The comma stays at the end
of the broken line, and the continuation carries no bullet:

```text
      - content @Form(systemName, systemAcronym, systemVersion, projectCodeName), classification, scale, status,
        complexity
```

A class with exactly one leaf member never wraps, however long the line.

Shape-(3) `DocSpecsSection` members render here too: they report `String` at the
meta boundary (§5.2), so the outline is unaffected by the object typing.

#### 11.2.5 Enum members

An enum member is shown in place among the other leaf members, with its values
inline:

```text
  - content, priority: Priority (must, should, could, wontThisTime), status
```

Enum values are shown at **every occurrence** — this keeps the outline
self-contained.

#### 11.2.6 Content field

The `content: String?` field is present on every section class; it represents the
section content of a document section, the text between the section headline and
the next headline. It is shown as a regular leaf field (first in the comma list
by convention) — **not** hidden or implicit. Other scalar fields are inside this
section text in the actual document. If a class has additional scalar fields, the
`@ContentType` must be `Form`, which indicates this is the container for the data
fields. If `@ContentType` is not `Form` (`SQL`, `DDL`, `Dart`, …) the class
cannot have other scalar fields (§5.6).

**The content field carries its form or content type inline.** A `content` field
is suffixed with the shape it declares, so a reader sees the section's data
fields without opening the class:

```text
- content @Form(documentId, project, version, date, author, status)
- content @Dart
```

`@Form(…)` lists the `Field` names in declaration order. When there is no
`@Form`, a non-default `@ContentType` is shown as `@<type>` (`@Dart`, `@SQL`,
`@DDL`, …); a plain prose section shows neither. The two are mutually exclusive
— a `@Form` section's content type is `Form` by definition, so naming it again
would be redundant.

#### 11.2.7 Nullability is not shown

The outline does **not** distinguish `String?` from `String`, or `Type?` from
`Type`. A leaf member renders as its bare name, and a complex member's type name
has any `?` stripped before it is printed. Nullability is a model fact, read
from the source or from the generated meta — the outline is a structural map,
not a type signature.

#### 11.2.8 Member ordering

Members are listed in **declaration order** as they appear in the source class.
Within a class the leaf bullet comes first, then the complex and list members in
their declared order.

#### 11.2.9 References

A member annotated with `@Reference` shows both names — the name-match rule of
§11.2.2 does not apply — followed by the reference description in parentheses:

```text
  - basedOn: `Requirement` (ref: Source System)
```

The referenced type is **not expanded**: the annotation says the link should be
shown but not followed, so the target's subtree does not appear (§11.3.2).

#### 11.2.10 Inline comments

Members or classes annotated with `@Comment("text")` display the comment as a
trailing marker:

<!-- outline-excerpt: SolutionBlueprint_outline.md -->

```text
  - requirements: `RequirementsOverview` ← (Seeds → RSP)
```

The `← (...)` marker follows the line content after a single space. There is
**no column alignment**: the writer appends trailing markers directly, so a
marker's position depends on the length of the line it follows.

`requirements` is a singular member, so it carries no `[]` (§11.2.3); on a list
the comment follows the marker.

#### 11.2.11 Position markers

The default position is **relative** — subsections appear in the order they are
declared in the class. When a member has a non-default `@Position` annotation, it
is shown as a trailing marker in square brackets:

```text
  - preamble: `Item`[] [first]
  - items: `Item`[]
  - appendices: `Item`[] [last]
```

The `[relative]` marker is never shown, as it is the default. Like comments,
position markers follow the content directly with no padding.

`@Position` applies to singular members as well as lists; the members above are
lists, hence the `[]`. Note that the two bracket forms are distinct and sit on
opposite sides of the member name: `[min,max]` (§11.2.3) precedes it, `[first]` /
`[last]` trails the type.

#### 11.2.12 ForEach constraints

A list member annotated with `@ForEach` has a bidirectional relationship with a
registry section type. This is shown with a `⟷` marker:

```text
  - implementations: `Item`[] ⟷ PRIDN.processId
```

This means: for every entry identified by `PRIDN.processId`, there must be a
corresponding item in the `implementations` list, and vice versa. The key is a
form field, so it obeys §6.2 rules 4 and 5 — the field must exist, be
`required`, and be enumerated.

#### 11.2.13 Outline visibility

Not all annotations appear in the outline. Annotations are categorized as
**visible** (affect the outline rendering) or **schema-only** (used for schema
generation and validation but not shown in the outline):

| Annotation | Visible | Outline rendering |
| --- | --- | --- |
| `@Min`, `@Max` | Yes | `[min,max]` tag before the member name (§11.2.3) |
| `@Position` | Yes | `[first]` / `[last]` marker, non-default only (§11.2.11) |
| `@ForEach` | Yes | `⟷ Type.key` marker (§11.2.12) |
| `@TextRequired` | Yes | `!` suffix on the `content` member (`content!`) |
| `@ContentType` | Yes | `@type` suffix on content (§11.2.6) |
| `@Form` | Yes | `@Form(names…)` suffix on content (§11.2.6) |
| `@Comment` | Yes | `← (text)` marker (§11.2.10) |
| `@Reference` | Yes | `(ref: description)` suffix, target not expanded (§11.2.9) |
| `@DetailedIn` | Compact only | `→ DocId` suffix under `-c` (§11.3.3); nothing otherwise |
| `@Unused` | No | Not rendered |
| `@SectionId` | No | Not rendered |
| `@SectionIdPattern` | No | Not rendered |
| `@Prefix` | No | Schema constraint only |
| `@PatternCheckId` | No | Schema constraint only |
| `@PatternCheck` | No | Schema constraint only |
| `@MaxDepth` | No | Schema constraint only |
| `@AllowedTags` | No | Schema constraint only |
| `@ValidationPrompt` | No | Schema constraint only |
| `@AccessKey` | No | Schema constraint only |
| `@MinLength`, `@MaxLength` | No | Schema constraint only |
| `@ContentHelp` | No | Schema constraint only (content authoring guidance) |
| `@Document` | No | Schema constraint only (document root metadata) |
| `@Headline` | No | Meta-data only (default headline) |
| `@SerializationOrder` | No | Meta-data only (member emission order) |
| `@MapsTo` | No | Meta-data only (Solution Blueprint → Phase 3 traceability) |
| `@StandardReferences` | No | Meta-data only (standard provenance + connotation) |
| `@CodeSpecKind`, `@FollowUpKind`, `@CodeSpecsProjection` | No | Meta-data only (CodeSpecs / follow-up mapping) |

#### 11.2.14 Inline schema annotations (`--show-schema-annotations`)

When the `--show-schema-annotations` flag is set, schema-only annotations are
shown **inline** in the tree as **HTML comments** — `<!-- @Annotation(args) -->`.
The HTML-comment form is what keeps the output valid markdown: the annotation
lines are invisible in a rendered view, so an outline stays a clean bullet list
while carrying the schema detail in its source.

Without the flag, schema annotations are omitted.

**Not every "No" row in §11.2.13 is shown by the flag.** The flag covers the
nine schema *constraint* annotations only:

`@Prefix`, `@PatternCheckId`, `@PatternCheck`, `@MaxDepth`, `@AllowedTags`,
`@ValidationPrompt`, `@AccessKey`, `@MinLength`, `@MaxLength`.

The meta-data annotations (`@Headline`, `@SerializationOrder`, `@MapsTo`,
`@ContentHelp`, `@Document`, `@StandardReferences`, `@CodeSpecKind`, …) are
never emitted, with or without the flag.

**Class-level annotations** appear **after** the class line and **before** the
class's members, indented to the same level as the class line — so they sit one
level *out* from the members below them, which is what makes them read as
belonging to the class rather than to its first member:

```text
  - general: `Settings`
  <!-- @Prefix('CSA-SYS') -->
  <!-- @MaxDepth(2) -->
    - content
```

**Member-level annotations** appear before the line they annotate, with the
member name after the annotation to identify the target — necessary because leaf
members share one bullet, so the annotation cannot be positioned against an
individual member:

```text
  - record: `Entry`
    <!-- @MinLength(50) content -->
    <!-- @AccessKey('systemName') systemName -->
    - content, systemName
```

**Rules:**

- Only classes/members that **have** one of the nine constraint annotations get
  comment lines — no clutter when none exist.
- When a class appears multiple times (inline expansion), its schema annotations
  are shown at **every** occurrence for self-containedness.

#### 11.2.15 Notation the current model does not exercise

Several rules above have no instance in the committed outline set, because the
model does not currently use the annotation that triggers them. They are
specified and tested, but a reader will not find an example by grepping
`generated-doc/outlines/`:

| Notation | Why absent |
| --- | --- |
| Enum members (§11.2.5) | The model declares enums but no class holds an enum *member* |
| `content!` (§11.2.13) | `@TextRequired` is used nowhere in the model |
| `[,5]` / `[1,5]` (§11.2.3) | `@Max` is used nowhere; only `@Min(1)` occurs, so `[1,]` is the only tag emitted |
| `[first]` / `[last]` (§11.2.11) | `@Position` is used nowhere |
| `⟷` (§11.2.12) | `@ForEach` is used nowhere |

Each is pinned by a hand-built fixture in
`tom_specs_clitool/test/outline_writer_test.dart` rather than by a generated
sample — deliberately, so the notation stays specified after the model moves on,
and so these rules cannot rot unobserved the way they once did.

### 11.3 Type expansion

#### 11.3.1 Inline expansion

When a complex type is used, its full subtree is shown **inline at every usage
point**. There is no separate "type definitions" section — duplication is
intentional so the reader can see the full structure at each location without
jumping around.

#### 11.3.2 Cycle detection

Cycles **must not exist** in the model (§5.7). **Detecting and reporting them is
the validator's job**, not the writer's — `tom_specs_clitool/lib/src/validator.dart`
fails with a message naming the types involved, and the outliner runs it before
emitting (§11.5).

The writer itself carries only a **safety net**: it tracks the ancestors on the
current path and stops descending when it meets one again, so a cycle that
somehow reached it truncates the branch rather than looping forever. That
silence is deliberate — it is a backstop, not a diagnostic. A cycle should
never get this far, and if one does the validator is where the error belongs.

`@Reference`-marked links are not considered cycles: the annotation indicates
that the link should be shown, but not followed in traversal.

#### 11.3.3 Compact mode (`--stop-at-detailed-in`)

With `-c`, the walk **stops at every `@DetailedIn` boundary**: the section's own
line is emitted with a `→ <DocId>` suffix naming the document that details it,
and its subtree is not expanded. `<DocId>` is the `@SectionId` of the document
class named in the `@DetailedIn` annotation.

<!-- outline-excerpt: SolutionBlueprint_compact_outline.md -->

```text
  - requirements: `RequirementsOverview` ← (Seeds → RSP)
    - content, requirementsForm, traceabilityMatrix
    - `FunctionalRequirements` → RSP
    - `TechnicalRequirements` → RSP
    - `SecurityRequirements` → RSP
```

This is what makes a Solution Blueprint outline readable at a glance: the SBP is
mostly a set of seeds for the Phase 3 documents, so expanding every detailed
subtree buries the blueprint's own structure. The committed
`SolutionBlueprint_compact_outline.md` is generated this way.

### 11.4 Output example

The block below is a **verbatim cut** of the head of
[`../generated-doc/outlines/SolutionBlueprint_outline.md`](../generated-doc/outlines/SolutionBlueprint_outline.md),
the outline of the `D00SolutionBlueprint` root. It is not a hand-written
illustration: the `<!-- outline-excerpt: ... -->` marker above it binds it to
that generated file, and `outline_writer_test.dart` asserts the block is a
contiguous substring of it. If the outliner's output changes, this example goes
red rather than quietly becoming a lie — which is exactly what it did before.

To refresh it, regenerate the outlines and re-cut the block; do not edit it by
hand.

<!-- outline-excerpt: SolutionBlueprint_outline.md -->

```text
# Solution Blueprint Outline

- content
- `DocumentControl`
  - content
  - header: `DocumentHeader`
    - content @Form(documentId, project, version, date, author, status)
  - revisionHistory: `RevisionEntry`[]
    - content @Form(version, date, author, summary, changeId)
    - reviewTeam: `ReviewerRecord`[]
      - content @Form(memberId, displayName, role, guest)
    - reviewers: `ReviewerRecord`[]
      - content @Form(memberId, displayName, role, guest)
  - approvals: `ApprovalRecord`[]
    - content @Form(role, date, status)
  - `ReferenceDocuments`
    - content @description
    - documents: `ReferenceDocumentEntry`[]
      - content @Form(documentId, version), metadata, governance, lifecycle
      - relevantSections: `DocumentRelevantSections`
        - content @Form(sectionTitle, sectionReference, relevance, extractSummary)
        - sections: `RelevantSectionEntry`[]
          - content @Form(sectionReference, relevance, complianceRequired, extractSummary)
      - relationships: `DocumentRelationships`
        - content @description
        - relatedDocuments: `RelatedDocumentEntry`[]
          - content @Form(relatedDocumentId, relationshipType, relationshipDescription)
- `IntroductionAndScope`
  - content, systemContextDiagram
  - summary: `SystemSummary`
    - content @Form(systemName, systemAcronym, systemVersion, projectCodeName), classification, scale, status,
      complexity
  - `SystemDescription`
```

**What the excerpt shows:**

- **Name-match rule** (§11.2.2): `` - `DocumentControl` `` (member name matches
  the type, so it is dropped) against ``- header: `DocumentHeader` `` (it does
  not, so both are shown).
- **List marker** (§11.2.3): ``- header: `DocumentHeader` `` and
  ``- revisionHistory: `RevisionEntry`[]`` sit on consecutive lines — one
  section against a section whose items are subsections. The `[]` is the only
  thing that separates them.
- **Leaf bullet** (§11.2.4): `- content, systemContextDiagram` — all scalars of a
  class on one line.
- **Line wrapping** (§11.2.4): the `SystemSummary` leaf line breaks after
  `status,` and continues with `complexity` one level deeper.
- **Content shape** (§11.2.6): `@Form(documentId, project, …)` naming the form
  members, and `@description` where a plain prose content type is declared.
- **Mixed content line**: `- content @Form(documentId, version), metadata,
  governance, lifecycle` — the form marker binds to `content` only; the rest are
  ordinary leaf members.
- **Inline expansion** (§11.3.1): `DocumentRelevantSections` and
  `DocumentRelationships` are expanded in place under `ReferenceDocumentEntry`.
- **2-space indentation** (§11.2.1) and backticked type names throughout.

For the count-constraint tag see the excerpt in §11.2.3, and for the compact
`→ DocId` form see §11.3.3. The notation forms no committed outline exercises are
listed in §11.2.15.

### 11.5 Generator implementation notes

1. **Entry point:** `tomspecs :model-outline`. The whole committed
   outline set is regenerated by the `outline-*` steps of
   `tom_specs_clitool`'s `regenerate:` section (`buildkit :regenerate --only
   docs` there), one `:model-outline` run each.
2. **Analyzer setup:** `SummaryBasedDartSdk` with an embedded SDK summary bundle
   (no installed SDK required). The `sdk_summary.sum` file (~3 MB) is split into
   69 base64-encoded Dart source files in `tom_specs_clitool/lib/src/sdk_summary/`, reassembled at
   runtime. Model source files are analyzed directly from disk. See
   `som_toolchains.md` "Dart host" for full details.
3. **Annotation reading:** read `@Reference`, `@SectionId`, `@SectionIdPattern`,
   `@Comment`, `@ContentType`, `@Form`, `@Unused`, `@Prefix`, `@PatternCheckId`,
   `@TextRequired`, `@MaxDepth`, `@AllowedTags`, `@ValidationPrompt`, `@Min`,
   `@Max`, `@Position`, `@ForEach`, `@AccessKey`, `@PatternCheck`, `@MinLength`,
   `@MaxLength`, `@SerializationOrder`, `@Headline`, `@MapsTo`,
   `@DetailedIn`, `@StandardReferences` from the analyzer's element model. All
   model classes in the package are scanned — no marker annotation is required.
   The full annotation catalogue and the section base types are documented in
   [`tom_specs_core/README.md`](../../tom_specs_core/README.md).
4. **Tree walk:** start from the root type, recursively visiting each member.
   Within a class, leaf members are emitted first as one bullet, then complex and
   list members in declaration order:
   - `String` / `String?` / enum / section type → collect onto the leaf bullet.
   - `List<T>` → emit ``- [min,max] name: `T` `` (tag only when `@Min`/`@Max`
     are present) and recurse into `T`.
   - complex type → emit ``- name: `T` `` (or ``- `T` `` under the name-match
     rule) and recurse.
   - `@Reference` → emit with `(ref: …)` and **do not** recurse.
5. **Validation pass** (before output): run the full rule set of §5 and §10.2 —
   member shapes, type constraints, naming, class style, content type, section-id
   invariants, cycle detection. Fail on the first error with a clear message.
   Cycle *reporting* lives here, not in the writer (§11.3.2).
6. **Line wrapping:** track current line length. When a leaf line exceeds the max
   (default 120), wrap at a comma boundary and indent the continuation one level
   deeper than the bullet. A single-member leaf line is never wrapped.
7. **Trailing markers:** `← (comment)`, `[position]` and `⟷ registry.key` are
   appended directly after the line content, separated by one space. There is no
   column alignment.
8. **Inline schema annotations:** when `--show-schema-annotations` is set, emit
   `<!-- @Annotation(...) -->` lines inline during the tree walk — class-level
   after the class line at the class's own indent, member-level before the leaf
   bullet with the member name inside the comment (§11.2.14). Only the nine
   constraint annotations are emitted.
9. **Tests:** `tom_specs_clitool/test/outline_writer_test.dart` pins the notation
   — both the rules the model exercises (via excerpts cut from the committed
   outlines) and those it does not (via hand-built fixtures, §11.2.15).

---

## 12. The tools

The SOM is surrounded by tooling. These are *mentioned* here; each has its own
specification.

### 12.1 CLI — `tom_specs_clitool`

The analyzer-based generation host. It hosts the **outliner** (§11, renders the
class tree from any root), the **validator** (all §5 and §10.2 invariants), the
**model JSON exporter** (the lossless meta-data), and the **multi-language SOM
generator** (`tomspecs :som-generate`). It runs against an embedded SDK summary,
so no installed Dart SDK is required. Specs:
`tom_specs_clitool/README.md`, `som_multiplatform_spec_model.md` (what it emits),
`som_generator_config.md`, `tom_specs_model_meta_schema.md`, `som_toolchains.md`.

### 12.2 Reviewer — `tom_specs_reviewer` (`tom_ai/ai_build/`)

A Flutter app for **reviewing the object model itself**. It browses the exported
class graph (`assets/spec_model.json`, produced by
`tomspecs :model-json`) as a tree and records per-node
observations, persisted to YAML keyed by structural path
(`TOM_SPECS_REVIEW_FILE` override; default
`<cwd>/review/structure_review.yaml`). The recordable axes are:

- **destination** — CodeSpecs / follow-up / both / neither, as one choice with
  an explicit undecided state, since the split is a decision rather than two
  independent flags;
- **scope and progress** — scope flags, `stop here` / `add details` markers, a
  reviewed checkmark, free-text comment;
- **structure** — list-vs-single, content-vs-form, and the closed-choice
  judgements (`@OneOf` set warranted, `@Case` set incomplete);
- **annotations** — section id / pattern wrong or colliding, `@MapsTo` /
  `@DetailedIn` handoff pointing at the wrong target, wrong `@ContentType`,
  wrong or missing `@StandardReferences`, and the keep-or-drop verdict on an
  `@Unused` marking;
- **CodeSpecs mapping** — kind missing, kind wrong/incomplete, the proposed
  `CodeSpecPart` kinds, or "not CodeSpecs at all";
- **follow-up mapping** — `@FollowUpKind` missing, declared processes
  wrong/incomplete, and the proposed `FollowUpProcess` codes.

The two vocabularies are validated differently, because they are different kinds
of set: a proposed `CodeSpecPart` is **rejected** if it is not in the enum,
whereas a proposed `FollowUpProcess` code outside the enum is **warned about and
kept** — that taxonomy is explicitly extensible, so proposing to extend it is
itself a finding. Its output feeds further development of the model. It is
explicitly **not** a specification editor.

### 12.3 Editor — `tom_specs_editor` (`tom_ai/modules_forge/`)

The **spec authoring app**: a Tom Forge desktop app for authoring DocSpecs /
CodeSpecs / Implementation specifications, built on the Forge shell and the
shared agent UI. It consumes the same generated `spec_model.json` and drives the
document editor from it, with DocSpecs + markdown import/export. It uses the
generic meta-model (`tom_som_dart_runtime`), not the typed facade. Spec:
`tom_specs_editor_specification.md` (and `som_multiplatform_spec_model.md` §9 for the
runtime relationship).

---

## 13. Reference index — where each rule is authoritative

| Subject | Authoritative document |
| --- | --- |
| Model-authoring rules, section-ID scheme, annotations for the author, outline notation | `tom_specs_model_rules.md` (here) |
| **Mapping — object model ↔ md / yaml / schema, metadata tree, generated surfaces, parse+validate API, the multi-platform SOM component, packaging** | **`som_multiplatform_spec_model.md`** (the single mapping authority) |
| Per-annotation reference | `tom_specs_core/README.md` |
| Structural invariants (implementation) | `tom_specs_clitool/lib/src/validator.dart` (`validateStructuralInvariants()`) |
| Generator config / meta-schema / toolchains | `som_generator_config.md`, `tom_specs_model_meta_schema.md`, `som_toolchains.md` |
| DocSpecs format itself (schemas, section types, validation) | `tom_doc_specs/README.md` |
| DocSpecs ↔ CodeSpecs link, `@CodeSpecKind`, the parts catalogue | `codespecs_mapping.md` |
| Creation process / phases | `tom_specs_project_flow.md` §PF-PHA |
| Roles / quality gates | `tom_specs_project_flow.md` §PF-ROL, §PF-GAT |
| Solution Blueprint → Phase 3 document mapping | `tom_specs_project_flow.md` §PF-FLW |
| Issue workflow / upgrade cycles | `tom_specs_project_flow.md` §PF-ISS, §PF-UPG |
| Editor / reviewer | `tom_specs_editor_specification.md` |
