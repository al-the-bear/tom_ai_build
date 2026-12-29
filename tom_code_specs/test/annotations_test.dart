// The `Cs*` annotation family: a marker set AND an attribute surface.
//
// Two properties are under test, and they are asserted by different means:
//
//  1. **Placement** — that each marker is legal on the declaration shape the
//     part actually marks: a form field for CE-EL, a static const catalogue
//     member for CE-TX, a method for a CE-VA rule, an enum for a domain enum, a
//     class for CE-FM. This half is asserted by the DECLARATIONS BELOW
//     COMPILING; a bare stub class would prove the constructor exists and
//     nothing about whether it is usable where the part lives.
//  2. **Surface** — that each of the 29 attribute-bearing markers carries its
//     full `codespecs_derivation_contract.md` §5.1 argument set, and that the
//     16 note-only markers carry nothing beyond `note`. This half is asserted in
//     the test bodies, which const-construct the same full attribute sets.
//
// The note-only half is a design decision, not an omission:
// `codespecs_derivation_contract.md` §2.3's three tests make "the Dart
// declaration already says it" and "the `tom_core` substrate constructor already
// takes it" reasons NOT to add an argument. Pinning those markers at
// `{note}` is what stops a later pass from quietly adding the second,
// disagreeing source `codespecs_derivation_contract.md` §2.3 exists to prevent.
//
// A CodeSpec is an ordinary class BUILT ON a `tom_core`-family class and MARKED
// by `Cs*` annotations — never extends a `Cs*` base. `tom_code_specs` does not
// depend on `tom_core` (`codespecs_mapping.md` §9.5), so the declarations below
// stand in for their substrate with plain Dart members; the annotation surface
// is what is under test, not the substrate.

import 'package:tom_code_specs/tom_code_specs.dart';
import 'package:test/test.dart';

// ───────────────────────────── shared locus ─────────────────────────────────
// `codespecs_mapping.md` §4.2: visible to both client and server.

/// N7: the part that owns a referenceable element declares its identity exactly
/// once, as a `static const` on that part's catalogue class. Every citing
/// annotation below holds one of these consts — never a copy of its string.
class Operations {
  static const customerSave = CsOperationRef('customer.save');
  static const customerLoad = CsOperationRef('customer.load');
}

class Roles {
  static const sales = CsRoleRef('sales');
  static const salesManager = CsRoleRef('salesManager');
}

class ResourceKeys {
  static const customerIban = CsResourceKeyRef('customer.iban');
  static const costCentre = CsResourceKeyRef('employee.costCentre');
}

class Actions {
  static const saveCustomer = CsActionRef('saveCustomer');
}

/// CE-TX — the message-key catalogue. `@CsText` marks each **member**: the key
/// is the `CsMessageKey` const the member holds, so it is never an argument.
@CodeSpec('TX-CUSTOMER', source: ['XDS-COPY'])
@DocSpec([DocRef('XDS-COPY', 'Customer screen copy')])
class Messages {
  @CsText(baseCopy: 'Save customer')
  static const saveCustomerLabel = CsMessageKey('customer.save.label');

  // `role: error` constrains `category` to `errorCopy` — error copy is keyed by
  // the CE-ER error code, so the two cannot disagree
  // (`codespecs_derivation_contract.md` §6 check 10).
  @CsText(
    baseCopy: 'Customer {name} could not be saved',
    role: CsTextRole.error,
    category: CsTextCategory.errorCopy,
    note: 'keyed by CUST-409, not by a key of its own',
  )
  static const saveConflict = CsMessageKey('CUST-409');

  @CsText(
    baseCopy: 'Reference must carry the project prefix',
    role: CsTextRole.error,
    category: CsTextCategory.errorCopy,
  )
  static const badReference = CsMessageKey('validation.reference.prefix');

  @CsText(
    baseCopy: 'Discount may not exceed the total',
    role: CsTextRole.error,
    category: CsTextCategory.errorCopy,
  )
  static const discountTooHigh = CsMessageKey('validation.discount.tooHigh');

  @CsText(baseCopy: 'Order {id} has shipped', role: CsTextRole.notification)
  static const orderShipped = CsMessageKey('notification.order.shipped');

  @CsText(baseCopy: 'Nightly cleanup failed', role: CsTextRole.notification)
  static const cleanupFailed = CsMessageKey('job.cleanup.failed');
}

/// CE-ER — the error-code catalogue. `@CsError` is carried twice: plain on the
/// holder, and once per code member with that code's severity.
@CsError()
@CodeSpec('ER-CUSTOMER', source: ['IFM-ERR'])
class CustomerErrors {
  @CsError(severity: CsErrorSeverity.error, note: 'no customer with that id')
  static const notFound = CsErrorCode('CUST-404');

  @CsError(severity: CsErrorSeverity.warning)
  static const staleRead = CsErrorCode('CUST-409');

  @CsError(severity: CsErrorSeverity.fatal)
  static const storeUnavailable = CsErrorCode('CUST-500');
}

/// A domain enum — a **member marker**, authored within its owning part and
/// placed in the shared project because a shared contract type references it.
@CsEnum(note: 'cited by the customer DTO and the customer entity')
enum CustomerStatus { prospect, active, churned }

/// The aggregate root, cited by `Type` literal — entities are already Dart
/// types, so they need no ref const (`codespecs_mapping.md` §5.23).
class Customer {}

/// CE-API — the shared half: the operation catalogue and its ref consts. The
/// server half carries the **identical** operation string
/// (`codespecs_derivation_contract.md` §6 check 12).
@CsEndpoint('customer.save')
@CodeSpec('API-CUSTOMER-SAVE', source: ['IFM-OPS'])
class CustomerSaveContract {
  CustomerStatus? status;
}

// ───────────────────────────── client locus ─────────────────────────────────

/// CE-FM — the form. `@CsForm` is note-only: the bound view-model link is the
/// `TomForm<T>` generic, the id is `@CodeSpec`'s, and the submit target is
/// derived from the trigger rather than authored twice.
@CsForm(note: 'the customer master form')
@CodeSpec('UI-CUSTOMER-EDIT', source: ['XDS-CUSTFORM'])
@DocSpec([DocRef('XDS-CUSTFORM', 'Customer edit form fields')])
class CustomerEditForm {
  // CE-EL on a form member: the kind is the argument, because the declared Dart
  // type does not fix TextInput vs Choice. Label keys and grade defaults ride
  // the field's own `tom_flutter_ui` declaration.
  @CsElement(kind: CsElementKind.textInput)
  @CsValidation(rules: 'required, maxLength:80')
  String? name;

  @CsElement(kind: CsElementKind.number, note: 'net, excluding VAT')
  @CsValidation(rules: 'required, min:0')
  num? total;

  @CsElement(kind: CsElementKind.choice)
  CustomerStatus? status;

  @CsElement(kind: CsElementKind.textInput)
  @CsValidation(rules: 'required, pattern:^[A-Z]{3}-')
  String? reference;

  // CE-EL FileInput: the client half of a `codespecs_mapping.md` §5.13.1 file-reference column. Every
  // per-kind extra — accepted content kinds, size cap, presentation, upload-on-
  // pick — rides the `TomFormFileField` declaration, so the marker still carries
  // nothing but the kind. The declared type is singular because cardinality is a
  // KIND in this catalogue, not a flag (`codespecs_mapping.md` §5.18).
  @CsElement(kind: CsElementKind.fileInput, note: 'signed contract PDF')
  Object? contract;

  // CE-VA (`codespecs_mapping.md` §5.19): the two rule shapes differ by
  // SIGNATURE, not merely by scope. A field rule sees one value and nothing
  // else — which is what makes it composable into the per-field declaration
  // string. A form rule is a method on the form because it has to read
  // siblings, which that string grammar cannot express.
  @CsFieldRule(errorKey: Messages.badReference, note: 'project prefix')
  static String? validateReference(String value) => null;

  @CsFormRule(errorKey: Messages.discountTooHigh)
  String? validateDiscountAgainstTotal() => null;
}

/// CE-EL — a **standalone** element, which is a class-level target rather than a
/// form member. `@CsWidget` marks the concrete widget realising the kind.
@CsElement(kind: CsElementKind.button, note: 'primary affordance')
@CsWidget(note: 'TomPrimaryButton')
@CodeSpec('EL-SAVE-BUTTON', source: ['XDS-CUSTFORM'])
class SaveButton {}

/// CE-LO — the layout node model. The node id is the one thing the `Acl*`
/// substrate lacks and is what `codespecs_mapping.md` §5.22's delta grammar
/// addresses nodes by.
@CsLayout('customerEditRoot', note: 'two-column above 900dp')
@CodeSpec('LO-CUSTOMER-EDIT', source: ['XDS-CUSTLAYOUT'])
class CustomerEditLayout {}

/// CE-AC — one action, several triggers. Each `@CsTrigger` fills exactly the
/// slots its `kind` declares (`codespecs_derivation_contract.md` §6 check 8) —
/// the annotation-level rendering of `codespecs_mapping.md` §8.2's
/// `@OneOf`/`@Case` closed choice.
@CsAction(note: 'validates, then calls the server')
@CsTrigger(
  kind: CsTriggerKind.userGesture,
  action: Actions.saveCustomer,
  element: CsElementRef('save', form: 'customerEditForm'),
  gesture: CsGesture.tap,
)
@CsTrigger(
  kind: CsTriggerKind.inFormEvent,
  action: Actions.saveCustomer,
  form: CsFormRef('customerEditForm'),
  formEvent: CsFormEvent.fieldChange,
  formField: CsElementRef('total', form: 'customerEditForm'),
)
@CsTrigger(
  kind: CsTriggerKind.lifecycle,
  action: Actions.saveCustomer,
  scope: CsLifecycleScope.screen,
  phase: CsLifecyclePhase.leave,
  note: 'autosave on leave',
)
@CsTrigger(
  kind: CsTriggerKind.serverEvent,
  action: Actions.saveCustomer,
  channel: 'customer-events',
  eventType: 'customer.invalidated',
)
// `condition` carries no slot: its predicate over CE-ST state is real Dart — a
// closure the `TomActionTrigger` constructor takes.
@CsTrigger(kind: CsTriggerKind.condition, action: Actions.saveCustomer)
@CodeSpec('AC-SAVE-CUSTOMER', source: ['ISC-SAVECUST'])
class SaveCustomerAction {}

/// The abstract collaborator a form-3b body calls
/// (`codespecs_derivation_contract.md` §3.0.1). Not a part: no `CE-*` code and
/// no `CodeSpecPart` value. One per emitting declaration, one abstract method
/// per contributing step, and nothing else — no field, no constructor, no
/// static, no implemented member.
@CodeSpec(
  'action.CustomerActionControllerCollaborator',
  source: ['ISC-021', 'ISC-021-2', 'ISC-021-3'],
)
@CsCollaborator()
abstract class CustomerActionControllerCollaborator {
  /// The edited values are checked against the customer rules.
  Future<void> saveCustomerCheckTheEditedValues(Object context);

  /// The customer record is stored and the list is reloaded.
  Future<void> saveCustomerStoreTheRecord(Object context);
}

/// The calling declaration: its 3b body holds nothing of its own, only calls
/// through the single injected `collaborator` field — which is `late final`
/// precisely so the first attempt to run the body fails before it can dispatch.
@CodeSpec('AC-SAVE-CUSTOMER', source: ['XDS-104', 'ISC-021-2', 'ISC-021-3'])
class CustomerActionController {
  late final CustomerActionControllerCollaborator collaborator;

  /// Saves the edited customer record.
  @CsAction()
  Future<void> saveCustomer(Object context) async {
    await collaborator.saveCustomerCheckTheEditedValues(context);
    await collaborator.saveCustomerStoreTheRecord(context);
  }
}

/// CE-SC — the middle hop of `codespecs_mapping.md` §5.3's chain:
/// `@CsAction ──triggers──▶ @CsServerCall ──operation──▶ @CsEndpoint`.
@CsServerCall(Operations.customerSave, note: 'optimistic, retried once')
@CodeSpec('SC-CUSTOMER-SAVE', source: ['ISC-SAVECUST'])
class CustomerSaveCall {}

/// CE-ST — the view model. `screen` is the narrowest scope and the default, so
/// widening a view model's lifetime is a deliberate authored act.
@CsViewModel(scope: CsLifecycleScope.route, note: 'survives the detail screen')
@CodeSpec('ST-CUSTOMER-LIST', source: ['XDS-CUSTLIST'])
class CustomerListState {}

/// CE-NV — the route registry: a plain annotated constants class. Both CE-NV
/// markers are note-only; the transition kind and the edges ride
/// `TomRouteDefinition` / `TomScreenFlowEdge`'s own constructors.
@CodeSpec('NV-ROUTES', source: ['XDS-NAV'])
class RouteCatalog {
  @CsRoute()
  static const customerEdit = CsRouteRef('customer/edit');

  @CsRoute(note: 'deep-linkable')
  static const customerList = CsRouteRef('customer/list');
}

@CsScreenFlow(note: 'save success returns, error overlays')
@CodeSpec('NV-CUSTOMER-FLOW', source: ['XDS-NAV'])
class CustomerScreenFlow {}

/// CE-CL — the client-application descriptor. The kind decides which *other*
/// parts the client can carry, so it is required and never defaulted.
@CsClient('backoffice', kind: CsClientKind.flutterApp, note: 'primary client')
@CodeSpec('CL-BACKOFFICE', source: ['ATS-CLIENTS'])
class BackofficeClient {
  // CE-CC — per-machine settings of a client app, keyed by (client, machine).
  @CsClientConfig(
    'client.server.url',
    overridableBy: CsOverridableBy.none,
    envAlias: 'BACKOFFICE_SERVER_URL',
    note: 'per-install',
  )
  String serverUrl = 'https://localhost:8443';

  // CE-DS — a user-specific setting of a user-owned device, keyed by
  // (user, device) and never leaving the device.
  @CsDeviceSetting('device.lastOpenedTab', note: 'window state')
  int lastOpenedTab = 0;

  // CE-UP — keyed by the user and persisted server-side, so it follows the user
  // onto any device they sign into. Single-moded: the scope key alone decides
  // where the value lives (`codespecs_mapping.md` §11).
  @CsUserSetting(
    'user.preferredLanguage',
    overridableBy: CsOverridableBy.device,
    note: 'follows the user',
  )
  String preferredLanguage = 'de';
}

/// CE-AU — the client half of the credential/token/session flow. Note-only:
/// there is one marked declaration per enabled method, so the set of
/// declarations *is* the enabled set.
@CsAuth(note: 'password + TOTP')
@CodeSpec('AU-LOGIN', source: ['SAS-AUTH'])
class LoginFlow {}

// ───────────────────────────── server locus ─────────────────────────────────

/// CE-DB — the persistent entity. The physical table name is never derived: a
/// generator that slugified a class name could rename a table under a running
/// system.
@CsTable('customer', datasource: 'crm', schema: 'sales', note: 'partitioned')
@CodeSpec('DB-CUSTOMER', source: ['IMO-014'], requirements: ['RC-CUST-010'])
@DocSpec([DocRef('IMO-014', 'Customer entity fields and constraints')])
class CustomerEntity {
  @CsColumn(column: 'customer_id', columnType: 'bigint')
  int? id;

  @CsColumn(column: 'name', columnType: 'varchar', length: 80, note: 'indexed')
  String? name;

  // A `codespecs_mapping.md` §5.15 resource-key requirement attached to a FIELD
  // rather than an operation.
  @CsColumn(column: 'iban', length: 34, accessKey: ResourceKeys.customerIban)
  String? iban;

  // The facet's PRESENCE is the column kind: the cell holds a storage key and
  // the file lives in the blob store the facet names.
  @CsColumn(
    column: 'contract_pdf',
    fileReference: CsFileReference(
      keyPrefix: 'customer/contract',
      store: 'archive',
      cascadeDelete: false,
      defaultMediaType: 'application/octet-stream',
      acceptedMediaTypes: ['application/pdf'],
      note: 'signed original',
    ),
  )
  String? contract;

  @CsColumn()
  CustomerStatus? status;
}

/// CE-DB — the data-access surface. Note-only: entity and key type are the
/// class's generics, and each named-query intent is one form-3 method.
@CsRepository(note: 'read-through cached')
@CodeSpec('DB-CUSTOMER-REPO', source: ['IMO-014'])
class CustomerRepository {}

/// CE-SU — the service unit, bounded by its two required arguments: the owned
/// root aggregate and the context it sits in (`codespecs_mapping.md` §5.1).
@CsServiceUnit(
  rootAggregate: Customer,
  boundedContext: 'Sales',
  note: 'owns customer and contact',
)
@CodeSpec('SU-CUSTOMER', source: ['TOM-SU'])
class CustomerService {
  // CE-API server half + CE-AZ + CE-LG. `@CsAudited` carries nothing of its own
  // — the declared half rides the framework's `@TomAudited`.
  @CsEndpoint('customer.save', note: 'idempotent on customerId')
  @CsAuthorize(
    requirement: CsAuthRequirement.role,
    roles: [Roles.sales, Roles.salesManager],
    note: 'either role admits',
  )
  @CsAudited(note: 'redacts iban')
  Object? save(Object? request) =>
      throw UnsupportedError('persist via CustomerRepository.save');

  @CsEndpoint('customer.load')
  @CsAuthorize(requirement: CsAuthRequirement.authenticated)
  Object? load(Object? request) =>
      throw UnsupportedError('read via CustomerRepository.findById');

  @CsEndpoint('customer.export')
  @CsAuthorize(
    requirement: CsAuthRequirement.resourceKey,
    resourceKey: ResourceKeys.customerIban,
  )
  Object? export(Object? request) =>
      throw UnsupportedError('render via SalesByRegionReport');

  @CsEndpoint('customer.merge')
  @CsAuthorize(requirement: CsAuthRequirement.group, groups: ['crm-admins'])
  Object? merge(Object? request) => throw UnsupportedError('merge two records');

  @CsEndpoint('customer.purge')
  @CsAuthorize(
    requirement: CsAuthRequirement.entitlement,
    entitlements: ['crm.customer.*'],
  )
  Object? purge(Object? request) => throw UnsupportedError('GDPR erasure');

  @CsEndpoint('customer.approve')
  @CsAuthorize(
    requirement: CsAuthRequirement.custom,
    handler: 'approvalChainHandler',
    resourceId: 'customer',
  )
  Object? approve(Object? request) =>
      throw UnsupportedError('delegate to the approval chain');

  // The graded arm is the only requirement kind reaching all four
  // `TomAuthState` values, so it is a tree: each slot is itself a requirement.
  // An omitted slot inherits from the next-higher one, so the common case
  // authors only `full`.
  @CsEndpoint('customer.creditLimit')
  @CsAuthorize(
    requirement: CsAuthRequirement.graded,
    graded: CsGradedAccess(
      full: CsAuthorize(
        requirement: CsAuthRequirement.role,
        roles: [Roles.salesManager],
      ),
      read: CsAuthorize(
        requirement: CsAuthRequirement.role,
        roles: [Roles.sales],
      ),
      disabled: CsAuthorize(requirement: CsAuthRequirement.authenticated),
    ),
  )
  Object? creditLimit(Object? request) =>
      throw UnsupportedError('read the credit limit');
}

/// CE-CF — server configuration. Type and default are the member declaration
/// and its initialiser, so neither is an argument; precedence is fixed by
/// `codespecs_mapping.md` §5.16 for every setting.
@CodeSpec('CF-SERVER', source: ['ATS-CONFIG'])
class AppServerConfig {
  @CsServerConfig(
    'smtp.host',
    overridableBy: CsOverridableBy.none,
    envAlias: 'SMTP_HOST',
    cmdlineAlias: '--smtp-host',
  )
  String smtpHost = 'localhost';

  @CsServerConfig(
    'smtp.password',
    overridableBy: CsOverridableBy.none,
    envAlias: 'SMTP_PASSWORD',
    secret: true,
    note: 'secret-bearing: declaration authored, value never',
  )
  String smtpPassword = '';

  @CsServerConfig(
    'audit.retentionDays',
    overridableBy: CsOverridableBy.none,
    note: 'CE-LG sink setting, not CE-LG',
  )
  int auditRetentionDays = 365;
}

/// CE-MG — the migration artifact set. Datasource + schema *are* the artifact
/// directory path; the kind decides what is generated, and generating an
/// initial DDL where an iteration was meant would rewrite a live schema.
@CsMigration(
  datasource: 'crm',
  schema: 'sales',
  kind: CsMigrationKind.initialDdl,
  note: 'baseline DDL',
)
@CodeSpec('MG-CRM-INITIAL', source: ['SCHMG'])
class CrmInitialSchema {}

@CsMigration(datasource: 'crm', schema: 'sales', kind: CsMigrationKind.baseData)
@CodeSpec('MG-CRM-SEED', source: ['SCHMG'])
class CrmSeedData {}

@CsMigration(
  datasource: 'crm',
  schema: 'sales',
  kind: CsMigrationKind.iteration,
)
@CodeSpec('MG-CRM-0007', source: ['SCHMG'])
class CrmAddCreditLimit {}

/// CE-JB — background work, one per trigger kind. `@CsJob`'s head is the
/// trigger; the three schedule slots are per-kind
/// (`codespecs_derivation_contract.md` §6 check 8).
@CsJob(
  trigger: CsJobTrigger.cron,
  cron: '0 3 * * *',
  maxRetries: 2,
  backoff: Duration(minutes: 5),
  timeout: Duration(hours: 1),
  failureAlert: Messages.cleanupFailed,
  note: 'nightly reconciliation',
)
@CodeSpec('JB-NIGHTLY-CLEANUP', source: ['TOM-JOBS'])
class NightlyCleanupJob {}

/// A scheduled report run — the `codespecs_mapping.md` §5.28 case where a
/// CE-RP definition names a
/// schedule and the CE-JB job realises it. Its target report is a
/// [CsReportRef] const, so a renamed report is a compile error.
@CsJob(
  trigger: CsJobTrigger.calendar,
  calendar: 'last-day-of-month 23:00',
  targetReports: [CsReportRef('salesByRegionReport')],
)
@CodeSpec('JB-MONTH-END', source: ['TOM-JOBS'])
class MonthEndCloseJob {}

@CsJob(trigger: CsJobTrigger.event, event: 'customer.merged')
@CodeSpec('JB-REINDEX', source: ['TOM-JOBS'])
class ReindexOnMergeJob {}

/// CE-NT — the notification catalogue. The declaration is shared (the client
/// renders the preference UI against it); delivery is server-only. Body copy is
/// always a CE-TX key, never inline text.
@CodeSpec('NT-CATALOG', source: ['NM'])
class NotificationCatalog {
  @CsNotification(body: Messages.orderShipped, note: 'essential type')
  static const orderShipped = 'order.shipped';

  @CsNotificationChannel(note: 'sms, critical only')
  static const smsChannel = 'sms';
}

/// CE-RP — a report authors four independently-shaped things, so it has four
/// markers. All are note-only: `codespecs_mapping.md` §5.28's surface maps
/// onto
/// `TomReportDefinition`'s constructor and its dimension/measure members.
@CsReport(note: 'sales by region, quarterly')
@CodeSpec('RP-SALES-BY-REGION', source: ['REPENT'])
class SalesByRegionReport {
  @CsReportColumn(note: 'currency, 2dp')
  Object? revenue;

  @CsReportChart(note: 'bar, by quarter')
  Object? revenueChart;

  @CsReportParameter(note: 'date range')
  Object? period;
}

/// CE-ID — the identity **extension**. The principal core (`TomUser` /
/// `TomPrincipal`) is framework-fixed and not spec input; what an app declares
/// is the extension riding on top, member by member.
@CsIdentity(note: 'employee profile extension')
@CodeSpec('ID-EMPLOYEE', source: ['SAS-USATE'])
class EmployeeProfile {
  @CsIdentityAttribute(placement: CsIdentityAttributePlacement.public)
  String? department;

  @CsIdentityAttribute(
    placement: CsIdentityAttributePlacement.encrypted,
    accessKey: ResourceKeys.costCentre,
    systemOfRecord: 'hr',
    required: true,
    note: 'sourced nightly from HR',
  )
  String? costCentre;
}

/// CE-API — a protocol binding: the HTTP shape a third-party caller reaches
/// `customer.load` through (`codespecs_mapping.md` §5.30). Stands in for a
/// top-level const `TomOperationBinding` in the server project; the shape is
/// the const's constructor arguments, so the marker carries only the
/// operation it binds.
@CsOperationBinding(Operations.customerLoad, note: 'GET /api/v1/customers/{id}')
@CodeSpec('API-CUSTOMER-LOAD-REST', source: ['SAS-INTEG'])
const customerLoadRestBinding = _OperationBindingStandIn(
  method: 'GET',
  pathTemplate: '/api/v1/customers/{id}',
);

/// A second binding of the same operation: an operation may have several.
@CsOperationBinding(Operations.customerLoad)
const customerLoadLegacyBinding = _OperationBindingStandIn(
  method: 'GET',
  pathTemplate: '/legacy/customer/{id}',
);

class _OperationBindingStandIn {
  final String method;
  final String pathTemplate;

  const _OperationBindingStandIn({
    required this.method,
    required this.pathTemplate,
  });
}

/// CE-SU — the class implementing a protocol-feature hook IS the CodeSpec
/// (`codespecs_mapping.md` §5.30). Stands in for an implementation of
/// `TomScimStore`; its body is form 3b, calling the app's own operations.
@CsFeatureHook(
  CsProtocolFeature.scim2Server,
  'scimStore',
  note: 'users only, no groups',
)
@CodeSpec('SU-SCIM-STORE', source: ['SAS-PROV'])
class CustomerScimStore {
  Object? createUser(Object? resource) =>
      throw UnsupportedError('provision via Operations.customerSave');
}

void main() {
  group('id/trace annotations', () {
    test('CodeSpec carries id, source, requirements', () {
      const spec = CodeSpec(
        'DB-CUSTOMER',
        source: ['IMO-014'],
        requirements: ['RC-CUST-010'],
      );
      expect(spec.id, 'DB-CUSTOMER');
      expect(spec.source, ['IMO-014']);
      expect(spec.requirements, ['RC-CUST-010']);
    });

    test('CodeSpec source/requirements default to empty lists', () {
      const spec = CodeSpec('X');
      expect(spec.source, isEmpty);
      expect(spec.requirements, isEmpty);
    });

    test('DocSpec holds DocRef back-trace tuples', () {
      const doc = DocSpec([DocRef('IMO-014', 'entity fields')]);
      expect(doc.refs.single.sectionId, 'IMO-014');
      expect(doc.refs.single.description, 'entity fields');
    });
  });

  // ── csrb4: the 26 attribute-bearing markers ───────────────────────────────
  //
  // One test per marker, constructing its FULL surface. Together with the
  // declarations above — which are the placement half of the assertion — this
  // is the exit criterion: every marker whose
  // `codespecs_derivation_contract.md` §5 surface specifies attributes takes
  // them as constructor parameters.

  group('csrb4: client/UI attribute surfaces', () {
    test('CsElement carries the required semantic kind', () {
      // Required with no default: the kind selects both the per-kind attribute
      // set and the default widget, and no kind is a sensible default. Every
      // per-kind extra maps onto a named `tom_flutter_ui` widget property, so it
      // rides `@CsWidget`, never this marker.
      const element = CsElement(
        kind: CsElementKind.multiChoice,
        note: 'tag picker',
      );
      expect(element.kind, CsElementKind.multiChoice);
      expect(element.note, 'tag picker');
    });

    test('the semantic-kind catalogue is closed at eleven kinds', () {
      // The catalogue is CLOSED: a new semantic kind is a catalogue edit,
      // reviewed as such, not a free-form attribute a specification can invent.
      // Pinning the membership here is what makes that reviewable — an arm added
      // without the `codespecs_mapping.md` §5.18 entry and its widget mapping fails this test rather
      // than shipping as an unrealisable kind.
      expect(CsElementKind.values, hasLength(11));

      // The split is load-bearing: form members are declared inside a `@CsForm`
      // and carry a value; standalone kinds are class-level declarations.
      const formMembers = <CsElementKind>[
        CsElementKind.textInput,
        CsElementKind.number,
        CsElementKind.toggle,
        CsElementKind.dateInput,
        CsElementKind.choice,
        CsElementKind.multiChoice,
        CsElementKind.fileInput,
      ];
      const standalone = <CsElementKind>[
        CsElementKind.label,
        CsElementKind.button,
        CsElementKind.menuEntry,
        CsElementKind.formHost,
      ];
      expect({...formMembers, ...standalone}, CsElementKind.values.toSet());
    });

    test('CsElement marks a file input with the kind alone', () {
      // FileInput is the element that produces and presents a file reference —
      // the client counterpart of a `codespecs_mapping.md` §5.13.1 CE-DB column. Its four extras all
      // ride the `TomFormFileField` declaration, so the marker's surface is
      // unchanged: no new annotation, one catalogue value (csrb8).
      const element = CsElement(
        kind: CsElementKind.fileInput,
        note: 'signed contract PDF',
      );
      expect(element.kind, CsElementKind.fileInput);
      expect(element.note, 'signed contract PDF');
    });

    test('CsLayout takes the node id as its first positional', () {
      const layout = CsLayout('customerEditRoot', note: 'two-column');
      expect(layout.nodeId, 'customerEditRoot');
      expect(layout.note, 'two-column');
    });

    test('CsText carries copy, role and category', () {
      const text = CsText(
        baseCopy: 'Customer {name} could not be saved',
        role: CsTextRole.error,
        category: CsTextCategory.errorCopy,
        note: 'keyed by CUST-409',
      );
      expect(text.baseCopy, 'Customer {name} could not be saved');
      expect(text.role, CsTextRole.error);
      expect(text.category, CsTextCategory.errorCopy);
      expect(text.note, 'keyed by CUST-409');
    });

    test('CsText defaults to generic UI copy', () {
      // The unmarked case is ordinary interface copy, so only the specialised
      // roles are authored.
      const text = CsText(baseCopy: 'Save customer');
      expect(text.role, CsTextRole.generic);
      expect(text.category, CsTextCategory.uiCopy);
    });

    // The one place a declaration string beats typed arguments: the rule set is
    // a composition of variable arity, which a fixed parameter list cannot
    // express, and the `codespecs_mapping.md` §5.19 grammar is specified and parsed rather than
    // free-form.
    test(
      'CsValidation carries the codespecs_mapping.md §5.19 rule declaration string',
      () {
        const validation = CsValidation(
          rules: 'required, minLength:8, pattern:^[A-Z]',
          note: 'password policy',
        );
        expect(validation.rules, 'required, minLength:8, pattern:^[A-Z]');
        expect(validation.note, 'password policy');
      },
    );

    // `codespecs_derivation_contract.md` §5.1 specifies `rules` as an optional POSITIONAL argument, but Dart
    // forbids one signature carrying both optional-positional and named
    // parameters, and every marker keeps a named `note`. Named it is.
    test('CsValidation.rules is empty on a shared rule-library holder', () {
      expect(const CsValidation().rules, isEmpty);
    });

    test('the two CE-VA rule markers require an error key', () {
      // A rule that can fail without saying why is not authored, it is
      // unfinished — so neither key has a default.
      const fieldRule = CsFieldRule(
        errorKey: Messages.badReference,
        note: 'project prefix',
      );
      const formRule = CsFormRule(errorKey: Messages.discountTooHigh);
      expect(fieldRule.errorKey, Messages.badReference);
      expect(fieldRule.note, 'project prefix');
      expect(formRule.errorKey, Messages.discountTooHigh);
    });

    test('CsServerCall takes the operation ref as its first positional', () {
      const call = CsServerCall(Operations.customerSave, note: 'optimistic');
      expect(call.operation, Operations.customerSave);
      expect(call.operation.id, 'customer.save');
      expect(call.note, 'optimistic');
    });

    test('CsViewModel defaults to the narrowest lifecycle scope', () {
      expect(const CsViewModel().scope, CsLifecycleScope.screen);
      const viewModel = CsViewModel(
        scope: CsLifecycleScope.app,
        note: 'session-wide',
      );
      expect(viewModel.scope, CsLifecycleScope.app);
      expect(viewModel.note, 'session-wide');
    });
  });

  group('csrb4: CE-AC trigger per-kind slots', () {
    test('CsTriggerKind is the closed codespecs_mapping.md §5.20 five', () {
      expect(CsTriggerKind.values, [
        CsTriggerKind.userGesture,
        CsTriggerKind.inFormEvent,
        CsTriggerKind.lifecycle,
        CsTriggerKind.serverEvent,
        CsTriggerKind.condition,
      ]);
    });

    // `kind` selects which per-kind attribute set the trigger carries, so no arm
    // can be a default; `action` is required because a trigger with no target is
    // not a trigger.
    test('the common head is kind + action', () {
      const trigger = CsTrigger(
        kind: CsTriggerKind.condition,
        action: Actions.saveCustomer,
      );
      expect(trigger.kind, CsTriggerKind.condition);
      expect(trigger.action, Actions.saveCustomer);
      // `condition` fills no slot: its predicate over CE-ST state is real Dart.
      expect(trigger.element, isNull);
      expect(trigger.form, isNull);
      expect(trigger.scope, isNull);
      expect(trigger.channel, isNull);
    });

    test('userGesture fills element + gesture', () {
      const trigger = CsTrigger(
        kind: CsTriggerKind.userGesture,
        action: Actions.saveCustomer,
        element: CsElementRef('save', form: 'customerEditForm'),
        gesture: CsGesture.longPress,
      );
      expect(trigger.element?.path, 'customerEditForm.save');
      expect(trigger.gesture, CsGesture.longPress);
    });

    test('inFormEvent fills form + formEvent + formField', () {
      const trigger = CsTrigger(
        kind: CsTriggerKind.inFormEvent,
        action: Actions.saveCustomer,
        form: CsFormRef('customerEditForm'),
        formEvent: CsFormEvent.fieldChange,
        formField: CsElementRef('total', form: 'customerEditForm'),
      );
      expect(trigger.form?.id, 'customerEditForm');
      expect(trigger.formEvent, CsFormEvent.fieldChange);
      expect(trigger.formField?.path, 'customerEditForm.total');
    });

    test('lifecycle fills scope + phase', () {
      const trigger = CsTrigger(
        kind: CsTriggerKind.lifecycle,
        action: Actions.saveCustomer,
        scope: CsLifecycleScope.route,
        phase: CsLifecyclePhase.dispose,
      );
      expect(trigger.scope, CsLifecycleScope.route);
      expect(trigger.phase, CsLifecyclePhase.dispose);
    });

    // Channel names are open, deployment-declared values (`codespecs_mapping.md` §5.23), so there is no
    // Dart declaration to resolve a ref against.
    test('serverEvent fills channel + eventType, both strings', () {
      const trigger = CsTrigger(
        kind: CsTriggerKind.serverEvent,
        action: Actions.saveCustomer,
        channel: 'customer-events',
        eventType: 'customer.invalidated',
      );
      expect(trigger.channel, 'customer-events');
      expect(trigger.eventType, 'customer.invalidated');
    });
  });

  group('csrb4: server attribute surfaces', () {
    // A plain String and not a CsOperationRef, because this marker is what
    // DECLARES the operation; the ref const is what everything else cites.
    test('CsEndpoint takes the operation name as its first positional', () {
      const endpoint = CsEndpoint('customer.save', note: 'idempotent');
      expect(endpoint.operation, 'customer.save');
      expect(endpoint.note, 'idempotent');
    });

    test('CsOperationBinding cites the operation as a typed ref', () {
      const binding = CsOperationBinding(
        Operations.customerLoad,
        note: 'REST read',
      );
      expect(identical(binding.operation, Operations.customerLoad), isTrue);
      expect(binding.operation.id, 'customer.load');
      expect(binding.note, 'REST read');
      expect(const CsOperationBinding(Operations.customerSave).note, isNull);
    });

    test('an operation may carry several bindings', () {
      expect(customerLoadRestBinding.pathTemplate, '/api/v1/customers/{id}');
      expect(customerLoadLegacyBinding.pathTemplate, '/legacy/customer/{id}');
    });

    test('CsFeatureHook takes the feature and the catalogue hook name', () {
      const hook = CsFeatureHook(
        CsProtocolFeature.scim2Server,
        'scimStore',
        note: 'users only',
      );
      expect(hook.feature, CsProtocolFeature.scim2Server);
      expect(hook.hook, 'scimStore');
      expect(hook.note, 'users only');
      expect(
        const CsFeatureHook(
          CsProtocolFeature.oidcAuthorizationServer,
          'claimsProvider',
        ).note,
        isNull,
      );
      expect(CustomerScimStore(), isA<CustomerScimStore>());
    });

    test(
      'CsServiceUnit requires both halves of the codespecs_mapping.md §5.1 boundary',
      () {
        const unit = CsServiceUnit(
          rootAggregate: Customer,
          boundedContext: 'Sales',
          note: 'owns customer and contact',
        );
        expect(unit.rootAggregate, Customer);
        expect(unit.boundedContext, 'Sales');
        expect(unit.note, 'owns customer and contact');
      },
    );

    test('CsTable takes the physical table name plus its placement', () {
      const table = CsTable(
        'customer',
        datasource: 'crm',
        schema: 'sales',
        note: 'partitioned',
      );
      expect(table.table, 'customer');
      expect(table.datasource, 'crm');
      expect(table.schema, 'sales');
    });

    test('CsTable placement defaults to the deployment default', () {
      const table = CsTable('customer');
      expect(table.datasource, isNull);
      expect(table.schema, isNull);
      expect(table.tenancy, isNull);
      expect(table.tenantField, isNull);
    });

    test('CsTable places a table in a multi-tenant solution', () {
      const tenant = CsTable(
        'mom_order',
        datasource: 'main',
        tenancy: CsTableTenancy.tenant,
        tenantField: 'tenantId',
      );
      expect(tenant.tenancy, CsTableTenancy.tenant);
      expect(tenant.tenantField, 'tenantId');
      const system = CsTable('mom_tenant', tenancy: CsTableTenancy.system);
      expect(system.tenantField, isNull);
      // ← the SOM's EntityTenancy, constant-for-constant.
      expect(CsTableTenancy.values.map((t) => t.name), ['system', 'tenant']);
    });

    test('CsColumn expresses what the Dart type cannot', () {
      const column = CsColumn(
        column: 'iban',
        columnType: 'varchar',
        length: 34,
        accessKey: ResourceKeys.customerIban,
        note: 'field-level guarded',
      );
      expect(column.column, 'iban');
      expect(column.columnType, 'varchar');
      expect(column.length, 34);
      expect(column.accessKey, ResourceKeys.customerIban);
    });

    // Null means "the same as the member name" / "the datasource's default
    // mapping" — the common case, so a column name is authored only where
    // storage and domain names genuinely differ.
    test('CsColumn defaults every argument to the derived value', () {
      const column = CsColumn();
      expect(column.column, isNull);
      expect(column.columnType, isNull);
      expect(column.length, isNull);
      expect(column.accessKey, isNull);
      expect(column.fileReference, isNull);
      // An unauthored DAATT-SECU subform is null on both facts — never a
      // defaulted `public`/`false` claim about a column nobody classified.
      expect(column.sensitivityLevel, isNull);
      expect(column.isPii, isNull);
    });

    test('CsColumn carries the DAATT-SECU sensitivity classification', () {
      const column = CsColumn(
        column: 'iban',
        sensitivityLevel: CsSensitivityLevel.confidential,
        isPii: true,
      );
      expect(column.sensitivityLevel, CsSensitivityLevel.confidential);
      expect(column.isPii, isTrue);
    });

    test('CsSensitivityLevel mirrors DAATT-SECU constant-for-constant', () {
      expect(CsSensitivityLevel.values, hasLength(6));
      expect(CsSensitivityLevel.values, [
        CsSensitivityLevel.public,
        CsSensitivityLevel.internal,
        CsSensitivityLevel.confidential,
        CsSensitivityLevel.restricted,
        CsSensitivityLevel.pii,
        CsSensitivityLevel.phi,
      ]);
    });

    test('CsServerConfig carries the key, both aliases and the secret mark', () {
      const config = CsServerConfig(
        'smtp.host',
        overridableBy: CsOverridableBy.none,
        envAlias: 'SMTP_HOST',
        cmdlineAlias: '--smtp-host',
        note: 'per-deployment',
      );
      expect(config.key, 'smtp.host');
      expect(config.envAlias, 'SMTP_HOST');
      expect(config.cmdlineAlias, '--smtp-host');

      // `secret` defaults to false because "not a secret" is the safe arm: a
      // setting wrongly marked secret is merely stripped, one wrongly left
      // unmarked ships its value. `overridableBy` gets no default for the
      // mirror-image reason — there is no safe arm to fall back to that is not
      // also a silent decision about the value's blast radius.
      expect(config.secret, isFalse);
      const secretConfig = CsServerConfig(
        'smtp.password',
        overridableBy: CsOverridableBy.none,
        secret: true,
      );
      expect(secretConfig.secret, isTrue);
    });

    test('CsMigration requires datasource, schema and artifact kind', () {
      const migration = CsMigration(
        datasource: 'crm',
        schema: 'sales',
        kind: CsMigrationKind.iteration,
        note: 'adds credit_limit',
      );
      expect(migration.datasource, 'crm');
      expect(migration.schema, 'sales');
      expect(migration.kind, CsMigrationKind.iteration);
    });

    test('CsMigrationKind is the closed codespecs_mapping.md §5.27 three', () {
      expect(CsMigrationKind.values, [
        CsMigrationKind.initialDdl,
        CsMigrationKind.baseData,
        CsMigrationKind.iteration,
      ]);
    });

    test('CsNotification requires a message key, never inline text', () {
      const notification = CsNotification(
        body: Messages.orderShipped,
        note: 'essential type',
      );
      expect(notification.body, Messages.orderShipped);
      expect(notification.body.id, 'notification.order.shipped');
    });
  });

  group('csrb4: CE-JB trigger per-kind slots', () {
    test('CsJob defaults to no retries and the substrate policy', () {
      const job = CsJob(trigger: CsJobTrigger.event, event: 'customer.merged');
      expect(job.trigger, CsJobTrigger.event);
      expect(job.event, 'customer.merged');
      expect(job.maxRetries, 0);
      expect(job.backoff, isNull);
      expect(job.timeout, isNull);
      expect(job.failureAlert, isNull);
      expect(job.cron, isNull);
      expect(job.calendar, isNull);
    });

    test('the cron arm carries the full policy surface', () {
      const job = CsJob(
        trigger: CsJobTrigger.cron,
        cron: '0 3 * * *',
        maxRetries: 2,
        backoff: Duration(minutes: 5),
        timeout: Duration(hours: 1),
        failureAlert: Messages.cleanupFailed,
        note: 'nightly reconciliation',
      );
      expect(job.cron, '0 3 * * *');
      expect(job.maxRetries, 2);
      expect(job.backoff, const Duration(minutes: 5));
      expect(job.timeout, const Duration(hours: 1));
      expect(job.failureAlert, Messages.cleanupFailed);
    });

    test('the interval arm carries a Duration period and an anchor', () {
      const job = CsJob(
        trigger: CsJobTrigger.interval,
        interval: Duration(minutes: 90),
        intervalAnchor: '2026-01-01T00:30:00Z',
      );
      expect(job.interval, const Duration(minutes: 90));
      expect(job.intervalAnchor, '2026-01-01T00:30:00Z');
      expect(job.cron, isNull);
      expect(job.calendar, isNull);
      expect(job.event, isNull);
    });

    test('the calendar arm fills only its own slot', () {
      const job = CsJob(
        trigger: CsJobTrigger.calendar,
        calendar: 'last-day-of-month 23:00',
      );
      expect(job.calendar, 'last-day-of-month 23:00');
      expect(job.cron, isNull);
      expect(job.event, isNull);
    });
  });

  group('csrc1: CE-JB target references are typed', () {
    // codespecs_mapping.md §5.29 scope part 3: a job's CE-RP targets are
    // CsReportRef consts. They live on the annotation because `codespecs_mapping.md` §5.23 places the
    // Cs*Ref family in the annotation PARAMETER vocabulary — the same place
    // failureAlert's CsMessageKey already sits. The CE-DB half rides
    // TomJobDeclaration as Type literals; entities get no ref const by design.
    test('report targets are CsReportRef consts on the annotation', () {
      const job = CsJob(
        trigger: CsJobTrigger.cron,
        cron: '0 4 1 * *',
        targetReports: [
          CsReportRef('monthlyRevenue'),
          CsReportRef('agedDebtors'),
        ],
      );
      expect(job.targetReports, isA<List<CsReportRef>>());
      expect(job.targetReports.map((r) => r.id), [
        'monthlyRevenue',
        'agedDebtors',
      ]);
    });

    // Most jobs produce no report, so the empty set must be the default rather
    // than something every declaration has to state.
    test('a job that produces no report says nothing', () {
      const job = CsJob(trigger: CsJobTrigger.event, event: 'customer.merged');
      expect(job.targetReports, isEmpty);
    });
  });

  group('csrb4: CE-AZ requirement kinds', () {
    // No arm is a default: defaulting an authorization requirement is the exact
    // failure `codespecs_mapping.md` §5.16's fail-safe rule exists to prevent.
    test('CsAuthRequirement folds six payload kinds and four presets', () {
      expect(CsAuthRequirement.values, hasLength(10));
      expect(CsAuthRequirement.values.take(6), [
        CsAuthRequirement.role,
        CsAuthRequirement.group,
        CsAuthRequirement.entitlement,
        CsAuthRequirement.resourceKey,
        CsAuthRequirement.custom,
        CsAuthRequirement.graded,
      ], reason: 'the payload-bearing kinds precede the presets');
    });

    test('a preset fills no slot at all', () {
      const authorize = CsAuthorize(
        requirement: CsAuthRequirement.authenticated,
      );
      expect(authorize.roles, isEmpty);
      expect(authorize.groups, isEmpty);
      expect(authorize.entitlements, isEmpty);
      expect(authorize.resourceKey, isNull);
      expect(authorize.handler, isNull);
      expect(authorize.graded, isNull);
    });

    // Roles are typed refs; groups and entitlements are strings because they
    // reference runtime principal data, not Dart declarations (`codespecs_mapping.md` §5.23).
    test('role, group and entitlement fill their own list', () {
      const byRole = CsAuthorize(
        requirement: CsAuthRequirement.role,
        roles: [Roles.sales, Roles.salesManager],
      );
      const byGroup = CsAuthorize(
        requirement: CsAuthRequirement.group,
        groups: ['crm-admins'],
      );
      const byEntitlement = CsAuthorize(
        requirement: CsAuthRequirement.entitlement,
        entitlements: ['crm.customer.*'],
      );
      expect(byRole.roles.map((r) => r.id), ['sales', 'salesManager']);
      expect(byGroup.groups, ['crm-admins']);
      expect(byEntitlement.entitlements, ['crm.customer.*']);
    });

    test('resourceKey and custom fill their own slots', () {
      const byKey = CsAuthorize(
        requirement: CsAuthRequirement.resourceKey,
        resourceKey: ResourceKeys.customerIban,
      );
      const byHandler = CsAuthorize(
        requirement: CsAuthRequirement.custom,
        handler: 'approvalChainHandler',
        resourceId: 'customer',
      );
      expect(byKey.resourceKey, ResourceKeys.customerIban);
      expect(byHandler.handler, 'approvalChainHandler');
      expect(byHandler.resourceId, 'customer');
    });

    // The slots hold a whole CsAuthorize because `codespecs_mapping.md` §5.15 defines them as
    // recursion into the other requirement kinds. Reusing the annotation type
    // rather than declaring a parallel "requirement" value class is what keeps
    // the two from drifting.
    test('graded is a three-slot tree of requirements', () {
      const graded = CsAuthorize(
        requirement: CsAuthRequirement.graded,
        graded: CsGradedAccess(
          full: CsAuthorize(
            requirement: CsAuthRequirement.role,
            roles: [Roles.salesManager],
          ),
          read: CsAuthorize(
            requirement: CsAuthRequirement.role,
            roles: [Roles.sales],
          ),
          disabled: CsAuthorize(requirement: CsAuthRequirement.authenticated),
        ),
      );
      expect(graded.graded?.full?.roles.single, Roles.salesManager);
      expect(graded.graded?.read?.roles.single, Roles.sales);
      expect(
        graded.graded?.disabled?.requirement,
        CsAuthRequirement.authenticated,
      );
    });

    // The four states and the monotonic defaults `read ⇐ full`, `disabled ⇐
    // read` are DERIVED, which is why the slots are nullable with no defaults:
    // an omitted slot inherits from the next-higher one, so the common case
    // authors only `full`.
    test('an omitted graded slot is absent, not defaulted', () {
      const graded = CsGradedAccess(
        full: CsAuthorize(
          requirement: CsAuthRequirement.role,
          roles: [Roles.salesManager],
        ),
      );
      expect(graded.read, isNull);
      expect(graded.disabled, isNull);
    });
  });

  group('csrb4: shared attribute surfaces', () {
    test('CsError carries the severity, defaulting to error', () {
      expect(const CsError().severity, CsErrorSeverity.error);
      const fatal = CsError(
        severity: CsErrorSeverity.fatal,
        note: 'store unreachable',
      );
      expect(fatal.severity, CsErrorSeverity.fatal);
      expect(fatal.note, 'store unreachable');
    });

    test('CsErrorSeverity is a closed four-value catalogue in rising order', () {
      // It mirrored the kernel's TomErrorSeverity until the result module was
      // removed as application domain (codespecs_mapping.md §7); it is now the
      // authority for CE-ER severity, so this is the only place the catalogue
      // and its order are pinned.
      expect(CsErrorSeverity.values, [
        CsErrorSeverity.info,
        CsErrorSeverity.warning,
        CsErrorSeverity.error,
        CsErrorSeverity.fatal,
      ]);
    });
  });

  group('csrb4: client/config/settings/identity attribute surfaces', () {
    test('CsClient carries the client id and its required kind', () {
      const client = CsClient(
        'backoffice',
        kind: CsClientKind.flutterApp,
        note: 'primary client',
      );
      expect(client.clientId, 'backoffice');
      expect(client.kind, CsClientKind.flutterApp);
      expect(client.note, 'primary client');
    });

    // A client app is launched by its platform, not by a command line the
    // specification controls — hence no cmdline alias on CE-CC.
    test('CsClientConfig carries the key and its env alias only', () {
      const config = CsClientConfig(
        'client.server.url',
        overridableBy: CsOverridableBy.none,
        envAlias: 'BACKOFFICE_SERVER_URL',
      );
      expect(config.key, 'client.server.url');
      expect(config.envAlias, 'BACKOFFICE_SERVER_URL');
    });

    // `codespecs_mapping.md` §11: the scope key alone decides where a value lives, so the four settings
    // markers are distinguished by WHICH MARKER IS USED, never by a mode
    // argument on one of them.
    // The lattice bottoms out at CE-DS, and that is visible in the type
    // system rather than only in prose: `CsDeviceSetting` has no
    // `overridableBy` slot to fill, so "a device setting may be shadowed by
    // something narrower" is unsayable rather than merely wrong.
    test('the overridability opt-in is authored only at the wider scope', () {
      expect(CsOverridableBy.values, hasLength(4));
      expect(CsOverridableBy.values, [
        CsOverridableBy.none,
        CsOverridableBy.client,
        CsOverridableBy.user,
        CsOverridableBy.device,
      ]);

      // Each scope may only open itself to scopes NARROWER than itself, which
      // is why the three markers that carry the slot carry different reachable
      // subsets of the same catalogue: CE-CF may name any of the three below
      // it, CE-UP only the one below it.
      const serverPinned = CsServerConfig(
        'server.isolateCount',
        overridableBy: CsOverridableBy.none,
      );
      const serverOpen = CsServerConfig(
        'ui.pageSize',
        overridableBy: CsOverridableBy.user,
      );
      const clientOpen = CsClientConfig(
        'ui.density',
        overridableBy: CsOverridableBy.device,
      );
      const userOpen = CsUserSetting(
        'ui.theme',
        overridableBy: CsOverridableBy.device,
      );
      expect(serverPinned.overridableBy, CsOverridableBy.none);
      expect(serverOpen.overridableBy, CsOverridableBy.user);
      expect(clientOpen.overridableBy, CsOverridableBy.device);
      expect(userOpen.overridableBy, CsOverridableBy.device);
    });

    test('CsUserSetting and CsDeviceSetting carry no persistence mode', () {
      const userSetting = CsUserSetting(
        'user.preferredLanguage',
        overridableBy: CsOverridableBy.device,
        note: 'follows the user',
      );
      const deviceSetting = CsDeviceSetting(
        'device.lastOpenedTab',
        note: 'window state',
      );
      expect(userSetting.key, 'user.preferredLanguage');
      expect(deviceSetting.key, 'device.lastOpenedTab');
    });

    // `codespecs_mapping.md` §5.16's fail-safe rule: broadening a value's blast radius must be a
    // deliberate authored act, so neither placement arm is a default.
    test('CsIdentityAttribute requires an explicit placement', () {
      expect(
        const CsIdentityAttribute(
          placement: CsIdentityAttributePlacement.public,
        ).placement,
        CsIdentityAttributePlacement.public,
      );
      expect(
        const CsIdentityAttribute(
          placement: CsIdentityAttributePlacement.encrypted,
        ).placement,
        CsIdentityAttributePlacement.encrypted,
      );
    });

    test(
      'CsIdentityAttribute carries the full codespecs_mapping.md §5.24 surface',
      () {
        const attribute = CsIdentityAttribute(
          placement: CsIdentityAttributePlacement.encrypted,
          accessKey: ResourceKeys.costCentre,
          systemOfRecord: 'hr',
          required: true,
          note: 'sourced nightly',
        );
        expect(attribute.placement, CsIdentityAttributePlacement.encrypted);
        expect(attribute.accessKey, ResourceKeys.costCentre);
        expect(attribute.systemOfRecord, 'hr');
        expect(attribute.required, isTrue);
      },
    );

    // An identity extension is additive, so demanding an attribute is the
    // deliberate act; `null` systemOfRecord means this application owns it.
    test('an identity attribute is optional and app-owned by default', () {
      const attribute = CsIdentityAttribute(
        placement: CsIdentityAttributePlacement.public,
      );
      expect(attribute.required, isFalse);
      expect(attribute.systemOfRecord, isNull);
      expect(attribute.accessKey, isNull);
    });

    test(
      'CsIdentityAttributePlacement is the closed public|encrypted pair',
      () {
        expect(CsIdentityAttributePlacement.values, [
          CsIdentityAttributePlacement.public,
          CsIdentityAttributePlacement.encrypted,
        ]);
      },
    );
  });

  // ── csrb4: the 16 note-only markers ───────────────────────────────────────

  group('csrb4: the note-only markers carry nothing beyond note', () {
    // Pinning these is as load-bearing as pinning the 26: each is note-only
    // because `codespecs_derivation_contract.md` §2.3's tests found an existing carrier — the declaration name, a
    // generic, or the `tom_core` substrate constructor — and adding an argument
    // later would create the second, disagreeing source those tests prevent.
    test('client/UI: CsWidget, CsForm, CsAction, CsRoute, CsScreenFlow', () {
      expect(const CsWidget(note: 'TomPrimaryButton').note, 'TomPrimaryButton');
      expect(const CsForm().note, isNull);
      expect(const CsAction(note: 'validates first').note, 'validates first');
      expect(const CsRoute().note, isNull);
      expect(const CsScreenFlow(note: 'popup overlay').note, 'popup overlay');
    });

    test('server: CsRepository, CsAudited, CsNotificationChannel', () {
      expect(const CsRepository(note: 'read-through').note, 'read-through');
      expect(const CsAudited(note: 'redacts iban').note, 'redacts iban');
      expect(const CsNotificationChannel().note, isNull);
    });

    test('server: the four CE-RP markers', () {
      expect(const CsReport(note: 'sales by region').note, 'sales by region');
      expect(const CsReportColumn(note: 'currency, 2dp').note, 'currency, 2dp');
      expect(const CsReportChart().note, isNull);
      expect(const CsReportParameter(note: 'date range').note, 'date range');
    });

    test('shared: CsEnum', () {
      expect(
        const CsEnum(note: 'shared contract type').note,
        'shared contract type',
      );
    });

    test('identity/auth: CsIdentity, CsAuth', () {
      expect(const CsIdentity().note, isNull);
      expect(const CsAuth(note: 'password + TOTP').note, 'password + TOTP');
    });

    test('not a part: CsCollaborator', () {
      // The strongest note-only case in the family: the method set *is* the
      // declaration (`codespecs_derivation_contract.md` §2.3 test a), and there is no substrate for test b to
      // reach — `@CsEnum` is the only other marker built on nothing.
      expect(const CsCollaborator(note: 'Phase-6 seam').note, 'Phase-6 seam');
      expect(const CsCollaborator().note, isNull);
    });

    test('not a part: CsCompletion, a rule of the register and its value', () {
      // The record of an authored completion (`codespecs_derivation_contract.md`
      // §2.10): the rule is the first positional, fact and value are required,
      // so a completion cannot be written without saying what it completed.
      const c = CsCompletion('AC-1', fact: 'datasource', value: 'main');
      expect(c.rule, 'AC-1');
      expect(c.fact, 'datasource');
      expect(c.value, 'main');
      expect(c.note, isNull);
      expect(
        const CsCompletion(
          'AC-1',
          fact: 'datasource',
          value: 'main',
          note: 'no migration target',
        ).note,
        'no migration target',
      );
    });
  });

  group('protocol features: the hook catalogue and reserved paths', () {
    Set<String> hooks(CsProtocolFeature feature, {bool? required}) => {
      for (final spec in csFeatureHooks)
        if (spec.feature == feature &&
            (required == null || spec.required == required))
          spec.hook,
    };

    test('CsProtocolFeature is the closed six', () {
      expect(CsProtocolFeature.values, [
        CsProtocolFeature.oidcAuthorizationServer,
        CsProtocolFeature.scim2Server,
        CsProtocolFeature.saml2IdentityProvider,
        CsProtocolFeature.saml2ServiceProvider,
        CsProtocolFeature.sharedSignals,
        CsProtocolFeature.openId4VpVerifier,
      ]);
    });

    test('the SCIM 2.0 server requires the store alone', () {
      expect(hooks(CsProtocolFeature.scim2Server, required: true), {
        'scimStore',
      });
      expect(hooks(CsProtocolFeature.scim2Server, required: false), {
        'scimIdentityDirectory',
        'scimSessionRevocation',
      });
    });

    test('the OIDC authorization server requires three hooks', () {
      expect(hooks(CsProtocolFeature.oidcAuthorizationServer, required: true), {
        'clientRegistry',
        'subjectAuthentication',
        'claimsProvider',
      });
      // The nine further areas are optional: each has a framework default
      // or switches a part of the server off when it is left out.
      expect(
        hooks(CsProtocolFeature.oidcAuthorizationServer, required: false),
        {
          'consentStore',
          'issuerResolution',
          'sessionStore',
          'grantPolicy',
          'serviceAccountCredentials',
          'deviceAuthorization',
          'agentDelegation',
          'signalEmission',
          'callouts',
          'senderConstraint',
        },
      );
    });

    test('the SAML 2.0 identity provider requires three hooks', () {
      expect(hooks(CsProtocolFeature.saml2IdentityProvider, required: true), {
        'serviceProviderRegistry',
        'signOnDecision',
        'assertionProvider',
      });
      expect(hooks(CsProtocolFeature.saml2IdentityProvider, required: false), {
        'singleLogout',
        'assertionAudit',
      });
      expect(csFeatureReservedPaths[CsProtocolFeature.saml2IdentityProvider], [
        '/saml2',
      ]);
    });

    test('the SAML 2.0 service provider runs from configuration alone', () {
      // tom_core ships the service provider configured as data; its hooks
      // replace parts of that configuration, so none is required.
      expect(
        hooks(CsProtocolFeature.saml2ServiceProvider, required: true),
        isEmpty,
      );
      expect(hooks(CsProtocolFeature.saml2ServiceProvider, required: false), {
        'identityProviderRegistry',
        'federatedAccountResolution',
        'federatedLogout',
      });
      expect(csFeatureReservedPaths[CsProtocolFeature.saml2ServiceProvider], [
        '/saml',
      ]);
    });

    test('Shared Signals requires the stream registry alone', () {
      // One feature for both roles: the event source makes the application a
      // transmitter, the event handler a receiver.
      expect(hooks(CsProtocolFeature.sharedSignals, required: true), {
        'signalStreamRegistry',
      });
      expect(hooks(CsProtocolFeature.sharedSignals, required: false), {
        'signalStreamAuthorization',
        'signalEventSource',
        'signalEventHandler',
      });
      expect(csFeatureReservedPaths[CsProtocolFeature.sharedSignals], [
        '/.well-known/ssf-configuration',
        '/ssf',
      ]);
    });

    test('the OpenID4VP verifier requires the policy and the result', () {
      expect(hooks(CsProtocolFeature.openId4VpVerifier, required: true), {
        'presentationPolicy',
        'presentationResult',
      });
      expect(hooks(CsProtocolFeature.openId4VpVerifier, required: false), {
        'trustedIssuers',
      });
      expect(csFeatureReservedPaths[CsProtocolFeature.openId4VpVerifier], [
        '/openid4vp',
      ]);
    });

    test('each hook names its contract, and availability tracks tom_core', () {
      final byHook = {for (final spec in csFeatureHooks) spec.hook: spec};
      expect(byHook, hasLength(csFeatureHooks.length));
      expect(byHook['scimStore']!.contract, 'TomScimStore');
      expect(
        byHook['scimIdentityDirectory']!.contract,
        'TomScimIdentityDirectory',
      );
      expect(
        byHook['scimSessionRevocation']!.contract,
        'TomScimService.revoke',
      );
      expect(byHook['clientRegistry']!.contract, 'TomOidcClientRegistry');
      expect(
        byHook['subjectAuthentication']!.contract,
        'TomOidcSubjectAuthenticator',
      );
      expect(byHook['claimsProvider']!.contract, 'TomOidcClaimsProvider');
      expect(byHook['consentStore']!.contract, 'TomOidcConsentStore');
      expect(
        byHook['serviceProviderRegistry']!.contract,
        'TomSamlServiceProviderRegistry',
      );
      expect(byHook['signOnDecision']!.contract, 'TomSamlSignOnDecider');
      expect(byHook['assertionProvider']!.contract, 'TomSamlAssertionProvider');
      expect(byHook['singleLogout']!.contract, 'TomSamlSingleLogoutHandler');
      expect(byHook['assertionAudit']!.contract, 'TomSamlAuditSink');
      const provisional = {
        'issuerResolution': 'TomOidcIssuerResolver',
        'sessionStore': 'TomOidcSessionStore',
        'grantPolicy': 'TomOidcGrantPolicy',
        'serviceAccountCredentials': 'TomOidcServiceAccountRegistry',
        'deviceAuthorization': 'TomOidcDeviceAuthorization',
        'agentDelegation': 'TomOidcAgentDelegation',
        'signalEmission': 'TomOidcSignalEmitter',
        'callouts': 'TomOidcCallout',
        'senderConstraint': 'TomOidcSenderConstraintPolicy',
        'identityProviderRegistry': 'TomSamlIdentityProviderRegistry',
        'federatedAccountResolution': 'TomSamlAccountResolver',
        'federatedLogout': 'TomSamlFederatedLogoutHandler',
        'signalStreamRegistry': 'TomSsfStreamRegistry',
        'signalStreamAuthorization': 'TomSsfStreamAuthorizer',
        'signalEventSource': 'TomSsfEventSource',
        'signalEventHandler': 'TomSsfEventHandler',
        'presentationPolicy': 'TomOpenId4VpPresentationPolicy',
        'trustedIssuers': 'TomOpenId4VpTrustedIssuers',
        'presentationResult': 'TomOpenId4VpResultHandler',
      };
      provisional.forEach((hook, contract) {
        expect(byHook[hook]?.contract, contract, reason: hook);
      });
      for (final spec in csFeatureHooks) {
        // The SCIM contracts ship in tom_core_server; every other feature's
        // are requested and provisional (the SAML service provider ships, but
        // not its hook contracts).
        expect(
          spec.available,
          spec.feature == CsProtocolFeature.scim2Server,
          reason: spec.hook,
        );
      }
    });

    test('every feature has hooks and reserved paths', () {
      for (final feature in CsProtocolFeature.values) {
        expect(hooks(feature), isNotEmpty, reason: feature.name);
        expect(
          csFeatureReservedPaths[feature],
          isNotEmpty,
          reason: feature.name,
        );
      }
    });

    test('every reserved path is absolute', () {
      for (final paths in csFeatureReservedPaths.values) {
        for (final path in paths) {
          expect(path, startsWith('/'));
        }
      }
      expect(csFeatureReservedPaths[CsProtocolFeature.scim2Server], [
        '/scim/v2',
      ]);
      expect(
        csFeatureReservedPaths[CsProtocolFeature.oidcAuthorizationServer],
        ['/.well-known/openid-configuration', '/oauth2'],
      );
    });
  });

  group('CE-DB file-reference column kind', () {
    // The facet mirrors TomFileReference one-for-one, so a spec author declares
    // exactly what the substrate annotation can receive — no CodeSpecs-local
    // storage type (`codespecs_mapping.md` §1.1 pillar b).
    test('CsFileReference requires a keyPrefix and defaults the rest', () {
      const ref = CsFileReference(keyPrefix: 'customer/contract');
      expect(ref.keyPrefix, 'customer/contract');
      expect(ref.store, isNull);
      expect(ref.defaultMediaType, isNull);
      expect(ref.acceptedMediaTypes, isEmpty);
      expect(ref.note, isNull);
    });

    // The file belongs to the row: deleting the row deletes the blob unless the
    // spec deliberately says the blob outlives its reference.
    test('cascadeDelete defaults to true and is overridable', () {
      expect(const CsFileReference(keyPrefix: 'a').cascadeDelete, isTrue);
      expect(
        const CsFileReference(
          keyPrefix: 'a',
          cascadeDelete: false,
        ).cascadeDelete,
        isFalse,
      );
    });

    test('the full surface is the four substrate settings plus the guard', () {
      const ref = CsFileReference(
        keyPrefix: 'invoices/scan',
        store: 'archive',
        cascadeDelete: false,
        defaultMediaType: 'application/octet-stream',
        acceptedMediaTypes: ['application/pdf', 'image/png'],
        note: 'scanned original',
      );
      expect(ref.store, 'archive');
      expect(ref.defaultMediaType, 'application/octet-stream');
      expect(ref.acceptedMediaTypes, ['application/pdf', 'image/png']);
      expect(ref.note, 'scanned original');
    });

    // Presence IS the column kind — a plain column carries no facet, so no
    // parallel "kind" tag has to be kept in step with it.
    test('a column without the facet is an ordinary stored attribute', () {
      expect(const CsColumn().fileReference, isNull);
      expect(const CsColumn(column: 'iban').fileReference, isNull);
    });

    // `codespecs_mapping.md` §5.13 boundaries: CE-DB is server-only, so a
    // thumbnail/link choice is CE-EL, and whether a file may be fetched is the
    // column's own access key — never a second "downloadable" flag that could
    // disagree with it. What is pinned here is that the facet does not split
    // CE-DB into a second part.
    test('CE-DB is reachable as one kind value, unsplit by the facet', () {
      expect(const CodeSpecKind([CodeSpecPart.dataAccess]).kinds, [
        CodeSpecPart.dataAccess,
      ]);
    });
  });

  group('CE-DB table keys and indexes', () {
    // A key is a property of the table: one `@CsTableKey` per KEATT entry, on
    // the `@CsTable` class, repeatable (cskey1).
    test('the annotations are repeatable on one table class', () {
      expect(_OrderLineTable(), isA<_OrderLineTable>());
    });

    test('CsTableKey carries the full KEATT surface', () {
      const key = CsTableKey(
        'fk_line_order',
        kind: CsKeyKind.foreign,
        columns: ['order_id'],
        references: _OrderTable,
        referencedColumns: ['order_id'],
        onDelete: CsReferentialAction.cascade,
        onUpdate: CsReferentialAction.noAction,
        deferrable: false,
        note: 'owning order',
      );
      expect(key.name, 'fk_line_order');
      expect(key.kind, CsKeyKind.foreign);
      expect(key.columns, ['order_id']);
      expect(key.references, _OrderTable);
      expect(key.referencedColumns, ['order_id']);
      expect(key.onDelete, CsReferentialAction.cascade);
      expect(key.onUpdate, CsReferentialAction.noAction);
      expect(key.deferrable, isFalse);
      expect(key.generation, isNull);
    });

    test('absent is never a default', () {
      const key = CsTableKey(
        'pk_order',
        kind: CsKeyKind.primary,
        columns: ['order_id'],
      );
      expect(key.generation, isNull);
      expect(key.sequenceName, isNull);
      expect(key.isNaturalKey, isNull);
      expect(key.references, isNull);
      expect(key.referencedColumns, isEmpty);
      expect(key.onDelete, isNull);
      expect(key.onUpdate, isNull);
      expect(key.deferrable, isNull);
    });

    // KEATT.keyType names six kinds; four of them name the primary key and say
    // what sort it is, so exactly those identify the row.
    test(
      'the key kinds mirror KEATT.keyType, four of them identify the row',
      () {
        expect(CsKeyKind.values.map((k) => k.name), [
          'primary',
          'foreign',
          'alternate',
          'composite',
          'natural',
          'surrogate',
        ]);
        expect(
          CsKeyKind.values.where((k) => k.identifiesRow).map((k) => k.name),
          ['primary', 'composite', 'natural', 'surrogate'],
        );
      },
    );

    test('the generation, referential-action and index catalogues mirror '
        'their SOM fields', () {
      expect(CsKeyGeneration.values.map((g) => g.name), [
        'auto',
        'sequence',
        'uuid',
        'ulid',
        'custom',
        'natural',
      ]);
      expect(CsReferentialAction.values.map((a) => a.name), [
        'cascade',
        'setNull',
        'restrict',
        'noAction',
        'setDefault',
      ]);
      expect(CsIndexType.values.map((t) => t.name), [
        'bTree',
        'hash',
        'gist',
        'gin',
        'fullText',
        'spatial',
      ]);
    });

    test('CsTableIndex carries the full ENIDX surface', () {
      const index = CsTableIndex(
        'ix_order_placed',
        columns: ['customer_id', 'placed_at DESC'],
        indexType: CsIndexType.bTree,
        includeColumns: ['status'],
        isUnique: false,
        isClustered: false,
        filterCondition: "status <> 'cancelled'",
      );
      expect(index.columns, ['customer_id', 'placed_at DESC']);
      expect(index.indexType, CsIndexType.bTree);
      expect(index.includeColumns, ['status']);
      expect(index.isUnique, isFalse);
      expect(index.filterCondition, "status <> 'cancelled'");
      const bare = CsTableIndex('ix', columns: ['a']);
      expect(bare.indexType, isNull);
      expect(bare.includeColumns, isEmpty);
      expect(bare.isUnique, isNull);
    });
  });

  group('kind vocabulary re-exported', () {
    test('CodeSpecKind and CodeSpecPart are reachable via one import', () {
      const kind = CodeSpecKind([CodeSpecPart.form]);
      expect(kind.kinds, [CodeSpecPart.form]);
    });

    // Promotion out of `codespecs_mapping.md` §4.3 is a readiness change, never a renumbering: a
    // promoted part keeps the enum position it held while reserved.
    test('every part this suite marks has a distinct kind value', () {
      const kinds = <CodeSpecPart>[
        CodeSpecPart.serverConfiguration,
        CodeSpecPart.clientConfiguration,
        CodeSpecPart.userSettings,
        CodeSpecPart.deviceSettings,
        CodeSpecPart.client,
        CodeSpecPart.authentication,
        CodeSpecPart.identity,
        CodeSpecPart.navigation,
        CodeSpecPart.schemaMigration,
        CodeSpecPart.backgroundJob,
        CodeSpecPart.notification,
        CodeSpecPart.auditLog,
        CodeSpecPart.reporting,
      ];
      expect(kinds.toSet().length, kinds.length);
    });
  });

  // Instantiating proves the marked declarations are ordinary classes, not
  // subclasses of any Cs* base — the annotations-only assertion
  // (`codespecs_mapping.md` §1.1).
  test('a class built-on-and-marked compiles and is an ordinary class', () {
    expect(CustomerEditForm(), isA<CustomerEditForm>());
    expect(CustomerEntity(), isA<CustomerEntity>());
    expect(EmployeeProfile(), isA<EmployeeProfile>());
    expect(BackofficeClient(), isA<BackofficeClient>());
    expect(SaveCustomerAction(), isA<SaveCustomerAction>());
    expect(NightlyCleanupJob(), isA<NightlyCleanupJob>());
    expect(CrmInitialSchema(), isA<CrmInitialSchema>());
  });

  // The two CE-VA markers annotate declarations of different SIGNATURES: a
  // field rule takes a value and returns a verdict; a form rule takes nothing
  // because it reads the form it hangs on. Both tear-offs resolving is the
  // assertion — it proves the annotations are usable where `codespecs_mapping.md` §5.19 says the rules
  // live.
  test('CE-VA marks both rule shapes on their real declarations', () {
    expect(CustomerEditForm.validateReference, isA<String? Function(String)>());
    expect(
      CustomerEditForm().validateDiscountAgainstTotal,
      isA<String? Function()>(),
    );
  });

  // Form-3 stub bodies: Phase 4 output COMPILES BUT DOES NOT EXECUTE, and the
  // `UnsupportedError` explication is what a Phase 6 implementer fills in.
  test('an unimplemented endpoint body throws its explication', () {
    expect(
      () => CustomerService().save(null),
      throwsA(isA<UnsupportedError>()),
    );
  });

  test('marked catalogue members hold their authored keys verbatim', () {
    expect(Messages.saveConflict.id, 'CUST-409');
    expect(CustomerErrors.notFound.id, 'CUST-404');
    expect(Operations.customerSave.id, 'customer.save');
    expect(RouteCatalog.customerEdit.id, 'customer/edit');
    expect(NotificationCatalog.orderShipped, 'order.shipped');
    expect(NotificationCatalog.smsChannel, 'sms');
  });

  test('a marked domain enum is an ordinary Dart enum', () {
    expect(CustomerStatus.values, [
      CustomerStatus.prospect,
      CustomerStatus.active,
      CustomerStatus.churned,
    ]);
  });

  test('the report members and its parts are reachable', () {
    final report = SalesByRegionReport();
    expect(report.revenue, isNull);
    expect(report.revenueChart, isNull);
    expect(report.period, isNull);
    expect(CustomerSaveContract().status, isNull);
    expect(SaveButton(), isA<SaveButton>());
    expect(CustomerEditLayout(), isA<CustomerEditLayout>());
    expect(CustomerListState(), isA<CustomerListState>());
    expect(CustomerScreenFlow(), isA<CustomerScreenFlow>());
    expect(CustomerRepository(), isA<CustomerRepository>());
    expect(CustomerSaveCall(), isA<CustomerSaveCall>());
    expect(LoginFlow(), isA<LoginFlow>());
    expect(MonthEndCloseJob(), isA<MonthEndCloseJob>());
    expect(ReindexOnMergeJob(), isA<ReindexOnMergeJob>());
    expect(CrmSeedData(), isA<CrmSeedData>());
    expect(CrmAddCreditLimit(), isA<CrmAddCreditLimit>());
    expect(AppServerConfig().smtpHost, 'localhost');
  });
}

@CsTable('mom_order', datasource: 'main')
@CsTableKey(
  'pk_order',
  kind: CsKeyKind.primary,
  columns: ['order_id'],
  generation: CsKeyGeneration.uuid,
)
@CsCompletion('AC-1', fact: 'datasource', value: 'main')
class _OrderTable {
  @CsColumn(column: 'order_id')
  late String orderId;
}

@CsTable('mom_order_line')
@CsTableKey('pk_order_line', kind: CsKeyKind.primary, columns: ['line_id'])
@CsTableKey(
  'fk_line_order',
  kind: CsKeyKind.foreign,
  columns: ['order_id'],
  references: _OrderTable,
  referencedColumns: ['order_id'],
  onDelete: CsReferentialAction.cascade,
)
@CsTableIndex('ix_line_order', columns: ['order_id'])
class _OrderLineTable {
  @CsColumn(column: 'line_id')
  late String lineId;

  @CsColumn(column: 'order_id')
  late String orderId;
}
