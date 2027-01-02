# Changelog

## 1.32.0

- The Blueprint names no dependency changes: the fields `dependencyChanges`
  of a feature's dependencies (`FEDEIN`) and of a deferred scope item
  (`DFSCP`) are removed. The release document's dependency changes are the
  one place: an entry names what needs it in `neededBy` — `features`,
  `stages` and, new, `deferred` (`DFSCP-…`). The release document's
  dependency changes (`DEPCH`) name the dependency-change schema 1.5, which
  adds `neededBy.deferred`; the schema source
  `schemas/dependency-change/1.5/`. The hints of `externalDependencies` and
  of a deferred item's `dependencies` point at the release document's
  entries (tom_specs rcyfin1).
- `deliveryStatus` and `changeHistory` stay deprecated until the next model
  major (`doc/tom_specs_model_rules.md` §2.7).

## 1.31.1

- The release document's dependency changes (`DEPCH`) name the
  dependency-change schema 1.4, which references the todo schema 1.4: the
  same schemas as 1.3, the todo id pattern written without a regex lookahead
  so every runtime's engine (Go, Rust and C included) checks it natively. The
  schema source `schemas/dependency-change/1.4/` (tom_specs 14_rcy2a).

## 1.31.0

- A deferred scope item (`DFSCP`) names the feature of the register it is,
  when it is one: `feature` (`refersTo FPE.@sectionId`). The candidates sync
  then files one candidate for both (tom_specs specauthz2).

## Unreleased

- The generic checklists G3.2 (4.0.0), G4.2, G5.2 and G6.2 (3.0.0) and
  `tom_specs_project_flow.md` §PF-GAT-G3-2 … §PF-GAT-G6-2 check the release's
  dependency changes (`G<N>-FILED-1`: `tomAi_checkDependencies` clean) and the
  todos of Phase <N>.2's release phase todo (`G<N>-PARKED-1`) instead of the
  todos collected for other quests; Phase <N>.2 plans two standard todos.

## 1.30.0

- `PFSS.excludedFeatures` refers to the feature register
  (`FPE.@sectionId`, `FRE.@sectionId`), as `PFE.featureId` does: a feature
  the prototype leaves out has no prototype feature entry to name.
- `FeatureStageMapping` (`FSM`) carries `stage`, the feature's target stage
  (`FESTAS.targetStage`) derived through `featureId`
  (`DerivedFrom.lookup`): the matrix shows one entry per feature with its
  stage, the feature stays the place the stage is edited.
- The acceptance-criteria summary (`ACCRSU`) no longer holds a copy of the
  criteria: `detailedCriteria` (an `ACRITL` under `@SameAs`) is replaced by
  `criteriaSummary` (`ACSUM-ITEM-LST`), one `AcceptanceCriterionSummaryEntry`
  (`ACSUM`) per criterion of the list of record, naming it by `criterionId`
  (`refersTo DACEN.@sectionId`) with a shortened `summary`;
  `@SummaryOf('DACEN-ITEM-LST', relation: equal)` holds the summary to every
  criterion exactly once.

## 1.29.0

- A server operation's item error codes (`ServerOperationEntry.itemErrorCodes`,
  `SVOIE-CODE-LST`): one `OperationItemErrorEntry` (`SVOIE`) per error code the
  operation reports for a single item it leaves undone while the call
  succeeds — its `code` (an error-code registry entry), the `itemTypes` it
  applies to (data entities; empty for every item), where it is
  `reportedIn`, its `meaning` and the `itemOutcome`. Routed to CE-API: the
  code types the shared response shape that carries it, never the error arm.

## 1.28.0

- Fields the model held as text are references (`refersTo`): a screen's
  `dataEntities` and `primaryAction`; a use case's `primaryActor` and
  `supportingActors`; an external interface's `externalSystem` and its
  business context's `useCases`; a relationship's `sourceEntityName` and
  `targetEntityName`; a navigation's new `foreignKeyAttribute`; an operation's
  `rateLimitClass`.
- A use case's actors and an actor's `primaryInteractions` /
  `secondaryInteractions` are the two ends of one link (`inverseOf`).
- The service operation registry gains the rate-limit classes (`RLCLS`), the
  registry an operation's `rateLimitClass` names.
- A navigation's `foreignKeyLocation` is the enum `ForeignKeyLocation`
  (`source`, `target`, `junctionTable`); the attribute holding the key is
  `foreignKeyAttribute`.
- A lifecycle's `keyStates` is a comma-separated list of the entity's state
  values.
- A service operation's controls (`SVOCT`) and an external interface
  (`EIE-IDEN`) gain `apiStyle` (`ApiStyle`: `tomPost`, `rest`, `standardProtocol`, `other`); an
  operation without one is a POST operation of the Tom server.

## 1.27.1

- Doc comments state the current model only: no plan ids, no account of
  what a class or field replaced.

## 1.27.0

- The header's `version`, `date` and `author` (`DocumentHeader`, `DOCHD`)
  follow the revision entry with the highest version, wherever it stands in
  the list: `DerivedFrom.lookup(newest: 'RVENT.version')` (tom_specs_core
  0.5.10). In a release in work they are written plain, the revision entry
  being the change of record.

## 1.26.0

- The release document records what a release delivers: the delivery record
  (`DLR`) gains `delivers`, `requirementsDelivered`, `artifactsDelivered`,
  `notDelivered` and `rollback`, and a delivered item (`DELITE`) gains
  `readyForRelease`, the record before the release.
- A change item (`CHI`) gains `impact` and `workaround`; its `requirements` may
  name the Requirements Specification's requirements.
- A taken-in release (`TAKREL`) gains `changeItems`, `how`, `reason` and
  `amendment`.
- An acceptance criterion (`ACE`) gains `statement`, the rule it checks.

## 1.25.2

- No structural change. The doc comments and annotation notes state the
  current model only: they name no work items and narrate no history, and the
  generated packages carry the reworded text.

## 1.25.1

- No model change. Republishes the generated facade `tom_som_dart_v0` with its
  `tom_som_dart_runtime` floor at the runtime it is generated against
  (`^1.35.0`) instead of the model version: 1.25.0 declared `^1.25.0`, so pub
  could pick a runtime without the `url` form-field parameter the facade
  passes, and the package did not compile.

## 1.25.0

- URL fields carry `Field(url: true)`: `repository` (the release document's
  providers), `referenceUrl`, `specificationUrl`, `documentationUrl`, `url`,
  `registryUrl`, `startUrl`, `runbookUrl`, `endpointUrl`, `sandboxUrl`,
  `adminPortalUrl`, `ssoPortalUrl`, `metadataUrl` and `healthCheckUrl`. Their
  value is stored bare and never normalized as Markdown; a rendition writes a
  value that is one URL as an autolink and reads it back bare (SOM §11.3,
  §11.4).
- The release document's dependency changes (`DEPCH`) are checked against
  `schemas/dependency-change/1.3`: an entry's `spec.neededBy` may name the
  later release that needs it, `release` (`<version>` of the same product or
  `<product>@<version>`). Such an entry is filed now, counts for that
  release's dependency gate rather than this one's, and the creation of that
  release's folder carries it over as its own. 1.2, 1.1 and 1.0 stay
  published for documents written against them.

## 1.24.0

- `ProtocolFeatureKind` gains three values (additive): `saml2ServiceProvider`
  (a SAML 2.0 service provider, federation with a tenant's identity
  providers), `sharedSignals` (the Shared Signals Framework, SSF 1.0 with CAEP
  and RISC, as transmitter and receiver) and `openId4VpVerifier` (an OpenID4VP
  verifier). Their hooks are in the CodeSpecs hook catalogue
  (`codespecs_mapping.md` §5.30, `tom_code_specs` 0.20.0).
- The gate checklist G4.1 (2.1.1) names the six features and their reserved
  paths in G4-HOOK-1 and G4-PROTO-1.

## 1.23.3

- The archive ships the package's tests again (1.23.2 was published from a
  staged copy that left `test/` out).

## 1.23.2

- The release document's dependency changes (`DEPCH`) are checked against
  `schemas/dependency-change/1.2`: an entry's `spec` gains the planning state
  the dependency update writes: `state` (to-file, filed, accepted, agreed,
  in-work, available, refused, withdrawn), `plannedAvailability`, and for a
  candidate a TomSpecs provider took `providerRelease` and
  `providerReleaseStatus`. The example
  of `spec.interface` names a real path (`IIS/externalInterfaces/EIE-INTE-LST-4`).
  1.1 and 1.0 stay published for documents written against them.

## 1.23.1

- An external interface's identification (`EIE-IDEN`) names its provider:
  `provider`, the release document's provider (`PRV-PROV-<n>`) that offers the
  interface, and `providerOffersAsIs`, set by a person when that provider
  already offers the interface as specified, so it needs no dependency change.
  `tomspecs :spec-dep-check` reports an interface that names a provider with
  neither (`depMissing`). A patch: the schema ids of the documents stay
  `<root>/1.23`.

## 1.23.0

- The release part's owed replays `owedReplays` (`OWEREP-OWED-LST`,
  `OwedReplay` `OWEREP`: version, date): the releases of other lines a
  release owes a replay of, tagged once it had passed Phase 3. An owed replay
  is settled once a release document of the product names the version in its
  `replays`. The version follows the runtimes, released past 1.19.0 without
  a model change.

## 1.19.0

- The release document's dependency changes (`DEPCH`) are checked against
  `schemas/dependency-change/1.1`, whose entries are todos of the todo schema
  1.2: the todo's prose fields declare `contentMediaType: text/markdown`, the
  fields a release writes change marks into. `dependency-change` 1.0 stays
  published for documents written against it.

## 1.18.0

- The release-specific fields of the Solution Blueprint are **deprecated**
  (`Field(deprecated: …)`, tom_specs_core 0.5.8): the stage overview's
  baseline form (`SGOVBS`, every field) and the feature register entry's
  `deliveryStatus` and `changeHistory` (`FPE`, its `FS` form). They stay in
  the model so documents that fill them still read; the writers refuse new
  values, `tomspecs :spec-validate` warns about filled ones, and
  `tomspecs :spec-prm-migrate` moves them into the release document.
- Their new homes in the `PRM`: the release part's `nextReview` (`REL`), and
  the delivery record's `featureStatus` (`FEDLST-FEAT-LST`,
  `FeatureDeliveryStatus` `FEDLST`: the feature by reference, its status). The
  baseline approval becomes a revision entry, the planned dates the release's
  `plannedStart` and `plannedRelease`; a feature's change history is not kept.
- A stage's `featureScope` stays; its help text says that what a particular
  release delivers belongs in that release's `PRM`.
- `dependencyChanges` beside the free-text dependencies of a feature (`FEDEIN`)
  and of a deferred item (`DFSCP`): the dependency changes of a release
  document, `<prm path>#DEP-<n>`, comma-separated.

## 1.17.0

- The shared sections register `sharedSections` (`SHSEC-SHAR-LST`,
  `SharedSectionEntry` `SHSEC`) in the Blueprint's system boundaries, mapped at
  the root of the `IIS`: an instance-level link to a section of another
  product (local section, partner product and section, relation, role, agreed
  version). `SyncPointEntry` gains `sharedSections` (`SYNPOI-SHAR-REF`).
  Rules: `tom_specs_model_rules.md` §9.7.1.

## 1.16.0

- The examples-and-criteria facet `ExamplesAndCriteria` (`EXACR`: criteria
  `FACRIT`, examples `FAEXM`) on every item kind tests are derived from that
  lacked one; requirement test cases on the technical, security and
  organizational requirements; `ErrorCodeEntry.raisedBy` (`ERRAIS`) and code
  examples; an optional `origin` on criteria, test cases and examples. The
  class markers `@TestBasis` / `@TestFacet` (tom_specs_core 0.5.7) and the
  invariant `TEST-FACET`. Rules: `tom_specs_model_rules.md` §5.10.

## 1.15.0

- The `PRM`'s dependency changes (`DEPCH`), an embedded YAML list checked
  against `schemas/dependency-change/1.0`, whose entries are todos of the todo
  schema 1.1 of item type `dependency-change`; the embedded content type
  (`@ContentType('Embedded', …)`, tom_specs_core 0.5.6). Rules:
  `tom_specs_model_rules.md` §5.6.

## 1.14.0

- A fifteenth document root, `D14ProductReleaseManagement` (`PRM`,
  `lib/src/product_release_management/`): the release document, one per
  release of a product, beside the release's copy of the specification. A
  `@Document` of its own, not based on the Solution Blueprint, and checked with
  it (`@Document(checkedWith: [D00SolutionBlueprint])`). It holds the release
  (`REL`: product, version, kind, line, path, status, base, dates, tag, the
  releases taken in and replayed), the change set (`CHI-ITEM-LST`, one
  `ChangeItemEntry` per change item, with its category, todo, source,
  references to the Blueprint's features, requirements and stages, status,
  intent and a `DefectDetail` for a defect), the providers (`PRV-PROV-LST`),
  the synchronization points (`SYNPOI-SYNC-LST`), the impact set (`IMPSET`)
  and the delivery record (`DLR`). Every section routes
  `@NoArtifact(NoArtifactReason.release)` (tom_specs_core 0.5.5). The container
  `DocSpecsProject` holds it as `productReleaseManagement` and writes it as
  itself. Rules: `tom_specs_model_rules.md` §2.5 and §10.2 (`DETAIL-PRESENT`
  and `PURE-PROJECTION` concern projections only; `REFERS-TO` counts the
  documents a root is checked with).
- Documentation: `doc/tom_specs_release_cycles.md`, the authority for the
  release model, with its diagrams in `doc/images/`, and its row in
  `doc/index.md`.

## 1.13.9

- No model change. Documentation: `tom_specs_project_flow.md` describes the
  short path for a small change (PF-UPG-SML) with gates GS1 and GS2, whose
  checklists are `doc/gate_checklists/GS1.checklist.yaml` and
  `GS2.checklist.yaml` (listed in `tom_specs_gate_checklists.md`); SOM §4.2
  (`som_multiplatform_spec_model.md`): all nine runners assert the write-stamp
  columns, and how each port states "may not be written"; `tom_specs_tooling.md`:
  the small-change process, notifications when a step waits, step folders with
  `revision.md`, `tomspecs` after `dart pub global activate`. Released in
  lockstep with tom_som_dart_runtime 1.13.9.

## 1.13.8

- No model change. Documentation: SOM §4.2 (`som_multiplatform_spec_model.md`)
  states what a write does with an older document stamp — upgrade by default,
  keep on request, refuse a stamp the model may not write — and
  `somWriteStamp` (qr28); `tom_specs_model_rules.md`: step folders hold
  `revision.md`, no copies (qr27); `tom_specs_tooling.md` and
  `tom_specs_project_flow.md`: the specification status board,
  `tomspecs :spec-status` (qr25). Released in lockstep with
  tom_som_dart_runtime 1.13.8.

## 1.13.7

- No model change. `doc/tom_specs_model_rules.md` §6.2.2: every runtime counts
  `countOf` alternatives (`X.f=a|b`), pinned by the conformance corpus
  (sauvoc9). Released in lockstep with tom_som_dart_runtime 1.13.7.

## 1.13.6

- No model change. Released in lockstep with tom_som_dart_runtime 1.13.6
  (`@SummaryOf` checked against the summary's own instance, uamsau12).

## 1.13.5

- A summary section beside the list it counts states its count (sauvoc3):
  `DIGRSU.recipientCount` counts the group's recipients (`countOf:
  ['../DSRC']`) and `WOSUTA.totalWorkflows` the process's workflows
  (`countOf: ['../CUWF']`) — a `countOf` target written `../` counts the
  entries beneath the parent of the section holding the form.
  `DIGRSU.internalCount` and `externalCount` stay stored: no recipient field
  says internal or external.

## 1.13.4

- A test scenario names every acceptance criterion it verifies (uamsau9):
  `TESCTR.acceptanceCriterionRef` is a reference list (`multiple`), still the
  inverse of `DACET.testScenarioRef`. A single value stays valid; no document
  needs a migration.

## 1.13.3

1.13.1 and 1.13.2 were not published; their changes are part of this release.

- 1.13.3 (uamsau4): a requirement's dependency rows (`REQDEP`) are shared
  between the Blueprint and the Requirements Specification, which holds them:
  `REQDEP` is no longer a `detailOnly` place of the four requirement pairs.

- 1.13.2 (uamsau3): the step-up policy lists the operations that ask step-up
  (`SUAP > SUOPE-OPER-LST`, `StepUpOperationEntry`), derived item by item
  from the operations' controls, which gain `stepUp` (`StepUpRequirement`),
  `stepUpCondition` and `callerScreens`; a screen action names the operations
  it calls (`SCRAC.operations`). The existing step-up entries stay as they
  are.

- 1.13.1: the requirements' `@ExtractsLinks` (`RQDEP-ITEM-LST`, mode
  `generate`) reads every requirement class's description —
  `FRED.description`, `TRED.description`, and the entry form's `description`
  of `SECRQ` and `ORRQ` —, not `FRED.description` alone: a technical,
  security or organisational requirement's `namedInText` rows were all stale,
  their text never read (Tom UAM, uamsau1). Its note says a text names a
  requirement by its id or by its headline number.

- SOM §9: the instance tier has ten phases; the link checks of one document
  (`validateLinks`) are its phases 9 (derivations) and 10 (summaries,
  extracted links, inverse ends, `@SameAs` copies), reported together after
  phase 8 and before the review annotations, with their codes.

## 1.13.0

Section automation, the model step: the link vocabulary of `tom_specs_core`
(`tom_specs_model_rules.md` §9.7) written into the model.

- Requirements: `RequirementDependencyType` (an enum) for
  `RQDEP.dependencyType`, the `constrainedBy` part, `FREC.conflictsWith` and
  `OREP.dependencies` derived from the dependency rows, `@ExtractsLinks`, the
  symmetric dependency reference, and the document header's version, date and
  author derived from the newest revision entry (`DerivedFrom.lookup`).
- `@SyncedWith` on all 132 Blueprint / Phase 3 pairs, with the `detailOnly`
  lists of §10.1.
- Summaries (`@SummaryOf`) S2–S8 with their new match members
  (`STAGSE.stageRef`, `PME.metricRef`, `DSRC.recipientRef`,
  `WOSUEN.workflowRef`, `STKNT.stakeholderRef`, `STKRE.stakeholderType`);
  S1 as `@SameAs` on `ACCRSU.detailedCriteria`; the feature dependencies
  derived from their rows (`DerivedFrom.rows`).
- `refersTo` / `multiple` on the link fields, the inverses I1–I9 and the
  symmetric related lists (`inverseOf`); `RLINH.childRole` added.
- `countOf` on 64 count fields, `RO-REQU`'s counts included (their hints say
  the count replaces the estimate); `required` dropped from five derived
  counts. New members for counts whose condition no field stated:
  `ACEN.actorKind` (enum `ActorKind`), `INEN.priority`, `STGMRS.riskRating`.

## 1.12.3

- `localeRolloutPlan` (`LOCRP`) is a class, `LocaleRolloutPlan`, with its form
  as its own `content` form; `DeliveryTransitionAndRollout` and the Transition
  & Rollout Plan root both hold it, so its `@DetailedIn(D12TransitionRolloutPlan)`
  has a partner. A document writes the section's fields under `content:` now;
  documents holding `LOCRP` are migrated by moving its fields there.
- `@DetailedIn` on the 14 Phase 3 top-level sections that had none:
  `DataEntityEntry`, `BusinessObjectEntry`, `FunctionEntry`,
  `FunctionDataMatrixEntry`, `BusinessRuleEntry` and the six registries
  (`DomainEnumRegistry`, `ErrorCodeRegistry`, `ResultEnvelope`,
  `MessageKeyRegistry`, `ServerOperationRegistry`,
  `SchemaVersioningAndMigration`) to the Information Model,
  `ComplianceReporting` to the Security & Access Specification,
  `ReportDefinitions` (with its `@MapsTo`) to the Experience Design
  Specification, `StageEntry` to the Delivery Roadmap: 132 pairs, every
  top-level section of a Phase 3 document a pair.
- `tom_specs_model_rules.md` §10.1 states the Blueprint's level and lists the
  132 pairs with their place and `detailOnly`.

## 1.12.2

- SOM §11.4 rule 13: a form-field value that is one paragraph wrapped over
  several lines is written in its table cell on one line, and stored joined on
  the next import. No model change.
- `multiParagraph: true` on the 170 form fields whose values hold paragraphs or
  blocks in Tom UAM's documents and the samples (reading view, the approved
  `field_order_proposal.md`), and their forms reordered: identifying and
  summary fields first, the flagged fields last. No field is added or removed;
  a document's `Field:` lines and YAML keys follow the new order on its next
  write, and no value changes.

## 1.12.1

- `Field(..., multiParagraph: true)` (`tom_specs_core`) is exported as
  `"multiParagraph": true` on the meta form field and carried by the Dart and
  TypeScript meta classes: the markdown renderer will write such a field as a
  `Field:` paragraph, never as a form-table row. No field carries it yet; no
  change of structure.
- Doc comments name the document files `*.tomspecs.yaml` / `*.tomspecs.md`.

## 1.12.0

- `DataEntityEntry`'s identity form (`DAENT-IDEN`) gains the entity's
  placement: `dataSourceName` and `schemaName` (String) and `tenancy`
  (`EntityTenancy`: `tenant`, `system`), all optional. CodeSpecs writes them
  into `@CsTable(datasource:, schema:, tenancy:)`; what an entity leaves out is
  completed by the derivation contract's register (AC-1, AC-3 to AC-5).
- `TenantDataIsolationPolicy` (`TDIP`) is routed to dataAccess as well as
  authorization: its isolation model makes a solution multi-tenant and its
  tenant column names a tenant table's tenant member, and the CE-DB authoring
  step reads only CE-DB's extract.
- `TDIP` is routed to serverConfiguration too: its `tenantIsolationModel` is
  the default of Tom Core's server setting `tenancy.isolation` (`shared`,
  `schema`, `database`; `codespecs_derivation_contract.md` §3.3.6).
- Additive (optional fields, added routings), so a minor bump.
- Documentation: `codespecs_prompt.md` records coverage gaps — the facts a
  specification states that CodeSpecs has no place for — and stops for their
  review (§1, §6.3, §7, §8.2); `tom_specs_project_flow.md` and the gate
  checklists G2–G8 (1.2.0) follow the revised `tom_specs` process (generation
  units first in Phase 4, `G4-UNITS-1`, `G<n>-EARLIER-1`); SOM §11.9.9's merge
  example shows the guest question's three answers.
- Tests: the registry snapshot counts 1283 registered classes (irspecs18's
  `GenerationUnitEmitterEntry`).

## 1.11.0

- `GenerationUnitEntry.emitters` (`GEEMI-EMIT-LST`, `GenerationUnitEmitterEntry`
  with the form fields `emitter` and `note`, `@NoArtifact(generation)`): the
  standards a generation unit ships besides its code — `openapi`,
  `jsonschema`, `icu`, `asyncapi` (`irspecs_ir.md` §10). Additive (a new
  optional list), so a minor bump.
- Documentation: `tom_specs_model_rules.md` (the register), the SOM document
  (the register reader and phase 8's `unitEmitterUnknown`).

## 1.10.0

- No model change. Moves in lockstep with `tom_som_dart_runtime` 1.10.0 (the
  extract's default generation units and the register reader).
- Documentation since 1.9.0: `codespecs_prompt.md` §1, §7, §8 (Stage C per
  generation unit; csgen todos name their IR), the SOM document's extract units
  and register reader (`som_multiplatform_spec_model.md`),
  `tom_specs_project_flow.md` PF-PHA-P4 (the mappers it names) and
  `som_toolchains.md` (the mappers' toolchains).

## 1.9.0

- The generation-unit register: `SolutionArchitectureAndTechnology.generationUnits`
  (`GENUN-UNIT-LST`), each `GenerationUnitEntry` with its `unitId`, its
  `GenerationUnitKind` (client, server, shared, other), the deployment target
  or architecture component it builds, and its `mappings` (`GEMAP-MAPP-LST`):
  the area and the mapper that writes it. Routed `@NoArtifact(generation)`:
  the CodeSpecs generator reads it to place what it emits.
- `RevisionEntry.changeId`: the change a revision records, when a
  tom_spec_change run made it.
- Additive: every 1.8 document stays valid.

## 1.8.1

- No change of structure: every 1.8.0 document is a 1.8.1 document. The chain
  moves with `tom_som_dart_runtime` 1.8.1, which added the process-check
  library `spec_checks.dart`; model, facades and runtimes carry one version.

## 1.8.0

- `ProtocolFeatureKind.saml2IdentityProvider`: a SAML 2.0 identity provider as a
  framework protocol feature (`ProtocolFeatureEntry.feature`), beside the OIDC
  authorization server and the SCIM 2.0 server. Additive: every 1.7 document
  stays valid. The server operation registry's help names it.
- Gate checklist G4 1.1.1: G4-HOOK-1 and G4-PROTO-1 name the three features and
  their reserved paths.
- The chain moves with the runtimes, which read and write question and
  team-answer change times (SOM §11.9.2, §11.9.10).
- `som_multiplatform_spec_model.md` §12.5: the plain-scalar rule written out
  (`isPlainYamlScalar` in every runtime) — the runtimes no longer decide by
  re-reading with their own YAML readers, so all nine write the same bytes and
  only plain scalars a standard YAML 1.2 parser reads.

- Gate checklists 1.1.0 (no change of structure): every gate G1–G8 has the
  item `G<N>-RISK-1` *Risk register reviewed* — the register (`SBP` INSC >
  RIANAS) read against the dependencies' state (`SBP` ACDP > ACRG), with what
  changed since the previous gate; G7 has `G7-DOCV-1..4` *Documentation
  verified* — procedures walked against the release, samples run as tests,
  links checked, a reading review by the quality role.
- `tom_specs_project_flow.md`: the criterion rows behind them (every gate
  table; G7 *Documentation verified*), the risk review in PF-GAT-MOD, and
  Phase 7's documentation verification in PF-PHA-P7.
- `som_toolchains.md`: the clitool on `tom_analyzer_shared` ^0.13.0, whose
  bundles are named by their dependency closure.
- `som_multiplatform_spec_model.md` §11.9.2, §11.9.8, §11.9.10: question
  headers and team answers carry a change time.

## 1.7.4

- No change of structure. The chain moves with the runtimes, which write and
  read change times on review annotations (SOM §11.9.10) and keep a change
  mark's edge space after punctuation when it is decided (SOM §11.9.3), in all
  nine languages.
- The model sources are formatted with Dart 3.13's formatter; `modelHash` is
  unchanged.
- Documentation: `som_multiplatform_spec_model.md` §11.9.3 and §11.9.10;
  `som_toolchains.md` on the clitool's analyzer 14.7 and the SDK summary;
  `llm_and_d4rt_tools.md` on the engine's analyzer 14.

## 1.7.3

- No change of structure. The shipped tests are corrected: the registry and
  round-trip counts they assert exactly now include the classes 1.6.10 and
  1.7.0 added (1280 classes, 638 text sections, 304 forms), and a field-count
  banner over the relationship-attribute list no longer claims a count. 1.7.2's
  archive ran these tests red.

## 1.7.2

- No change of structure. The chain moves with the runtimes, which read and
  write comments on changes (SOM §11.9.3) in all nine languages.
- Model doc text: seven bracketed names the generated facades copy and cannot
  resolve (`SpecNode`, `cloneShallow`, `changeNarrative`, `strategyNarrative`,
  the Given-When-Then guidance and a regex hint) are written as code or
  emphasis. This moves `modelHash` with no change of structure.
- Documentation: `som_multiplatform_spec_model.md` §11.9.3 specifies comments
  on changes; `som_toolchains.md` describes the clitool's move to analyzer 14
  and `tom_analyzer_shared` 0.8.0; `doc/api/api_summary_common.md` documents
  all 19 enums of the common module; `tom_specs_documentation_standard.md` §5
  says how to write model doc text the facades copy.

## 1.7.1

- No model change. The chain moves with the runtimes, which read and write the
  team-review notation (SOM §11.9.8) and merge a review round's copies with
  `mergeReviews` (§11.9.9) in all nine languages.

## 1.7.0

- Review teams and the reviewers of a revision (additive minor model version;
  every new member is optional, so a 1.6 document stays valid without
  migration).
  - `ReviewTeam` (`RVTEAM`) with `ReviewTeamMember` entries (`RVMEM`: member
    id, display name, role, optional stakeholder-register link, optional
    e-mail, `owner`).
  - `StakeholdersAndGovernance` gains the default `reviewTeam` and
    `documentReviewTeams`, one `DocumentReviewTeamEntry` (`DCRVTM`) per
    document type (`SpecDocumentType`, D01–D12).
  - Each Phase 3 root (D01–D12) gains its own `reviewTeam` and a
    `revisionHistory` of `RevisionEntry`; the most specific team that has
    members replaces the others.
  - `RevisionEntry` gains `reviewTeam` (the team the round started with) and
    `reviewers` (who returned a copy, guests included), each a
    `ReviewerRecord` (`RVWER`: member id, display name, role, `guest`).
  - A document's own `header`, `reviewTeam` and `revisionHistory` stay
    document-local: the projection connect pass does not bind them to the
    Solution Blueprint.

## 1.6.20

- No model change. The chain moves with the runtimes, which list a value's
  paragraphs, the units `afterParagraph` counts (SOM §11.9.1 "Paragraphs").
  The model's documentation also carries the corrected `codespecs_prompt.md`
  §4.2 / §10.2: the instance tier reports a cleared required field.

## 1.6.19

- No model change. The chain moves with the runtimes, which read a question's
  options, its recommended letter and its answer letter (SOM §11.9.2).

## 1.6.18

- No model change. The chain moves with the runtimes, which gain the
  extraction of a review round's answers for a step folder (SOM §11.9.7:
  `extractAnswers`, `renderAnswers`).

## 1.6.17

- No model change. The chain moves with the runtimes, which gain writing
  changes as inline marks (SOM §11.9.3: `markChangeText`, `setMarked`,
  `markAgainst`).

## 1.6.16

- No model change. The chain moves with the runtimes, which gain the review of
  inline marks (SOM §11.9.3): listing marks with revision-stable ids,
  deciding them mark by mark (accept / reject / leave, with a stale revision
  refused), accepting or rejecting all under a path, and removing all
  annotations. Accept and reject follow the whitespace rules.

## 1.6.15

- No model change. The release aligns the model chain with the runtimes,
  which gain the review-annotation API (SOM §11.9: comment blocks, question
  blocks and CriticMarkup inline marks in content values) and the
  `annotationMisplaced`, `annotationMalformed` and `duplicateAnnotationId`
  findings. SOM §11.9 and `tom_specs_project_flow.md` PF-ITR-REV document
  the notation and the review round.

## 1.6.14

- Every reference field states whether it holds one id or several
  (`Field.multiple`, `tom_specs_model_rules.md` §6.2 rule 3): 68 list-valued
  reference fields are marked `multiple` — those whose hint or name says
  several ids, and four that documents showed to hold lists (a UAT scenario's
  interactions, an acceptance criterion's scenarios and deliverables, a
  responsive rule's screens). Requires `tom_specs_core` 0.4.0.

## 1.6.13

- Documentation: SOM §9 names the instance-tier `missingRequiredField` check;
  the model is unchanged.
- This file now carries the entries for 1.6.5 to 1.6.12, which those
  releases shipped without.

## 1.6.12

- Fields a pre-release, gate-driven plan cannot state are optional
  (`tom_specs_model_rules.md` §6.2.7): target dates of business goals and goal
  milestones; planned dates of stages, stage summaries and migration phases,
  and a stage's go-live date; every `minVersion` / `minimumVersion`; current
  active users and current data volume. Their hints accept a gate or a version
  policy and say empty means not yet known.
- The existing-system compatibility list (`LCE-LEGA-LST`) is described for
  predecessors and systems running beside the solution; audit-date hints
  allow "none yet" and a gate.

## 1.6.11

- `ScheduledJobTrigger.interval` with the `SCJOB-INTV` case (ISO 8601 period,
  optional anchor), mirroring `CsJobTrigger.interval` (`tom_code_specs`
  0.16.0).

## 1.6.10

- Members the domain needed: a RACI matrix (`RACIEN`) and policy ownership
  (`POLOWN`); operation controls (`SVOCT`); bounded-context owned operations
  and relationships (`CTXREL`); a database connection budget (`SRSDB`); key
  management (`KEYMGT`); application-node and database-server counts; an
  attribute's OpenID release (`USOIDC`); a role's membership source; a locale
  variant's review status; test levels (`TSLVL`); maintenance procedures as
  headlined entries (`MAPRO`, ids `MAPRO-PROC-…` replacing `SO-MAIN-…`).
- Not modelled, with reasons in `tom_specs_model_rules.md` §6.2.6.

## 1.6.9

- One home per fact (`tom_specs_model_rules.md` §6.2.5): places that held a
  copy of a fact refer to its home (`keyRiskRef`, `migrationRiskRef`,
  `userCategoryRef`, `stakeholderRefs`, `libraryRef`, `componentRef`,
  `protocolComplianceRef`, `environmentRef`, `browserRef` / `osRef` /
  `platformRef`, `standardRef`, `alertRuleRef`, `SDR-DECI-REF`,
  `SYARSP-DECI-REF`); data-protection classification levels and a migration
  phase's stage resolve. The MoSCoW analysis's tier and stage and the
  feature-stage matrix's stages are removed.

## 1.6.8

- Enum-like free text is typed: new enums `AlertSeverity`,
  `ConstraintEnforcement`, `OverridableBy`, `ConfigValueType`,
  `DecisionState`; alert, maintenance, role-rule, configuration, quality,
  process-exception, pipeline-timeout and network-flag fields use them (or
  `ImportanceBand`, `Probability`, `Impact`, `Iso25010Characteristic`, `int`).

## 1.6.7

- Counts and derived values are checked: `countOf` on the success-criteria
  summary, use-case step and extension counts (`./` scope), the must-pass
  count and the feature-dependency totals (`crossStageDependency` became a
  `bool` with `crossStageNote`); `productOf` on six risk scores and `rankOf`
  on the key-risk ranking. Requires `tom_specs_core` 0.3.0.

## 1.6.6

- References accept the registries the domain needs (`protocolErrorCodes`,
  wider risk targets, `proposedEnum`, `failureAlert`, wider prototype-feature
  and field-help targets).

## 1.6.5

- The access-handler catalogue (`AZHAN`); a custom authorization requirement
  names its handler from it.

## 1.6.4

- Links to the right registry (tom_uam findings): IOE gains `serverOperation`
  (`SVOPE.operationName`) beside the exposed `operationId`; the
  function-to-data matrix entry gains `functionRef` (`FUNCT`) and its
  `entityName` resolves (`DAENT.entityName`); DAATT-SECU `sensitivityLevel`
  names a data classification (`DCLSE`); a module's `owningContext` names
  bounded contexts (`BCE.contextName`, empty for a platform module); a component
  gains `libraryRef` to its framework or library (`FRREEN` / `THPALI`); a
  component risk may name several components; FAMREF `componentId` names a UI
  component (`UICOM`, not `CMPNT`); a screen gains `serverOperations`, a report
  `exportOperation` and `displayScreen` (`SCREN`); a report filter's
  `entityType` names an entity; a quality weight's `qualityCategory` names its
  category (`QCATE`). A wrong value is a `danglingReference` in every runtime.

## 1.6.3

- SCCO `relatedInteractions` resolves against the interactions (`INEN`).
  Fields that hold prose rather than ids now say so in their hints instead of
  promising `BR-xxx` / `INT-xxx` / `ISC-xxx` ids: the use-case rule lists
  (validation, calculation, authorization, workflow, notification,
  integration), MNSST `businessRuleApplied`, INTR `relatedUseCase` (ids of the
  Interaction Scenarios document) and `earliestPossibleStage`.
- Cross-references that were plain text resolve: `refersTo` on PICLS
  `parentProcess` (`BPREN`), PCRLT `sourceProcess` / `targetProcess` (`BPREN`
  or `CUBIPR`), INID `processReference` and INTR `relatedProcess` (`BPREN`),
  INTR `relatedDataEntities` (`DAENT.entityName`), `relatedBusinessObjects`
  (`BJOEN`), `relatedBusinessRules` (`BIRU`), `relatedIntegrations` (`EIE`),
  SSEC `interactionReference` (`INEN`), TMED `dependsOnPhases` (`TRPHE`) and
  `dependsOnMilestones` (`TRMIL`), TESCBU `businessProcessRef` (`BPREN`),
  TESCTR `acceptanceCriterionRef` (`DACEN`), and every `targetStage` /
  `fallbackStage` (`STAGE`). A wrong id is a `danglingReference` in every
  runtime. The feature priority register's `targetStage` is no longer required:
  a feature planned into no stage (Won't this time) leaves it empty.
- The remaining nine `@Reference` sections hold a resolvable id too:
  `KEATT-REFE-REF`, `ENRLE-SOUR-REF`, `ENRLE-TARG-REF` and `DAENRE-RELA-REF`
  (data entity, `DAENT`), `BIRURE-RULE-REF` (business rule, `BIRU`),
  `AFOB-OBJE-REF` (business object, `BJOEN`), `AFFN-FUNC-REF` (function,
  `FUNCT`), `RQDEP-RELA-REF` (requirement: `FRE`, `TERQ`, `SECRQ` or `ORRQ`) and
  `RQTSC-RELA-REF` (acceptance criterion, `ACE`) each have a one-field form `ref`
  whose field declares `refersTo` its registries. Every `@Reference` of the
  model now has that shape; a document that wrote the id as the section's text
  moves it into `ref`.

## 1.6.2

- Reference sections hold a resolvable id. `EXSDE-PRIM-REF`, `SYDE-SOUR-REF`,
  `SYDE-TARG-REF`, `SYIN-SOUR-REF`, `SYIN-TARG-REF`, `PME-PROC-REF`,
  `SYTS-RELA-REF` and `GOLDE-RELA-REF` are `DocSpecsSection` members with a
  one-field form `ref`; `WAE-PART-REF` has `refs` (comma-separated ids). Each
  field declares `refersTo` its registry (`ESENT`, `CUBIPR`, `INEN`, `BGE`,
  `WSE` — `.@sectionId`), so every runtime's instance tier resolves the id and
  reports a wrong one as `danglingReference`. Before, the typed ones expanded
  to the whole target class and the others held free text. A document that
  wrote the id as a form preamble or a plain value moves it into `ref`
  (`tom_specs_model_rules.md` §6.1, **ref**).

## 1.6.1

- Code-valued form fields: `patternRegex` and `constraintExpression`
  (`DATAA`), the text-input `pattern`, `transformationExpression` and both
  `ruleExpression` fields declare `code: true`. The markdown rendition writes
  their single-line values as inline code spans, so a regex's `](` stays
  literal instead of becoming a link (`som_multiplatform_spec_model.md` §11.4
  rule 8, `tom_specs_model_rules.md` §6.2.3). A stored value is the bare code:
  a document that wrapped a pattern in backticks by hand should drop them.
  Requires `tom_specs_core` 0.2.3 (`Field.code`).

## 1.6.0

- Protocol bindings: a `ServerOperationEntry` has a `bindings` list of
  `OperationBindingEntry` (`SVOBI`) — the HTTP method, path template, version
  prefix, success status, response headers, content types and error format a
  third-party caller reaches the operation under — each with a `parameters`
  list of `BindingParameterEntry` (`SVOBP`). The operation's own contract is
  unchanged. Enums `BindingHttpMethod`, `BindingParameterSource` and
  `BindingErrorFormat`.
- Framework protocol features: the server operation registry has a
  `protocolFeatures` list of `ProtocolFeatureEntry` (`PROTF`, enum
  `ProtocolFeatureKind`: an OIDC authorization server, a SCIM 2.0 server), each
  with the `hooks` the system implements (`FeatureHookEntry`, `FEHOK`) and, per
  hook, what each contract member does (`HookMethodEntry`, `FEHOM`: the
  operations it calls in order, the entities it reads and writes).
- `codespecs_prompt.md` gains the A4 rows and A5 carriers for both, and the
  Stage-B rule for a hook whose tom_core contract does not exist yet.
- `tom_specs_project_flow.md` G4 gains three criteria (bindings resolve, hooks
  complete, no protocol endpoint re-declared).
- The generic gate checklists G1 and G2 (`doc/gate_checklists/`) and their
  authority, `doc/tom_specs_gate_checklists.md`.

## 1.5.0

- **Document-breaking:** two section ids are renamed, because the old ones
  collided with a list's item pattern and no document could carry them validly:
  `CurrentWorkflowEntry`'s diagram is `CUWF-DIAG` (was `CUWF-WORK`), and
  `ErrorRecovery`'s mechanisms form is `ERRE-MECH` (was `ERRE-RECO`). A
  document written against 1.4.x that uses either section must rename the key
  (YAML) or heading id (markdown).
- Two additive CodeSpecs carriers: the `ActionTriggerKind` enum with
  `triggerKind` on `ScreenElementAction` and `ComponentActionEntry`, and
  `bodyMessageKey` (`refersTo` a message key) on `NotificationTypeEntry`.
- SOM text: §11.5 (a pattern-list item's heading id is stored on import), §11.6
  (a form-only section's prose is the form's preamble), §12.1 (an absent review
  pass decodes as null), §12.3 rule 4 (an empty document keeps its root key),
  §12.5 (one review-scalar rule) and §14 (DocSpecs findings carry their document
  path).
- `codespecs_prompt.md`: the extractor refuses a `@CodeSpecsProjection` root
  (§5), and the gate record carries an insufficient area's gap lines (§6.3).
- `tom_specs_model_meta_schema.md`: the meta's `modelHash`.

## 1.4.1

- Test-only. `test/real_model_round_trip_test.dart` asserted the reachable
  model's text-section and form counts as they were before a class-level
  `@Form` made its `content` a form (637 and 303, not 707 and 233). 1.4.0
  shipped the stale counts, so its archive's own test failed.

## 1.4.0

- SOM §9 documents moving a list item.

- The Solution Blueprint's stated counts are declared with `countOf` and checked
  against the lists they describe: the scale form (`SYSCL`) counts user
  categories, external interfaces, functional and non-functional (technical +
  security) requirements; the requirement summary forms (`FR-SUMM`,
  `TR1-SUMM`, `SR1-SUMM`, `OR-SUMM`) their totals and priority buckets.
  `tom_specs_model_rules.md` §6.2.2 states the rule.

- SOM §12.9 documents assembling a document from fragments.

- The area catalogue carries the Stage-A gate tables (`gate.requiredArguments`,
  `gate.carriers`), and `codespecs_prompt.md` §4.4/§4.5 pin A4 and A5
  mechanically: the rule, the 25-row required-argument table and the 26-row
  carrier table.

- `generated-doc/codespecs/codespecs_areas.json` (and the embedded accessor
  `lib/codespecs_areas.dart`) carries the 31 authoring steps of
  `codespecs_mapping.md` §4.4.6.

## 1.3.3

- An enumerated column's documentation now names the annotated field's Dart type
  as the column's value type, matching `tom_core_server`'s `TomDbColumn`, which
  no longer takes type parameters. Documentation of the model, carried into all
  nine language packages through the meta.
- The documentation moves with the CodeSpecs mapping and derivation contract to
  `tom_core_codespecs`; twelve of the fourteen subject-matter documents remain in
  `doc/`. `doc/` also gains the conformance driver's `editor` step and the
  documentation-generator provisioning (pdoc on Python 3.13 or newer).
- Test files formatted with the SDK formatter. No behaviour changes.

## 1.3.2

- **The shipped tests run from the published archive.** Three test groups read
  the generated `tom_som_dart_v0/meta/spec_model.meta.json`, which is a
  *workspace sibling*: present in a checkout, absent in a hosted install of this
  package. They threw `PathNotFoundException` there, so a consumer running
  `dart test` on what pub.dev carries saw seven crashes and no explanation.
  They now skip with the reason stated.
- The path was assembled from `Directory.current` rather than written as a
  literal, which is why the lexical shipped-path gate could not see it. Found by
  `tom_specs_clitool/tool/verify_published_tests.sh`, which downloads the
  published archive and runs its tests against hosted dependencies.
- Tests only; no library change.

## 1.3.1

- **Dependency constraints corrected, and this is a real fix rather than
  housekeeping.** 1.3.0 shipped with `tom_specs_core: ^0.1.0` while depending
  on annotations that package only gained in 0.2.0 — so the published 1.3.0
  resolved against a `tom_specs_core` it could not compile against. The
  constraint is now `^0.2.0`, and `tom_som_dart_runtime` moves to `^1.3.0`.
- Carries the `lib/codespecs_areas.dart` CHANGELOG entry and the
  `som_multiplatform_spec_model.md` §10.3 rewrite that landed after 1.3.0 was
  uploaded.
- No model change: the object model, the emitted metadata and the schemas are
  byte-identical to 1.3.0.

## 1.3.0

- **`lib/codespecs_areas.dart` — the CodeSpecs area catalogue as Dart.**
  `somCodeSpecsAreas` parses the 27-area catalogue on first use; the embedded
  `somCodeSpecsAreasJson` is the exact text of the shipped
  `generated-doc/codespecs/codespecs_areas.json`, which stays as the
  interchange artifact the eight non-Dart runtimes read. Its own library and
  not part of the barrel — a catalogue of CodeSpecs areas is not part of the
  object model. Generated by `tom_specs_clitool/bin/codespecs_areas.dart` in
  the same pass that writes the JSON, so the two cannot disagree.
- **`ImportanceBand` — the four-band qualitative scale gets a type.**
  `critical` / `high` / `medium` / `low` was the model's most-repeated
  vocabulary and had no type: a hundred form fields spelled it under a dozen
  labels (priority, criticality, severity, urgency, risk level, importance,
  weight, confidence, readiness, feasibility). They are one instrument, so they
  are now one enum. About a third of them document only the lower three bands;
  those bind too, under the existing subset rule — the same scale with its top
  band unused is not a second scale.
- **One risk matrix, not two.** `GoalRiskEntry`, `SystemMigrationRiskEntry` and
  `TransitionRiskEntry` rated probability and impact on their own three-band
  matrix while every other risk in the model rated on five bands. They now use
  `Probability` × `Impact` like the rest, so two risks from different documents
  are comparable and an author never has to work out which instrument an entry
  uses.
- Together: 106 more enum-typed form fields (42 → 148), and 25 enums now reach
  the emitted metadata (was 24).
- **Breaking for a Dart consumer of the generated facade, not for a document.**
  106 accessors change from `String?` to an enum type in `tom_som_dart_v0`
  1.3.0. The document format is unchanged — the same keys carry the same
  tokens — so the model **major** does not move. Values are stored as the
  constant name (`critical`, `high`), so a document that spelled a band
  `Critical` or wrote MoSCoW `Must` into one of these fields should be
  re-spelled; since 1.2.0 the instance validator reports the old spelling as
  `enumValueUnknown` rather than dropping it.
- Field labels and hints that merely listed the band names no longer do: the
  legal set travels with the enum, in every language, with each constant's own
  description.
- Depends on `tom_som_dart_runtime` ^1.3.0.

## 1.2.0

- **The four shared value enums are bound.** `Priority`, `Status`,
  `Probability` and `Impact` were declared with 160 documented constants
  between them and used by no field; they now type 20 form fields, so all 24 of
  the model's enums reach the emitted metadata (was 20) through 42 enum-typed
  `@Form` fields (was 22). A field takes an enum when the band set its label and
  hint document *is* that enum's band set — the two other qualitative scales the
  model uses (the four-band `Critical / High / Medium / Low`, the three-band
  `Low / Medium / High` matrix) are deliberately still `String`.
- **Breaking for a Dart consumer of the generated facade, not for a document.**
  Twenty accessors change from `String?` to an enum type in
  `tom_som_dart_v0` 1.2.0. The *document* format is unchanged: the same keys
  carry the same tokens, so a document authored under model 1.1 loads under 1.2
  — which is why the model **major** does not move. Values are stored as the
  constant name (`must`, `approved`), so a document that spelled them
  `Must` / `Approved` should be re-spelled; nothing rejects the old spelling
  yet, but the typed accessor reads it as `null`.
- The generated DocSpecs schemas now report the model's minor in their own
  version (`solution-blueprint/1.2`); the schema *filenames* stay keyed to the
  major, as before. Before this release every schema silently reported `1.0`
  whatever the model said.
- Depends on `tom_som_dart_runtime` ^1.2.0.

## 1.1.0

- Model additions in the SBP information and experience sections: the CE-EN
  domain-enum extract routing on `information_and_data_model` and the
  entity-typed shared-DTO member locus on `experience_and_interface_design`.
  Additive — documents authored under model 1.0 load unchanged.
- Depends on `tom_som_dart_runtime` ^1.1.0.

## 1.0.0

- Initial version.
