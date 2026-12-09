// The release-views tier of the conformance corpus: `releaseView` (the
// view filter over feature membership) and `specTrace` (from a change item
// or a section to its sections, areas, code and tests, with the trace
// strip) — `tom_som_conformance/corpus/release_views_cases.json` over its
// own small model and document (`release_views.meta.json`,
// `release_views/release_views.sbp.tomspecs.yaml`); golden log
// `tom_som_conformance/golden/release_views/dart.log`. The Dart reference
// writes the model, the document, the case file and the log
// (`UPDATE_CORPUS=1` or `UPDATE_RELEASE_VIEWS=1`); the TypeScript runtime
// replays the same file and writes `golden/release_views/typescript.log`,
// which must equal it.
//
// A view case: `kind: view`, `features`, `later` (`marked` / `omitted`),
// `path`; `expect` the view (SpecReleaseView.toJson) plus, per document,
// the items it keeps in path order with their headlines. A trace case:
// `kind: trace`, `item` or `section`, the inputs as data (`routes`,
// `extracts`, `backlinks`, `tests`, `runs`, each null when not given),
// `phase`, `changeItems` (id, category, the evidence runs' side and
// result); `expect` the trace (SpecTrace.toJson).
library;

import 'dart:convert';
import 'dart:io';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

/// The description of `release_views_cases.json`.
const releaseViewsCasesDescription =
    'Release views and traces: releaseView filters a release\'s documents by '
    'the features it delivers (an entry of the feature register, or an item '
    'naming one in featureId, is release, later, or deferred when all its '
    'features have prioritizationStatus Deferred; marked in its headline or '
    'omitted; restricted to a path); specTrace follows a change item (own or '
    'qualified) or a section through the heading change ids to the routed '
    'areas, the extract entries, the back-link declarations and the mapped '
    'tests, with the trace strip specified / codeSpecs / test / implemented '
    '/ verified (yes, no, notApplicable by phase, notAvailable when an input '
    'is missing; red-green evidence verifies a category F item). Model: '
    'release_views.meta.json; the document file is relative to this folder. '
    'Replayed by the Dart and TypeScript runtimes; their logs are '
    'golden/release_views/<language>.log.';

/// The corpus file of the document, relative to the corpus folder.
const releaseViewsSbpFile = 'release_views/release_views.sbp.tomspecs.yaml';

const _features = 'SBP/FPE-ITEM-LST';
const _rules = 'SBP/BRULE-RULE-LST';

// ---------------------------------------------------------------------------
// The model
// ---------------------------------------------------------------------------

Map<String, Object?> _ff(String name, {bool required = false}) => {
  'name': name,
  'label': name,
  'type': 'String',
  if (required) 'required': true,
};

Map<String, Object?> _form(List<Map<String, Object?>> fields) => {
  'name': 'content',
  'kind': 'form',
  'formFields': fields,
};

Map<String, Object?> _list(String name, String id, String type) => {
  'name': name,
  'kind': 'list',
  'sectionId': '$id-LST',
  'sectionIdPattern': '$id-xxx',
  'elementType': type,
  'elementIsComplex': true,
};

Map<String, Object?> _class(
  String name,
  String sectionId,
  List<Map<String, Object?>> fields, {
  String? document,
}) => {
  'name': name,
  'sectionId': sectionId,
  'annotations': [
    if (document != null)
      {
        'name': 'Document',
        'arguments': {'title': document},
      },
    {
      'name': 'SectionId',
      'arguments': {'id': sectionId},
    },
  ],
  'fields': [
    for (var i = 0; i < fields.length; i++)
      {...fields[i], 'serializationOrder': i},
  ],
};

/// `release_views.meta.json`: a Solution Blueprint with the feature register
/// and business rules naming their feature, each with its examples.
Map<String, Object?> releaseViewsMeta() {
  const text = {'name': 'content', 'kind': 'content', 'contentType': 'text'};
  final classes = [
    _class('D00SolutionBlueprint', 'SBP', [
      text,
      _list('featurePriorityRegister', 'FPE-ITEM', 'FeaturePriorityEntry'),
      _list('businessRules', 'BRULE-RULE', 'BusinessRuleEntry'),
    ], document: 'Solution Blueprint'),
    _class('FeaturePriorityEntry', 'FPE', [
      _form([_ff('featureName', required: true), _ff('prioritizationStatus')]),
    ]),
    _class('BusinessRuleEntry', 'BRULE', [
      _form([_ff('statement', required: true), _ff('featureId')]),
      _list('examples', 'FAEXM-EXAM', 'FacetExampleEntry'),
    ]),
    _class('FacetExampleEntry', 'FAEXM', [
      _form([_ff('input'), _ff('expectedOutcome', required: true)]),
    ]),
  ];
  return {
    'metaSchemaVersion': 1,
    'modelVersion': 1,
    'modelVersionLabel': 'release-views-1.0',
    'generatedAt': '2026-12-09T08:00:00.000000Z',
    'classCount': classes.length,
    'rootCount': 1,
    'roots': [
      {
        'type': 'D00SolutionBlueprint',
        'title': 'Solution Blueprint',
        'sectionId': 'SBP',
        'description':
            'The release-views fixture: the feature register and business '
            'rules with heading change ids.',
      },
    ],
    'classes': {for (final c in classes) c['name'] as String: c},
  };
}

/// The fixture: three features (the third deferred), three rules (one per
/// feature), an example under the first; heading change ids on the first
/// two rules and the example.
SpecDocument releaseViewsBlueprint() {
  final d = SpecDocument()..setContent('SBP/content', 'The order capture.');
  for (final (n, name, status) in [
    (1, 'Order capture', 'Prioritized'),
    (2, 'Invoices', 'Prioritized'),
    (3, 'Loyalty points', 'Deferred'),
  ]) {
    final f = d.addListItem(_features, sectionId: 'FPE-ITEM-$n');
    d
      ..setHeadline(f, name)
      ..setFormField('$f/content', 'featureName', name)
      ..setFormField('$f/content', 'prioritizationStatus', status);
  }
  for (final (n, statement, feature, changes) in [
    (1, 'An order needs a customer.', 'FPE-ITEM-1', ['CHI-ITEM-1']),
    (
      2,
      'An invoice is written per order.',
      'FPE-ITEM-2',
      ['CHI-ITEM-2', '1.4.1:CHI-ITEM-3'],
    ),
    (3, 'Points are earned per order.', 'FPE-ITEM-3', <String>[]),
  ]) {
    final r = d.addListItem(_rules, sectionId: 'BRULE-RULE-$n');
    d
      ..setHeadline(r, 'Rule $n')
      ..setFormField('$r/content', 'statement', statement)
      ..setFormField('$r/content', 'featureId', feature);
    if (changes.isNotEmpty) d.setChanges(r, changes);
  }
  final e = d.addListItem(
    '$_rules-1/FAEXM-EXAM-LST',
    sectionId: 'FAEXM-EXAM-1',
  );
  d
    ..setFormField('$e/content', 'input', 'no customer')
    ..setFormField('$e/content', 'expectedOutcome', 'refused')
    ..setChanges(e, ['CHI-ITEM-1']);
  return d;
}

/// The corpus files the builder writes besides the cases.
Map<String, String> releaseViewsCorpusFiles() {
  final meta = releaseViewsMeta();
  final model = SpecModel.fromJson(
    jsonDecode(jsonEncode(meta)) as Map<String, dynamic>,
  );
  return {
    'release_views.meta.json': releaseViewsJsonFile(meta),
    releaseViewsSbpFile: SpecDocumentYaml.encode(
      document: releaseViewsBlueprint(),
      tree: buildSomMetaTree(model, rootType: 'D00SolutionBlueprint'),
    ),
  };
}

// ---------------------------------------------------------------------------
// The case inputs
// ---------------------------------------------------------------------------

const _routes = [
  {
    'path': '$_rules-1',
    'area': 'CE-VA',
    'irDocument': 'CE-VA_validation.ir.yaml',
  },
  {
    'path': '$_rules-2',
    'area': 'CE-BR',
    'irDocument': 'CE-BR_business_rule.ir.yaml',
  },
];

const _extracts = [
  {'area': 'CE-VA', 'path': '$_rules-1/content', 'sectionId': 'BRULE'},
  {
    'area': 'CE-VA',
    'path': '$_rules-1/FAEXM-EXAM-LST-1/content',
    'sectionId': 'FAEXM',
  },
];

const _backlinks = {
  'format': 'codespecs-backlinks',
  'declarations': [
    {
      'package': 'shop_shared',
      'file': 'lib/order.dart',
      'name': 'OrderRules',
      'docSpec': [
        {'token': 'BRULE-RULE-1', 'description': 'the customer rule'},
      ],
      'tokens': ['BRULE-RULE-1'],
    },
    {
      'package': 'shop_server',
      'file': 'lib/invoice.dart',
      'name': 'InvoiceWriter',
      'docSpec': null,
      'tokens': ['BRULE-RULE-2'],
    },
  ],
};

const _tests = [
  {
    'test': 'test/order_rules_test.dart',
    'sections': ['BRULE-RULE-1'],
  },
  {
    'test': 'test/order_example_test.dart',
    'sections': ['$_rules-1/FAEXM-EXAM-LST-1'],
  },
];

/// Every case's inputs, in order.
List<Map<String, Object?>> releaseViewsCaseInputs() {
  Map<String, Object?> view(
    String name, {
    List<String> features = const ['FPE-ITEM-1'],
    String later = 'marked',
    String? path,
  }) => {
    'name': name,
    'kind': 'view',
    'features': features,
    'later': later,
    'path': path,
  };
  Map<String, Object?> trace(
    String name, {
    String? item,
    String? section,
    Object? routes = _routes,
    Object? extracts = _extracts,
    Object? backlinks = _backlinks,
    Object? tests = _tests,
    Object? runs,
    int? phase,
    List<Map<String, Object?>> changeItems = const [],
  }) => {
    'name': name,
    'kind': 'trace',
    'item': item,
    'section': section,
    'routes': routes,
    'extracts': extracts,
    'backlinks': backlinks,
    'tests': tests,
    'runs': runs,
    'phase': phase,
    'changeItems': changeItems,
  };
  return [
    view('later features marked, the deferred one marked deferred'),
    view('later features omitted', later: 'omitted'),
    view('two features delivered', features: ['FPE-ITEM-1', 'FPE-ITEM-2']),
    view('restricted to a path', path: '$_rules-2'),
    view('restricted to a list: its items', path: _features, later: 'omitted'),
    trace(
      'an item: sections, areas, extracts, code, tests; verified',
      item: 'CHI-ITEM-1',
      runs: [
        {'test': 'test/order_rules_test.dart', 'result': 'pass'},
        {'test': 'test/order_example_test.dart', 'result': 'pass'},
      ],
    ),
    trace(
      'a test failed in the last run: not verified',
      item: 'CHI-ITEM-1',
      runs: [
        {'test': 'test/order_rules_test.dart', 'result': 'pass'},
        {'test': 'test/order_example_test.dart', 'result': 'fail'},
      ],
    ),
    trace(
      'a qualified taken-in item traces like an own item',
      item: '1.4.1:CHI-ITEM-3',
    ),
    trace(
      'missing inputs are notAvailable',
      item: 'CHI-ITEM-2',
      routes: null,
      extracts: null,
      backlinks: null,
      tests: null,
    ),
    trace(
      'before Phase 4: the later columns notApplicable',
      item: 'CHI-ITEM-2',
      phase: 3,
    ),
    trace('an item no section names', item: 'CHI-ITEM-9'),
    trace(
      'a category F item verified by red-green evidence',
      item: 'CHI-ITEM-2',
      changeItems: [
        {
          'id': 'CHI-ITEM-2',
          'category': 'fDefect',
          'evidence': [
            {'side': 'base', 'result': 'fail'},
            {'side': 'release', 'result': 'pass'},
          ],
        },
      ],
    ),
    trace(
      'a category F item without evidence: not verified',
      item: 'CHI-ITEM-2',
      changeItems: [
        {'id': 'CHI-ITEM-2', 'category': 'fDefect', 'evidence': []},
      ],
    ),
    trace('a section back to its items', section: '$_rules-1'),
  ];
}

// ---------------------------------------------------------------------------
// Replaying a case
// ---------------------------------------------------------------------------

/// The model and the document of the tier.
class ReleaseViewsCaseContext {
  /// The corpus folder.
  final String corpusDir;

  /// The model of `release_views.meta.json`.
  final SpecModel model;

  /// Creates a context.
  ReleaseViewsCaseContext(this.corpusDir)
    : model = SpecModel.fromJson(
        jsonDecode(
              File('$corpusDir/release_views.meta.json').readAsStringSync(),
            )
            as Map<String, dynamic>,
      );

  /// The fixture document, read from its YAML.
  SpecDocument load() => SpecDocument.fromYaml(
    File('$corpusDir/$releaseViewsSbpFile').readAsStringSync(),
    buildSomMetaTree(model, rootType: 'D00SolutionBlueprint'),
  );
}

/// The items [doc] keeps, in path order, with their headlines.
List<Map<String, Object?>> releaseViewKept(SpecDocument doc) {
  final out = <Map<String, Object?>>[];
  final lists = doc.listPaths.toList()..sort();
  for (final list in lists) {
    for (final item in doc.listItems(list)) {
      out.add({
        'path': item,
        'id': specItemIdOf(doc, item),
        'headline': doc.headline(item),
      });
    }
  }
  return out;
}

/// The outcome of case [c], as its `expect`.
Map<String, Object?> runReleaseViewsCase(
  Map<String, dynamic> c,
  ReleaseViewsCaseContext ctx,
) {
  final docs = {'release_views.sbp.tomspecs.yaml': ctx.load()};
  if (c['kind'] == 'view') {
    final v = releaseView(
      docs,
      features: (c['features'] as List).cast<String>(),
      later: SpecReleaseViewLater.values.byName(c['later'] as String),
      path: c['path'] as String?,
    );
    return {
      ...v.toJson(),
      'documents': {
        for (final e in v.documents.entries) e.key: releaseViewKept(e.value),
      },
    };
  }
  List<Map>? list(String key) => (c[key] as List?)?.cast<Map>();
  final trace = specTrace(
    docs,
    item: c['item'] as String?,
    section: c['section'] as String?,
    routes: list('routes')
        ?.map(
          (r) => SpecTraceRoute(
            r['path'] as String,
            r['area'] as String,
            r['irDocument'] as String,
          ),
        )
        .toList(),
    extracts: list('extracts')
        ?.map(
          (e) => SpecTraceExtractEntry(
            e['area'] as String,
            e['path'] as String,
            e['sectionId'] as String,
          ),
        )
        .toList(),
    backlinks: (c['backlinks'] as Map?)?.cast<String, Object?>(),
    tests: list('tests')
        ?.map(
          (t) => SpecImpactTestMapping(
            t['test'] as String,
            (t['sections'] as List).cast<String>(),
          ),
        )
        .toList(),
    runs: list('runs')
        ?.map((r) => SpecTraceRun(r['test'] as String, r['result'] as String))
        .toList(),
    phase: c['phase'] as int?,
    changeItems: [
      for (final i in (c['changeItems'] as List).cast<Map>())
        SpecChangeItem(
          path: '',
          id: i['id'] as String,
          category: i['category'] as String?,
          defect: SpecDefectDetail(
            path: '',
            evidence: [
              for (final e in (i['evidence'] as List).cast<Map>())
                SpecEvidenceRun(
                  path: '',
                  id: '',
                  side: e['side'] as String?,
                  result: e['result'] as String?,
                ),
            ],
          ),
        ),
    ],
  );
  return trace.toJson();
}

// ---------------------------------------------------------------------------
// The golden log
// ---------------------------------------------------------------------------

/// The log format version.
const releaseViewsLogFormat = 1;

String _esc(String s) => s
    .replaceAll(r'\', r'\\')
    .replaceAll('\n', r'\n')
    .replaceAll('\r', r'\r')
    .replaceAll('\t', r'\t');

String _opt(Object? v) => v == null ? '-' : _esc('$v');

String _ids(Object? v) => v is! List
    ? '$v'
    : v.isEmpty
    ? '-'
    : v.join(',');

/// The log of every case: a header, then per case a `CASE` line and, for a
/// view, `FEATURES`, `DEFERRED`, an `ITEM` line per item judged (document,
/// id, state, features) and a `KEPT` line per item a document keeps (id,
/// headline); for a trace, a `SECTION` line per section (document, path,
/// section id, its change items), `ITEMS`, `AREAS` (area:IR document),
/// `EXTRACTS`, `CODE`, `TESTS` (a column without input `notAvailable`) and
/// `STRIP` (the five states). Fields are separated by a tab; text is
/// escaped (`\\`, `\n`, `\r`, `\t`); a missing value is `-`; a list is
/// joined with `,`.
String releaseViewsLog(List<Map<String, dynamic>> cases) {
  final b = StringBuffer()
    ..writeln(
      '# TomSpecs SOM release views and traces — '
      'corpus/release_views_cases.json.',
    )
    ..writeln('# Dart and TypeScript must emit byte-identical output.')
    ..writeln('FORMAT\t$releaseViewsLogFormat');
  for (var i = 0; i < cases.length; i++) {
    final c = cases[i];
    final e = (c['expect'] as Map).cast<String, Object?>();
    b.writeln('CASE\t$i\t${c['kind']}\t${c['name']}');
    if (c['kind'] == 'view') {
      b
        ..writeln('FEATURES\t${_ids(e['features'])}')
        ..writeln('DEFERRED\t${_ids(e['deferred'])}');
      for (final x in (e['items'] as List).cast<Map>()) {
        b.writeln(
          'ITEM\t${x['document']}\t${x['id']}\t${x['state']}\t'
          '${_ids(x['features'])}',
        );
      }
      for (final d in (e['documents'] as Map).entries) {
        for (final x in (d.value as List).cast<Map>()) {
          b.writeln('KEPT\t${d.key}\t${x['id']}\t${_opt(x['headline'])}');
        }
      }
      continue;
    }
    for (final s in (e['sections'] as List).cast<Map>()) {
      b.writeln(
        'SECTION\t${s['document']}\t${s['path']}\t${s['sectionId']}\t'
        '${_ids(s['changeItems'])}',
      );
    }
    final areas = e['areas'];
    b
      ..writeln('ITEMS\t${_ids(e['items'])}')
      ..writeln(
        'AREAS\t${areas is List ? (areas.isEmpty ? '-' : [for (final a in areas.cast<Map>()) '${a['area']}:${a['irDocument']}'].join(',')) : areas}',
      )
      ..writeln('EXTRACTS\t${_ids(e['extractAreas'])}')
      ..writeln('CODE\t${_ids(e['code'])}')
      ..writeln('TESTS\t${_ids(e['tests'])}');
    final strip = (e['strip'] as Map).cast<String, Object?>();
    b.writeln(
      'STRIP\t${[for (final k in kTraceStripColumns) '$k=${strip[k]}'].join(',')}',
    );
  }
  return b.toString();
}

const _enc = JsonEncoder.withIndent('  ');

/// [json] as a corpus file: indented, newline-terminated.
String releaseViewsJsonFile(Object? json) => '${_enc.convert(json)}\n';

/// The file `release_views_cases.json`.
Map<String, Object?> buildReleaseViewsCases(ReleaseViewsCaseContext ctx) => {
  'description': releaseViewsCasesDescription,
  'model': 'release_views.meta.json',
  'document': releaseViewsSbpFile,
  'cases': [
    for (final c in releaseViewsCaseInputs())
      {
        ...c,
        'expect': jsonDecode(
          jsonEncode(
            runReleaseViewsCase(
              jsonDecode(jsonEncode(c)) as Map<String, dynamic>,
              ctx,
            ),
          ),
        ),
      },
  ],
};
