/// The `tomspecs :spec-sync-report`, `:spec-backfill`, `:spec-prefill`,
/// `:spec-derive-fields`, `:spec-rename-id` and `:spec-prm-migrate` commands:
/// the document-set validation and the operations over a project's
/// specification documents (`tom_specs_model_rules.md` §9.7, the runtime's
/// `SpecDocumentSet`).
///
/// A set holding the release document `PRM` is checked with its Blueprint
/// as well (`releaseChecks`, `tom_specs_model_rules.md` §2.7): the
/// sync report lists those findings with the set's (`--at-gate` makes a
/// missing part of a defect detail a finding).
///
/// The documents of a set are given as files, `*.tomspecs.yaml` or SOM
/// Markdown; files of one root are fragments of one document and are
/// assembled. A document assembled from fragments, or read from Markdown, is
/// never written.
///
/// **A write never shows an intermediate state.** The new state of a
/// document is staged first: its YAML written to a temporary file and renamed
/// when complete, its Markdown rendition rendered beside it — in
/// `--stage-folder` when given (and kept there), else beside the document of
/// record (and removed once written: a step folder holds no copy of the
/// documents: it holds the step's own work). Only when
/// the stage is complete is it copied over the document of record and its
/// rendition (`<stem>.tomspecs.md` beside the YAML), each through a temporary
/// file and a rename.
///
/// **In a release** (`--prm`, `--change-items`, `--allow-released`; SOM
/// §11.9.3 *Release change marks*) the writing commands write their changes
/// as release change marks naming the change items, and the sections they
/// change accumulate them in their heading change ids
/// (`spec_release_options.dart`); a released or withdrawn release is refused.
///
/// Exit codes: `0` clean or nothing to write, `1` findings, `2` a usage error
/// or a refused set. `--json` prints the operation result's `toJson()` (a
/// refusal as `{"refused": …}`).
library;

import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:path/path.dart' as p;
import 'package:tom_som_dart_runtime/spec_checks.dart'
    show SecondaryKind, markSecondaryInPlace;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';

import 'backfill_review.dart';

import 'package:tom_aibuild_base/tom_aibuild_base.dart'
    show MdRelinkMapping, relinkMarkdown;

import 'rendition_guard.dart';
import 'spec_checks_cli.dart' show specDocumentRevision, specRootOf;
import 'spec_normalize.dart';
import 'spec_lint.dart';
import 'spec_load_cache.dart';
import 'spec_prm_migrate.dart';
import 'spec_release_options.dart';
import 'yaml_layout_merge.dart';
import 'spec_rendition_set.dart';

class _UsageError implements Exception {
  const _UsageError(this.message);
  final String message;
}

/// A refusal: printed, exit 2.
class _Refused implements Exception {
  const _Refused(this.json, this.message);
  final Map<String, Object?> json;
  final String message;
}

/// Called between staging a write and copying it over the document of
/// record, with the staged YAML's path; tests read the document of record
/// there. Null in normal runs.
typedef SpecStageHook = void Function(String stagedYaml, String record);

// ---------------------------------------------------------------------------
// The option sets — read by the README correspondence test.
// ---------------------------------------------------------------------------

void _common(ArgParser p, {bool pairs = true, bool dryRun = true}) {
  if (pairs) {
    p.addOption(
      'pairs',
      help: 'Only these pairs, by section id (FR,OR,…).',
      valueHelp: 'ids',
    );
  }
  if (dryRun) {
    p.addFlag(
      'dry-run',
      help: 'Show what would be written, write nothing.',
      negatable: false,
    );
  }
  p
    ..addFlag(
      'json',
      help: "Print the operation result's toJson() on stdout.",
      negatable: false,
    )
    ..addFlag(
      'help',
      abbr: 'h',
      help: 'Show usage information.',
      negatable: false,
    );
}

/// `--force`: write a rendition although it holds review annotations its
/// YAML lacks (rendition_guard.dart).
void _force(ArgParser p) => p.addFlag(
  'force',
  help:
      'Overwrite a rendition that holds answers, comments or replies its '
      'YAML lacks (they are lost); without it such a write is refused '
      '(renditionHoldsReview): import them first with :spec-import-answers.',
  negatable: false,
);

void _stage(ArgParser p) => p
  ..also(_force)
  ..addOption(
    'stage-folder',
    help:
        'Stage the new document and its rendition in this folder before it '
        'is copied over the document of record, and keep that copy there (its '
        'rendition relinked to the documents of record). Without it the stage '
        'lies beside the document of record and is removed; no step folder '
        'gets a copy.',
    valueHelp: 'dir',
  );

/// `:spec-sync-report` `<file>… [--pairs] [--at-gate] [--json]`.
ArgParser specSyncReportParser() => ArgParser()
  ..addFlag(
    'at-gate',
    help:
        "Check the release document's defect details as a gate does: a "
        'missing part is a finding, not an info entry.',
    negatable: false,
  )
  ..also((p) => _common(p, dryRun: false));

/// `:spec-backfill` `<file>… [--pairs] [--path] [--stage-folder]`
/// `[--prm] [--change-items] [--allow-released] [--dry-run] [--json]`.
ArgParser specBackfillParser() => ArgParser()
  ..addOption(
    'path',
    help: 'Only the findings at or below this Blueprint path.',
    valueHelp: 'path',
  )
  ..also(_stage)
  ..also(addReleaseOptions)
  ..also(_common);

/// `:spec-prefill` `<file>… --root [--target] [--pairs] [--stage-folder]`
/// `[--dry-run] [--json]`.
ArgParser specPrefillParser() => ArgParser()
  ..addOption(
    'root',
    help: 'The Phase 3 root to fill, a type name or section id (RSP).',
    valueHelp: 'root',
  )
  ..addOption(
    'target',
    help:
        "The document's file (*.tomspecs.yaml), created when missing; "
        'default the set\'s document of the root.',
    valueHelp: 'file',
  )
  ..also(_stage)
  ..also(addReleaseOptions)
  ..also(_common);

/// `:spec-derive-fields` `<file> [--unmarked] [--author] [--at]`
/// `[--stage-folder] [--dry-run] [--json]`.
ArgParser specDeriveFieldsParser() => ArgParser()
  ..addFlag(
    'unmarked',
    help: 'Write plain values instead of review marks (a new document).',
    negatable: false,
  )
  ..addOption(
    'author',
    help: 'The review member the marks are attributed to.',
    valueHelp: 'id',
  )
  ..addOption(
    'at',
    help: 'The change time the marks record (2026-11-07T14:05+01:00).',
    valueHelp: 'time',
  )
  ..also(_stage)
  ..also(addReleaseOptions)
  ..also((p) => _common(p, pairs: false));

/// `:spec-normalize` `<file>… [--worklist <file.md>] [--stage-folder]`
/// `[--dry-run] [--json]`.
ArgParser specNormalizeParser() => ArgParser()
  ..addOption(
    'worklist',
    help:
        'Write what the normalizer leaves (bold lines heading no paragraph, '
        'code spans with spaces inside, …) to this Markdown file.',
    valueHelp: 'file.md',
  )
  ..also(_stage)
  ..also((p) => _common(p, pairs: false));

/// `:spec-lint` `<file>… [--config <.markdownlint-cli2.yaml>]`
/// `[--markdownlint <command>] [--spec-root <dir>] [--strict] [--json]`.
ArgParser specLintParser() => ArgParser()
  ..addOption(
    'spec-root',
    help:
        "The spec root whose checks/placeholders.yaml adds placeholder "
        'markers. Default: the nearest folder above the first document '
        'holding checks/.',
    valueHelp: 'dir',
  )
  ..addFlag(
    'strict',
    help: 'A placeholder left in a value makes the exit code 1.',
    negatable: false,
  )
  ..addOption(
    'config',
    help:
        'The shared markdownlint configuration whose rules the values are '
        'held to. Default: the nearest $kSharedLintConfigName above the '
        'first document.',
    valueHelp: 'file',
  )
  ..addOption(
    'markdownlint',
    help: 'The command that runs markdownlint-cli2.',
    defaultsTo: 'npx --yes markdownlint-cli2',
    valueHelp: 'command',
  )
  ..also((p) => _common(p, pairs: false, dryRun: false));

/// `:spec-rename-id` `<file>… --from --to [--shared-ok] [--product]`
/// `[--dry-run] [--json]`.
ArgParser specRenameIdParser() => ArgParser()
  ..addOption('from', help: 'The section id to rename.', valueHelp: 'id')
  ..addOption('to', help: 'Its new id.', valueHelp: 'id')
  ..addFlag(
    'shared-ok',
    help:
        'Rename a section the shared sections register declares shared: our '
        "register entry is updated and the partner's candidate planned.",
    negatable: false,
  )
  ..addOption(
    'product',
    help:
        "Our product, for the partner's candidate; default the set's release "
        "document's.",
    valueHelp: 'id',
  )
  ..also(addReleaseOptions)
  ..also(_force)
  ..also((p) => _common(p, pairs: false));

/// `:spec-prm-migrate`: `--blueprint`, `--detail` (repeatable), `--prm`,
/// `--expected-revision`, `--stage-folder`, `--dry-run`, `--json`.
ArgParser specPrmMigrateParser() => ArgParser()
  ..addOption(
    'blueprint',
    help: 'The Solution Blueprint (*.tomspecs.yaml) the fields move out of.',
    valueHelp: 'file',
  )
  ..addMultiOption(
    'detail',
    help:
        'A detail document of the Blueprint holding the same fields (the '
        'Delivery Roadmap); repeatable.',
    valueHelp: 'file',
  )
  ..addOption(
    'prm',
    help:
        'The release document (*.tomspecs.yaml) the values move into; '
        'created with its release part when missing.',
    valueHelp: 'file',
  )
  ..addOption(
    'expected-revision',
    help:
        "The Blueprint's revision (sha256 of its bytes, hex) as last read; "
        'refused when it moved since.',
    valueHelp: 'rev',
  )
  ..also(_stage)
  ..also((p) => _common(p, pairs: false));

extension on ArgParser {
  void also(void Function(ArgParser) f) => f(this);
}

// ---------------------------------------------------------------------------
// The commands
// ---------------------------------------------------------------------------

/// `:spec-sync-report`: the document-set validation; writes nothing.
Future<int> runSpecSyncReport(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) => _run(
  'spec-sync-report <file>…',
  'The document-set validation of the documents given; writes nothing.',
  specSyncReportParser(),
  arguments,
  out,
  err,
  (r, o) {
    final set = _Set.load(r.rest);
    final report = syncReport(set.set, pairs: _pairs(r));
    // A set holding a release document: its checks with the Blueprint
    // (`tom_specs_model_rules.md` §2.7), listed with the set's findings.
    final release = releaseChecks(set.set, atGate: r.flag('at-gate'));
    final clean = report.clean && release.every((f) => f.isInfo);
    if (r.flag('json')) {
      final json = report.toJson();
      json['releaseFindings'] = [for (final f in release) f.toJson()];
      json['countsByCode'] = [
        ...json['countsByCode'] as List,
        for (final c in SpecReleaseFindingCode.values)
          if (release.any((f) => f.code == c))
            [c.name, release.where((f) => f.code == c).length],
      ];
      json['clean'] = clean;
      o.writeln(jsonEncode(json));
    } else {
      for (final f in report.findings) {
        o.writeln(
          '${f.isInfo ? 'INFO' : 'FINDING'}  ${f.code.name} ${f.pair} '
          '${f.blueprint.path}'
          '${(f.blueprint.field ?? f.detail.field) == null ? '' : ' ${f.blueprint.field ?? f.detail.field}'}'
          ' (${f.resolution.name})',
        );
      }
      for (final e in report.documentFindings.entries) {
        for (final v in e.value) {
          o.writeln('DOCUMENT ${e.key} ${v.code.name} ${v.path}');
        }
      }
      for (final f in release) {
        o.writeln(
          'RELEASE ${f.isInfo ? 'INFO' : 'FINDING'}  ${f.code.name} '
          '${f.path}${f.field == null ? '' : ' ${f.field}'}'
          '${f.concerns == null ? '' : ' (${f.concerns})'}: ${f.message}',
        );
      }
      for (final n in report.notStarted) {
        o.writeln('NOT STARTED $n');
      }
      o.writeln(
        'sync-report: ${report.findings.length + release.length} '
        'finding(s), ${clean ? 'clean' : 'not clean'}',
      );
    }
    return clean ? 0 : 1;
  },
);

/// `:spec-backfill`: the Phase 3 documents' values into the Blueprint.
Future<int> runSpecBackfill(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
  SpecStageHook? onStaged,
}) => _run(
  'spec-backfill <file>…',
  "Carry each Phase 3 document's values into the Blueprint, as plain values.",
  specBackfillParser(),
  arguments,
  out,
  err,
  (r, o) {
    final set = _Set.load(r.rest);
    final dryRun = r.flag('dry-run');
    final SpecBackfillResult result;
    try {
      result = backfill(
        set.set,
        pairs: _pairs(r),
        path: r.option('path'),
        dryRun: dryRun,
        changes: _release(r),
      );
    } on SpecBackfillError catch (x) {
      throw _Refused({'refused': x.toJson()}, '$x');
    }
    final name = set.set.nameOf(set.set.blueprintRoot!)!;
    // The citations of the Blueprint the carried text now makes are rewritten
    // before the write; the other mentions and the sections to reread are
    // listed (backfill_review.dart).
    final review = reviewBackfill(result, name);
    final write = result.changes.isNotEmpty && !dryRun;
    if (write) {
      set.write(name, result.blueprint, r.option('stage-folder'), onStaged);
    }
    if (r.flag('json')) {
      o.writeln(jsonEncode({...result.toJson(), 'review': review.toJson()}));
    } else {
      for (final c in result.changes) {
        o.writeln(
          'CHANGE   ${c.kind} ${c.pair} ${c.path}'
          '${c.field == null ? '' : ' ${c.field}'}',
        );
      }
      for (final l in result.left) {
        o.writeln(
          'LEFT     ${l.finding.code.name} ${l.finding.pair} (${l.reason})',
        );
      }
      for (final w in review.rewritten) {
        o.writeln(
          'REWROTE  ${w.path}${w.field == null ? '' : ' ${w.field}'}: '
          '${w.count} citation(s) of the Blueprint by its file',
        );
      }
      for (final m in review.selfReferences) {
        o.writeln(
          'SELFREF  ${m.path}${m.field == null ? '' : ' ${m.field}'}: '
          '${m.excerpt}',
        );
      }
      for (final p in review.reread) {
        o.writeln('REREAD   $p');
      }
      o.writeln(
        'backfill: ${result.changes.length} change(s), '
        '${result.left.length} left, '
        '${review.selfReferences.length} self-reference(s) to reword, '
        '${review.reread.length} section(s) to reread; '
        '${write
            ? 'wrote ${set.fileOf(name)}'
            : dryRun
            ? 'dry run, nothing written'
            : 'nothing to write'}',
      );
    }
    return result.left.any((l) => !l.finding.isInfo) ? 1 : 0;
  },
);

/// `:spec-prefill`: a Phase 3 document started from the Blueprint.
Future<int> runSpecPrefill(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
  SpecStageHook? onStaged,
}) => _run(
  'spec-prefill <file>… --root <root>',
  'Start a Phase 3 document from the Blueprint: every pair it holds nothing '
      'of yet filled once.',
  specPrefillParser(),
  arguments,
  out,
  err,
  (r, o) {
    final rootArg = r.option('root');
    if (rootArg == null) throw const _UsageError('--root is required');
    final root = somSpecModel.roots
        .where((x) => x.type == rootArg || x.sectionId == rootArg)
        .firstOrNull;
    if (root == null) {
      throw _UsageError('--root $rootArg names no root of the model');
    }
    final target = r.option('target');
    final files = [...r.rest];
    if (target != null &&
        File(target).existsSync() &&
        !files.contains(target)) {
      files.add(target);
    }
    final set = _Set.load(files);
    final existing = set.set.nameOf(root.type);
    if (target != null) {
      if (!target.endsWith('.tomspecs.yaml')) {
        throw const _UsageError('--target names a *.tomspecs.yaml file');
      }
      final name = target.split('/').last;
      if (File(target).existsSync() && set.set.rootOf(name) != root.type) {
        throw _Refused({
          'refused': {'code': 'rootMismatch', 'file': target},
        }, '$target is no document of ${root.type}');
      }
      if (existing != null && existing != name) {
        throw _Refused({
          'refused': {'code': 'rootTaken', 'document': existing},
        }, 'the set holds ${root.type} as $existing already');
      }
    } else if (existing == null) {
      throw const _UsageError(
        'the set holds no document of the root: name the new one with '
        '--target',
      );
    }
    final SpecPrefillResult result;
    try {
      result = prefill(
        set.set,
        root.type,
        name: target?.split('/').last,
        pairs: _pairs(r),
        changes: _release(r),
      );
    } on SpecPrefillError catch (x) {
      throw _Refused({
        'refused': {'code': x.code, 'message': x.message},
      }, '$x');
    }
    final dryRun = r.flag('dry-run');
    final wrote =
        result.filledPairs.isNotEmpty || result.derived.changes.isNotEmpty;
    if (wrote && !dryRun) {
      if (target != null) set.files[result.name] = [target];
      set.write(
        result.name,
        result.document,
        r.option('stage-folder'),
        onStaged,
        rootType: root.type,
      );
    }
    if (r.flag('json')) {
      o.writeln(jsonEncode(result.toJson()));
    } else {
      for (final p in result.filledPairs) {
        o.writeln('FILLED   $p');
      }
      for (final p in result.skippedPairs) {
        o.writeln('SKIPPED  $p (its anchor holds a value)');
      }
      for (final f in result.findings) {
        o.writeln('FINDING  ${f.code.name} ${f.path}');
      }
      o.writeln(
        'prefill: ${result.filledPairs.length} pair(s) filled, '
        '${result.findings.length} finding(s); '
        '${wrote && !dryRun
            ? 'wrote ${target ?? set.fileOf(result.name)}'
            : dryRun
            ? 'dry run, nothing written'
            : 'nothing to write'}',
      );
    }
    return result.findings.isEmpty ? 0 : 1;
  },
);

/// `:spec-derive-fields`: the derived places of one document.
Future<int> runSpecDeriveFields(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
  SpecStageHook? onStaged,
}) => _run(
  'spec-derive-fields <file>',
  'Derive the derived places of one document: as review marks, or plain '
      'with --unmarked.',
  specDeriveFieldsParser(),
  arguments,
  out,
  err,
  (r, o) {
    if (r.rest.length != 1) {
      throw const _UsageError('give exactly one document');
    }
    final set = _Set.load(r.rest, single: true);
    final name = set.set.names.single;
    final dryRun = r.flag('dry-run');
    final result = deriveFields(
      somSpecModel,
      set.set[name]!,
      marked: !r.flag('unmarked'),
      author: r.option('author'),
      at: r.option('at'),
      dryRun: dryRun,
      changes: _release(r, author: r.option('author'), at: r.option('at')),
    );
    final write = result.changes.isNotEmpty && !dryRun;
    if (write) {
      set.write(name, result.document, r.option('stage-folder'), onStaged);
    }
    if (r.flag('json')) {
      o.writeln(jsonEncode(result.toJson()));
    } else {
      for (final c in result.changes) {
        o.writeln('CHANGE   ${c.toJson()['kind']} ${c.toJson()['path']}');
      }
      for (final u in result.unresolved) {
        o.writeln('UNRESOLVED ${u.code.name} ${u.path}');
      }
      o.writeln(
        'derive-fields: ${result.changes.length} change(s), '
        '${result.unresolved.length} unresolved; '
        '${write
            ? 'wrote ${set.fileOf(name)}'
            : dryRun
            ? 'dry run, nothing written'
            : 'nothing to write'}',
      );
    }
    return result.unresolved.isEmpty ? 0 : 1;
  },
);

/// `:spec-normalize`: the one-time normalization pass (SOM §11.3,
/// *Markdown inside a value*). Each document is read, its provenance notes
/// written in the reading notation (`:spec-mark-secondary --kinds
/// provenance`), its review flags as comment marks and every Markdown value
/// in its canonical form, and written through the staged write, document and
/// rendition together — plain, never as change marks, in a release in work
/// too: a normalization is no edit. What it cannot do is the worklist.
Future<int> runSpecNormalize(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
  SpecStageHook? onStaged,
}) => _run(
  'spec-normalize <doc.tomspecs.yaml>…',
  'Write every value of the documents in its canonical form, the provenance '
      'notes in the reading notation and the review flags as comment marks; '
      'list what is left as a worklist.',
  specNormalizeParser(),
  arguments,
  out,
  err,
  (r, o) {
    if (r.rest.isEmpty) throw const _UsageError('give the documents');
    final dryRun = r.flag('dry-run');
    final reports = <Map<String, Object?>>[];
    final worklists = <String, List<SpecNormalizeWork>>{};
    final refused = <String>[];
    var changed = false;
    for (final path in r.rest) {
      if (!path.endsWith('.tomspecs.yaml')) {
        throw _UsageError('$path is no *.tomspecs.yaml');
      }
      final file = File(path);
      if (!file.existsSync()) throw _UsageError('no such file: $path');
      final text = file.readAsStringSync();
      final root = _Set._yamlRoot(text);
      if (root == null) throw _UsageError('$path names no root of the model');
      // 1. The provenance notes, in the reading notation, over the YAML text.
      final marked = markSecondaryInPlace(
        text,
        _Set._tree(root.type),
        kinds: const {SecondaryKind.provenance},
      );
      if (!marked.verified) {
        throw _Refused(
          {
            'refused': {'code': 'verification', 'file': path},
          },
          'the provenance notes of $path do not read back: '
          '${marked.failures.join('; ')}',
        );
      }
      final provenance = marked.changesOf(SecondaryKind.provenance);
      // 2. The review flags and the canonical form, value by value.
      final set = _Set.load(
        [path],
        single: true,
        textOf: {if (marked.changedValues > 0) path: marked.text},
      );
      final name = set.set.names.single;
      final result = normalizeSpecDocument(somSpecModel, set.set[name]!);
      final counts = {...result.counts, 'provenance': provenance.length};
      final any = provenance.isNotEmpty || result.changes.isNotEmpty;
      changed = changed || any;
      var write = any && !dryRun;
      Map<String, Object?>? refusal;
      if (write) {
        // A batch pass: a refused document is reported, the others go on.
        try {
          set.write(name, result.document, r.option('stage-folder'), onStaged);
        } on _Refused catch (x) {
          write = false;
          refusal = x.json['refused'] as Map<String, Object?>?;
          refused.add(path);
          if (!r.flag('json')) o.writeln('REFUSED  ${x.message}');
        }
      }
      worklists[path] = result.worklist;
      reports.add({
        'file': path,
        'written': write,
        'refused': ?refusal,
        'counts': counts,
        'provenance': [
          for (final c in provenance) {'value': c.value, 'line': c.line},
        ],
        ...result.toJson()..remove('counts'),
      });
      if (!r.flag('json')) {
        o.writeln(
          '$path: ${[for (final c in kSpecNormalizeCases)
            if ((counts[c] ?? 0) > 0) '$c ${counts[c]}'].join(', ').ifEmpty('no change')}; '
          'worklist ${result.worklist.length}; '
          '${write
              ? 'written'
              : dryRun && any
              ? 'dry run, nothing written'
              : 'nothing to write'}',
        );
        for (final c in provenance.take(20)) {
          o.writeln('CHANGE   provenance ${c.value} (line ${c.line})');
        }
        for (final c in result.changes.take(50)) {
          final at = c.field == null ? c.path : '${c.path} / ${c.field}';
          o.writeln('CHANGE   ${c.cases.join(',')} $at');
        }
        if (result.changes.length > 50) {
          o.writeln(
            'CHANGE   … ${result.changes.length - 50} more (--json lists '
            'them)',
          );
        }
        for (final w in result.worklist) {
          final at = w.field == null ? w.path : '${w.path} / ${w.field}';
          o.writeln('WORK     ${w.kind} $at line ${w.line}: ${w.text.trim()}');
        }
      }
    }
    final worklist = r.option('worklist');
    if (worklist != null) {
      File(worklist)
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(renderSpecNormalizeWorklist(worklists));
    }
    if (r.flag('json')) {
      o.writeln(jsonEncode({'documents': reports}));
    }
    if (refused.isNotEmpty) {
      if (!r.flag('json')) {
        o.writeln(
          'REFUSED  ${refused.length} document(s) not written, their '
          'renditions hold review annotations: ${refused.join(', ')}',
        );
      }
      return 2;
    }
    final left = worklists.values.any((w) => w.isNotEmpty);
    return left || (dryRun && changed) ? 1 : 0;
  },
);

/// `:spec-lint`: a document's values checked against the shared lint rules
/// (SOM §11.1, §11.3): every Markdown value in its canonical form, MD024 and
/// MD041 left out, each finding named by its document path; and the
/// placeholders left in values (`TBD`, `TODO`, …, plus the project's
/// `checks/placeholders.yaml`) as warnings. Exit 0 when no value has a
/// finding, 1 when one has (or, with `--strict`, a placeholder), 2 when
/// markdownlint-cli2 cannot run.
Future<int> runSpecLint(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) => _run(
  'spec-lint <doc.tomspecs.yaml>…',
  "Check a document's values against the shared Markdown lint rules "
      '(MD024 left out), each finding named by its document path.',
  specLintParser(),
  arguments,
  out,
  err,
  (r, o) {
    if (r.rest.isEmpty) throw const _UsageError('give the documents');
    final configFile = r.option('config') != null
        ? File(r.option('config')!)
        : findSharedLintConfig(File(r.rest.first).parent.path);
    if (configFile == null || !configFile.existsSync()) {
      throw _UsageError(
        'no $kSharedLintConfigName above ${r.rest.first}; give --config',
      );
    }
    final config = specLintConfig(configFile.readAsStringSync());
    final command = r
        .option('markdownlint')!
        .split(' ')
        .where((x) => x.isNotEmpty)
        .toList();
    final markersFile = File(
      '${specRootOf(r.rest.first, r.option('spec-root'))}/checks/'
      'placeholders.yaml',
    );
    final SpecPlaceholderMarkers markers;
    try {
      markers = markersFile.existsSync()
          ? SpecPlaceholderMarkers.parse(markersFile.readAsStringSync())
          : SpecPlaceholderMarkers();
    } on FormatException catch (x) {
      throw _UsageError(x.message);
    }
    final reports = <Map<String, Object?>>[];
    var any = false;
    for (final path in r.rest) {
      if (!path.endsWith('.tomspecs.yaml')) {
        throw _UsageError('$path is no *.tomspecs.yaml');
      }
      final set = _Set.load([path], single: true);
      final doc = set.set[set.set.names.single]!;
      final values = specLintValues(somSpecModel, doc);
      final findings = _lintValues(values, config, command, path);
      final placeholders = specPlaceholders(doc, markers);
      any =
          any ||
          findings.isNotEmpty ||
          (r.flag('strict') && placeholders.isNotEmpty);
      reports.add({
        'file': path,
        'values': values.length,
        'findings': [for (final f in findings) f.toJson()],
        'placeholders': [for (final x in placeholders) x.toJson()],
      });
      if (!r.flag('json')) {
        o.writeln(
          '$path: ${values.length} values, '
          '${findings.isEmpty ? 'no finding' : '${findings.length} '
                    'finding${findings.length == 1 ? '' : 's'}'}, '
          '${placeholders.isEmpty ? 'no placeholder' : '${placeholders.length} '
                    'placeholder${placeholders.length == 1 ? '' : 's'}'}',
        );
        for (final f in findings) {
          o.writeln('FINDING  $f');
        }
        for (final x in placeholders) {
          o.writeln('PLACEHOLDER $x');
        }
      }
    }
    if (r.flag('json')) o.writeln(jsonEncode({'documents': reports}));
    return any ? 1 : 0;
  },
);

/// Writes [values] to a scratch folder, one file each, with [config] beside
/// them, runs [command] over them there and answers its findings.
List<SpecLintFinding> _lintValues(
  List<SpecLintValue> values,
  String config,
  List<String> command,
  String document,
) {
  if (values.isEmpty) return const [];
  final dir = Directory.systemTemp.createTempSync('tomspecs_spec_lint');
  try {
    File('${dir.path}/.markdownlint-cli2.jsonc').writeAsStringSync(config);
    for (var i = 0; i < values.length; i++) {
      File('${dir.path}/${specLintFileName(i)}')
          .writeAsStringSync(specLintFileText(values[i]));
    }
    final ProcessResult result;
    try {
      result = Process.runSync(
        command.first,
        [...command.skip(1), '*.md'],
        workingDirectory: dir.path,
        runInShell: Platform.isWindows,
      );
    } on ProcessException catch (x) {
      throw _Refused({
        'refused': {'code': 'markdownlintMissing', 'command': command},
      }, 'markdownlint-cli2 does not run (${command.join(' ')}): ${x.message}');
    }
    final output = '${result.stdout}\n${result.stderr}';
    if (result.exitCode != 0 && result.exitCode != 1) {
      throw _Refused(
        {
          'refused': {
            'code': 'markdownlintFailed',
            'file': document,
            'exitCode': result.exitCode,
          },
        },
        'markdownlint-cli2 failed on $document (exit ${result.exitCode}): '
        '${output.trim()}',
      );
    }
    return parseMarkdownlintOutput(output, values);
  } finally {
    dir.deleteSync(recursive: true);
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

/// `:spec-rename-id`: a section id renamed in every document of the set.
Future<int> runSpecRenameId(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) => _run(
  'spec-rename-id <file>… --from <id> --to <id>',
  'Rename a section id in every document of the set at once.',
  specRenameIdParser(),
  arguments,
  out,
  err,
  (r, o) {
    final from = r.option('from'), to = r.option('to');
    if (from == null || to == null) {
      throw const _UsageError('--from and --to are required');
    }
    final set = _Set.load(r.rest);
    final shared = _sharedTouching(set.set, from);
    if (shared.isNotEmpty && !r.flag('shared-ok')) {
      throw _Refused(
        {
          'refused': {
            'code': 'shared',
            'id': from,
            'sections': [for (final (_, e) in shared) e.id],
          },
        },
        '$from is in a shared section (${shared.map((x) => x.$2.id).join(', ')}): '
        'its partner compares by section id; --shared-ok renames it and plans '
        "the partner's candidate",
      );
    }
    final List<SpecRenameChange> changes;
    try {
      changes = renameId(set.set, from, to, changes: _release(r));
    } on SpecRenameError catch (x) {
      throw _Refused({
        'refused': {'code': 'exists', 'documents': x.documents},
      }, x.message);
    }
    final changed = {for (final c in changes) c.document};

    // A shared section renamed: our register entry follows, the partner gets
    // a candidate to rename its copy; until it does, the check says
    // oneSided.
    final registerChanges = <Map<String, Object?>>[];
    final plan = <Map<String, Object?>>[];
    String? product = r.option('product');
    if (product == null) {
      try {
        product = SpecRelease.read(set.set)?.release.product;
      } on SpecDocumentSetError {
        product = null;
      }
    }
    for (final (name, e) in shared) {
      final local = e.localSection ?? '';
      final renamed = [
        for (final seg in local.split('/')) seg == from ? to : seg,
      ].join('/');
      if (renamed != local) {
        set.set[name]!.setFormField(e.formPath, 'localSection', renamed);
        changed.add(name);
        registerChanges.add({
          'document': name,
          'section': e.id,
          'field': 'localSection',
          'old': local,
          'new': renamed,
        });
      }
      plan.add({
        'quest': e.partnerProduct,
        'product': e.partnerProduct,
        'kind': 'candidate',
        'category': 'aRequest',
        'title':
            'Rename $from to $to in the shared section '
            '${e.partnerSection ?? e.id}',
        'body':
            '${product ?? 'The partner'} renamed the section id $from to $to '
            'in the shared section ${e.id} ($local). Rename it in your copy '
            '(${e.partnerSection ?? '-'}) with tomspecs :spec-rename-id --from '
            '$from --to $to --shared-ok, and point your register entry\'s '
            'partnerSection at $renamed. Until then the cross-product check '
            'reports oneSided.',
        'spec': 'tomspecs:${product ?? '?'}#${e.id}',
        'section': e.id,
        'rename': {'from': from, 'to': to},
      });
    }
    final dryRun = r.flag('dry-run');
    if (!dryRun) {
      // Every rendition first: one refused leaves the set as it was.
      for (final name in set.set.names) {
        if (changed.contains(name)) set.guardRendition(name);
      }
      for (final name in set.set.names) {
        if (changed.contains(name)) {
          set.write(name, set.set[name]!, null, null);
        }
      }
    }
    if (r.flag('json')) {
      o.writeln(
        jsonEncode({
          'changes': [for (final c in changes) c.toJson()],
          if (shared.isNotEmpty) ...{
            'register': registerChanges,
            'plan': {'format': 'sync-plan', 'formatVersion': 1, 'create': plan},
          },
        }),
      );
    } else {
      for (final c in changes) {
        o.writeln(
          'CHANGE   ${c.document} ${c.kind} ${c.path}'
          '${c.field == null ? '' : ' ${c.field}'}',
        );
      }
      for (final c in registerChanges) {
        o.writeln(
          'REGISTER ${c['document']} ${c['section']} localSection '
          '${c['old']} → ${c['new']}',
        );
      }
      for (final e in plan) {
        o.writeln('PLAN     ${e['product']}: ${e['title']}');
      }
      o.writeln(
        'rename-id: ${changes.length} change(s) in ${changed.length} '
        'document(s); ${dryRun
            ? 'dry run, nothing written'
            : changed.isEmpty
            ? 'nothing to write'
            : 'written'}',
      );
    }
    return 0;
  },
);

/// `:spec-prm-migrate`: the deprecated release fields of the Blueprint and
/// its detail documents moved into a release document (`PRM`).
Future<int> runSpecPrmMigrate(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
  SpecStageHook? onStaged,
}) => _run(
  'spec-prm-migrate --blueprint <file> [--detail <file>…] --prm <file>',
  "Move the Blueprint's deprecated release fields into a release document "
      '(PRM), and list the texts a person moves.',
  specPrmMigrateParser(),
  arguments,
  out,
  err,
  (r, o) {
    final blueprint = r.option('blueprint');
    final prmPath = r.option('prm');
    if (blueprint == null || prmPath == null) {
      throw const _UsageError('--blueprint and --prm are required');
    }
    if (r.rest.isNotEmpty) {
      throw _UsageError('unexpected arguments: ${r.rest.join(' ')}');
    }
    for (final f in [blueprint, prmPath, ...r.multiOption('detail')]) {
      if (!f.endsWith('.tomspecs.yaml')) {
        throw _UsageError('$f is no *.tomspecs.yaml file');
      }
    }
    final expected = r.option('expected-revision');
    if (expected != null && File(blueprint).existsSync()) {
      final actual = specDocumentRevision(File(blueprint).readAsStringSync());
      if (actual != expected) {
        throw _Refused({
          'refused': {
            'code': 'revisionConflict',
            'file': blueprint,
            'expected': expected,
            'actual': actual,
          },
        }, '$blueprint moved since revision $expected');
      }
    }
    final prmExists = File(prmPath).existsSync();
    final set = _Set.load([
      blueprint,
      ...r.multiOption('detail'),
      if (prmExists) prmPath,
    ]);
    final bpName = blueprint.split('/').last;
    if (set.set.rootOf(bpName) != 'D00SolutionBlueprint') {
      throw _Refused({
        'refused': {'code': 'rootMismatch', 'file': blueprint},
      }, '$blueprint is no Solution Blueprint');
    }
    const prmRoot = 'D14ProductReleaseManagement';
    final prmName = prmPath.split('/').last;
    if (prmExists && set.set.rootOf(prmName) != prmRoot) {
      throw _Refused({
        'refused': {'code': 'rootMismatch', 'file': prmPath},
      }, '$prmPath is no release document (PRM)');
    }
    final prm = prmExists ? set.set[prmName]! : SpecDocument();
    final sources = {
      for (final n in set.set.names)
        if (n != prmName) n: set.set[n]!,
    };
    final result = migrateReleaseFields(somSpecModel, sources, prm);

    final dryRun = r.flag('dry-run');
    final written = <String>[];
    if (!dryRun) {
      final stage = r.option('stage-folder');
      // Every rendition first: one refused leaves the set as it was.
      if (result.prmChanged && set.files.containsKey(prmName)) {
        set.guardRendition(prmName, rootType: prmRoot);
      }
      for (final name in result.changedSources) {
        if (sources.containsKey(name)) set.guardRendition(name);
      }
      // The release document first: a value is in its new home before it
      // leaves the old one.
      if (result.prmChanged) {
        set.files[prmName] = [prmPath];
        set.write(prmName, prm, stage, onStaged, rootType: prmRoot);
        written.add(prmPath);
      }
      for (final name in sources.keys) {
        if (!result.changedSources.contains(name)) continue;
        set.write(name, sources[name]!, stage, onStaged);
        written.add(set.fileOf(name)!);
      }
    }
    if (r.flag('json')) {
      o.writeln(
        jsonEncode({...result.toJson(), 'dryRun': dryRun, 'written': written}),
      );
    } else {
      for (final m in result.moved) {
        o.writeln('MOVED    ${m.document} ${m.path} ${m.field} -> ${m.to}');
      }
      for (final m in result.dropped) {
        o.writeln(
          'DROPPED  ${m.document} ${m.path} ${m.field} '
          '(history is in the change reports and git): ${m.value}',
        );
      }
      for (final m in result.conflicts) {
        o.writeln(
          'CONFLICT ${m.document} ${m.path} ${m.field} = ${m.value}; '
          '${m.to} holds ${m.prmValue} (both kept)',
        );
      }
      for (final t in result.featureScopes) {
        o.writeln(
          'SCOPE    ${t.document} ${t.path}: move what a release delivers '
          'into its PRM',
        );
      }
      for (final t in result.freeTextDependencies) {
        o.writeln(
          'DEPENDS  ${t.document} ${t.path} ${t.field}: ${t.text} '
          '(a dependency change goes into dependencyChanges)',
        );
      }
      for (final m in result.revisionsLeft) {
        o.writeln(
          'REVISION ${m.document} ${m.path} ${m.field} = ${m.value}: left, the '
          'revision entry would lack a version, a date or an author',
        );
      }
      if (result.releaseFieldsEmpty.isNotEmpty) {
        o.writeln(
          'RELEASE  $prmPath: fill ${result.releaseFieldsEmpty.join(', ')}',
        );
      }
      o.writeln(
        'prm-migrate: ${result.moved.length} moved, '
        '${result.dropped.length} dropped, '
        '${result.conflicts.length} conflict(s), '
        '${result.featureScopes.length + result.freeTextDependencies.length} '
        'text(s) for a person, '
        '${result.revisionsLeft.length} revision value(s) left; '
        '${dryRun
            ? 'dry run, nothing written'
            : written.isEmpty
            ? 'nothing to write'
            : 'wrote ${written.join(', ')}'}',
      );
    }
    return result.conflicts.isEmpty ? 0 : 1;
  },
);

// ---------------------------------------------------------------------------
// Shared
// ---------------------------------------------------------------------------

Future<int> _run(
  String usage,
  String what,
  ArgParser parser,
  List<String> arguments,
  StringSink? out,
  StringSink? err,
  int Function(ArgResults, StringSink) body,
) async {
  final o = out ?? stdout;
  final e = err ?? stderr;
  ArgResults? results;
  try {
    try {
      results = parser.parse(arguments);
    } on FormatException catch (x) {
      throw _UsageError(x.message);
    }
    if (results.flag('help')) {
      o
        ..writeln('Usage: tomspecs :$usage [options]')
        ..writeln()
        ..writeln(what)
        ..writeln()
        ..writeln(parser.usage);
      return 0;
    }
    renditionGuardForce =
        parser.options.containsKey('force') && results.flag('force');
    return body(results, o);
  } on _UsageError catch (x) {
    e
      ..writeln('error: ${x.message}')
      ..writeln('Usage: tomspecs :$usage [options]')
      ..writeln(parser.usage);
    return 2;
  } on _Refused catch (x) {
    if (results?.flag('json') ?? false) {
      o.writeln(jsonEncode(x.json));
    }
    e.writeln('refused: ${x.message}');
    return 2;
  } on SpecDocumentSetError catch (x) {
    if (results?.flag('json') ?? false) {
      o.writeln(jsonEncode({'refused': x.toJson()}));
    }
    e.writeln('refused: ${x.message}');
    return 2;
  } on SpecReleaseOptionError catch (x) {
    e
      ..writeln('error: ${x.message}')
      ..writeln('Usage: tomspecs :$usage [options]')
      ..writeln(parser.usage);
    return 2;
  } on SpecChangeRefusal catch (x) {
    if (results?.flag('json') ?? false) {
      o.writeln(jsonEncode({'refused': x.toJson()}));
    }
    e.writeln('refused: ${x.message}');
    return 2;
  }
}

/// The write context of the release options of [r] (`--prm`,
/// `--change-items`, `--allow-released`): null when the writes are plain.
SpecChangeContext? _release(ArgResults r, {String? author, String? at}) =>
    specReleaseContext(
      somSpecModel,
      prmPath: r.option('prm'),
      changeItems: r.option('change-items'),
      allowReleased: r.flag('allow-released'),
      author: author,
      at: at,
    );

Set<String>? _pairs(ArgResults r) {
  final v = r.option('pairs');
  if (v == null) return null;
  return {
    for (final p in v.split(','))
      if (p.trim().isNotEmpty) p.trim(),
  };
}

/// The documents of a run: the set, each document's files, and what a write
/// keeps of each (the YAML's text, model version and review pass).
class _Set {
  _Set(this.set, this.files, this.decoded, this.texts);

  final SpecDocumentSet set;

  /// Document name → the files it was read from.
  final Map<String, List<String>> files;

  /// Document name → its YAML contents (null for Markdown).
  final Map<String, SpecYamlContents?> decoded;

  /// Document name → the YAML text it was read from (absent for Markdown).
  final Map<String, String> texts;

  static _Set load(
    List<String> paths, {
    bool single = false,
    Map<String, String> textOf = const {},
  }) {
    if (paths.isEmpty) throw const _UsageError('give the documents');
    final model = somSpecModel;
    final fragments = <String, SpecDocument>{};
    final byName = <String, String>{};
    final decoded = <String, SpecYamlContents?>{};
    final texts = <String, String>{};
    for (final path in paths) {
      final file = File(path);
      if (!file.existsSync()) throw _UsageError('no such file: $path');
      // [textOf] gives a path's text when a step before the load rewrote it.
      final text = textOf[path] ?? file.readAsStringSync();
      final name = path.split('/').last;
      byName[name] = path;
      if (path.endsWith('.md')) {
        final import = SpecDocument.fromMarkdown(text, model);
        fragments[name] = import.document;
        decoded[name] = null;
        continue;
      }
      final root = _yamlRoot(text);
      if (root == null) {
        throw SpecDocumentSetError(SpecDocumentSetRefusal.noRoot, [
          name,
        ], '$name names no root of the model');
      }
      final SpecYamlContents contents;
      try {
        contents = decodeSpecYaml(text, _tree(root.type));
      } on SpecYamlFormatException catch (x) {
        throw _Refused({
          'refused': {'code': 'decode', 'file': path, 'error': x.message},
        }, '$path does not decode: ${x.message}');
      }
      fragments[name] = contents.document;
      decoded[name] = contents;
      texts[name] = text;
    }
    final set = single
        ? SpecDocumentSet(model, fragments)
        : SpecDocumentSet.fromFragments(model, fragments);
    // Each document is named by its first fragment: its files are the
    // fragments of its root, in the order given.
    final files = <String, List<String>>{};
    final rootsOfFragment = {
      for (final e in fragments.entries) e.key: _rootsOf(model, e.value),
    };
    for (final name in set.names) {
      final root = set.rootOf(name);
      files[name] = [
        for (final e in fragments.entries)
          if (rootsOfFragment[e.key]!.contains(root)) byName[e.key]!,
      ];
    }
    return _Set(set, files, decoded, texts);
  }

  static SpecRoot? _yamlRoot(String text) => somSpecModel.roots
      .where(
        (r) => RegExp(
          '^\\s*${RegExp.escape(r.sectionId ?? '')} '
          '${RegExp.escape(r.type)}:',
          multiLine: true,
        ).hasMatch(text),
      )
      .firstOrNull;

  static final Map<String, SomMetaTree> _trees = {};
  static SomMetaTree _tree(String rootType) =>
      SpecLoadCache.current?.tree(rootType) ??
      _trees.putIfAbsent(
        rootType,
        () => buildSomMetaTree(somSpecModel, rootType: rootType),
      );

  static Set<String> _rootsOf(SpecModel model, SpecDocument d) {
    final refl = SpecReflection(model);
    bool holds(String seg) =>
        [d.contentPaths, d.formPaths, d.listPaths, d.headlinePaths].any(
          (ps) => ps.any(
            (p) =>
                p.startsWith(seg) &&
                (p.length == seg.length || p.codeUnitAt(seg.length) == 0x2F),
          ),
        );
    return {
      for (final r in model.roots)
        if (holds(refl.rootSegment(r))) r.type,
    };
  }

  /// The file document [name] is written to.
  String? fileOf(String name) => files[name]?.firstOrNull;

  /// Refuses (`renditionHoldsReview`) when the rendition beside document
  /// [name]'s YAML of record holds review annotations that YAML, as it
  /// stands on disk, lacks: writing would lose them (rendition_guard.dart).
  void guardRendition(String name, {String? rootType}) {
    final record = fileOf(name) ?? name;
    if (!record.endsWith('.tomspecs.yaml')) return;
    final yamlFile = File(record);
    final md = record.replaceFirst(RegExp(r'\.yaml$'), '.md');
    if (!yamlFile.existsSync() || !File(md).existsSync()) return;
    final type = rootType ?? set.rootOf(name);
    if (type == null) return;
    final old = SpecDocumentYaml.decode(
      yamlFile.readAsStringSync(),
      _tree(type),
    ).document;
    final losses = renditionWriteLosses(md, old);
    if (losses.isEmpty) return;
    throw _Refused({
      'refused': {
        'code': 'renditionHoldsReview',
        'file': md,
        'record': record,
        'losses': [for (final l in losses) l.toJson()],
      },
    }, renditionGuardMessage(md, record, losses));
  }

  /// Writes [doc] as document [name] in stages: the YAML and its rendition
  /// staged in [stageFolder] (else beside the document of record), then
  /// copied over the document of record and its rendition. A document read
  /// from Markdown or assembled from fragments is refused.
  void write(
    String name,
    SpecDocument doc,
    String? stageFolder,
    SpecStageHook? onStaged, {
    String? rootType,
  }) {
    final paths = files[name] ?? const [];
    if (paths.length > 1) {
      throw _Refused({
        'refused': {'code': 'fragments', 'files': paths},
      }, '$name is assembled from ${paths.length} files and is not written');
    }
    final record = paths.isEmpty ? name : paths.single;
    if (!record.endsWith('.tomspecs.yaml')) {
      throw _Refused({
        'refused': {'code': 'notYaml', 'file': record},
      }, '$record is no *.tomspecs.yaml and is not written');
    }
    final type = rootType ?? set.rootOf(name)!;
    final root = somSpecModel.roots.firstWhere((r) => r.type == type);
    final contents = decoded[name];
    // The document keeps its own stamp (SOM §4.2, somWriteStamp): a project
    // adopts a newer model only at a gate. A stamp this model may not write
    // (newer minor, other major, unparseable) is refused, never restamped.
    final stamp = somWriteStamp(
      somSpecModel.modelVersionString,
      contents?.modelVersion,
      keepStamp: true,
    );
    if (stamp == null) {
      String reason;
      try {
        checkSomModelVersion(
          somSpecModel.modelVersionString,
          contents?.modelVersion,
        );
        reason = 'not editable';
      } on SomVersionException catch (x) {
        reason = x.message;
      }
      throw _Refused({
        'refused': {
          'code': 'notEditable',
          'file': record,
          'stamp': contents?.modelVersion,
        },
      }, '$record is not written: $reason');
    }
    final encoded = SpecDocumentYaml.encode(
      document: doc,
      tree: _tree(type),
      modelVersion: stamp,
      review: contents?.review,
    );
    final yaml = keepYamlLayout(texts[name], encoded, _tree(type));
    final again = SpecDocumentYaml.decode(yaml, _tree(type));
    if (jsonEncode(again.document.toJson()) != jsonEncode(doc.toJson())) {
      throw _Refused({
        'refused': {'code': 'verification', 'file': record},
      }, 'the YAML written does not decode to the document');
    }
    final fileName = record.split('/').last;
    // The rendition is the record's: it links the record's set — the
    // documents given on the command line as this run holds them (a caller
    // may stage each in a folder of its own), and every other document beside
    // the record as its file holds it. Never the step folder's set, which
    // holds a few copies at most.
    final given = [
      for (final n in set.names)
        if (set[n] case final d?)
          if (set.rootOf(n) case final t?)
            SpecSetRenditionMember(
              renditionFileName(n),
              d,
              somSpecModel.roots.firstWhere((r) => r.type == t),
            ),
    ];
    final givenRoots = {for (final m in given) m.root.type};
    final members = [
      ...given,
      for (final m in siblingRenditionMembers(somSpecModel, record))
        if (!givenRoots.contains(m.root.type)) m,
    ];
    final markdown = renderInDocumentSet(
      somSpecModel,
      doc,
      root,
      record,
      set: members,
      stamp: stamp,
    );
    final mdName = fileName.replaceFirst(RegExp(r'\.yaml$'), '.md');
    final recordDir = File(record).parent.path;
    final recordMd = '$recordDir/$mdName';
    guardRendition(name, rootType: type);

    // 1. The stage, complete before anything of record moves.
    final stageDir = Directory(stageFolder ?? File(record).parent.path)
      ..createSync(recursive: true);
    final stagedYaml = stageFolder == null
        ? '${stageDir.path}/.$fileName.stage'
        : '${stageDir.path}/$fileName';
    final stagedMd = stageFolder == null
        ? '${stageDir.path}/.$mdName.stage'
        : '${stageDir.path}/$mdName';
    _writeAtomic(stagedYaml, yaml);
    // The step folder's copy is the record's rendition with its links to the
    // documents the folder does not hold relinked to the record's folder
    // (a step folder holds no copy of the documents), so it has no dead link.
    final inStepFolder =
        stageFolder != null &&
        p.normalize(stageDir.absolute.path) !=
            p.normalize(Directory(recordDir).absolute.path);
    _writeAtomic(
      stagedMd,
      inStepFolder
          ? _relinkedTo(stagedMd, markdown, recordDir, {
              for (final m in members) m.file,
            })
          : markdown,
    );
    onStaged?.call(stagedYaml, record);

    // 2. Copied over the document of record and its rendition.
    _writeAtomic(record, File(stagedYaml).readAsStringSync());
    _writeAtomic(recordMd, markdown);
    if (stageFolder == null) {
      File(stagedYaml).deleteSync();
      File(stagedMd).deleteSync();
    }
  }

  /// [markdown], to be written at [path], with every link to one of [files]
  /// that [path]'s folder does not hold pointing at that file in [recordDir].
  static String _relinkedTo(
    String path,
    String markdown,
    String recordDir,
    Set<String> files,
  ) {
    final folder = File(path).parent.path;
    final mappings = [
      for (final f in files.toList()..sort())
        if (!File('$folder/$f').existsSync() && p.basename(path) != f)
          MdRelinkMapping.parse('$f=$recordDir/$f'),
    ];
    return mappings.isEmpty
        ? markdown
        : relinkMarkdown(File(path), markdown, mappings).$1;
  }

  /// [text] written to [path] through a temporary file and a rename.
  static void _writeAtomic(String path, String text) {
    final tmp = File('$path.tmp');
    tmp.writeAsStringSync(text, flush: true);
    tmp.renameSync(path);
  }
}

/// The shared sections register entries of [set] whose section holds the
/// list item with section id [id], or lies under it: by the document
/// holding them.
List<(String, SpecSharedSection)> _sharedTouching(
  SpecDocumentSet set,
  String id,
) {
  final refl = SpecReflection(set.model);
  final items = <(String, String)>[];
  for (final n in set.names) {
    final doc = set[n]!;
    for (final l in doc.listPaths) {
      final paths = doc.listItems(l);
      final pattern = refl.resolve(l)?.field?.sectionIdPattern;
      for (var i = 0; i < paths.length; i++) {
        final eff = effectiveListItemSectionId(
          storedId: doc.itemSectionId(paths[i]),
          pattern: pattern,
          position: i + 1,
          fallbackStem: specPathSegments(l).last,
        );
        if (eff == id) items.add((n, paths[i]));
      }
    }
  }
  bool within(String a, String b) =>
      a == b ||
      a.startsWith('$b/') ||
      RegExp('^${RegExp.escape(b)}-[0-9]+(/|\$)').hasMatch(a);
  final out = <(String, SpecSharedSection)>[];
  for (final e in sharedSectionsOf(set)) {
    final at = resolveSharedSection(set, e.localSection);
    if (at == null) continue;
    final touched = items.any(
      (x) =>
          x.$1 == at.document &&
          (within(x.$2, at.path) || within(at.path, x.$2)),
    );
    if (!touched) continue;
    final holder = set.names.firstWhere(
      (n) => set[n]!.hasValuesUnder(e.path),
      orElse: () => at.document,
    );
    out.add((holder, e));
  }
  return out;
}
