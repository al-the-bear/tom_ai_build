/// The release document `PRM` (`D14ProductReleaseManagement`) on a filled
/// sample: `test/fixtures/sample.prm.tomspecs.yaml`, a minor release of Tom
/// UAM with every list of the root populated.
///
/// The sample is the one `tom_som_conformance/samples/` carries too, so the
/// nine runtimes' sample gates read the same document this test does.
library;

import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    show SpecDocument, SpecDocumentYaml;
import 'package:tom_specs_model/tom_specs_model.dart';

import 'support/real_model_tree.dart';

const _prm = 'D14ProductReleaseManagement';
const _fixture = 'test/fixtures/sample.prm.tomspecs.yaml';

void main() {
  group('the PRM sample', () {
    late String text;
    setUp(() => text = File(_fixture).readAsStringSync());

    test('is a fixed point of the YAML codec', () {
      final decoded = SpecDocumentYaml.decode(text, treeFor(_prm));
      final rewritten = SpecDocumentYaml.encode(
        document: decoded.document,
        tree: treeFor(_prm),
      );
      expect(rewritten, text);
    });

    test('round-trips through its Markdown rendition', () {
      final doc = SpecDocumentYaml.decode(text, treeFor(_prm)).document;
      final md = doc.toMarkdown(realModel(), rootType: _prm);
      expect(md, contains('<!--[CHI-ITEM-2]-->'));
      final back = SpecDocument.fromMarkdown(md, realModel());
      expect(back.result.rejections, isEmpty);
      expect(back.document.toJson(), doc.toJson());
    });

    test('holds the release, the change set and the delivery record', () {
      final doc = SpecDocumentYaml.decode(text, treeFor(_prm)).document;
      final json = doc.toJson().toString();
      for (final value in [
        'minor',
        'inWork',
        'cFeature',
        'fDefect',
        'f3SpecificationImplicit',
        'internalTomSpecs',
        'beforePhase4',
        'impact/impact_set.yaml',
      ]) {
        expect(json, contains(value), reason: value);
      }
    });
  }, skip: hasRealModel ? null : realModelAbsentReason);

  test('the container holds the PRM and writes it as itself', () {
    final project = DocSpecsProject();
    expect(
      project.productReleaseManagement,
      isA<D14ProductReleaseManagement>(),
    );
    project.productReleaseManagement.content = 'Release 1.1.0 of Tom UAM.';
    final yaml = project.toYamlForRoot(
      project.productReleaseManagement,
      tree: treeFor(_prm),
    );
    expect(yaml, contains('PRM D14ProductReleaseManagement:'));
    expect(yaml, contains('Release 1.1.0 of Tom UAM.'));
  }, skip: hasRealModel ? null : realModelAbsentReason);
}
