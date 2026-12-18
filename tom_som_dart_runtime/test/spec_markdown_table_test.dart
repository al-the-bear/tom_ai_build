import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

void main() {
  group('specMarkdownTableRow', () {
    test('writes one space either side of each cell', () {
      expect(specMarkdownTableRow(['a', 'b']), '| a | b |');
    });

    test('writes an empty cell as a single space', () {
      expect(specMarkdownTableRow(['Id', '', 'Note']), '| Id | | Note |');
      expect(specMarkdownTableRow(['', '']), '| | |');
    });

    test('writes a delimiter row in the compact style', () {
      expect(specMarkdownTableRow(['---', '---']), '| --- | --- |');
    });
  });
}
