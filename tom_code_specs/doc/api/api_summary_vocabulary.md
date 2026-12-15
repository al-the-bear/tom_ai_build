# TomSpecs CodeSpecs API Reference: Vocabulary Module

The twenty-two closed catalogues the `Cs*` marker arguments select from, and the
protocol-feature hook catalogue. A
catalogue is *closed*: adding a value is a reviewed taxonomy edit, not a
free-form attribute a specification can invent in passing.

These are **not annotations** — they are annotation *parameter* vocabulary, the
same role `DocRef` and the `Cs*Ref` family play.

For task-oriented guidance see [vocabulary.md](../vocabulary.md). For what each
value means for a specification, see
[`codespecs_mapping.md`](../../../tom_core_codespecs/doc/codespecs_mapping.md).

## Table of Contents

- [Overview](#overview)
- [Enums](#enums)
  - [CsErrorSeverity](#cserrorseverity)
  - [CsTextRole](#cstextrole)
  - [CsTextCategory](#cstextcategory)
  - [CsElementKind](#cselementkind)
  - [CsSensitivityLevel](#cssensitivitylevel)
  - [CsKeyKind](#cskeykind)
  - [CsKeyGeneration](#cskeygeneration)
  - [CsReferentialAction](#csreferentialaction)
  - [CsIndexType](#csindextype)
  - [CsTableTenancy](#cstabletenancy)
  - [CsGesture](#csgesture)
  - [CsFormEvent](#csformevent)
  - [CsLifecycleScope](#cslifecyclescope)
  - [CsLifecyclePhase](#cslifecyclephase)
  - [CsAuthRequirement](#csauthrequirement)
  - [CsClientKind](#csclientkind)
  - [CsMigrationKind](#csmigrationkind)
  - [CsJobTrigger](#csjobtrigger)
  - [CsTriggerKind](#cstriggerkind)
  - [CsIdentityAttributePlacement](#csidentityattributeplacement)
  - [CsOverridableBy](#csoverridableby)
  - [CsProtocolFeature](#csprotocolfeature)
- [Classes](#classes)
- [Global Functions and Constants](#global-functions-and-constants)

## Overview

The module declares **21 enums**, one class (`CsFeatureHookSpec`) and two
constants (`csFeatureHooks`, `csFeatureReservedPaths`). Every catalogue
carries the `Cs` prefix without exception.

| Catalogue | Values | Selected by |
|-----------|--------|-------------|
| `CsErrorSeverity` | 4 | `@CsError(severity:)` |
| `CsTextRole` | 5 | `@CsText(role:)` |
| `CsTextCategory` | 2 | `@CsText(category:)` |
| `CsElementKind` | 11 | `@CsElement(kind:)` |
| `CsSensitivityLevel` | 6 | `@CsColumn(sensitivityLevel:)` |
| `CsKeyKind` | 6 | `@CsTableKey(kind:)` |
| `CsKeyGeneration` | 6 | `@CsTableKey(generation:)` |
| `CsReferentialAction` | 5 | `@CsTableKey(onDelete:, onUpdate:)` |
| `CsIndexType` | 6 | `@CsTableIndex(indexType:)` |
| `CsTableTenancy` | 2 | `@CsTable(tenancy:)` |
| `CsGesture` | 3 | `@CsTrigger(gesture:)` |
| `CsFormEvent` | 4 | `@CsTrigger(formEvent:)` |
| `CsLifecycleScope` | 3 | `@CsTrigger(scope:)`, `@CsViewModel(scope:)` |
| `CsLifecyclePhase` | 4 | `@CsTrigger(phase:)` |
| `CsAuthRequirement` | 10 | `@CsAuthorize(requirement:)` |
| `CsClientKind` | 3 | `@CsClient(kind:)` |
| `CsMigrationKind` | 3 | `@CsMigration(kind:)` |
| `CsJobTrigger` | 3 | `@CsJob(trigger:)` |
| `CsTriggerKind` | 5 | `@CsTrigger(kind:)` |
| `CsIdentityAttributePlacement` | 2 | `@CsIdentityAttribute(placement:)` |
| `CsOverridableBy` | 4 | `@CsServerConfig`, `@CsClientConfig`, `@CsUserSetting` `(overridableBy:)` |
| `CsProtocolFeature` | 2 | `@CsFeatureHook(feature, …)` |

**Declared here, not imported.** `tom_code_specs` deliberately does not depend
on `tom_core`, so a catalogue with a `tom_core` counterpart is a local mirror,
and a validator check asserts the mirror is complete. No catalogue currently
has such a counterpart, so that check stands ready rather than firing.
`csFeatureHooks` mirrors `tom_core_server`'s hook *contracts* instead, and
records per entry whether `tom_core` ships the contract yet.

## Enums

### CsErrorSeverity

How severe a CE-ER error code is (`codespecs_derivation_contract.md` §3.1.2).

**Selected by:** `@CsError(severity:)`

| Value | Meaning |
|-------|---------|
| `info` | Informational — the operation succeeded and is reporting something. |
| `warning` | The operation succeeded but the result is degraded or suspect. |
| `error` | The operation failed and the caller can act on it. |
| `fatal` | The operation failed unrecoverably. |

### CsTextRole

What a CE-TX message key is copy *for* (`codespecs_mapping.md` §5.21).

**Selected by:** `@CsText(role:)`

| Value | Meaning |
|-------|---------|
| `error` | Copy shown when an error code or a validation rule fails. |
| `notification` | Copy carried by a CE-NT notification. |
| `email` | Copy carried by an outbound email. |
| `report` | A CE-RP report label. |
| `generic` | Ordinary interface copy with no specialised role. |

### CsTextCategory

Which catalogue half a CE-TX message key belongs to (`codespecs_mapping.md` §5.21).

**Selected by:** `@CsText(category:)`

| Value | Meaning |
|-------|---------|
| `uiCopy` | Interface copy, keyed by its own dotted message key. |
| `errorCopy` | Error copy, keyed by the CE-ER error code it explains. |

### CsElementKind

The closed CE-EL semantic element catalogue (`codespecs_mapping.md` §5.18).

**Selected by:** `@CsElement(kind:)`

| Value | Meaning |
|-------|---------|
| `textInput` | A free-text value. |
| `number` | A numeric value. |
| `toggle` | A boolean value. |
| `dateInput` | A date or date-time value. |
| `choice` | One value chosen from a closed set. |
| `multiChoice` | Several values chosen from a closed set. |
| `fileInput` | A reference to a file — what a user puts a file into, and what shows the file that is already there. |
| `label` | Static copy with no value of its own. |
| `button` | An action affordance. |
| `menuEntry` | An action affordance inside a menu. |
| `formHost` | A container element hosting a form. |

### CsSensitivityLevel

How sensitive a CE-DB column's stored value is (`codespecs_mapping.md` §5.13).

**Selected by:** `@CsColumn(sensitivityLevel:)`

| Value | Meaning |
|-------|---------|
| `public` | Freely disclosable. |
| `internal` | Internal to the operating organisation. |
| `confidential` | Restricted to a need-to-know audience. |
| `restricted` | The narrowest non-personal classification. |
| `pii` | Personally identifiable information. |
| `phi` | Protected health information. |

### CsKeyKind

What a CE-DB table key is (`codespecs_mapping.md` §5.13); ← `KEATT.keyType`. `identifiesRow` is true for the four kinds that name the primary key.

**Selected by:** `@CsTableKey(kind:)`

| Value | Meaning |
|-------|---------|
| `primary` | The primary key. |
| `foreign` | A key referencing another table's key. |
| `alternate` | A further unique key beside the primary one. |
| `composite` | A primary key made of several columns. |
| `natural` | A primary key with business meaning. |
| `surrogate` | A primary key with no business meaning, generated for the row. |

### CsTableTenancy

Whether a CE-DB table holds one tenant's rows or the whole system's (`codespecs_mapping.md` §5.13); ← `DAENT-IDEN.tenancy` (`EntityTenancy`), else the authored completion AC-3 (`codespecs_derivation_contract.md` §2.10).

**Selected by:** `@CsTable(tenancy:)`

| Value | Meaning |
|-------|---------|
| `system` | Shared by all tenants: a tenant registry, reference data. |
| `tenant` | Each tenant's own rows; every statement is bound to the tenant. |

### CsKeyGeneration

How a CE-DB key value is generated (`codespecs_mapping.md` §5.13); ← `KEAGN.generationStrategy`.

**Selected by:** `@CsTableKey(generation:)`

| Value | Meaning |
|-------|---------|
| `auto` | The datasource assigns it (identity / auto-increment). |
| `sequence` | From a database sequence, named by `sequenceName`. |
| `uuid` | A UUID, generated when the row is created. |
| `ulid` | A ULID, generated when the row is created. |
| `custom` | Application code generates it. |
| `natural` | The value is a business value, written by the caller. |

### CsReferentialAction

What a foreign key does when the referenced row is deleted or its key changes (`codespecs_mapping.md` §5.13); ← `KEARF.onDeleteAction` / `onUpdateAction`.

**Selected by:** `@CsTableKey(onDelete:, onUpdate:)`

| Value | Meaning |
|-------|---------|
| `cascade` | The change is applied to the referencing rows too. |
| `setNull` | The referencing columns are set to null. |
| `restrict` | Refused while referencing rows exist, checked at once. |
| `noAction` | Refused while referencing rows exist, checked at the end of the statement. |
| `setDefault` | The referencing columns are set to their default. |

### CsIndexType

The access structure of a CE-DB index (`codespecs_mapping.md` §5.13); ← `ENIDX.indexType`.

**Selected by:** `@CsTableIndex(indexType:)`

| Value | Meaning |
|-------|---------|
| `bTree` | A balanced tree. |
| `hash` | A hash index (equality only). |
| `gist` | A generalized search tree. |
| `gin` | A generalized inverted index. |
| `fullText` | A full-text index. |
| `spatial` | A spatial index. |

### CsGesture

The gesture arm of a `userGesture` trigger (`codespecs_mapping.md` §5.20).

**Selected by:** `@CsTrigger(gesture:)`

| Value | Meaning |
|-------|---------|
| `tap` | A short activation. |
| `press` | A press-and-hold that fires on press. |
| `longPress` | A press-and-hold that fires after the long-press threshold. |

### CsFormEvent

The form-event arm of an `inFormEvent` trigger (`codespecs_mapping.md` §5.20).

**Selected by:** `@CsTrigger(formEvent:)`

| Value | Meaning |
|-------|---------|
| `fieldChange` | A named field's value changed. |
| `submit` | The form was submitted. |
| `validationPass` | Form validation completed with no errors. |
| `validationFail` | Form validation completed with at least one error. |

### CsLifecycleScope

How long a scoped thing lives (`codespecs_mapping.md` §5.4, §5.20).

**Selected by:** `@CsTrigger(scope:)`, `@CsViewModel(scope:)`

| Value | Meaning |
|-------|---------|
| `screen` | Lives as long as the screen that owns it. |
| `route` | Lives as long as the route, across the screens it contains. |
| `app` | Lives as long as the application session. |

### CsLifecyclePhase

The phase arm of a `lifecycle` trigger (`codespecs_mapping.md` §5.20).

**Selected by:** `@CsTrigger(phase:)`

| Value | Meaning |
|-------|---------|
| `enter` | The scope became visible. |
| `leave` | The scope stopped being visible. |
| `init` | The scope was created. |
| `dispose` | The scope was destroyed. |

### CsAuthRequirement

What a CE-AZ authorization requirement demands (`codespecs_mapping.md` §5.15).

**Selected by:** `@CsAuthorize(requirement:)`

| Value | Meaning |
|-------|---------|
| `role` | The principal must hold one of a named set of roles. |
| `group` | The principal must belong to one of a named set of groups. |
| `entitlement` | The principal's entitlements must match one of a set of patterns. |
| `resourceKey` | The principal must hold a grant on a named resource key. |
| `custom` | A registered handler decides, against a named resource id. |
| `graded` | A graded requirement tree resolving to one of the four access states. |
| `none` | Deny unconditionally. |
| `public` | Allow unconditionally, signed in or not. |
| `authenticated` | Allow any signed-in principal. |
| `guest` | Allow the guest principal. |

### CsClientKind

Which kind of client application a CE-CL descriptor declares (`codespecs_mapping.md` §4.1).

**Selected by:** `@CsClient(kind:)`

| Value | Meaning |
|-------|---------|
| `flutterApp` | A Flutter application. |
| `cli` | A command-line application. |
| `server` | Another server calling this one as a client. |

### CsMigrationKind

The three CE-MG artifact kinds (`codespecs_mapping.md` §5.27).

**Selected by:** `@CsMigration(kind:)`

| Value | Meaning |
|-------|---------|
| `initialDdl` | The schema-creating DDL for a new deployment. |
| `baseData` | The new system's base / seed reference data. |
| `iteration` | An append-only change applied on top of an existing schema. |

### CsJobTrigger

What starts a CE-JB background job (`codespecs_mapping.md` §5.29).

**Selected by:** `@CsJob(trigger:)`

| Value | Meaning |
|-------|---------|
| `cron` | A cron expression. |
| `calendar` | A calendar date/time rule. |
| `event` | A named system event. |

### CsTriggerKind

How a CE-AC action is invoked (`codespecs_mapping.md` §5.20).

**Selected by:** `@CsTrigger(kind:)`

| Value | Meaning |
|-------|---------|
| `userGesture` | Fired by a user acting on a CE-EL element (tap / press / long-press). |
| `inFormEvent` | Fired by a CE-FM form event (field change, submit, validation pass/fail). |
| `lifecycle` | Fired by a screen, route or app lifecycle phase. |
| `serverEvent` | Fired by an inbound server push or notification. |
| `condition` | Fired by a reactive predicate over CE-ST observable state — the `canExecute` case. |

### CsIdentityAttributePlacement

Where a CE-ID identity attribute rides in the token payload (`codespecs_mapping.md` §5.24).

**Selected by:** `@CsIdentityAttribute(placement:)`

| Value | Meaning |
|-------|---------|
| `public` | Rides the **public** token payload, in `TomUser.attributes`. |
| `encrypted` | Rides the **encrypted** context of the authorization JWT, in `TomPrincipal.currentContext`. |

### CsOverridableBy

Which narrower configuration scope may shadow a setting (`codespecs_mapping.md` §5.16, §11).

**Selected by:** `@CsServerConfig`, `@CsClientConfig`, `@CsUserSetting` `(overridableBy:)`

| Value | Meaning |
|-------|---------|
| `none` | Scope-pinned: no narrower scope may shadow this key. |
| `client` | A per-install client configuration value may shadow this key — CE-CF only, the sole scope wider than CE-CC. |
| `user` | A per-user setting (CE-UP) may shadow this key; on a CE-CF declaration so may a client configuration value (CE-CC), the one scope between. A device setting (CE-DS) may not — that is what `device` opens. On a CE-CC declaration `user` opens CE-UP alone. |
| `device` | A per-user-per-device setting may shadow this key. |

### CsProtocolFeature

A framework protocol feature: a `tom_core_server` standard protocol server an application enables (`codespecs_mapping.md` §5.30).

**Selected by:** `@CsFeatureHook(feature, …)`

| Value | Meaning |
|-------|---------|
| `oidcAuthorizationServer` | An OpenID Connect authorization server: the application issues identity and access tokens to third-party clients. |
| `scim2Server` | A SCIM 2.0 server: identity providers provision and deprovision the application's users and groups. |
| `saml2IdentityProvider` | A SAML 2.0 identity provider: the application's users sign in to SAML service providers (Web Browser SSO and Single Logout profiles). |
| `saml2ServiceProvider` | A SAML 2.0 service provider: the application's users sign in through SAML identity providers, such as a tenant's own (federation). |
| `sharedSignals` | The Shared Signals Framework (SSF 1.0 with the CAEP and RISC event types): the application transmits security events, receives them, or both; the hooks it implements decide which. |
| `openId4VpVerifier` | An OpenID for Verifiable Presentations (OpenID4VP) verifier: the application requests and verifies credentials a person presents from a digital identity wallet. |

## Classes

### CsFeatureHookSpec

One hook a `CsProtocolFeature` asks the application to implement (`codespecs_derivation_contract.md` §3.4.6).

```dart
const CsFeatureHookSpec(
  this.feature,
  this.hook, {
  required this.contract,
  required this.required,
  required this.available,
});
```

| Property | Type | Description |
|----------|------|-------------|
| `feature` | `CsProtocolFeature` | The feature the hook belongs to. |
| `hook` | `String` | The hook's catalogue name — the string `@CsFeatureHook` carries verbatim. |
| `contract` | `String` | The `tom_core` type or member the hook implements. |
| `required` | `bool` | Whether the feature cannot run without an implementation of this hook. |
| `available` | `bool` | Whether `tom_core` ships `contract` today. |

The two facet value classes a marker argument can
take — `CsFileReference` and `CsGradedAccess` — live in
`service_annotations.dart` and are documented in
[api_summary_annotations.md](api_summary_annotations.md).

## Global Functions and Constants

| Constant | Type | Description |
|----------|------|-------------|
| `csFeatureHooks` | `List<CsFeatureHookSpec>` | Every hook of every feature. SCIM: `scimStore` (`TomScimStore`, required), `scimIdentityDirectory` (`TomScimIdentityDirectory`), `scimSessionRevocation` (`TomScimService.revoke`) — all shipped. OIDC: `clientRegistry`, `subjectAuthentication`, `claimsProvider` (required), `consentStore`, `issuerResolution`, `sessionStore`, `grantPolicy`, `serviceAccountCredentials`, `deviceAuthorization`, `agentDelegation`, `signalEmission`, `callouts`, `senderConstraint`. SAML identity provider: `serviceProviderRegistry`, `signOnDecision`, `assertionProvider` (required), `singleLogout`, `assertionAudit`. SAML service provider: `identityProviderRegistry`, `federatedAccountResolution`, `federatedLogout` (none required: it runs from configuration). Shared Signals: `signalStreamRegistry` (required), `signalStreamAuthorization`, `signalEventSource`, `signalEventHandler`. OpenID4VP: `presentationPolicy`, `presentationResult` (required), `trustedIssuers`. All but SCIM's are requested from `tom_core`, contract names provisional. |
| `csFeatureReservedPaths` | `Map<CsProtocolFeature, List<String>>` | The path prefixes the framework serves per feature (`/scim/v2`; `/.well-known/openid-configuration`, `/oauth2`; `/saml2`; `/saml`; `/.well-known/ssf-configuration`, `/ssf`; `/openid4vp`), which no `@CsOperationBinding` may declare. |
