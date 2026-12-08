// The heading change ids of a release (`changes="CHI-ITEM-3,CHI-ITEM-7"` in a
// heading's key-value region, SOM §11.2) are accepted by the emitted DocSpecs
// schemas as `units` is: the schema tier reads the region's keys as headline
// fields and declares none of them, so a rendition carrying `changes` validates
// clean on all three tiers — beside `units` and alone.
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_specs_clitool/src/validate_spec_cli.dart';

void main() {
  test('a heading carrying changes, with and without units, validates clean '
      'on all three tiers', () async {
    final source = File(
      p.join(
        '..',
        'tom_som_dart_v0',
        'documents',
        'meridian_order_management.tomspecs.md',
      ),
    ).readAsStringSync();
    const withUnits = '### <!--[MSGKR] units="meridian_codespec_shared"-->';
    const alone = '##### <!--[FRE-REQU-LST]-->';
    expect(source, contains(withUnits));
    expect(source, contains(alone));
    final marked = source
        .replaceFirst(
          withUnits,
          '### <!--[MSGKR] units="meridian_codespec_shared" '
          'changes="CHI-ITEM-3,CHI-ITEM-7"-->',
        )
        .replaceFirst(
          alone,
          '##### <!--[FRE-REQU-LST] changes="1.4.1:CHI-ITEM-2"-->',
        );
    final dir = Directory.systemTemp.createTempSync('heading_changes_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File(p.join(dir.path, 'meridian.tomspecs.md'))
      ..writeAsStringSync(marked);

    final out = StringBuffer();
    final err = StringBuffer();
    final code = await runValidateSpec([file.path], out: out, err: err);
    expect(code, 0, reason: '$out$err');
    expect('$out', contains('all three tiers clean'));
  });
}
