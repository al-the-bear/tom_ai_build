// The history-reset tier of the conformance corpus
// (`tom_specs_release_cycles.md` §RCY-MAJ): `majorBaseline` —
// `tom_som_conformance/corpus/major_baseline_cases.json` over its own small
// model and documents (`major_baseline.meta.json`,
// `major_baseline/major_baseline.sbp.tomspecs.yaml`,
// `major_baseline/major_baseline.prm.tomspecs.yaml`); golden log
// `tom_som_conformance/golden/major_baseline/dart.log`. The Dart reference
// writes the model, the documents, the case file and the log
// (`UPDATE_CORPUS=1` or `UPDATE_MAJOR_BASELINE=1`); the TypeScript runtime
// replays the same file and writes `golden/major_baseline/typescript.log`,
// which must equal it.
//
// A case: `name`; `release` and `previous` (version, kind, status, tag);
// `reachable`, the revisions the git check confirms at the tag (the git
// check stubbed); `deliveryRecord`, `date`, `author`; `edits` to the two
// documents (ops formField, addItem, clear); and `expect`, the result
// (SpecMajorBaseline.toJson plus each written document's revision list) or
// the refusal (`{refused: …}`).
library;

import 'dart:convert';
import 'dart:io';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

/// The description of `major_baseline_cases.json`.
const majorBaselineCasesDescription =
    'The history reset at a major (tom_specs_release_cycles.md §RCY-MAJ): '
    'majorBaseline writes the baseline entry RVENT-REVS-BASELINE-<major> into '
    'each document\'s revision history (version, date, author, a summary '
    'naming the release the major starts from, its tag and the previous '
    'major\'s delivery record; the tag as its change) and drops the previous '
    'major\'s revision entries, each only when its changeId is reachable at '
    'the tag (the git check stubbed by the list `reachable`); an unreachable '
    'entry refuses the whole write; a document with the entry already is '
    'left as it is. Refusals: releaseReleased, notMajor, '
    'previousNotReleased, previousNoTag, unreachableRevision. Model: '
    'major_baseline.meta.json; document files are relative to this folder. '
    'Replayed by the Dart and TypeScript runtimes; their logs are '
    'golden/major_baseline/<language>.log.';

/// The corpus files of the documents, relative to the corpus folder.
const majorBaselineSbpFile = 'major_baseline/major_baseline.sbp.tomspecs.yaml';

/// The release document of the tier.
const majorBaselinePrmFile = 'major_baseline/major_baseline.prm.tomspecs.yaml';

const _sbp = 'major_baseline.sbp.tomspecs.yaml';
const _prm = 'major_baseline.prm.tomspecs.yaml';

/// The revision list of the Blueprint and of the release document.
const sbpRevisions = 'SBP/documentControl/RVENT-REVS-LST';

/// The release document's revision list.
const prmRevisions = 'PRM/RVENT-REVS-LST';

/// The business rules of the Blueprint (the clarifications' items).
const sbpRules = 'SBP/BRULE-RULE-LST';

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

Map<String, Object?> _complex(String name, String type) => {
  'name': name,
  'kind': 'complex',
  'type': type,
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

/// `major_baseline.meta.json`: a Solution Blueprint with its document
/// control (header, revision history) and business rules carrying the
/// examples-and-criteria facet, and a release document with its header and
/// revision history — the model's member names, classes and section ids.
Map<String, Object?> majorBaselineMeta() {
  const text = {'name': 'content', 'kind': 'content', 'contentType': 'text'};
  final classes = [
    _class('D00SolutionBlueprint', 'SBP', [
      text,
      _complex('documentControl', 'DocumentControl'),
      _list('businessRules', 'BRULE-RULE', 'BusinessRuleEntry'),
    ], document: 'Solution Blueprint'),
    _class('DocumentControl', 'DOCTL', [
      text,
      _complex('header', 'DocumentHeader'),
      _list('revisionHistory', 'RVENT-REVS', 'RevisionEntry'),
    ]),
    _class('DocumentHeader', 'DOCHD', [
      _form([
        _ff('documentId'),
        _ff('project'),
        _ff('version'),
        _ff('date'),
        _ff('author'),
        _ff('status'),
      ]),
    ]),
    _class('RevisionEntry', 'RVENT', [
      _form([
        _ff('version', required: true),
        _ff('date', required: true),
        _ff('author', required: true),
        _ff('summary'),
        _ff('changeId'),
      ]),
    ]),
    _class('BusinessRuleEntry', 'BRULE', [
      _form([_ff('statement', required: true), _ff('rationale')]),
      _complex('examplesAndCriteria', 'ExamplesAndCriteria'),
    ]),
    _class('ExamplesAndCriteria', 'EXACR', [
      text,
      _list('criteria', 'FACRIT-CRIT', 'FacetCriterionEntry'),
      _list('examples', 'FAEXM-EXAM', 'FacetExampleEntry'),
    ]),
    _class('FacetCriterionEntry', 'FACRIT', [
      _form([
        _ff('given'),
        _ff('when'),
        _ff('then', required: true),
        _ff('origin'),
      ]),
    ]),
    _class('FacetExampleEntry', 'FAEXM', [
      _form([
        _ff('scenario'),
        _ff('input'),
        _ff('expectedOutcome', required: true),
        _ff('origin'),
      ]),
    ]),
    _class('D14ProductReleaseManagement', 'PRM', [
      text,
      _complex('header', 'DocumentHeader'),
      _list('revisionHistory', 'RVENT-REVS', 'RevisionEntry'),
    ], document: 'Product and Release Management'),
  ];
  return {
    'metaSchemaVersion': 1,
    'modelVersion': 1,
    'modelVersionLabel': 'major-baseline-1.0',
    'generatedAt': '2026-12-09T08:00:00.000000Z',
    'classCount': classes.length,
    'rootCount': 2,
    'roots': [
      {
        'type': 'D00SolutionBlueprint',
        'title': 'Solution Blueprint',
        'sectionId': 'SBP',
        'description':
            'The history-reset fixture: a Solution Blueprint with its '
            'document control and business rules carrying clarifications.',
      },
      {
        'type': 'D14ProductReleaseManagement',
        'title': 'Product and Release Management',
        'sectionId': 'PRM',
        'description':
            'The history-reset fixture: a release document with its header '
            'and revision history.',
      },
    ],
    'classes': {for (final c in classes) c['name'] as String: c},
  };
}

// ---------------------------------------------------------------------------
// The documents
// ---------------------------------------------------------------------------

void _revision(
  SpecDocument d,
  String list,
  String id,
  Map<String, String> values,
) {
  final item = d.addListItem(list, sectionId: id);
  for (final e in values.entries) {
    d.setFormField('$item/content', e.key, e.value);
  }
}

/// The Blueprint of major 1: two revision entries, and two business rules,
/// the first with three clarifications (two of them on the same `when`),
/// the second with none.
SpecDocument majorBaselineBlueprint() {
  final d = SpecDocument()
    ..setContent('SBP/content', 'The order capture of tom_uam.')
    ..setFormField('SBP/documentControl/header/content', 'documentId', 'SBP')
    ..setFormField('SBP/documentControl/header/content', 'version', '1.1');
  _revision(d, sbpRevisions, 'RVENT-REVS-INITIAL', {
    'version': '1.0',
    'date': '2026-01-10',
    'author': 'alice',
    'summary': 'The first version.',
    'changeId': 'c1',
  });
  _revision(d, sbpRevisions, 'RVENT-REVS-ROUND-2', {
    'version': '1.1',
    'date': '2026-03-02',
    'author': 'bob',
    'summary': 'The second round.',
    'changeId': 'c2',
  });
  final r1 = d.addListItem(sbpRules, sectionId: 'BRULE-RULE-LIMIT');
  d
    ..setHeadline(r1, 'The order limit')
    ..setFormField(
      '$r1/content',
      'statement',
      'An order above the limit is refused.',
    );
  final crit = '$r1/examplesAndCriteria/FACRIT-CRIT-LST';
  final exam = '$r1/examplesAndCriteria/FAEXM-EXAM-LST';
  for (final (id, onWhen, outcome, origin) in [
    ('FACRIT-CRIT-1', 'an order of 100 EUR is placed', 'it is accepted', ''),
    (
      'FACRIT-CRIT-2',
      'an order of exactly the limit is placed',
      'it is accepted',
      '1.0.1:CHI-ITEM-1',
    ),
    (
      'FACRIT-CRIT-3',
      'an order of exactly the limit is placed',
      'no warning is shown',
      '1.0.2:CHI-ITEM-1',
    ),
  ]) {
    final c = d.addListItem(crit, sectionId: id);
    d
      ..setFormField('$c/content', 'when', onWhen)
      ..setFormField('$c/content', 'then', outcome);
    if (origin.isNotEmpty) d.setFormField('$c/content', 'origin', origin);
  }
  final e = d.addListItem(exam, sectionId: 'FAEXM-EXAM-1');
  d
    ..setFormField('$e/content', 'input', '1000.01 EUR')
    ..setFormField('$e/content', 'expectedOutcome', 'refused')
    ..setFormField('$e/content', 'origin', '1.1.1:CHI-ITEM-2');
  final r2 = d.addListItem(sbpRules, sectionId: 'BRULE-RULE-CURRENCY');
  d
    ..setHeadline(r2, 'The currency')
    ..setFormField('$r2/content', 'statement', 'Orders are placed in EUR.');
  return d;
}

/// The release document of the new major 2.0.0: one revision entry of
/// major 1.
SpecDocument majorBaselinePrm() {
  final d = SpecDocument()
    ..setContent('PRM/content', 'The release 2.0.0 of tom_uam.')
    ..setFormField('PRM/header/content', 'documentId', 'PRM');
  _revision(d, prmRevisions, 'RVENT-REVS-CREATED', {
    'version': '1.0',
    'date': '2026-11-30',
    'author': 'carol',
    'summary': 'The release folder created.',
    'changeId': 'c3',
  });
  return d;
}

/// The corpus files the builder writes besides the cases.
Map<String, String> majorBaselineCorpusFiles() {
  final meta = majorBaselineMeta();
  final model = SpecModel.fromJson(
    jsonDecode(jsonEncode(meta)) as Map<String, dynamic>,
  );
  String yaml(SpecDocument d, String rootType) => SpecDocumentYaml.encode(
    document: d,
    tree: buildSomMetaTree(model, rootType: rootType),
  );
  return {
    'major_baseline.meta.json': majorBaselineJsonFile(meta),
    majorBaselineSbpFile: yaml(
      majorBaselineBlueprint(),
      'D00SolutionBlueprint',
    ),
    majorBaselinePrmFile: yaml(
      majorBaselinePrm(),
      'D14ProductReleaseManagement',
    ),
  };
}

// ---------------------------------------------------------------------------
// The case inputs
// ---------------------------------------------------------------------------

Map<String, Object?> _major({
  String version = '2.0.0',
  String kind = 'major',
  String status = 'inWork',
}) => {'version': version, 'kind': kind, 'status': status, 'tag': null};

Map<String, Object?> _previous({
  String version = '1.4.0',
  String status = 'released',
  String? tag = 'v1.4.0',
}) => {'version': version, 'kind': 'minor', 'status': status, 'tag': tag};

/// Every case's inputs, in order.
List<Map<String, Object?>> majorBaselineCaseInputs() {
  Map<String, Object?> c(
    String name, {
    Map<String, Object?>? release,
    Map<String, Object?>? previous,
    List<String> reachable = const ['c1', 'c2', 'c3'],
    String? author,
    List<Map<String, Object?>> edits = const [],
  }) => {
    'name': name,
    'release': release ?? _major(),
    'previous': previous ?? _previous(),
    'reachable': reachable,
    'deliveryRecord': 'releases/consolidation/major1.md',
    'date': '2026-12-09',
    'author': author,
    'edits': edits,
  };
  return [
    c('both documents: the baseline entry, three entries dropped'),
    c('the author given', author: 'release_master'),
    c(
      'unreachableRevision: an entry not reachable at the tag',
      reachable: ['c1', 'c3'],
    ),
    c(
      'unreachableRevision: an entry that names no revision',
      edits: [
        {
          'op': 'formField',
          'document': _sbp,
          'path': '$sbpRevisions-1/content',
          'field': 'changeId',
          'value': '',
        },
      ],
    ),
    c(
      'idempotent: the Blueprint has the baseline entry already',
      edits: [
        {'op': 'clear', 'document': _sbp, 'path': sbpRevisions},
        {
          'op': 'addItem',
          'document': _sbp,
          'path': sbpRevisions,
          'sectionId': 'RVENT-REVS-BASELINE-2',
        },
        {
          'op': 'formField',
          'document': _sbp,
          'path': '$sbpRevisions-1/content',
          'field': 'version',
          'value': '2.0.0',
        },
        {
          'op': 'formField',
          'document': _sbp,
          'path': '$sbpRevisions-1/content',
          'field': 'author',
          'value': 'dave',
        },
      ],
    ),
    c(
      'a document without revision entries: the baseline entry alone',
      edits: [
        {'op': 'clear', 'document': _prm, 'path': prmRevisions},
      ],
    ),
    c(
      'noRevisionHistory: a document that holds no root',
      edits: [
        {'op': 'clear', 'document': _prm, 'path': 'PRM'},
      ],
    ),
    c('releaseReleased', release: _major(status: 'released')),
    c(
      'notMajor',
      release: _major(version: '1.5.0', kind: 'minor'),
    ),
    c('previousNotReleased', previous: _previous(status: 'inWork')),
    c('previousNoTag', previous: _previous(tag: null)),
  ];
}

// ---------------------------------------------------------------------------
// Replaying a case
// ---------------------------------------------------------------------------

/// The model and the documents of the tier, read from [corpusDir].
class MajorBaselineCaseContext {
  /// The corpus folder.
  final String corpusDir;

  /// The model of `major_baseline.meta.json`.
  final SpecModel model;

  /// Creates a context.
  MajorBaselineCaseContext(this.corpusDir)
    : model = SpecModel.fromJson(
        jsonDecode(
              File('$corpusDir/major_baseline.meta.json').readAsStringSync(),
            )
            as Map<String, dynamic>,
      );

  /// The document of the corpus file [file], read from YAML.
  SpecDocument load(String file, String rootType) => SpecDocument.fromYaml(
    File('$corpusDir/$file').readAsStringSync(),
    buildSomMetaTree(model, rootType: rootType),
  );
}

SpecReleasePart _part(Map r) => SpecReleasePart(
  path: 'PRM/release/content',
  version: r['version'] as String?,
  kind: r['kind'] as String?,
  status: r['status'] as String?,
  tag: r['tag'] as String?,
);

/// The values of every entry of [list] in [doc]: its id and form.
List<Map<String, Object?>> revisionEntriesOf(SpecDocument doc, String list) => [
  for (final item in doc.listItems(list))
    {
      'path': item,
      'id': specItemIdOf(doc, item),
      'fields': {
        for (final f in doc.formFieldNames('$item/content').toList()..sort())
          f: doc.formField('$item/content', f),
      },
    },
];

/// The outcome of case [c], as its `expect`.
Map<String, Object?> runMajorBaselineCase(
  Map<String, dynamic> c,
  MajorBaselineCaseContext ctx,
) {
  final docs = {
    _sbp: ctx.load(majorBaselineSbpFile, 'D00SolutionBlueprint'),
    _prm: ctx.load(majorBaselinePrmFile, 'D14ProductReleaseManagement'),
  };
  for (final e in (c['edits'] as List).cast<Map>()) {
    final d = docs[e['document']]!;
    final path = e['path'] as String;
    switch (e['op']) {
      case 'formField':
        d.setFormField(path, e['field'] as String, e['value'] as String);
      case 'clear':
        d.removeValuesUnder(path);
      case 'addItem':
        d.addListItem(path, sectionId: e['sectionId'] as String);
      default:
        throw ArgumentError('unknown edit ${e['op']}');
    }
  }
  final reachable = (c['reachable'] as List).cast<String>().toSet();
  try {
    final r = majorBaseline(
      ctx.model,
      documents: docs,
      release: _part(c['release'] as Map),
      previous: _part(c['previous'] as Map),
      reachable: reachable.contains,
      deliveryRecord: c['deliveryRecord'] as String,
      date: c['date'] as String,
      author: c['author'] as String?,
    );
    return {
      ...r.toJson(),
      'written': {
        for (final d in r.documents)
          if (r.written[d.name] != null)
            d.name: revisionEntriesOf(r.written[d.name]!, d.list!),
      },
    };
  } on SpecMajorBaselineRefusal catch (x) {
    return {'refused': x.toJson()};
  }
}

// ---------------------------------------------------------------------------
// The golden log
// ---------------------------------------------------------------------------

/// The log format version.
const majorBaselineLogFormat = 1;

String _esc(String s) => s
    .replaceAll(r'\', r'\\')
    .replaceAll('\n', r'\n')
    .replaceAll('\r', r'\r')
    .replaceAll('\t', r'\t');

String _opt(Object? v) => v == null ? '-' : _esc('$v');

/// The log of every case: a header, then per case a `CASE` line and either
/// a `REFUSED` line (code, concerns, message) with an `UNREACHABLE` line per
/// entry listed (document, id, change), or a `BASELINE` line (major,
/// release, previous, tag, entry id), an `ENTRY` line (version, date,
/// change, summary), per document a `DOCUMENT` line (name, status, entry,
/// author) with a `DROPPED` line per entry dropped (id, version, change)
/// and a `KEPT` line per entry the written document holds (id, version,
/// author, change). Fields are separated by a tab; text is escaped (`\\`,
/// `\n`, `\r`, `\t`); a missing value is `-`.
String majorBaselineLog(List<Map<String, dynamic>> cases) {
  final b = StringBuffer()
    ..writeln(
      '# TomSpecs SOM history reset at a major — '
      'corpus/major_baseline_cases.json.',
    )
    ..writeln('# Dart and TypeScript must emit byte-identical output.')
    ..writeln('FORMAT\t$majorBaselineLogFormat');
  for (var i = 0; i < cases.length; i++) {
    final c = cases[i];
    final e = (c['expect'] as Map).cast<String, Object?>();
    b.writeln('CASE\t$i\t${c['name']}');
    final refused = e['refused'];
    if (refused is Map) {
      b.writeln(
        'REFUSED\t${refused['code']}\t${_opt(refused['concerns'])}\t'
        '${_esc('${refused['message']}')}',
      );
      for (final x in (refused['entries'] as List).cast<Map>()) {
        b.writeln(
          'UNREACHABLE\t${x['document']}\t${x['id']}\t${_opt(x['changeId'])}',
        );
      }
      continue;
    }
    final entry = (e['entry'] as Map).cast<String, Object?>();
    b
      ..writeln(
        'BASELINE\t${e['major']}\t${e['release']}\t${e['previous']}\t'
        '${e['tag']}\t${entry['id']}',
      )
      ..writeln(
        'ENTRY\t${entry['version']}\t${entry['date']}\t${entry['changeId']}\t'
        '${_esc('${entry['summary']}')}',
      );
    final written = (e['written'] as Map).cast<String, Object?>();
    for (final d in (e['documents'] as List).cast<Map>()) {
      b.writeln(
        'DOCUMENT\t${d['name']}\t${d['status']}\t${_opt(d['entry'])}\t'
        '${_opt(d['author'])}',
      );
      for (final x in (d['dropped'] as List).cast<Map>()) {
        b.writeln(
          'DROPPED\t${x['id']}\t${_opt(x['version'])}\t${_opt(x['changeId'])}',
        );
      }
      for (final x in (written[d['name']] as List? ?? const []).cast<Map>()) {
        final f = (x['fields'] as Map).cast<String, Object?>();
        b.writeln(
          'KEPT\t${x['id']}\t${_opt(f['version'])}\t${_opt(f['author'])}\t'
          '${_opt(f['changeId'])}',
        );
      }
    }
  }
  return b.toString();
}

const _enc = JsonEncoder.withIndent('  ');

/// [json] as a corpus file: indented, newline-terminated.
String majorBaselineJsonFile(Object? json) => '${_enc.convert(json)}\n';

/// The file `major_baseline_cases.json`.
Map<String, Object?> buildMajorBaselineCases(MajorBaselineCaseContext ctx) => {
  'description': majorBaselineCasesDescription,
  'model': 'major_baseline.meta.json',
  'documents': [majorBaselineSbpFile, majorBaselinePrmFile],
  'cases': [
    for (final c in majorBaselineCaseInputs())
      {
        ...c,
        'expect': jsonDecode(
          jsonEncode(
            runMajorBaselineCase(
              jsonDecode(jsonEncode(c)) as Map<String, dynamic>,
              ctx,
            ),
          ),
        ),
      },
  ],
};
