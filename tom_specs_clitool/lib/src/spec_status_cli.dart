/// `tomspecs :spec-status <spec-root>`: writes the specification status
/// matrix to `<spec-root>/quality/status.md` (`spec_status.dart`) and prints
/// its summary, the lines a commit message can carry.
///
/// Exit codes: `0` written (or printed), `2` a usage error.
library;

import 'dart:io';

import 'package:args/args.dart';
import 'package:path/path.dart' as p;

import 'spec_status.dart';

/// `:spec-status` `<spec-root> [--output] [--summary] [--dry-run]`.
ArgParser specStatusParser() => ArgParser()
  ..addOption(
    'output',
    help: 'The file to write; default <spec-root>/quality/status.md.',
    valueHelp: 'file',
  )
  ..addFlag(
    'summary',
    help:
        'Print only the summary, one line per phase (for a commit message); '
        'write nothing.',
    negatable: false,
  )
  ..addFlag(
    'dry-run',
    help: 'Print the matrix instead of writing it.',
    negatable: false,
  )
  ..addFlag(
    'help',
    abbr: 'h',
    help: 'Show usage information.',
    negatable: false,
  );

/// Runs `:spec-status` with [arguments]; writes to [out] and [err]
/// (stdout and stderr by default).
Future<int> runSpecStatus(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) async {
  final o = out ?? stdout;
  final e = err ?? stderr;
  final parser = specStatusParser();
  void usage() => e
    ..writeln('usage: tomspecs :spec-status <spec-root> [options]')
    ..writeln(
      'Writes the specification status matrix (the document quality '
      'sequence of every document, the gates of every phase), derived from '
      'the documents, the step folders and the gate reports.',
    )
    ..writeln(parser.usage);
  final ArgResults r;
  try {
    r = parser.parse(arguments);
  } on FormatException catch (x) {
    e.writeln('spec-status: ${x.message}');
    usage();
    return 2;
  }
  if (r.flag('help')) {
    usage();
    return 0;
  }
  if (r.rest.length != 1) {
    e.writeln('spec-status: give one spec root');
    usage();
    return 2;
  }
  final root = r.rest.single;
  if (!Directory(root).existsSync()) {
    e.writeln('spec-status: no such folder: $root');
    return 2;
  }
  if (specRootDocuments(root).isEmpty) {
    e.writeln(
      'spec-status: $root holds no *.tomspecs.yaml in documents/ '
      '(or in phase2_solution_blueprint/, phase3_detailed_specifications/)',
    );
    return 2;
  }
  final report = buildSpecStatus(root);
  if (r.flag('summary')) {
    for (final l in report.summaryLines()) {
      o.writeln(l);
    }
    return 0;
  }
  final markdown = report.toMarkdown();
  if (r.flag('dry-run')) {
    o.write(markdown);
    return 0;
  }
  final output = r.option('output') ?? p.join(root, 'quality', 'status.md');
  File(output)
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(markdown);
  o.writeln('written   $output');
  for (final l in report.summaryLines()) {
    o.writeln(l);
  }
  return 0;
}
