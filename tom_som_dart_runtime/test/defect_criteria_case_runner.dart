// The defect-tools tier of the conformance corpus: `specCriteria`, the
// document side of `tomspecs :spec-derivation-check` and
// `:spec-suite-check` — `tom_som_conformance/corpus/defect_criteria_cases.json`
// over its own small model and document (`defect_criteria.meta.json`,
// `defect_criteria/defect_criteria.sbp.tomspecs.yaml`); golden log
// `tom_som_conformance/golden/defect_criteria/dart.log`. The Dart reference
// writes the model, the document, the case file and the log
// (`UPDATE_CORPUS=1` or `UPDATE_DEFECT_CRITERIA=1`); the TypeScript runtime
// replays the same file and writes `golden/defect_criteria/typescript.log`,
// which must equal it.
//
// A case: `name`; `edits` to the document (ops formField, addItem, clear);
// `expect`, the criteria (SpecCriterion.toJson each).
library;

import 'dart:convert';
import 'dart:io';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

/// The description of `defect_criteria_cases.json`.
const defectCriteriaCasesDescription =
    'The document side of the defect tools: specCriteria collects every '
    'criterion and example of a document set - the examples-and-criteria '
    'facet (FACRIT, FAEXM) and the places that count as it (ACE acceptance '
    'criteria, RQTSC test cases, RULEXM rule examples, INTESC interface test '
    'scenarios) - with its section id, kind, the item it belongs to and its '
    'origin; an entry with an origin is a clarification. Model: '
    'defect_criteria.meta.json; the document file is relative to this '
    'folder. Replayed by the Dart and TypeScript runtimes; their logs are '
    'golden/defect_criteria/<language>.log.';

/// The corpus file of the document, relative to the corpus folder.
const defectCriteriaSbpFile =
    'defect_criteria/defect_criteria.sbp.tomspecs.yaml';

const _rules = 'SBP/BRULE-RULE-LST';
const _reqs = 'SBP/FRE-REQU-LST';
const _ifaces = 'SBP/EXTINT-INTF-LST';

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

/// `defect_criteria.meta.json`: business rules with the facet and rule
/// examples, requirements with acceptance criteria and test cases,
/// interfaces with test scenarios.
Map<String, Object?> defectCriteriaMeta() {
  const text = {'name': 'content', 'kind': 'content', 'contentType': 'text'};
  final entry = [_ff('then'), _ff('origin')];
  final classes = [
    _class('D00SolutionBlueprint', 'SBP', [
      text,
      _list('businessRules', 'BRULE-RULE', 'BusinessRuleEntry'),
      _list('functionalRequirements', 'FRE-REQU', 'RequirementEntry'),
      _list('externalInterfaces', 'EXTINT-INTF', 'InterfaceEntry'),
    ], document: 'Solution Blueprint'),
    _class('BusinessRuleEntry', 'BRULE', [
      _form([_ff('statement', required: true)]),
      _complex('examplesAndCriteria', 'ExamplesAndCriteria'),
      _list('examples', 'RULEXM-EXAM', 'RuleExampleEntry'),
    ]),
    _class('ExamplesAndCriteria', 'EXACR', [
      text,
      _list('criteria', 'FACRIT-CRIT', 'FacetCriterionEntry'),
      _list('examples', 'FAEXM-EXAM', 'FacetExampleEntry'),
    ]),
    _class('FacetCriterionEntry', 'FACRIT', [_form(entry)]),
    _class('FacetExampleEntry', 'FAEXM', [_form(entry)]),
    _class('RuleExampleEntry', 'RULEXM', [_form(entry)]),
    _class('RequirementEntry', 'FRE', [
      _form([_ff('title', required: true)]),
      _list('acceptanceCriteria', 'ACE-CRIT', 'AcceptanceCriterionEntry'),
      _list('testCases', 'RQTSC-TEST', 'RequirementTestCaseEntry'),
    ]),
    _class('AcceptanceCriterionEntry', 'ACE', [_form(entry)]),
    _class('RequirementTestCaseEntry', 'RQTSC', [_form(entry)]),
    _class('InterfaceEntry', 'EXTINT', [
      _form([_ff('name', required: true)]),
      _list('testScenarios', 'INTESC-TEST', 'InterfaceTestScenarioEntry'),
    ]),
    _class('InterfaceTestScenarioEntry', 'INTESC', [_form(entry)]),
  ];
  return {
    'metaSchemaVersion': 1,
    'modelVersion': 1,
    'modelVersionLabel': 'defect-criteria-1.0',
    'generatedAt': '2026-12-10T08:00:00.000000Z',
    'classCount': classes.length,
    'rootCount': 1,
    'roots': [
      {
        'type': 'D00SolutionBlueprint',
        'title': 'Solution Blueprint',
        'sectionId': 'SBP',
        'description':
            'The defect-tools fixture: every place a criterion or example '
            'is written, two of them clarifications.',
      },
    ],
    'classes': {for (final c in classes) c['name'] as String: c},
  };
}

void _entry(SpecDocument d, String list, String id, String then, [String? o]) {
  final e = d.addListItem(list, sectionId: id);
  d.setFormField('$e/content', 'then', then);
  if (o != null) d.setFormField('$e/content', 'origin', o);
}

/// The fixture: a rule with two facet criteria (one a clarification), a
/// facet example and a rule example; a requirement with an acceptance
/// criterion (a clarification) and a test case; an interface with a
/// scenario.
SpecDocument defectCriteriaBlueprint() {
  final d = SpecDocument()..setContent('SBP/content', 'The order capture.');
  final r = d.addListItem(_rules, sectionId: 'BRULE-RULE-LIMIT');
  d.setFormField('$r/content', 'statement', 'An order above the limit fails.');
  _entry(d, '$r/examplesAndCriteria/FACRIT-CRIT-LST', 'FACRIT-CRIT-1', 'ok');
  _entry(
    d,
    '$r/examplesAndCriteria/FACRIT-CRIT-LST',
    'FACRIT-CRIT-2',
    'exactly the limit is accepted',
    '1.0.1:CHI-ITEM-1',
  );
  _entry(d, '$r/examplesAndCriteria/FAEXM-EXAM-LST', 'FAEXM-EXAM-1', 'refused');
  _entry(d, '$r/RULEXM-EXAM-LST', 'RULEXM-EXAM-1', 'refused above');
  final q = d.addListItem(_reqs, sectionId: 'FRE-REQU-ORDER');
  d.setFormField('$q/content', 'title', 'Order capture');
  _entry(
    d,
    '$q/ACE-CRIT-LST',
    'ACE-CRIT-1',
    'stored in the tenant time zone',
    '1.1.0:CHI-ITEM-2',
  );
  _entry(d, '$q/RQTSC-TEST-LST', 'RQTSC-TEST-1', 'an order is stored');
  final i = d.addListItem(_ifaces, sectionId: 'EXTINT-INTF-ERP');
  d.setFormField('$i/content', 'name', 'ERP');
  _entry(d, '$i/INTESC-TEST-LST', 'INTESC-TEST-1', 'the ERP answers');
  return d;
}

/// The corpus files the builder writes besides the cases.
Map<String, String> defectCriteriaCorpusFiles() {
  final meta = defectCriteriaMeta();
  final model = SpecModel.fromJson(
    jsonDecode(jsonEncode(meta)) as Map<String, dynamic>,
  );
  return {
    'defect_criteria.meta.json': defectCriteriaJsonFile(meta),
    defectCriteriaSbpFile: SpecDocumentYaml.encode(
      document: defectCriteriaBlueprint(),
      tree: buildSomMetaTree(model, rootType: 'D00SolutionBlueprint'),
    ),
  };
}

/// Every case's inputs, in order.
List<Map<String, Object?>> defectCriteriaCaseInputs() => [
  {'name': 'every place: criteria, examples, two clarifications', 'edits': []},
  {
    'name': 'an origin removed, another added',
    'edits': [
      {
        'op': 'formField',
        'path': '$_rules-1/examplesAndCriteria/FACRIT-CRIT-LST-2/content',
        'field': 'origin',
        'value': '',
      },
      {
        'op': 'formField',
        'path': '$_ifaces-1/INTESC-TEST-LST-1/content',
        'field': 'origin',
        'value': '1.2.0:CHI-ITEM-4',
      },
    ],
  },
  {
    'name': 'a list emptied',
    'edits': [
      {'op': 'clear', 'path': '$_reqs-1/ACE-CRIT-LST'},
    ],
  },
];

/// The model and the document of the tier.
class DefectCriteriaCaseContext {
  /// The corpus folder.
  final String corpusDir;

  /// The model of `defect_criteria.meta.json`.
  final SpecModel model;

  /// Creates a context.
  DefectCriteriaCaseContext(this.corpusDir)
    : model = SpecModel.fromJson(
        jsonDecode(
              File('$corpusDir/defect_criteria.meta.json').readAsStringSync(),
            )
            as Map<String, dynamic>,
      );

  /// The fixture document, read from its YAML.
  SpecDocument load() => SpecDocument.fromYaml(
    File('$corpusDir/$defectCriteriaSbpFile').readAsStringSync(),
    buildSomMetaTree(model, rootType: 'D00SolutionBlueprint'),
  );
}

/// The outcome of case [c], as its `expect`.
Map<String, Object?> runDefectCriteriaCase(
  Map<String, dynamic> c,
  DefectCriteriaCaseContext ctx,
) {
  final d = ctx.load();
  for (final e in (c['edits'] as List).cast<Map>()) {
    final path = e['path'] as String;
    switch (e['op']) {
      case 'formField':
        d.setFormField(path, e['field'] as String, e['value'] as String);
      case 'clear':
        d.removeValuesUnder(path);
      default:
        throw ArgumentError('unknown edit ${e['op']}');
    }
  }
  final criteria = specCriteria({'defect_criteria.sbp.tomspecs.yaml': d});
  return {
    'criteria': [for (final x in criteria) x.toJson()],
    'clarifications': [
      for (final x in criteria)
        if (x.isClarification) x.sectionId,
    ],
  };
}

/// The log format version.
const defectCriteriaLogFormat = 1;

String _opt(Object? v) => v == null ? '-' : '$v';

/// The log of every case: a header, then per case a `CASE` line, a
/// `CRITERION` line per entry (document, section id, kind, item id, origin)
/// and `CLARIFICATIONS`. Fields are separated by a tab; a missing value is
/// `-`; a list is joined with `,`.
String defectCriteriaLog(List<Map<String, dynamic>> cases) {
  final b = StringBuffer()
    ..writeln(
      '# TomSpecs SOM defect tools, the document side — '
      'corpus/defect_criteria_cases.json.',
    )
    ..writeln('# Dart and TypeScript must emit byte-identical output.')
    ..writeln('FORMAT\t$defectCriteriaLogFormat');
  for (var i = 0; i < cases.length; i++) {
    final c = cases[i];
    final e = (c['expect'] as Map).cast<String, Object?>();
    b.writeln('CASE\t$i\t${c['name']}');
    for (final x in (e['criteria'] as List).cast<Map>()) {
      b.writeln(
        'CRITERION\t${x['document']}\t${x['sectionId']}\t${x['kind']}\t'
        '${x['itemId']}\t${_opt(x['origin'])}',
      );
    }
    final cl = (e['clarifications'] as List);
    b.writeln('CLARIFICATIONS\t${cl.isEmpty ? '-' : cl.join(',')}');
  }
  return b.toString();
}

const _enc = JsonEncoder.withIndent('  ');

/// [json] as a corpus file: indented, newline-terminated.
String defectCriteriaJsonFile(Object? json) => '${_enc.convert(json)}\n';

/// The file `defect_criteria_cases.json`.
Map<String, Object?> buildDefectCriteriaCases(DefectCriteriaCaseContext ctx) =>
    {
      'description': defectCriteriaCasesDescription,
      'model': 'defect_criteria.meta.json',
      'document': defectCriteriaSbpFile,
      'cases': [
        for (final c in defectCriteriaCaseInputs())
          {
            ...c,
            'expect': jsonDecode(
              jsonEncode(
                runDefectCriteriaCase(
                  jsonDecode(jsonEncode(c)) as Map<String, dynamic>,
                  ctx,
                ),
              ),
            ),
          },
      ],
    };
