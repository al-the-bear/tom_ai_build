/// Shared sections between products (`tom_specs_model_rules.md` §9.7): an
/// integration interface specification with two register entries
/// (`test/fixtures/sample.shared.iis.tomspecs.yaml`, one `equal`, one
/// `subset`) and a release document whose synchronization point references
/// them (`test/fixtures/sample.shared.prm.tomspecs.yaml`).
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    show SpecDocument, SpecDocumentYaml;

import 'support/real_model_tree.dart';

const _iis = 'D07IntegrationInterfaceSpecification';
const _prm = 'D14ProductReleaseManagement';
const _iisFixture = 'test/fixtures/sample.shared.iis.tomspecs.yaml';
const _prmFixture = 'test/fixtures/sample.shared.prm.tomspecs.yaml';

void main() {
  group('the shared sections samples', () {
    for (final (root, fixture) in [(_iis, _iisFixture), (_prm, _prmFixture)]) {
      test('$fixture is a fixed point of the YAML codec', () {
        final text = File(fixture).readAsStringSync();
        final decoded = SpecDocumentYaml.decode(text, treeFor(root));
        expect(
          SpecDocumentYaml.encode(
            document: decoded.document,
            tree: treeFor(root),
          ),
          text,
        );
      });

      test('$fixture round-trips through its Markdown rendition', () {
        final doc = SpecDocumentYaml.decode(
          File(fixture).readAsStringSync(),
          treeFor(root),
        ).document;
        final md = doc.toMarkdown(realModel(), rootType: root);
        final back = SpecDocument.fromMarkdown(md, realModel());
        expect(back.result.rejections, isEmpty);
        expect(back.document.toJson(), doc.toJson());
      });
    }

    test('the register holds an equal and a subset share', () {
      final json = jsonEncode(
        SpecDocumentYaml.decode(
          File(_iisFixture).readAsStringSync(),
          treeFor(_iis),
        ).document.toJson(),
      );
      for (final value in [
        'SHSEC-SHAR-1',
        'SHSEC-SHAR-2',
        'equal',
        'subset',
        'consumer',
        'tom_core',
      ]) {
        expect(json, contains(value), reason: value);
      }
    });

    test('every shared section the point names resolves in the assembled '
        'set', () {
      final register = RegExp(r'SHSEC-SHAR-\d+')
          .allMatches(
            jsonEncode(
              SpecDocumentYaml.decode(
                File(_iisFixture).readAsStringSync(),
                treeFor(_iis),
              ).document.toJson(),
            ),
          )
          .map((m) => m.group(0)!)
          .toSet();
      final prm = jsonEncode(
        SpecDocumentYaml.decode(
          File(_prmFixture).readAsStringSync(),
          treeFor(_prm),
        ).document.toJson(),
      );
      final refs = RegExp(r'"refs":"([^"]*)"').firstMatch(prm)!.group(1)!;
      final named = refs.split(',').map((r) => r.trim()).toSet();
      expect(named, {'SHSEC-SHAR-1', 'SHSEC-SHAR-2'});
      expect(
        register.containsAll(named),
        isTrue,
        reason: '$named in $register',
      );
    });
  }, skip: hasRealModel ? null : realModelAbsentReason);
}
