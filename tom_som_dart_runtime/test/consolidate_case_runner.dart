// The consolidation tier of the conformance corpus
// (`tom_specs_release_cycles.md` §RCY-PRM-DLV, §RCY-MAJ): `consolidate` —
// `tom_som_conformance/corpus/consolidate_cases.json` over the release
// tier's model and documents (`release.meta.json`,
// `release/release.sbp.tomspecs.yaml`, `release/release.prm.tomspecs.yaml`);
// golden log `tom_som_conformance/golden/consolidate/dart.log`. The Dart
// reference writes the case file and the log (`UPDATE_CORPUS=1` or
// `UPDATE_CONSOLIDATE=1`); the TypeScript runtime replays the same file and
// writes `golden/consolidate/typescript.log`, which must equal it.
//
// A case: `name`; `releases`, each `{name, edits}` — the corpus `PRM` read
// and edited (ops formField, clear, addItem, as the release-folder tier
// reads them), read with the corpus Blueprint as its release's copy; and
// `expect`, the result (SpecConsolidation.toJson).
library;

import 'dart:convert';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'release_case_runner.dart';

/// The description of `consolidate_cases.json`.
const consolidateCasesDescription =
    'The consolidation of a major (tom_specs_release_cycles.md '
    '§RCY-PRM-DLV, §RCY-MAJ): consolidate reads the released releases\' '
    'delivery records and answers per feature, requirement and stage the '
    'release that delivered it, per change item its release, status, the '
    'releases and lines it was delivered on (a replay adds its line, a '
    'taken-in item counts once at its original release), what was planned '
    'and not delivered, the open dependency changes of the newest release '
    'and the findings deliveredWithoutRelease, deliveredTwice, notReleased, '
    'baseMissing. Model: release.meta.json; document files are relative to '
    'this folder. Replayed by the Dart and TypeScript runtimes; their logs '
    'are golden/consolidate/<language>.log.';

// ---------------------------------------------------------------------------
// The case inputs
// ---------------------------------------------------------------------------

const _prm = 'release.prm.tomspecs.yaml';
const _rel = 'PRM/release/content';
const _items = 'PRM/CHI-ITEM-LST';
const _dlr = 'PRM/deliveryRecord';

Map<String, Object?> _ff(String path, String field, String value) => {
  'op': 'formField',
  'path': path,
  'field': field,
  'value': value,
};

Map<String, Object?> _add(String list, String id) => {
  'op': 'addItem',
  'path': list,
  'sectionId': id,
};

/// One change item: `[n, category, status, features, requirements, stages,
/// replaces]`.
typedef _I = (int, String, String, String, String, String, String);

/// A release of tom_uam: the corpus `PRM` emptied of its change set,
/// release lists and delivery record, then filled.
Map<String, Object?> _release(
  String version,
  String kind,
  String status,
  String base, {
  List<_I> items = const [],
  List<(String, bool)> delivered = const [],
  List<(String, String)> switchedOff = const [],
  List<(String, String)> featureStatus = const [],
  String stagesDelivered = '',
}) => {
  'name': '$version/$_prm',
  'edits': [
    _ff(_rel, 'version', version),
    _ff(_rel, 'kind', kind),
    _ff(_rel, 'status', status),
    _ff(_rel, 'base', base),
    {'op': 'clear', 'path': _items},
    {'op': 'clear', 'path': _dlr},
    {'op': 'clear', 'path': 'PRM/release/TAKREL-TAKE-LST'},
    {'op': 'clear', 'path': 'PRM/release/REPREL-REPL-LST'},
    for (final (n, cat, st, f, q, s, rep) in items) ...[
      _add(_items, 'CHI-ITEM-$n'),
      _ff('$_items-$n/content', 'category', cat),
      _ff('$_items-$n/content', 'status', st),
      _ff('$_items-$n/content', 'features', f),
      _ff('$_items-$n/content', 'requirements', q),
      _ff('$_items-$n/content', 'stages', s),
      _ff('$_items-$n/content', 'replaces', rep),
    ],
    for (var i = 0; i < delivered.length; i++) ...[
      _add('$_dlr/DELITE-ITEM-LST', 'DELITE-ITEM-${i + 1}'),
      _ff(
        '$_dlr/DELITE-ITEM-LST-${i + 1}/content',
        'changeItem',
        delivered[i].$1,
      ),
      _ff(
        '$_dlr/DELITE-ITEM-LST-${i + 1}/content',
        'delivered',
        '${delivered[i].$2}',
      ),
    ],
    for (var i = 0; i < switchedOff.length; i++) ...[
      _add('$_dlr/SWOFEA-SWIT-LST', 'SWOFEA-SWIT-${i + 1}'),
      _ff(
        '$_dlr/SWOFEA-SWIT-LST-${i + 1}/content',
        'feature',
        switchedOff[i].$1,
      ),
      _ff(
        '$_dlr/SWOFEA-SWIT-LST-${i + 1}/content',
        'dependency',
        switchedOff[i].$2,
      ),
    ],
    for (var i = 0; i < featureStatus.length; i++) ...[
      _add('$_dlr/FEDLST-FEAT-LST', 'FEDLST-FEAT-${i + 1}'),
      _ff(
        '$_dlr/FEDLST-FEAT-LST-${i + 1}/content',
        'feature',
        featureStatus[i].$1,
      ),
      _ff(
        '$_dlr/FEDLST-FEAT-LST-${i + 1}/content',
        'status',
        featureStatus[i].$2,
      ),
    ],
    if (stagesDelivered.isNotEmpty)
      _ff('$_dlr/content', 'stagesDelivered', stagesDelivered),
  ],
};

/// The initial development 1.0.0: the first feature, its requirement and
/// the first stage delivered.
Map<String, Object?> _initial() => _release(
  '1.0.0',
  'initial',
  'released',
  '',
  items: [
    (
      1,
      'cFeature',
      'delivered',
      'FPE-ITEM-1',
      'FRE-REQU-1',
      'STAGE-STAG-1',
      '',
    ),
  ],
  delivered: [('CHI-ITEM-1', true)],
  stagesDelivered: 'STAGE-STAG-1',
);

/// The patch 1.0.1: a fix of FRE-REQU-2, delivered.
Map<String, Object?> _patch({
  String version = '1.0.1',
  String base = '1.0.0',
}) => _release(
  version,
  'patch',
  'released',
  base,
  items: [(1, 'dFix', 'delivered', '', 'FRE-REQU-2', '', '')],
  delivered: [('CHI-ITEM-1', true)],
);

/// Every case's inputs, in order.
List<Map<String, Object?>> consolidateCaseInputs() {
  Map<String, Object?> c(String name, List<Map<String, Object?>> releases) => {
    'name': name,
    'releases': releases,
  };
  return [
    c('a major: three released releases and one in work', [
      _initial(),
      _patch(),
      _release(
        '1.1.0',
        'minor',
        'released',
        '1.0.0',
        items: [
          (
            1,
            'cFeature',
            'specified',
            'FPE-ITEM-2',
            'FRE-REQU-1',
            'STAGE-STAG-2',
            '',
          ),
          (2, 'aRequest', 'proposed', '', '', '', ''),
          (3, 'dFix', 'taken', '', 'FRE-REQU-2', '', ''),
        ],
        delivered: [('CHI-ITEM-1', false)],
        switchedOff: [('FPE-ITEM-2', 'Billing: the invoice export interface')],
      ),
      _release(
        '1.2.0',
        'minor',
        'inWork',
        '1.1.0',
        items: [(1, 'cFeature', 'realized', 'FPE-ITEM-2', '', '', '')],
        delivered: [('CHI-ITEM-1', true)],
      ),
    ]),
    c('a replay on two lines: the item delivered on both', [
      _initial(),
      _patch(),
      _release('1.1.0', 'minor', 'released', '1.0.0'),
      _release(
        '1.1.1',
        'patch',
        'released',
        '1.1.0',
        items: [
          (1, 'dFix', 'delivered', '', 'FRE-REQU-2', '', '1.0.1:CHI-ITEM-1'),
        ],
        delivered: [('CHI-ITEM-1', true)],
      ),
    ]),
    c('a replay on its own line: no second delivery', [
      _initial(),
      _patch(),
      _release(
        '1.0.2',
        'patch',
        'released',
        '1.0.1',
        items: [
          (1, 'dFix', 'delivered', '', 'FRE-REQU-2', '', '1.0.1:CHI-ITEM-1'),
        ],
        delivered: [('CHI-ITEM-1', true)],
      ),
    ]),
    c('a take-in: the item counted once, at its original release', [
      _initial(),
      _patch(),
      _release(
        '1.1.0',
        'minor',
        'released',
        '1.0.0',
        delivered: [('1.0.1:CHI-ITEM-1', true)],
      ),
    ]),
    c('deliveredTwice: an item delivered again on its own line', [
      _initial(),
      _patch(),
      _release(
        '1.0.2',
        'patch',
        'released',
        '1.0.1',
        delivered: [('1.0.1:CHI-ITEM-1', true)],
      ),
    ]),
    c('deliveredTwice: a feature delivered by two releases of one line', [
      _initial(),
      _release(
        '1.0.1',
        'patch',
        'released',
        '1.0.0',
        featureStatus: [('FPE-ITEM-1', 'Delivered')],
      ),
    ]),
    c('a feature switched off, then delivered by a later release', [
      _initial(),
      _release(
        '1.1.0',
        'minor',
        'released',
        '1.0.0',
        items: [
          (1, 'cFeature', 'delivered', 'FPE-ITEM-2', '', 'STAGE-STAG-2', ''),
        ],
        delivered: [('CHI-ITEM-1', true)],
        switchedOff: [('FPE-ITEM-2', 'Billing')],
      ),
      _release(
        '1.2.0',
        'minor',
        'released',
        '1.1.0',
        items: [(1, 'cFeature', 'delivered', 'FPE-ITEM-2', '', '', '')],
        delivered: [('CHI-ITEM-1', true)],
        stagesDelivered: 'STAGE-STAG-2',
      ),
    ]),
    c('baseMissing: a release whose base was not given', [
      _initial(),
      _patch(version: '1.0.2', base: '1.0.1'),
    ]),
    c('nothing released: everything left out', [
      _release('2.0.0', 'major', 'planned', '1.2.0'),
    ]),
  ];
}

// ---------------------------------------------------------------------------
// Replaying a case
// ---------------------------------------------------------------------------

SpecDocument _load(ReleaseCaseContext ctx, String file, List edits) {
  final doc = ctx.load(file);
  for (final e in edits.cast<Map>()) {
    final path = e['path'] as String;
    switch (e['op']) {
      case 'formField':
        doc.setFormField(path, e['field'] as String, e['value'] as String);
      case 'clear':
        doc.removeValuesUnder(path);
      case 'addItem':
        doc.addListItem(path, sectionId: e['sectionId'] as String);
      default:
        throw ArgumentError('unknown edit ${e['op']}');
    }
  }
  return doc;
}

/// The outcome of case [c], as its `expect`.
Map<String, Object?> runConsolidateCase(
  Map<String, dynamic> c,
  ReleaseCaseContext ctx,
) => consolidate([
  for (final r in (c['releases'] as List).cast<Map>())
    SpecRelease.read(
      SpecDocumentSet(ctx.model, {
        r['name'] as String: _load(ctx, releasePrmFile, r['edits'] as List),
        'release.sbp.tomspecs.yaml': ctx.load(releaseSbpFile),
      }),
    )!,
]).toJson();

// ---------------------------------------------------------------------------
// The golden log
// ---------------------------------------------------------------------------

/// The log format version.
const consolidateLogFormat = 1;

String _esc(String s) => s
    .replaceAll(r'\', r'\\')
    .replaceAll('\n', r'\n')
    .replaceAll('\r', r'\r')
    .replaceAll('\t', r'\t');

String _opt(Object? v) => v == null ? '-' : _esc('$v');

String _ids(Object? v) => (v as List).isEmpty ? '-' : v.join(',');

/// The log of every case: a header, then per case a `CASE` line, `RELEASES`
/// and `LEFTOUT`, a `FEATURE` / `REQUIREMENT` / `STAGE` line per entry (id,
/// delivered by, delivered in, switched off in, planned), an `ITEM` line per
/// change item (item, status, replaces, delivered in, lines, replayed by),
/// `NOTITEM`, `NOTFEATURE` and `NOTSTAGE` lines for what was not delivered,
/// an `OPEN` line per open dependency change and a `FINDING` line per
/// finding. Fields are separated by a tab; text is escaped (`\\`, `\n`,
/// `\r`, `\t`); a missing value is `-`; a list is joined with `,`.
String consolidateLog(List<Map<String, dynamic>> cases) {
  final b = StringBuffer()
    ..writeln('# TomSpecs SOM consolidation — corpus/consolidate_cases.json.')
    ..writeln('# Dart and TypeScript must emit byte-identical output.')
    ..writeln('FORMAT\t$consolidateLogFormat');
  for (var i = 0; i < cases.length; i++) {
    final c = cases[i];
    final e = (c['expect'] as Map).cast<String, Object?>();
    b
      ..writeln('CASE\t$i\t${c['name']}')
      ..writeln('MAJOR\t${_opt(e['product'])}\t${_opt(e['major'])}')
      ..writeln('RELEASES\t${_ids(e['releases'])}')
      ..writeln('LEFTOUT\t${_ids(e['leftOut'])}');
    for (final (tag, key) in [
      ('FEATURE', 'features'),
      ('REQUIREMENT', 'requirements'),
      ('STAGE', 'stages'),
    ]) {
      for (final x in (e[key] as List).cast<Map>()) {
        b.writeln(
          '$tag\t${x['id']}\t${_opt(x['deliveredBy'])}\t'
          '${_ids(x['deliveredIn'])}\t${_ids(x['switchedOffIn'])}\t'
          '${x['planned']}',
        );
      }
    }
    for (final x in (e['items'] as List).cast<Map>()) {
      b.writeln(
        'ITEM\t${x['item']}\t${_opt(x['status'])}\t${_opt(x['replaces'])}\t'
        '${_ids(x['deliveredIn'])}\t${_ids(x['lines'])}\t'
        '${_ids(x['replayedBy'])}',
      );
    }
    final nd = (e['notDelivered'] as Map).cast<String, Object?>();
    for (final x in (nd['items'] as List).cast<Map>()) {
      b.writeln(
        'NOTITEM\t${x['item']}\t${_opt(x['status'])}\t${x['recorded']}',
      );
    }
    for (final x in (nd['switchedOff'] as List).cast<Map>()) {
      b.writeln(
        'NOTFEATURE\t${x['feature']}\t${x['release']}\t'
        '${_opt(x['dependency'])}',
      );
    }
    for (final s in (nd['stages'] as List)) {
      b.writeln('NOTSTAGE\t$s');
    }
    for (final x in (e['openDependencyChanges'] as List).cast<Map>()) {
      b.writeln(
        'OPEN\t${x['release']}\t${x['id']}\t${_opt(x['status'])}\t'
        '${_opt(x['title'])}',
      );
    }
    for (final f in (e['findings'] as List).cast<Map>()) {
      b.writeln(
        'FINDING\t${f['code']}\t${f['release']}\t${_opt(f['concerns'])}\t'
        '${_esc('${f['message']}')}',
      );
    }
  }
  return b.toString();
}

/// The file `consolidate_cases.json`.
Map<String, Object?> buildConsolidateCases(ReleaseCaseContext ctx) => {
  'description': consolidateCasesDescription,
  'model': 'release.meta.json',
  'cases': [
    for (final c in consolidateCaseInputs())
      {
        ...c,
        'expect': jsonDecode(
          jsonEncode(
            runConsolidateCase(
              jsonDecode(jsonEncode(c)) as Map<String, dynamic>,
              ctx,
            ),
          ),
        ),
      },
  ],
};
