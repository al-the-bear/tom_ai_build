import 'package:test/test.dart';
import 'package:tom_specs_clitool/src/yaml_layout_merge.dart';

void main() {
  group('mergeYamlLayout', () {
    test('an unchanged value keeps its style and its key order', () {
      const original = 'a:\n  ref: X\n  b: |2-\n    one\n  c: two\n';
      const encoded = 'a:\n  c: two\n  b: one\n  ref: |2-\n    X\n';
      expect(mergeYamlLayout(original, encoded, encoded), original);
    });

    test('a changed value takes the encoding, the rest stays', () {
      const original = 'a:\n  ref: X\n  c: two\n';
      const before = 'a:\n  c: two\n  ref: |2-\n    X\n';
      const encoded = 'a:\n  c: |2-\n    {++ three ++}\n  ref: |2-\n    X\n';
      expect(
        mergeYamlLayout(original, encoded, before),
        'a:\n  ref: X\n  c: |2-\n    {++ three ++}\n',
      );
    });

    test('a new key goes after its predecessor in the encoding', () {
      const original = 'a:\n  ref: X\n  c: two\n';
      const before = 'a:\n  c: two\n  ref: X\n';
      const encoded = 'a:\n  c: two\n  d: new\n  ref: X\n';
      expect(
        mergeYamlLayout(original, encoded, before),
        'a:\n  ref: X\n  c: two\n  d: new\n',
      );
    });

    test('a key the change removed is dropped', () {
      const original = 'a:\n  ref: X\n  c: two\n';
      const before = 'a:\n  c: two\n  ref: X\n';
      const encoded = 'a:\n  ref: X\n';
      expect(mergeYamlLayout(original, encoded, before), 'a:\n  ref: X\n');
    });

    test('a key the encoder never writes (an empty list header) stays', () {
      const original = 'a:\n  items:\n  c: two\n';
      const before = 'a:\n  c: two\n';
      const encoded = 'a:\n  c: |2-\n    {++ three ++}\n';
      expect(
        mergeYamlLayout(original, encoded, before),
        'a:\n  items:\n  c: |2-\n    {++ three ++}\n',
      );
      // Without the encoding before the change it cannot tell, and drops it.
      expect(
        mergeYamlLayout(original, encoded),
        'a:\n  c: |2-\n    {++ three ++}\n',
      );
    });

    test('a mapping the change reordered follows the encoding', () {
      const original = 'l:\n  x-2: b\n  x-1: a\n';
      const before = 'l:\n  x-1: a\n  x-2: b\n';
      const encoded = 'l:\n  x-2: b\n  x-1: a\n';
      expect(mergeYamlLayout(original, encoded, before), encoded);
    });

    test('comments stay with the entry they precede', () {
      const original = '# head\na:\n  # note\n  ref: X\n  c: two\n';
      const encoded = 'a:\n  c: three\n  ref: X\n';
      expect(
        mergeYamlLayout(original, encoded, 'a:\n  c: two\n  ref: X\n'),
        '# head\na:\n  # note\n  ref: X\n  c: three\n',
      );
    });

    test('a text that is no block mapping is the encoding', () {
      expect(mergeYamlLayout('- a\n', 'b: 1\n'), 'b: 1\n');
    });
  });
}
