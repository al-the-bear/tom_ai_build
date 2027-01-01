// The generic gate checklists (tom_specs_model/doc/gate_checklists/) are held
// to tom_specs_gate_checklists.md §3, and to the criteria tables of
// tom_specs_project_flow.md §PF-GAT-G0..G8, GS, GE and GR they expand: every
// criterion has at least one item, and every item names a criterion of its
// gate.
//
// A split phase (3 to 6) has two gates, G<N>.1 and G<N>.2, each with its own
// checklist (`G3.1.checklist.yaml`) and its own criteria table under the
// phase's section (`#### PF-GAT-G3-1`). Their item ids keep the phase's
// prefix (`G3-SBP-1`), so an id stays what it was before the split.
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

final _docDir = p.normalize(
  p.join(Directory.current.path, '..', 'tom_specs_model', 'doc'),
);

const _methods = {'tool', 'query', 'reading', 'sign-off'};
const _itemKeys = {
  'id',
  'criterion',
  'inspect',
  'method',
  'how',
  'evidence',
  'pass',
  'parameters',
  'notApplicable',
  'advisory',
};
const _requiredItemKeys = {
  'id',
  'criterion',
  'inspect',
  'method',
  'how',
  'evidence',
  'pass',
};

/// The flow's section id of [gate]: `G3` → `PF-GAT-G3`, `G3.1` → `PF-GAT-G3-1`
/// (a section id holds no dot).
String _sectionOf(String gate) => 'PF-GAT-${gate.replaceAll('.', '-')}';

/// The prefix of [gate]'s item ids: the phase's gate, `G3` for G3.1 and G3.2.
String _idPrefixOf(String gate) => gate.split('.').first;

/// The criterion column of [gate]'s table in the project flow: the first
/// table under its heading (`### PF-GAT-G2`, or `#### PF-GAT-G3-1` below a
/// split phase's `### PF-GAT-G3`), up to the next heading.
List<String> _criteriaOf(String flow, String gate) {
  final lines = flow.split('\n');
  final heading = RegExp('^#{3,4} ${RegExp.escape(_sectionOf(gate))} ');
  final start = lines.indexWhere(heading.hasMatch);
  if (start < 0) return const [];
  final criteria = <String>[];
  var inTable = false;
  for (final line in lines.skip(start + 1)) {
    if (line.startsWith('#')) break;
    if (line.startsWith('|')) {
      final cell = line.split('|')[1].trim();
      if (!inTable) {
        inTable = true; // the header row
        continue;
      }
      if (cell.startsWith('---')) continue;
      criteria.add(cell);
    } else if (inTable) {
      break;
    }
  }
  return criteria;
}

/// Every gate of the flow: G0 of every release, G1, G2, the two gates of each
/// split phase 3 to 6, G7, G8, GS of the short path, GE of the emergency path
/// and GR of Phase R.
const _gates = [
  'G0',
  'G1',
  'G2',
  'G3.1',
  'G3.2',
  'G4.1',
  'G4.2',
  'G5.1',
  'G5.2',
  'G6.1',
  'G6.2',
  'G7',
  'G8',
  'GS',
  'GE',
  'GR',
];

void main() {
  final flow = File(p.join(_docDir, 'tom_specs_project_flow.md'))
      .readAsStringSync();
  final files =
      Directory(p.join(_docDir, 'gate_checklists'))
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.checklist.yaml'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  test('GC-1: every gate of the flow has a generic checklist, a split '
      'phase one per gate', () {
    final names = files.map((f) => p.basename(f.path)).toSet();
    expect(names, containsAll(_gates.map((g) => '$g.checklist.yaml')));
    // A split phase has no checklist of its own any more.
    for (var n = 3; n <= 6; n++) {
      expect(names, isNot(contains('G$n.checklist.yaml')));
    }
  });

  test('GC-5: an item id is unique across all checklists — the two gates of a '
      'split phase share its prefix', () {
    final seen = <String, String>{};
    for (final file in files) {
      final doc = loadYaml(file.readAsStringSync()) as YamlMap;
      for (final item in (doc['items'] as YamlList).cast<YamlMap>()) {
        final id = item['id'] as String;
        final other = seen[id];
        expect(
          other,
          isNull,
          reason: '$id is in ${p.basename(file.path)} and $other',
        );
        seen[id] = p.basename(file.path);
      }
    }
  });

  for (final file in files) {
    final name = p.basename(file.path);
    group(name, () {
      final doc = loadYaml(file.readAsStringSync()) as YamlMap;
      final gate = name.substring(0, name.length - '.checklist.yaml'.length);

      test('GC-2: the header is the documented format', () {
        expect(doc['formatVersion'], 1);
        expect(doc['gate'], gate);
        expect(doc['title'], isA<String>());
        expect(doc['checklistVersion'], matches(RegExp(r'^\d+\.\d+\.\d+$')));
        expect(
          doc['criteria'],
          'tom_specs_project_flow.md §${_sectionOf(gate)}',
        );
        expect(doc['items'], isA<YamlList>());
      });

      final items = (doc['items'] as YamlList).cast<YamlMap>();

      test('GC-3: every item has the documented fields and a valid id', () {
        final ids = <String>{};
        for (final item in items) {
          final id = item['id'] as String;
          expect(
            id,
            matches(RegExp('^${_idPrefixOf(gate)}-[A-Z]+-[0-9]+\$')),
            reason: 'id shape',
          );
          expect(ids.add(id), isTrue, reason: '$id is not unique');
          expect(
            item.keys.toSet().difference(_itemKeys),
            isEmpty,
            reason: '$id has an unknown key',
          );
          for (final key in _requiredItemKeys) {
            expect(
              (item[key] as String?)?.trim(),
              isNotEmpty,
              reason: '$id lacks $key',
            );
          }
          expect(_methods, contains(item['method']), reason: '$id method');
          if (item.containsKey('advisory')) {
            expect(
              (item['advisory'] as String?)?.trim(),
              isNotEmpty,
              reason: '$id advisory says who decides on its result',
            );
            expect(
              item['criterion'] as String,
              endsWith('*(advisory)*'),
              reason: 'an advisory item names an advisory criterion',
            );
          } else {
            expect(
              item['criterion'] as String,
              isNot(endsWith('*(advisory)*')),
              reason: '$id names an advisory criterion: it is advisory',
            );
          }
          if (item.containsKey('notApplicable')) {
            expect(
              (item['notApplicable'] as String?)?.trim(),
              isNotEmpty,
              reason:
                  '$id notApplicable says how a release without the input '
                  'is judged',
            );
          }
        }
      });

      test(
        'GC-4: items cover exactly the criteria of §${_sectionOf(gate)}',
        () {
          final criteria = _criteriaOf(flow, gate);
          expect(criteria, isNotEmpty, reason: 'no criteria table found');
          final named = items.map((i) => i['criterion'] as String).toSet();
          expect(
            named.difference(criteria.toSet()),
            isEmpty,
            reason: 'items naming a criterion the gate does not have',
          );
          expect(
            criteria.toSet().difference(named),
            isEmpty,
            reason: 'criteria with no item',
          );
        },
      );
    });
  }
}
