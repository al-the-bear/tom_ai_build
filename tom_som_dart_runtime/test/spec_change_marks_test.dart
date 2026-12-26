// The write path of a release in work (SOM §11.9.3, *Release change
// marks*; `lib/src/release/spec_change_marks.dart`): every writer that goes
// through it writes release change marks naming the context's items, with
// the heading change ids on the section a value belongs to and no parent.
//
// The writers the corpus does not replay (`backfill`, `prefill`,
// `deriveFields` over the link fixture, the strip merge, the answer import)
// are checked here against their plain runs: the release's text of every
// value they write is the plain run's value, every value they change holds
// a release change mark (or lies under an item they added), and every
// section they change carries the items. The corpus tier
// (`change_mark_case_runner.dart`) pins the rest byte for byte.
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/spec_checks.dart';
import 'package:tom_som_dart_runtime/src/spec_list_order.dart'
    show specRenamedPath;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'change_mark_case_runner.dart';
import 'release_case_runner.dart';

const _items = ['CHI-ITEM-9'];
const _at = '2026-12-07T08:00+01:00';
const _context = SpecChangeContext(
  _items,
  author: 'agent_spec_author',
  at: _at,
);

final _corpus = '${Directory.current.path}/../tom_som_conformance/corpus';

SpecDocument _copy(SpecDocument d) => SpecDocument()..loadJson(d.toJson());

/// Every value of [d] by `content|path`, `forms|path|field`,
/// `headlines|path`.
Map<String, String> _values(SpecDocument d) => {
  for (final e in changeMarksStores(d).entries)
    if (e.key.startsWith('content|') ||
        e.key.startsWith('forms|') ||
        e.key.startsWith('headlines|'))
      e.key: e.value,
};

/// The section a value key belongs to.
String _sectionOfKey(String key) {
  final parts = key.split('|');
  return parts[0] == 'headlines' ? parts[1] : specChangeSectionOf(parts[1]);
}

/// Checks [marked] (the release run) against [plain] (the plain run of the
/// same operation) and [before] (the document both started from): the
/// release's text of each value is the plain one's; a changed value holds a
/// release change mark and its section the items, unless it lies under an
/// item the run added; an unchanged value is as it was. A form field named
/// in [plainFields] (derived by a lookup with `newest`: it follows the
/// revision history) is written plain, as the plain run wrote it. Answers how
/// many values the run marked.
int _checkAgainstPlain(
  SpecDocument before,
  SpecDocument plain,
  SpecDocument marked, {
  String? reason,
  Map<String, String> renamed = const {},
  Set<String> plainFields = const {},
}) {
  // The items the run kept (by their old paths) and added (by their new):
  // an item with a stored id is the old item of that id in its list, any
  // other the old item at its path ([renamed] applied), outer lists first.
  final inverse = {for (final e in renamed.entries) e.value: e.key};
  final forward = {...renamed};
  final beforeItems = {
    for (final l in before.listPaths) ...before.listItems(l),
  };
  final kept = <String>{}, added = <String>{};
  final lists = [...plain.listPaths]
    ..sort((a, b) => a.split('/').length - b.split('/').length);
  for (final l in lists) {
    final olds = before.listItems(specRenamedPath(inverse, l));
    final claimed = <String>{};
    final match = <String, String>{};
    for (final i in plain.listItems(l)) {
      final id = plain.itemSectionId(i);
      final o = olds.where((o) => id != null && before.itemSectionId(o) == id);
      if (o.isNotEmpty && claimed.add(o.first)) match[i] = o.first;
    }
    for (final i in plain.listItems(l)) {
      if (match.containsKey(i)) continue;
      final o = specRenamedPath(inverse, i);
      if (olds.contains(o) && claimed.add(o)) match[i] = o;
    }
    for (final i in plain.listItems(l)) {
      final o = match[i];
      if (o == null) {
        added.add(i);
        continue;
      }
      kept.add(o);
      inverse[i] = o;
      forward[o] = i;
    }
  }
  bool removed(String path) => beforeItems.any(
    (i) => !kept.contains(i) && (path == i || path.startsWith('$i/')),
  );
  String renameKey(String key) {
    final parts = key.split('|');
    parts[1] = specRenamedPath(forward, parts[1]);
    return parts.join('|');
  }

  final b = {
    for (final e in _values(before).entries)
      if (!removed(e.key.split('|')[1])) renameKey(e.key): e.value,
  };
  final p = _values(plain), m = _values(marked);
  bool underAdded(String key) {
    final path = key.split('|')[1];
    return added.any((a) => path == a || path.startsWith('$a/'));
  }

  var count = 0;
  for (final k in {...b.keys, ...p.keys, ...m.keys}) {
    expect(
      releaseCleanText(m[k] ?? ''),
      p[k] ?? '',
      reason: '$reason: $k reads as the plain run wrote it',
    );
    if ((b[k] ?? '') == (p[k] ?? '')) {
      expect(m[k], b[k], reason: '$reason: $k is unchanged');
      continue;
    }
    if (underAdded(k)) continue;
    final parts = k.split('|');
    if (parts[0] == 'forms' && plainFields.contains(parts[2])) {
      expect(m[k], p[k], reason: '$reason: $k is written plain');
      continue;
    }
    // A difference inside fenced code is never marked (SOM §11.9.3): the
    // new text is written plain there, and the heading records the change.
    expect(
      hasReleaseChangeMarks(m[k] ?? '') || (p[k] ?? '').contains('```'),
      isTrue,
      reason: '$reason: $k is marked',
    );
    expect(
      marked.changes(_sectionOfKey(k)),
      containsAll(_items),
      reason: '$reason: the section of $k carries the items',
    );
    count++;
  }
  // No parent section gets the items for a value of its child.
  for (final p in marked.changesPaths) {
    final own = {
      for (final k in m.keys)
        if (_sectionOfKey(k) == p) k,
    };
    final isList = marked.listPaths.contains(p) || before.listPaths.contains(p);
    final isItem = [
      ...marked.listPaths,
      ...before.listPaths,
    ].any((l) => marked.listItems(l).contains(p));
    expect(
      own.isNotEmpty || isList || isItem || !before.hasValuesUnder(p),
      isTrue,
      reason: '$reason: $p carries change ids for a value of its own',
    );
  }
  return count;
}

Map<String, dynamic> _cases(String file) =>
    jsonDecode(File('$_corpus/$file').readAsStringSync())
        as Map<String, dynamic>;

Map<String, SpecDocument> _documentsFrom(List json) => {
  for (final e in json)
    (e as List)[0] as String: SpecDocument()..loadJson(e[1] as Map),
};

void main() {
  final linkModel = SpecModel.fromJson(
    jsonDecode(File('$_corpus/links.meta.json').readAsStringSync())
        as Map<String, dynamic>,
  );

  group('the document-set writers in a release', () {
    test('backfill writes release change marks of the context\'s items', () {
      var marked = 0;
      for (final c
          in (_cases('backfill_cases.json')['cases'] as List)
              .cast<Map<String, dynamic>>()) {
        if (c['model'] != null || c['inline'] != null) continue;
        final docs = c['documents'] as List;
        final pairs = (c['pairs'] as List?)?.cast<String>().toSet();
        SpecBackfillResult run(SpecDocumentSet set, {SpecChangeContext? ch}) =>
            backfill(
              set,
              pairs: pairs,
              path: c['path'] as String?,
              author: c['author'] as String?,
              date: c['date'] as String?,
              changes: ch,
            );
        final plainSet = SpecDocumentSet(linkModel, _documentsFrom(docs));
        final markedSet = SpecDocumentSet(linkModel, _documentsFrom(docs));
        final SpecBackfillResult plain;
        try {
          plain = run(plainSet);
        } on SpecBackfillError {
          expect(
            () => run(markedSet, ch: _context),
            throwsA(isA<SpecBackfillError>()),
          );
          continue;
        }
        final bpName = plainSet.nameOf(plainSet.blueprintRoot!)!;
        final before = _documentsFrom(docs)[bpName]!;
        final r = run(markedSet, ch: _context);
        expect(r.changes.length, plain.changes.length, reason: c['name']);
        marked += _checkAgainstPlain(
          before,
          plain.blueprint,
          r.blueprint,
          reason: c['name'] as String,
          renamed: plain.renamed,
        );
      }
      expect(marked, greaterThan(0));
    });

    test('a set whose release change marks are its only marks is not '
        'refused, and a second run writes nothing', () {
      final c = (_cases('backfill_cases.json')['cases'] as List)
          .cast<Map<String, dynamic>>()
          .firstWhere(
            (c) =>
                c['name'] ==
                'a differing enum value: the '
                    'Phase 3 value written, plainly, with a revision entry naming '
                    'the pair',
          );
      final set = SpecDocumentSet(
        linkModel,
        _documentsFrom(c['documents'] as List),
      );
      final first = backfill(
        set,
        date: c['date'] as String?,
        changes: _context,
      );
      expect(first.changes, isNotEmpty);
      final bpName = set.nameOf(set.blueprintRoot!)!;
      expect(
        SpecReviewAnnotations(
          set[bpName]!,
        ).list().every((a) => a.releaseChange),
        isTrue,
      );
      final again = _copy(set[bpName]!);
      final second = backfill(
        set,
        date: c['date'] as String?,
        changes: _context,
      );
      expect(second.changes, isEmpty);
      expect(set[bpName]!.toJson(), again.toJson());
    });

    test('prefill marks what it writes into an existing document, and a '
        'document it creates is plain with its root carrying the items', () {
      var created = 0, filled = 0;
      for (final c
          in (_cases('prefill_cases.json')['cases'] as List)
              .cast<Map<String, dynamic>>()) {
        final docs = c['documents'] as List;
        final pairs = (c['pairs'] as List?)?.cast<String>().toSet();
        SpecPrefillResult run(SpecDocumentSet set, {SpecChangeContext? ch}) =>
            prefill(
              set,
              c['root'] as String,
              name: c['name_'] as String?,
              pairs: pairs,
              date: c['date'] as String?,
              changes: ch,
            );
        final plainSet = SpecDocumentSet(linkModel, _documentsFrom(docs));
        final markedSet = SpecDocumentSet(linkModel, _documentsFrom(docs));
        final SpecPrefillResult plain;
        try {
          plain = run(plainSet);
        } on SpecPrefillError {
          continue;
        }
        final r = run(markedSet, ch: _context);
        expect(r.filledPairs, plain.filledPairs, reason: c['name']);
        if (r.created) {
          created++;
          expect(_values(r.document), _values(plain.document));
          final root = _values(
            r.document,
          ).keys.first.split('|')[1].split('/').first;
          expect(r.document.changes(root), _items);
        } else {
          final before = _documentsFrom(docs)[r.name]!;
          filled += _checkAgainstPlain(
            before,
            plain.document,
            r.document,
            reason: c['name'] as String,
            renamed: plain.derived.renamed,
          );
        }
      }
      expect(created + filled, greaterThan(0));
    });

    test('deriveFields writes release change marks, never review marks', () {
      // The fields that follow the revision history: written plain.
      final history = {
        for (final c in linkModel.classes.values)
          for (final f in c.fields)
            for (final ff in f.formFields)
              if (ff.derivedFrom?.kind == 'lookup' &&
                  ff.derivedFrom?.newest != null)
                ff.name,
      };
      expect(history, isNotEmpty);
      var marked = 0;
      for (final c
          in (_cases('derive_cases.json')['cases'] as List)
              .cast<Map<String, dynamic>>()) {
        final state = c['state'] as Map;
        final before = SpecDocument()..loadJson(state);
        if (SpecReviewAnnotations(before).list().isNotEmpty) continue;
        final plain = deriveFields(
          linkModel,
          SpecDocument()..loadJson(state),
          marked: false,
          at: c['at'] as String?,
        );
        final r = deriveFields(
          linkModel,
          SpecDocument()..loadJson(state),
          at: c['at'] as String?,
          changes: _context,
        );
        expect(
          SpecReviewAnnotations(
            r.document,
          ).list().every((a) => a.releaseChange),
          isTrue,
          reason: c['name'] as String,
        );
        marked += _checkAgainstPlain(
          before,
          plain.document,
          r.document,
          reason: c['name'] as String,
          renamed: plain.renamed,
          plainFields: history,
        );
      }
      expect(marked, greaterThan(0));
    });
  });

  group('the readable rendition merged back in a release', () {
    late ChangeMarksContext ctx;
    setUpAll(() {
      ctx = ChangeMarksContext(
        _corpus,
        SpecModel.fromJson(
          jsonDecode(File('$_corpus/change_marks.meta.json').readAsStringSync())
              as Map<String, dynamic>,
        ),
      );
    });

    test('an edit of the reading copy is written as release change marks', () {
      final original = ctx.load(changeMarksSbpFile);
      final options = SpecStripOptions.fromNames(drop: ['comments']);
      final strip = SpecDocumentStrip.strip(
        original,
        options,
        model: ctx.model,
      );
      final edited = strip.readable!.replaceFirst(
        'Sessions expire after 30 minutes',
        'Sessions expire after 15 minutes',
      );
      expect(edited, isNot(strip.readable));
      final r = SpecStripMerge.merge(
        original,
        edited,
        model: ctx.model,
        changes: _context,
      );
      expect(r.ok, isTrue, reason: r.report.join('\n'));
      final doc = r.document!;
      expect(
        doc.content('SBP/SCOPE'),
        'The release covers the export.\n\nSessions expire after '
        '{~~ 30 ~> 15 ~~}{@agent_spec_author $_at}{#CHI-ITEM-9} minutes of '
        'inactivity.',
      );
      expect(doc.changes('SBP/SCOPE'), _items);
      expect(doc.changes('SBP'), isNull);
    });

    test('the strip removes a release change mark with its tokens', () {
      final doc = ctx.load(changeMarksSbpFile, [
        {
          'op': 'content',
          'path': 'SBP/SCOPE',
          'value':
              'After {~~ 30 ~> 15 ~~}{@agent_spec_author $_at}{#CHI-ITEM-3} '
              'minutes.',
        },
      ]);
      String? stripped(SpecStripOptions o) => SpecDocumentStrip.strip(
        doc,
        o,
        model: ctx.model,
      ).document.content('SBP/SCOPE');
      // Dropping the comments accepts it, as any review mark.
      expect(
        stripped(SpecStripOptions.fromNames(drop: ['comments'])),
        'After 15 minutes.',
      );
      // Keeping them keeps it whole, its tokens with it.
      expect(
        stripped(SpecStripOptions.fromNames(drop: ['editorial'])),
        doc.content('SBP/SCOPE'),
      );
    });
  });

  group('the answer import in a release', () {
    test('an edit beside the answers is marked, the answers are plain', () {
      final model = SpecModel.fromJson(
        jsonDecode(File('$_corpus/release.meta.json').readAsStringSync())
            as Map<String, dynamic>,
      );
      final tree = buildSomMetaTree(model, rootType: 'D00SolutionBlueprint');
      final doc = releaseBlueprint()
        ..setContent(
          'SBP/SCOPE',
          'The release covers the export.\n\n'
              '> **❓ BQ-1 — Scope:** The import too?\n'
              '> - (a) yes\n'
              '> - (b) no\n'
              '>\n'
              '> **Answer:**',
        );
      final yaml = SpecDocumentYaml.encode(document: doc, tree: tree);
      final type = SpecRootDefinition(
        model: model,
        tree: tree,
        rootType: 'D00SolutionBlueprint',
        schema: DocSpecsSchema.fromYamlText(
          'title-format: "# <!--[SBP]--> Solution Blueprint"\n',
        ),
      );
      final rendition = type.render(type.decode(yaml));
      final edited = rendition
          .replaceFirst('> **Answer:**', '> **Answer:** (a)')
          .replaceFirst(
            'The release covers the export.',
            'The release covers the export and the import.',
          );
      final plan = AnswerImporter.forYaml(
        type,
        yaml,
        allowOtherEdits: true,
        changes: _context,
      ).plan(edited);
      expect(plan.refusals, isEmpty);
      final scope = plan.newDocument!.content('SBP/SCOPE')!;
      expect(
        scope,
        startsWith(
          'The release covers the {~~ export. ~> export and the import. ~~}'
          '{@agent_spec_author $_at}{#CHI-ITEM-9}',
        ),
      );
      expect(scope, contains('> **Answer:** (a)'));
      expect(plan.newDocument!.changes('SBP/SCOPE'), _items);

      // Only the answer: plain, no change ids.
      final answerOnly = AnswerImporter.forYaml(
        type,
        yaml,
        changes: _context,
      ).plan(rendition.replaceFirst('> **Answer:**', '> **Answer:** (b)'));
      expect(answerOnly.refusals, isEmpty);
      expect(
        answerOnly.newDocument!.content('SBP/SCOPE'),
        isNot(contains('{#')),
      );
      expect(answerOnly.newDocument!.changes('SBP/SCOPE'), isNull);
    });
  });

  group('the text level', () {
    test('an edit in another paragraph keeps a release change mark as '
        'written, with its own items', () {
      const mark =
          'The release covers the export{++ and the import ++}'
          '{@agent_spec_author $_at}{#CHI-ITEM-1}.';
      const current = '$mark\n\nSessions expire after 30 minutes.';
      final r = changeMarkText(
        current,
        'The release covers the export and the import.\n\n'
        'Sessions expire after 20 minutes.',
        changeItems: ['CHI-ITEM-3'],
        author: 'bob',
        changedAt: '2026-12-08T09:00+01:00',
      );
      expect(r.changed, isTrue);
      expect(r.exact, isTrue);
      expect(
        r.text,
        '$mark\n\nSessions expire after {~~ 30 ~> 20 ~~}'
        '{@bob 2026-12-08T09:00+01:00}{#CHI-ITEM-3} minutes.',
      );
    });

    test('an edit beside a mark on its line keeps that mark byte for byte, '
        'with its own items', () {
      const current =
          'The release covers the export{++ and the import ++}'
          '{#CHI-ITEM-1}. Sessions expire after 30 minutes.';
      final r = changeMarkText(
        current,
        'The release covers the export and the import. Sessions expire '
        'after 20 minutes.',
        changeItems: ['CHI-ITEM-3'],
      );
      expect(r.exact, isTrue);
      expect(
        r.text,
        'The release covers the export{++ and the import ++}{#CHI-ITEM-1}. '
        'Sessions expire after {~~ 30 ~> 20 ~~}{#CHI-ITEM-3} minutes.',
      );
      expect(
        releaseCleanText(r.text),
        releaseCleanText(current).replaceAll('30', '20'),
      );
      expect(
        applyInlineMarksText(r.text, accept: false),
        applyInlineMarksText(current, accept: false),
      );
    });

    test('an edit of a mark\'s own text on the line marks it again', () {
      const current =
          'The release covers the export{++ and the import ++}'
          '{#CHI-ITEM-1}. Sessions expire after 30 minutes.';
      final r = changeMarkText(
        current,
        'The release covers the export and the upload. Sessions expire '
        'after 30 minutes.',
        changeItems: ['CHI-ITEM-3'],
      );
      expect(r.exact, isTrue);
      expect(r.text, isNot(contains('{++ and the import ++}{#CHI-ITEM-1}')));
      expect(r.text, contains('CHI-ITEM-1'));
      expect(r.text, contains('CHI-ITEM-3'));
      expect(
        releaseCleanText(r.text),
        'The release covers the export and the upload. Sessions expire '
        'after 30 minutes.',
      );
    });

    test('accept all and reject all never decide a release change mark, '
        'remove all keeps its change', () {
      const v = 'After {~~ 30 ~> 15 ~~}{#CHI-ITEM-3} minutes{++ x ++}.';
      expect(decideAllMarksText(v, accept: true), contains('{#CHI-ITEM-3}'));
      expect(decideAllMarksText(v, accept: false), contains('{#CHI-ITEM-3}'));
      final d = SpecDocument()..setContent('A/content', v);
      SpecReviewAnnotations(d).removeAllAnnotations();
      expect(d.content('A/content'), 'After 15 minutes x.');
    });

    test('a review proposal written without a writer keeps the release '
        'change marks', () {
      final d = SpecDocument()
        ..setContent(
          'A/content',
          'After {~~ 30 ~> 15 ~~}{#CHI-ITEM-3} minutes of inactivity.',
        );
      final api = SpecReviewAnnotations(d);
      api.setMarked(
        path: 'A/content',
        text: 'After 15 minutes of user inactivity.',
        author: 'bob',
        at: _at,
      );
      expect(
        d.content('A/content'),
        'After {~~ 30 ~> 15 ~~}{#CHI-ITEM-3} minutes of {++ user ++}'
        '{@bob $_at} inactivity.',
      );
    });

    test('contentMediaType is an annotation keyword, a prose place a view '
        'tells', () {
      expect(
        SpecJsonSchemaChecker.annotationKeywords,
        contains('contentMediaType'),
      );
      final resolver = SpecSchemaResolver(
        bundled: {changeTodoSchemaId: jsonEncode(changeTodoSchema())},
      );
      final view = SpecSchemaView.of(
        resolver,
        resolver.lookupId(changeTodoSchemaId)!,
        changeTodoSchemaId,
      );
      expect(view.items!.child('description')!.isProse, isTrue);
      expect(view.items!.child('title')!.isProse, isFalse);
      expect(
        view.items!.child('details')!.child('rationale')!.contentMediaType,
        kSpecProseMediaType,
      );
    });
  });
}
