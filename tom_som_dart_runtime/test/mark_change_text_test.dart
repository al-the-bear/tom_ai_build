// markChangeText against a value that is white space alone (SOM §11.9.3).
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
}

/// White space alone reads as empty; any other value as written.
String _blankOr(String v) => v.trim().isEmpty ? '' : v;

String _show(String v) =>
    "'${v.replaceAll('\t', r'\t').replaceAll('\n', r'\n')}'";
