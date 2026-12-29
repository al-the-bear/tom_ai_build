/// The Dart driver of the Tom AI Object Models' conformance suite: reads the
/// case tables (`cases/<concept>_cases.json`), validates them and runs every
/// case against the concept implementations of the Dart side.
library;

import 'src/runner.dart';

export 'src/case_table.dart';
export 'src/runner.dart';

/// The concept implementations of the Dart side, by concept. Empty until the
/// first concept has a reader (tom_aibuild_base, and `tom_todo_model` for
/// the todo cases); the cases of a concept missing here are reported skipped.
Map<String, ConceptImplementation> dartConceptImplementations() => const {};
