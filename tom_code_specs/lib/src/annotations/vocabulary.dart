/// The closed catalogues the `Cs*` markers select from
/// (`codespecs_derivation_contract.md` §5.3).
///
/// **Why they live here and not in `tom_core`.** `tom_code_specs` is
/// annotations-only and deliberately does **not** depend on `tom_core`
/// (`codespecs_mapping.md` §9.5). Every closed catalogue a marker selects from is
/// therefore declared locally, mirroring its `tom_core` counterpart one-for-one
/// where one exists. A named validator check asserts each such mirror is
/// complete (`codespecs_derivation_contract.md` §6 check 9): a `tom_core`
/// catalogue that grows without its mirror growing is a build failure, not a
/// silent divergence. No enum here currently has one — every
/// `codespecs_derivation_contract.md` §5.3 row mirrors a *document section* —
/// so the check's pair table is empty and it stands ready rather than firing.
/// The one table that does mirror `tom_core` is [csFeatureHooks], and what it
/// mirrors is a set of hook *contracts*, not a `tom_core` catalogue: each entry
/// names the type or member it stands for, and records whether `tom_core`
/// ships it yet.
///
/// **Why they are enums and not strings.** A catalogue is *closed* — adding a
/// value is an edit to the taxonomy, reviewed as such, not a free-form attribute
/// a specification can invent in passing. Making them enums moves that
/// discipline from convention into the type system, the same reason
/// `codespecs_mapping.md` §5.23 makes cross-part references typed consts rather
/// than id strings.
///
/// **These are not annotations** — they are annotation *parameter* vocabulary,
/// the same role `DocRef` plays for `@DocSpec` and the `Cs*Ref` family plays for
/// cross-part edges.
///
/// Every catalogue carries the `Cs` prefix, without exception: the package's
/// public surface *is* a naming convention, so a member that opts out of it
/// costs a reader the rule. Two of them — [CsTriggerKind] and
/// [CsIdentityAttributePlacement] — shipped beside their markers before the
/// catalogues were gathered here, and were renamed into the convention rather
/// than left as a documented exception.
library;

/// How severe a CE-ER error code is (`codespecs_derivation_contract.md` §3.1.2).
///
/// The severity vocabulary of `codespecs_mapping.md` §7's result envelope. The
/// envelope itself is authored per application in `<app>_codespec_shared`, so
/// this catalogue is the specification-side authority, not a mirror of one.
enum CsErrorSeverity {
  /// Informational — the operation succeeded and is reporting something.
  info,

  /// The operation succeeded but the result is degraded or suspect.
  warning,

  /// The operation failed and the caller can act on it.
  error,

  /// The operation failed unrecoverably.
  fatal,
}

/// What a CE-TX message key is copy *for* (`codespecs_mapping.md` §5.21).
///
/// The role selects which resolution path the copy takes at runtime and, for
/// [error], constrains the category — a validator asserts
/// `role == error ⇒ category == errorCopy`
/// (`codespecs_derivation_contract.md` §6 check 10).
enum CsTextRole {
  /// Copy shown when an error code or a validation rule fails.
  error,

  /// Copy carried by a CE-NT notification.
  notification,

  /// Copy carried by an outbound email.
  email,

  /// A CE-RP report label.
  report,

  /// Ordinary interface copy with no specialised role.
  generic,
}

/// Which catalogue half a CE-TX message key belongs to
/// (`codespecs_mapping.md` §5.21).
///
/// Error copy is keyed **by the error code**, which is what makes the split
/// load-bearing rather than cosmetic: the two halves are resolved by different
/// lookups.
enum CsTextCategory {
  /// Interface copy, keyed by its own dotted message key.
  uiCopy,

  /// Error copy, keyed by the CE-ER error code it explains.
  errorCopy,
}

/// The closed CE-EL semantic element catalogue
/// (`codespecs_mapping.md` §5.18).
///
/// The kind is the **specification**; the concrete `tom_flutter_ui` widget that
/// realises it is the *implementation* and is carried by the `@CsWidget`
/// instantiation. That two-step split (`codespecs_mapping.md` §5.7.1) is what
/// lets a specification stay at the semantic level while the generated code
/// stays typed.
///
/// The first seven kinds are **form members** — they carry a value and are
/// declared inside a `@CsForm`. The last four are **standalone**: they are
/// class-level declarations. `CsElementRef` spans both, qualifying a form member
/// with its owning form.
enum CsElementKind {
  /// A free-text value.
  textInput,

  /// A numeric value.
  number,

  /// A boolean value.
  toggle,

  /// A date or date-time value.
  dateInput,

  /// One value chosen from a closed set.
  choice,

  /// Several values chosen from a closed set.
  multiChoice,

  /// A reference to a file — what a user puts a file into, and what shows the
  /// file that is already there. Realised by the `TomFormFileField` family.
  ///
  /// Singular by design. Cardinality is a *kind* in this catalogue — `choice`
  /// and `multiChoice` are two entries rather than one with a flag — so a
  /// multi-file element would be a twelfth kind, not an attribute of this one
  /// (`codespecs_mapping.md` §5.18).
  fileInput,

  /// Static copy with no value of its own.
  label,

  /// An action affordance.
  button,

  /// An action affordance inside a menu.
  menuEntry,

  /// A container element hosting a form.
  formHost,
}

/// How sensitive a CE-DB column's stored value is
/// (`codespecs_mapping.md` §5.13).
///
/// Mirrors the SOM's `DAATT-SECU.sensitivityLevel` vocabulary
/// constant-for-constant, so the classification an information-model author
/// chose reaches the stored column without translation. Like every catalogue
/// here it mirrors a *document section*, not a `tom_core` enum — the level is
/// recorded on the column for downstream consumers (encryption-at-rest policy,
/// export redaction, audit scoping); the framework enforces field-level access
/// through the separate `accessKey` mechanism, not through this value.
enum CsSensitivityLevel {
  /// Freely disclosable.
  public,

  /// Internal to the operating organisation.
  internal,

  /// Restricted to a need-to-know audience.
  confidential,

  /// The narrowest non-personal classification.
  restricted,

  /// Personally identifiable information.
  pii,

  /// Protected health information.
  phi,
}

/// The gesture arm of a `userGesture` trigger (`codespecs_mapping.md` §5.20).
enum CsGesture {
  /// A short activation.
  tap,

  /// A press-and-hold that fires on press.
  press,

  /// A press-and-hold that fires after the long-press threshold.
  longPress,
}

/// The form-event arm of an `inFormEvent` trigger
/// (`codespecs_mapping.md` §5.20).
enum CsFormEvent {
  /// A named field's value changed.
  fieldChange,

  /// The form was submitted.
  submit,

  /// Form validation completed with no errors.
  validationPass,

  /// Form validation completed with at least one error.
  validationFail,
}

/// How long a scoped thing lives (`codespecs_mapping.md` §5.4, §5.20).
///
/// Shared by CE-ST view models (whose state it bounds) and by `lifecycle`
/// triggers (whose phase it qualifies). [screen] is the narrowest arm and is the
/// CE-ST default, so widening a view model's lifetime is a deliberate act.
enum CsLifecycleScope {
  /// Lives as long as the screen that owns it.
  screen,

  /// Lives as long as the route, across the screens it contains.
  route,

  /// Lives as long as the application session.
  app,
}

/// The phase arm of a `lifecycle` trigger (`codespecs_mapping.md` §5.20).
enum CsLifecyclePhase {
  /// The scope became visible.
  enter,

  /// The scope stopped being visible.
  leave,

  /// The scope was created.
  init,

  /// The scope was destroyed.
  dispose,
}

/// What a CE-AZ authorization requirement demands
/// (`codespecs_mapping.md` §5.15).
///
/// One closed enum folding together `codespecs_mapping.md` §5.15's **six
/// attribute-bearing requirement
/// kinds** ([role], [group], [entitlement], [resourceKey], [custom], [graded])
/// and its **four attribute-less presets** ([none], [public], [authenticated],
/// [guest]). The presets carry no payload because the kind *is* the whole
/// requirement.
///
/// No arm is a default. Defaulting an authorization requirement is the exact
/// failure `codespecs_mapping.md` §5.16's fail-safe rule exists to prevent, so
/// `@CsAuthorize.requirement` is required.
enum CsAuthRequirement {
  /// The principal must hold one of a named set of roles.
  role,

  /// The principal must belong to one of a named set of groups.
  group,

  /// The principal's entitlements must match one of a set of patterns.
  entitlement,

  /// The principal must hold a grant on a named resource key.
  resourceKey,

  /// A registered handler decides, against a named resource id.
  custom,

  /// A graded requirement tree resolving to one of the four access states.
  graded,

  /// Deny unconditionally.
  none,

  /// Allow unconditionally, signed in or not.
  public,

  /// Allow any signed-in principal.
  authenticated,

  /// Allow the guest principal.
  guest,
}

/// Which kind of client application a CE-CL descriptor declares
/// (`codespecs_mapping.md` §4.1).
///
/// Required on `@CsClient` because the kind decides which *other* parts the
/// client can carry — a CLI has no CE-EL — and defaulting it would silently
/// admit impossible combinations.
enum CsClientKind {
  /// A Flutter application.
  flutterApp,

  /// A command-line application.
  cli,

  /// Another server calling this one as a client.
  server,
}

/// The three CE-MG artifact kinds (`codespecs_mapping.md` §5.27).
///
/// No arm is a safe default: generating an initial DDL where an iteration was
/// meant would rewrite a live schema.
enum CsMigrationKind {
  /// The schema-creating DDL for a new deployment.
  initialDdl,

  /// The new system's base / seed reference data.
  baseData,

  /// An append-only change applied on top of an existing schema.
  iteration,
}

/// What a CE-DB table key is (`codespecs_mapping.md` §5.13).
///
/// ← the SOM's `KEATT.keyType`, constant-for-constant. Four of the six kinds
/// **identify** the row — [primary], [composite], [natural] and [surrogate]
/// name the primary key and say what sort of primary key it is — and a
/// `@CsTable` holds exactly one key of an identifying kind
/// (`codespecs_derivation_contract.md` §6 check 44). [foreign] references
/// another table; [alternate] is a further unique key.
enum CsKeyKind {
  /// The primary key.
  primary,

  /// A key referencing another table's key.
  foreign,

  /// A further unique key beside the primary one.
  alternate,

  /// A primary key made of several columns.
  composite,

  /// A primary key with business meaning.
  natural,

  /// A primary key with no business meaning, generated for the row.
  surrogate;

  /// Whether this kind names the table's primary key.
  bool get identifiesRow => this != foreign && this != alternate;
}

/// Whether a CE-DB table holds one tenant's rows or the whole system's
/// (`codespecs_mapping.md` §5.13).
///
/// ← the SOM's `DAENT-IDEN.tenancy` (`EntityTenancy`), constant-for-constant;
/// when the specification is silent, the authored completion AC-3 of
/// `codespecs_derivation_contract.md` §2.10 decides. A tenant table carries its
/// tenant in the member `CsTable.tenantField` names.
enum CsTableTenancy {
  /// Shared by all tenants: a tenant registry, reference data.
  system,

  /// Each tenant's own rows; every statement is bound to the tenant.
  tenant,
}

/// How a CE-DB key value is generated (`codespecs_mapping.md` §5.13).
///
/// ← the SOM's `KEAGN.generationStrategy`, constant-for-constant.
enum CsKeyGeneration {
  /// The datasource assigns it (identity / auto-increment).
  auto,

  /// From a database sequence, named by `CsTableKey.sequenceName`.
  sequence,

  /// A UUID, generated when the row is created.
  uuid,

  /// A ULID, generated when the row is created.
  ulid,

  /// Application code generates it; the mapping names no strategy.
  custom,

  /// The value is a business value, written by the caller.
  natural,
}

/// What a foreign key does when the referenced row is deleted or its key
/// changes (`codespecs_mapping.md` §5.13).
///
/// ← the SOM's `KEARF.onDeleteAction` / `onUpdateAction`, constant-for-constant.
enum CsReferentialAction {
  /// The change is applied to the referencing rows too.
  cascade,

  /// The referencing columns are set to null.
  setNull,

  /// The change is refused while referencing rows exist, checked at once.
  restrict,

  /// The change is refused while referencing rows exist, checked at the end of
  /// the statement.
  noAction,

  /// The referencing columns are set to their default.
  setDefault,
}

/// The access structure of a CE-DB index (`codespecs_mapping.md` §5.13).
///
/// ← the SOM's `ENIDX.indexType`, constant-for-constant.
enum CsIndexType {
  /// A balanced tree — the default of most datasources.
  bTree,

  /// A hash index (equality only).
  hash,

  /// A generalized search tree.
  gist,

  /// A generalized inverted index.
  gin,

  /// A full-text index.
  fullText,

  /// A spatial index.
  spatial,
}

/// What starts a CE-JB background job (`codespecs_mapping.md` §5.29).
///
/// Each arm lowers onto the matching `tom_core_kernel` schedule —
/// `TomCronSchedule` / `TomCalendarSchedule` / `TomEventSchedule` /
/// `TomIntervalSchedule` — on `TomJobDefinition.schedule`. The trigger is a
/// **wired** schedule, not a name.
enum CsJobTrigger {
  /// A cron expression.
  cron,

  /// A calendar date/time rule.
  calendar,

  /// A named system event.
  event,

  /// A fixed period counted from an anchor instant.
  interval,
}

/// How a CE-AC action is invoked (`codespecs_mapping.md` §5.20).
///
/// The taxonomy is **closed**: a new invocation path is an edit to this
/// classification, not a free-form attribute — the same closed-catalogue
/// discipline as [CsElementKind] and the CE-VA rule set. The kinds are a
/// *documented framing* over the reused `tom_flutter_ui` action classes
/// (`TomAction` has no trigger concept of its own), which is why the vocabulary
/// lives with the annotations rather than in a new class:
/// `codespecs_mapping.md` §5.10/§5.20 record CE-AC as "no gap — full action
/// implementation reused".
enum CsTriggerKind {
  /// Fired by a user acting on a CE-EL element (tap / press / long-press).
  userGesture,

  /// Fired by a CE-FM form event (field change, submit, validation pass/fail).
  inFormEvent,

  /// Fired by a screen, route or app lifecycle phase.
  lifecycle,

  /// Fired by an inbound server push or notification.
  serverEvent,

  /// Fired by a reactive predicate over CE-ST observable state — the
  /// `canExecute` case.
  condition,
}

/// Where a CE-ID identity attribute rides in the token payload
/// (`codespecs_mapping.md` §5.24).
///
/// The two arms are the two carriers the `tom_core` principal already has, so
/// the choice is a placement decision, not a new mechanism.
enum CsIdentityAttributePlacement {
  /// Rides the **public** token payload, in `TomUser.attributes`. Readable by
  /// anything holding the token, so a public attribute is guarded field-level by
  /// a resource key rather than by the transport.
  public,

  /// Rides the **encrypted** context of the authorization JWT, in
  /// `TomPrincipal.currentContext`. Readable only by the token-decrypting
  /// layers.
  encrypted,
}

/// Which narrower configuration scope may shadow a setting
/// (`codespecs_mapping.md` §5.16, §11).
///
/// The cross-scope precedence lattice `CE-DS ▸ CE-UP ▸ CE-CC ▸ CE-CF` is
/// **opt-in**: a key is *scope-pinned* unless its declaration at the wider scope
/// explicitly opens it. The opt-in is authored at the wider scope only — the
/// narrower scope's declaration of the same key does the shadowing, but does not
/// re-declare the permission, so the relation cannot be stated twice and
/// disagree with itself.
///
/// The value names the **narrowest** scope permitted to shadow the key. Because
/// the lattice is a total order, every scope between the declaring one and the
/// named one is permitted too — a CE-CF setting declared `device` may be
/// shadowed by CE-CC, CE-UP and CE-DS alike. A value must be **strictly
/// narrower** than the scope of the marker it is written on; that is not a const
/// `assert` (Dart does not const-evaluate an annotation) but a generation-time
/// check (`codespecs_derivation_contract.md` §6).
///
/// [none] is the fail-safe arm and the value every security or infrastructure
/// setting keeps: broadening a value's blast radius is a deliberate authored
/// act. It is nevertheless **not a default** — the same reason `requirement` on
/// `@CsAuthorize` has none: choosing a blast radius by omission is precisely the
/// failure the fail-safe rule exists to prevent.
enum CsOverridableBy {
  /// Scope-pinned: no narrower scope may shadow this key.
  none,

  /// A per-install client configuration value may shadow this key — CE-CF only,
  /// the sole scope wider than CE-CC.
  client,

  /// A per-user setting (CE-UP) may shadow this key. On a CE-CF declaration so
  /// may a client configuration value (CE-CC), the one scope that lies between.
  /// A device setting (CE-DS) may not: it is narrower than the scope named, and
  /// opening it is what [device] is for. On a CE-CC declaration nothing lies
  /// between, so `user` opens CE-UP alone.
  user,

  /// A per-user-per-device setting may shadow this key. The narrowest arm, so it
  /// opens every intervening scope as well.
  device,
}

/// A framework protocol feature: a `tom_core_server` standard protocol server
/// an application enables (`codespecs_mapping.md` §5.30).
///
/// The framework owns the protocol — its paths, wire format and conformance —
/// and asks the application only for the data behind it, through the hooks
/// [csFeatureHooks] lists per feature. The catalogue is closed for the same
/// reason every enum here is: adding a feature is a framework release, not
/// something a specification can declare in passing.
enum CsProtocolFeature {
  /// An OpenID Connect authorization server: the application issues identity
  /// and access tokens to third-party clients (OAuth 2.0 / OIDC).
  oidcAuthorizationServer,

  /// A SCIM 2.0 server: identity providers provision and deprovision the
  /// application's users and groups.
  scim2Server,

  /// A SAML 2.0 identity provider: the application's users sign in to SAML
  /// service providers (Web Browser SSO and Single Logout profiles).
  saml2IdentityProvider,

  /// A SAML 2.0 service provider: the application's users sign in through SAML
  /// identity providers, such as a tenant's own (federation).
  saml2ServiceProvider,

  /// The Shared Signals Framework (SSF 1.0 with the CAEP and RISC event
  /// types): the application transmits security events to registered
  /// receivers, receives them from a federation source's transmitter, or both;
  /// the hooks it implements decide which.
  sharedSignals,

  /// An OpenID for Verifiable Presentations (OpenID4VP) verifier: the
  /// application requests and verifies credentials a person presents from a
  /// digital identity wallet.
  openId4VpVerifier,
}

/// One hook a [CsProtocolFeature] asks the application to implement
/// (`codespecs_derivation_contract.md` §3.4.6).
///
/// A row of [csFeatureHooks]: the `@CsFeatureHook(feature, hook)` a class
/// carries is looked up here, and the entry says which `tom_core` contract the
/// class implements and whether the feature can run without it.
class CsFeatureHookSpec {
  /// The feature the hook belongs to.
  final CsProtocolFeature feature;

  /// The hook's catalogue name — the string `@CsFeatureHook` carries verbatim.
  final String hook;

  /// The `tom_core` type or member the hook implements, e.g. `TomScimStore`
  /// or `TomScimService.revoke`.
  final String contract;

  /// Whether the feature cannot run without an implementation of this hook.
  ///
  /// An optional hook has a framework default (or a feature that simply goes
  /// unused), so leaving it unimplemented is a choice, not an omission.
  final bool required;

  /// Whether `tom_core` ships [contract] today.
  ///
  /// `false` marks a contract that has been requested from `tom_core` but not
  /// delivered: its name is provisional, and a class implementing it cannot
  /// compile against the framework yet.
  final bool available;

  /// Declares the hook [hook] of [feature], implemented against [contract].
  const CsFeatureHookSpec(
    this.feature,
    this.hook, {
    required this.contract,
    required this.required,
    required this.available,
  });
}

/// Every hook of every [CsProtocolFeature] (`codespecs_derivation_contract.md`
/// §3.4.6).
///
/// Mirrors `tom_core_server`'s hook contracts. The SCIM ones exist:
/// `TomScimStore` (`lib/src/tomserver/authentication/scim_resource.dart`),
/// `TomScimIdentityDirectory` (`scim_directory.dart`) and
/// `TomScimService.revoke` (`scim_service.dart`). The OIDC ones are
/// **requested** from `tom_core` (its todo "OAuth 2.0 / OpenID Connect
/// authorization server with hooks") and do not exist yet, so their contract
/// names are provisional until `tom_core` ships them and
/// [CsFeatureHookSpec.available] records which is which. The SAML identity
/// provider's, the Shared Signals Framework's and the OpenID4VP verifier's are
/// requested from `tom_core` too (collected by the Tom UAM quest for its G3)
/// and are provisional in the same way. The SAML service provider itself ships
/// (`TomSamlFlow`, configured as data under `saml.providers`), but without hook
/// contracts: its three hooks are requested and provisional as well, and an
/// application implementing none of them runs it from configuration.
///
/// One entry per line, in one fixed form, so a text parser can read the table
/// without a Dart analyzer.
const List<CsFeatureHookSpec> csFeatureHooks = [
  // dart format off
  CsFeatureHookSpec(CsProtocolFeature.scim2Server, 'scimStore', contract: 'TomScimStore', required: true, available: true),
  CsFeatureHookSpec(CsProtocolFeature.scim2Server, 'scimIdentityDirectory', contract: 'TomScimIdentityDirectory', required: false, available: true),
  CsFeatureHookSpec(CsProtocolFeature.scim2Server, 'scimSessionRevocation', contract: 'TomScimService.revoke', required: false, available: true),
  CsFeatureHookSpec(CsProtocolFeature.oidcAuthorizationServer, 'clientRegistry', contract: 'TomOidcClientRegistry', required: true, available: false),
  CsFeatureHookSpec(CsProtocolFeature.oidcAuthorizationServer, 'subjectAuthentication', contract: 'TomOidcSubjectAuthenticator', required: true, available: false),
  CsFeatureHookSpec(CsProtocolFeature.oidcAuthorizationServer, 'claimsProvider', contract: 'TomOidcClaimsProvider', required: true, available: false),
  CsFeatureHookSpec(CsProtocolFeature.oidcAuthorizationServer, 'consentStore', contract: 'TomOidcConsentStore', required: false, available: false),
  CsFeatureHookSpec(CsProtocolFeature.oidcAuthorizationServer, 'issuerResolution', contract: 'TomOidcIssuerResolver', required: false, available: false),
  CsFeatureHookSpec(CsProtocolFeature.oidcAuthorizationServer, 'sessionStore', contract: 'TomOidcSessionStore', required: false, available: false),
  CsFeatureHookSpec(CsProtocolFeature.oidcAuthorizationServer, 'grantPolicy', contract: 'TomOidcGrantPolicy', required: false, available: false),
  CsFeatureHookSpec(CsProtocolFeature.oidcAuthorizationServer, 'serviceAccountCredentials', contract: 'TomOidcServiceAccountRegistry', required: false, available: false),
  CsFeatureHookSpec(CsProtocolFeature.oidcAuthorizationServer, 'deviceAuthorization', contract: 'TomOidcDeviceAuthorization', required: false, available: false),
  CsFeatureHookSpec(CsProtocolFeature.oidcAuthorizationServer, 'agentDelegation', contract: 'TomOidcAgentDelegation', required: false, available: false),
  CsFeatureHookSpec(CsProtocolFeature.oidcAuthorizationServer, 'signalEmission', contract: 'TomOidcSignalEmitter', required: false, available: false),
  CsFeatureHookSpec(CsProtocolFeature.oidcAuthorizationServer, 'callouts', contract: 'TomOidcCallout', required: false, available: false),
  CsFeatureHookSpec(CsProtocolFeature.oidcAuthorizationServer, 'senderConstraint', contract: 'TomOidcSenderConstraintPolicy', required: false, available: false),
  CsFeatureHookSpec(CsProtocolFeature.saml2IdentityProvider, 'serviceProviderRegistry', contract: 'TomSamlServiceProviderRegistry', required: true, available: false),
  CsFeatureHookSpec(CsProtocolFeature.saml2IdentityProvider, 'signOnDecision', contract: 'TomSamlSignOnDecider', required: true, available: false),
  CsFeatureHookSpec(CsProtocolFeature.saml2IdentityProvider, 'assertionProvider', contract: 'TomSamlAssertionProvider', required: true, available: false),
  CsFeatureHookSpec(CsProtocolFeature.saml2IdentityProvider, 'singleLogout', contract: 'TomSamlSingleLogoutHandler', required: false, available: false),
  CsFeatureHookSpec(CsProtocolFeature.saml2IdentityProvider, 'assertionAudit', contract: 'TomSamlAuditSink', required: false, available: false),
  CsFeatureHookSpec(CsProtocolFeature.saml2ServiceProvider, 'identityProviderRegistry', contract: 'TomSamlIdentityProviderRegistry', required: false, available: false),
  CsFeatureHookSpec(CsProtocolFeature.saml2ServiceProvider, 'federatedAccountResolution', contract: 'TomSamlAccountResolver', required: false, available: false),
  CsFeatureHookSpec(CsProtocolFeature.saml2ServiceProvider, 'federatedLogout', contract: 'TomSamlFederatedLogoutHandler', required: false, available: false),
  CsFeatureHookSpec(CsProtocolFeature.sharedSignals, 'signalStreamRegistry', contract: 'TomSsfStreamRegistry', required: true, available: false),
  CsFeatureHookSpec(CsProtocolFeature.sharedSignals, 'signalStreamAuthorization', contract: 'TomSsfStreamAuthorizer', required: false, available: false),
  CsFeatureHookSpec(CsProtocolFeature.sharedSignals, 'signalEventSource', contract: 'TomSsfEventSource', required: false, available: false),
  CsFeatureHookSpec(CsProtocolFeature.sharedSignals, 'signalEventHandler', contract: 'TomSsfEventHandler', required: false, available: false),
  CsFeatureHookSpec(CsProtocolFeature.openId4VpVerifier, 'presentationPolicy', contract: 'TomOpenId4VpPresentationPolicy', required: true, available: false),
  CsFeatureHookSpec(CsProtocolFeature.openId4VpVerifier, 'trustedIssuers', contract: 'TomOpenId4VpTrustedIssuers', required: false, available: false),
  CsFeatureHookSpec(CsProtocolFeature.openId4VpVerifier, 'presentationResult', contract: 'TomOpenId4VpResultHandler', required: true, available: false),
  // dart format on
];

/// The path prefixes the framework serves for each [CsProtocolFeature]
/// (`codespecs_mapping.md` §5.30).
///
/// No `@CsOperationBinding` may declare a path inside one of them: they belong
/// to the framework's protocol server, and a binding there would either shadow
/// the protocol or be shadowed by it, depending on route order.
const Map<CsProtocolFeature, List<String>> csFeatureReservedPaths = {
  CsProtocolFeature.scim2Server: ['/scim/v2'],
  CsProtocolFeature.oidcAuthorizationServer: [
    '/.well-known/openid-configuration',
    '/oauth2',
  ],
  CsProtocolFeature.saml2IdentityProvider: ['/saml2'],
  CsProtocolFeature.saml2ServiceProvider: ['/saml'],
  CsProtocolFeature.sharedSignals: ['/.well-known/ssf-configuration', '/ssf'],
  CsProtocolFeature.openId4VpVerifier: ['/openid4vp'],
};
