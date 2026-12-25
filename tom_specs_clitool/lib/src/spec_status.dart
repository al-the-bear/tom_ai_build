/// The specification status matrix (`tomspecs :spec-status`): where each
/// document of a spec root stands in the document quality sequence of
/// `tom_specs_project_flow.md` PF-ITR-DSQ — draft, review, verification,
/// acceptance — and which gate of each phase passed.
///
/// **Nothing is stored.** Every state is derived, each time, from what the
/// spec root already holds:
///
/// | Stage | Passed when |
/// | --- | --- |
/// | draft | the document decodes and its rendition passes the DocSpecs schema tier |
/// | review | no open question, comment, mark or open conflict is left in it, and a step folder holds a copy of it (a review round ran) |
/// | verification | its instance tier is clean and the document-set validation names it in no finding |
/// | acceptance | the latest report of its phase's gate passed, and was taken after the document's last change |
///
/// The phase gate is G2 for the Solution Blueprint and G3.1 (`G3` before the
/// split) for the Phase 3 documents. A change is the document's last commit
/// (its file time outside git).
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tom_som_dart_runtime/spec_checks.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_schemas.dart';
import 'package:yaml/yaml.dart';

import 'validate_spec_cli.dart' show resolveSpecDocumentRoot, specSchemaIdFor;

/// The four stages of the document quality sequence, in order.
enum SpecQualityStage {
  /// Draft validation: decodes, schema-valid.
  draft('Draft', 'DRAFT'),

  /// Content review: every annotation applied, a review round ran.
  review('Review', 'REVIEW'),

  /// Cross-document verification: instance tier and the set clean.
  verify('Verify', 'VERIFY'),

  /// Acceptance: the phase gate passed after the last change.
  accept('Accepted', 'ACCEPT');

  /// A stage with its board [column] heading and the [state] a document is
  /// in while this is its first stage not passed.
  const SpecQualityStage(this.column, this.state);

  /// The board's column heading.
  final String column;

  /// The status of a document whose first unpassed stage this is.
  final String state;
}

/// One gate report of record (`quality/evidence/gates/<gate>_<stamp>.gate.yaml`,
/// `tom_specs_gate_checklists.md` §5).
class SpecGateResult {
  /// A report read from its file.
  const SpecGateResult({
    required this.gate,
    required this.takenAt,
    required this.result,
    required this.itemsPassed,
    required this.items,
    required this.file,
  });

  /// The gate, `G2`, `G3.1`, ….
  final String gate;

  /// When it was taken (`takenAt`), null when the report gives none.
  final DateTime? takenAt;

  /// `pass` or `fail` (as the report writes it).
  final String result;

  /// The items that passed.
  final int itemsPassed;

  /// All items of the report.
  final int items;

  /// The report's path, relative to the spec root.
  final String file;

  /// Whether the gate passed.
  bool get passed => result.toLowerCase() == 'pass';

  /// `pass 2026-11-07 (28/31)`.
  String get label =>
      '$result${takenAt == null ? '' : ' ${_day(takenAt!)}'} '
      '($itemsPassed/$items)';
}

/// One document's place in the quality sequence.
class SpecDocumentStatus {
  /// The facts the stages are derived from.
  SpecDocumentStatus({
    required this.name,
    required this.file,
    required this.rootId,
    required this.phase,
    required this.decoded,
    required this.schemaFindings,
    required this.instanceFindings,
    required this.setFindings,
    required this.openQuestions,
    required this.comments,
    required this.marks,
    required this.openConflicts,
    required this.lastRound,
    required this.lastChange,
    required this.gate,
    required this.gateName,
  });

  /// The document's file name.
  final String name;

  /// Its path relative to the spec root.
  final String file;

  /// The root's section id (`SBP`, `CLA`, …).
  final String rootId;

  /// The phase it belongs to: 2 (the Blueprint) or 3.
  final int phase;

  /// Whether it decoded; the counts below are 0 when it did not.
  final bool decoded;

  /// The schema tier's findings.
  final int schemaFindings;

  /// The instance tier's findings.
  final int instanceFindings;

  /// The non-info findings of the document-set validation that name it.
  final int setFindings;

  /// The questions in it without an answer.
  final int openQuestions;

  /// The comment blocks left in it.
  final int comments;

  /// The inline marks left in it.
  final int marks;

  /// The conflict blocks in it without a decision.
  final int openConflicts;

  /// The step folder of its last review round, relative to the spec root;
  /// null when no step folder holds a copy of it.
  final String? lastRound;

  /// Its last change: the last commit of its file, else the file time.
  final DateTime? lastChange;

  /// The latest report of its phase's acceptance gate.
  final SpecGateResult? gate;

  /// That gate's name (`G2`, `G3.1`).
  final String gateName;

  /// Draft validation passed: decoded and schema-valid.
  bool get draftPassed => decoded && schemaFindings == 0;

  /// Content review passed: nothing left open, and a review round ran.
  bool get reviewPassed =>
      openQuestions + comments + marks + openConflicts == 0 &&
      lastRound != null;

  /// Cross-document verification passed: instance tier and set clean.
  bool get verifyPassed => decoded && instanceFindings + setFindings == 0;

  /// Acceptance passed: the phase gate passed after the last change.
  bool get acceptPassed =>
      gate != null &&
      gate!.passed &&
      (lastChange == null ||
          gate!.takenAt == null ||
          !gate!.takenAt!.isBefore(lastChange!));

  /// The first stage not passed, in sequence; null once accepted.
  SpecQualityStage? get current {
    final passed = [draftPassed, reviewPassed, verifyPassed, acceptPassed];
    for (var i = 0; i < passed.length; i++) {
      if (!passed[i]) return SpecQualityStage.values[i];
    }
    return null;
  }

  /// `ACCEPTED`, or the state of the first stage not passed.
  String get status => current?.state ?? 'ACCEPTED';

  /// The cell of [stage] on the board: ✅ passed in sequence, 🔄 the
  /// current stage, — after it.
  String cell(SpecQualityStage stage) {
    final c = current;
    if (c == null || stage.index < c.index) return '✅';
    return stage == c ? '🔄' : '—';
  }

  /// Why the current stage is not passed.
  String get note {
    switch (current) {
      case SpecQualityStage.draft:
        return decoded
            ? '$schemaFindings schema finding(s)'
            : 'does not decode';
      case SpecQualityStage.review:
        final open = [
          if (openQuestions > 0) '$openQuestions open question(s)',
          if (comments > 0) '$comments comment(s)',
          if (marks > 0) '$marks mark(s)',
          if (openConflicts > 0) '$openConflicts open conflict(s)',
        ];
        if (open.isNotEmpty) return open.join(', ');
        return 'no review round';
      case SpecQualityStage.verify:
        return [
          if (instanceFindings > 0) '$instanceFindings instance finding(s)',
          if (setFindings > 0) '$setFindings set finding(s)',
        ].join(', ');
      case SpecQualityStage.accept:
        if (gate == null) return '$gateName not run';
        if (!gate!.passed) return '$gateName ${gate!.result}';
        return '$gateName passed before the last change';
      case null:
        return '';
    }
  }
}

/// The matrix of one spec root.
class SpecStatusReport {
  /// The documents and the latest report of each gate.
  SpecStatusReport({
    required this.specRoot,
    required this.documents,
    required this.gates,
  });

  /// The spec root it describes (its folder name in the report).
  final String specRoot;

  /// The documents, the Blueprint first, then by root id.
  final List<SpecDocumentStatus> documents;

  /// The latest report of each gate, by gate name.
  final Map<String, SpecGateResult> gates;

  /// The phases documents belong to, ascending.
  List<int> get phases => {for (final d in documents) d.phase}.toList()..sort();

  /// The gates of [phase], in name order.
  List<SpecGateResult> gatesOf(int phase) => [
    for (final g in gates.values)
      if (_phaseOfGate(g.gate) == phase) g,
  ]..sort((a, b) => a.gate.compareTo(b.gate));

  /// The short form for a commit message: one line per phase.
  List<String> summaryLines() => [
    for (final phase in phases)
      () {
        final docs = [
          for (final d in documents)
            if (d.phase == phase) d,
        ];
        final accepted = docs.where((d) => d.current == null).length;
        final open = <String, int>{};
        for (final d in docs) {
          if (d.current != null) open[d.status] = (open[d.status] ?? 0) + 1;
        }
        final gateText = [
          for (final g in gatesOf(phase)) '${g.gate} ${g.label}',
        ];
        return 'Phase $phase: $accepted/${docs.length} accepted'
            '${open.isEmpty ? '' : ' (${[for (final e in open.entries) '${e.key} ${e.value}'].join(', ')})'}'
            '; gates: ${gateText.isEmpty ? 'none run' : gateText.join(', ')}';
      }(),
  ];

  /// The matrix as `quality/status.md`.
  String toMarkdown() {
    final b = StringBuffer()
      ..writeln('# Specification status — $specRoot')
      ..writeln()
      ..writeln(
        'Written by `tomspecs :spec-status`; derived each time from the '
        'documents, the step folders and the gate reports, nothing of it '
        'stored elsewhere. Do not edit: run the command again. The stages are '
        'those of `tom_specs_project_flow.md` PF-ITR-DSQ.',
      )
      ..writeln();
    for (final phase in phases) {
      final docs = [
        for (final d in documents)
          if (d.phase == phase) d,
      ];
      final accepted = docs.where((d) => d.current == null).length;
      b
        ..writeln('## Phase $phase')
        ..writeln()
        ..writeln(
          '$accepted of ${docs.length} document(s) accepted. '
          '${_gatesSentence(gatesOf(phase))}',
        )
        ..writeln()
        ..writeln(
          '| Document | Status | Draft | Review | Verify | Accepted | Notes |',
        )
        ..writeln('| --- | --- | --- | --- | --- | --- | --- |');
      for (final d in docs) {
        b.writeln(
          '| ${d.rootId} | ${d.status} | '
          '${[for (final s in SpecQualityStage.values) d.cell(s)].join(' | ')} '
          '| ${d.note} |',
        );
      }
      b
        ..writeln()
        ..writeln(
          '| Document | Questions | Comments | Marks | Schema | Instance | Set '
          '| Last review round | Gate |',
        )
        ..writeln('| --- | --- | --- | --- | --- | --- | --- | --- | --- |');
      for (final d in docs) {
        b.writeln(
          '| [${d.rootId}](${_link(d.file)}) | ${d.openQuestions} | '
          '${d.comments} | ${d.marks} | ${d.schemaFindings} | '
          '${d.instanceFindings} | ${d.setFindings} | '
          '${d.lastRound == null ? '—' : '[${p.basename(d.lastRound!)}](${_link(d.lastRound!)})'} | '
          '${d.gate == null ? '${d.gateName} —' : '[${d.gateName} ${d.gate!.label}](${_link(d.gate!.file)})'} |',
        );
      }
      b.writeln();
    }
    b
      ..writeln('## Summary')
      ..writeln()
      ..writeln('```text');
    for (final l in summaryLines()) {
      b.writeln(l);
    }
    b.writeln('```');
    return b.toString();
  }

  static String _gatesSentence(List<SpecGateResult> gates) => gates.isEmpty
      ? 'No gate of this phase has run.'
      : 'Latest gate reports: '
            '${[for (final g in gates) '${g.gate} ${g.label}'].join('; ')}.';

  /// A path relative to `quality/status.md`, each segment URL-encoded.
  static String _link(String fromRoot) => p.posix
      .split(p.posix.join('..', fromRoot))
      .map(Uri.encodeComponent)
      .join('/');
}

/// The documents of [specRoot]: every `*.tomspecs.yaml` in `documents/`, or —
/// in the older layout — in `phase2_solution_blueprint/` and
/// `phase3_detailed_specifications/` (never in their step folders).
List<File> specRootDocuments(String specRoot) {
  final folders = Directory(p.join(specRoot, 'documents')).existsSync()
      ? ['documents']
      : ['phase2_solution_blueprint', 'phase3_detailed_specifications'];
  return [
    for (final f in folders)
      if (Directory(p.join(specRoot, f)).existsSync())
        ...Directory(p.join(specRoot, f))
            .listSync()
            .whereType<File>()
            .where((x) => x.path.endsWith('.tomspecs.yaml')),
  ]..sort((a, b) => a.path.compareTo(b.path));
}

/// The latest report of each gate in `quality/evidence/gates/`.
Map<String, SpecGateResult> readGateReports(String specRoot) {
  final dir = Directory(p.join(specRoot, 'quality', 'evidence', 'gates'));
  final latest = <String, SpecGateResult>{};
  if (!dir.existsSync()) return latest;
  for (final f in dir.listSync().whereType<File>()) {
    if (!f.path.endsWith('.gate.yaml')) continue;
    final y = loadYaml(f.readAsStringSync());
    if (y is! Map || y['gate'] == null) continue;
    final items = y['items'] is List ? y['items'] as List : const [];
    final r = SpecGateResult(
      gate: '${y['gate']}',
      takenAt: DateTime.tryParse('${y['takenAt'] ?? ''}'),
      result: '${y['result'] ?? 'unknown'}',
      itemsPassed: items
          .where((i) => i is Map && '${i['status']}' == 'pass')
          .length,
      items: items.length,
      file: p.relative(f.path, from: specRoot),
    );
    final prev = latest[r.gate];
    if (prev == null || _later(r, prev)) latest[r.gate] = r;
  }
  return latest;
}

bool _later(SpecGateResult a, SpecGateResult b) {
  if (a.takenAt != null && b.takenAt != null) {
    return a.takenAt!.isAfter(b.takenAt!);
  }
  return a.file.compareTo(b.file) > 0;
}

/// The step folders of [specRoot] a document whose file stem is [stem]
/// (`tom_uam.cla`) went through: the folders directly beneath each phase
/// folder that hold its `revision.md` (the commit the documents stood at when
/// the step began; a folder of the document's [phase], `phase<N>_...`) or,
/// in a folder of the older layout, a copy of the document
/// (`<stem>.tomspecs.*` or `<stem>.docspecs.*`).
List<String> stepFoldersHolding(String specRoot, String stem, {int? phase}) {
  final out = <String>[];
  for (final folder in Directory(specRoot).listSync().whereType<Directory>()) {
    final name = p.basename(folder.path);
    if (!name.startsWith('phase')) continue;
    final ofPhase = phase != null && name.startsWith('phase${phase}_');
    for (final step in folder.listSync().whereType<Directory>()) {
      final holds = step.listSync().whereType<File>().any((f) {
        final n = p.basename(f.path);
        return (ofPhase && n == 'revision.md') ||
            n.startsWith('$stem.tomspecs.') ||
            n.startsWith('$stem.docspecs.');
      });
      if (holds) out.add(p.relative(step.path, from: specRoot));
    }
  }
  return out..sort();
}

/// The last change of [path]: its last commit, else its file time.
DateTime? lastChangeOf(String path) {
  try {
    final r = Process.runSync('git', [
      'log',
      '-1',
      '--format=%cI',
      '--',
      p.basename(path),
    ], workingDirectory: p.dirname(path));
    final t = DateTime.tryParse('${r.stdout}'.trim());
    if (r.exitCode == 0 && t != null) return t;
  } on ProcessException {
    // No git: the file time stands in.
  }
  final e = FileSystemEntity.typeSync(path);
  if (e == FileSystemEntityType.notFound) return null;
  return FileStat.statSync(path).modified;
}

/// The matrix of [specRoot], derived from its documents, step folders and
/// gate reports.
SpecStatusReport buildSpecStatus(String specRoot) {
  final model = somSpecModel;
  final files = specRootDocuments(specRoot);
  final gates = readGateReports(specRoot);

  // Each document decoded once; the set is validated as a whole.
  final docs = <String, SpecDocument>{};
  final defs = <String, SpecRootDefinition>{};
  for (final f in files) {
    final name = p.basename(f.path);
    try {
      final text = f.readAsStringSync();
      final root = resolveSpecDocumentRoot(
        model,
        null,
        text,
        isMarkdown: false,
      );
      final def = SpecRootDefinition(
        model: model,
        tree: buildSomMetaTree(model, rootType: root.type),
        rootType: root.type,
        schema: somDocSpecsSchema(specSchemaIdFor(root)),
      );
      docs[name] = def.decode(text);
      defs[name] = def;
    } on Object {
      // Left undecoded: the board says so.
    }
  }
  final setFindings = <String, int>{};
  final instance = <String, int>{};
  if (docs.isNotEmpty) {
    try {
      final report = syncReport(SpecDocumentSet(model, docs));
      for (final f in report.findings) {
        if (f.isInfo) continue;
        for (final d in {f.blueprint.document, f.detail.document}) {
          if (d != null) setFindings[d] = (setFindings[d] ?? 0) + 1;
        }
      }
      for (final e in report.documentFindings.entries) {
        instance[e.key] = e.value.length;
      }
    } on SpecDocumentSetError {
      // A set the runtime refuses: each document still gets its own tier.
    }
  }

  final out = <SpecDocumentStatus>[];
  for (final f in files) {
    final name = p.basename(f.path);
    final stem = name.substring(0, name.length - '.tomspecs.yaml'.length);
    final doc = docs[name];
    final def = defs[name];
    final rootType = def?.rootType ?? '';
    final root = model.roots.where((r) => r.type == rootType).firstOrNull;
    final rootId = root?.sectionId ?? stem.split('.').last.toUpperCase();
    final phase = rootType == 'D00SolutionBlueprint' || rootId == 'SBP' ? 2 : 3;
    var schema = 0;
    var inst = 0;
    SpecReviewAnnotationCounts? counts;
    if (doc != null && def != null) {
      try {
        schema = DocSpecsValidator(
          def.schema,
          tomSpecs: true,
        ).validateMarkdown(def.render(doc)).length;
      } on SbpRenderException {
        schema = 1;
      }
      inst = instance[name] ?? validateDocument(model, doc).length;
      counts = SpecReviewAnnotations(doc).counts();
    }
    final rounds = stepFoldersHolding(specRoot, stem, phase: phase);
    String? lastRound;
    DateTime? lastRoundAt;
    for (final r in rounds) {
      final at = lastChangeOf(p.join(specRoot, r));
      if (lastRound == null ||
          (at != null && (lastRoundAt == null || at.isAfter(lastRoundAt))) ||
          (at == lastRoundAt && r.compareTo(lastRound) > 0)) {
        lastRound = r;
        lastRoundAt = at;
      }
    }
    final gateName = phase == 2
        ? 'G2'
        : (gates.containsKey('G3.1') || !gates.containsKey('G3')
              ? 'G3.1'
              : 'G3');
    out.add(
      SpecDocumentStatus(
        name: name,
        file: p.relative(f.path, from: specRoot),
        rootId: rootId,
        phase: phase,
        decoded: doc != null,
        schemaFindings: schema,
        instanceFindings: inst,
        setFindings: setFindings[name] ?? 0,
        openQuestions: counts?.openQuestions ?? 0,
        comments: counts?.comments ?? 0,
        marks: counts?.marks ?? 0,
        openConflicts: counts?.openConflicts ?? 0,
        lastRound: lastRound,
        lastChange: lastChangeOf(f.path),
        gate: gates[gateName],
        gateName: gateName,
      ),
    );
  }
  out.sort((a, b) {
    if (a.phase != b.phase) return a.phase.compareTo(b.phase);
    return a.rootId.compareTo(b.rootId);
  });
  return SpecStatusReport(
    specRoot: _rootName(specRoot),
    documents: out,
    gates: gates,
  );
}

/// `tom_uam/tom_specs`: the spec root's folder with its parent.
String _rootName(String specRoot) {
  final abs = p.normalize(p.absolute(specRoot));
  return '${p.basename(p.dirname(abs))}/${p.basename(abs)}';
}

int? _phaseOfGate(String gate) {
  final m = RegExp(r'^G(\d+)').firstMatch(gate);
  return m == null ? null : int.parse(m.group(1)!);
}

String _day(DateTime t) => t.toIso8601String().substring(0, 10);
