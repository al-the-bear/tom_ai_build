// Tests for the section import of tom_som_dart_runtime's AnswerImporter
// (`:spec-import-answers --section`, lib/src/spec_checks/sbp_answer_import.dart):
// the edits of one section — form fields, list items added, removed or
// reordered, headlines — reach the YAML, an edit anywhere else is refused.
import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/spec_checks.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_schemas.dart';

import 'section_fixture.dart';

final _sbp = SpecRootDefinition(
  model: somSpecModel,
  tree: d00SolutionBlueprintMetaTree,
  rootType: 'D00SolutionBlueprint',
  schema: somDocSpecsSchema('solution-blueprint'),
);

const _section =
    'SBP/introductionAndScope/systemDescription/systemPurpose/'
    'scopeBoundaries';
const _list = '$_section/SIE-INSC-LST';

/// [text] with [from] replaced once; fails when [from] is not in it.
String _replace(String text, String from, String to) {
  expect(text, contains(from));
  return text.replaceFirst(from, to);
}

const _gamma = '''
####### <!--[SIE-INSC-GAMMA]--> <a id="SIE-INSC-GAMMA"></a> Gamma scope

| TomSpecField | Value |
| --- | --- |
| Category | Non-functional |

ItemDescription: The third item.

''';

const _betaHeading = '####### <!--[SIE-INSC-BETA]-->';

AnswerImporter _importer(String section) =>
    AnswerImporter.forYaml(_sbp, sectionFixtureYaml, section: section);

/// The fixture's rendition with a headline, a form field and a new item
/// edited inside the section.
String _editedInside(String rendition) {
  var edited = _replace(rendition, '> Alpha scope', '> Alpha in scope');
  final beta = edited.indexOf(_betaHeading);
  edited =
      edited.substring(0, beta) +
      _replace(
        edited.substring(beta),
        '| Category | Functional |',
        '| Category | Non-functional |',
      );
  return _replace(edited, _betaHeading, '$_gamma$_betaHeading');
}

void main() {
  group('SEC-1: edits inside the section', () {
    test('SEC-1.1 a headline, a form field and a new item reach the YAML', () {
      final importer = _importer('SCBND');
      final plan = importer.plan(_editedInside(importer.rendition));

      expect(plan.isRefused, isFalse, reason: plan.refusals.join('\n'));
      expect(plan.sectionPath, _section);
      expect(plan.sectionEdits, [
        'forms $_list@SIE-INSC-BETA/content category',
        'forms $_list@SIE-INSC-GAMMA/content category',
        'forms $_list@SIE-INSC-GAMMA/content itemDescription',
        'headlines $_list@SIE-INSC-ALPHA',
        'headlines $_list@SIE-INSC-GAMMA',
        'lists $_list',
      ]);
      final d = plan.newDocument!;
      expect(d.listItems(_list), ['$_list-1', '$_list-2', '$_list-3']);
      expect(d.headline('$_list-1'), 'Alpha in scope');
      expect(d.headline('$_list-2'), 'Gamma scope');
      // Beta moved to position 3; its default title is not stored.
      expect(d.headline('$_list-3'), isNull);
      expect(d.formField('$_list-3/content', 'category'), 'Non-functional');
      expect(
        d.formField('$_list-2/content', 'itemDescription'),
        'The third item.',
      );
      // A value the edit left alone keeps its line breaks.
      expect(
        d.formField('$_list-1/content', 'itemDescription'),
        'The first item, described over\ntwo lines.',
      );
    });

    test('SEC-1.2 the YAML holds exactly the edits (golden)', () {
      final importer = _importer('SCBND');
      final plan = importer.plan(_editedInside(importer.rendition));
      // The encoder's own form: fields in model order. The CLI puts the
      // document's own layout back (keepYamlLayout, CLI-4).
      final body = plan.newYaml!.substring(plan.newYaml!.indexOf('document:'));
      expect(body, '''
document:
  SBP D00SolutionBlueprint:
    INSC introductionAndScope:
      SYDSC systemDescription:
        content: |2-
          Tom UAM is the identity layer of a tenant.
        SYPUP systemPurpose:
          SCBND scopeBoundaries:
            SIE-INSC-LST inScopeItems:
              SIE-INSC-ALPHA:
                headline: |2-
                  Alpha in scope
                content:
                  category: |2-
                    Functional
                  itemDescription: |2-
                    The first item, described over
                    two lines.
              SIE-INSC-GAMMA:
                headline: |2-
                  Gamma scope
                content:
                  category: |2-
                    Non-functional
                  itemDescription: |2-
                    The third item.
              SIE-INSC-BETA:
                content:
                  category: |2-
                    Non-functional
                  itemDescription: |2-
                    The second item.
''');
    });

    test('SEC-1.3 the anchor and the document path name the same section', () {
      final byAnchor = _importer('SCBND');
      final byPath = _importer(_section);
      final edited = _editedInside(byAnchor.rendition);
      expect(byPath.plan(edited).newYaml, byAnchor.plan(edited).newYaml);
      // A list item's anchor works too.
      final item = _importer('SIE-INSC-ALPHA');
      final plan = item.plan(
        _replace(item.rendition, '> Alpha scope', '> Alpha in scope'),
      );
      expect(plan.isRefused, isFalse, reason: plan.refusals.join('\n'));
      expect(plan.sectionPath, '$_list-1');
      expect(plan.sectionEdits, ['headlines $_list@SIE-INSC-ALPHA']);
    });

    test('SEC-1.4 items reordered and removed', () {
      final importer = _importer('SCBND');
      final r = importer.rendition;
      final alpha = r.indexOf('####### <!--[SIE-INSC-ALPHA]-->');
      final beta = r.indexOf(_betaHeading);
      final alphaBlock = r.substring(alpha, beta);
      final betaBlock = r.substring(beta).trimRight();
      final swapped =
          '${r.substring(0, alpha)}$betaBlock\n\n${alphaBlock.trimRight()}\n';
      final moved = importer.plan(swapped);
      expect(moved.isRefused, isFalse, reason: moved.refusals.join('\n'));
      expect(moved.sectionEdits, ['lists $_list']);
      final d = moved.newDocument!;
      expect(d.headline('$_list-1'), isNull);
      expect(d.headline('$_list-2'), 'Alpha scope');
      expect(
        d.formField('$_list-1/content', 'itemDescription'),
        'The second item.',
      );

      final removed = importer.plan('${r.substring(0, beta).trimRight()}\n');
      expect(removed.isRefused, isFalse, reason: removed.refusals.join('\n'));
      expect(removed.sectionEdits, [
        'forms $_list@SIE-INSC-BETA/content category',
        'forms $_list@SIE-INSC-BETA/content itemDescription',
        'lists $_list',
      ]);
      expect(removed.newDocument!.listItems(_list), ['$_list-1']);
    });

    test('SEC-1.5 an unchanged rendition imports nothing', () {
      final importer = _importer('SCBND');
      final plan = importer.plan(importer.rendition);
      expect(plan.isRefused, isFalse);
      expect(plan.sectionEdits, isEmpty);
      expect(plan.newYaml, isNull);
    });
  });

  group('SEC-2: refused', () {
    test('SEC-2.1 an edit outside the section', () {
      final importer = _importer('SCBND');
      final edited = _replace(
        _editedInside(importer.rendition),
        'identity layer of a tenant',
        'identity layer of every tenant',
      );
      final plan = importer.plan(edited);
      expect(plan.isRefused, isTrue);
      expect(plan.refusals, [
        'content changed at `SBP/introductionAndScope/systemDescription/'
            'content`, outside the section `$_section`',
      ]);
      expect(plan.newYaml, isNull);
    });

    test('SEC-2.2 an item edit outside a section that is one item', () {
      final importer = _importer('SIE-INSC-ALPHA');
      final plan = importer.plan(_editedInside(importer.rendition));
      expect(plan.isRefused, isTrue);
      expect(
        plan.refusals,
        contains('lists changed at `$_list`, outside the section `$_list-1`'),
      );
    });

    test('SEC-2.3 a section the document does not have', () {
      final importer = _importer('NOPE');
      final plan = importer.plan(importer.rendition);
      expect(plan.refusals, [
        'no section `NOPE` in the document (a document path or the anchor of '
            'a heading of its rendition)',
      ]);
    });
  });
}
