/// The `tomspecs` binary (`bin/tomspecs.dart`): the TSB-7 command table, the
/// help and the version, several commands per call stopping at the first
/// failure with its own exit code (TSB-5), usage errors, and how a command's
/// options and positionals reach the tool it replaces.
@TestOn('vm')
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_specs_clitool/src/spec_release_cli.dart'
    show specDepCheckParser;
import 'package:tom_specs_clitool/src/version.versioner.dart';

import '../bin/tomspecs.dart';

/// The command names of the TSB-7 table
/// (`decisions/tsimp1a_clitool_on_tom_build_base.md`), in its order, with the
/// commands added since in their place: `spec-impact-walk` (the change mode's
/// impact walk) after `spec-validate`, `spec-readable` (the readable
/// rendition and its merge back) after `spec-render`, `spec-mark-secondary`
/// (the marker tool) after `spec-accept-marks`, the text references
/// `spec-text-references`, the operation registry `spec-operations`, the
/// data model `spec-data-model`, the message keys `spec-message-keys`, the
/// registry entries nothing reaches `spec-usage`, the inventory
/// `spec-inventory`, the scripted checks `spec-check` and
/// `spec-fill-frem` (FREM from git) after `spec-coverage`, and the document-set commands
/// `spec-sync-report` … `spec-prm-migrate` after `spec-fill-frem` (with
/// `spec-normalize`, the one-time pass, after `spec-derive-fields`, and
/// `spec-lint`, the values' lint, after it), the status
/// matrix `spec-status` after them, the release folder's creation
/// `spec-release-create`, the round end `spec-round-end` and the section
/// history `spec-section-history`, the semantic diff `spec-diff` and the
/// impact set `spec-impact-set`, the release report `spec-release-report` and
/// the change set `spec-change-set`, the merge `spec-merge`, the take-in
/// `spec-take-in` and the replay `spec-replay` after it, the cross-product
/// check `spec-sync-check`, the dependency double check `spec-dep-check`
/// and the dependency update `spec-dep-update` with the candidates sync
/// `spec-candidates-sync`,
/// the consolidation `spec-consolidate` and the agreed-version writer
/// `spec-sync-agree`, then
/// the link commands `md-links` and `md-relink` (a document set's renditions and
/// their copies), and the gate `gate-extension-bundles` (the extension's
/// bundled copies of ai_build) after `gate-release-drift`.
const _tsb7 = [
  'spec-validate',
  'spec-impact-walk',
  'spec-render',
  'spec-readable',
  'spec-import-answers',
  'spec-accept-marks',
  'spec-mark-secondary',
  'spec-required-fields',
  'spec-question-register',
  'spec-feature-register',
  'spec-blueprint-coverage',
  'spec-idea-coverage',
  'spec-authorization',
  'spec-coverage',
  'spec-text-references',
  'spec-operations',
  'spec-data-model',
  'spec-message-keys',
  'spec-usage',
  'spec-inventory',
  'spec-check',
  'spec-fill-frem',
  'spec-sync-report',
  'spec-backfill',
  'spec-prefill',
  'spec-derive-fields',
  'spec-normalize',
  'spec-lint',
  'spec-rename-id',
  'spec-prm-migrate',
  'spec-status',
  'spec-release-create',
  'spec-round-end',
  'spec-section-history',
  'spec-diff',
  'spec-impact-set',
  'spec-release-report',
  'spec-change-set',
  'spec-merge',
  'spec-take-in',
  'spec-replay',
  'spec-sync-check',
  'spec-dep-check',
  'spec-dep-update',
  'spec-candidates-sync',
  'spec-consolidate',
  'spec-derivation-check',
  'spec-red-green',
  'spec-suite-check',
  'spec-regression',
  'spec-root-migrate',
  'spec-merge-driver',
  'spec-release-view',
  'spec-release-notes',
  'spec-trace',
  'spec-major-baseline',
  'spec-sync-agree',
  'md-links',
  'md-relink',
  'spec-answers',
  'codespecs-validate',
  'codespecs-areas',
  'ir-from-codespecs',
  'ir-map',
  'ir-emit',
  'ir-export',
  'som-generate',
  'som-parity',
  'model-outline',
  'model-json',
  'model-spec-ops',
  'model-stamp-order',
  'schema-docspecs',
  'schema-docspecs-yaml',
  'app-registry-tests',
  'editor-summaries',
  'editor-build',
  'gate-format',
  'gate-api-signatures',
  'gate-dartdoc',
  'gate-doc-coverage',
  'gate-oe-citations',
  'gate-section-citations',
  'gate-todo-citations',
  'gate-release-closure',
  'gate-release-drift',
  'gate-extension-bundles',
  'gate-shipped-paths',
  'gate-spec-tree-duplication',
];

Future<(int, String, String)> _run(
  List<String> args, {
  Map<String, Future<int> Function(List<String>)>? overrides,
}) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final code = await runTomspecs(
    args,
    out: out,
    err: err,
    runOverrides: overrides,
  );
  return (code, '$out', '$err');
}

void main() {
  test('TS1: the commands are the TSB-7 table, in its order', () {
    expect([for (final c in tomspecsCommands) c.name], _tsb7);
    expect([for (final c in tomspecsTool.commands) c.name], _tsb7);
  });

  test('TS2: --help lists every command', () async {
    final (code, out, _) = await _run(['--help']);
    expect(code, 0);
    for (final name in _tsb7) {
      expect(out, contains(':$name'), reason: name);
    }
  });

  test('TS3: --version prints the versioner stamp', () async {
    final (code, out, _) = await _run(['--version']);
    expect(code, 0);
    expect(
      out,
      startsWith('tomspecs ${TomSpecsClitoolVersionInfo.versionMedium}'),
    );
    expect(TomSpecsClitoolVersionInfo.version, isNotEmpty);
  });

  test('TS4: a command\'s help shows its options', () async {
    final (code, out, _) = await _run([':ir-export', '--help']);
    expect(code, 0);
    expect(out, contains('--format'));
    expect(out, contains('One of: json'));
    expect(out, isNot(contains('--mapper')));
  });

  test('TS8: :gate-dartdoc refuses a package folder that is not there '
      'as bad usage', () async {
    final (code, _, _) = await _run([
      ':gate-dartdoc',
      '--package',
      'no/such/package',
    ]);
    expect(code, 2);
  });

  group('TS5: several commands in one call (TSB-5)', () {
    test(
      'a real failing command stops the run with its own exit code',
      () async {
        final ran = <String>[];
        final missing = p.join(
          Directory.current.path,
          'no_such_format_set.yaml',
        );
        final (code, _, _) = await _run(
          [':gate-format', '--manifest', missing, ':gate-section-citations'],
          overrides: {
            'gate-section-citations': (a) async {
              ran.add('gate-section-citations');
              return 0;
            },
          },
        );
        expect(code, 2); // gate-format: manifest not found
        expect(ran, isEmpty);
      },
    );

    for (final failing in [1, 2, 3]) {
      test(
        'exit $failing: the commands before run, the ones after do not',
        () async {
          final ran = <String>[];
          Future<int> Function(List<String>) record(String name, int code) =>
              (a) async {
                ran.add(name);
                return code;
              };
          final (code, _, _) = await _run(
            [':gate-format', ':spec-render', 'doc.yaml', ':gate-release-drift'],
            overrides: {
              'gate-format': record('gate-format', 0),
              'spec-render': record('spec-render', failing),
              'gate-release-drift': record('gate-release-drift', 0),
            },
          );
          expect(code, failing);
          expect(ran, ['gate-format', 'spec-render']);
        },
      );
    }

    test('all clean: every command runs, exit 0', () async {
      final ran = <String>[];
      final (code, _, _) = await _run(
        [':gate-format', ':gate-release-drift'],
        overrides: {
          for (final n in ['gate-format', 'gate-release-drift'])
            n: (a) async {
              ran.add(n);
              return 0;
            },
        },
      );
      expect(code, 0);
      expect(ran, ['gate-format', 'gate-release-drift']);
    });
  });

  group('TS6: usage errors exit 2 on stderr and run nothing', () {
    test('an option the command does not declare', () async {
      final ran = <String>[];
      final (code, out, err) = await _run(
        [':ir-export', '--mapper', 'dart-tom'],
        overrides: {
          'ir-export': (a) async {
            ran.add('ir-export');
            return 0;
          },
        },
      );
      expect(code, 2);
      expect(err, contains('`:ir-export` has no option `--mapper`'));
      expect(out, isEmpty);
      expect(ran, isEmpty);
    });

    test('a value outside the allowed ones, an unknown command', () async {
      final (bad, _, badErr) = await _run([':ir-export', '--format', 'yaml']);
      expect(bad, 2);
      expect(badErr, contains('takes one of json'));
      final (unknown, _, unknownErr) = await _run([':no-such-command']);
      expect(unknown, 2);
      expect(unknownErr, contains('Unknown command'));
    });
  });

  group('TS7: the arguments a command hands its tool', () {
    Future<List<String>> argumentsOf(List<String> args) async {
      List<String>? seen;
      final name = args.first.substring(1);
      final (code, _, err) = await _run(
        args,
        overrides: {
          name: (a) async {
            seen = a;
            return 0;
          },
        },
      );
      expect(code, 0, reason: err);
      return seen!;
    }

    test(':ir-* commands: the IR operation first, then the options and positionals', () async {
      expect(
        await argumentsOf([
          ':ir-export',
          '--format',
          'json',
          '--ir',
          'i',
          '--out',
          'o',
        ]),
        ['export', '--out', 'o', '--ir', 'i', '--format', 'json'],
      );
    });

    test(
      ':spec-* checks: --spec-root before the check, its options after',
      () async {
        expect(
          await argumentsOf([
            ':spec-coverage',
            '--tsv',
            't.tsv',
            '--spec-root',
            'r',
            'sample.yaml',
            'doc.yaml',
          ]),
          [
            '--spec-root',
            'r',
            'coverage',
            '--tsv',
            't.tsv',
            'sample.yaml',
            'doc.yaml',
          ],
        );
        expect(
          await argumentsOf([
            ':spec-import-answers',
            '--dry-run',
            'd.yaml',
            'd.md',
          ]),
          ['import-answers', '--dry-run', 'd.yaml', 'd.md'],
        );
        expect(
          await argumentsOf([
            ':spec-import-answers',
            '--section',
            'ACRITL',
            'd.yaml',
            'd.md',
          ]),
          ['import-answers', '--section', 'ACRITL', 'd.yaml', 'd.md'],
        );
      },
    );

    test(':spec-readable: -drop:<names> and its kin reach the check as '
        'options, one kind joined across switches', () async {
      expect(
        readableSwitches([
          ':spec-readable',
          'd.tomspecs.yaml',
          '-drop:trace',
          '-drop:comments',
          '-unmark:provenance',
          '--heading-divs',
        ]),
        [
          ':spec-readable',
          'd.tomspecs.yaml',
          '--drop=trace,comments',
          '--unmark=provenance',
          '--heading-divs',
        ],
      );
      final args = await argumentsOf([
        ':spec-readable',
        'd.tomspecs.yaml',
        'd.readable.md',
        '-drop:all',
        '--heading-divs',
      ]);
      expect(args, contains('d.tomspecs.yaml'));
      expect(args, contains('d.readable.md'));
      expect(args.join(' '), contains('all'));
      expect(args, contains('--heading-divs'));
    });

    test(':spec-dep-check takes --name=value as --name value, every '
        'option reaching the check', () async {
      final spaced = await argumentsOf([
        ':spec-dep-check',
        '--prm',
        'r/p.prm.tomspecs.yaml',
        '--quests-root',
        '/root/_ai/quests',
        '--blueprint',
        'documents/p.sbp.tomspecs.yaml',
        '--gate',
        'GR',
        '--json',
      ]);
      final joined = await argumentsOf([
        ':spec-dep-check',
        '--prm=r/p.prm.tomspecs.yaml',
        '--quests-root=/root/_ai/quests',
        '--blueprint=documents/p.sbp.tomspecs.yaml',
        '--gate=GR',
        '--json',
      ]);
      expect(joined, spaced);
      final parsed = specDepCheckParser().parse(joined);
      expect(parsed.option('quests-root'), '/root/_ai/quests');
      expect(parsed.option('prm'), 'r/p.prm.tomspecs.yaml');
      expect(parsed.option('gate'), 'GR');
    });

    test('a flag, a repeated option, and a value equal to the tool default '
        'left to the tool', () async {
      final args = await argumentsOf([
        ':codespecs-validate',
        '--shared',
        's',
        '--json',
      ]);
      expect(args, containsAllInOrder(['--shared', 's', '--json']));
      expect(args.where((a) => a.startsWith('--no-')), isEmpty);
    });
  });
}
