/// Tom UAM's scripted checks (tom_specs spchk16) on fixtures: each check of
/// `tom_uam/tom_specs/releases/1.0.0/checks/scripted_checks.yaml` — a bundled rule set's
/// script with the parameters Tom UAM gives it — runs on the Meridian sample
/// with one lead provoked, and reports it, and nothing on the clean case.
/// Skipped when Tom UAM is not cloned beside this tool.
@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_clitool/src/spec_check_runner.dart';

const _meridian =
    '../tom_som_dart_v0/documents/meridian_order_management.tomspecs.yaml';
const _config = '../../../tom_uam/tom_specs/releases/1.0.0/checks/scripted_checks.yaml';

const _ops = 'SBP/informationAndDataModel/serverOperationRegistry';
const _entities = 'SBP/informationAndDataModel/dataModel/DAENT-ENTI-LST';
const _screens =
    'SBP/experienceAndInterfaceDesign/experienceCodeSpecs/screens/'
    'screenInventory/SCREN-ITEM-LST';
const _rules =
    'SBP/experienceAndInterfaceDesign/experienceCodeSpecs/responsiveDesign/'
    'responsiveBehavior/RESPSR-SCRE-LST';
const _interfaces =
    'SBP/introductionAndScope/systemBoundaries/externalInterfaces/EIE-INTE-LST';
const _dependencies =
    'SBP/assumptionsConstraintsDependencies/register/DEPRE-DEPS-LST';
const _keys = 'SBP/informationAndDataModel/messageKeyRegistry/MSGKE-MKEY-LST';

SpecDocument _load() => SpecDocumentYaml.decode(
  File(_meridian).readAsStringSync(),
  buildSomMetaTree(somSpecModel, rootType: 'D00SolutionBlueprint'),
).document;

/// Tom UAM's check [id], on every document of the set.
ScriptedCheck _check(String id) {
  final file = File(_config);
  final c = ScriptedCheck.parse(
    file.readAsStringSync(),
    file.absolute.parent.path,
  ).firstWhere((c) => c.id == id);
  return ScriptedCheck(
    id: c.id,
    scriptPath: c.scriptPath,
    severity: c.severity,
    documents: const {},
    params: c.params,
    source: c.source,
    ruleSet: c.ruleSet,
  );
}

/// The messages check [id] reports on [doc].
Future<List<String>> _run(String id, SpecDocument doc) async {
  final report = await runScriptedChecks(
    somSpecModel,
    {'m': doc},
    [_check(id)],
  );
  expect(
    report.errors,
    isEmpty,
    reason: '${report.errors.map((e) => e.error)}',
  );
  return [for (final f in report.findings) f.message];
}

/// The paths of the items of [list] in [doc].
List<String> _items(SpecDocument doc, String list) => doc.listItems(list);

void main() {
  final missing = File(_config).existsSync() ? null : 'Tom UAM not cloned';

  group('UAMSC', skip: missing, () {
    test('UAMSC-1: entity-summary-table — rows without sections, sections '
        'without rows, type, required and class against the sections', () async {
      final doc = _load();
      final order = _items(doc, _entities).first;
      final attrs = _items(doc, '$order/DAATT-ATTR-LST');
      final names = [
        for (final a in attrs) doc.headline(a)!.replaceAll('`', '').trim(),
      ];
      // Every attribute a row of its own, as its section says.
      String row(String name, String type, String req, String cls) =>
          '| `$name` | $type | $req | — | $cls |';
      final rows = <String>[];
      for (var i = 0; i < attrs.length; i++) {
        doc
          ..setFormField('${attrs[i]}/DAATT-DATA', 'dataType', 'string')
          ..setFormField(
            '${attrs[i]}/DAATT-SECU',
            'sensitivityLevel',
            'DCLSE-ITEM-INTERNAL',
          );
        rows.add(row(names[i], 'string (40)', 'Yes', 'Internal'));
      }
      final c = doc.addListItem('${attrs[0]}/DATAA-CONS-LST');
      doc.setFormField('$c/content', 'mandatory', 'Yes');
      const header =
          '| Attribute | Type | Required | Unique | Class |\n'
          '| --- | --- | --- | --- | --- |';
      doc.setContent('$order/content', '$header\n${rows.join('\n')}');
      expect(await _run('entity-summary-table', doc), isEmpty);

      rows[0] = row(names[0], 'uuid', 'No', 'Public');
      rows.removeAt(1);
      rows.add(row('ghost', 'string', 'No', 'Internal'));
      doc.setContent('$order/content', '$header\n${rows.join('\n')}');
      final leads = await _run('entity-summary-table', doc);
      expect(
        leads,
        containsAll([
          'attribute ${names[0]}: table type "uuid" vs data type string',
          'attribute ${names[0]}: table required "No" vs mandatory "Yes"',
          'attribute ${names[0]}: table class "Public" vs sensitivity level '
              'DCLSE-ITEM-INTERNAL',
          'attribute ${names[1]} has a section but no row in the summary table',
          'summary table row ghost has no attribute section',
        ]),
      );
      expect(leads, hasLength(5));
    });

    test('UAMSC-2: action-safeguard-wording — the action says the step-up and '
        'four-eyes its operations\' safeguards name, and no more', () async {
      final doc = _load();
      final op = _items(doc, '$_ops/SVOPE-OPER-LST').first;
      final name = doc.formField('$op/content', 'operationName')!;
      doc.setContent(
        '$op/content',
        '- **Safeguards:** step-up before the change',
      );
      final actions = _items(
        doc,
        '${_items(doc, _screens).first}/actions/SCRAC-ITEM-LST',
      );
      doc.setFormField(
        '${actions[0]}/content',
        'description',
        'Calls `$name` after a step-up.',
      );
      expect(await _run('action-safeguard-wording', doc), isEmpty);

      doc
        ..setFormField('${actions[0]}/content', 'description', 'Calls `$name`.')
        ..setFormField(
          '${actions[1]}/content',
          'description',
          'Calls `$name` under four-eyes, after a step-up.',
        );
      final leads = await _run('action-safeguard-wording', doc);
      expect(leads, [
        '${doc.itemSectionId(actions[0]) ?? 'SCRAC-ITEM-1'}: [$name] safeguards name step-up; the action does not',
        '${doc.itemSectionId(actions[1]) ?? 'SCRAC-ITEM-2'}: the action says four-eyes; [$name] safeguards do not',
      ]);
    });

    test('UAMSC-3: list-paging — a list operation takes `page` and answers '
        '`nextPage`; no other operation answers `nextPage`', () async {
      final doc = _load();
      final ops = _items(doc, '$_ops/SVOPE-OPER-LST');
      doc.setFormField('${ops[0]}/content', 'operationName', 'listOrders');
      final page = doc.addListItem('${ops[0]}/SVOPM-REQM-LST');
      doc
        ..setHeadline(page, 'page')
        ..setFormField('$page/content', 'memberType', 'json');
      final next = doc.addListItem('${ops[0]}/SVOPM-RESM-LST');
      doc
        ..setHeadline(next, 'nextPage')
        ..setFormField('$next/content', 'memberType', 'string');
      expect(await _run('list-paging', doc), isEmpty);

      doc.setFormField('$page/content', 'memberType', 'string');
      final other = doc.addListItem('${ops[1]}/SVOPM-RESM-LST');
      doc
        ..setHeadline(other, 'nextPage')
        ..setFormField('$other/content', 'memberType', 'string');
      final name = doc.formField('${ops[1]}/content', 'operationName');
      expect(await _run('list-paging', doc), [
        'listOrders: `page` is string, not json',
        '$name: `nextPage` on an operation that lists nothing',
      ]);
    });

    test('UAMSC-4: tenant-suspended-list — the operations naming the code are '
        'the registry\'s list', () async {
      final doc = _load();
      final ops = _items(doc, '$_ops/SVOPE-OPER-LST');
      doc
        ..setFormField('${ops[0]}/content', 'operationName', 'signIn')
        ..setContent(
          '$_ops/content',
          '- **Suspended tenants** (C1.14). The operations `signIn` answer '
              '`UAM-403-TENANT-SUSPENDED`.\n- **Lists** page.',
        )
        ..setFormField(
          '${ops[0]}/content',
          'errorCodes',
          'UAM-403-TENANT-SUSPENDED',
        );
      expect(await _run('tenant-suspended-list', doc), isEmpty);

      final other = doc.formField('${ops[1]}/content', 'operationName');
      doc
        ..setFormField(
          '${ops[0]}/content',
          'errorCodes',
          'UAM-403-ACCESS-DENIED',
        )
        ..setFormField(
          '${ops[1]}/content',
          'errorCodes',
          'UAM-403-TENANT-SUSPENDED',
        );
      expect(await _run('tenant-suspended-list', doc), [
        'signIn is in the registry\'s list, does not name UAM-403-TENANT-SUSPENDED',
        '$other answers UAM-403-TENANT-SUSPENDED, not in the registry\'s list',
      ]);
    });

    test('UAMSC-5: responsive-screen-rule — a rule names every screen bar the '
        'server pages', () async {
      final doc = _load();
      final rule = doc.addListItem(_rules);
      doc.setFormField('$rule/content', 'screenId', 'SCREN-ITEM-SCR-01');
      expect(await _run('responsive-screen-rule', doc), [
        'no responsive screen rule names SCREN-ITEM-SCR-02',
      ]);
      // A server page of the inventory, while the document says they share
      // one layout, needs none.
      doc.setContent(
        '${_items(doc, _screens).first.replaceFirst(RegExp(r'/SCREN-ITEM-LST-1$'), '')}/content',
        '| `SCR-02` | Server page | m | Yes | public |\n\n'
            'The server-rendered pages are one centred column at every width.',
      );
      expect(await _run('responsive-screen-rule', doc), isEmpty);
    });

    test('UAMSC-6: interface-core-dependency — every interface cites a '
        'dependency entry that exists', () async {
      final doc = _load();
      final dep = doc.addListItem(_dependencies, sectionId: 'DEPRE-DEPS-CORE');
      doc.setFormField('$dep/content', 'description', 'tom_core');
      final a = doc.addListItem(_interfaces, sectionId: 'EIE-INTE-A');
      doc.setContent('$a/content', 'Built on `DEPRE-DEPS-CORE`.');
      expect(await _run('interface-core-dependency', doc), isEmpty);

      final b = doc.addListItem(_interfaces, sectionId: 'EIE-INTE-B');
      doc
        ..setContent('$b/content', 'Built on nothing.')
        ..setContent(
          '$a/content',
          'Built on `DEPRE-DEPS-GONE`; see `DEPRE-DEPS-LST`.',
        );
      expect(await _run('interface-core-dependency', doc), [
        'EIE-INTE-A cites DEPRE-DEPS-GONE, which no dependency entry is',
        'EIE-INTE-B cites no dependency entry',
        'DEPRE-DEPS-GONE is cited and no dependency entry',
      ]);
    });

    test('UAMSC-7: key-working-assumptions — no key\'s description names a '
        'working assumption', () async {
      final doc = _load();
      final key = _items(doc, _keys).first;
      expect(await _run('key-working-assumptions', doc), isEmpty);
      doc.setFormField(
        '$key/content',
        'description',
        'Shown as a Working Assumption for now.',
      );
      final k = doc.formField('$key/content', 'key');
      expect(await _run('key-working-assumptions', doc), [
        'the description of $k names a working assumption',
      ]);
    });

    test('UAMSC-8: operation-preamble — the preamble mentions the idempotency '
        'key exactly when the operation takes one', () async {
      final doc = _load();
      final op = _items(doc, '$_ops/SVOPE-OPER-LST').first;
      doc
        ..setFormField('$op/SVOCT', 'idempotency', 'idempotentWithKey')
        ..setContent(
          '$op/content',
          '- **Idempotency:** takes an idempotency key',
        );
      expect(
        (await _run(
          'operation-preamble',
          doc,
        )).where((l) => l.contains('idempotency key')),
        isEmpty,
      );
      doc.setFormField('$op/SVOCT', 'idempotency', 'idempotent');
      expect(
        await _run('operation-preamble', doc),
        contains('preamble idempotency key mention vs idempotent'),
      );
    });
  });
}
