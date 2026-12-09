/// The release commands of `tomspecs` (`doc/release_tools.md`):
/// `:spec-release-create`, a release folder created from its base release's
/// folder (`tom_specs_release_cycles.md` §RCY-FLD-CRE, §RCY-FLD-INI), and
/// `:spec-round-end`, the end of a review round: the round change report,
/// then the release change marks removed (`tom_specs_release_cycles.md`
/// §RCY-MRK-RND), and `:spec-section-history`, one section's history
/// through a release from its round reports.
///
/// The decisions are the runtime's `createReleaseFolder`, `roundEnd` and
/// `sectionHistory`;
/// this file reads the folders (the round start through `git show`) and
/// writes the results. Every path is an argument: the
/// command assumes no layout (`tom_specs_release_cycles.md` §RCY-FLD-ARG). In the base folder it reads the
/// release document `<product>.prm.tomspecs.yaml` (else the one
/// `*.prm.tomspecs.yaml` there), `documents/`, `checks/` and `sync/`; under
/// `--releases`, the `<product>.prm.tomspecs.yaml` of every folder directly
/// below it.
///
/// **The folder appears complete or not at all.** It is staged first — in
/// `--stage-folder` when given (and kept there), else in a scratch folder
/// beside `--to` that is removed — and renamed into place only when
/// complete. The base folder is never written.
///
/// Exit codes: `0` created (or a dry run), `2` a usage error or a refusal.
/// `--json` prints the result (a refusal as `{"refused": …}`).
library;

import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:path/path.dart' as p;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_model/codespecs_areas.dart';

import 'bundled_schemas.dart';
import 'md_links_cli.dart' show MdRelinkMapping, relinkMarkdown;
import 'spec_checks_cli.dart' show specDocumentRevision;
import 'spec_rendition_set.dart';
import 'yaml_layout_merge.dart' show keepYamlLayout;

class _UsageError implements Exception {
  const _UsageError(this.message);
  final String message;
}

/// A refusal: printed, exit 2, nothing written.
class _Refused implements Exception {
  const _Refused(this.json, this.message);
  final Map<String, Object?> json;
  final String message;
}

/// Called once the new folder is staged, before it is renamed into place,
/// with the stage folder and the target. Tests look at both there. Null in
/// normal runs.
typedef SpecReleaseStageHook = void Function(String stage, String target);

/// `:spec-release-create` `--to <folder> --version <v> --kind <kind>`
/// `[--line] [--product] [--from <folder>] [--releases <dir>]`
/// `[--stage-folder <dir>] [--dry-run] [--json]`.
ArgParser specReleaseCreateParser() => ArgParser()
  ..addOption(
    'to',
    help: 'The new release folder; it must not exist.',
    valueHelp: 'folder',
  )
  ..addOption(
    'version',
    help: "The new release's version (semantic, above the base's).",
    valueHelp: 'version',
  )
  ..addOption(
    'kind',
    help:
        'The release kind: initial, emergency, patch, minor or major. A '
        'major raises the major version, a minor the minor, a patch and an '
        'emergency the patch.',
    valueHelp: 'kind',
  )
  ..addOption(
    'line',
    help: 'The release line; default <major>.x of the version (1.x).',
    valueHelp: 'line',
  )
  ..addOption(
    'product',
    help:
        "The product; default the base release's. Required for the initial "
        'development.',
    valueHelp: 'product',
  )
  ..addOption(
    'from',
    help:
        "The base release's folder, a released release; absent for the "
        'initial development.',
    valueHelp: 'folder',
  )
  ..addOption(
    'releases',
    help:
        "The folder holding the product's release folders: the version is "
        'refused when one of them has it, and a release that is not an '
        'emergency when one is in work on its line.',
    valueHelp: 'dir',
  )
  ..addOption(
    'stage-folder',
    help:
        'Stage the new folder here before it is renamed into place, and '
        'keep that copy. Without it the stage is a scratch folder beside '
        '--to, removed once the folder is in place.',
    valueHelp: 'dir',
  )
  ..addFlag(
    'dry-run',
    help: 'Show what would be written, write nothing.',
    negatable: false,
  )
  ..addFlag('json', help: 'Print the result as JSON.', negatable: false)
  ..addFlag(
    'help',
    abbr: 'h',
    help: 'Show usage information.',
    negatable: false,
  );

const _usage =
    'spec-release-create --to <folder> --version <version> --kind <kind> '
    '[--from <folder>]';

const _prmRoot = 'D14ProductReleaseManagement';

/// `:spec-release-create`: a release folder created from its base.
Future<int> runSpecReleaseCreate(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
  SpecReleaseStageHook? onStaged,
}) async {
  final o = out ?? stdout;
  final e = err ?? stderr;
  final parser = specReleaseCreateParser();
  ArgResults? r;
  try {
    try {
      r = parser.parse(arguments);
    } on FormatException catch (x) {
      throw _UsageError(x.message);
    }
    if (r.flag('help')) {
      o
        ..writeln('Usage: tomspecs :$_usage [options]')
        ..writeln()
        ..writeln(
          "Create a release folder from its base release's folder: the "
          'documents copied with their heading change ids stripped, a new '
          'release document (PRM) with the open state of the base.',
        )
        ..writeln()
        ..writeln(parser.usage);
      return 0;
    }
    if (r.rest.isNotEmpty) {
      throw _UsageError('unexpected argument: ${r.rest.first}');
    }
    return _create(r, o, onStaged);
  } on _UsageError catch (x) {
    e
      ..writeln('error: ${x.message}')
      ..writeln('Usage: tomspecs :$_usage [options]')
      ..writeln(parser.usage);
    return 2;
  } on _Refused catch (x) {
    if (r?.flag('json') ?? false) o.writeln(jsonEncode(x.json));
    e.writeln('refused: ${x.message}');
    return 2;
  }
}

String _required(ArgResults r, String name) {
  final v = r.option(name);
  if (v == null || v.isEmpty) throw _UsageError('--$name is required');
  return v;
}

int _create(ArgResults r, StringSink o, SpecReleaseStageHook? onStaged) {
  final to = _required(r, 'to');
  final version = _required(r, 'version');
  final kind = _required(r, 'kind');
  final from = r.option('from');
  final releasesDir = r.option('releases');
  final stageFolder = r.option('stage-folder');
  final dryRun = r.flag('dry-run');

  if (FileSystemEntity.typeSync(to) != FileSystemEntityType.notFound) {
    throw _Refused({
      'refused': {'code': 'targetExists', 'folder': to},
    }, '$to exists; a release folder is created new');
  }
  if (from != null && !Directory(from).existsSync()) {
    throw _UsageError('no such folder: $from');
  }
  if (releasesDir != null && !Directory(releasesDir).existsSync()) {
    throw _UsageError('no such folder: $releasesDir');
  }
  if (stageFolder != null &&
      Directory(stageFolder).existsSync() &&
      Directory(stageFolder).listSync().isNotEmpty) {
    throw _UsageError('the stage folder $stageFolder is not empty');
  }

  final base = from == null ? null : _Base.read(from, r.option('product'));
  final product = r.option('product') ?? base?.release?.release.product;
  if (product == null || product.isEmpty) {
    throw const _UsageError(
      '--product is required without a base release document naming it',
    );
  }
  final releases = releasesDir == null
      ? const <SpecRelease>[]
      : _readReleases(releasesDir, product);

  final SpecReleaseFolder folder;
  try {
    folder = createReleaseFolder(
      somSpecModel,
      product: product,
      version: version,
      kind: kind,
      line: r.option('line'),
      base: base?.asBase,
      releases: releases,
    );
  } on SpecReleaseFolderRefusal catch (x) {
    throw _Refused({'refused': x.toJson()}, x.message);
  }

  final files = _render(folder, base);
  final copied = base?.copies ?? const <String>[];
  if (!dryRun) _write(to, stageFolder, files, base, onStaged);

  if (r.flag('json')) {
    o.writeln(
      jsonEncode({
        ...folder.toJson(),
        'to': to,
        'from': from,
        'dryRun': dryRun,
        'written': files.keys.toList(),
        'copied': copied,
      }),
    );
  } else {
    final rel = folder.release;
    o.writeln(
      'RELEASE  ${rel['product']}@${rel['version']} ${rel['kind']}, line '
      '${rel['line']}, ${rel['status']}'
      '${rel['base'] == null ? ', no base' : ', base ${rel['base']}'}',
    );
    for (final n in folder.documents.keys) {
      final s = folder.stripped[n]?.length ?? 0;
      o.writeln(
        'DOCUMENT documents/$n'
        '${s == 0 ? '' : ' ($s heading change id(s) stripped)'}',
      );
    }
    for (final c in copied) {
      o.writeln('COPIED   $c');
    }
    for (final (what, ids) in [
      ('dependency change', folder.carriedDependencyChanges),
      ('synchronization point', folder.carriedSyncPoints),
      ('provider', folder.carriedProviders),
    ]) {
      for (final id in ids) {
        o.writeln('CARRIED  $what $id');
      }
    }
    for (final (what, ids) in [
      ('dependency change', folder.leftDependencyChanges),
      ('synchronization point', folder.leftSyncPoints),
    ]) {
      for (final id in ids) {
        o.writeln('LEFT     $what $id');
      }
    }
    o.writeln(
      'release-create: ${folder.documents.length} document(s), '
      '${files.length} file(s) written; '
      '${dryRun ? 'dry run, nothing written' : 'created $to'}',
    );
  }
  return 0;
}

// ---------------------------------------------------------------------------
// Reading
// ---------------------------------------------------------------------------

final Map<String, SomMetaTree> _trees = {};
SomMetaTree _tree(String rootType) => _trees.putIfAbsent(
  rootType,
  () => buildSomMetaTree(somSpecModel, rootType: rootType),
);

SpecRoot? _yamlRoot(String text) => somSpecModel.roots
    .where(
      (r) => RegExp(
        '^\\s*${RegExp.escape(r.sectionId ?? '')} '
        '${RegExp.escape(r.type)}:',
        multiLine: true,
      ).hasMatch(text),
    )
    .firstOrNull;

/// [path] decoded with the current model; a stamp it may not edit is
/// refused (SOM §4.2), as is a file naming no root.
SpecYamlContents _decode(String path) {
  final text = File(path).readAsStringSync();
  final root = _yamlRoot(text);
  if (root == null) {
    throw _Refused({
      'refused': {'code': 'noRoot', 'file': path},
    }, '$path names no root of the model');
  }
  final SpecYamlContents contents;
  try {
    contents = SpecDocumentYaml.decode(text, _tree(root.type));
  } on Object catch (x) {
    throw _Refused({
      'refused': {'code': 'unreadable', 'file': path},
    }, '$path does not read: $x');
  }
  try {
    checkSomModelVersion(
      somSpecModel.modelVersionString,
      contents.modelVersion,
    );
  } on SomVersionException catch (x) {
    throw _Refused({
      'refused': {
        'code': 'notEditable',
        'file': path,
        'stamp': contents.modelVersion,
      },
    }, '$path is not read: ${x.message}');
  }
  return contents;
}

/// The base folder as read: its release document, its documents (each
/// with its review pass and root), and the files copied as they are.
class _Base {
  _Base(this.folder, this.prmName, this.prm, this.documents, this.copies);

  final String folder;
  final String prmName;
  final SpecDocument prm;

  /// File name → the decoded document.
  final Map<String, SpecYamlContents> documents;

  /// The paths below the base folder copied byte for byte: every file of
  /// `checks/` and `sync/`, and the files of `documents/` that are neither
  /// a document nor its rendition.
  final List<String> copies;

  SpecRelease? get release {
    try {
      return SpecRelease.read(SpecDocumentSet(somSpecModel, {prmName: prm}));
    } on SpecDocumentSetError {
      return null;
    }
  }

  SpecReleaseFolderBase get asBase => SpecReleaseFolderBase(
    documents: {for (final e in documents.entries) e.key: e.value.document},
    prmName: prmName,
    prm: prm,
  );

  static _Base read(String folder, String? product) {
    final prmPath = _basePrm(folder, product);
    final prm = _decode(prmPath).document;
    final documents = <String, SpecYamlContents>{};
    final copies = <String>[];
    final docsDir = Directory(p.join(folder, 'documents'));
    if (docsDir.existsSync()) {
      final entries = docsDir.listSync()
        ..sort((a, b) => a.path.compareTo(b.path));
      final yamlNames = {
        for (final f in entries.whereType<File>())
          if (f.path.endsWith('.tomspecs.yaml')) p.basename(f.path),
      };
      for (final f in entries) {
        final name = p.basename(f.path);
        if (f is File && name.endsWith('.tomspecs.yaml')) {
          documents[name] = _decode(f.path);
        } else if (f is File && name.endsWith('.tomspecs.md')) {
          if (!yamlNames.contains(
            name.replaceFirst(RegExp(r'\.md$'), '.yaml'),
          )) {
            throw _Refused({
              'refused': {'code': 'notYaml', 'file': f.path},
            }, '${f.path} is a document without its YAML; it is not copied');
          }
        } else {
          copies.addAll(_filesUnder(folder, f));
        }
      }
    }
    for (final sub in ['checks', 'sync']) {
      final d = Directory(p.join(folder, sub));
      if (d.existsSync()) copies.addAll(_filesUnder(folder, d));
    }
    return _Base(folder, p.basename(prmPath), prm, documents, copies);
  }

  /// The base's release document: `<product>.prm.tomspecs.yaml`, else the
  /// one `*.prm.tomspecs.yaml` of [folder].
  static String _basePrm(String folder, String? product) {
    if (product != null) {
      final named = p.join(folder, '$product.prm.tomspecs.yaml');
      if (File(named).existsSync()) return named;
    }
    final found =
        Directory(folder)
            .listSync()
            .whereType<File>()
            .map((f) => f.path)
            .where((f) => f.endsWith('.prm.tomspecs.yaml'))
            .toList()
          ..sort();
    if (found.length != 1) {
      throw _Refused(
        {
          'refused': {
            'code': 'basePrmMissing',
            'folder': folder,
            'found': [for (final f in found) p.basename(f)],
          },
        },
        found.isEmpty
            ? '$folder holds no release document (*.prm.tomspecs.yaml)'
            : '$folder holds ${found.length} release documents; name the '
                  'product with --product',
      );
    }
    return found.single;
  }
}

/// Every file at or below [entity], relative to [root], sorted.
List<String> _filesUnder(String root, FileSystemEntity entity) {
  if (entity is File) return [p.relative(entity.path, from: root)];
  if (entity is! Directory) return const [];
  return [
    for (final f in entity.listSync(recursive: true).whereType<File>())
      p.relative(f.path, from: root),
  ]..sort();
}

/// The release documents of [product] in the folders directly below [dir],
/// each named in its set `<folder>/<file>`.
List<SpecRelease> _readReleases(String dir, String product) {
  final out = <SpecRelease>[];
  final folders = Directory(dir).listSync().whereType<Directory>().toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final f in folders) {
    final file = p.join(f.path, '$product.prm.tomspecs.yaml');
    if (!File(file).existsSync()) continue;
    final name = '${p.basename(f.path)}/$product.prm.tomspecs.yaml';
    final doc = _decode(file).document;
    SpecRelease? release;
    try {
      release = SpecRelease.read(SpecDocumentSet(somSpecModel, {name: doc}));
    } on SpecDocumentSetError {
      release = null;
    }
    if (release == null) {
      throw _Refused({
        'refused': {'code': 'releaseUnreadable', 'file': file},
      }, '$file is no release document (PRM)');
    }
    out.add(release);
  }
  return out;
}

// ---------------------------------------------------------------------------
// Writing
// ---------------------------------------------------------------------------

/// The files of the new folder, by path relative to it, with their text:
/// the `PRM` and every document as YAML (written with the current model's
/// stamp, verified by decoding it again) with their renditions.
Map<String, String> _render(SpecReleaseFolder folder, _Base? base) {
  final model = somSpecModel;
  final stamp = model.modelVersionString;
  final out = <String, String>{};
  SpecRoot root(String type) => model.roots.firstWhere((r) => r.type == type);

  String yaml(String name, SpecDocument doc, String type, Map? review) {
    final text = SpecDocumentYaml.encode(
      document: doc,
      tree: _tree(type),
      modelVersion: stamp,
      review: review,
    );
    final again = SpecDocumentYaml.decode(text, _tree(type));
    if (jsonEncode(again.document.toJson()) != jsonEncode(doc.toJson())) {
      throw _Refused({
        'refused': {'code': 'verification', 'file': name},
      }, 'the YAML written for $name does not decode to the document');
    }
    return text;
  }

  // The documents: the set's members (a fragmented root assembled, named by
  // its first fragment) link one another; each file is rendered with them.
  final refl = SpecReflection(model);
  final rootOf = <String, String>{
    for (final MapEntry(:key, :value) in folder.documents.entries)
      key: _populatedRoot(refl, value),
  };
  final members = <SpecSetRenditionMember>[];
  if (folder.documents.isNotEmpty) {
    final set = SpecDocumentSet.fromFragments(model, folder.documents);
    for (final n in set.names) {
      members.add(
        SpecSetRenditionMember(
          renditionFileName(n),
          set[n]!,
          root(set.rootOf(n)!),
        ),
      );
    }
  }
  for (final MapEntry(key: n, value: doc) in folder.documents.entries) {
    final type = rootOf[n]!;
    out['documents/$n'] = yaml(n, doc, type, base?.documents[n]?.review);
    out['documents/${renditionFileName(n)}'] = renderInDocumentSet(
      model,
      doc,
      root(type),
      n,
      set: members,
    );
  }
  out[folder.prmName] = yaml(folder.prmName, folder.prm, _prmRoot, null);
  out[renditionFileName(folder.prmName)] = renderInDocumentSet(
    model,
    folder.prm,
    root(_prmRoot),
    folder.prmName,
    set: const [],
  );
  return out;
}

String _populatedRoot(SpecReflection refl, SpecDocument doc) {
  for (final r in somSpecModel.roots) {
    if (doc.hasValuesUnder(refl.rootSegment(r))) return r.type;
  }
  throw StateError('a document populating no root');
}

/// Stages the new folder ([files], the base's copies, an empty
/// `documents/`) and renames it into place at [to].
void _write(
  String to,
  String? stageFolder,
  Map<String, String> files,
  _Base? base,
  SpecReleaseStageHook? onStaged,
) {
  final parent = Directory(p.dirname(p.absolute(to)))
    ..createSync(recursive: true);
  final scratch = p.join(parent.path, '.${p.basename(to)}.stage');
  if (Directory(scratch).existsSync()) {
    Directory(scratch).deleteSync(recursive: true);
  }
  final stage = stageFolder ?? scratch;
  Directory(p.join(stage, 'documents')).createSync(recursive: true);
  for (final MapEntry(key: rel, value: text) in files.entries) {
    File(p.join(stage, rel))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(text, flush: true);
  }
  for (final rel in base?.copies ?? const <String>[]) {
    final target = File(p.join(stage, rel))..parent.createSync(recursive: true);
    File(p.join(base!.folder, rel)).copySync(target.path);
  }
  onStaged?.call(stage, to);
  if (stageFolder != null) {
    // The stage is kept: its copy goes into place.
    for (final f in Directory(stage).listSync(recursive: true)) {
      final target = p.join(scratch, p.relative(f.path, from: stage));
      if (f is Directory) {
        Directory(target).createSync(recursive: true);
      } else if (f is File) {
        File(target).parent.createSync(recursive: true);
        f.copySync(target);
      }
    }
    Directory(p.join(scratch, 'documents')).createSync(recursive: true);
  }
  Directory(scratch).renameSync(to);
}

// ---------------------------------------------------------------------------
// :spec-round-end
// ---------------------------------------------------------------------------

/// `:spec-round-end` `--release <folder> --from-commit <commit> --out <dir>`
/// `[--round] [--step] [--prm <file>] [--report-only] [--stage-folder <dir>]`
/// `[--expected-revision <file>=<revision>]... [--dry-run] [--json]`.
ArgParser specRoundEndParser() => ArgParser()
  ..addOption(
    'release',
    help:
        "The release folder: its documents/ are the round's documents, its "
        '*.prm.tomspecs.yaml the release.',
    valueHelp: 'folder',
  )
  ..addOption(
    'from-commit',
    help:
        'The commit the round started at; the documents are read as they '
        'were there through git show, never a checkout.',
    valueHelp: 'commit',
  )
  ..addOption(
    'out',
    help:
        "The review's step folder; the report is written there as "
        '<round>.change-report.md.',
    valueHelp: 'dir',
  )
  ..addOption(
    'round',
    help:
        "The round: round-<n> (a number is written round-<n>); default the "
        "step folder's name.",
    valueHelp: 'n',
  )
  ..addOption(
    'step',
    help:
        "The review's step, as the report names it; default the step "
        "folder's name.",
    valueHelp: 'step',
  )
  ..addOption(
    'prm',
    help:
        "The release document; default the release folder's one "
        '*.prm.tomspecs.yaml.',
    valueHelp: 'file',
  )
  ..addFlag(
    'report-only',
    help: 'Write the report and remove no mark.',
    negatable: false,
  )
  ..addOption(
    'stage-folder',
    help:
        'Stage each document written back and its rendition in this folder '
        'before it is copied over the document of record, and keep that '
        'copy. Without it the stage lies beside the document and is removed.',
    valueHelp: 'dir',
  )
  ..addMultiOption(
    'expected-revision',
    help:
        "A document's revision as last read, <file>=<sha256 of its bytes, "
        'hex>, the file a path or a file name under documents/; repeatable. '
        'Refused when the document moved since.',
    valueHelp: 'file=rev',
  )
  ..addFlag(
    'dry-run',
    help: 'Show what would be written, write nothing.',
    negatable: false,
  )
  ..addFlag('json', help: 'Print the result as JSON.', negatable: false)
  ..addFlag(
    'help',
    abbr: 'h',
    help: 'Show usage information.',
    negatable: false,
  );

const _roundEndUsage =
    'spec-round-end --release <folder> --from-commit <commit> --out <dir>';

/// `:spec-round-end`: the round change report, then the release change
/// marks removed (`tom_specs_release_cycles.md` §RCY-MRK-RND).
Future<int> runSpecRoundEnd(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
  SpecReleaseStageHook? onStaged,
}) async {
  final o = out ?? stdout;
  final e = err ?? stderr;
  final parser = specRoundEndParser();
  ArgResults? r;
  try {
    try {
      r = parser.parse(arguments);
    } on FormatException catch (x) {
      throw _UsageError(x.message);
    }
    if (r.flag('help')) {
      o
        ..writeln('Usage: tomspecs :$_roundEndUsage [options]')
        ..writeln()
        ..writeln(
          'End a review round of a release: write the round change report '
          '(every change since the round start, the changed sections as they '
          'stood and stand, the changes made without a mark), then remove '
          'every release change mark from the documents.',
        )
        ..writeln()
        ..writeln(parser.usage);
      return 0;
    }
    if (r.rest.isNotEmpty) {
      throw _UsageError('unexpected argument: ${r.rest.first}');
    }
    return _roundEnd(r, o, onStaged);
  } on _UsageError catch (x) {
    e
      ..writeln('error: ${x.message}')
      ..writeln('Usage: tomspecs :$_roundEndUsage [options]')
      ..writeln(parser.usage);
    return 2;
  } on _Refused catch (x) {
    if (r?.flag('json') ?? false) o.writeln(jsonEncode(x.json));
    e.writeln('refused: ${x.message}');
    return 2;
  }
}

/// `git` [args] run in [cwd]: its stdout, or null when it fails.
String? _git(String cwd, List<String> args) {
  final result = Process.runSync(
    'git',
    args,
    workingDirectory: cwd,
    stdoutEncoding: utf8,
    stderrEncoding: utf8,
  );
  return result.exitCode == 0 ? result.stdout as String : null;
}

/// A document of the round as it is now: its file, text and contents.
class _NowDocument {
  _NowDocument(this.path, this.text, this.contents);
  final String path;
  final String text;
  final SpecYamlContents contents;
}

/// [text] decoded, its root found by its root key; [label] names it in a
/// refusal. A stamp the model may not read is refused (SOM §4.2).
SpecYamlContents _decodeText(String label, String text) {
  final root = _yamlRoot(text);
  if (root == null) {
    throw _Refused({
      'refused': {'code': 'noRoot', 'file': label},
    }, '$label names no root of the model');
  }
  final SpecYamlContents contents;
  try {
    contents = SpecDocumentYaml.decode(text, _tree(root.type));
  } on Object catch (x) {
    throw _Refused({
      'refused': {'code': 'unreadable', 'file': label},
    }, '$label does not read: $x');
  }
  try {
    checkSomModelVersion(
      somSpecModel.modelVersionString,
      contents.modelVersion,
    );
  } on SomVersionException catch (x) {
    throw _Refused({
      'refused': {
        'code': 'notEditable',
        'file': label,
        'stamp': contents.modelVersion,
      },
    }, '$label is not read: ${x.message}');
  }
  return contents;
}

int _roundEnd(ArgResults r, StringSink o, SpecReleaseStageHook? onStaged) {
  final release = _required(r, 'release');
  final fromCommit = _required(r, 'from-commit');
  final outDir = _required(r, 'out');
  final stageFolder = r.option('stage-folder');
  final dryRun = r.flag('dry-run');
  final reportOnly = r.flag('report-only');
  if (!Directory(release).existsSync()) {
    throw _UsageError('no such folder: $release');
  }

  // The release.
  final prmPath = r.option('prm') ?? _basePrmOf(release);
  if (!File(prmPath).existsSync()) throw _UsageError('no such file: $prmPath');
  final prm = _decode(prmPath).document;
  final SpecRelease rel;
  try {
    rel = specRoundEndRelease(somSpecModel, prm);
  } on SpecRoundEndRefusal catch (x) {
    throw _Refused({'refused': x.toJson()}, x.message);
  }

  // The round and its report.
  final folderName = p.basename(p.normalize(p.absolute(outDir)));
  final roundOption = r.option('round');
  final round = roundOption == null || roundOption.isEmpty
      ? folderName
      : roundOption.startsWith('round-')
      ? roundOption
      : 'round-$roundOption';
  final step = r.option('step') ?? folderName;
  final reportPath = p.join(outDir, '$round.change-report.md');
  if (File(reportPath).existsSync()) {
    throw _Refused({
      'refused': {'code': 'reportExists', 'file': reportPath},
    }, '$reportPath exists: the round has its report already');
  }

  // The documents as they are now.
  final docsDir = Directory(p.join(release, 'documents'));
  final now = <String, _NowDocument>{};
  if (docsDir.existsSync()) {
    final files =
        docsDir
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.tomspecs.yaml'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    for (final f in files) {
      final text = f.readAsStringSync();
      now[p.basename(f.path)] = _NowDocument(
        f.path,
        text,
        _decodeText(f.path, text),
      );
    }
  }
  for (final spec in r.multiOption('expected-revision')) {
    final eq = spec.lastIndexOf('=');
    if (eq <= 0) {
      throw _UsageError('--expected-revision $spec is not <file>=<revision>');
    }
    final file = spec.substring(0, eq);
    final expected = spec.substring(eq + 1);
    final match = now.entries
        .where(
          (d) =>
              d.key == file ||
              p.equals(p.absolute(file), p.absolute(d.value.path)),
        )
        .firstOrNull;
    if (match == null) {
      throw _UsageError(
        '--expected-revision names $file, no document of '
        '${docsDir.path}',
      );
    }
    final actual = specDocumentRevision(match.value.text);
    if (actual != expected) {
      throw _Refused(
        {
          'refused': {
            'code': 'revisionConflict',
            'file': match.value.path,
            'expected': expected,
            'actual': actual,
          },
        },
        '${match.value.path} moved since it was read (revision $actual, '
        'expected $expected)',
      );
    }
  }

  // The documents at the round start, through git.
  final top = _git(release, ['rev-parse', '--show-toplevel'])?.trim();
  if (top == null) {
    throw _Refused({
      'refused': {'code': 'notInGit', 'folder': release},
    }, '$release is in no git repository');
  }
  final start = _git(top, [
    'rev-parse',
    '--verify',
    '--quiet',
    '$fromCommit^{commit}',
  ])?.trim();
  if (start == null || start.isEmpty) {
    throw _Refused({
      'refused': {'code': 'commitMissing', 'commit': fromCommit},
    }, 'no commit $fromCommit in ${p.normalize(top)}');
  }
  final head = _git(top, ['rev-parse', 'HEAD'])!.trim();
  final docsReal = Directory(release).resolveSymbolicLinksSync();
  final rel0 = p.posix.joinAll(
    p.split(
      p.relative(
        p.join(docsReal, 'documents'),
        from: Directory(top).resolveSymbolicLinksSync(),
      ),
    ),
  );
  final listed =
      (_git(top, ['ls-tree', '--name-only', start, '--', '$rel0/']) ?? '')
          .split('\n')
          .where((l) => l.isNotEmpty)
          .toList();
  if (listed.isEmpty) {
    throw _Refused({
      'refused': {'code': 'pathMissing', 'commit': fromCommit, 'path': rel0},
    }, '$rel0 does not exist at $fromCommit');
  }
  final from = <String, SpecDocument>{};
  for (final path in listed..sort()) {
    if (!path.endsWith('.tomspecs.yaml')) continue;
    final text = _git(top, ['show', '$start:$path']);
    if (text == null) {
      throw _Refused({
        'refused': {'code': 'pathMissing', 'commit': fromCommit, 'path': path},
      }, '$path does not read at $fromCommit');
    }
    from[p.posix.basename(path)] = _decodeText(
      '$fromCommit:$path',
      text,
    ).document;
  }

  // The round end.
  final resolver = tomSpecsSchemaResolver();
  final SpecRoundEnd result;
  try {
    result = roundEnd(
      somSpecModel,
      prm: prm,
      from: from,
      to: {for (final e in now.entries) e.key: e.value.contents.document},
      round: round,
      step: step,
      fromCommit: start,
      toCommit: head,
      reportOnly: reportOnly,
      schemas: resolver,
    );
  } on SpecRoundEndRefusal catch (x) {
    throw _Refused({'refused': x.toJson()}, x.message);
  }

  // The report is checked before anything is written.
  final schema = DocSpecsSchema.fromYamlText(
    tomSpecsBundledDocSpecsSchemas[kChangeReportDocSpec]!,
  );
  final violations = DocSpecsValidator(
    schema,
    schemas: resolver,
  ).validateMarkdown(result.report);
  if (violations.isNotEmpty) {
    throw _Refused(
      {
        'refused': {
          'code': 'reportInvalid',
          'violations': [
            for (final v in violations)
              {
                'rule': v.rule.name,
                'sectionId': v.sectionId,
                'line': v.line,
                'message': v.message,
              },
          ],
        },
      },
      'the change report does not pass $kChangeReportDocSpec: '
      '${violations.first.message}',
    );
  }

  // The documents written back: rendered and verified first.
  final files = _roundEndFiles(result, now);
  final written = <String>[];
  if (!dryRun) {
    for (final d in now.values) {
      if (!result.cleaned.containsKey(p.basename(d.path))) continue;
      if (File(d.path).readAsStringSync() != d.text) {
        throw _Refused({
          'refused': {'code': 'revisionConflict', 'file': d.path},
        }, '${d.path} moved since it was read; nothing is written');
      }
    }
    Directory(outDir).createSync(recursive: true);
    _writeAtomic(reportPath, result.report);
    written.add(reportPath);
    for (final MapEntry(key: name, value: texts) in files.entries) {
      final record = now[name]!.path;
      _stageAndWrite(record, texts.$1, texts.$2, stageFolder, onStaged, {
        for (final n in now.keys) renditionFileName(n),
      });
      written
        ..add(record)
        ..add(_renditionOf(record));
    }
  }

  if (r.flag('json')) {
    o.writeln(
      jsonEncode({
        ...result.toJson(),
        'report': reportPath,
        'reportOnly': reportOnly,
        'dryRun': dryRun,
        'written': written,
      }),
    );
  } else {
    final part = rel.release;
    o
      ..writeln(
        'RELEASE  ${part.product}@${part.version} ${part.kind}, round $round, '
        'step $step',
      )
      ..writeln('COMMITS  $start .. $head');
    for (final c in result.changes) {
      final v = c.change;
      o.writeln(
        '${c.unattributed ? 'UNMARKED' : 'CHANGE  '} ${c.document} '
        '${v.kind.name} ${v.what.name} ${v.path}'
        '${v.field == null ? '' : ' ${v.field}'}'
        '${c.changeItems.isEmpty ? '' : ' (${c.changeItems.join(', ')})'}',
      );
    }
    for (final MapEntry(:key, :value) in result.removed.entries) {
      o.writeln('MARKS    documents/$key: ${value.length} value(s) cleaned');
    }
    o.writeln(
      'round-end: ${result.changes.length} change(s) in '
      '${result.sections.length} section(s), ${result.unattributedCount} '
      'unattributed; '
      '${dryRun ? 'dry run, nothing written' : 'report $reportPath'}'
      '${reportOnly ? ', marks kept (--report-only)' : ', marks removed from '
                '${result.cleaned.length} document(s)'}',
    );
  }
  return 0;
}

/// The release document of [folder]: its one `*.prm.tomspecs.yaml`.
String _basePrmOf(String folder) {
  final found =
      Directory(folder)
          .listSync()
          .whereType<File>()
          .map((f) => f.path)
          .where((f) => f.endsWith('.prm.tomspecs.yaml'))
          .toList()
        ..sort();
  if (found.length != 1) {
    throw _Refused(
      {
        'refused': {
          'code': 'prmMissing',
          'folder': folder,
          'found': [for (final f in found) p.basename(f)],
        },
      },
      found.isEmpty
          ? '$folder holds no release document (*.prm.tomspecs.yaml)'
          : '$folder holds ${found.length} release documents; name one with '
                '--prm',
    );
  }
  return found.single;
}

/// The YAML and the rendition of every file [result] cleaned, by file name:
/// written with the file's own stamp and layout, verified by decoding it.
Map<String, (String, String)> _roundEndFiles(
  SpecRoundEnd result,
  Map<String, _NowDocument> now,
) {
  if (result.cleaned.isEmpty) return const {};
  final model = somSpecModel;
  SpecRoot root(String type) => model.roots.firstWhere((x) => x.type == type);
  // The set as it is after the round end, each fragment named by its file.
  final after = {
    for (final MapEntry(:key, :value) in now.entries)
      key: result.cleaned[key] ?? value.contents.document,
  };
  final set = SpecDocumentSet.fromFragments(model, after);
  final members = [
    for (final n in set.names)
      SpecSetRenditionMember(
        renditionFileName(n),
        set[n]!,
        root(set.rootOf(n)!),
      ),
  ];
  final refl = SpecReflection(model);
  final out = <String, (String, String)>{};
  for (final MapEntry(key: name, value: doc) in result.cleaned.entries) {
    final d = now[name]!;
    final type = _populatedRoot(refl, doc);
    final stamp = somWriteStamp(
      model.modelVersionString,
      d.contents.modelVersion,
      keepStamp: true,
    );
    if (stamp == null) {
      throw _Refused({
        'refused': {
          'code': 'notEditable',
          'file': d.path,
          'stamp': d.contents.modelVersion,
        },
      }, '${d.path} is not written: its stamp may not be written');
    }
    final encoded = SpecDocumentYaml.encode(
      document: doc,
      tree: _tree(type),
      modelVersion: stamp,
      review: d.contents.review,
    );
    final yaml = keepYamlLayout(d.text, encoded, _tree(type));
    final again = SpecDocumentYaml.decode(yaml, _tree(type));
    if (jsonEncode(again.document.toJson()) != jsonEncode(doc.toJson())) {
      throw _Refused({
        'refused': {'code': 'verification', 'file': d.path},
      }, 'the YAML written for ${d.path} does not decode to the document');
    }
    final markdown = renderInDocumentSet(
      model,
      doc,
      root(type),
      d.path,
      set: members,
    );
    out[name] = (yaml, markdown);
  }
  return out;
}

String _renditionOf(String yamlPath) =>
    yamlPath.replaceFirst(RegExp(r'\.yaml$'), '.md');

/// Writes [yaml] and [markdown] over [record] and its rendition in stages:
/// staged in [stageFolder] (kept, its rendition relinked to the documents of
/// record) or beside the record (removed), then copied over the record.
void _stageAndWrite(
  String record,
  String yaml,
  String markdown,
  String? stageFolder,
  SpecReleaseStageHook? onStaged,
  Set<String> renditions,
) {
  final fileName = p.basename(record);
  final mdName = p.basename(_renditionOf(record));
  final recordDir = p.dirname(record);
  final stageDir = Directory(stageFolder ?? recordDir)
    ..createSync(recursive: true);
  final stagedYaml = stageFolder == null
      ? p.join(stageDir.path, '.$fileName.stage')
      : p.join(stageDir.path, fileName);
  final stagedMd = stageFolder == null
      ? p.join(stageDir.path, '.$mdName.stage')
      : p.join(stageDir.path, mdName);
  _writeAtomic(stagedYaml, yaml);
  final inStepFolder =
      stageFolder != null &&
      !p.equals(p.absolute(stageDir.path), p.absolute(recordDir));
  var staged = markdown;
  if (inStepFolder) {
    final mappings = [
      for (final f in renditions.toList()..sort())
        if (!File(p.join(stageDir.path, f)).existsSync() && f != mdName)
          MdRelinkMapping.parse('$f=${p.join(recordDir, f)}'),
    ];
    if (mappings.isNotEmpty) {
      staged = relinkMarkdown(File(stagedMd), markdown, mappings).$1;
    }
  }
  _writeAtomic(stagedMd, staged);
  onStaged?.call(stagedYaml, record);
  _writeAtomic(record, File(stagedYaml).readAsStringSync());
  _writeAtomic(_renditionOf(record), markdown);
  if (stageFolder == null) {
    File(stagedYaml).deleteSync();
    File(stagedMd).deleteSync();
  }
}

/// [text] written to [path] through a temporary file and a rename.
void _writeAtomic(String path, String text) {
  final tmp = File('$path.tmp');
  tmp.writeAsStringSync(text, flush: true);
  tmp.renameSync(path);
}

// ---------------------------------------------------------------------------
// :spec-section-history
// ---------------------------------------------------------------------------

/// `:spec-section-history` `--release <folder> --section <path> --out <file>`
/// `[--reports <file>…] [--document <name>] [--if-stale] [--json]`.
ArgParser specSectionHistoryParser() => ArgParser()
  ..addOption(
    'release',
    help:
        'The release folder: its round reports (every *.change-report.md '
        'below it of kind round) are read, its documents/ name the section '
        'as it is now.',
    valueHelp: 'folder',
  )
  ..addOption(
    'section',
    help:
        "The section: a document path, the root's section id first "
        '(SBP/requirements/FRE-REQU-LST-1).',
    valueHelp: 'path',
  )
  ..addOption(
    'out',
    help: 'The Markdown file the history is written to.',
    valueHelp: 'file',
  )
  ..addMultiOption(
    'reports',
    help:
        'The round reports to read instead of those below --release; '
        'repeatable.',
    valueHelp: 'file',
  )
  ..addOption(
    'document',
    help: 'Only the changed sections of this document (its file name).',
    valueHelp: 'name',
  )
  ..addFlag(
    'if-stale',
    help:
        'Write only when --out is missing or older than the newest report '
        'read; else answer fresh.',
    negatable: false,
  )
  ..addFlag('json', help: 'Print the result as JSON.', negatable: false)
  ..addFlag(
    'help',
    abbr: 'h',
    help: 'Show usage information.',
    negatable: false,
  );

const _sectionHistoryUsage =
    'spec-section-history --release <folder> --section <path> --out <file>';

/// `:spec-section-history`: one section's history through a release, from
/// its round change reports (`tom_specs_release_cycles.md` §RCY-MRK-RND).
///
/// Exit codes: `0` written, fresh (`--if-stale`) or no history; `2` a usage
/// error or a refusal.
Future<int> runSpecSectionHistory(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) async {
  final o = out ?? stdout;
  final e = err ?? stderr;
  final parser = specSectionHistoryParser();
  ArgResults? r;
  try {
    try {
      r = parser.parse(arguments);
    } on FormatException catch (x) {
      throw _UsageError(x.message);
    }
    if (r.flag('help')) {
      o
        ..writeln('Usage: tomspecs :$_sectionHistoryUsage [options]')
        ..writeln()
        ..writeln(
          "Write one section's history through a release: the section as it "
          "stood at the release's base with every change of the release "
          'marked, then round by round as the round change reports hold it.',
        )
        ..writeln()
        ..writeln(parser.usage);
      return 0;
    }
    if (r.rest.isNotEmpty) {
      throw _UsageError('unexpected argument: ${r.rest.first}');
    }
    return _sectionHistory(r, o);
  } on _UsageError catch (x) {
    e
      ..writeln('error: ${x.message}')
      ..writeln('Usage: tomspecs :$_sectionHistoryUsage [options]')
      ..writeln(parser.usage);
    return 2;
  } on _Refused catch (x) {
    if (r?.flag('json') ?? false) o.writeln(jsonEncode(x.json));
    e.writeln('refused: ${x.message}');
    return 2;
  }
}

int _sectionHistory(ArgResults r, StringSink o) {
  final section = _required(r, 'section');
  final outPath = _required(r, 'out');
  final release = r.option('release');
  final given = r.multiOption('reports');
  final json = r.flag('json');
  if (release == null && given.isEmpty) {
    throw const _UsageError('--release or --reports is required');
  }
  if (release != null && !Directory(release).existsSync()) {
    throw _UsageError('no such folder: $release');
  }

  // The reports: given, or every round report below the release folder.
  final files = given.isNotEmpty
      ? [for (final f in given) p.normalize(f)]
      : (Directory(release!)
            .listSync(recursive: true)
            .whereType<File>()
            .map((f) => p.normalize(f.path))
            .where((f) => f.endsWith('.change-report.md'))
            .toList()
          ..sort());
  for (final f in files) {
    if (!File(f).existsSync()) throw _UsageError('no such file: $f');
  }
  final resolver = tomSpecsSchemaResolver();
  final read = <(String, SpecChangeReport)>[];
  for (final f in files) {
    final name = release == null ? f : p.relative(f, from: release);
    try {
      final report = SpecChangeReport.read(
        File(f).readAsStringSync(),
        name,
        schemas: resolver,
      );
      // Found below the release, only its round reports count; given, a
      // report of another kind is refused by the history.
      if (given.isEmpty && report.kind != 'round') continue;
      read.add((f, report));
    } on SpecSectionHistoryRefusal catch (x) {
      throw _Refused({'refused': x.toJson()}, x.message);
    }
  }

  // Ordered by their end commits, ties (and commits git does not know) by
  // path: a report before another whose end commit descends from its own.
  final cwd = release ?? p.dirname(p.absolute(files.first));
  final ancestry = <String, bool>{};
  bool before(String a, String b) => ancestry.putIfAbsent(
    '$a $b',
    () =>
        a != b &&
        Process.runSync('git', [
              'merge-base',
              '--is-ancestor',
              a,
              b,
            ], workingDirectory: cwd).exitCode ==
            0,
  );
  final ordered = <(String, SpecChangeReport)>[];
  for (final entry in read) {
    var at = ordered.length;
    for (var k = 0; k < ordered.length; k++) {
      final other = ordered[k].$2;
      final a = entry.$2.toCommit ?? '', b = other.toCommit ?? '';
      if (a.isNotEmpty && b.isNotEmpty && before(a, b)) {
        at = k;
        break;
      }
    }
    ordered.insert(at, entry);
  }

  // Fresh: the file is there and no report is newer.
  final outFile = File(outPath);
  if (r.flag('if-stale') && outFile.existsSync() && ordered.isNotEmpty) {
    final newest = ordered
        .map((e) => File(e.$1).lastModifiedSync())
        .reduce((a, b) => a.isAfter(b) ? a : b);
    if (!outFile.lastModifiedSync().isBefore(newest)) {
      if (json) {
        o.writeln(jsonEncode({'fresh': true, 'file': outPath}));
      } else {
        o.writeln('fresh: $outPath');
      }
      return 0;
    }
  }

  // The section's chain as the release's documents hold it now.
  String? chain;
  if (release != null) {
    final docsDir = Directory(p.join(release, 'documents'));
    if (docsDir.existsSync()) {
      final now = <String, SpecDocument>{
        for (final f
            in docsDir
                .listSync()
                .whereType<File>()
                .where((f) => f.path.endsWith('.tomspecs.yaml'))
                .toList()
              ..sort((a, b) => a.path.compareTo(b.path)))
          p.basename(f.path): _decodeText(
            f.path,
            f.readAsStringSync(),
          ).document,
      };
      try {
        final set = SpecDocumentSet.fromFragments(somSpecModel, now);
        final root = SpecReflection(
          somSpecModel,
        ).rootForSegment(section.split('/').first);
        final name = root == null ? null : set.nameOf(root.type);
        final doc = name == null ? null : set[name];
        if (doc != null && doc.hasValuesUnder(section)) {
          chain = specSectionChain(somSpecModel, doc, section);
        }
      } on SpecDocumentSetError catch (x) {
        throw _Refused({
          'refused': {'code': 'documents', 'set': x.toJson()},
        }, 'the documents of $release do not form a set: ${x.message}');
      }
    }
  }

  final SpecSectionHistory history;
  try {
    history = sectionHistory(
      [for (final (_, rep) in ordered) rep],
      section: section,
      chain: chain,
      document: r.option('document'),
    );
  } on SpecSectionHistoryRefusal catch (x) {
    throw _Refused({'refused': x.toJson()}, x.message);
  }
  if (!history.hasHistory) {
    if (json) {
      o.writeln(jsonEncode({...history.toJson(), 'written': null}));
    } else {
      o.writeln('noHistory: no round report of the release holds $section');
    }
    return 0;
  }
  outFile.parent.createSync(recursive: true);
  _writeAtomic(outPath, history.markdown!);
  if (json) {
    o.writeln(jsonEncode({...history.toJson(), 'written': outPath}));
  } else {
    o.writeln(
      'section history of ${history.chain}: '
      '${history.rounds.length} round(s) of ${history.reports.length} '
      'report(s) → $outPath',
    );
  }
  return 0;
}

// ---------------------------------------------------------------------------
// :spec-diff
// ---------------------------------------------------------------------------

/// `:spec-diff` `(--from <file|folder>… | --from-ref <ref>:<path> |`
/// `--from-empty) (--to <file|folder>… | --to-ref <ref>:<path>)`
/// `[--path <document path>] [--marks accept|reject|keep] [--json]`
/// `[--out <file.md>]`.
ArgParser specDiffParser() => ArgParser()
  ..addMultiOption(
    'from',
    help:
        'The earlier side: document files (*.tomspecs.yaml or SOM-rendered '
        '*.tomspecs.md) or a folder (its *.tomspecs.yaml directly in it); '
        'repeatable. The files of one root are fragments of one document.',
    valueHelp: 'file|folder',
  )
  ..addMultiOption(
    'to',
    help: 'The later side, as --from.',
    valueHelp: 'file|folder',
  )
  ..addOption(
    'from-ref',
    help:
        'The earlier side at a git version: <ref>:<path>, a file or a '
        'folder, read through git ls-tree and git show (never a checkout).',
    valueHelp: 'ref:path',
  )
  ..addOption(
    'to-ref',
    help: 'The later side at a git version, as --from-ref.',
    valueHelp: 'ref:path',
  )
  ..addFlag(
    'from-empty',
    help: 'Compare the later side against nothing.',
    negatable: false,
  )
  ..addOption(
    'path',
    help: 'Only the changes at or below this document path.',
    valueHelp: 'path',
  )
  ..addOption(
    'marks',
    help: 'How inline marks are read before comparing.',
    allowed: ['accept', 'reject', 'keep'],
    allowedHelp: {
      'accept': 'every mark accepted, blocks removed: the clean new state',
      'reject': 'every mark rejected, blocks removed',
      'keep': 'as written',
    },
    defaultsTo: 'accept',
  )
  ..addFlag('json', help: 'Print the result as JSON.', negatable: false)
  ..addOption(
    'out',
    help: 'Write the Markdown report to this file.',
    valueHelp: 'file.md',
  )
  ..addFlag(
    'help',
    abbr: 'h',
    help: 'Show usage information.',
    negatable: false,
  );

const _diffUsage =
    'spec-diff (--from <file|folder> | --from-ref <ref>:<path> | '
    '--from-empty) (--to <file|folder> | --to-ref <ref>:<path>)';

/// `:spec-diff`: the semantic diff of two specification versions (RC-T1).
///
/// Exit codes: `0` the sides are equal, `1` they differ, `2` a usage error
/// or a refusal. It writes no document.
Future<int> runSpecDiff(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) async {
  final o = out ?? stdout;
  final e = err ?? stderr;
  final parser = specDiffParser();
  ArgResults? r;
  try {
    try {
      r = parser.parse(arguments);
    } on FormatException catch (x) {
      throw _UsageError(x.message);
    }
    if (r.flag('help')) {
      o
        ..writeln('Usage: tomspecs :$_diffUsage [options]')
        ..writeln()
        ..writeln(
          'Compare two versions of a specification document by document and '
          'section by section: every change added, removed, moved or changed, '
          'with its old and new value and the word diff of a changed text.',
        )
        ..writeln()
        ..writeln(parser.usage);
      return 0;
    }
    if (r.rest.isNotEmpty) {
      throw _UsageError('unexpected argument: ${r.rest.first}');
    }
    return _diff(r, o);
  } on _UsageError catch (x) {
    e
      ..writeln('error: ${x.message}')
      ..writeln('Usage: tomspecs :$_diffUsage [options]')
      ..writeln(parser.usage);
    return 2;
  } on _Refused catch (x) {
    if (r?.flag('json') ?? false) o.writeln(jsonEncode(x.json));
    e.writeln('refused: ${x.message}');
    return 2;
  }
}

/// One side of a diff: its documents by file name, and its name.
typedef _Side = (Map<String, SpecDocument>, String);

/// [text] decoded to be read, not written: its root found by its root key;
/// an older stamp is read (a field one side holds only is a change, never a
/// conflict), a stamp newer than the model or not a version is refused
/// (`modelTooNew`, `invalidVersion`; SOM §4.2).
SpecDocument _decodeToRead(String label, String text) {
  final root = _yamlRoot(text);
  if (root == null) {
    throw _Refused({
      'refused': {'code': 'noRoot', 'file': label},
    }, '$label names no root of the model');
  }
  final SpecYamlContents contents;
  try {
    contents = SpecDocumentYaml.decode(text, _tree(root.type));
  } on Object catch (x) {
    throw _Refused({
      'refused': {'code': 'unreadable', 'file': label},
    }, '$label does not read: $x');
  }
  final model = somSpecModel.modelVersionString;
  final stamp = contents.modelVersion;
  final editability = somEditabilityFor(model, stamp);
  final tooNew =
      editability == SomEditability.rejectedNewerMinor ||
      (editability == SomEditability.readOnlyCrossMajor &&
          int.parse(stamp!.split('.').first) >
              int.parse(model.split('.').first));
  if (tooNew || editability == SomEditability.invalidVersion) {
    throw _Refused(
      {
        'refused': {
          'code': tooNew ? 'modelTooNew' : 'invalidVersion',
          'file': label,
          'stamp': stamp,
          'model': model,
        },
      },
      tooNew
          ? '$label is stamped $stamp, newer than the model $model'
          : '$label is stamped "$stamp", which is no version',
    );
  }
  return contents.document;
}

/// The document of [label]'s [text]: SOM Markdown when [label] ends with
/// `.md`, YAML otherwise.
SpecDocument _sideDocument(String label, String text) {
  if (!label.toLowerCase().endsWith('.md')) return _decodeToRead(label, text);
  final imported = SpecDocument.fromMarkdown(text, somSpecModel);
  final rejections = imported.rejections.toList();
  if (rejections.isNotEmpty) {
    throw _Refused({
      'refused': {'code': 'unreadable', 'file': label},
    }, '$label does not import: ${rejections.first.message}');
  }
  return imported.document;
}

_Side _readSide(ArgResults r, String side) {
  final files = r.multiOption(side);
  final ref = r.option('$side-ref');
  final empty = side == 'from' && r.flag('from-empty');
  final given = [files.isNotEmpty, ref != null, empty].where((b) => b).length;
  if (given != 1) {
    throw _UsageError(
      'give the $side side once: --$side, --$side-ref'
      '${side == 'from' ? ' or --from-empty' : ''}',
    );
  }
  if (empty) return (<String, SpecDocument>{}, '(empty)');
  if (ref != null) return _readRefSide(ref);

  final docs = <String, SpecDocument>{};
  for (final f in files) {
    if (Directory(f).existsSync()) {
      final inFolder =
          Directory(f)
              .listSync()
              .whereType<File>()
              .where((x) => x.path.endsWith('.tomspecs.yaml'))
              .toList()
            ..sort((a, b) => a.path.compareTo(b.path));
      for (final x in inFolder) {
        docs[p.basename(x.path)] = _sideDocument(x.path, x.readAsStringSync());
      }
    } else if (File(f).existsSync()) {
      if (!f.endsWith('.tomspecs.yaml') && !f.endsWith('.tomspecs.md')) {
        throw _UsageError(
          '$f is no TomSpecs document (*.tomspecs.yaml or *.tomspecs.md)',
        );
      }
      docs[p.basename(f)] = _sideDocument(f, File(f).readAsStringSync());
    } else {
      throw _UsageError('no such file or folder: $f');
    }
  }
  return (docs, files.join(', '));
}

/// The side `<ref>:<path>`: the path a file or a folder at the ref, read
/// through `git ls-tree` and `git show`, never a checkout.
_Side _readRefSide(String spec) {
  final colon = spec.indexOf(':');
  if (colon <= 0) throw _UsageError('$spec is not <ref>:<path>');
  final ref = spec.substring(0, colon);
  final path = spec.substring(colon + 1);
  final cwd = Directory.current.resolveSymbolicLinksSync();
  final top = _git(cwd, ['rev-parse', '--show-toplevel'])?.trim();
  if (top == null) {
    throw _Refused({
      'refused': {'code': 'notInGit', 'folder': cwd},
    }, '$cwd is in no git repository');
  }
  final commit = _git(top, [
    'rev-parse',
    '--verify',
    '--quiet',
    '$ref^{commit}',
  ])?.trim();
  if (commit == null || commit.isEmpty) {
    throw _Refused({
      'refused': {'code': 'refMissing', 'ref': ref},
    }, 'no commit $ref in ${p.normalize(top)} (fetch it first)');
  }
  final rel = p.posix.joinAll(
    p.split(
      p.relative(
        p.normalize(p.join(cwd, path)),
        from: Directory(top).resolveSymbolicLinksSync(),
      ),
    ),
  );
  final type = _git(top, ['cat-file', '-t', '$commit:$rel'])?.trim();
  if (type == null) {
    throw _Refused({
      'refused': {'code': 'pathMissing', 'ref': ref, 'path': rel},
    }, '$rel does not exist at $ref');
  }
  final listed = type == 'tree'
      ? ((_git(top, ['ls-tree', '--name-only', commit, '--', '$rel/']) ?? '')
            .split('\n')
            .where((l) => l.endsWith('.tomspecs.yaml'))
            .toList()
          ..sort())
      : [rel];
  final docs = <String, SpecDocument>{};
  for (final file in listed) {
    final text = _git(top, ['show', '$commit:$file']);
    if (text == null) {
      throw _Refused({
        'refused': {'code': 'pathMissing', 'ref': ref, 'path': file},
      }, '$file does not read at $ref');
    }
    docs[p.posix.basename(file)] = _sideDocument('$ref:$file', text);
  }
  return (docs, spec);
}

int _diff(ArgResults r, StringSink o) {
  final (from, fromLabel) = _readSide(r, 'from');
  final (to, toLabel) = _readSide(r, 'to');
  final SpecDiff diff;
  try {
    diff = specDiff(
      somSpecModel,
      from: from,
      to: to,
      fromLabel: fromLabel,
      toLabel: toLabel,
      marks: SpecDiffMarks.values.byName(r.option('marks')!),
      path: r.option('path'),
      schemas: tomSpecsSchemaResolver(),
    );
  } on SpecDiffRefusal catch (x) {
    throw _Refused({'refused': x.toJson()}, x.message);
  }
  final outPath = r.option('out');
  if (outPath != null) {
    File(outPath).parent.createSync(recursive: true);
    _writeAtomic(outPath, specDiffMarkdown(diff));
  }
  if (r.flag('json')) {
    o.writeln(jsonEncode(diff.toJson()));
  } else {
    final c = diff.counts;
    o.writeln(
      'spec-diff: $fromLabel → $toLabel: ${c['total']} change(s) '
      '(${c['added']} added, ${c['removed']} removed, ${c['moved']} moved, '
      '${c['changed']} changed)',
    );
    for (final d in diff.documents) {
      for (final ch in d.changes) {
        final what = ch.kind == SpecDiffChangeKind.moved
            ? '${ch.from} → ${ch.to}'
            : '${ch.path}${ch.field == null ? '' : ' ${ch.field}'}';
        o.writeln('  ${d.document}: ${ch.kind.name} $what');
      }
    }
    if (outPath != null) o.writeln('report: $outPath');
  }
  return diff.isEmpty ? 0 : 1;
}

// ---------------------------------------------------------------------------
// :spec-impact-set
// ---------------------------------------------------------------------------

/// `:spec-impact-set` `--walk <file> --verdicts <file> --documents <folder>`
/// `--out <file> [--extracts <folder>] [--backlinks <file>]`
/// `[--tests-map <file>] [--prm <file>] [--evaluation <file.md>]`
/// `[--stage-folder <dir>] [--dry-run] [--json]`.
ArgParser specImpactSetParser() => ArgParser()
  ..addOption(
    'walk',
    help: "The impact walk's rows: its --json output (:spec-impact-walk).",
    valueHelp: 'file',
  )
  ..addOption(
    'verdicts',
    help:
        "The change analyst's verdicts per subtree (the release folder's "
        'impact/verdicts.yaml).',
    valueHelp: 'file',
  )
  ..addOption(
    'documents',
    help:
        "The release's documents (its documents/ folder); the walk must be "
        'of these documents.',
    valueHelp: 'folder',
  )
  ..addOption(
    'out',
    help: 'The impact set file to write (impact/impact_set.yaml).',
    valueHelp: 'file',
  )
  ..addOption(
    'extracts',
    help:
        "The release's CodeSpecs extracts (CE-*.extract.yaml), where it has "
        'reached Phase 4.',
    valueHelp: 'folder',
  )
  ..addOption(
    'backlinks',
    help: 'The back-link index (:codespecs-validate --backlinks output).',
    valueHelp: 'file',
  )
  ..addOption(
    'tests-map',
    help: 'The Phase 5 test mapping (tests: [{test, sections}]).',
    valueHelp: 'file',
  )
  ..addOption(
    'prm',
    help:
        "The release document: its impact set reference is set to --out (a "
        'plain write, no change mark), and its product and version name the '
        'set.',
    valueHelp: 'file',
  )
  ..addOption(
    'evaluation',
    help:
        'Also write the evaluation generated from the verdicts '
        '(impact/evaluation.md).',
    valueHelp: 'file.md',
  )
  ..addOption(
    'stage-folder',
    help:
        'Stage every file written in this folder before it is copied over '
        'its record, and keep the copy. Without it the stage lies beside '
        'the record and is removed.',
    valueHelp: 'dir',
  )
  ..addFlag(
    'dry-run',
    help: 'Show what would be written, write nothing.',
    negatable: false,
  )
  ..addFlag('json', help: 'Print the set as JSON.', negatable: false)
  ..addFlag(
    'help',
    abbr: 'h',
    help: 'Show usage information.',
    negatable: false,
  );

const _impactSetUsage =
    'spec-impact-set --walk <file> --verdicts <file> --documents <folder> '
    '--out <file>';

/// `:spec-impact-set`: the impact set of a release's change set (RC-T4).
///
/// Exit codes: `0` written (or a dry run), `1` findings on the verdicts
/// (nothing written), `2` a usage error or a refusal.
Future<int> runSpecImpactSet(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) async {
  final o = out ?? stdout;
  final e = err ?? stderr;
  final parser = specImpactSetParser();
  ArgResults? r;
  try {
    try {
      r = parser.parse(arguments);
    } on FormatException catch (x) {
      throw _UsageError(x.message);
    }
    if (r.flag('help')) {
      o
        ..writeln('Usage: tomspecs :$_impactSetUsage [options]')
        ..writeln()
        ..writeln(
          "Write a release's impact set: the sections its change items write "
          'and rely on, the CodeSpecs areas and IR documents they route to, '
          'the tests mapped to them and the code citing them.',
        )
        ..writeln()
        ..writeln(parser.usage);
      return 0;
    }
    if (r.rest.isNotEmpty) {
      throw _UsageError('unexpected argument: ${r.rest.first}');
    }
    return _impactSet(r, o, e);
  } on _UsageError catch (x) {
    e
      ..writeln('error: ${x.message}')
      ..writeln('Usage: tomspecs :$_impactSetUsage [options]')
      ..writeln(parser.usage);
    return 2;
  } on _Refused catch (x) {
    if (r?.flag('json') ?? false) o.writeln(jsonEncode(x.json));
    e.writeln('refused: ${x.message}');
    return 2;
  }
}

String _readFile(String path) {
  if (!File(path).existsSync()) throw _UsageError('no such file: $path');
  return File(path).readAsStringSync();
}

Never _invalid(String code, String file, String message) => throw _Refused({
  'refused': {'code': code, 'file': file},
}, message);

int _impactSet(ArgResults r, StringSink o, StringSink e) {
  final walkPath = _required(r, 'walk');
  final verdictsPath = _required(r, 'verdicts');
  final documentsDir = _required(r, 'documents');
  final outPath = _required(r, 'out');
  final dryRun = r.flag('dry-run');
  final stageFolder = r.option('stage-folder');
  if (!Directory(documentsDir).existsSync()) {
    throw _UsageError('no such folder: $documentsDir');
  }

  // The walk, and that it is of the release's documents.
  final List<SpecImpactRootWalk> walk;
  try {
    final json = jsonDecode(_readFile(walkPath)) as Map<String, dynamic>;
    walk = [
      for (final w in json['walk'] as List)
        SpecImpactRootWalk.fromJson((w as Map).cast<String, Object?>()),
    ];
  } on _UsageError {
    rethrow;
  } on Object catch (x) {
    _invalid('walkInvalid', walkPath, '$walkPath is no impact walk: $x');
  }
  final roots = <String>{};
  for (final f in Directory(documentsDir).listSync().whereType<File>().where(
    (f) => f.path.endsWith('.tomspecs.yaml'),
  )) {
    final root = _yamlRoot(f.readAsStringSync());
    if (root != null) roots.add(root.sectionId ?? root.type);
  }
  final walked = {
    for (final w in walk)
      if (w.present) w.sectionId,
  };
  if (roots.length != walked.length || !roots.containsAll(walked)) {
    throw _Refused(
      {
        'refused': {
          'code': 'walkMismatch',
          'documents': roots.toList()..sort(),
          'walked': walked.toList()..sort(),
        },
      },
      'the walk is not of the documents of $documentsDir (documents: '
      '${(roots.toList()..sort()).join(', ')}; walked: '
      '${(walked.toList()..sort()).join(', ')}): walk them again',
    );
  }

  // The verdicts and the other inputs.
  final SpecImpactVerdicts verdicts;
  List<SpecImpactTestMapping>? tests;
  try {
    verdicts = SpecImpactVerdicts.read(_readFile(verdictsPath));
    final testsPath = r.option('tests-map');
    if (testsPath != null) tests = readImpactTestsMap(_readFile(testsPath));
  } on SpecImpactSetRefusal catch (x) {
    throw _Refused({'refused': x.toJson()}, x.message);
  }
  List<CodeSpecsExtract>? extracts;
  final extractsDir = r.option('extracts');
  if (extractsDir != null) {
    if (!Directory(extractsDir).existsSync()) {
      throw _UsageError('no such folder: $extractsDir');
    }
    extracts = [];
    final files =
        Directory(extractsDir)
            .listSync()
            .whereType<File>()
            .where(
              (f) =>
                  p.basename(f.path).startsWith('CE-') &&
                  f.path.endsWith('.extract.yaml'),
            )
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    for (final f in files) {
      try {
        extracts.add(
          CodeSpecsExtract.fromYaml(f.readAsStringSync(), source: f.path),
        );
      } on Object catch (x) {
        _invalid('extractsInvalid', f.path, '${f.path} does not read: $x');
      }
    }
  }
  Map<String, Object?>? backlinks;
  final backlinksPath = r.option('backlinks');
  if (backlinksPath != null) {
    final Object? json;
    try {
      json = jsonDecode(_readFile(backlinksPath));
    } on FormatException catch (x) {
      _invalid('backlinksInvalid', backlinksPath, '$backlinksPath: $x');
    }
    if (json is! Map || json['format'] != 'codespecs-backlinks') {
      _invalid(
        'backlinksInvalid',
        backlinksPath,
        '$backlinksPath is no codespecs-backlinks index',
      );
    }
    backlinks = json.cast<String, Object?>();
  }
  final prmPath = r.option('prm');
  SpecYamlContents? prm;
  String? prmText;
  SpecReleasePart? release;
  if (prmPath != null) {
    prmText = _readFile(prmPath);
    prm = _decodeText(prmPath, prmText);
    release = specReleaseOfPrm(somSpecModel, prm.document)?.release;
    if (release == null) {
      _invalid('prmInvalid', prmPath, '$prmPath holds no release (PRM)');
    }
  }

  final set = impactSet(
    walk: walk,
    verdicts: verdicts,
    catalog: somCodeSpecsAreas,
    extracts: extracts,
    backlinks: backlinks,
    tests: tests,
    product: release?.product,
    version: release?.version,
  );
  final evaluationPath = r.option('evaluation');
  final evaluation = impactEvaluationMarkdown(
    verdicts,
    set,
    product: release?.product,
    version: release?.version,
  );
  if (set.data == null) {
    if (r.flag('json')) {
      o.writeln(jsonEncode(set.toJson()));
    } else {
      o.writeln(
        'spec-impact-set: ${set.findings.length} finding(s); nothing written',
      );
      for (final f in set.findings) {
        o.writeln('  ${f.code.name}: ${f.message}');
      }
    }
    if (evaluationPath != null && !dryRun) {
      _stageFile(evaluationPath, evaluation, stageFolder);
    }
    return 1;
  }

  final yaml =
      '# The impact set of the release, written by tomspecs :spec-impact-set '
      'from\n# the impact walk and impact/verdicts.yaml. Do not edit: change '
      'the verdicts\n# and write it again.\n${writeEmbeddedYaml(set.data)}';
  final written = <String>[];
  if (!dryRun) {
    _stageFile(outPath, yaml, stageFolder);
    written.add(outPath);
    if (evaluationPath != null) {
      _stageFile(evaluationPath, evaluation, stageFolder);
      written.add(evaluationPath);
    }
    if (prmPath != null) {
      final reference = p.posix.joinAll(
        p.split(
          p.relative(
            p.normalize(p.absolute(outPath)),
            from: p.dirname(p.normalize(p.absolute(prmPath))),
          ),
        ),
      );
      if (prm!.document.formField('PRM/impactSet/content', 'path') !=
          reference) {
        final doc = prm.document
          ..setFormField('PRM/impactSet/content', 'path', reference);
        final root = somSpecModel.rootByType('D14ProductReleaseManagement');
        final stamp = somWriteStamp(
          somSpecModel.modelVersionString,
          prm.modelVersion,
          keepStamp: true,
        );
        if (stamp == null) {
          _invalid('notEditable', prmPath, '$prmPath may not be written');
        }
        final encoded = SpecDocumentYaml.encode(
          document: doc,
          tree: _tree(root.type),
          modelVersion: stamp,
          review: prm.review,
        );
        final prmYaml = keepYamlLayout(prmText!, encoded, _tree(root.type));
        final markdown = renderInDocumentSet(
          somSpecModel,
          doc,
          root,
          prmPath,
          set: [
            SpecSetRenditionMember(
              renditionFileName(p.basename(prmPath)),
              doc,
              root,
            ),
          ],
        );
        if (File(prmPath).readAsStringSync() != prmText) {
          throw _Refused({
            'refused': {'code': 'revisionConflict', 'file': prmPath},
          }, '$prmPath moved since it was read');
        }
        _stageAndWrite(prmPath, prmYaml, markdown, stageFolder, null, {
          renditionFileName(p.basename(prmPath)),
        });
        written
          ..add(prmPath)
          ..add(_renditionOf(prmPath));
      }
    }
  }
  if (r.flag('json')) {
    o.writeln(
      jsonEncode({...set.toJson(), 'written': written, 'dryRun': dryRun}),
    );
  } else {
    final data = set.data!;
    int n(String k) => (data[k] as List).length;
    o.writeln(
      'spec-impact-set: ${n('written')} section(s) written, '
      '${n('reliedOn')} relied on, ${n('areas')} area(s), ${n('tests')} '
      'test(s), ${n('code')} code place(s)'
      '${dryRun ? ' (dry run, nothing written)' : ''}',
    );
    for (final note in (data['notes'] as List).cast<String>()) {
      o.writeln('  note: $note');
    }
    for (final w in written) {
      o.writeln('  wrote $w');
    }
  }
  return 0;
}

/// [text] written to [path] in stages: in [stageFolder] (kept) or beside
/// [path] (removed), then copied over [path].
void _stageFile(String path, String text, String? stageFolder) {
  File(path).parent.createSync(recursive: true);
  final staged = stageFolder == null
      ? p.join(p.dirname(path), '.${p.basename(path)}.stage')
      : p.join(stageFolder, p.basename(path));
  File(staged).parent.createSync(recursive: true);
  _writeAtomic(staged, text);
  _writeAtomic(path, File(staged).readAsStringSync());
  if (stageFolder == null) File(staged).deleteSync();
}
