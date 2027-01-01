/// The POM journals on the Dart side, read and written through the Dart POM (tom_aibuild_base's `pom.dart`): the host
/// trail and the Q&A journal (append only: `formatHostTrailEntry` / `formatQaJournalEntry`), a curated memory file (a
/// section's body replaced with `withMemorySection`), a memory candidates file (a candidate merged in with
/// `withMemoryCandidates`), a review record (rewritten whole with `renderReviewRecord`) and the Q&A trail (a record
/// completed in place with `renderQaTrail`, the file's `$schema` line kept).
///
/// The POM's readers are strict: a line the grammar does not allow is refused (`parse`), an entry the generated class
/// refuses with the class's code at `/entries/<n>/...` (`/...` for a review record and a trail record). A file read and
/// written without an edit is its text (the round-trip cases).
library;

import 'package:tom_aibuild_base/pom.dart';
import 'package:tom_aiom_dart/tom_aiom_dart.dart';

import '../case_table.dart';
import '../runner.dart';

/// [read] through the POM: its refusal is the case's rejection.
T _pomRead<T>(T Function() read) {
  try {
    return read();
  } on PomReadException catch (e) {
    throw ConformanceRejection(e.code, e.pointer, e.message);
  } on AiomFormatException catch (e) {
    throw ConformanceRejection(e.code, e.path, e.message);
  }
}

/// A POM journal: [parse] reads a file's text into its JSON form, [edit] answers the text an edit gives (refusing an
/// edit the file does not take); the edited text is read again and must still read.
class JournalConcept implements ConceptImplementation {
  /// Creates the concept.
  const JournalConcept(this.parse, this.edit);

  /// The file's JSON form, or a [ConformanceRejection].
  final Object? Function(String text) parse;

  /// The text after [edit] (the file's [text], its JSON form [json]).
  final String Function(String text, Object? json, CaseEdit edit) edit;

  @override
  ConceptDocument read(String text) => _JournalDocument(this, text);
}

class _JournalDocument implements ConceptDocument {
  _JournalDocument(this.concept, this.text) : json = concept.parse(text);

  final JournalConcept concept;
  String text;
  Object? json;

  @override
  Object? toJson() => json;

  @override
  void applyEdit(CaseEdit edit) {
    final next = concept.edit(text, json, edit);
    json = concept.parse(next);
    text = next;
  }

  @override
  String write() => text;
}

Never _unsupported(CaseEdit edit, String takes) =>
    throw ConformanceRejection('editUnsupported', edit.path, '${edit.op} at ${edit.path}: $takes');

Map<String, Object?> _value(CaseEdit edit) => (edit.value as Map).cast<String, Object?>();

/// An append-only journal takes `append` at `/entries`.
void _appendOnly(CaseEdit edit) {
  if (edit.op != 'append' || edit.path != '/entries') _unsupported(edit, 'a journal is only appended to');
}

String _hostTrailEdit(String text, Object? json, CaseEdit edit) {
  _appendOnly(edit);
  return text + formatHostTrailEntry(HostTrailEntry.fromJson(_value(edit)));
}

// The POM appends a block followed by a blank line (`appendQaJournalEntries`).
String _qaJournalEdit(String text, Object? json, CaseEdit edit) {
  _appendOnly(edit);
  return '$text${formatQaJournalEntry(QaJournalEntry.fromJson(_value(edit)))}\n';
}

/// A curated memory file takes `set` of a section's body (`/sections/<n>/body`): replaced where it stands.
String _memoryCuratedEdit(String text, Object? json, CaseEdit edit) {
  final m = RegExp(r'^/sections/(\d+)/body$').firstMatch(edit.path);
  final sections = ((json as Map)['sections'] as List).cast<Map<Object?, Object?>>();
  final at = m == null ? -1 : int.parse(m.group(1)!);
  final heading = at >= 0 && at < sections.length ? sections[at]['heading'] : null;
  if (edit.op != 'set' || heading is! String) _unsupported(edit, "a section's body is set");
  return withMemorySection(text, heading, '${edit.value}');
}

/// A candidates file takes `append` at `/entries`: the candidate merged in, newest first, as its host adds it.
String _memoryCandidatesEdit(String text, Object? json, CaseEdit edit) {
  _appendOnly(edit);
  final c = _value(edit);
  return withMemoryCandidates(
    text,
    ['${c['text']}'],
    c['ts'] as String,
    c['host'] as String,
    session: c['session'] as String?,
    targetFile: c['targetFile'] as String?,
  );
}

YamlDocumentEdit _jsonEdit(CaseEdit edit) {
  if (edit.op != 'set' && edit.op != 'remove' && edit.op != 'append') _unsupported(edit, 'set, remove or append');
  return YamlDocumentEdit.at(edit.op, edit.path, edit.value);
}

Map<String, Object?> _edited(Object? json, CaseEdit edit) {
  try {
    return (editJsonValue(json, [_jsonEdit(edit)]) as Map).cast<String, Object?>();
  } on YamlDocumentEditException catch (e) {
    throw ConformanceRejection(e.code, e.pointer, e.message);
  }
}

/// A review record takes `set`, `remove` and `append` on its JSON form and is rewritten whole.
String _reviewRecordEdit(String text, Object? json, CaseEdit edit) => renderReviewRecord(_edited(json, edit));

/// A Q&A trail record is completed in place: rewritten whole in its key order, its `$schema` line kept.
String _qaTrailEdit(String text, Object? json, CaseEdit edit) {
  final first = text.split('\n').first.replaceFirst(RegExp(r'\r$'), '');
  return renderQaTrail(
    QaTrail.fromJson(_edited(json, edit)),
    schemaLine: first.startsWith('# yaml-language-server:') ? first : null,
  );
}

/// The POM journal concepts, by concept name.
final Map<String, ConceptImplementation> journalConcepts = {
  'host_trail': JournalConcept((t) => _pomRead(() => parseHostTrail(t)), _hostTrailEdit),
  'qa_journal': JournalConcept((t) => _pomRead(() => parseQaJournal(t)), _qaJournalEdit),
  'memory_curated': JournalConcept((t) => _pomRead(() => parseMemoryCurated(t)), _memoryCuratedEdit),
  'memory_candidates': JournalConcept((t) => _pomRead(() => parseMemoryCandidates(t)), _memoryCandidatesEdit),
  'review_record': JournalConcept((t) => _pomRead(() => parseReviewRecord(t)), _reviewRecordEdit),
  'qa_trail': JournalConcept((t) => _pomRead(() => parseQaTrail(t).toJson()), _qaTrailEdit),
};
