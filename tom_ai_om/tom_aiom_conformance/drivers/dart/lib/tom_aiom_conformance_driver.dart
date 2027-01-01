/// The Dart driver of the Tom AI Object Models' conformance suite: reads the
/// case tables (`cases/<concept>_cases.json`), validates them and runs every
/// case against the concept implementations of the Dart side.
library;

import 'dart:io';

import 'package:path/path.dart' as p;

import 'src/concepts/corpus_walk.dart';
import 'src/concepts/fleet.dart';
import 'src/concepts/journals.dart';
import 'src/concepts/quest_tree.dart';
import 'src/concepts/records.dart';
import 'src/concepts/todo.dart';
import 'src/runner.dart';

export 'src/case_table.dart';
export 'src/concepts/corpus_walk.dart';
export 'src/concepts/quest_tree.dart';
export 'src/concepts/fleet.dart';
export 'src/concepts/journals.dart';
export 'src/concepts/pom_todo.dart';
export 'src/concepts/records.dart';
export 'src/concepts/todo.dart';
export 'src/runner.dart';

/// The concept implementations of the Dart side, by concept: the pilot
/// `fleet` on the generated model; the todo corpus walk and the todos
/// addressed across quests (`todo_quest_tree`) through the Dart POM; the POM records, running state and
/// journals (`recordConcepts`, `journalConcepts`) through the Dart POM
/// (tom_aibuild_base's `pom.dart`), the read-only record concepts on the
/// generated model; `todo` on the published `tom_todo_model` (the reference
/// of the todo cases), its reject codes from the generated todo schema of the
/// suite at [suiteRoot] (default: the suite above this driver's folder). The
/// cases of a concept missing here are reported skipped.
Map<String, ConceptImplementation> dartConceptImplementations([String? suiteRoot]) => {
  'fleet': const FleetConcept(),
  'todo_corpus_walk': const CorpusWalkConcept(),
  'todo_quest_tree': const QuestTreeConcept(),
  ...recordConcepts,
  ...journalConcepts,
  'todo': todoConceptFor(suiteRoot ?? p.normalize(p.join(Directory.current.path, '..', '..'))),
};
