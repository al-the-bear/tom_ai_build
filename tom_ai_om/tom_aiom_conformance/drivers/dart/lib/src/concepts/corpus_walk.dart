/// The `todo_corpus_walk` concept: the walk of the todo corpus below a Tom
/// root, through the Dart POM (`Pom.corpusFiles`, tom_aibuild_base's one
/// definition of the walk).
///
/// A fixture describes a tree as JSON, `{"files": {"<path>": "<text>"}}`:
/// each root-relative path with its text, `{root}` in a text standing for
/// the tree's root (a linked worktree's `.git` file names it). **read** builds the tree in a
/// temporary folder, walks it and reads as `{"files": [...]}`, the walked
/// files relative to the root, sorted. A fixture that is no JSON is
/// rejected `parse`; one that is no object with a `files` object
/// `typeMismatch`, both at `""`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tom_aibuild_base/pom.dart';

import '../case_table.dart';
import '../runner.dart';

/// The corpus walk through the Dart POM.
class CorpusWalkConcept implements ConceptImplementation {
  /// The concept.
  const CorpusWalkConcept();

  @override
  ConceptDocument read(String text) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException catch (e) {
      throw ConformanceRejection('parse', '', e.message);
    }
    final files = json is Map ? json['files'] : null;
    if (files is! Map || files.entries.any((e) => e.key is! String || e.value is! String)) {
      throw ConformanceRejection('typeMismatch', '', 'a tree is {"files": {"<path>": "<text>"}}');
    }
    final dir = Directory.systemTemp.createTempSync('aiomc_corpus_walk_');
    try {
      final root = dir.resolveSymbolicLinksSync();
      for (final MapEntry(:key, :value) in files.entries) {
        File(p.joinAll([root, ...(key as String).split('/')]))
          ..parent.createSync(recursive: true)
          ..writeAsStringSync((value as String).replaceAll('{root}', root));
      }
      return _WalkDocument(Pom(aiFolder: p.join(root, '_ai'), root: root).corpusFiles());
    } finally {
      dir.deleteSync(recursive: true);
    }
  }
}

class _WalkDocument implements ConceptDocument {
  _WalkDocument(this.files);

  final List<String> files;

  @override
  Object? toJson() => {'files': files};

  @override
  void applyEdit(CaseEdit edit) => throw ConformanceRejection('editUnsupported', edit.path, 'a walk is read only');

  @override
  String write() => '${const JsonEncoder.withIndent('  ').convert(toJson())}\n';
}
