// The cross-product check tier of the conformance corpus
// (`tom_specs_release_cycles.md` §RCY-SYN-CHK, `tom_specs_model_rules.md`
// §9.7.1): `syncCheck` — `tom_som_conformance/corpus/sync_check_cases.json`
// over the release tier's model and Blueprint (`release.meta.json`,
// `release/release.sbp.tomspecs.yaml`: the external interface
// `EXTINT-ITEM-1` declared shared by `SHSEC-SHAR-1`), and a second model
// version, `sync_partner.meta.json` (the release model with a field
// `protocol` on the external interface's form); golden log
// `tom_som_conformance/golden/sync_check/dart.log`. The Dart reference
// writes the case file, the second model and the log (`UPDATE_CORPUS=1` or
// `UPDATE_SYNC_CHECK=1`); the TypeScript runtime replays the same file and
// writes `golden/sync_check/typescript.log`, which must equal it.
//
// A case: `name`; `ours` and `partner` (`{product, model, documents}`, the
// partner `null` when not given; `model` `release` or `partner`, the
// documents `{name, file, edits}` as the release-folder tier reads them,
// plus the op `itemId` (setItemSectionId)); `partnerProduct`; `agreed`
// (`{<entry id>: {document, path}}`, read with our model); `only` (or
// null); and `expect`, the result (SpecSyncResult.toJson).
library;

import 'dart:convert';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'release_case_runner.dart';

/// The description of `sync_check_cases.json`.
const syncCheckCasesDescription =
    'The cross-product check over shared sections '
    '(tom_specs_release_cycles.md §RCY-SYN-CHK, tom_specs_model_rules.md '
    '§9.7.1): syncCheck pairs each shared section our register declares with '
    'the partner product with the partner\'s declaration (paths crossed, one '
    'provider and one consumer), compares the two copies value by value '
    '(list items by stored section id, derived places left out) and with '
    'the agreed version, and answers one verdict per section: equal, '
    'changedHere, changedThere, conflict, oneSided, notComparable, '
    'partnerUnavailable. Model: release.meta.json, and '
    'sync_partner.meta.json for a partner of another model version; '
    'document files are relative to this folder. Replayed by the Dart and '
    'TypeScript runtimes; their logs are golden/sync_check/<language>.log.';

// ---------------------------------------------------------------------------
// The second model version
// ---------------------------------------------------------------------------

/// `sync_partner.meta.json`: the release model with a field `protocol` on
/// the external interface's form, another model version.
Map<String, Object?> syncPartnerMeta() {
  final meta = jsonDecode(jsonEncode(releaseMeta())) as Map<String, dynamic>;
  meta['modelVersionLabel'] = 'release-1.1';
  final classes = meta['classes'] as Map<String, dynamic>;
  final ext = classes['ExternalInterfaceEntry'] as Map<String, dynamic>;
  final form = (ext['fields'] as List).first as Map<String, dynamic>;
  (form['formFields'] as List).add({
    'name': 'protocol',
    'label': 'protocol',
    'type': 'String',
  });
  return meta;
}

// ---------------------------------------------------------------------------
// The case inputs
// ---------------------------------------------------------------------------

const _sbpName = 'release.sbp.tomspecs.yaml';
const _ext1 = 'SBP/EXTINT-ITEM-LST-1/content';
const _shsec = 'SBP/SHSEC-SHAR-LST';

Map<String, Object?> _ff(String path, String field, String value) => {
  'op': 'formField',
  'path': path,
  'field': field,
  'value': value,
};

/// The register entry `SHSEC-SHAR-<n>`'s form values.
List<Map<String, Object?>> _share(
  int n, {
  String local = 'SBP/EXTINT-ITEM-LST-1',
  required String partner,
  String partnerSection = 'SBP/EXTINT-ITEM-LST-1',
  required String role,
  String relation = 'equal',
  bool add = false,
}) => [
  if (add) {'op': 'addItem', 'path': _shsec, 'sectionId': 'SHSEC-SHAR-$n'},
  _ff('$_shsec-$n/content', 'localSection', local),
  _ff('$_shsec-$n/content', 'partnerProduct', partner),
  _ff('$_shsec-$n/content', 'partnerSection', partnerSection),
  _ff('$_shsec-$n/content', 'relation', relation),
  _ff('$_shsec-$n/content', 'role', role),
];

/// Our Blueprint (tom_uam, the consumer) with [more] edits.
Map<String, Object?> _ours([
  List<Map<String, Object?>> more = const [],
  String model = 'release',
  String role = 'consumer',
  String relation = 'equal',
]) => {
  'product': 'tom_uam',
  'model': model,
  'documents': [
    {
      'name': _sbpName,
      'file': releaseSbpFile,
      'edits': [
        ..._share(1, partner: 'tom_core', role: role, relation: relation),
        ...more,
      ],
    },
  ],
};

/// The partner's Blueprint (tom_core, the provider) with [more] edits.
Map<String, Object?> _partner([
  List<Map<String, Object?>> more = const [],
  String model = 'release',
  String role = 'provider',
]) => {
  'product': 'tom_core',
  'model': model,
  'documents': [
    {
      'name': _sbpName,
      'file': releaseSbpFile,
      'edits': [..._share(1, partner: 'tom_uam', role: role), ...more],
    },
  ],
};

/// The agreed version of `SHSEC-SHAR-1`: our Blueprint with [edits].
Map<String, Object?> _agreed([List<Map<String, Object?>> edits = const []]) => {
  'SHSEC-SHAR-1': {
    'document': {'name': 'agreed', 'file': releaseSbpFile, 'edits': edits},
    'path': 'SBP/EXTINT-ITEM-LST-1',
  },
};

/// Every case's inputs, in order.
List<Map<String, Object?>> syncCheckCaseInputs() {
  Map<String, Object?> c(
    String name, {
    Map<String, Object?>? ours,
    Object? partner = const {},
    String partnerProduct = 'tom_core',
    Map<String, Object?> agreed = const {},
    List<String>? only,
  }) => {
    'name': name,
    'ours': ours ?? _ours(),
    'partner': partner is Map && partner.isEmpty ? _partner() : partner,
    'partnerProduct': partnerProduct,
    'agreed': agreed,
    'only': only,
  };
  final described = _ff(_ext1, 'description', 'Exports a tenant as JSON.');
  final changed = _ff(_ext1, 'description', 'Exports a tenant as CSV.');
  final changedOther = _ff(_ext1, 'description', 'Exports a tenant as XML.');

  return [
    c('no agreed version: the two copies agree'),
    c(
      'no agreed version: the two copies differ, a conflict settled once',
      ours: _ours([described]),
    ),
    c(
      'equal: both copies are the agreed version',
      ours: _ours([described]),
      partner: _partner([described]),
      agreed: _agreed([described]),
    ),
    c(
      'changedHere: only ours differs from the agreed version',
      ours: _ours([
        changed,
        {
          'op': 'changes',
          'path': 'SBP/EXTINT-ITEM-LST-1',
          'value': ['CHI-ITEM-3'],
        },
      ]),
      partner: _partner([described]),
      agreed: _agreed([described]),
    ),
    c(
      'changedThere: only the partner\'s differs from the agreed version',
      ours: _ours([described]),
      partner: _partner([changed]),
      agreed: _agreed([described]),
    ),
    c(
      'conflict: both differ from the agreed version, and differently',
      ours: _ours([changed]),
      partner: _partner([changedOther]),
      agreed: _agreed([described]),
    ),
    c(
      'equal: both changed the same way',
      ours: _ours([changed]),
      partner: _partner([changed]),
      agreed: _agreed([described]),
    ),
    c(
      'subset: our copy is contained in the partner\'s',
      ours: _ours(const [], 'release', 'consumer', 'subset'),
      partner: _partner([described]),
    ),
    c(
      'subset: our copy holds a value the partner\'s does not',
      ours: _ours([described], 'release', 'consumer', 'subset'),
    ),
    c(
      'subset with an agreed version: the partner added a value we do not '
      'use',
      ours: _ours(const [], 'release', 'consumer', 'subset'),
      partner: _partner([described]),
      agreed: _agreed(),
    ),
    c(
      'oneSided: the partner declares the share with another section, and '
      'its own entry stands alone',
      partner: _partner([
        _ff('$_shsec-1/content', 'localSection', 'SBP/EXTINT-ITEM-LST-2'),
      ]),
    ),
    c(
      'oneSided: the partner\'s path holds nothing',
      ours: _ours([
        _ff('$_shsec-1/content', 'partnerSection', 'SBP/EXTINT-ITEM-LST-9'),
      ]),
      partner: _partner([
        _ff('$_shsec-1/content', 'localSection', 'SBP/EXTINT-ITEM-LST-9'),
      ]),
    ),
    c(
      'oneSided: two consumers do not pair; each is checked against the '
      'provider',
      partner: _partner(const [], 'release', 'consumer'),
    ),
    c(
      'notComparable: a value only the partner\'s model version has',
      partner: _partner([_ff(_ext1, 'protocol', 'https')], 'partner'),
    ),
    c(
      'different model versions: a real difference beside a place one '
      'version has only',
      ours: _ours([changed]),
      partner: _partner([_ff(_ext1, 'protocol', 'https')], 'partner'),
      agreed: _agreed(),
    ),
    c('partnerUnavailable: the partner was not given', partner: null),
    c(
      'three products: the provider checks each consumer pairwise',
      ours: {
        'product': 'tom_core',
        'model': 'release',
        'documents': [
          {
            'name': _sbpName,
            'file': releaseSbpFile,
            'edits': [
              ..._share(1, partner: 'tom_uam', role: 'provider'),
              ..._share(2, partner: 'tom_sqm', role: 'provider', add: true),
              changed,
            ],
          },
        ],
      },
      partner: _ours(),
      partnerProduct: 'tom_uam',
    ),
    c(
      'a share of a whole list: items matched by stored section id, '
      'whatever their position',
      ours: _ours([
        ..._share(
          2,
          local: 'SBP/FPE-ITEM-LST',
          partner: 'tom_core',
          partnerSection: 'SBP/FPE-ITEM-LST',
          role: 'consumer',
          add: true,
        ),
      ]),
      partner: _partner([
        ..._share(
          2,
          local: 'SBP/FPE-ITEM-LST',
          partner: 'tom_uam',
          partnerSection: 'SBP/FPE-ITEM-LST',
          role: 'provider',
          add: true,
        ),
        {'op': 'clear', 'path': 'SBP/FPE-ITEM-LST'},
        {
          'op': 'addItem',
          'path': 'SBP/FPE-ITEM-LST',
          'sectionId': 'FPE-ITEM-2',
        },
        _ff('SBP/FPE-ITEM-LST-1/content', 'name', 'Invoice export'),
        {
          'op': 'addItem',
          'path': 'SBP/FPE-ITEM-LST',
          'sectionId': 'FPE-ITEM-1',
        },
        _ff('SBP/FPE-ITEM-LST-2/content', 'name', 'Tenant export'),
      ]),
      only: ['SHSEC-SHAR-2'],
    ),
    c(
      'a share of a whole list: the partner holds an item we do not',
      ours: _ours([
        ..._share(
          2,
          local: 'SBP/FPE-ITEM-LST',
          partner: 'tom_core',
          partnerSection: 'SBP/FPE-ITEM-LST',
          role: 'consumer',
          add: true,
        ),
      ]),
      partner: _partner([
        ..._share(
          2,
          local: 'SBP/FPE-ITEM-LST',
          partner: 'tom_uam',
          partnerSection: 'SBP/FPE-ITEM-LST',
          role: 'provider',
          add: true,
        ),
        {
          'op': 'addItem',
          'path': 'SBP/FPE-ITEM-LST',
          'sectionId': 'FPE-ITEM-3',
        },
        _ff('SBP/FPE-ITEM-LST-3/content', 'name', 'Audit export'),
      ]),
      only: ['SHSEC-SHAR-2'],
    ),
    c(
      'a register entry naming the section by its section id',
      ours: _ours([
        _ff('$_shsec-1/content', 'localSection', 'SBP/EXTINT-ITEM-1'),
      ]),
    ),
    c(
      'renamed on our side, the partner not yet following: oneSided',
      ours: _ours([
        {
          'op': 'itemId',
          'path': 'SBP/EXTINT-ITEM-LST-1',
          'value': 'EXTINT-ITEM-TENANT',
        },
        _ff('$_shsec-1/content', 'localSection', 'SBP/EXTINT-ITEM-TENANT'),
      ]),
      partner: _partner([
        _ff('$_shsec-1/content', 'partnerSection', 'SBP/EXTINT-ITEM-1'),
      ]),
    ),
    c(
      'only: the sections of one synchronization point',
      ours: _ours([
        ..._share(
          2,
          local: 'SBP/FPE-ITEM-LST',
          partner: 'tom_core',
          partnerSection: 'SBP/FPE-ITEM-LST',
          role: 'consumer',
          add: true,
        ),
      ]),
      only: ['SHSEC-SHAR-1'],
    ),
  ];
}

// ---------------------------------------------------------------------------
// Replaying a case
// ---------------------------------------------------------------------------

/// The models of the tier: `release` and `partner`.
class SyncCheckModels {
  /// The release tier's context.
  final ReleaseCaseContext ctx;

  /// The second model version.
  final SpecModel partner;

  /// Both.
  SyncCheckModels(this.ctx, this.partner);

  /// The model named [name].
  SpecModel model(String name) => name == 'partner' ? partner : ctx.model;
}

SpecDocument _load(ReleaseCaseContext ctx, Map d) {
  final file = d['file'] as String?;
  final doc = file == null ? SpecDocument() : ctx.load(file);
  for (final e in (d['edits'] as List).cast<Map>()) {
    final path = e['path'] as String;
    switch (e['op']) {
      case 'formField':
        doc.setFormField(path, e['field'] as String, e['value'] as String);
      case 'clear':
        doc.removeValuesUnder(path);
      case 'addItem':
        doc.addListItem(path, sectionId: e['sectionId'] as String);
      case 'itemId':
        doc.setItemSectionId(path, e['value'] as String);
      case 'changes':
        doc.setChanges(path, (e['value'] as List).cast<String>());
      default:
        throw ArgumentError('unknown edit ${e['op']}');
    }
  }
  return doc;
}

SpecSyncSide _side(SyncCheckModels m, Map s) {
  final model = m.model(s['model'] as String);
  return SpecSyncSide(
    s['product'] as String,
    SpecDocumentSet(model, {
      for (final d in (s['documents'] as List).cast<Map>())
        d['name'] as String: _load(m.ctx, d),
    }),
  );
}

/// The outcome of case [c], as its `expect`.
Map<String, Object?> runSyncCheckCase(
  Map<String, dynamic> c,
  SyncCheckModels m,
) {
  final partner = c['partner'] as Map?;
  return syncCheck(
    _side(m, c['ours'] as Map),
    partner == null ? null : _side(m, partner),
    partnerProduct: c['partnerProduct'] as String,
    agreed: {
      for (final MapEntry(:key, :value)
          in (c['agreed'] as Map).cast<String, Map>().entries)
        key: SpecSyncAgreed(
          _load(m.ctx, value['document'] as Map),
          value['path'] as String,
        ),
    },
    only: (c['only'] as List?)?.cast<String>(),
  ).toJson();
}

// ---------------------------------------------------------------------------
// The golden log
// ---------------------------------------------------------------------------

/// The log format version.
const syncCheckLogFormat = 1;

String _esc(String s) => s
    .replaceAll(r'\', r'\\')
    .replaceAll('\n', r'\n')
    .replaceAll('\r', r'\r')
    .replaceAll('\t', r'\t');

String _opt(Object? v) => v == null ? '-' : _esc('$v');

/// The log of every case: a header, then per case a `CASE` line, a
/// `SECTION section side verdict reason` line per section, an `ENTRY path
/// old new` line per difference, a `NOTCOMPARABLE places` line and an
/// `ITEMS ours partner` line (the heading change ids) where there are any,
/// and `CLEAN true|false`. Fields are separated by a tab;
/// text is escaped (`\\`, `\n`, `\r`, `\t`); a missing value is `-`.
String syncCheckLog(List<Map<String, dynamic>> cases) {
  final b = StringBuffer()
    ..writeln(
      '# TomSpecs SOM cross-product check — corpus/sync_check_cases.json.',
    )
    ..writeln('# Dart and TypeScript must emit byte-identical output.')
    ..writeln('FORMAT\t$syncCheckLogFormat');
  for (var i = 0; i < cases.length; i++) {
    final c = cases[i];
    final e = (c['expect'] as Map).cast<String, Object?>();
    b.writeln('CASE\t$i\t${c['name']}');
    for (final s in (e['sections'] as List).cast<Map>()) {
      b.writeln(
        'SECTION\t${s['section']}\t${s['side']}\t${s['verdict']}\t'
        '${_opt(s['reason'])}',
      );
      for (final x in (s['entries'] as List).cast<Map>()) {
        b.writeln(
          'ENTRY\t${_esc('${x['path']}')}\t${_opt(x['old'])}\t'
          '${_opt(x['new'])}',
        );
      }
      final nc = (s['notComparable'] as List);
      if (nc.isNotEmpty) b.writeln('NOTCOMPARABLE\t${_esc(nc.join(','))}');
      final ours = s['ourChangeItems'] as List;
      final theirs = s['partnerChangeItems'] as List;
      if (ours.isNotEmpty || theirs.isNotEmpty) {
        b.writeln(
          'ITEMS\t${ours.isEmpty ? '-' : ours.join(',')}\t'
          '${theirs.isEmpty ? '-' : theirs.join(',')}',
        );
      }
    }
    b.writeln('CLEAN\t${e['clean']}');
  }
  return b.toString();
}

/// The file `sync_check_cases.json`.
Map<String, Object?> buildSyncCheckCases(SyncCheckModels m) => {
  'description': syncCheckCasesDescription,
  'model': 'release.meta.json',
  'partnerModel': 'sync_partner.meta.json',
  'cases': [
    for (final c in syncCheckCaseInputs())
      {
        ...c,
        'expect': jsonDecode(
          jsonEncode(
            runSyncCheckCase(
              jsonDecode(jsonEncode(c)) as Map<String, dynamic>,
              m,
            ),
          ),
        ),
      },
  ],
};
