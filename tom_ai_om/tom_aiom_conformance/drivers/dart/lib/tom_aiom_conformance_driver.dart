/// The Dart driver of the Tom AI Object Models' conformance suite: reads the
/// case tables (`cases/<concept>_cases.json`), validates them and runs every
/// case against the concept implementations of the Dart side.
library;

import 'src/concepts/fleet.dart';
import 'src/runner.dart';

export 'src/case_table.dart';
export 'src/concepts/fleet.dart';
export 'src/runner.dart';

/// The concept implementations of the Dart side, by concept: the pilot
/// `fleet` on the generated model; the others come with tom_aibuild_base's
/// readers (and `tom_todo_model` for the todo cases). The cases of a concept
/// missing here are reported skipped.
Map<String, ConceptImplementation> dartConceptImplementations() => const {'fleet': FleetConcept()};
