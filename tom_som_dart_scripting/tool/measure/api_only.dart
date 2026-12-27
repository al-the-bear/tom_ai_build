// ignore_for_file: avoid_print
/// The check API alone, for the size and compile-time measurement of
/// README.md § The bridges (compare runtime_bridges.dart).
library;

import 'package:tom_d4rt/tom_d4rt.dart';
import 'package:tom_som_dart_scripting/tom_som_dart_scripting.dart';

void main() {
  D4rt().registerBridgedClass(checksApiBridgedClass(), checksApiLibrary);
  print('registered');
}
