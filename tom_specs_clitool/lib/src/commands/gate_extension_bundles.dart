import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:path/path.dart' as p;
import 'package:tom_specs_clitool/tom_specs_clitool.dart';

/// Reports which of the VS Code extension's bundled copies of ai_build are
/// behind ai_build's HEAD, and the command that repacks each.
///
///   tomspecs :gate-extension-bundles
///
/// Run by hand after an ai_build change. Exits 0 when every copy is fresh,
/// 1 when one is stale, unmeasured or missing, 2 on a usage error.
Future<int> runCheckExtensionBundles(List<String> arguments) async {
  try {
    return _main(arguments);
  } on ToolExit catch (e) {
    return e.code;
  }
}

/// The options of `tomspecs :gate-extension-bundles`.
ArgParser checkExtensionBundlesParser() => ArgParser()
  ..addOption(
    'ai-build',
    help:
        'The ai_build checkout (a git repository). Default: the folder above '
        'this package.',
  )
  ..addOption(
    'extension',
    help:
        'The extension folder. Default: <ai-build>/../vscode/'
        'tom_vscode_extension.',
  )
  ..addFlag('json', help: 'Print the report as JSON.', negatable: false)
  ..addFlag(
    'verbose',
    abbr: 'v',
    help: 'List every changed file rather than the first five.',
    negatable: false,
  )
  ..addFlag(
    'help',
    abbr: 'h',
    help: 'Show usage information.',
    negatable: false,
  );

int _main(List<String> arguments) {
  final parser = checkExtensionBundlesParser();
  final ArgResults results;
  try {
    results = parser.parse(arguments);
  } on FormatException catch (e) {
    stderr.writeln('Error: ${e.message}');
    stdout.writeln(parser.usage);
    return 2;
  }
  if (results.flag('help')) {
    stdout
      ..writeln('Usage: tomspecs :gate-extension-bundles [options]')
      ..writeln(
        'Compares what the VS Code extension bundles (the SOM TypeScript '
        'packages, the CodeSpecs resources, the tomspecs binary) with '
        "ai_build's HEAD and names what needs a repack.",
      )
      ..writeln(parser.usage);
    return 0;
  }
  final aiBuild = p.normalize(
    results.option('ai-build') ?? p.join(clitoolPackageRoot(), '..'),
  );
  final extension = p.normalize(
    results.option('extension') ??
        p.join(aiBuild, '..', 'vscode', 'tom_vscode_extension'),
  );
  if (!Directory(extension).existsSync()) {
    stderr.writeln('extension-bundles: no extension at $extension');
    return 2;
  }
  final ExtensionBundlesReport report;
  try {
    report = computeExtensionBundles(aiBuild: aiBuild, extension: extension);
  } on StateError catch (e) {
    stderr.writeln('extension-bundles: ${e.message}');
    return 2;
  }
  if (results.flag('json')) {
    stdout.writeln(const JsonEncoder.withIndent('  ').convert(report));
    return report.isClean ? 0 : 1;
  }
  stdout.writeln(
    'extension-bundles: ${report.bundles.length} copies against ai_build '
    '${report.aiBuildHead.substring(0, 8)}',
  );
  renderExtensionBundles(
    report,
    fileLimit: results.flag('verbose') ? 1 << 30 : 5,
  ).forEach(stdout.writeln);
  if (report.isClean) {
    stdout.writeln('extension-bundles: every copy is built from HEAD');
    return 0;
  }
  stderr
    ..writeln('')
    ..writeln(
      'extension-bundles: ${report.due.length} copies need a repack; '
      'run in $extension:',
    );
  for (final c in report.repackCommands) {
    stderr.writeln('  $c');
  }
  return 1;
}
