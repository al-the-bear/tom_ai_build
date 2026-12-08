/// The examples-and-criteria facet on a filled sample:
/// `test/fixtures/sample.facet.sbp.tomspecs.yaml`, a Solution Blueprint with one
/// item of each kind that gained the facet (`tom_specs_model_rules.md` §5.10),
/// every new list and field filled — the facet's criteria and examples, the
/// test cases of the technical, security and organizational requirements, an
/// operation's pre- and postconditions, an error code's `raisedBy` and
/// examples, a screen criterion's `concerns`, and `origin` on the facet's
/// entries and on the existing places.
library;

import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    show SpecDocument, SpecDocumentYaml;

import 'support/real_model_tree.dart';

const _sbp = 'D00SolutionBlueprint';
const _fixture = 'test/fixtures/sample.facet.sbp.tomspecs.yaml';

void main() {
  group('the facet sample', () {
    late String text;
    setUp(() => text = File(_fixture).readAsStringSync());

    test('is a fixed point of the YAML codec', () {
      final decoded = SpecDocumentYaml.decode(text, treeFor(_sbp));
      final rewritten = SpecDocumentYaml.encode(
        document: decoded.document,
        tree: treeFor(_sbp),
      );
      expect(rewritten, text);
    });

    test('round-trips through its Markdown rendition', () {
      final doc = SpecDocumentYaml.decode(text, treeFor(_sbp)).document;
      final md = doc.toMarkdown(realModel(), rootType: _sbp);
      for (final id in [
        'FACRIT-CRIT-1',
        'FAEXM-EXAM-1',
        'FAEXM-CODE-1',
        'ERRAIS-RAIS-1',
        'RQTSC-TEST-1',
      ]) {
        expect(md, contains(id), reason: id);
      }
      final back = SpecDocument.fromMarkdown(md, realModel());
      expect(back.result.rejections, isEmpty);
      expect(back.document.toJson(), doc.toJson());
    });

    test('holds every new list and field', () {
      final doc = SpecDocumentYaml.decode(text, treeFor(_sbp)).document;
      final json = doc.toJson().toString();
      for (final value in [
        // the facet's criteria and examples
        'the result is recorded',
        'boundary',
        // a screen criterion naming the screen's state
        'SCRST-ITEM-1',
        // the operation's pre- and postconditions
        'The caller administers the tenant.',
        'An export job exists for the tenant.',
        // the error code's raisedBy and examples
        'an export of the tenant has not finished',
        'the second call answers EXPORT_RUNNING',
        // the test cases of the other requirement kinds
        'A tampered archive is refused',
        'Support opens an archive',
        // origin on the existing places
        'Ten minutes for a large tenant',
        'Second export refused',
        'Relay unavailable',
      ]) {
        expect(json, contains(value), reason: value);
      }
      expect(
        RegExp('1\\.1\\.0:CHI-ITEM-2').allMatches(text).length,
        greaterThanOrEqualTo(10),
        reason: 'origin on the facet entries and the existing places',
      );
    });
  }, skip: hasRealModel ? null : realModelAbsentReason);
}
