/// The check API on a small Blueprint: the native reads, and a D4rt check
/// script run through it on one interpreter.
@TestOn('vm')
library;

import 'package:test/test.dart';
import 'package:tom_d4rt/tom_d4rt.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_scripting/tom_som_dart_scripting.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';

const _ops =
    'SBP/informationAndDataModel/serverOperationRegistry/'
    'SVOPE-OPER-LST';
const _entities = 'SBP/informationAndDataModel/dataModel/DAENT-ENTI-LST';

/// A Blueprint with two operations and two entities.
ChecksApi _api() {
  final doc = SpecDocument();
  for (final name in ['fetchOrderWorkList', 'confirmOrder']) {
    final item = doc.addListItem(_ops);
    doc
      ..setFormField('$item/content', 'operationName', name)
      ..setContent('$item/content', 'Calls `$name`.');
  }
  for (final name in ['Order', 'OrderLine']) {
    final item = doc.addListItem(_entities);
    doc
      ..setFormField('$item/DAENT-IDEN', 'entityName', name)
      ..setFormField('$item/DAENT-IDEN', 'description', 'The $name entity.');
  }
  return ChecksApi(somSpecModel, {'sbp': doc});
}

void main() {
  test('CHK-1: items, fields, texts and registries are read natively', () {
    final api = _api()..buildIndexes();
    final ops = api.items('SVOPE');
    expect(ops, hasLength(2));
    expect(ops.first.keys, containsAll(['doc', 'path', 'id', 'headline']));
    expect(
      api.names('SVOPE', 'content', 'operationName'),
      contains('fetchOrderWorkList'),
    );
    final op = ops.firstWhere(
      (o) =>
          api.field('sbp', o['path']!, 'content', 'operationName') ==
          'fetchOrderWorkList',
    );
    expect(api.text('sbp', op['path']!), contains('fetchOrderWorkList'));
    expect(api.find('a1 b22 c333', r'[a-z](\d+)', 1), ['1', '22', '333']);
    expect(api.documentNames(), ['sbp']);
  });

  test('CHK-2: a subtree read does not run into a sibling item', () {
    final api = _api();
    final entities = api.items('DAENT');
    final first = api.text('sbp', entities.first['path']!);
    final second = api.text('sbp', entities[1]['path']!);
    expect(first, isNot(contains(second.trim())));
  });

  test('CHK-3: the running check, its severity and documents', () {
    final api = _api()
      ..currentCheck = 'demo'
      ..currentSeverity = 'finding'
      ..currentDocuments = {'other'};
    expect(api.items('SVOPE'), isEmpty);
    api.currentDocuments = const {};
    expect(api.items('SVOPE'), hasLength(2));
    api.report('sbp', 'SBP/x', 'something');
    expect('${api.findings.single}', 'finding demo sbp SBP/x: something');
  });

  test('CHK-4: a D4rt check runs on the API, the interpreter reused', () {
    final api = _api();
    final interpreter = D4rt();
    registerChecksApi(interpreter, api);
    const script = '''
import 'package:tom_specs/checks_api.dart';
void main(Map params) {
  final ops = specSet.names('SVOPE', 'content', 'operationName');
  for (final o in specSet.items('SVOPE')) {
    final name = specSet.field(o['doc'], o['path'], 'content', 'operationName');
    if (!name.startsWith(params['prefix'])) {
      specSet.report(o['doc'], o['path'], '\$name does not start with \${params['prefix']}');
    }
  }
}
''';
    for (final prefix in ['fetch', 'zz']) {
      api.currentCheck = prefix;
      interpreter.execute(
        source: script,
        positionalArgs: [
          {'prefix': prefix},
        ],
      );
    }
    expect(api.findings.where((f) => f.check == 'zz'), hasLength(2));
    expect(api.findings.where((f) => f.check == 'fetch'), hasLength(1));
  });

  test('CHK-5: the SOM runtime bridges reach the runtime from a script', () {
    final interpreter = D4rt();
    TomSomRuntimeBridge.register(interpreter);
    final result = interpreter.execute(
      source: '''
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
int main() {
  final doc = SpecDocument();
  doc.setContent('SBP/introductionAndScope/content', 'Hello.');
  return doc.contentPaths.length;
}
''',
    );
    expect(result, 1);
  });
}
