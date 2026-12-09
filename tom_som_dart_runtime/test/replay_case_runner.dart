// The replay tier of the conformance corpus (`tom_specs_release_cycles.md`
// §RCY-PAR-REP): `replay`, `oweReplay` and `owedReplayStates` —
// `tom_som_conformance/corpus/replay_cases.json` over the release tier's
// model and documents (`release.meta.json`,
// `release/release.sbp.tomspecs.yaml`, `release/release.prm.tomspecs.yaml`:
// the minor 1.1.0 of tom_uam, its change items `CHI-ITEM-1` to
// `CHI-ITEM-6`); golden log `tom_som_conformance/golden/replay/dart.log`.
// The Dart reference writes the case file and the log (`UPDATE_CORPUS=1` or
// `UPDATE_REPLAY=1`); the TypeScript runtime replays the same file and
// writes `golden/replay/typescript.log`, which must equal it.
//
// A document of a case is `{name, file, edits}` as the release-folder tier
// reads it (ops formField, embedded, raw, changes, clear, addItem).
//
// Case kinds (each case: `name`, `kind`, the inputs below, `expect`):
//
// | kind | inputs | expect |
// | --- | --- | --- |
// | replay | items (document), onto {prm, documents}, request {version, line?, select?}, releases [document] | refused ({code, concerns, message}; `source` `replay` or `folder`) or null; result (SpecReplayResult.toJson) or null; prm (YAML) or null |
// | owe | release (document), items (document), date | refused or null; result (SpecOweReplayResult.toJson) or null; prm (YAML) or null |
// | states | release (document), product [document] | states (SpecOwedReplayState.toJson each) |
library;

import 'dart:convert';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'release_case_runner.dart';

const _prm = 'release.prm.tomspecs.yaml';

/// The description of `replay_cases.json`.
const replayCasesDescription =
    'A replay (tom_specs_release_cycles.md §RCY-PAR-REP): replay sets up a '
    'released release of another line as a new patch release on a released '
    'release — the release folder created from it, one change item per '
    'replayed item (title, category and links copied, replaces '
    '<version>:<item>, status proposed, no todo), the version in the PRM\'s '
    'replays; oweReplay records in a release in work that it owes a replay '
    '(owedReplays: version, date), owedReplayStates settles each owed '
    'replay by the replays of the product\'s release documents. Refusals: '
    'prmInvalid, notReleased, productMismatch, alreadyTakenIn, '
    'wrongDirection, unknownItem, nothingToReplay, kindRefusesCategory, '
    'notInWork, and the release folder\'s. Model: release.meta.json; '
    'document files are relative to this folder. Replayed by the Dart and '
    'TypeScript runtimes; their logs are golden/replay/<language>.log.';

// ---------------------------------------------------------------------------
// The case inputs
// ---------------------------------------------------------------------------

const _items = 'PRM/CHI-ITEM-LST';
const _owed = 'PRM/release/OWEREP-OWED-LST';

Map<String, Object?> _ff(String path, String field, String value) => {
  'op': 'formField',
  'path': path,
  'field': field,
  'value': value,
};

Map<String, Object?> _rel(String field, String value) =>
    _ff('PRM/release/content', field, value);

/// The corpus `PRM` named [name] with [edits].
Map<String, Object?> _prmDoc(String name, List<Map<String, Object?>> edits) => {
  'name': name,
  'file': releasePrmFile,
  'edits': edits,
};

/// The emergency 1.0.3 of tom_uam, released: the corpus's items, the
/// internal `CHI-ITEM-5` turned into a request and the feature `CHI-ITEM-1`
/// into a fix (a patch takes neither) unless [feature].
Map<String, Object?> _emergency([
  List<Map<String, Object?>> more = const [],
  bool feature = false,
]) => _prmDoc('1.0.3/$_prm', [
  _rel('version', '1.0.3'),
  _rel('kind', 'emergency'),
  _rel('status', 'released'),
  _rel('base', '1.0.0'),
  if (!feature) _ff('$_items-1/content', 'category', 'dFix'),
  _ff('$_items-5/content', 'category', 'aRequest'),
  ...more,
]);

/// The minor 1.1.0 released, with its Blueprint.
Map<String, Object?> _onto([List<Map<String, Object?>> more = const []]) => {
  'prm': _prmDoc(_prm, [_rel('status', 'released'), ...more]),
  'documents': [
    {
      'name': releaseSbpFile.split('/').last,
      'file': releaseSbpFile,
      'edits': <Object?>[],
    },
  ],
};

/// Every case's inputs, in order.
List<Map<String, Object?>> replayCaseInputs() {
  Map<String, Object?> rep(
    String name, {
    Map<String, Object?>? items,
    Map<String, Object?>? onto,
    Map<String, Object?> request = const {},
    List<Map<String, Object?>> releases = const [],
  }) => {
    'name': name,
    'kind': 'replay',
    'items': items ?? _emergency(),
    'onto': onto ?? _onto(),
    'request': {'version': '1.1.1', ...request},
    'releases': releases,
  };
  Map<String, Object?> owe(
    String name, {
    Map<String, Object?>? release,
    Map<String, Object?>? items,
  }) => {
    'name': name,
    'kind': 'owe',
    'release': release ?? _prmDoc(_prm, []),
    'items': items ?? _emergency(),
    'date': '2027-03-10',
  };
  List<Map<String, Object?>> owedEntry(int n, String version) => [
    {'op': 'addItem', 'path': _owed, 'sectionId': 'OWEREP-OWED-$n'},
    _ff('$_owed-$n/content', 'version', version),
  ];

  return [
    rep(
      'an emergency replayed onto a released minor: every item it did not '
      'drop or move',
    ),
    rep(
      'select: the items named, in the order named',
      request: {
        'select': ['CHI-ITEM-3', 'CHI-ITEM-2', 'CHI-ITEM-3'],
      },
    ),
    rep('the line given', request: {'line': '1.1.x'}),
    rep(
      'notReleased: the replayed release is in work',
      items: _emergency([_rel('status', 'inWork')]),
    ),
    rep(
      'notReleased: the release replayed onto is in work',
      onto: _onto([_rel('status', 'inWork')]),
    ),
    rep(
      'productMismatch: a release of another product',
      items: _emergency([_rel('product', 'tom_sqm')]),
    ),
    rep(
      'alreadyTakenIn: the release replayed onto took the version in',
      items: _emergency([_rel('version', '1.0.1'), _rel('kind', 'patch')]),
    ),
    rep(
      'wrongDirection: a minor does not flow into a minor',
      items: _emergency([_rel('kind', 'minor'), _rel('version', '1.0.9')]),
    ),
    rep(
      'wrongDirection: a later release does not flow back',
      items: _emergency([_rel('version', '1.1.4')]),
    ),
    rep(
      'unknownItem: no item of the replayed release',
      request: {
        'select': ['CHI-ITEM-9'],
      },
    ),
    rep(
      'unknownItem: an item the replayed release moved',
      request: {
        'select': ['CHI-ITEM-4'],
      },
    ),
    rep('nothingToReplay: nothing selected', request: {'select': <String>[]}),
    rep(
      'kindRefusesCategory: a patch takes no feature',
      items: _emergency(const [], true),
    ),
    rep(
      'prmInvalid: the replayed release document holds no release',
      items: {'name': 'empty', 'file': null, 'edits': <Object?>[]},
    ),
    rep(
      'the release folder refuses: the version is used already',
      releases: [
        _prmDoc('1.1.1/$_prm', [
          _rel('version', '1.1.1'),
          _rel('kind', 'patch'),
        ]),
      ],
    ),
    rep(
      'the release folder refuses: a patch is a patch step',
      request: {'version': '1.2.0'},
    ),
    owe('owed: recorded in the release in work'),
    owe(
      'owed again: nothing new written',
      release: _prmDoc(_prm, owedEntry(1, '1.0.3')),
    ),
    owe(
      'owed beside an earlier debt: the next entry',
      release: _prmDoc(_prm, owedEntry(1, '1.0.2')),
    ),
    owe(
      'notInWork: the release is released',
      release: _prmDoc(_prm, [_rel('status', 'released')]),
    ),
    owe(
      'notReleased: the replayed release is in work',
      items: _emergency([_rel('status', 'inWork')]),
    ),
    owe(
      'alreadyTakenIn: the release took the version in',
      items: _emergency([_rel('version', '1.0.1'), _rel('kind', 'patch')]),
    ),
    owe(
      'wrongDirection: a later release does not flow back',
      items: _emergency([_rel('version', '1.2.1')]),
    ),
    {
      'name':
          'settlement: replayed by a release of the product, open, '
          'another product ignored',
      'kind': 'states',
      'release': _prmDoc(_prm, [
        ...owedEntry(1, '1.0.3'),
        ...owedEntry(2, '1.0.4'),
        ...owedEntry(3, '1.0.2'),
      ]),
      'product': [
        _prmDoc('1.1.1/$_prm', [
          _rel('version', '1.1.1'),
          _rel('kind', 'patch'),
          _ff('PRM/release/REPREL-REPL-LST-1/content', 'version', '1.0.3'),
        ]),
        _prmDoc('other/$_prm', [
          _rel('product', 'tom_sqm'),
          _ff('PRM/release/REPREL-REPL-LST-1/content', 'version', '1.0.4'),
        ]),
        _prmDoc(_prm, []),
      ],
    },
  ];
}

// ---------------------------------------------------------------------------
// Replaying a case
// ---------------------------------------------------------------------------

/// The document [d] (`{name, file, edits}`) of a case, read and edited; a
/// `null` file is an empty document.
SpecDocument _load(ReleaseCaseContext ctx, Map d) {
  final file = d['file'] as String?;
  final doc = file == null ? SpecDocument() : ctx.load(file);
  for (final e in (d['edits'] as List).cast<Map>()) {
    final path = e['path'] as String;
    switch (e['op']) {
      case 'formField':
        doc.setFormField(path, e['field'] as String, e['value'] as String);
      case 'embedded':
        doc.setEmbedded(path, e['value'], model: ctx.model);
      case 'raw':
        final binding = doc.embeddedBinding;
        doc.embeddedBinding = null;
        doc.setContent(path, e['value'] as String);
        doc.embeddedBinding = binding;
      case 'changes':
        doc.setChanges(path, (e['value'] as List).cast<String>());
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

String _yaml(ReleaseCaseContext ctx, SpecDocument doc) {
  final root = ctx.model.roots.firstWhere(
    (r) => doc.hasValuesUnder(r.sectionId!),
  );
  return SpecDocumentYaml.encode(document: doc, tree: ctx.tree(root.type));
}

SpecRelease _read(ReleaseCaseContext ctx, Map d) => SpecRelease.read(
  SpecDocumentSet(ctx.model, {d['name'] as String: _load(ctx, d)}),
)!;

Map<String, Object?> _refused(Map<String, Object?> r, String source) => {
  'refused': {
    'source': source,
    'code': r['code'],
    'concerns': r['concerns'],
    'message': r['message'],
  },
  'result': null,
  'prm': null,
};

/// The outcome of case [c], as its `expect`.
Map<String, Object?> runReplayCase(
  Map<String, dynamic> c,
  ReleaseCaseContext ctx,
) {
  switch (c['kind']) {
    case 'replay':
      final request = (c['request'] as Map).cast<String, Object?>();
      final o = c['onto'] as Map;
      try {
        final r = replay(
          ctx.model,
          items: _load(ctx, c['items'] as Map),
          onto: SpecReleaseFolderBase(
            documents: {
              for (final d in (o['documents'] as List).cast<Map>())
                d['name'] as String: _load(ctx, d),
            },
            prmName: (o['prm'] as Map)['name'] as String,
            prm: _load(ctx, o['prm'] as Map),
          ),
          version: request['version'] as String,
          line: request['line'] as String?,
          select: (request['select'] as List?)?.cast<String>(),
          releases: [
            for (final d in (c['releases'] as List).cast<Map>()) _read(ctx, d),
          ],
        );
        return {
          'refused': null,
          'result': r.toJson(),
          'prm': _yaml(ctx, r.folder.prm),
        };
      } on SpecReplayRefusal catch (e) {
        return _refused(e.toJson(), 'replay');
      } on SpecReleaseFolderRefusal catch (e) {
        return _refused(e.toJson(), 'folder');
      }
    case 'owe':
      try {
        final r = oweReplay(
          ctx.model,
          release: _load(ctx, c['release'] as Map),
          items: _load(ctx, c['items'] as Map),
          date: c['date'] as String?,
        );
        return {
          'refused': null,
          'result': r.toJson(),
          'prm': _yaml(ctx, r.prm),
        };
      } on SpecReplayRefusal catch (e) {
        return _refused(e.toJson(), 'replay');
      }
    case 'states':
      return {
        'states': [
          for (final s in owedReplayStates(_read(ctx, c['release'] as Map), [
            for (final d in (c['product'] as List).cast<Map>()) _read(ctx, d),
          ]))
            s.toJson(),
        ],
      };
  }
  throw ArgumentError('unknown case kind ${c['kind']}');
}

// ---------------------------------------------------------------------------
// The golden log
// ---------------------------------------------------------------------------

/// The log format version.
const replayLogFormat = 1;

String _esc(String s) => s
    .replaceAll(r'\', r'\\')
    .replaceAll('\n', r'\n')
    .replaceAll('\r', r'\r')
    .replaceAll('\t', r'\t');

String _opt(Object? v) => v == null ? '-' : _esc('$v');

/// The log of every case: a header, then per case a `CASE` line and the
/// lines of its outcome — `REFUSED source code concerns message` for a
/// refusal; for a result `RESULT json` and `PRM yaml`; for a `states` case
/// `STATE version settled settledBy` per owed replay. Fields are separated
/// by a tab; text is escaped (`\\`, `\n`, `\r`, `\t`); a missing value is
/// `-`; a JSON value is compact JSON, keys in their order.
String replayLog(List<Map<String, dynamic>> cases) {
  final b = StringBuffer()
    ..writeln('# TomSpecs SOM replays — corpus/replay_cases.json.')
    ..writeln('# Dart and TypeScript must emit byte-identical output.')
    ..writeln('FORMAT\t$replayLogFormat');
  for (var i = 0; i < cases.length; i++) {
    final c = cases[i];
    final e = (c['expect'] as Map).cast<String, Object?>();
    b.writeln('CASE\t$i\t${c['kind']}\t${c['name']}');
    if (c['kind'] == 'states') {
      for (final s in (e['states'] as List).cast<Map>()) {
        final by = (s['settledBy'] as List);
        b.writeln(
          'STATE\t${_opt((s['owed'] as Map)['version'])}\t${s['settled']}\t'
          '${by.isEmpty ? '-' : _esc(by.join(','))}',
        );
      }
      continue;
    }
    if (e['refused'] case final Map r) {
      b.writeln(
        'REFUSED\t${r['source']}\t${r['code']}\t${_opt(r['concerns'])}\t'
        '${_opt(r['message'])}',
      );
      continue;
    }
    b
      ..writeln('RESULT\t${_esc(jsonEncode(e['result']))}')
      ..writeln('PRM\t${_esc(e['prm'] as String)}');
  }
  return b.toString();
}

/// The file `replay_cases.json`: the inputs of every case with the outcome
/// the reference replays them to, as `expect`.
Map<String, Object?> buildReplayCases(ReleaseCaseContext ctx) => {
  'description': replayCasesDescription,
  'model': 'release.meta.json',
  'cases': [
    for (final c in replayCaseInputs())
      {
        ...c,
        'expect': jsonDecode(
          jsonEncode(
            runReplayCase(
              jsonDecode(jsonEncode(c)) as Map<String, dynamic>,
              ctx,
            ),
          ),
        ),
      },
  ],
};
