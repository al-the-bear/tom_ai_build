// ignore_for_file: avoid_print
/// The check API, the SOM runtime bridges and the typed v0 facade's bridges,
/// for the size and compile-time measurement of tom_som_dart_scripting's
/// README.md § The bridges (compare its tool/measure/).
library;

import 'package:tom_d4rt/tom_d4rt.dart';
import 'package:tom_som_dart_scripting/tom_som_dart_scripting.dart';
import 'package:tom_spec_engine/dartscript.b.dart';

void main() {
  final d4rt = D4rt()
    ..registerBridgedClass(checksApiBridgedClass(), checksApiLibrary);
  TomSomRuntimeBridge.register(d4rt);
  TomSomBridge.register(d4rt);
  print('registered');
}
