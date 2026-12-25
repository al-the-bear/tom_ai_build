// The impact-set tier of the conformance corpus (RC-T4,
// `tom_specs_release_cycles.md` §RCY-PTH-P0): `SpecImpactVerdicts.read`,
// `readImpactTestsMap`, `impactSet` and `impactEvaluationMarkdown` —
// `tom_som_conformance/corpus/impact_set_cases.json`, replayed by the Dart and
// TypeScript runtimes; golden log `tom_som_conformance/golden/impact_set/
// dart.log`.
//
// Every case runs over the walk of the shared Demo document (`specImpactWalk`
// over `model.meta.json` with `state.json` as `Demo`, the absent `Sidecar`
// walked too), the area catalogue of `codespecs_extract_cases.json`
// (`catalog`) and, when the case says `extracts: true`, its extracts of the
// same document (`extracts[].yaml`, read with `CodeSpecsExtract.fromYaml`).
// A case: `name`, `verdicts` (the YAML text of `impact/verdicts.yaml`),
// `extracts` (bool), `backlinks` (a `codespecs-backlinks` index, or null),
// `tests` (the YAML text of a test mapping, or null), `product`, `version`,
// and `expect`: `refused` (SpecImpactSetRefusal.toJson) or null; `result`
// (SpecImpactSet.toJson) or null; `evaluation` (impactEvaluationMarkdown) or
// null. The Dart reference writes the case file and the log
// (`UPDATE_CORPUS=1` or `UPDATE_IMPACT_SET=1`) and, on every run, replays the
// committed cases.
library;

import 'dart:convert';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

/// The description of `impact_set_cases.json`.
const impactSetCasesDescription =
    'The impact set of a release (RC-T4, tom_specs_release_cycles.md '
    '§RCY-PTH-P0): the change analyst\'s verdicts (impact/verdicts.yaml, '
    'per subtree: a verdict on a path applies below it unless a deeper one '
    'overrides it, for the change items it names) over the impact walk of '
    'the shared Demo document (model.meta.json, state.json as Demo, the '
    'absent Sidecar), the area catalogue and extracts of '
    'codespecs_extract_cases.json, a back-link index and a test mapping: the '
    'sections written and relied on, the CodeSpecs areas and IR documents, '
    'the tests and the code, per change item and in total; the findings '
    '(no set written) and refusals; impact/evaluation.md. Replayed by the '
    'Dart and TypeScript runtimes; their logs are '
    'golden/impact_set/<language>.log.';

const _verdicts = '''
changeItems: [CHI-ITEM-1, CHI-ITEM-2]
verdicts:
  - path: DEMO
    verdict: unaffected
  - path: SIDE
    verdict: unaffected
  - path: DEMO/items
    verdict: affected
    changeItems: [CHI-ITEM-1]
    reason: The items gain a status.
  - path: DEMO/CARD-LST
    verdict: needed
    changeItems: [CHI-ITEM-1]
    reason: The cards show the items.
  - path: DEMO/CARD-LST-2
    verdict: unaffected
    changeItems: [CHI-ITEM-1]
  - path: DEMO/notes
    verdict: affected
    changeItems: [CHI-ITEM-2]
  - path: DEMO/REG
    verdict: needed
    changeItems: [CHI-ITEM-2]
''';

const _backlinks = {
  'format': 'codespecs-backlinks',
  'formatVersion': 1,
  'inputs': <String, Object?>{},
  'declarations': [
    {
      'locus': 'client',
      'package': 'demo_codespec_client',
      'name': 'DemoCardsView',
      'owner': null,
      'path': 'lib/src/view_state/demo_cards_view.dart',
      'kind': 'classDecl',
      'file': 'lib/src/view_state/demo_cards_view.dart',
      'line': 14,
      'markers': ['CsViewState'],
      'codeSpec': null,
      'docSpec': null,
      'docSpecLine': null,
      'tokens': ['CARD-ALPHA'],
    },
    {
      'locus': 'shared',
      'package': 'demo_codespec_shared',
      'name': 'DemoTitle',
      'owner': null,
      'path': 'lib/src/text/demo_title.dart',
      'kind': 'classDecl',
      'file': 'lib/src/text/demo_title.dart',
      'line': 3,
      'markers': ['CsText'],
      'codeSpec': null,
      'docSpec': null,
      'docSpecLine': null,
      'tokens': ['TTL'],
    },
  ],
};

const _tests = '''
tests:
  - test: test/items_test.dart
    sections: [DEMO/items]
  - test: test/card_alpha_test.dart
    sections: [CARD-ALPHA]
  - test: test/meta_test.dart
    sections: [DEMO/META]
''';

/// Every case's inputs, in order.
List<Map<String, Object?>> impactSetCaseInputs() {
  Map<String, Object?> c(
    String name,
    String verdicts, {
    bool extracts = false,
    Map<String, Object?>? backlinks,
    String? tests,
    String? product = 'demo',
    String? version = '1.1.0',
  }) => {
    'name': name,
    'verdicts': verdicts,
    'extracts': extracts,
    'backlinks': backlinks,
    'tests': tests,
    'product': product,
    'version': version,
  };
  return [
    c('before Phase 4: the routing only, no tests, no code', _verdicts),
    c(
      'with extracts, back-links and a test mapping',
      _verdicts,
      extracts: true,
      backlinks: _backlinks,
      tests: _tests,
    ),
    c(
      'a deeper verdict overrides; items default to the file\'s',
      '''
changeItems: [CHI-ITEM-3]
verdicts:
  - path: DEMO
    verdict: affected
  - path: DEMO/META
    verdict: unaffected
  - path: DEMO/REG
    verdict: needed
  - path: SIDE
    verdict: unaffected
''',
      product: null,
      version: null,
    ),
    c('a document the project does not have yet: a new document', '''
changeItems: [CHI-ITEM-4]
verdicts:
  - path: DEMO
    verdict: unaffected
  - path: SIDE
    verdict: affected
    reason: The sidecar document is written for the first time.
'''),
    c('a missing verdict: the topmost section named', '''
changeItems: [CHI-ITEM-1, CHI-ITEM-2]
verdicts:
  - path: DEMO
    verdict: unaffected
    changeItems: [CHI-ITEM-1]
  - path: DEMO/items
    verdict: affected
    changeItems: [CHI-ITEM-2]
'''),
    c('an unknown path, an invalid verdict, an unknown item, a duplicate', '''
changeItems: [CHI-ITEM-1]
verdicts:
  - path: DEMO
    verdict: unaffected
  - path: SIDE
    verdict: unaffected
  - path: DEMO/nowhere
    verdict: affected
  - path: DEMO/items
    verdict: changed
  - path: DEMO/notes
    verdict: needed
    changeItems: [CHI-ITEM-9]
  - path: DEMO
    verdict: affected
'''),
    c('no change item judged', '''
verdicts:
  - path: DEMO
    verdict: unaffected
  - path: SIDE
    verdict: unaffected
'''),
    c('verdicts that do not read', 'verdicts: [ {path: DEMO}'),
    c('a test mapping that does not read', _verdicts, tests: 'tests: 3'),
  ];
}

/// The walk every case runs over.
List<SpecImpactRootWalk> impactSetCaseWalk(
  Map<String, dynamic> model,
  Map<String, dynamic> state,
) => specImpactWalk(SpecModel.fromJson(model), {
  'Demo': SpecDocument()..loadJson(state),
});

/// The outcome of case [c], as its `expect`.
Map<String, Object?> runImpactSetCase(
  Map<String, dynamic> c, {
  required List<SpecImpactRootWalk> walk,
  required CodeSpecsAreaCatalog catalog,
  required List<CodeSpecsExtract> extracts,
}) {
  try {
    final verdicts = SpecImpactVerdicts.read(c['verdicts'] as String);
    final tests = c['tests'] == null
        ? null
        : readImpactTestsMap(c['tests'] as String);
    final set = impactSet(
      walk: walk,
      verdicts: verdicts,
      catalog: catalog,
      extracts: c['extracts'] == true ? extracts : null,
      backlinks: (c['backlinks'] as Map?)?.cast<String, Object?>(),
      tests: tests,
      product: c['product'] as String?,
      version: c['version'] as String?,
    );
    return {
      'refused': null,
      'result': set.toJson(),
      'evaluation': impactEvaluationMarkdown(
        verdicts,
        set,
        product: c['product'] as String?,
        version: c['version'] as String?,
      ),
    };
  } on SpecImpactSetRefusal catch (e) {
    return {'refused': e.toJson(), 'result': null, 'evaluation': null};
  }
}

// ---------------------------------------------------------------------------
// The golden log
// ---------------------------------------------------------------------------

/// The log format version.
const impactSetLogFormat = 1;

String _esc(String s) => s
    .replaceAll(r'\', r'\\')
    .replaceAll('\n', r'\n')
    .replaceAll('\r', r'\r')
    .replaceAll('\t', r'\t');

/// The golden log of [cases]: per case its header, then the refusal, the
/// findings, the set as YAML and the evaluation.
String impactSetLog(List<Map<String, dynamic>> cases) {
  final b = StringBuffer()
    ..writeln('# TomSpecs SOM impact set — corpus/impact_set_cases.json.')
    ..writeln('# Dart and TypeScript must emit byte-identical output.')
    ..writeln('FORMAT\t$impactSetLogFormat');
  for (var i = 0; i < cases.length; i++) {
    final c = cases[i];
    final e = (c['expect'] as Map).cast<String, Object?>();
    b.writeln('CASE\t$i\t${c['name']}');
    if (e['refused'] case final Map r) {
      b.writeln('REFUSED\t${r['code']}\t${_esc('${r['message']}')}');
      continue;
    }
    final result = (e['result'] as Map).cast<String, Object?>();
    for (final f in (result['findings'] as List).cast<Map>()) {
      b.writeln('FINDING\t${_esc(jsonEncode(f))}');
    }
    final set = result['set'];
    b
      ..writeln('SET\t${set == null ? '-' : _esc(writeEmbeddedYaml(set))}')
      ..writeln('EVALUATION\t${_esc(e['evaluation'] as String)}');
  }
  return b.toString();
}

/// The file `impact_set_cases.json`: the inputs of every case with the
/// outcome the reference replays them to, as `expect`.
Map<String, Object?> buildImpactSetCases({
  required List<SpecImpactRootWalk> walk,
  required CodeSpecsAreaCatalog catalog,
  required List<CodeSpecsExtract> extracts,
}) => {
  'description': impactSetCasesDescription,
  'model': 'model.meta.json',
  'state': 'state.json',
  'codespecs': 'codespecs_extract_cases.json',
  'cases': [
    for (final c in impactSetCaseInputs())
      {
        ...c,
        'expect': jsonDecode(
          jsonEncode(
            runImpactSetCase(
              jsonDecode(jsonEncode(c)) as Map<String, dynamic>,
              walk: walk,
              catalog: catalog,
              extracts: extracts,
            ),
          ),
        ),
      },
  ],
};
