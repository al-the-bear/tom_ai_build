// ignore_for_file: avoid_print
/// Regenerate tom_som_dart_scripting's D4rt bridges of the SOM runtime from its
/// `buildkit.yaml` `d4rtgen:` block, and stamp the surface they were generated
/// from (`tool/som_surface.stamp.json`).
///
/// Run whenever the public surface of tom_som_dart_runtime changes (the
/// package's freshness test says so). See its README § The bridges.
///
/// Run from this generator package:
///   cd tool/bridge_generator && dart run bin/regenerate_bridges.dart
library;

import 'dart:io';

import 'package:tom_d4rt_generator/tom_d4rt_generator.dart';

import '../../bridge_verification.dart';
import '../../som_surface.dart';

Future<void> main() async {
  // The release package two levels up is the project the bridges belong to.
  final projectPath = Directory.current.parent.parent.absolute.path;
  final configPath = '$projectPath/buildkit.yaml';

  print('Regenerating SOM bridges for: $projectPath');
  print('Config: $configPath');
  print('');

  // The generator skips an output whose content is unchanged, so the previous
  // run's bridges are removed first: every output must be written again.
  final cleared = clearBridgeOutputs(projectPath);
  print('Cleared ${cleared.length} bridge output(s) before generating.');

  // Captured before generation so `bridgeRegenerationFailure` can tell a file
  // this run wrote from one left over from the last.
  final startedAt = DateTime.now();
  final stopwatch = Stopwatch()..start();

  final result = await generateBridges(
    configPath: configPath,
    projectPath: projectPath,
  );

  stopwatch.stop();

  print('');
  print('=== Generation Complete ===');
  print('Total classes: ${result.totalClasses}');
  print('Total modules: ${result.totalModules}');
  print('Output files: ${result.outputFiles.length}');
  for (final f in result.outputFiles) {
    print('  - $f');
  }
  if (result.errors.isNotEmpty) {
    print('Errors:');
    for (final e in result.errors) {
      print('  ERROR: $e');
    }
  }
  print('Time: ${stopwatch.elapsed}');

  // `result.isSuccess` alone is not enough — see `bridge_verification.dart`.
  // A run that resolves cleanly, emits nothing and reports no error would
  // otherwise print `Success: true` and go on to stamp bridges that were
  // never regenerated.
  final failure = bridgeRegenerationFailure(
    totalClasses: result.totalClasses,
    outputFiles: result.outputFiles,
    errors: result.errors,
    startedAt: startedAt,
  );
  if (failure != null) {
    print('Success: false');
    print('');
    print('BRIDGE REGENERATION FAILED — $failure');
    print('');
    print('No stamp was written, so the freshness gate still holds.');
    exitCode = 1;
    return;
  }
  print('Success: true');

  // Record the SOM surface these bridges were generated from. This is what
  // makes the staleness guard possible at all: `som_bridge_freshness_test.dart`
  // recomputes the fingerprint and fails when it no longer matches, which is
  // precisely the case "SOM moved, the bridges did not". Written only on
  // success — stamping a failed run would certify bridges that were never
  // produced.
  final mismatch = somSurfaceModuleMismatch(packageRoot: projectPath);
  if (mismatch != null) {
    print('ERROR: cannot stamp the SOM surface — $mismatch');
    exitCode = 1;
    return;
  }

  final surface = computeSomSurface(packageRoot: projectPath);
  writeSomSurfaceStamp(surface, packageRoot: projectPath);
  print('');
  print('SOM surface stamped in $somSurfaceStampPath');
  print('  fingerprint: ${surface.fingerprint}');
  for (final entry in surface.declarationCounts.entries) {
    print('  ${entry.key}: ${entry.value} top-level declarations');
  }
}
