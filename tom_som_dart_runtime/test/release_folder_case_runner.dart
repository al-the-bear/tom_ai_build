// The release-folder tier of the conformance corpus
// (`tom_specs_release_cycles.md` §RCY-FLD-CRE, §RCY-FLD-INI, §RCY-PAR-ONE;
// `tom_specs_model_rules.md` §2.7): `createReleaseFolder` — the base's
// documents stripped of their heading change ids, the new `PRM` with its
// release part and the base's open state, and the refusals —
// `tom_som_conformance/corpus/release_folder_cases.json`, replayed by the
// Dart and TypeScript runtimes; golden log
// `tom_som_conformance/golden/release_folder/dart.log`.
//
// The cases use the release tier's model and documents (`release.meta.json`,
// `release/release.sbp.tomspecs.yaml`, `release/release.prm.tomspecs.yaml`,
// written by `release_case_runner.dart`). The Dart reference writes the case
// file and the log (`UPDATE_CORPUS=1` or `UPDATE_RELEASE_FOLDER=1`) and, on
// every run, replays the committed cases.
//
// A document of a case is `{name, file, edits}`: the corpus file read from
// YAML (bound to the model's embedded members, as `SpecDocument.fromYaml`
// binds it), named `name`, its `edits` applied in order:
//
// | op | fields | does |
// | --- | --- | --- |
// | formField | path, field, value | setFormField ("" clears) |
// | embedded | path, value | setEmbedded (the model, the bundled schemas) |
// | raw | path, value | setContent with the embedded binding off (a value that does not read) |
// | changes | path, value (list) | setChanges ([] clears) |
// | clear | path | removeValuesUnder |
// | addItem | path, sectionId | addListItem (the list at path) |
//
// Case kinds (each case: `name`, `kind`, the inputs below, `expect`):
//
// | kind | inputs | expect |
// | --- | --- | --- |
// | versions | pairs [[base, version]] | rows [[base, version, order, bump]] — order `below` / `equal` / `above` (compareReleaseVersions), bump `major` / `minor` / `patch` or null (releaseVersionBump) |
// | create | request {product, version, kind, line?, prmName?}, base? {prm, documents}, releases [document] | refused (SpecReleaseFolderRefusal.toJson) or null; folder (SpecReleaseFolder.toJson) or null; documents {name: YAML}; prm (YAML) |
//
// The YAML is `SpecDocumentYaml.encode` with the root's tree and no model
// version stamp. A release of `releases` is read from its one document,
// named in its set by `name`.
library;

import 'dart:convert';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'release_case_runner.dart';

const _prm = 'release.prm.tomspecs.yaml';

/// The description of `release_folder_cases.json`.
const releaseFolderCasesDescription =
    'A release folder created from its base (tom_specs_release_cycles.md '
    '§RCY-FLD-CRE, §RCY-FLD-INI, §RCY-PAR-ONE; tom_specs_model_rules.md '
    '§2.7): createReleaseFolder — the base documents with their heading '
    'change ids stripped, the new PRM with its release part and the open '
    'state of the base PRM, and the refusals. Model: release.meta.json; '
    'document files are relative to this folder. Replayed by the Dart and '
    'TypeScript runtimes; their logs are golden/release_folder/<language>.log.';

// ---------------------------------------------------------------------------
// The case inputs
// ---------------------------------------------------------------------------

Map<String, Object?> _ff(String path, String field, String value) => {
  'op': 'formField',
  'path': path,
  'field': field,
  'value': value,
};

Map<String, Object?> _rel(String field, String value) =>
    _ff('PRM/release/content', field, value);

/// The base `PRM` (the corpus's minor 1.1.0) released, with [edits] after.
Map<String, Object?> _basePrm([List<Map<String, Object?>> edits = const []]) =>
    {
      'name': _prm,
      'file': releasePrmFile,
      'edits': [_rel('status', 'released'), ...edits],
    };

Map<String, Object?> _doc(
  String file, {
  String? name,
  List<Map<String, Object?>> edits = const [],
}) => {'name': name ?? file.split('/').last, 'file': file, 'edits': edits};

/// The corpus's base dependency change with [top] merged into the entry.
Map<String, Object?> _dep(Map<String, Object?> top) => {
  ...(jsonDecode(jsonEncode(releaseBaseDependencyChanges.first)) as Map)
      .cast<String, Object?>(),
  ...top,
};

/// The corpus's base dependency change as [id], needed by the later release
/// [release] (`spec.neededBy.release`).
Map<String, Object?> _depFor(String id, String release) {
  final d = _dep({'id': id, 'title': 'Needed by $release'});
  final spec = (d['spec'] as Map).cast<String, Object?>();
  return {
    ...d,
    'spec': {
      ...spec,
      'neededBy': {
        ...(spec['neededBy'] as Map).cast<String, Object?>(),
        'release': release,
      },
    },
  };
}

/// The open state of the base: three dependency changes (in work,
/// completed, cancelled) and three synchronization points (open, agreed,
/// differences, the last with a stored id of its own).
const _syncList = 'PRM/SYNPOI-SYNC-LST';
final List<Map<String, Object?>> _openState = [
  {
    'op': 'embedded',
    'path': 'PRM/dependencyChanges/content',
    'value': [
      _dep({}),
      _dep({'id': 'DEP-2', 'title': 'Audit stream', 'status': 'completed'}),
      _dep({'id': 'DEP-3', 'title': 'Group sync', 'status': 'cancelled'}),
      _dep({'id': 'DEP-4', 'title': 'Billing export', 'status': 'blocked'}),
    ],
  },
  {'op': 'addItem', 'path': _syncList, 'sectionId': 'SYNPOI-SYNC-2'},
  _ff('$_syncList-2/content', 'partnerProduct', 'PRV-PROV-1'),
  _ff('$_syncList-2/content', 'position', 'beforeRelease'),
  _ff('$_syncList-2/content', 'state', 'agreed'),
  _ff('$_syncList-2/content', 'agreedDate', '2027-04-20'),
  {'op': 'addItem', 'path': _syncList, 'sectionId': 'SYNPOI-SYNC-7'},
  _ff('$_syncList-3/content', 'partnerProduct', 'PRV-PROV-1'),
  _ff('$_syncList-3/content', 'partnerRelease', '2.4.0'),
  _ff('$_syncList-3/content', 'position', 'beforePhase4'),
  _ff('$_syncList-3/content', 'state', 'differences'),
  _ff('$_syncList-3/SYNPOI-SHAR-REF', 'refs', 'SHSEC-SHAR-1'),
  {
    'op': 'changes',
    'path': '$_syncList-3',
    'value': ['CHI-ITEM-1'],
  },
];

/// A release of the product: the base `PRM` at [version] with [edits],
/// named `<version>/release.prm.tomspecs.yaml`.
Map<String, Object?> _release(
  String version,
  List<Map<String, Object?>> edits,
) => {
  'name': '$version/$_prm',
  'file': releasePrmFile,
  'edits': [_rel('version', version), ...edits],
};

/// The releases of a product whose 1.0.0 (the initial development) is
/// released and whose 1.1.0 (a minor) is in work.
List<Map<String, Object?>> _line([
  List<Map<String, Object?>> more = const [],
]) => [
  _release('1.0.0', [
    _rel('status', 'released'),
    _rel('kind', 'initial'),
    _rel('base', ''),
  ]),
  _release('1.1.0', []),
  ...more,
];

/// The base `PRM` of the initial development 1.0.0, released.
Map<String, Object?> _initialBase() => _basePrm([
  _rel('version', '1.0.0'),
  _rel('kind', 'initial'),
  _rel('base', ''),
]);

/// Every case's inputs, in order.
List<Map<String, Object?>> releaseFolderCaseInputs() {
  Map<String, Object?> create(
    String name,
    Map<String, Object?> request, {
    Map<String, Object?>? base,
    List<Map<String, Object?>> releases = const [],
  }) => {
    'name': name,
    'kind': 'create',
    'request': {'product': 'tom_uam', ...request},
    'base': base,
    'releases': releases,
  };
  Map<String, Object?> base([
    List<Map<String, Object?>> prmEdits = const [],
    List<Map<String, Object?>>? documents,
  ]) => {
    'prm': _basePrm(prmEdits),
    'documents': documents ?? [_doc(releaseSbpFile)],
  };
  Map<String, Object?> minor(String version) => {
    'version': version,
    'kind': 'minor',
  };

  return [
    {
      'name': 'versions',
      'kind': 'versions',
      'pairs': [
        ['1.0.0', '1.0.1'],
        ['1.0.0', '1.0.12'],
        ['1.0.9', '1.0.10'],
        ['1.1.0', '1.2.0'],
        ['1.1.3', '1.2.0'],
        ['1.1.3', '1.2.1'],
        ['1.4.2', '2.0.0'],
        ['1.4.2', '3.0.0'],
        ['1.4.2', '2.1.0'],
        ['1.1.0', '1.1.0'],
        ['1.1.0', '1.0.9'],
        ['2.0.0', '1.9.9'],
        ['1.1.0', '1.2.0-rc.1'],
        ['1.2.0-rc.1', '1.2.0'],
        ['1.2.0-rc.1', '1.2.0-rc.2'],
        ['1.2.0-rc.2', '1.2.0-rc.10'],
        ['1.2.0-alpha', '1.2.0-1'],
        ['1.2.0-alpha', '1.2.0-alpha.1'],
        ['1.2.0-beta', '1.2.0-alpha'],
        ['1.2.0+build.1', '1.2.0+build.2'],
        ['99999999999999999999.0.0', '100000000000000000000.0.0'],
      ],
    },

    // --- folders created -------------------------------------------------
    create('minor-from-released', minor('1.2.0'), base: base(_openState)),
    // The base holds entries a later release needs: the new release's own
    // lose `neededBy.release`, one for a release after it keeps it.
    create(
      'minor-carries-the-entries-it-needs',
      minor('1.2.0'),
      base: base([
        {
          'op': 'embedded',
          'path': 'PRM/dependencyChanges/content',
          'value': [
            _dep({}),
            _depFor('DEP-5', '1.2.0'),
            _depFor('DEP-6', 'tom_uam@1.3.0'),
          ],
        },
      ]),
    ),
    create('major-from-released', {
      'version': '2.0.0',
      'kind': 'major',
    }, base: base(_openState)),
    create('patch-from-released', {
      'version': '1.1.1',
      'kind': 'patch',
    }, base: base()),
    create(
      'emergency-from-production-while-a-minor-is-in-work',
      {'version': '1.0.1', 'kind': 'emergency'},
      base: {
        'prm': _initialBase(),
        'documents': [_doc(releaseSbpFile)],
      },
      releases: _line(),
    ),
    create(
      'minor-with-the-line-free',
      minor('1.2.0'),
      base: base(),
      releases: [
        _release('1.0.0', [
          _rel('status', 'released'),
          _rel('kind', 'initial'),
          _rel('base', ''),
        ]),
        _release('1.1.0', [_rel('status', 'released')]),
        _release('1.1.1', [_rel('kind', 'emergency'), _rel('base', '1.1.0')]),
        _release('1.3.0', [_rel('status', 'planned'), _rel('base', '1.1.0')]),
        _release('2.0.0', [_rel('kind', 'major'), _rel('line', '2.x')]),
      ],
    ),
    create('initial-development', {'version': '1.0.0', 'kind': 'initial'}),
    create('dated: the PRM carries its first revision entry', {
      ...minor('1.2.0'),
      'date': '2027-03-01',
    }, base: base()),
    create('dated and authored, the initial development', {
      'version': '1.0.0',
      'kind': 'initial',
      'date': '2027-01-15',
      'author': 'agent_release_master',
    }),
    create('line-and-name-given', {
      ...minor('1.2.0'),
      'line': 'one',
      'prmName': 'uam.prm.tomspecs.yaml',
    }, base: base()),
    create(
      'fragments',
      minor('1.2.0'),
      base: base([], [
        _doc(
          releaseSbpFile,
          name: 'release.sbp.registers.tomspecs.yaml',
          edits: [
            {'op': 'clear', 'path': 'SBP/requirements'},
          ],
        ),
        _doc(
          releaseSbpFile,
          name: 'release.sbp.requirements.tomspecs.yaml',
          edits: [
            for (final p in [
              'SBP/content',
              'SBP/SCOPE',
              'SBP/FPE-ITEM-LST',
              'SBP/STAGE-STAG-LST',
              'SBP/SHSEC-SHAR-LST',
              'SBP/EXTINT-ITEM-LST',
            ])
              {'op': 'clear', 'path': p},
          ],
        ),
      ]),
    ),
    create('base-without-documents', minor('1.2.0'), base: base([], [])),

    // --- refusals ----------------------------------------------------------
    create('refused-kind', {
      'version': '1.2.0',
      'kind': 'hotfix',
    }, base: base()),
    create('refused-no-product', {
      ...minor('1.2.0'),
      'product': '',
    }, base: base()),
    create('refused-version-not-semantic', minor('1.2'), base: base()),
    create('refused-initial-with-base', {
      'version': '1.0.0',
      'kind': 'initial',
    }, base: base()),
    create('refused-no-base', minor('1.2.0')),
    create(
      'refused-base-no-prm',
      minor('1.2.0'),
      base: {
        'prm': _doc(releaseSbpFile, name: _prm),
        'documents': <Object?>[],
      },
    ),
    create('refused-other-product', {
      ...minor('1.2.0'),
      'product': 'tom_forge',
    }, base: base()),
    create(
      'refused-base-in-work',
      minor('1.2.0'),
      base: base([_rel('status', 'inWork')]),
    ),
    create(
      'refused-base-withdrawn',
      minor('1.2.0'),
      base: base([_rel('status', 'withdrawn')]),
    ),
    create(
      'refused-base-version-not-semantic',
      minor('1.2.0'),
      base: base([_rel('version', '1.1')]),
    ),
    create('refused-version-equal', minor('1.1.0'), base: base()),
    create('refused-version-below', {
      'version': '1.0.5',
      'kind': 'patch',
    }, base: base()),
    create('refused-minor-with-a-patch-step', minor('1.1.1'), base: base()),
    create('refused-minor-with-a-patch-number', minor('1.2.1'), base: base()),
    create('refused-major-with-a-minor-number', {
      'version': '2.1.0',
      'kind': 'major',
    }, base: base()),
    create('refused-patch-with-a-minor-step', {
      'version': '1.2.0',
      'kind': 'patch',
    }, base: base()),
    create('refused-emergency-with-a-minor-step', {
      'version': '1.2.0',
      'kind': 'emergency',
    }, base: base()),
    create(
      'refused-version-used',
      minor('1.2.0'),
      base: base(),
      releases: _line([
        _release('1.2.0', [_rel('status', 'withdrawn')]),
      ]),
    ),
    create(
      'refused-line-in-work',
      minor('1.2.0'),
      base: {
        'prm': _initialBase(),
        'documents': [_doc(releaseSbpFile)],
      },
      releases: _line(),
    ),
    create(
      'refused-base-documents-overlap',
      minor('1.2.0'),
      base: base([], [
        _doc(releaseSbpFile),
        _doc(releaseSbpFile, name: 'copy.sbp.tomspecs.yaml'),
      ]),
    ),
    create(
      'refused-base-dependency-changes',
      minor('1.2.0'),
      base: base([
        {
          'op': 'raw',
          'path': 'PRM/dependencyChanges/content',
          'value': '- id: [DEP-1\n',
        },
      ]),
    ),
  ];
}

// ---------------------------------------------------------------------------
// Replaying a case
// ---------------------------------------------------------------------------

/// The document [d] (`{name, file, edits}`) of a case, read and edited.
SpecDocument _load(ReleaseCaseContext ctx, Map d) {
  final doc = ctx.load(d['file'] as String);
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

String _rootType(ReleaseCaseContext ctx, SpecDocument doc) =>
    ctx.model.roots.firstWhere((r) => doc.hasValuesUnder(r.sectionId!)).type;

String _yaml(ReleaseCaseContext ctx, SpecDocument doc) =>
    SpecDocumentYaml.encode(document: doc, tree: ctx.tree(_rootType(ctx, doc)));

/// The outcome of case [c], as its `expect`.
Map<String, Object?> runReleaseFolderCase(
  Map<String, dynamic> c,
  ReleaseCaseContext ctx,
) {
  switch (c['kind']) {
    case 'versions':
      return {
        'rows': [
          for (final p in (c['pairs'] as List).cast<List>())
            [
              p[0],
              p[1],
              switch (compareReleaseVersions(p[1] as String, p[0] as String)) {
                < 0 => 'below',
                0 => 'equal',
                _ => 'above',
              },
              releaseVersionBump(p[0] as String, p[1] as String),
            ],
        ],
      };
    case 'create':
      final request = (c['request'] as Map).cast<String, Object?>();
      final b = c['base'] as Map?;
      final base = b == null
          ? null
          : SpecReleaseFolderBase(
              documents: {
                for (final d in (b['documents'] as List).cast<Map>())
                  d['name'] as String: _load(ctx, d),
              },
              prmName: (b['prm'] as Map)['name'] as String,
              prm: _load(ctx, b['prm'] as Map),
            );
      final releases = [
        for (final r in (c['releases'] as List).cast<Map>())
          SpecRelease.read(
            SpecDocumentSet(ctx.model, {r['name'] as String: _load(ctx, r)}),
          )!,
      ];
      try {
        final folder = createReleaseFolder(
          ctx.model,
          product: request['product'] as String,
          version: request['version'] as String,
          kind: request['kind'] as String,
          line: request['line'] as String?,
          prmName: request['prmName'] as String?,
          date: request['date'] as String?,
          author: request['author'] as String?,
          base: base,
          releases: releases,
        );
        return {
          'refused': null,
          'folder': folder.toJson(),
          'documents': {
            for (final MapEntry(:key, :value) in folder.documents.entries)
              key: _yaml(ctx, value),
          },
          'prm': _yaml(ctx, folder.prm),
        };
      } on SpecReleaseFolderRefusal catch (e) {
        return {
          'refused': e.toJson(),
          'folder': null,
          'documents': null,
          'prm': null,
        };
      }
  }
  throw ArgumentError('unknown case kind ${c['kind']}');
}

// ---------------------------------------------------------------------------
// The golden log
// ---------------------------------------------------------------------------

/// The log format version.
const releaseFolderLogFormat = 1;

String _esc(String s) => s
    .replaceAll(r'\', r'\\')
    .replaceAll('\n', r'\n')
    .replaceAll('\r', r'\r')
    .replaceAll('\t', r'\t');

String _opt(Object? v) => v == null ? '-' : _esc('$v');

/// The log of every case: a header, then per case a `CASE` line and the
/// lines of its outcome; every line ends with a line feed. Fields are
/// separated by a tab; text is escaped (`\\`, `\n`, `\r`, `\t`); a missing
/// value is `-`; a list is joined with `,`; a JSON value is compact JSON,
/// keys in their order. No line holds a number other than a case index or a
/// count.
///
/// - `VERSION base version order bump` per row of a `versions` case;
/// - `REFUSED code concerns message` (or `REFUSED -`), then for a folder:
///   `RELEASE field value` per release field, `CARRIED kind ids`, `LEFT kind
///   ids`, `STRIPPED document paths`, `DOCUMENT name yaml` per document,
///   `PRM name yaml`, and `SET json` for a refusal naming a set.
String releaseFolderLog(List<Map<String, dynamic>> cases) {
  final b = StringBuffer()
    ..writeln(
      '# TomSpecs SOM release folders — corpus/release_folder_cases.json.',
    )
    ..writeln('# Dart and TypeScript must emit byte-identical output.')
    ..writeln('FORMAT\t$releaseFolderLogFormat');
  String ids(Object? v) => (v as List).isEmpty ? '-' : v.join(',');
  for (var i = 0; i < cases.length; i++) {
    final c = cases[i];
    final e = (c['expect'] as Map).cast<String, Object?>();
    b.writeln('CASE\t$i\t${c['kind']}\t${c['name']}');
    switch (c['kind']) {
      case 'versions':
        final rows = (e['rows'] as List).cast<List>();
        for (final r in rows) {
          b.writeln('VERSION\t${r[0]}\t${r[1]}\t${r[2]}\t${_opt(r[3])}');
        }
        b.writeln('COUNT\t${rows.length}');
      case 'create':
        final r = e['refused'] as Map?;
        if (r != null) {
          b.writeln(
            'REFUSED\t${r['code']}\t${_opt(r['concerns'])}\t'
            '${_opt(r['message'])}',
          );
          if (r['set'] != null) b.writeln('SET\t${jsonEncode(r['set'])}');
          continue;
        }
        b.writeln('REFUSED\t-');
        final f = (e['folder'] as Map).cast<String, Object?>();
        for (final MapEntry(:key, :value) in (f['release'] as Map).entries) {
          b.writeln('RELEASE\t$key\t${_opt(value)}');
        }
        for (final kind in ['carried', 'left']) {
          for (final MapEntry(:key, :value) in (f[kind] as Map).entries) {
            b.writeln('${kind.toUpperCase()}\t$key\t${ids(value)}');
          }
        }
        for (final MapEntry(:key, :value) in (f['stripped'] as Map).entries) {
          b.writeln('STRIPPED\t$key\t${ids(value)}');
        }
        final docs = (e['documents'] as Map).cast<String, Object?>();
        for (final MapEntry(:key, :value) in docs.entries) {
          b.writeln('DOCUMENT\t$key\t${_esc(value as String)}');
        }
        b
          ..writeln('COUNT\t${docs.length}')
          ..writeln('PRM\t${f['prm']}\t${_esc(e['prm'] as String)}');
    }
  }
  return b.toString();
}

/// The file `release_folder_cases.json`: the inputs of every case with the
/// outcome the reference replays them to, as `expect`.
Map<String, Object?> buildReleaseFolderCases(ReleaseCaseContext ctx) => {
  'description': releaseFolderCasesDescription,
  'model': 'release.meta.json',
  'cases': [
    for (final c in releaseFolderCaseInputs())
      {
        ...c,
        'expect': jsonDecode(
          jsonEncode(
            runReleaseFolderCase(
              jsonDecode(jsonEncode(c)) as Map<String, dynamic>,
              ctx,
            ),
          ),
        ),
      },
  ],
};
