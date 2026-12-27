/// `tomspecs :spec-inventory` (spchk9): the inventory a consistency round
/// works from, on a fixture set — the shared Meridian sample and a second
/// document — with one thing changed per case.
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
const _fr1 =
    'SBP/introductionAndScope/requirements/functionalRequirements/'
    'FRE-REQU-LST-1';
const _entities = 'SBP/informationAndDataModel/dataModel/DAENT-ENTI-LST';

SpecDocument _load() => SpecDocumentYaml.decode(
  File(_meridian).readAsStringSync(),
  buildSomMetaTree(somSpecModel, rootType: 'D00SolutionBlueprint'),
).document;

InventoryEntry _entry(Inventory inv, String kind, String name) =>
    inv.entries[kind]!.firstWhere((e) => e.name == name);

void _append(SpecDocument doc, String path, String text) =>
    doc.setContent(path, '${doc.content(path) ?? ''}\n\n$text');

void main() {
  test('INV-1: every kind of the sample, with where it is defined', () {
    final inv = buildInventory(somSpecModel, {'m.yaml': _load()});
    expect(inv.documents, {'m.yaml': 'SBP'});
    expect(inv.entries['entities']!.map((e) => e.name), [
      'Order',
      'OrderLine',
      'Customer',
      'Product',
    ]);
    expect(inv.entries['screens'], hasLength(2));
    expect(inv.entries['operations'], hasLength(2));
    final order = _entry(inv, 'entities', 'Order');
    expect(order.path, '$_entities-1');
    expect(order.document, 'm.yaml');
    expect(order.isLead, isFalse);
    // The two actions no transition or text names are the sample's leads.
    expect(
      [
        for (final e in inv.entries.values.expand((l) => l))
          if (e.isLead) e.name,
      ],
      ['SCR-01-ACT-2', 'SCR-02-ACT-2'],
    );
  });

  test('INV-2: the names outside the entry, per section and document', () {
    final doc = _load();
    final before = _entry(
      buildInventory(somSpecModel, {'m': doc}),
      'operations',
      'fetchOrderWorkList',
    );
    _append(
      doc,
      '$_fr1/content',
      'The clerk calls `fetchOrderWorkList`; fetchOrderWorkList pages.',
    );
    final after = _entry(
      buildInventory(somSpecModel, {'m': doc}),
      'operations',
      'fetchOrderWorkList',
    );
    expect(after.byDocument['SBP']!, before.byDocument['SBP']! + 2);
    expect(
      after.bySection['SBP INSC'] ?? 0,
      (before.bySection['SBP INSC'] ?? 0) + 2,
    );
  });

  test('INV-3: an entry nothing names is a lead', () {
    final doc = _load();
    final ghost = doc.addListItem(_entities, sectionId: 'DAENT-ENTI-GHOST');
    doc.setFormField('$ghost/DAENT-IDEN', 'entityName', 'Ghost');
    // Its own text does not count.
    doc.setFormField('$ghost/DAENT-IDEN', 'description', 'A Ghost.');
    final inv = buildInventory(somSpecModel, {'m': doc});
    final e = _entry(inv, 'entities', 'Ghost');
    expect(e.isLead, isTrue);
    expect(e.byDocument, {'SBP': 0});
    expect(inv.leads, 3);
    final md = inv.toMarkdown();
    expect(
      md,
      contains(
        '| `DAENT-ENTI-GHOST` | Ghost | `m` `$_entities-5` |  | SBP **0** '
        '| **lead** |',
      ),
    );
    expect(md, contains('| Entities | 5 | 1 |'));
  });

  test('INV-4: another document of the set naming it counts, and every '
      'document is listed', () {
    final doc = _load();
    final ghost = doc.addListItem(_entities, sectionId: 'DAENT-ENTI-GHOST');
    doc.setFormField('$ghost/DAENT-IDEN', 'entityName', 'Ghost');
    final other = SpecDocument()
      ..setContent('IFM/content', 'A Ghost has no `DAENT-ENTI-GHOST` table.');
    final inv = buildInventory(somSpecModel, {'m': doc, 'ifm': other});
    final e = _entry(inv, 'entities', 'Ghost');
    // One value naming it by name and id counts once.
    expect(e.byDocument, {'SBP': 0, 'IFM': 1});
    expect(e.isLead, isFalse);
  });

  test('INV-5: a name of several words is counted as a phrase', () {
    final doc = _load();
    final clerk = buildInventory(somSpecModel, {
      'm': doc,
    }).entries['actors']!.firstWhere((e) => e.name == 'Order Clerk');
    _append(doc, '$_fr1/content', 'Each order clerk, and the ORDER CLERK.');
    final after = buildInventory(somSpecModel, {
      'm': doc,
    }).entries['actors']!.firstWhere((e) => e.id == clerk.id);
    expect(after.total, clerk.total + 2);
  });

  test('INV-6: the command writes the inventory with --out', () {
    final dir = Directory.systemTemp.createTempSync('spec_inventory_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final out = _Sink();
    final file = '${dir.path}/step/inventory.md';
    expect(runSpecChecks(['inventory', _meridian, '--out', file], out: out), 0);
    expect(out.text, startsWith('inventory '));
    final md = File(file).readAsStringSync();
    expect(md, startsWith('# Inventory'));
    for (final k in inventoryKinds) {
      expect(md, contains('## ${k.title}'));
    }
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
