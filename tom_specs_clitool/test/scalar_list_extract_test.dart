/// An interface extract whose section is an item of a scalar list (the
/// validation rules of an interface's data specification): the extract keeps
/// the items before it, so the item stays at the position its path names, and
/// a body taken before that (the item alone, at position 1) is placed back by
/// its section id before it is compared, whether its value is written as a
/// plain or a block scalar (tom_specs checksplit14, tom_uam@1.0.0's DEP-58).
library;

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';

const _list = 'IIS/externalInterfaces/EIE-INTE-LST';
const _rule =
    'A password hash is accepted only with a scheme marker Tom UAM can '
    'verify — bcrypt, PBKDF2 and scrypt at or above the floors (-> FR-86).';

final _tree = buildSomMetaTree(
  somSpecModel,
  rootType: 'D07IntegrationInterfaceSpecification',
);

/// An integration specification with two interfaces, the second holding four
/// validation rules; answers it and the path of the fourth rule.
(SpecDocument, String) _iis() {
  final doc = SpecDocument();
  doc.addListItem(_list, sectionId: 'EIE-INTE-OIDC-PROVIDER');
  final json = doc.addListItem(_list, sectionId: 'EIE-INTE-JSON-IMPORT');
  doc.setHeadline(json, 'JSON import and export of users');
  final rules = '$json/dataSpec/INDASP-VALI-LST';
  late String fourth;
  for (var i = 1; i <= 4; i++) {
    fourth = doc.addListItem(rules, sectionId: 'INDASP-VALI-JSON-$i');
    doc.setContent(fourth, i == 4 ? _rule : 'Rule $i.');
  }
  return (doc, fourth);
}

/// What an extract of [path] held before the fix: the interface list with
/// its placeholders, the rule alone in its list, written [plain] or as a
/// block scalar.
String _oldBody({required bool plain}) {
  final value = plain ? _rule : '|2-\n                $_rule';
  return '''
# TomSpecs document (*.tomspecs.yaml). Hierarchical format v2.
version: 2
document:
  IIS D07IntegrationInterfaceSpecification:
    EXIN externalInterfaces:
      EIE-INTE-LST interfaces:
        EIE-INTE-OIDC-PROVIDER: {}
        EIE-INTE-JSON-IMPORT:
          headline: JSON import and export of users
          INDASP dataSpec:
            INDASP-VALI-LST validationRules:
              INDASP-VALI-JSON-4: $value
''';
}

bool _differs(SpecDocument a, SpecDocument b, String path) => !specDiff(
  somSpecModel,
  from: {'integration': a},
  to: {'integration': b},
  path: path,
).isEmpty;

void main() {
  test('SLX-1: the extract of a scalar list item keeps the items before it, '
      'so its encoding reads back with the value at the same path', () {
    final (iis, path) = _iis();
    final x = sectionExtract(somSpecModel, iis, path);
    final yaml = SpecDocumentYaml.encode(document: x.document, tree: _tree);
    final back = SpecDocumentYaml.decode(yaml, _tree).document;
    expect(back.content(path), _rule);
    expect(back.listItems(path.substring(0, path.lastIndexOf('-'))), [
      for (var i = 1; i <= 4; i++) path.replaceFirst(RegExp(r'\d+$'), '$i'),
    ]);
    // The other rules are left out, empty.
    expect(back.content(path.replaceFirst(RegExp(r'\d+$'), '1')), isNull);
    expect(_differs(back, iis, path), isFalse);
  });

  for (final plain in [true, false]) {
    test('SLX-${plain ? 2 : 3}: a body taken before, the rule alone and '
        'written as a ${plain ? 'plain' : 'block'} scalar, is placed back '
        'by its id and compares equal; a changed value still differs', () {
      final (iis, path) = _iis();
      final body = SpecDocumentYaml.decode(
        _oldBody(plain: plain),
        _tree,
      ).document;
      // As read, the rule sits at position 1 of its list: the drift.
      expect(body.content(path), isNull);
      expect(_differs(body, iis, path), isTrue);
      alignExtract(somSpecModel, body, iis, path);
      expect(body.content(path), _rule);
      expect(_differs(body, iis, path), isFalse);

      final edited = SpecDocumentYaml.decode(
        _oldBody(plain: plain).replaceFirst('scrypt', 'Argon2'),
        _tree,
      ).document;
      alignExtract(somSpecModel, edited, iis, path);
      expect(edited.content(path), contains('Argon2'));
      expect(_differs(edited, iis, path), isTrue);
    });
  }

  test('SLX-4: a fragment already at its position, or one the reference gives '
      'no id to, is left as it is', () {
    final (iis, path) = _iis();
    final x = sectionExtract(somSpecModel, iis, path).document;
    final before = x.toJson();
    alignExtract(somSpecModel, x, iis, path);
    expect(x.toJson(), before);
    final body = SpecDocumentYaml.decode(_oldBody(plain: true), _tree).document;
    final unrelated = SpecDocument();
    final untouched = body.toJson();
    alignExtract(somSpecModel, body, unrelated, path);
    expect(body.toJson(), untouched);
  });
}
