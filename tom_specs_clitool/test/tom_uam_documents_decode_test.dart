// Tom UAM's specification documents read under the current model: every
// change to the model is additive (`tom_specs_model_rules.md` §5.10, the
// examples-and-criteria facet), so each document still decodes — the decoder
// throws for any key the model cannot place — and survives a YAML round trip
// unchanged. Skipped, with the reason, when the tom_uam checkout is not beside
// this one.
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';

final _documents = Directory(
  p.normalize(
    p.join(
      Directory.current.path,
      '..',
      '..',
      '..',
      'tom_uam',
      'tom_specs',
      'documents',
    ),
  ),
);

final _rootKey = RegExp(r'^  [A-Z0-9]+ (D\d\d[A-Za-z]+):', multiLine: true);

void main() {
  final files = _documents.existsSync()
      ? (_documents
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.tomspecs.yaml'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path)))
      : <File>[];
  test(
    'every Tom UAM document decodes and round-trips under the current model',
    () {
      expect(files, isNotEmpty);
      for (final file in files) {
        final text = file.readAsStringSync();
        final root = _rootKey.firstMatch(text)!.group(1)!;
        final tree = buildSomMetaTree(somSpecModel, rootType: root);
        final decoded = SpecDocumentYaml.decode(text, tree).document;
        final again = SpecDocumentYaml.decode(
          SpecDocumentYaml.encode(document: decoded, tree: tree),
          tree,
        ).document;
        expect(
          jsonEncode(again.toJson()),
          jsonEncode(decoded.toJson()),
          reason: p.basename(file.path),
        );
      }
    },
    skip: _documents.existsSync()
        ? false
        : 'the tom_uam checkout is not beside this one (${_documents.path})',
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
