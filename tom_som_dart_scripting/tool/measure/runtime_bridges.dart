// ignore_for_file: avoid_print
/// The check API and the SOM runtime bridges, for the size and compile-time
/// measurement of README.md § The bridges (compare api_only.dart).
library;

import 'package:tom_d4rt/tom_d4rt.dart';
import 'package:tom_som_dart_scripting/tom_som_dart_scripting.dart';

void main() {
  final d4rt = D4rt()
    ..registerBridgedClass(checksApiBridgedClass(), checksApiLibrary);
  TomSomRuntimeBridge.register(d4rt);
  print('registered');
}
