// A document of a release in work, mid-round (SOM §11.9.3, *Release change
// marks*): what `deriveFields` and the instance tier read of it.
//
// - A derive in a release in work (`changes:`) reads the review marks still
//   pending as proposed, as the document set's scan does when it reports
//   `derivedChangePending`: the two name the same changes.
// - A document whose only marks are release change marks validates: they are
//   the release's own values, read accepted by every instance phase.
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

const _context = SpecChangeContext(
  ['CHI-ITEM-9'],
  author: 'agent_spec_author',
  at: '2026-12-07T08:00+01:00',
);

final _corpus = '${Directory.current.path}/../tom_som_conformance/corpus';

void main() {
  late SpecModel model;
  late Map<String, dynamic> state;

  setUpAll(() {
    model = SpecModel.fromJson(
      jsonDecode(File('$_corpus/links.meta.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    final cases =
        (jsonDecode(File('$_corpus/derive_cases.json').readAsStringSync())
                as Map<String, dynamic>)['cases']
            as List;
    state =
        (cases.cast<Map<String, dynamic>>().firstWhere(
                  (c) => (c['name'] as String).startsWith(
                    'step 2: a copy, collected rows, a lookup',
                  ),
                )['state']
                as Map)
            .cast<String, dynamic>();
  });

  SpecDocument load() => SpecDocument()..loadJson(state);

  Set<String> places(SpecDeriveResult r) => {
    for (final c in r.changes) '${c.kind} ${c.path} ${c.field ?? ''}',
  };

  test('a release derive reads a pending review proposal as the set scan '
      'does', () {
    // Derived throughout, then a review proposal on a lookup's source row:
    // the requirement's lastVersion follows REV-ITEM-LST-1's version.
    final doc = deriveFields(model, load(), marked: false).document;
    SpecReviewAnnotations(doc).setMarked(
      path: 'BLU/REV-ITEM-LST-1/content',
      field: 'version',
      text: '1.2',
      author: 'agent_spec_author',
      at: '2026-12-07T08:00+01:00',
    );

    // What the document set's scan runs for `derivedChangePending`.
    final scan = deriveFields(model, doc, dryRun: true);
    // What `tomAi_specDeriveFields` runs in a release in work.
    final release = deriveFields(model, doc, dryRun: true, changes: _context);

    expect(
      scan.changes.map((c) => '${c.path} ${c.field}'),
      contains('BLU/requirements/REQ-ITEM-LST-1/content lastVersion'),
    );
    expect(places(release), places(scan));
    expect(
      release.changes.firstWhere((c) => c.field == 'lastVersion').newValue,
      '1.2',
    );
  });

  test('a document holding only release change marks validates', () {
    final plain = deriveFields(model, load(), marked: false).document;
    final released = deriveFields(model, load(), changes: _context).document;
    // The derive wrote release change marks, and nothing else.
    final marks = SpecReviewAnnotations(released).list();
    expect(marks, isNotEmpty);
    expect(marks.every((a) => a.releaseChange), isTrue);

    final errors = validateDocument(model, released);
    expect(
      errors.where((e) => e.code == SpecValidationCode.linkValuePending),
      isEmpty,
    );
    expect(
      errors.where((e) => e.code == SpecValidationCode.missingRequiredField),
      isEmpty,
    );
    expect(
      errors.map((e) => e.toString()).toList(),
      validateDocument(model, plain).map((e) => e.toString()).toList(),
    );
  });

  test('a place following the revision history (a lookup with newest) is '
      'written plain in a release, the rest as release change marks', () {
    final doc = deriveFields(model, load(), marked: false).document;
    // A newer revision entry: the newest version moves to 1.1; and a lookup
    // source changed: the requirement's lastVersion moves too.
    final r = doc.addListItem('BLU/RVENT-REVS-LST');
    doc.setFormField('$r/content', 'version', '1.1');
    doc.setFormField('BLU/REV-ITEM-LST-1/content', 'version', '1.3');
    final out = deriveFields(model, doc, changes: _context).document;

    // The history place: plain, no mark, the new value.
    expect(out.formField('BLU/STA', 'newestVersion'), '1.1');
    // The other derived place: a release change mark naming the item.
    final last = out.formField(
      'BLU/requirements/REQ-ITEM-LST-1/content',
      'lastVersion',
    )!;
    expect(last, contains('CHI-ITEM-9'));
    expect(
      SpecReviewAnnotations(out).list().where((a) => a.path == 'BLU/STA'),
      isEmpty,
    );
  });

  test('a pending review mark is still read as pending', () {
    final doc = deriveFields(model, load(), marked: false).document;
    SpecReviewAnnotations(doc).setMarked(
      path: 'BLU/REV-ITEM-LST-1/content',
      field: 'version',
      text: '1.2',
      author: 'agent_spec_author',
      at: '2026-12-07T08:00+01:00',
    );
    expect(
      validateDocument(model, doc).map((e) => e.code),
      contains(SpecValidationCode.linkValuePending),
    );
  });
}
