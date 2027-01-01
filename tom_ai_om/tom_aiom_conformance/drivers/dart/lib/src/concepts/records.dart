/// The POM record concepts on the Dart side, read with the generated classes
/// of tom_aiom_dart: the quest record, the process definition and its flow
/// facet, the role type and the role, the aspect guideline (YAML), and the
/// headers of the quest documents (Markdown: a document's DocSpec line and
/// title, a quest's short description).
///
/// The records are edited in place (`@WriteDiscipline(documentEdit)`): a
/// document read and written without an edit is its text, byte for byte —
/// the round-trip cases. Edits come with the record writers of
/// tom_aibuild_base; until then the edit cases of these concepts are skipped
/// here (the TypeScript API runs them, its writes the expected files).
library;

import 'package:tom_aiom_dart/tom_aiom_dart.dart';
import 'package:yaml/yaml.dart';

import '../case_table.dart';
import '../runner.dart';
import 'fleet.dart' show plainYaml;

/// Reads a record's JSON form into its generated class and checks it: the
/// record's JSON form (as the class writes it) and the problems it has.
typedef RecordReader = ({Object? json, List<AiomIssue> issues}) Function(Map<String, Object?> json);

/// A YAML record read with the generated class [reader] reads it into.
class YamlRecordConcept implements ConceptImplementation, PartialConcept {
  /// Creates the implementation.
  const YamlRecordConcept(this.reader);

  /// Reads and round trips only: the record writers come with tom_aibuild_base.
  @override
  bool supports(String op) => op != 'edit';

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
    return _RecordDocument(text, _checked(() => reader(record)));
  }
}

/// A quest document's header: its DocSpec line and its title.
class QuestDocumentHeaderConcept implements ConceptImplementation, PartialConcept {
  /// Creates the implementation.
  const QuestDocumentHeaderConcept();

  /// Reads and round trips only: the record writers come with tom_aibuild_base.
  @override
  bool supports(String op) => op != 'edit';

  @override
  ConceptDocument read(String text) => _RecordDocument(text, _checked(() => _header(parseDocumentHeader(text))));

  static ({Object? json, List<AiomIssue> issues}) _header(Map<String, Object?> json) {
    final header = QuestDocumentHeader.fromJson(json);
    return (json: header.toJson(), issues: header.validate());
  }
}

/// A quest's short description: its title, summary, repositories and state.
class QuestShortDescriptionConcept implements ConceptImplementation, PartialConcept {
  /// Creates the implementation.
  const QuestShortDescriptionConcept();

  /// Reads and round trips only: the record writers come with tom_aibuild_base.
  @override
  bool supports(String op) => op != 'edit';

  @override
  ConceptDocument read(String text) => _RecordDocument(text, _checked(() => _description(parseShortDescription(text))));

  static ({Object? json, List<AiomIssue> issues}) _description(Map<String, Object?> json) {
    final description = QuestShortDescription.fromJson(json);
    return (json: description.toJson(), issues: description.validate());
  }
}

/// The record concepts, by concept name: the POM records (YAML, the two Markdown headers), the POM runtime state,
/// journals with a JSON form and the lease table, the WSOM, the FOM's build artefacts, buildkit's configuration files
/// and output documents (YAML and JSON: a JSON file is read as YAML, its superset).
final Map<String, ConceptImplementation> recordConcepts = {
  'quest_record': YamlRecordConcept((json) {
    final r = QuestRecord.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'process': YamlRecordConcept((json) {
    final r = ProcessDefinition.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'flow_facet': YamlRecordConcept((json) {
    final r = FlowFacet.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'role_type': YamlRecordConcept((json) {
    final r = RoleType.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'role': YamlRecordConcept((json) {
    final r = RoleConfig.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'aspect_guideline': YamlRecordConcept((json) {
    final r = AspectGuideline.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'quest_document_header': const QuestDocumentHeaderConcept(),
  'quest_short_description': const QuestShortDescriptionConcept(),
  'quest_config': YamlRecordConcept((json) {
    final r = QuestExtensionConfig.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'quest_host_config': YamlRecordConcept((json) {
    final r = QuestHostExtensionConfig.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'legacy_process_state': YamlRecordConcept((json) {
    final r = LegacyProcessStateFile.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'release_todo_run': YamlRecordConcept((json) {
    final r = ReleaseTodoRunRecord.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'partner_placements': YamlRecordConcept((json) {
    final r = PartnerPlacements.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'session': YamlRecordConcept((json) {
    final r = Session.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'chat_variables': YamlRecordConcept((json) {
    final r = ChatVariablesWindowSet.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'chat_variables_run': YamlRecordConcept((json) {
    final r = ChatVariablesRunSet.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'prompt_panel': YamlRecordConcept((json) {
    final r = PromptPanelState.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'chat_variables_panel': YamlRecordConcept((json) {
    final r = ChatVariablesPanelState.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'timed_requests': YamlRecordConcept((json) {
    final r = TimedRequestStore.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'window_state': YamlRecordConcept((json) {
    final r = WindowState.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'queue_entry': YamlRecordConcept((json) {
    final r = QueueEntry.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'queue_settings': YamlRecordConcept((json) {
    final r = QueueSettings.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'queue_inbox': YamlRecordConcept((json) {
    final r = QueueInboxItem.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'qa_trail': YamlRecordConcept((json) {
    final r = QaTrail.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'attention_item': YamlRecordConcept((json) {
    final r = AttentionItem.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'attention_answer': YamlRecordConcept((json) {
    final r = AttentionAnswer.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'attention_seen': YamlRecordConcept((json) {
    final r = AttentionSeen.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'lease_table': YamlRecordConcept((json) {
    final r = LeaseTable.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'tom_root': YamlRecordConcept((json) {
    final r = TomRootFile.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'repos': YamlRecordConcept((json) {
    final r = ReposFile.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'ai_workspace': YamlRecordConcept((json) {
    final r = AiWorkspace.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'build_artefacts': YamlRecordConcept((json) {
    final r = BuildArtefactsFile.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'buildkit': YamlRecordConcept((json) {
    final r = BuildkitFile.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'buildkit_master': YamlRecordConcept((json) {
    final r = BuildkitMasterFile.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'buildkit_model': YamlRecordConcept((json) {
    final r = BuildkitModel.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'buildkit_projects': YamlRecordConcept((json) {
    final r = BuildkitProjects.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'run_record': YamlRecordConcept((json) {
    final r = BuildRunRecord.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'package_types': YamlRecordConcept((json) {
    final r = PackageTypesFile.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'workspace_aspects': YamlRecordConcept((json) {
    final r = WorkspaceAspects.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
  'aspect_guideline_section': YamlRecordConcept((json) {
    final r = AspectGuidelineSection.fromJson(json);
    return (json: r.toJson(), issues: r.validate());
  }),
};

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

class _RecordDocument implements ConceptDocument {
  _RecordDocument(this.text, this.json);

  final String text;
  final Object? json;

  @override
  Object? toJson() => json;

  @override
  void applyEdit(CaseEdit edit) => throw UnsupportedError('the POM records have no writer yet');

  /// A document edited in place and not changed is written as it was read.
  @override
  String write() => text;
}

final _docspecLine = RegExp(r'^<!--\s*docspec:\s*([^/\s]+)/(\S+)\s*-->\s*$');
final _heading = RegExp(r'^#\s+(.*?)\s*$');
final _anchor = RegExp(r'^<!--\[([^\]]+)\]-->\s*');
final _fence = RegExp(r'^\s*(```|~~~)');

/// The lines of [text] without their line endings.
List<String> _lines(String text) => [
  for (final l in text.split('\n')) l.endsWith('\r') ? l.substring(0, l.length - 1) : l,
];

/// The header of a quest document in the JSON form of `QuestDocumentHeader`:
/// the DocSpec line's schema id and version (when the first line is one) and
/// the first level-1 heading outside a fence, an anchor before it kept apart.
Map<String, Object?> parseDocumentHeader(String text) {
  final lines = _lines(text);
  final json = <String, Object?>{};
  final docspec = lines.isEmpty ? null : _docspecLine.firstMatch(lines.first);
  if (docspec != null) {
    json['docspec_id'] = docspec.group(1);
    json['docspec_version'] = docspec.group(2);
  }
  final title = _firstHeading(lines);
  if (title != null) {
    final anchor = _anchor.firstMatch(title);
    if (anchor != null) json['title_id'] = anchor.group(1);
    json['title'] = anchor == null ? title : title.substring(anchor.end);
  }
  return json;
}

String? _firstHeading(List<String> lines) {
  var inFence = false;
  for (final line in lines) {
    if (_fence.hasMatch(line)) inFence = !inFence;
    if (inFence) continue;
    final m = _heading.firstMatch(line);
    if (m != null) return m.group(1);
  }
  return null;
}

final _titleWithId = RegExp(r'^(.*?)\s+\(`([^`]+)`\)$');
final _repositoriesLine = RegExp(r'^\*\*Repositories:\*\*\s*(.*)$');
final _stateLine = RegExp(r'^\*\*State:\*\*\s*(.*)$');
final _codeSpan = RegExp(r'`([^`]+)`');

/// A quest's short description in the JSON form of `QuestShortDescription`:
/// the title line (a `#` heading: the name, then the quest id in backticks in
/// parentheses), the first paragraph after it, and the
/// `**Repositories:**` and `**State:**` lines.
Map<String, Object?> parseShortDescription(String text) {
  final lines = _lines(text);
  final json = <String, Object?>{};
  final titleAt = lines.indexWhere(_heading.hasMatch);
  if (titleAt >= 0) {
    final title = _heading.firstMatch(lines[titleAt])!.group(1)!;
    final withId = _titleWithId.firstMatch(title);
    json['name'] = withId?.group(1) ?? title;
    if (withId != null) json['quest'] = withId.group(2);
  }
  final summary = <String>[];
  for (final line in lines.skip(titleAt + 1)) {
    final repositories = _repositoriesLine.firstMatch(line);
    final state = _stateLine.firstMatch(line);
    if (repositories != null) {
      json['repositories'] = [for (final m in _codeSpan.allMatches(repositories.group(1)!)) m.group(1)];
    } else if (state != null) {
      json['state'] = state.group(1);
    } else if (line.trim().isEmpty) {
      if (summary.isNotEmpty && !json.containsKey('summary')) json['summary'] = summary.join('\n');
    } else if (!json.containsKey('summary') && !json.containsKey('repositories') && !json.containsKey('state')) {
      summary.add(line);
    }
  }
  if (summary.isNotEmpty && !json.containsKey('summary')) json['summary'] = summary.join('\n');
  return json;
}
