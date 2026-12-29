/// `tomspecs :spec-data-model` (spchk5): the data model agrees with itself,
/// each rule reported by path, on the shared Meridian sample with one thing
/// changed per case.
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
const _dm = 'SBP/informationAndDataModel/dataModel';
const _order = '$_dm/DAENT-ENTI-LST-1';
const _rels = '$_dm/entityRelationships/ENRLE-ITEM-LST';

SpecDocument _load() => SpecDocumentYaml.decode(
  File(_meridian).readAsStringSync(),
  buildSomMetaTree(somSpecModel, rootType: 'D00SolutionBlueprint'),
).document;

List<String> _report(SpecDocument doc, {bool warnings = false}) => [
  for (final f in checkDataModel(somSpecModel, {'m': doc}).findings)
    if (f.isWarning == warnings)
      '${f.code} ${f.path}${f.field == null ? '' : ' ${f.field}'}',
];

/// The path of Order's attribute whose enumeration names [domainEnum].
String _enumAttribute(SpecDocument doc, String domainEnum) => doc.formPaths
    .firstWhere(
      (p) =>
          p.startsWith('$_order/') &&
          p.endsWith('/DAATT-DTEN') &&
          doc.formField(p, 'domainEnum') == domainEnum,
    )
    .replaceFirst(RegExp(r'/DAATT-DTEN$'), '');

void main() {
  test('DM-1: the Meridian sample agrees', () {
    final doc = _load();
    expect(_report(doc), isEmpty);
    expect(_report(doc, warnings: true), isEmpty);
  });

  test("DM-2: a key's columns are attributes; `id` is implicit", () {
    final doc = _load()
      ..setFormField(
        '$_order/KEATT-KEYA-LST-1/content',
        'keyColumns',
        'order_id, id, nope',
      );
    expect(_report(doc), [
      'keyColumnUnknown $_order/KEATT-KEYA-LST-1/content keyColumns',
    ]);
  });

  test('DM-3: the foreign-key attribute is one of the side the location '
      'names', () {
    final doc = _load()
      ..setFormField('$_rels-1/ENRLE-NAVI', 'foreignKeyLocation', 'source');
    expect(_report(doc), [
      'foreignKeyAttributeMisplaced $_rels-1/ENRLE-NAVI foreignKeyAttribute',
    ]);
    // A junction table names no side.
    doc.setFormField(
      '$_rels-1/ENRLE-NAVI',
      'foreignKeyLocation',
      'junctionTable',
    );
    expect(_report(doc), isEmpty);
  });

  test('DM-4: an enumeration attribute names its domain enum', () {
    final doc = _load();
    final status = _enumAttribute(doc, 'OrderStatus');
    doc.setFormField('$status/DAATT-DTEN', 'domainEnum', '');
    expect(_report(doc), [
      'enumerationWithoutEnum $status/DAATT-DTEN domainEnum',
    ]);
  });

  test("DM-5: a business object's key states are its entity's states", () {
    final doc = _load();
    final bo = doc.addListItem(
      'SBP/informationAndDataModel/businessObjectModel/BJOEN-OBJE-LST',
    );
    doc
      ..setHeadline(bo, 'Order')
      ..setFormField('$bo/BJOEN-LIFE', 'keyStates', 'captured, confirmed');
    expect(_report(doc), isEmpty);
    doc.setFormField('$bo/BJOEN-LIFE', 'keyStates', 'captured, lost');
    expect(_report(doc), ['keyStateUnknown $bo/BJOEN-LIFE keyStates']);
  });

  test('DM-6: the relationship summary names exactly the linked entities '
      '(warnings)', () {
    final doc = _load()
      ..setFormField(
        '$_order/DAENT-RELA',
        'childEntities',
        'OrderLine (its lines), Product',
      );
    final r = checkDataModel(somSpecModel, {'m': doc});
    expect(r.errors, isEmpty);
    expect(
      [for (final w in r.warnings) w.message],
      [
        'a relationship links Order and Customer, but the relationship summary '
            'does not name Customer',
        'the relationship summary of Order names Product, but no relationship '
            'links them',
      ],
    );
  });

  test("DM-7: a uuid attribute not its entity's key is a foreign key "
      '(warning)', () {
    final doc = _load()
      ..setFormField('$_rels-2/ENRLE-NAVI', 'foreignKeyAttribute', '');
    expect(_report(doc), isEmpty);
    final expected = [
      for (final p in doc.formPaths)
        if (p.startsWith('$_order/DAATT-ATTR-LST-') &&
            p.endsWith('/DAATT-DATA') &&
            doc.formField(
                  p.replaceFirst('/DAATT-DATA', '/DAATT-IDEN'),
                  'columnName',
                ) ==
                'customer_id')
          'uuidNotForeignKey $p dataType',
    ];
    expect(expected, hasLength(1));
    expect(_report(doc, warnings: true), expected);
  });

  test('DM-7b: a foreign key counts only on the side its location names, '
      'not in another entity whose attribute has the same id', () {
    // Attribute ids are unique per entity: give OrderLine's product_id the
    // id of Order's customer_id (the foreign key of relationship 2, located
    // at its source, Order) and take relationship 3's foreign key away, so
    // no relationship uses OrderLine's product_id any more.
    final doc = _load();
    final productData = doc.formPaths.firstWhere(
      (p) =>
          p.endsWith('/DAATT-DATA') &&
          doc.formField(
                p.replaceFirst('/DAATT-DATA', '/DAATT-IDEN'),
                'columnName',
              ) ==
              'product_id',
    );
    final product = productData.replaceFirst(RegExp(r'/DAATT-DATA$'), '');
    expect(product, isNot(startsWith('$_order/')));
    doc
      ..setItemSectionId(product, 'DAATT-ATTR-ORDER-CUSTOMER-ID')
      ..setFormField('$_rels-3/ENRLE-NAVI', 'foreignKeyAttribute', '');
    expect(_report(doc), isEmpty);
    expect(_report(doc, warnings: true), [
      'uuidNotForeignKey $productData dataType',
    ]);
  });

  test('DM-8: the command exits 0 on a clean model and prints JSON', () {
    final out = _Sink();
    expect(runSpecChecks(['data-model', '--json', _meridian], out: out), 0);
    final report = jsonDecode(out.text) as Map<String, dynamic>;
    expect(report['format'], 'spec-data-model');
    expect(report['entities'], 4);
    expect(report['relationships'], 3);
    expect(report['findings'], isEmpty);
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
