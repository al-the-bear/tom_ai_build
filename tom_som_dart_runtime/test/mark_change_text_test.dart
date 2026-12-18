// markChangeText against a value that is white space alone (SOM §11.9.3),
// and before leading punctuation.
//
// A line holding nothing but a mark is a whole line: rejecting an insertion
// there (or accepting a deletion) removes the line, spaces and all, so the
// white-space side comes back empty. Such a change is still one mark, its
// white space outside it, and it counts as exact: a value of white space alone
// reads as empty.
import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

void main() {
  group('markChangeText against a value of white space alone', () {
    final cases = <(String, String, String)>[
      (' ', ' each', ' {++ each ++}'),
      (' ', ' eachone ', ' {++ eachone ++} '),
      (' each ', ' ', ' {-- each --} '),
      ('\t', '\tb', '\t{++ b ++}'),
      ('', ' each', ' {++ each ++}'),
    ];
    for (final (oldValue, newValue, marked) in cases) {
      test('${_show(oldValue)} -> ${_show(newValue)}', () {
        final r = markChangeText(oldValue, newValue);
        expect(r.text, marked);
        expect(r.exact, isTrue);
        final accepted = applyInlineMarksText(r.text, accept: true);
        final rejected = applyInlineMarksText(r.text, accept: false);
        expect(_blankOr(accepted), _blankOr(newValue));
        expect(_blankOr(rejected), _blankOr(oldValue));
      });
    }

    test('a change inside a line keeps its exact round trip', () {
      final r = markChangeText('a ', 'a b ');
      expect(r.text, 'a {++ b ++} ');
      expect(r.exact, isTrue);
      expect(applyInlineMarksText(r.text, accept: true), 'a b ');
      expect(applyInlineMarksText(r.text, accept: false), 'a ');
    });
  });

  // An old text that starts with punctuation, words inserted in front of it:
  // marking whole words cannot round-trip (` only.` against `.`), so the
  // punctuation is split off and only the inserted words are marked. A line
  // break in neither text is never written: the value may be a stretch inside
  // a line (track changes mark the text after another author's mark).
  group('markChangeText before leading punctuation', () {
    final cases = <(String, String, String)>[
      ('. Next', ' only. Next', ' {++ only ++}. Next'),
      ('.\nA line.', ' only.\nA line.', ' {++ only ++}.\nA line.'),
      // Whole words round-trip here, so they stay the mark.
      ('x. Next', 'x only. Next', '{~~ x. ~> x only. ~~} Next'),
    ];
    for (final (oldValue, newValue, marked) in cases) {
      test('${_show(oldValue)} -> ${_show(newValue)}', () {
        final r = markChangeText(oldValue, newValue);
        expect(r.text, marked);
        expect(r.exact, isTrue);
        expect(applyInlineMarksText(r.text, accept: true), newValue);
        expect(applyInlineMarksText(r.text, accept: false), oldValue);
      });
    }

    // Closing punctuation as the tidy rules know it (`.,;:!?)]`): a space
    // before it goes when the mark in front is rejected.
    test('every punctuation-led change round-trips and adds no line', () {
      const leads = ['.', ',', ';', ':', '!', '?', ')', ']', '."', '.)'];
      const inserted = [' only', ' and more', 'x', ' (see)', ' — so'];
      const tails = ['', ' Next', ' Next.', '\nA line.', ' a b c.'];
      var count = 0;
      for (final lead in leads) {
        for (final ins in inserted) {
          for (final tail in tails) {
            final oldValue = '$lead$tail';
            for (final newValue in ['$ins$lead$tail', '$lead$ins$tail']) {
              final r = markChangeText(oldValue, newValue);
              final what = '${_show(oldValue)} -> ${_show(newValue)}';
              expect(r.exact, isTrue, reason: what);
              expect(
                applyInlineMarksText(r.text, accept: true),
                newValue,
                reason: what,
              );
              expect(
                applyInlineMarksText(r.text, accept: false),
                oldValue,
                reason: what,
              );
              expect(
                '\n'.allMatches(r.text).length,
                '\n'.allMatches(newValue).length,
                reason: '$what wrote ${_show(r.text)}',
              );
              count++;
            }
          }
        }
      }
      expect(count, 500);
    });
  });

  // A stretch of a line, the line's text around it given: its marks are
  // checked in the line, and it is never marked with whole-line marks (track
  // changes mark the reviewer's stretch after another author's mark).
  group('markChangeText for a stretch inside a line', () {
    const alice = '{++ on kiosks ++}{@alice 2026-12-17T10:00+01:00}';

    test('words typed after another author\'s mark, before `…`', () {
      final r = markChangeText('…', ' only…', before: 'Shown $alice');
      expect(r.exact, isTrue);
      expect(r.text, isNot(contains('\n')));
      final line = 'Shown $alice${r.text}';
      expect(applyInlineMarksText(line, accept: true), 'Shown on kiosks only…');
      expect(applyInlineMarksText(line, accept: false), 'Shown …');
    });

    test('a whole value keeps its whole-line marks', () {
      expect(markChangeText('…', ' only…').text, '{-- … --}\n {++ only… ++}');
    });

    // Lines as an edit leaves them: single spaces, none at a line's ends or
    // before closing punctuation, words not glued together. A stretch at the
    // start of a line (nothing before it) that gains white space in front is
    // left out: no mark inside a line can hold white space a line starts
    // with.
    test('every embedded stretch round-trips in its line and adds no line', () {
      const befores = ['X ', 'X', 'Shown $alice', 'A {-- gone --} b ', ''];
      const afters = ['', ' next.', '.', ' {++ more ++} end'];
      const olds = ['…', 'foo bar', '— so', '"quoted"', '. Next', 'x', ''];
      bool odd(String l) =>
          l.contains('  ') ||
          l != l.trim() ||
          RegExp(r' [.,;:!?)\]]').hasMatch(l) ||
          RegExp(r'(only|more)[A-Za-z"]|[A-Za-z"](only|and)').hasMatch(l);
      var count = 0;
      for (final before in befores) {
        for (final after in afters) {
          if (before.isEmpty && after.isEmpty) continue; // a whole line
          for (final oldValue in olds) {
            for (final newValue in {
              ' only$oldValue',
              'only $oldValue',
              '$oldValue only',
              '$oldValue and more',
              'only',
              ' and more$oldValue',
            }) {
              if (newValue == oldValue) continue;
              if (before.isEmpty && newValue.startsWith(' ')) continue;
              final oldLine = '$before$oldValue$after';
              final newLine = '$before$newValue$after';
              final plainOld = applyInlineMarksText(oldLine, accept: false);
              final plainNew = applyInlineMarksText(newLine, accept: true);
              if ([oldLine, newLine, plainOld, plainNew].any(odd)) continue;
              final r = markChangeText(
                oldValue,
                newValue,
                before: before,
                after: after,
              );
              final what =
                  '${_show(before)} + ${_show(oldValue)} -> '
                  '${_show(newValue)} + ${_show(after)}: ${_show(r.text)}';
              expect(r.exact, isTrue, reason: what);
              expect(r.text, isNot(contains('\n')), reason: what);
              final line = '$before${r.text}$after';
              expect(
                applyInlineMarksText(line, accept: true),
                plainNew,
                reason: what,
              );
              expect(
                applyInlineMarksText(line, accept: false),
                plainOld,
                reason: what,
              );
              count++;
            }
          }
        }
      }
      expect(count, 438);
    });
  });
}

/// White space alone reads as empty; any other value as written.
String _blankOr(String v) => v.trim().isEmpty ? '' : v;

String _show(String v) =>
    "'${v.replaceAll('\t', r'\t').replaceAll('\n', r'\n')}'";
