/// `tomspecs :spec-operations` (spchk4): the operation registry agrees with
/// itself, each rule reported by path, on the shared Meridian sample with
/// one thing changed per case.
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/spec_checks.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_clitool/src/spec_checks_cli.dart';

const _meridian =
    '../tom_som_dart_v0/documents/meridian_order_management.tomspecs.yaml';
const _ops =
    'SBP/informationAndDataModel/serverOperationRegistry/SVOPE-OPER-LST';
const _amend = '$_ops-1';
const _workList = '$_ops-2';
const _screens =
    'SBP/experienceAndInterfaceDesign/experienceCodeSpecs/screens/'
    'screenInventory/SCREN-ITEM-LST';

SpecDocument _load() => SpecDocumentYaml.decode(
  File(_meridian).readAsStringSync(),
  buildSomMetaTree(somSpecModel, rootType: 'D00SolutionBlueprint'),
).document;

List<String> _report(SpecDocument doc) => [
  for (final f in checkOperations(somSpecModel, {'m': doc}).findings)
    '${f.code} ${f.path}${f.field == null ? '' : ' ${f.field}'}',
];

/// A business-object operation named [name] with [idempotent] and
/// [authorization] in its governance.
void _twin(SpecDocument doc, String name, String idempotent, String auth) {
  final bo = doc.addListItem(
    'SBP/informationAndDataModel/businessObjectModel/BJOEN-OBJE-LST',
  );
  doc.setHeadline(bo, 'Order line');
  final op = doc.addListItem('$bo/OBOP-OPER-LST');
  doc
    ..setHeadline(op, name)
    ..setFormField('$op/OOEG', 'idempotent', idempotent)
    ..setFormField('$op/OOEG', 'authorization', auth);
}

void main() {
  test('OPS-1: the Meridian sample agrees', () {
    expect(_report(_load()), isEmpty);
  });

  test('OPS-2: the id carries the name; a positional id is not read', () {
    final doc = _load()
      ..setItemSectionId(_amend, 'SVOPE-OPER-AMEND-ORDER-LINE');
    expect(_report(doc), isEmpty);
    doc.setItemSectionId(_amend, 'SVOPE-OPER-AMEND-LINE');
    expect(_report(doc), ['operationIdMismatch $_amend']);
  });

  test('OPS-3: no two operations share a name', () {
    final doc = _load()
      ..setFormField('$_workList/content', 'operationName', 'amendOrderLine');
    expect(
      _report(doc),
      contains(
        'operationNameDuplicate $_workList/content '
        'operationName',
      ),
    );
  });

  test("OPS-4: a screen's primary action is called by one of its actions", () {
    final doc = _load()
      ..setFormField(
        '$_screens-1/actions/SCRAC-ITEM-LST-2/content',
        'operations',
        '',
      );
    expect(_report(doc), [
      'primaryActionNotCalled $_screens-1/SCETR '
          'primaryAction',
    ]);
  });

  test('OPS-5: idempotentWithKey exactly with an idempotency-key member', () {
    final doc = _load()
      ..setFormField('$_amend/SVOCT', 'idempotency', 'idempotentWithKey');
    expect(_report(doc), ['idempotencyKeyMismatch $_amend/SVOCT idempotency']);
    final key = doc.addListItem('$_amend/SVOPM-REQM-LST');
    doc
      ..setHeadline(key, 'idempotencyKey')
      ..setFormField('$key/content', 'memberType', 'Text');
    expect(_report(doc), isEmpty);
    doc.setFormField('$_amend/SVOCT', 'idempotency', 'idempotent');
    expect(_report(doc), ['idempotencyKeyMismatch $_amend/SVOCT idempotency']);
  });

  test("OPS-6: an error code the text names is in the operation's codes", () {
    final doc = _load()
      ..setFormField(
        '$_workList/content',
        'purpose',
        'Answers ORDER_ALREADY_DISPATCHED for a dispatched order, '
            'VALIDATION_FAILED for a bad filter.',
      );
    expect(_report(doc), ['errorCodeNotListed $_workList/content purpose']);
  });

  test('OPS-6b: a code the operation reports per item counts as listed, in '
      'its text and in the item entry', () {
    final doc = _load()
      ..setFormField(
        '$_workList/content',
        'purpose',
        'Lists each order it could not load with ORDER_ALREADY_DISPATCHED, '
            'VALIDATION_FAILED for a bad filter.',
      );
    expect(_report(doc), ['errorCodeNotListed $_workList/content purpose']);
    final item = doc.addListItem('$_workList/SVOIE-CODE-LST');
    doc
      ..setFormField('$item/content', 'code', 'ORDER_ALREADY_DISPATCHED')
      ..setFormField('$item/content', 'itemTypes', 'Order')
      ..setFormField(
        '$item/content',
        'meaning',
        'The order was dispatched; ORDER_ALREADY_DISPATCHED says it is left '
            'out of the list.',
      );
    expect(_report(doc), isEmpty);
    // The code counts for its own operation only.
    doc
      ..setFormField(
        '$_amend/content',
        'errorCodes',
        'VALIDATION_FAILED, ORDER_VERSION_CONFLICT',
      )
      ..setFormField(
        '$_amend/content',
        'purpose',
        'Refuses with ORDER_ALREADY_DISPATCHED.',
      );
    expect(_report(doc).where((f) => f.startsWith('errorCodeNotListed')), [
      'errorCodeNotListed $_amend/content purpose',
    ]);
  });

  test('OPS-7: a business-object operation agrees with its server '
      'operation', () {
    final doc = _load()
      ..setFormField('$_amend/SVOCT', 'idempotency', 'notIdempotent');
    _twin(doc, 'amendOrderLine', 'No', 'An `Order Clerk`');
    expect(_report(doc), isEmpty);
    final bad = _load()
      ..setFormField('$_amend/SVOCT', 'idempotency', 'notIdempotent');
    _twin(bad, 'amendOrderLine', 'Yes', 'The `Order Supervisor`');
    _twin(bad, 'fetchOrderWorkList', 'Yes', 'None (public)');
    final twins = [
      for (final f in _report(bad)) f.substring(0, f.indexOf(' ')),
    ];
    expect(twins, [
      'twinIdempotencyMismatch',
      'twinAuthorizationMismatch',
      'twinAuthorizationMismatch',
    ]);
  });

  test("OPS-8: a member typed unlike its entity's attribute is a warning", () {
    final doc = _load()
      ..setFormField(
        '$_amend/SVOPM-REQM-LST-2/content',
        'memberType',
        'string',
      );
    final r = checkOperations(somSpecModel, {'m': doc});
    expect(r.errors, isEmpty);
    expect(
      [for (final w in r.warnings) '${w.code} ${w.path}'],
      ['memberTypeMismatch $_amend/SVOPM-REQM-LST-2/content'],
    );
  });

  test('OPS-9: the helpers', () {
    expect(operationKebab('createTenant'), 'CREATE-TENANT');
    expect(operationKebab('getOidcConfig2'), 'GET-OIDC-CONFIG2');
    expect(operationKebab('importSCIMUsers'), 'IMPORT-SCIM-USERS');
    expect(
      twinIdempotency('With an idempotency key (RC-98)'),
      'idempotentWithKey',
    );
    expect(twinIdempotency('Yes — a read'), 'idempotent');
    expect(twinIdempotency('No — each call sends one'), 'notIdempotent');
    expect(twinIdempotency('Depends'), isNull);
    expect(
      twinAuthorizationMismatch(
        'Platform administrator',
        kind: 'entitlement',
        names: ['uam.tenants'],
      ),
      isNull,
    );
    expect(
      twinAuthorizationMismatch(
        '`uam.tenants.createTenant` on the platform',
        kind: 'entitlement',
        names: ['uam.tenants'],
      ),
      isNull,
    );
    expect(
      twinAuthorizationMismatch(
        '`uam.users`',
        kind: 'custom',
        names: ['userAdministrationOrResponsible'],
      ),
      isNull,
    );
  });

  test('OPS-10: the command exits 1 on findings and prints JSON', () async {
    final out = _Sink();
    expect(runSpecChecks(['operations', '--json', _meridian], out: out), 0);
    final report = jsonDecode(out.text) as Map<String, dynamic>;
    expect(report['format'], 'spec-operations');
    expect(report['findings'], isEmpty);
    expect(report['operations'], 2);
  });
}

/// An [IOSink] collecting what is written.
class _Sink implements IOSink {
  final _b = StringBuffer();
  String get text => _b.toString();
  @override
  Encoding encoding = utf8;
  @override
  void write(Object? object) => _b.write(object);
  @override
  void writeln([Object? object = '']) => _b.writeln(object);
  @override
  void writeAll(Iterable<Object?> objects, [String separator = '']) =>
      _b.writeAll(objects, separator);
  @override
  void writeCharCode(int charCode) => _b.writeCharCode(charCode);
  @override
  void add(List<int> data) => _b.write(utf8.decode(data));
  @override
  void addError(Object error, [StackTrace? stackTrace]) {}
  @override
  Future<void> addStream(Stream<List<int>> stream) async {}
  @override
  Future<void> close() async {}
  @override
  Future<void> get done async {}
  @override
  Future<void> flush() async {}
}
