/// The record concepts on the Dart side. The POM's records and running state are read and edited through the Dart
/// POM (tom_aibuild_base's `pom.dart`), as `test/pom/pom_records_conformance_test.dart` does there:
///
/// - the document records (quest record, process definition and flow facet, roles and role types, aspects, package
///   types, workspace aspects, the quest configuration layers, release-todo runs, partner placements): read with
///   `readRecordText`, edited in place with `editYamlDocument` (`@WriteDiscipline(documentEdit)`);
/// - the two Markdown headers (a quest document's DocSpec line and title, a quest's short description): read with
///   `parseDocumentHeader` / `parseShortDescription`, edited with `editDocumentHeader` / `editShortDescription`;
/// - the running state in YAML (queue entries, settings and inbox, chat variables and their run sets, the panels,
///   the timed requests): the JSON form changed with `editJsonValue`, merged into the text with `mergeYamlDocument`;
/// - the running state in JSON (a session, the window state) and the Needs-attention files: rewritten with
///   `renderRunningState(..., RunningStateFormat.json)`, the attention files in their class's key order.
///
/// A document read and written without an edit is its text, byte for byte (the round-trip cases). The other record
/// concepts (the lease table, the legacy process state, the WSOM, the FOM's build artefacts, buildkit's files) are read
/// with their generated classes; they have no edit cases.
library;

import 'package:tom_aibuild_base/pom.dart' hide plainYaml;
import 'package:tom_aiom_dart/tom_aiom_dart.dart';
import 'package:yaml/yaml.dart';

import '../case_table.dart';
import '../runner.dart';
// The driver's own YAML-to-JSON reading for the read-only concepts (the POM's keeps other scalar forms).
import 'fleet.dart' show plainYaml;

/// Reads a record's JSON form into its generated class and checks it: the record's JSON form (as the class writes
/// it) and the problems it has.
typedef RecordReader = ({Object? json, List<AiomIssue> issues}) Function(Map<String, Object?> json);

/// A read-only YAML record (no POM writer: the concept has no edit cases), read with the generated class [reader]
/// reads it into.
class YamlRecordConcept implements ConceptImplementation {
  /// Creates the implementation.
  const YamlRecordConcept(this.reader);

  /// Reads the record's JSON form and checks it.
  final RecordReader reader;

  @override
  ConceptDocument read(String text) {
    final Object? json;
    try {
      json = plainYaml(loadYaml(text));
    } on YamlException catch (e) {
      throw ConformanceRejection('parse', '', e.message);
    }
    if (json is! Map<String, Object?>) throw const ConformanceRejection('typeMismatch', '', 'expected an object');
    final record = json;
    return _ReadOnlyDocument(text, _checked(() => reader(record)));
  }
}

Object? _checked(({Object? json, List<AiomIssue> issues}) Function() read) {
  final ({Object? json, List<AiomIssue> issues}) result;
  try {
    result = read();
  } on AiomFormatException catch (e) {
    throw ConformanceRejection(e.code, e.path, e.message);
  }
  if (result.issues.isNotEmpty) {
    final first = result.issues.first;
    throw ConformanceRejection(first.code, first.path, first.message);
  }
  return result.json;
}

class _ReadOnlyDocument implements ConceptDocument {
  _ReadOnlyDocument(this.text, this.json);

  final String text;
  final Object? json;

  @override
  Object? toJson() => json;

  @override
  void applyEdit(CaseEdit edit) => throw ConformanceRejection('editUnsupported', edit.path, 'a read-only record');

  @override
  String write() => text;
}

/// How a POM record's text changes with an edit.
enum PomWrite {
  /// In place, by document edit (`editYamlDocument`).
  document,

  /// A quest document's header (`editDocumentHeader`).
  documentHeader,

  /// A quest's short description (`editShortDescription`).
  shortDescription,

  /// The JSON form changed (`editJsonValue`) and merged into the YAML text (`mergeYamlDocument`).
  mergedYaml,

  /// The JSON form changed and the file rewritten as JSON (`renderRunningState`, `RunningStateFormat.json`).
  json,

  /// As [json], in the class's key order (the Needs-attention store).
  jsonByClass,
}

/// A POM record concept: read with the POM's reader into its generated class, edited as the POM edits it.
class PomRecordConcept<T> implements ConceptImplementation {
  /// The concept of [codec]'s class, written by [write]; [toJson] its JSON form.
  PomRecordConcept(
    T Function(Map<String, Object?> json) fromJson,
    List<AiomIssue> Function(T r) validate,
    this.toJson,
    this.write,
  ) : codec = RecordCodec<T>(fromJson, validate);

  /// The generated class, read and checked.
  final RecordCodec<T> codec;

  /// The record's JSON form (as its class writes it).
  final Map<String, Object?> Function(T record) toJson;

  /// How an edit changes the text.
  final PomWrite write;

  /// [text] read as the POM reads it: the record's JSON form (as its class writes it) and the file's own (as written),
  /// or the POM's refusal.
  ({Map<String, Object?> json, Map<String, Object?> raw}) readText(String text) {
    switch (write) {
      case PomWrite.documentHeader:
        return _header(parseDocumentHeader(text));
      case PomWrite.shortDescription:
        return _header(parseShortDescription(text));
      default:
        final read = readRecordText('fixture', text, codec);
        if (read.problems.isNotEmpty) {
          final p = read.problems.first;
          throw ConformanceRejection(p.code, p.pointer, p.message);
        }
        return (json: toJson(read.record as T), raw: (read.json as Map).cast<String, Object?>());
    }
  }

  ({Map<String, Object?> json, Map<String, Object?> raw}) _header(Map<String, Object?> raw) {
    final T record;
    try {
      record = codec.fromJson(raw);
    } on AiomFormatException catch (e) {
      throw ConformanceRejection(e.code, e.path, e.message);
    }
    final issues = codec.validate(record);
    if (issues.isNotEmpty) throw ConformanceRejection(issues.first.code, issues.first.path, issues.first.message);
    return (json: toJson(record), raw: raw);
  }

  @override
  ConceptDocument read(String text) => _PomRecordDocument(this, text);
}

class _PomRecordDocument<T> implements ConceptDocument {
  _PomRecordDocument(this.concept, this.text) : read = concept.readText(text);

  final PomRecordConcept<T> concept;
  String text;
  ({Map<String, Object?> json, Map<String, Object?> raw}) read;

  @override
  Object? toJson() => read.json;

  @override
  void applyEdit(CaseEdit edit) {
    if (edit.op != 'set' && edit.op != 'remove' && edit.op != 'append') {
      throw ConformanceRejection('editUnsupported', edit.path, '${edit.op} at ${edit.path}');
    }
    final edits = [YamlDocumentEdit.at(edit.op, edit.path, edit.value)];
    final String next;
    try {
      next = switch (concept.write) {
        PomWrite.document => editYamlDocument(text, edits),
        PomWrite.documentHeader => editDocumentHeader(text, edits),
        PomWrite.shortDescription => editShortDescription(text, edits),
        PomWrite.mergedYaml => mergeYamlDocument(text, editJsonValue(read.raw, edits)),
        PomWrite.json => renderRunningState(
          (editJsonValue(read.raw, edits) as Map).cast<String, Object?>(),
          RunningStateFormat.json,
        ),
        PomWrite.jsonByClass => renderRunningState(
          concept.toJson(concept.codec.fromJson((editJsonValue(read.raw, edits) as Map).cast<String, Object?>())),
          RunningStateFormat.json,
        ),
      };
    } on YamlDocumentEditException catch (e) {
      throw ConformanceRejection(e.code, e.pointer, e.message);
    }
    // The text is read again and must still read.
    read = concept.readText(next);
    text = next;
  }

  @override
  String write() => text;
}

PomRecordConcept<T> _pom<T>(
  T Function(Map<String, Object?> json) fromJson,
  List<AiomIssue> Function(T r) validate,
  Map<String, Object?> Function(T r) toJson,
  PomWrite write,
) => PomRecordConcept<T>(fromJson, validate, toJson, write);

YamlRecordConcept _readOnly<T>(
  T Function(Map<String, Object?> json) fromJson,
  ({Object? json, List<AiomIssue> issues}) Function(T r) read,
) => YamlRecordConcept((json) => read(fromJson(json)));

/// The record concepts, by concept name: the POM records, the Markdown headers and the running state through the
/// Dart POM; the lease table, the legacy process state, the WSOM, the FOM's build artefacts, buildkit's configuration
/// files and output documents read with their generated classes (YAML and JSON: a JSON file is read as YAML, its
/// superset).
final Map<String, ConceptImplementation> recordConcepts = {
  // ── The document records (document edit) ─────────────────────────────────────────────────────────────────────
  'quest_record': _pom(QuestRecord.fromJson, (r) => r.validate(), (r) => r.toJson(), PomWrite.document),
  'process': _pom(ProcessDefinition.fromJson, (r) => r.validate(), (r) => r.toJson(), PomWrite.document),
  'flow_facet': _pom(FlowFacet.fromJson, (r) => r.validate(), (r) => r.toJson(), PomWrite.document),
  'role_type': _pom(RoleType.fromJson, (r) => r.validate(), (r) => r.toJson(), PomWrite.document),
  'role': _pom(RoleConfig.fromJson, (r) => r.validate(), (r) => r.toJson(), PomWrite.document),
  'aspect_guideline': _pom(AspectGuideline.fromJson, (r) => r.validate(), (r) => r.toJson(), PomWrite.document),
  'aspect_guideline_section': _pom(
    AspectGuidelineSection.fromJson,
    (r) => r.validate(),
    (r) => r.toJson(),
    PomWrite.document,
  ),
  'package_types': _pom(PackageTypesFile.fromJson, (r) => r.validate(), (r) => r.toJson(), PomWrite.document),
  'workspace_aspects': _pom(WorkspaceAspects.fromJson, (r) => r.validate(), (r) => r.toJson(), PomWrite.document),
  'quest_config': _pom(QuestExtensionConfig.fromJson, (r) => r.validate(), (r) => r.toJson(), PomWrite.document),
  'quest_host_config': _pom(
    QuestHostExtensionConfig.fromJson,
    (r) => r.validate(),
    (r) => r.toJson(),
    PomWrite.document,
  ),
  'release_todo_run': _pom(ReleaseTodoRunRecord.fromJson, (r) => r.validate(), (r) => r.toJson(), PomWrite.document),
  'partner_placements': _pom(PartnerPlacements.fromJson, (r) => r.validate(), (r) => r.toJson(), PomWrite.document),
  // ── The Markdown headers ─────────────────────────────────────────────────────────────────────────────────────
  'quest_document_header': _pom(
    QuestDocumentHeader.fromJson,
    (r) => r.validate(),
    (r) => r.toJson(),
    PomWrite.documentHeader,
  ),
  'quest_short_description': _pom(
    QuestShortDescription.fromJson,
    (r) => r.validate(),
    (r) => r.toJson(),
    PomWrite.shortDescription,
  ),
  // ── The running state in YAML (the JSON form merged into the text) ───────────────────────────────────────────
  'queue_entry': _pom(QueueEntry.fromJson, (r) => r.validate(), (r) => r.toJson(), PomWrite.mergedYaml),
  'queue_settings': _pom(QueueSettings.fromJson, (r) => r.validate(), (r) => r.toJson(), PomWrite.mergedYaml),
  'queue_inbox': _pom(QueueInboxItem.fromJson, (r) => r.validate(), (r) => r.toJson(), PomWrite.mergedYaml),
  'chat_variables': _pom(ChatVariablesWindowSet.fromJson, (r) => r.validate(), (r) => r.toJson(), PomWrite.mergedYaml),
  'chat_variables_run': _pom(ChatVariablesRunSet.fromJson, (r) => r.validate(), (r) => r.toJson(), PomWrite.mergedYaml),
  'chat_variables_panel': _pom(
    ChatVariablesPanelState.fromJson,
    (r) => r.validate(),
    (r) => r.toJson(),
    PomWrite.mergedYaml,
  ),
  'prompt_panel': _pom(PromptPanelState.fromJson, (r) => r.validate(), (r) => r.toJson(), PomWrite.mergedYaml),
  'timed_requests': _pom(TimedRequestStore.fromJson, (r) => r.validate(), (r) => r.toJson(), PomWrite.mergedYaml),
  // ── The running state in JSON and the Needs-attention store ──────────────────────────────────────────────────
  'session': _pom(Session.fromJson, (r) => r.validate(), (r) => r.toJson(), PomWrite.json),
  'window_state': _pom(WindowState.fromJson, (r) => r.validate(), (r) => r.toJson(), PomWrite.json),
  'attention_item': _pom(AttentionItem.fromJson, (r) => r.validate(), (r) => r.toJson(), PomWrite.jsonByClass),
  'attention_answer': _pom(AttentionAnswer.fromJson, (r) => r.validate(), (r) => r.toJson(), PomWrite.jsonByClass),
  'attention_seen': _pom(AttentionSeen.fromJson, (r) => r.validate(), (r) => r.toJson(), PomWrite.jsonByClass),
  // ── Read only ────────────────────────────────────────────────────────────────────────────────────────────────
  'lease_table': _readOnly(LeaseTable.fromJson, (r) => (json: r.toJson(), issues: r.validate())),
  'legacy_process_state': _readOnly(LegacyProcessStateFile.fromJson, (r) => (json: r.toJson(), issues: r.validate())),
  'tom_root': _readOnly(TomRootFile.fromJson, (r) => (json: r.toJson(), issues: r.validate())),
  'repos': _readOnly(ReposFile.fromJson, (r) => (json: r.toJson(), issues: r.validate())),
  'ai_workspace': _readOnly(AiWorkspace.fromJson, (r) => (json: r.toJson(), issues: r.validate())),
  'build_artefacts': _readOnly(BuildArtefactsFile.fromJson, (r) => (json: r.toJson(), issues: r.validate())),
  'buildkit': _readOnly(BuildkitFile.fromJson, (r) => (json: r.toJson(), issues: r.validate())),
  'buildkit_master': _readOnly(BuildkitMasterFile.fromJson, (r) => (json: r.toJson(), issues: r.validate())),
  'buildkit_model': _readOnly(BuildkitModel.fromJson, (r) => (json: r.toJson(), issues: r.validate())),
  'buildkit_projects': _readOnly(BuildkitProjects.fromJson, (r) => (json: r.toJson(), issues: r.validate())),
  'run_record': _readOnly(BuildRunRecord.fromJson, (r) => (json: r.toJson(), issues: r.validate())),
};
