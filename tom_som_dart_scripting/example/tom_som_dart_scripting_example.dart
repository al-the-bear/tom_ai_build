/// A scripted check run on the check API: a project rule — every operation
/// name starts with an allowed verb — written as a D4rt script, its verbs a
/// parameter, run over a small document on one interpreter.
library;

import 'package:tom_d4rt/tom_d4rt.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_scripting/tom_som_dart_scripting.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';

const _check = '''
import 'package:tom_specs/checks_api.dart';

void main(Map params) {
  final verbs = (params['verbs'] as List).toSet();
  for (final o in specSet.items('SVOPE')) {
    final name = specSet.field(o['doc'], o['path'], 'content', 'operationName');
    final verb = specSet.find(name, '^[a-z]+').first;
    if (!verbs.contains(verb)) {
      specSet.report(o['doc'], o['path'], '\$name starts with "\$verb", no allowed verb');
    }
  }
}
''';

void main() {
  // A document with two operations.
  const ops =
      'SBP/informationAndDataModel/serverOperationRegistry/'
      'SVOPE-OPER-LST';
  final doc = SpecDocument();
  for (final name in ['listOrders', 'frobnicateOrder']) {
    final item = doc.addListItem(ops);
    doc.setFormField('$item/content', 'operationName', name);
  }

  // The set indexed once, the API registered once on one interpreter.
  final api = ChecksApi(somSpecModel, {'sbp': doc})..buildIndexes();
  final interpreter = D4rt();
  registerChecksApi(interpreter, api);

  api
    ..currentCheck = 'operation-verbs'
    ..currentSeverity = 'warning';
  interpreter.execute(
    source: _check,
    positionalArgs: [
      {
        'verbs': ['list', 'get', 'save', 'remove'],
      },
    ],
  );
  for (final f in api.findings) {
    print(f);
  }
  // warning operation-verbs sbp …/SVOPE-OPER-LST-2: frobnicateOrder starts
  // with "frobnicate", no allowed verb
}
