// The schema comparison: every pair of schema_comparison.yaml passes (same
// verdicts on the snapshot and the guard files, every structural difference
// allowed with a reason), and the comparison's own parts.
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_aiom_schema_comparison/tom_aiom_schema_comparison.dart';

final _here = Directory.current.path;
final _schemas = p.normalize(p.join(_here, '..', '..', 'schemas'));
final _fixtures = p.normalize(p.join(_here, '..', 'fixtures'));

void main() {
  group('the pairs', () {
    final tomRoot = findTomRoot(_here);
    final pairs = parsePairs(File(p.join(_here, 'schema_comparison.yaml')).readAsStringSync());
    for (final pair in pairs) {
      test('AIOMSCMP-PAIR: ${pair.generated} against ${pair.handKept}', () {
        if (tomRoot == null) {
          markTestSkipped('no Tom root: the hand-kept schemas are read from it');
          return;
        }
        final report = comparePair(pair, schemasRoot: _schemas, tomRoot: tomRoot, fixturesRoot: _fixtures);
        // The report: what was checked and every difference, allowed or not.
        print(
          '${pair.generated}: ${report.files.length} file(s), ${report.differences.length} structural difference(s)',
        );
        for (final u in report.unparsed) {
          print('  does not parse (refused alike): $u');
        }
        for (final d in report.differences) {
          print('  $d');
        }
        expect(report.files, isNotEmpty);
        expect(report.verdictMismatches, isEmpty, reason: report.verdictMismatches.join('\n'));
        expect(report.unallowed.map((d) => '$d'), isEmpty, reason: 'allow each with a reason, or fix the definition');
        expect(
          report.staleAllowed.map((a) => '${a.path} ${a.keyword}'),
          isEmpty,
          reason: 'remove the allow-list entries that match nothing',
        );
        expect(
          report.staleEverywhere.map((a) => a.keyword),
          isEmpty,
          reason: 'remove the allowedEverywhere entries that match nothing',
        );
      });
    }
  });
}
