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
/// `*.prm.tomspecs.yaml` there), `documents/`, `checks/`, `sync/`, the
/// test mapping `quality/tests_map.yaml` and the back-link index
/// `impact/backlinks.json`; under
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
import 'package:yaml/yaml.dart';

import 'bundled_schemas.dart';
import 'dep_check_todos.dart';

import 'package:tom_aibuild_base/tom_aibuild_base.dart'
    show MdRelinkMapping, MdRelinked, readMdLinks, relinkMarkdown;

import 'rendition_guard.dart';
import 'spec_checks_cli.dart' show specDocumentRevision;
import 'spec_prm_migrate.dart' show kPrmReleaseForm, migrateReleaseFields;
import 'spec_sync_cli.dart' show runSpecSyncReport;
import 'spec_rendition_set.dart';
import 'validate_spec_cli.dart' show runValidateSpec;
import 'yaml_layout_merge.dart' show keepYamlLayout;
import 'spec_load_cache.dart';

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
/// `[--stage-folder <dir>] [--date <date>] [--author <id>] [--dry-run]`
/// `[--json]`.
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
  ..addOption(
    'date',
    help:
        "The date of the release document's first revision entry; default "
        'today.',
    valueHelp: 'YYYY-MM-DD',
  )
  ..addOption(
    'author',
    help: 'The author of that entry; default "tomspecs :spec-release-create".',
    valueHelp: 'id',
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
      _takeForce(parser, r);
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
      date:
          r.option('date') ?? DateTime.now().toIso8601String().substring(0, 10),
      author: r.option('author'),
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
SomMetaTree _tree(String rootType) =>
    SpecLoadCache.current?.tree(rootType) ??
    _trees.putIfAbsent(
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
    contents = decodeSpecYaml(text, _tree(root.type));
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
  /// `checks/` and `sync/`, the Phase 5 test mapping
  /// `quality/tests_map.yaml`, the back-link index `impact/backlinks.json`,
  /// and the files of `documents/` that are neither a document nor its
  /// rendition.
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
    // The base's tests still test the code the new release starts from, so
    // its Phase 0 impact set can name them; the rest of quality/ (the gate
    // reports and their evidence) is the base's own record.
    final testsMap = File(p.join(folder, 'quality', 'tests_map.yaml'));
    if (testsMap.existsSync()) copies.addAll(_filesUnder(folder, testsMap));
    // Its back-link index too: the base's code cites the sections it does,
    // so the new release's Phase 0 impact set names the code a change
    // reaches. The rest of impact/ is the base's own evaluation.
    final backlinks = File(p.join(folder, 'impact', 'backlinks.json'));
    if (backlinks.existsSync()) copies.addAll(_filesUnder(folder, backlinks));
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
  // An x.0.0 release starts from new ideas: its own `ideas/`, never the
  // base's (`tom_specs_release_cycles.md`, the release folder).
  final kind = '${folder.release['kind']}';
  if (kind == 'major' || kind == 'initial') {
    out[kSpecIdeasReadme] = specIdeasReadme(
      '${folder.release['product']}',
      '${folder.release['version']}',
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

/// The file that holds a release's idea folder (`ideas/`, beside
/// `documents/`): a major release and the initial development have one,
/// for the idea documents the release's specification starts from.
const String kSpecIdeasReadme = 'ideas/README.md';

/// The text of [kSpecIdeasReadme] for [product]'s release [version].
String specIdeasReadme(String product, String version) =>
    '# Idea documents of $product $version\n'
    '\n'
    "The idea documents this release's specification starts from. They are\n"
    "drafted in the quest folder (an idea run's `ideas/<idea>/`) or come from\n"
    'elsewhere, and are copied here when the release takes them up. A major\n'
    "release has its own idea documents: an earlier major's stay in that\n"
    "release's folder.\n";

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
  ..addFlag(
    'force',
    help:
        'Overwrite a rendition that holds answers, comments or replies its '
        'YAML lacks (they are lost); without it such a write is refused '
        '(renditionHoldsReview): import them first with :spec-import-answers.',
    negatable: false,
  )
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
      _takeForce(parser, r);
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
    contents = decodeSpecYaml(text, _tree(root.type));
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
  // The release document is part of the round: its intent, takenIn, defect
  // details and dependency changes are written in rounds like the documents.
  final prmInFolder = p.equals(
    p.dirname(p.absolute(prmPath)),
    p.absolute(release),
  );
  // Unless documents/ holds a fragment of the PRM's root already.
  final prmJoins =
      prmInFolder &&
      !_holdsRootOf([for (final d in now.values) d.contents.document], prm);
  if (prmJoins) {
    final text = File(prmPath).readAsStringSync();
    now[p.basename(prmPath)] = _NowDocument(
      prmPath,
      text,
      _decodeText(prmPath, text),
    );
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
  if (prmJoins) {
    final prmRel = p.posix.joinAll(
      p.split(
        p.relative(
          File(prmPath).resolveSymbolicLinksSync(),
          from: Directory(top).resolveSymbolicLinksSync(),
        ),
      ),
    );
    final text = _git(top, ['show', '$start:$prmRel']);
    // A release document new since the round start is compared with none.
    if (text != null) {
      from[p.posix.basename(prmRel)] = _decodeText(
        '$fromCommit:$prmRel',
        text,
      ).document;
    }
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

  // The report is checked before anything is written, against the version
  // it declares: 1.2 when it lists the dependency update's planning writes.
  final docSpec = result.planningWrites.isEmpty
      ? kChangeReportDocSpec
      : kChangeReportPlanningDocSpec;
  final schema = DocSpecsSchema.fromYamlText(
    tomSpecsBundledDocSpecsSchemas[docSpec]!,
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
      'the change report does not pass $docSpec: '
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
    // Every rendition first: one refused leaves everything as it was.
    for (final name in files.keys) {
      _guardRendition(now[name]!.path);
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
      final where = key.endsWith('.prm.tomspecs.yaml') ? key : 'documents/$key';
      o.writeln('MARKS    $where: ${value.length} value(s) cleaned');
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
) => _documentFiles(result.cleaned, now);

/// The YAML and the rendition of every document of [changed] (by file name,
/// a document of [now], the documents/ of a release folder): written with
/// the file's own stamp and layout, verified by decoding it, rendered in the
/// set as it is after the change.
Map<String, (String, String)> _documentFiles(
  Map<String, SpecDocument> changed,
  Map<String, _NowDocument> now,
) {
  if (changed.isEmpty) return const {};
  final model = somSpecModel;
  SpecRoot root(String type) => model.roots.firstWhere((x) => x.type == type);
  // The set as it is after the change, each fragment named by its file.
  final after = {
    for (final MapEntry(:key, :value) in now.entries)
      key: changed[key] ?? value.contents.document,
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
  for (final MapEntry(key: name, value: doc) in changed.entries) {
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
      stamp: stamp,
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
/// Takes `--force` of [parser]'s commands ([renditionGuardForce]).
void _takeForce(ArgParser parser, ArgResults r) {
  renditionGuardForce = parser.options.containsKey('force') && r.flag('force');
}

/// Refuses (`renditionHoldsReview`) when the rendition beside [record] holds
/// review annotations the YAML of record, as it stands on disk, lacks:
/// writing it would lose them (rendition_guard.dart). [rendition] defaults
/// to the record's own.
void _guardRendition(String record, {String? rendition}) {
  final md = rendition ?? _renditionOf(record);
  final yamlFile = File(record);
  if (!yamlFile.existsSync() || !File(md).existsSync()) return;
  final text = yamlFile.readAsStringSync();
  final root = _yamlRoot(text);
  if (root == null) return;
  final old = SpecDocumentYaml.decode(text, _tree(root.type)).document;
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

void _stageAndWrite(
  String record,
  String yaml,
  String markdown,
  String? stageFolder,
  SpecReleaseStageHook? onStaged,
  Set<String> renditions,
) {
  _guardRendition(record);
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
      _takeForce(parser, r);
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

  final ordered = [
    for (final x in _roundReports(release, given)) (x.file, x.report),
  ];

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
        final root = SpecReflection(somSpecModel)
            .rootForSegment(section.split('/').first);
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

/// A round report read: its file, its name (relative to the release folder
/// when found below it), its text and its contents.
typedef _RoundReport = ({
  String file,
  String name,
  String text,
  SpecChangeReport report,
});

/// The round reports of a release: [given], else every `*.change-report.md`
/// below [release] of kind round (none below [exclude]), ordered by their
/// end commits — a report before another whose end commit descends from its
/// own; ties, and commits git does not know, by path.
List<_RoundReport> _roundReports(
  String? release,
  List<String> given, {
  String? exclude,
}) {
  final outside = exclude == null ? null : p.normalize(p.absolute(exclude));
  final files = given.isNotEmpty
      ? [for (final f in given) p.normalize(f)]
      : (Directory(release!)
            .listSync(recursive: true)
            .whereType<File>()
            .map((f) => p.normalize(f.path))
            .where((f) => f.endsWith('.change-report.md'))
            .where(
              (f) =>
                  outside == null ||
                  !p.isWithin(outside, p.normalize(p.absolute(f))),
            )
            .toList()
          ..sort());
  for (final f in files) {
    if (!File(f).existsSync()) throw _UsageError('no such file: $f');
  }
  final resolver = tomSpecsSchemaResolver();
  final read = <_RoundReport>[];
  for (final f in files) {
    final name = release == null ? f : p.relative(f, from: release);
    final text = File(f).readAsStringSync();
    try {
      final report = SpecChangeReport.read(text, name, schemas: resolver);
      // Found below the release, only its round reports count; given, a
      // report of another kind is refused by the caller's function.
      if (given.isEmpty && report.kind != 'round') continue;
      read.add((file: f, name: name, text: text, report: report));
    } on SpecSectionHistoryRefusal catch (x) {
      throw _Refused({'refused': x.toJson()}, x.message);
    }
  }
  if (read.isEmpty) return read;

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
  final ordered = <_RoundReport>[];
  for (final entry in read) {
    var at = ordered.length;
    for (var k = 0; k < ordered.length; k++) {
      final a = entry.report.toCommit ?? '';
      final b = ordered[k].report.toCommit ?? '';
      if (a.isNotEmpty && b.isNotEmpty && before(a, b)) {
        at = k;
        break;
      }
    }
    ordered.insert(at, entry);
  }
  return ordered;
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
    'repo',
    help:
        'The folder a --from-ref or --to-ref path is relative to, in its git '
        'repository; default the current directory.',
    valueHelp: 'dir',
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
      _takeForce(parser, r);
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
    contents = decodeSpecYaml(text, _tree(root.type));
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
  if (ref != null) return _readRefSide(ref, repo: r.option('repo'));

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
      // A release's documents/ brings the release document beside it.
      if (p.basename(p.normalize(f)) == 'documents') {
        _addReleaseDocuments(
          docs,
          p.dirname(p.normalize(p.absolute(f))),
          _sideDocument,
        );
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
_Side _readRefSide(String spec, {String? repo}) {
  final colon = spec.indexOf(':');
  if (colon <= 0) throw _UsageError('$spec is not <ref>:<path>');
  final ref = spec.substring(0, colon);
  final path = spec.substring(colon + 1);
  if (repo != null && !Directory(repo).existsSync()) {
    throw _UsageError('no such folder: $repo');
  }
  final cwd = (repo == null ? Directory.current : Directory(repo))
      .resolveSymbolicLinksSync();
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
  // A release's documents/ at the ref brings the release document beside it.
  final prms = type == 'tree' && p.posix.basename(rel) == 'documents'
      ? ((_git(top, [
                  'ls-tree',
                  '--name-only',
                  commit,
                  '--',
                  '${p.posix.dirname(rel)}/',
                ]) ??
                '')
            .split('\n')
            .where((l) => l.endsWith('.prm.tomspecs.yaml'))
            .toList()
          ..sort())
      : const <String>[];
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
  // A release's documents/ at the ref brings the release document beside it.
  for (final file in prms) {
    final text = _git(top, ['show', '$commit:$file']);
    if (text == null) continue;
    final doc = _sideDocument('$ref:$file', text);
    if (_holdsRootOf(docs.values, doc)) continue;
    docs[p.posix.basename(file)] = doc;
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
  ..addFlag(
    'force',
    help:
        'Overwrite a rendition that holds answers, comments or replies its '
        'YAML lacks (they are lost); without it such a write is refused '
        '(renditionHoldsReview): import them first with :spec-import-answers.',
    negatable: false,
  )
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
        'Also write the evaluation generated from the verdicts into its part '
        'of impact/evaluation.md, keeping the rest of the file.',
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
      _takeForce(parser, r);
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
    backlinks = _readBacklinks(
      backlinksPath,
      (message) => _invalid('backlinksInvalid', backlinksPath, message),
    );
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
  final evaluation = impactEvaluationFile(
    impactEvaluationMarkdown(
      verdicts,
      set,
      product: release?.product,
      version: release?.version,
    ),
    evaluationPath != null && File(evaluationPath).existsSync()
        ? File(evaluationPath).readAsStringSync()
        : null,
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
          stamp: stamp,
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
    final measure = (data['measure'] as Map).cast<String, Object?>();
    final newDocuments = (measure['newDocuments'] as List).cast<String>();
    o.writeln(
      '  measure: ${measure['subtrees']} subtree(s) written (the affected '
      'verdicts), ${measure['sections']} section(s), '
      '${(measure['documents'] as List).length} document(s), new documents: '
      '${newDocuments.isEmpty ? 'none' : newDocuments.join(', ')}',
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

/// The line that opens the part of `impact/evaluation.md` the impact set
/// writes.
const kImpactEvaluationBegin =
    '<!-- generated by tomspecs :spec-impact-set: begin -->';

/// The line that closes it; the change analyst's evaluation follows.
const kImpactEvaluationEnd =
    '<!-- generated by tomspecs :spec-impact-set: end -->';

/// `impact/evaluation.md`, the one evaluation file of a release: the
/// [generated] part between [kImpactEvaluationBegin] and
/// [kImpactEvaluationEnd], then what [existing] holds outside that part —
/// the change analyst's evaluation of record (reductions and completions,
/// level, principles, effort, path), kept as written. An [existing] file
/// without the markers is kept below the generated part, unless it is an
/// older generated evaluation alone (it starts with the generated title and
/// sentence), which is replaced.
String impactEvaluationFile(String generated, String? existing) {
  final block =
      '$kImpactEvaluationBegin\n${generated.trimRight()}\n$kImpactEvaluationEnd\n';
  if (existing == null || existing.trim().isEmpty) return block;
  final begin = existing.indexOf(kImpactEvaluationBegin);
  final end = existing.indexOf(kImpactEvaluationEnd);
  if (begin >= 0 && end > begin) {
    final before = existing.substring(0, begin);
    final after = existing.substring(end + kImpactEvaluationEnd.length);
    return '$before$block${after.replaceFirst(RegExp(r'^\r?\n'), '')}';
  }
  if (existing.startsWith('# Impact Evaluation\n\nGenerated from ')) {
    return block;
  }
  return '$block\n${existing.trimLeft()}';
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

// ---------------------------------------------------------------------------
// :spec-release-report
// ---------------------------------------------------------------------------

/// `:spec-release-report` `--release <folder> (--base <folder> |`
/// `--from-empty) --out <folder> [--reports <file>…] [--prm <file>]`
/// `[--base-ref <ref>] [--release-ref <ref>] [--extracts <folder>]`
/// `[--ir <folder>] [--code <folder>…] [--tests <folder>…]`
/// `[--max-diff-lines <n>] [--overwrite] [--stage-folder <dir>]`
/// `[--dry-run] [--json]`.
ArgParser specReleaseReportParser() => ArgParser()
  ..addFlag(
    'force',
    help:
        'Overwrite a rendition that holds answers, comments or replies its '
        'YAML lacks (they are lost); without it such a write is refused '
        '(renditionHoldsReview): import them first with :spec-import-answers.',
    negatable: false,
  )
  ..addOption(
    'release',
    help:
        'The release folder: its documents/ are the release, its round '
        'reports (every *.change-report.md below it of kind round, none '
        'below --out) are part one, its *.prm.tomspecs.yaml names it.',
    valueHelp: 'folder',
  )
  ..addOption(
    'base',
    help:
        "The base release's folder, a released release: its documents/ are "
        'what the release is compared with.',
    valueHelp: 'folder',
  )
  ..addFlag(
    'from-empty',
    help:
        'An initial development: compare against nothing, no completeness '
        'check.',
    negatable: false,
  )
  ..addOption(
    'out',
    help:
        'The folder the report is written to (the release folder\'s '
        'change_report/). An existing folder that is not empty is refused '
        'unless --overwrite.',
    valueHelp: 'folder',
  )
  ..addMultiOption(
    'reports',
    help:
        'The round reports to take instead of those below --release; '
        'repeatable.',
    valueHelp: 'file',
  )
  ..addOption(
    'prm',
    help:
        "The release's release document: its delivery record names the "
        "index (changeReport); default the release folder's, read only.",
    valueHelp: 'file',
  )
  ..addOption(
    'base-ref',
    help:
        "The base release's git ref (its tag): part two compares from it. "
        'Required for part two unless --from-empty.',
    valueHelp: 'ref',
  )
  ..addOption(
    'release-ref',
    help: 'The git ref part two compares to.',
    valueHelp: 'ref',
    defaultsTo: 'HEAD',
  )
  ..addOption(
    'extracts',
    help:
        "The release's CodeSpecs extracts (*.extract.yaml), compared entry "
        'by entry with the same folder at --base-ref.',
    valueHelp: 'folder',
  )
  ..addOption(
    'ir',
    help: 'The IR folder, rendered as the git diff.',
    valueHelp: 'folder',
  )
  ..addMultiOption(
    'code',
    help: 'A code folder, rendered as the git diff; repeatable.',
    valueHelp: 'folder',
  )
  ..addMultiOption(
    'tests',
    help: 'A test folder, rendered as the git diff; repeatable.',
    valueHelp: 'folder',
  )
  ..addOption(
    'max-diff-lines',
    help:
        "Cut a file's diff after this many lines, with a note; the full "
        'diff stays available from git.',
    valueHelp: 'n',
    defaultsTo: '400',
  )
  ..addFlag(
    'overwrite',
    help: 'Replace an existing --out folder.',
    negatable: false,
  )
  ..addOption(
    'stage-folder',
    help:
        'Stage the folder here before it is moved into place, and keep that '
        'copy. Without it the stage is a scratch folder beside --out.',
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

const _releaseReportUsage =
    'spec-release-report --release <folder> (--base <folder> | --from-empty) '
    '--out <folder>';

/// `:spec-release-report`: the change report of a release (BP-9,
/// `tom_specs_release_cycles.md` §RCY-MRK-REP) — its round reports in
/// order, the base-to-release report, the completeness check, the generated
/// artefacts and the index.
///
/// Exit codes: `0` written (or a dry run), `1` written with changes no
/// round report covers (`escapedChange`), `2` a usage error or a refusal.
Future<int> runSpecReleaseReport(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) async {
  final o = out ?? stdout;
  final e = err ?? stderr;
  final parser = specReleaseReportParser();
  ArgResults? r;
  try {
    try {
      r = parser.parse(arguments);
      _takeForce(parser, r);
    } on FormatException catch (x) {
      throw _UsageError(x.message);
    }
    if (r.flag('help')) {
      o
        ..writeln('Usage: tomspecs :$_releaseReportUsage [options]')
        ..writeln()
        ..writeln(
          "Write a release's change report: its round reports in order, the "
          'base-to-release report, the check that every change from the '
          'base is in a round report, the generated artefacts as the git '
          'diff from the base release, and the index.',
        )
        ..writeln()
        ..writeln(parser.usage);
      return 0;
    }
    if (r.rest.isNotEmpty) {
      throw _UsageError('unexpected argument: ${r.rest.first}');
    }
    return _releaseReport(r, o);
  } on _UsageError catch (x) {
    e
      ..writeln('error: ${x.message}')
      ..writeln('Usage: tomspecs :$_releaseReportUsage [options]')
      ..writeln(parser.usage);
    return 2;
  } on _Refused catch (x) {
    if (r?.flag('json') ?? false) o.writeln(jsonEncode(x.json));
    e.writeln('refused: ${x.message}');
    return 2;
  }
}

/// The documents directly in [folder]'s `documents/`, and its release
/// document (`*.prm.tomspecs.yaml` directly in [folder]), by file name.
Map<String, SpecDocument> _documentsOf(String folder) {
  final dir = Directory(p.join(folder, 'documents'));
  if (!dir.existsSync()) {
    throw _Refused({
      'refused': {'code': 'documentsMissing', 'folder': folder},
    }, '$folder has no documents/ folder');
  }
  final files =
      dir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.tomspecs.yaml'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  final docs = {
    for (final f in files)
      p.basename(f.path): _decodeToRead(f.path, f.readAsStringSync()),
  };
  _addReleaseDocuments(docs, folder, _decodeToRead);
  return docs;
}

/// The renditions in [folder]'s `documents/` without their YAML of record
/// (`<name>.tomspecs.md` beside no `<name>.tomspecs.yaml`), each as
/// `<folder name>/documents/<file>`, in name order: documents the release
/// tools cannot read.
List<String> _withoutYaml(String folder) {
  final dir = Directory(p.join(folder, 'documents'));
  if (!dir.existsSync()) return const [];
  final names = {
    for (final f in dir.listSync().whereType<File>()) p.basename(f.path),
  };
  return [
    for (final n in names.toList()..sort())
      if (n.endsWith('.tomspecs.md') &&
          !names.contains(n.replaceFirst(RegExp(r'\.md$'), '.yaml')))
        p.posix.join(
          p.basename(p.normalize(p.absolute(folder))),
          'documents',
          n,
        ),
  ];
}

/// Adds [folder]'s release documents to [docs], unless [docs] holds a
/// fragment of their root already (a release document split into fragments
/// in `documents/`).
void _addReleaseDocuments(
  Map<String, SpecDocument> docs,
  String folder,
  SpecDocument Function(String path, String text) read,
) {
  for (final prm in _prmFilesOf(folder)) {
    final doc = read(prm, File(prm).readAsStringSync());
    if (_holdsRootOf(docs.values, doc)) continue;
    docs[p.basename(prm)] = doc;
  }
}

/// Whether a document of [docs] holds a value under a root [doc] holds.
bool _holdsRootOf(Iterable<SpecDocument> docs, SpecDocument doc) {
  final roots = _rootIds(doc);
  return docs.any((d) => _rootIds(d).any(roots.contains));
}

/// The first path segments of [doc]'s values: the roots it holds.
Set<String> _rootIds(SpecDocument doc) => {
  for (final path in [
    ...doc.contentPaths,
    ...doc.formPaths,
    ...doc.listPaths,
    ...doc.headlinePaths,
  ])
    path.split('/').first,
};

/// The release documents directly in [folder] (`*.prm.tomspecs.yaml`), in
/// name order; none when [folder] does not exist.
List<String> _prmFilesOf(String folder) {
  final dir = Directory(folder);
  if (!dir.existsSync()) return const [];
  return dir
      .listSync()
      .whereType<File>()
      .map((f) => f.path)
      .where((f) => f.endsWith('.prm.tomspecs.yaml'))
      .toList()
    ..sort();
}

/// The release named by the release document at [path].
SpecReleasePart _releaseOf(String path) {
  final release = specReleaseOfPrm(
    somSpecModel,
    _decodeToRead(path, File(path).readAsStringSync()),
  )?.release;
  if (release == null) {
    throw _Refused({
      'refused': {'code': 'prmInvalid', 'file': path},
    }, '$path holds no release (PRM)');
  }
  return release;
}

int _releaseReport(ArgResults r, StringSink o) {
  final release = _required(r, 'release');
  final outDir = _required(r, 'out');
  final base = r.option('base');
  final initial = r.flag('from-empty');
  final json = r.flag('json');
  final dryRun = r.flag('dry-run');
  if ((base == null) == !initial) {
    throw const _UsageError('give --base <folder> or --from-empty, not both');
  }
  for (final f in [release, ?base]) {
    if (!Directory(f).existsSync()) throw _UsageError('no such folder: $f');
  }
  final maxLines = int.tryParse(r.option('max-diff-lines')!);
  if (maxLines == null || maxLines < 1) {
    throw const _UsageError('--max-diff-lines takes a positive number');
  }
  final parts = {
    'extracts': [?r.option('extracts')],
    'ir': [?r.option('ir')],
    'code': r.multiOption('code'),
    'tests': r.multiOption('tests'),
  };
  final baseRef = r.option('base-ref');
  if (!initial && baseRef == null && parts.values.any((l) => l.isNotEmpty)) {
    throw const _UsageError(
      'part two compares from the base release: give --base-ref',
    );
  }
  for (final f in parts.values.expand((l) => l)) {
    if (!Directory(f).existsSync()) throw _UsageError('no such folder: $f');
  }

  // The out folder: absent, empty, or replaced with --overwrite.
  final outFolder = Directory(outDir);
  if (outFolder.existsSync() &&
      outFolder.listSync().isNotEmpty &&
      !r.flag('overwrite')) {
    throw _Refused({
      'refused': {'code': 'outNotEmpty', 'folder': outDir},
    }, '$outDir exists and is not empty; give --overwrite to replace it');
  }

  // The release and its base.
  final prmPath = r.option('prm');
  final releasePrm = _releaseOf(prmPath ?? _basePrmOf(release));
  String? baseVersion;
  if (base != null) {
    final basePrmPath = _basePrmOf(base);
    final b = _releaseOf(basePrmPath);
    if (b.status != 'released') {
      throw _Refused(
        {
          'refused': {
            'code': 'baseNotReleased',
            'file': basePrmPath,
            'status': b.status,
          },
        },
        'the base ${b.version ?? base} is ${b.status ?? 'without a status'}, '
        'not released',
      );
    }
    baseVersion = b.version ?? releasePrm.base;
  }

  // Part one.
  final rounds = _roundReports(
    release,
    r.multiOption('reports'),
    exclude: outDir,
  );
  final artefacts = <SpecReleaseArtefactPart>[];
  final artefactsMd = _generatedArtefacts(
    release: release,
    parts: parts,
    baseRef: initial ? null : baseRef,
    releaseRef: r.option('release-ref')!,
    maxLines: maxLines,
    summaries: artefacts,
  );
  final SpecReleaseReport report;
  try {
    report = releaseReport(
      somSpecModel,
      rounds: [for (final x in rounds) (x.name, x.text)],
      base: base == null ? null : _documentsOf(base),
      release: _documentsOf(release),
      product: releasePrm.product ?? '?',
      version: releasePrm.version ?? '?',
      kind: releasePrm.kind,
      baseVersion: baseVersion,
      artefacts: artefacts,
      schemas: tomSpecsSchemaResolver(),
      notCovered: [
        if (base != null) ..._withoutYaml(base),
        ..._withoutYaml(release),
      ],
    );
  } on SpecSectionHistoryRefusal catch (x) {
    throw _Refused({'refused': x.toJson()}, x.message);
  } on SpecRoundEndRefusal catch (x) {
    throw _Refused({'refused': x.toJson()}, x.message);
  }

  final files = <String, String>{
    for (final (name, text) in report.rounds) name: text,
    'base-to-release.change-report.md': report.baseToRelease.report,
    'generated-artefacts.md': artefactsMd,
    'index.md': report.index,
  };
  final written = <String>[];
  if (!dryRun) {
    _writeFolder(outDir, files, r.option('stage-folder'));
    written.addAll([for (final f in files.keys) p.join(outDir, f)]);
    if (prmPath != null) {
      written.addAll(_recordChangeReport(prmPath, p.join(outDir, 'index.md')));
    }
  }
  final exit = report.escaped.isEmpty && report.notCovered.isEmpty ? 0 : 1;
  if (json) {
    o.writeln(
      jsonEncode({
        ...report.toJson(),
        'out': outDir,
        'files': files.keys.toList(),
        'written': written,
        'dryRun': dryRun,
      }),
    );
  } else {
    o.writeln(
      'spec-release-report: ${report.rounds.length} round report(s), '
      '${report.baseToRelease.changes.length} change(s) from the base, '
      '${report.checked ? '${report.escaped.length} escaped' : 'not checked (initial development)'}'
      '${dryRun ? ' (dry run, nothing written)' : ' → $outDir'}',
    );
    for (final x in report.escaped) {
      o.writeln('  escapedChange: ${x.toJson()['message']}');
    }
    for (final f in report.notCovered) {
      o.writeln(
        '  notCovered: $f — a document without its YAML of record; the '
        'report does not cover it',
      );
    }
  }
  return exit;
}

/// [files] (relative path → text) written as the folder [outDir], complete
/// or not at all: staged in [stageFolder] (kept) or beside [outDir]
/// (removed), then moved into place.
void _writeFolder(
  String outDir,
  Map<String, String> files,
  String? stageFolder,
) {
  final target = p.normalize(p.absolute(outDir));
  Directory(p.dirname(target)).createSync(recursive: true);
  final stage = stageFolder != null
      ? p.normalize(p.absolute(stageFolder))
      : p.join(p.dirname(target), '.${p.basename(target)}.stage');
  final stageDir = Directory(stage);
  if (stageDir.existsSync()) stageDir.deleteSync(recursive: true);
  for (final MapEntry(:key, :value) in files.entries) {
    final f = File(p.join(stage, key))..parent.createSync(recursive: true);
    f.writeAsStringSync(value, flush: true);
  }
  final old = Directory(target);
  if (old.existsSync()) old.deleteSync(recursive: true);
  if (stageFolder == null) {
    stageDir.renameSync(target);
  } else {
    for (final MapEntry(:key, :value) in files.entries) {
      File(p.join(target, key))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(value, flush: true);
    }
  }
}

/// The delivery record of the release document [prmPath] names [index]
/// (relative to its folder) as its change report: a plain write of the
/// document and its rendition. Answers the files written (none when it
/// named it already).
List<String> _recordChangeReport(String prmPath, String index) {
  const path = 'PRM/deliveryRecord/content';
  final text = File(prmPath).readAsStringSync();
  final prm = _decodeText(prmPath, text);
  final reference = p.posix.joinAll(
    p.split(
      p.relative(
        p.normalize(p.absolute(index)),
        from: p.dirname(p.normalize(p.absolute(prmPath))),
      ),
    ),
  );
  if (prm.document.formField(path, 'changeReport') == reference) {
    return const [];
  }
  final doc = prm.document..setFormField(path, 'changeReport', reference);
  return _writePrm(prmPath, text, prm, doc, null);
}

/// [doc], the release document [prmPath] read from [text] as [prm], written
/// back with its rendition: the stamp and the YAML layout kept, staged in
/// [stageFolder] (kept) or beside the file (removed), refused when the file
/// moved since it was read. A plain write: no change mark. Answers the
/// files written.
List<String> _writePrm(
  String prmPath,
  String text,
  SpecYamlContents prm,
  SpecDocument doc,
  String? stageFolder,
) {
  final root = somSpecModel.rootByType(_prmRoot);
  final stamp = somWriteStamp(
    somSpecModel.modelVersionString,
    prm.modelVersion,
    keepStamp: true,
  );
  if (stamp == null) {
    throw _Refused({
      'refused': {'code': 'notEditable', 'file': prmPath},
    }, '$prmPath may not be written');
  }
  final encoded = SpecDocumentYaml.encode(
    document: doc,
    tree: _tree(root.type),
    modelVersion: stamp,
    review: prm.review,
  );
  final yaml = keepYamlLayout(text, encoded, _tree(root.type));
  final markdown = renderInDocumentSet(
    somSpecModel,
    doc,
    root,
    prmPath,
    set: [
      SpecSetRenditionMember(renditionFileName(p.basename(prmPath)), doc, root),
    ],
    stamp: stamp,
  );
  if (File(prmPath).readAsStringSync() != text) {
    throw _Refused({
      'refused': {'code': 'revisionConflict', 'file': prmPath},
    }, '$prmPath moved since it was read');
  }
  _stageAndWrite(prmPath, yaml, markdown, stageFolder, null, {
    renditionFileName(p.basename(prmPath)),
  });
  return [prmPath, _renditionOf(prmPath)];
}

/// git's empty tree: what an initial development's artefacts are compared
/// from.
const _emptyTree = '4b825dc642cb6eb9a060e54bf8d69288fbee4904';

/// `generated-artefacts.md`: per part (`extracts`, `ir`, `code`, `tests`)
/// the comparison from [baseRef] (null: the empty tree) to [releaseRef], or
/// the note that it was not given; each part's one-line summary is added to
/// [summaries].
String _generatedArtefacts({
  required String release,
  required Map<String, List<String>> parts,
  required String? baseRef,
  required String releaseRef,
  required int maxLines,
  required List<SpecReleaseArtefactPart> summaries,
}) {
  final given = parts.values.any((l) => l.isNotEmpty);
  String? top;
  String? from, to;
  if (given) {
    top = _git(release, ['rev-parse', '--show-toplevel'])?.trim();
    if (top == null) {
      throw _Refused({
        'refused': {'code': 'notInGit', 'folder': release},
      }, '$release is in no git repository');
    }
    String commit(String ref) {
      final c = _git(top!, [
        'rev-parse',
        '--verify',
        '--quiet',
        '$ref^{commit}',
      ])?.trim();
      if (c == null || c.isEmpty) {
        throw _Refused({
          'refused': {'code': 'refMissing', 'ref': ref},
        }, 'no commit $ref in $top (fetch it first)');
      }
      return c;
    }

    from = baseRef == null ? _emptyTree : commit(baseRef);
    to = commit(releaseRef);
  }
  final b = StringBuffer()
    ..writeln('# Generated Artefacts')
    ..writeln()
    ..writeln(
      given
          ? 'From ${baseRef ?? 'nothing (an initial development)'} to '
                '$releaseRef.'
          : 'No part of the generated artefacts was given.',
    );
  String rel(String folder) => p.posix.joinAll(
    p.split(
      p.relative(
        Directory(folder).resolveSymbolicLinksSync(),
        from: Directory(top!).resolveSymbolicLinksSync(),
      ),
    ),
  );

  const titles = {
    'extracts': 'CodeSpecs Extracts',
    'ir': 'IR',
    'code': 'Code',
    'tests': 'Tests',
  };
  for (final MapEntry(key: part, value: folders) in parts.entries) {
    b
      ..writeln()
      ..writeln('## ${titles[part]}')
      ..writeln();
    if (folders.isEmpty) {
      final why = 'no --$part given';
      b.writeln('Not given: $why.');
      summaries.add(SpecReleaseArtefactPart(part, false, why));
      continue;
    }
    if (part == 'extracts') {
      final summary = _extractComparison(
        b,
        top!,
        rel(folders.single),
        folders.single,
        baseRef == null ? null : from!,
      );
      summaries.add(SpecReleaseArtefactPart(part, true, summary));
      continue;
    }
    var files = 0, added = 0, removed = 0;
    for (final (i, folder) in folders.indexed) {
      // A blank line before each folder's heading after the first (MD022).
      if (i > 0) b.writeln();
      final (f, a, d) = _folderDiff(b, top!, rel(folder), from!, to!, maxLines);
      files += f;
      added += a;
      removed += d;
    }
    summaries.add(
      SpecReleaseArtefactPart(
        part,
        true,
        '$files file(s), +$added -$removed lines',
      ),
    );
  }
  return b.toString();
}

/// One folder's `git diff` from [from] to [to] into [b]: the summary, then
/// one fenced diff per file, cut after [maxLines] lines. Answers (files,
/// added, removed).
(int, int, int) _folderDiff(
  StringBuffer b,
  String top,
  String folder,
  String from,
  String to,
  int maxLines,
) {
  final numstat =
      (_git(top, ['diff', '--numstat', from, to, '--', folder]) ?? '')
          .split('\n')
          .where((l) => l.isNotEmpty)
          .map((l) => l.split('\t'))
          .toList();
  var added = 0, removed = 0;
  for (final n in numstat) {
    added += int.tryParse(n[0]) ?? 0;
    removed += int.tryParse(n[1]) ?? 0;
  }
  b
    ..writeln('### `$folder`')
    ..writeln()
    ..writeln(
      numstat.isEmpty
          ? 'No change.'
          : '${numstat.length} file(s) changed, +$added -$removed lines.',
    );
  for (final n in numstat) {
    final file = n.sublist(2).join('\t');
    b
      ..writeln()
      ..writeln('#### `$file`')
      ..writeln();
    if (n[0] == '-') {
      b.writeln('A binary file: not rendered.');
      continue;
    }
    final diff = (_git(top, ['diff', from, to, '--', file]) ?? '').trimRight();
    final lines = diff.split('\n');
    b.writeln('+${n[0]} -${n[1]} lines, a diff of ${lines.length} lines.');
    final shown = lines.length > maxLines ? lines.sublist(0, maxLines) : lines;
    final fence = _fenceFor(shown);
    b
      ..writeln()
      ..writeln('${fence}diff')
      ..writeln(shown.join('\n'))
      ..writeln(fence);
    if (shown.length < lines.length) {
      b
        ..writeln()
        ..writeln(
          'Cut after $maxLines of ${lines.length} lines; the full diff: '
          '`git diff $from $to -- $file`.',
        );
    }
  }
  return (numstat.length, added, removed);
}

/// A backtick fence longer than any backtick run in [lines].
String _fenceFor(List<String> lines) {
  var longest = 0;
  for (final m in RegExp('`+').allMatches(lines.join('\n'))) {
    if (m.group(0)!.length > longest) longest = m.group(0)!.length;
  }
  return '`' * (longest < 3 ? 3 : longest + 1);
}

/// The extract comparison into [b]: the release's extracts in [folder] (on
/// disk) against the same folder ([relFolder] in [top]) at [from] (null: an
/// initial development, compared with nothing), area by area and entry by
/// entry — an entry is its path, field and form field. Answers the summary.
String _extractComparison(
  StringBuffer b,
  String top,
  String relFolder,
  String folder,
  String? from,
) {
  Map<String, CodeSpecsExtract> read(Map<String, String> texts) => {
    for (final MapEntry(:key, :value) in texts.entries)
      key: () {
        try {
          return CodeSpecsExtract.fromYaml(value, source: key);
        } on Object catch (x) {
          throw _Refused({
            'refused': {'code': 'extractsInvalid', 'file': key},
          }, '$key does not read: $x');
        }
      }(),
  };
  final now = read({
    for (final f in Directory(folder).listSync().whereType<File>().where(
      (f) => f.path.endsWith('.extract.yaml'),
    ))
      p.basename(f.path): f.readAsStringSync(),
  });
  final listed = from == null
      ? const <String>[]
      : (_git(top, ['ls-tree', '--name-only', from, '--', '$relFolder/']) ?? '')
            .split('\n')
            .where((l) => l.endsWith('.extract.yaml'))
            .toList();
  final then = read({
    for (final f in listed)
      p.posix.basename(f): _git(top, ['show', '$from:$f'])!,
  });
  String key(CodeSpecsExtractEntry e) =>
      '${e.path}\u0000${e.fieldName}\u0000${e.formField ?? ''}';
  String label(CodeSpecsExtractEntry e) =>
      '`${e.path}` ${e.formField ?? e.fieldName}';
  String short(String v) {
    final one = v.replaceAll('\n', ' ');
    return one.length > 80 ? '${one.substring(0, 77)}...' : one;
  }

  final names = {...now.keys, ...then.keys}.toList()..sort();
  var areas = 0, total = 0;
  b.writeln(
    '`$relFolder` against ${from == null ? 'nothing' : 'the base'}, entry '
    'by entry.',
  );
  for (final name in names) {
    final a = {for (final e in then[name]?.entries ?? const []) key(e): e};
    final z = {for (final e in now[name]?.entries ?? const []) key(e): e};
    final lines = <String>[
      for (final MapEntry(:key, value: e) in z.entries)
        if (!a.containsKey(key))
          '- added: ${label(e)}: ${short(e.value)}'
        else if (a[key]!.value != e.value)
          '- changed: ${label(e)}: ${short(a[key]!.value)} → ${short(e.value)}',
      for (final MapEntry(:key, value: e) in a.entries)
        if (!z.containsKey(key)) '- removed: ${label(e)}: ${short(e.value)}',
    ];
    final area = (now[name] ?? then[name])!.area;
    b
      ..writeln()
      ..writeln('### ${area.code} ${area.canonicalId}')
      ..writeln();
    if (lines.isEmpty) {
      b.writeln('No change (${z.length} entries).');
      continue;
    }
    areas++;
    total += lines.length;
    b
      ..writeln('${lines.length} change(s) of ${z.length} entries.')
      ..writeln()
      ..writeln(lines.join('\n'));
  }
  return '${names.length} area(s), $total entry change(s) in $areas area(s)';
}

// ---------------------------------------------------------------------------
// :spec-change-set
// ---------------------------------------------------------------------------

/// `:spec-change-set` `--prm <file> [--blueprint <file>]`
/// `(--ops <file> | <shorthand>) [--stage-folder <dir>]`
/// `[--expected-revision <rev>] [--dry-run] [--json]`.
ArgParser specChangeSetParser() => ArgParser()
  ..addFlag(
    'force',
    help:
        'Overwrite a rendition that holds answers, comments or replies its '
        'YAML lacks (they are lost); without it such a write is refused '
        '(renditionHoldsReview): import them first with :spec-import-answers.',
    negatable: false,
  )
  ..addOption(
    'prm',
    help: "The release's release document (*.prm.tomspecs.yaml).",
    valueHelp: 'file',
  )
  ..addOption(
    'blueprint',
    help:
        "The release's Solution Blueprint: links are resolved against it and "
        "a C item's features against the dependency changes; without it "
        'only the links\' prefixes are checked (featureCheck: notRun).',
    valueHelp: 'file',
  )
  ..addOption(
    'ops',
    help:
        'A YAML or JSON list of operations, applied in order, all or '
        'nothing: {op: add, todo, category, title, source, links, status}, '
        '{op: take|remove, item}, {op: drop, item, reason}, '
        '{op: move, item, to, reason}.',
    valueHelp: 'file',
  )
  ..addOption(
    'add',
    help: 'Add an item planned as this todo (with --category, --title).',
    valueHelp: 'quest/id',
  )
  ..addOption('category', help: 'With --add: A to F.', valueHelp: 'c')
  ..addOption('title', help: "With --add: the item's title.", valueHelp: 't')
  ..addOption(
    'source',
    help: 'With --add: request, issue, feature, stage or team.',
    valueHelp: 's',
  )
  ..addMultiOption(
    'link',
    help: 'With --add: a feature, requirement or stage it concerns.',
    valueHelp: 'section id',
  )
  ..addOption(
    'status',
    help: 'With --add: proposed (default) or taken.',
    valueHelp: 's',
  )
  ..addOption('take', help: 'Take a proposed item.', valueHelp: 'CHI-ITEM-n')
  ..addOption(
    'remove',
    help: 'Remove a proposed or taken item.',
    valueHelp: 'CHI-ITEM-n',
  )
  ..addOption(
    'drop',
    help: 'Drop an item from specified on (with --reason).',
    valueHelp: 'CHI-ITEM-n',
  )
  ..addOption(
    'move',
    help: 'Move an item from specified on (with --to, --reason).',
    valueHelp: 'CHI-ITEM-n',
  )
  ..addOption('to', help: 'With --move: the release.', valueHelp: 'version')
  ..addOption('reason', help: 'With --drop and --move: why.', valueHelp: 'r')
  ..addOption(
    'stage-folder',
    help:
        'Stage the new document here before it is copied over the document '
        'of record, and keep that copy. Without it the stage is a scratch '
        'file beside the document, removed.',
    valueHelp: 'dir',
  )
  ..addOption(
    'expected-revision',
    help:
        "The release document's revision as last read (the sha256 of its "
        'bytes); refused when it moved since.',
    valueHelp: 'rev',
  )
  ..addFlag(
    'dry-run',
    help: 'Answer the operations, write nothing.',
    negatable: false,
  )
  ..addFlag('json', help: 'Print the result as JSON.', negatable: false)
  ..addFlag(
    'help',
    abbr: 'h',
    help: 'Show usage information.',
    negatable: false,
  );

const _changeSetUsage =
    'spec-change-set --prm <file> [--blueprint <file>] '
    '(--ops <file> | --add <quest>/<id> --category <c> --title <t> | '
    '--take <item> | --remove <item> | --drop <item> --reason <r> | '
    '--move <item> --to <version> --reason <r>)';

/// `:spec-change-set`: the change set of a release written — change items
/// added, taken, removed, dropped and moved in its `PRM`
/// (`tom_specs_release_cycles.md` §RCY-MOD).
///
/// Exit codes: `0` applied (or a dry run), `1` an operation refused (nothing
/// written), `2` a usage error or a refusal.
Future<int> runSpecChangeSet(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) async {
  final o = out ?? stdout;
  final e = err ?? stderr;
  final parser = specChangeSetParser();
  ArgResults? r;
  try {
    try {
      r = parser.parse(arguments);
      _takeForce(parser, r);
    } on FormatException catch (x) {
      throw _UsageError(x.message);
    }
    if (r.flag('help')) {
      o
        ..writeln('Usage: tomspecs :$_changeSetUsage [options]')
        ..writeln()
        ..writeln(
          "Write a release's change set: change items added, taken, removed, "
          'dropped and moved in its release document, all or nothing. '
          'Planning state: no change marks are written.',
        )
        ..writeln()
        ..writeln(parser.usage);
      return 0;
    }
    if (r.rest.isNotEmpty) {
      throw _UsageError('unexpected argument: ${r.rest.first}');
    }
    return _changeSet(r, o);
  } on _UsageError catch (x) {
    e
      ..writeln('error: ${x.message}')
      ..writeln('Usage: tomspecs :$_changeSetUsage [options]')
      ..writeln(parser.usage);
    return 2;
  } on _Refused catch (x) {
    if (r?.flag('json') ?? false) o.writeln(jsonEncode(x.json));
    e.writeln('refused: ${x.message}');
    return 2;
  }
}

/// The operations [r] names: `--ops`, or one shorthand.
List<SpecChangeSetOp> _changeSetOps(ArgResults r) {
  const shorthands = ['add', 'take', 'remove', 'drop', 'move'];
  final given = [
    if (r.option('ops') != null) 'ops',
    for (final s in shorthands)
      if (r.option(s) != null) s,
  ];
  if (given.length != 1) {
    throw _UsageError(
      given.isEmpty
          ? 'give --ops or one of --add, --take, --remove, --drop, --move'
          : 'give one of --ops, --add, --take, --remove, --drop, --move, not '
                '${given.map((g) => '--$g').join(' and ')}',
    );
  }
  final which = given.single;
  if (which == 'ops') {
    final path = r.option('ops')!;
    final Object? list;
    try {
      list = _plain(loadYaml(_readFile(path)));
    } on YamlException catch (x) {
      throw _Refused({
        'refused': {'code': 'opsInvalid', 'file': path},
      }, '$path does not read as YAML or JSON: ${x.message}');
    }
    if (list is! List || list.any((x) => x is! Map)) {
      throw _Refused({
        'refused': {'code': 'opsInvalid', 'file': path},
      }, '$path holds no list of operations');
    }
    return [for (final m in list.cast<Map>()) SpecChangeSetOp.fromJson(m)];
  }
  final value = r.option(which)!;
  return [
    switch (which) {
      'add' => SpecChangeSetOp(
        op: 'add',
        todo: value,
        category: r.option('category'),
        title: r.option('title'),
        source: r.option('source'),
        links: r.multiOption('link'),
        status: r.option('status'),
      ),
      _ => SpecChangeSetOp(
        op: which,
        item: value,
        reason: r.option('reason'),
        to: r.option('to'),
      ),
    },
  ];
}

/// [value] from `loadYaml` as plain lists, maps and scalars.
Object? _plain(Object? value) => switch (value) {
  YamlMap m => {for (final e in m.entries) '${e.key}': _plain(e.value)},
  YamlList l => [for (final x in l) _plain(x)],
  _ => value,
};

int _changeSet(ArgResults r, StringSink o) {
  final prmPath = _required(r, 'prm');
  final json = r.flag('json');
  final dryRun = r.flag('dry-run');
  final ops = _changeSetOps(r);
  final text = _readFile(prmPath);
  final revision = specDocumentRevision(text);
  final expected = r.option('expected-revision');
  if (expected != null && expected != revision) {
    throw _Refused(
      {
        'refused': {
          'code': 'revisionConflict',
          'file': prmPath,
          'expected': expected,
          'actual': revision,
        },
      },
      '$prmPath moved since it was read (revision $revision, expected '
      '$expected)',
    );
  }
  final prm = _decodeText(prmPath, text);
  final blueprintPath = r.option('blueprint');
  final blueprint = blueprintPath == null
      ? null
      : _decodeToRead(blueprintPath, _readFile(blueprintPath));

  final SpecChangeSetResult result;
  try {
    result = applyChangeSetOps(
      somSpecModel,
      prm.document,
      ops,
      blueprint: blueprint,
    );
  } on SpecChangeSetError catch (x) {
    throw _Refused({'refused': x.toJson()}, '$prmPath: ${x.message}');
  }

  final written = <String>[];
  String? newRevision;
  if (result.applied && !dryRun) {
    written.addAll(
      _writePrm(prmPath, text, prm, result.prm!, r.option('stage-folder')),
    );
    newRevision = specDocumentRevision(File(prmPath).readAsStringSync());
  }
  if (json) {
    o.writeln(
      jsonEncode({
        ...result.toJson(),
        'revision': revision,
        'newRevision': newRevision,
        'written': written,
        'dryRun': dryRun,
      }),
    );
  } else {
    for (final x in result.ops) {
      o.writeln(
        x.refused == null
            ? '  ${x.op} ${x.item}: ${x.status}'
                  '${x.confirm.isEmpty ? '' : ' (confirm: ${x.confirm.join(', ')})'}'
            : '  ${x.op}${x.item == null ? '' : ' ${x.item}'}: refused '
                  '${x.refused!.name} — ${x.message}',
      );
    }
    o.writeln(
      'spec-change-set: ${result.ops.length} operation(s), '
      '${result.applied ? (dryRun ? 'applied (dry run, nothing written)' : 'written to $prmPath') : '${result.refusals.length} refused, nothing written'}'
      '${result.featureCheck == 'notRun' ? '; featureCheck: notRun (no --blueprint)' : ''}',
    );
  }
  return result.applied ? 0 : 1;
}

// ---------------------------------------------------------------------------
// :spec-merge
// ---------------------------------------------------------------------------

/// `:spec-merge` `(--base <set> | --base-ref <ref>:<path>)`
/// `(--ours <set> | --ours-ref <ref>:<path>)`
/// `(--theirs <set> | --theirs-ref <ref>:<path>) [--out <folder>]`
/// `[--path <document path>] [--report <file>] [--stage-folder <dir>]`
/// `[--expected-revision <file>=<rev>]... [--dry-run] [--json]`.
ArgParser specMergeParser() {
  final p = ArgParser()
    ..addFlag(
      'force',
      help:
          'Overwrite a rendition that holds answers, comments or replies its '
          'YAML lacks (they are lost); without it such a write is refused '
          '(renditionHoldsReview): import them first with :spec-import-answers.',
      negatable: false,
    );
  for (final (side, what) in [
    ('base', 'The common base'),
    ('ours', 'Our version, written in place unless --out'),
    ('theirs', 'Their version'),
  ]) {
    p
      ..addMultiOption(
        side,
        help:
            '$what: *.tomspecs.yaml files or a folder (its *.tomspecs.yaml '
            'directly in it); repeatable. Files of one root are fragments of '
            'one document.',
        valueHelp: 'file|folder',
      )
      ..addOption(
        '$side-ref',
        help:
            '$what at a git version: <ref>:<path>, a file or a folder, read '
            'through git ls-tree and git show (never a checkout).',
        valueHelp: 'ref:path',
      );
  }
  return p
    ..addOption(
      'repo',
      help:
          'The folder a --<side>-ref path is relative to, in its git '
          'repository; default the current directory.',
      valueHelp: 'dir',
    )
    ..addOption(
      'out',
      help:
          'Write the merged documents into this folder instead of over '
          '--ours.',
      valueHelp: 'folder',
    )
    ..addOption(
      'path',
      help:
          'Take their changes at or below this document path only; its '
          "root's document alone is merged.",
      valueHelp: 'path',
    )
    ..addOption(
      'report',
      help: 'Write the Markdown report to this file.',
      valueHelp: 'file.md',
    )
    ..addOption(
      'stage-folder',
      help:
          'Stage the written documents here before they are copied over the '
          'documents of record, and keep that copy.',
      valueHelp: 'dir',
    )
    ..addMultiOption(
      'expected-revision',
      help:
          "A document of ours's revision as last read, <file>=<sha256 of its "
          'bytes>; refused when it moved since. Repeatable.',
      valueHelp: 'file=rev',
    )
    ..addFlag(
      'dry-run',
      help: 'Merge and report, write nothing.',
      negatable: false,
    )
    ..addFlag('json', help: 'Print the result as JSON.', negatable: false)
    ..addFlag(
      'help',
      abbr: 'h',
      help: 'Show usage information.',
      negatable: false,
    );
}

const _mergeUsage =
    'spec-merge --base <set> --ours <set> --theirs <set> [--out <folder>]';

/// `:spec-merge`: the three-way merge of two versions of a specification
/// against their common base (`tom_specs_release_cycles.md` §RCY-PAR-TAK).
///
/// Exit codes: `0` merged clean (or a dry run of one), `1` merged with
/// conflicts (written as `X-<n>` blocks), `2` a usage error or a refusal.
Future<int> runSpecMerge(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) async {
  final o = out ?? stdout;
  final e = err ?? stderr;
  final parser = specMergeParser();
  ArgResults? r;
  try {
    try {
      r = parser.parse(arguments);
      _takeForce(parser, r);
    } on FormatException catch (x) {
      throw _UsageError(x.message);
    }
    if (r.flag('help')) {
      o
        ..writeln('Usage: tomspecs :$_mergeUsage [options]')
        ..writeln()
        ..writeln(
          'Merge two versions of a specification against their common base, '
          'per document and per section: items added, removed and moved, '
          'values merged, conflicts left as X-<n> blocks to decide.',
        )
        ..writeln()
        ..writeln(parser.usage);
      return 0;
    }
    if (r.rest.isNotEmpty) {
      throw _UsageError('unexpected argument: ${r.rest.first}');
    }
    return _merge(r, o);
  } on _UsageError catch (x) {
    e
      ..writeln('error: ${x.message}')
      ..writeln('Usage: tomspecs :$_mergeUsage [options]')
      ..writeln(parser.usage);
    return 2;
  } on _Refused catch (x) {
    if (r?.flag('json') ?? false) o.writeln(jsonEncode(x.json));
    e.writeln('refused: ${x.message}');
    return 2;
  }
}

/// One input document of a merge: its name (file name), and for a file of
/// ours its path, text and contents (what it is written back with).
class _MergeInput {
  _MergeInput(this.name, this.doc, {this.file, this.text, this.contents});
  final String name;
  final SpecDocument doc;
  final String? file;
  final String? text;
  final SpecYamlContents? contents;
}

/// The documents of one side: `--<side>` files or folders, or
/// `--<side>-ref`. Renditions are never read: a side is its YAML.
List<_MergeInput> _mergeSide(ArgResults r, String side) {
  final files = r.multiOption(side);
  final ref = r.option('$side-ref');
  if ((files.isEmpty) == (ref == null)) {
    throw _UsageError('give --$side or --$side-ref, once');
  }
  if (ref != null) {
    final (docs, _) = _readRefSide(ref, repo: r.option('repo'));
    return [
      for (final MapEntry(:key, :value) in docs.entries)
        _MergeInput(key, value),
    ];
  }
  final paths = <String>[];
  for (final f in files) {
    if (Directory(f).existsSync()) {
      paths.addAll(
        Directory(f)
            .listSync()
            .whereType<File>()
            .map((x) => x.path)
            .where((x) => x.endsWith('.tomspecs.yaml'))
            .toList()
          ..sort(),
      );
    } else if (File(f).existsSync()) {
      if (!f.endsWith('.tomspecs.yaml')) {
        throw _UsageError(
          '$f is no *.tomspecs.yaml: a merge reads the YAML of record, never '
          'a rendition',
        );
      }
      paths.add(f);
    } else {
      throw _UsageError('no such file or folder: $f');
    }
  }
  return [
    for (final path in paths)
      () {
        final text = File(path).readAsStringSync();
        final contents = _decodeText(path, text);
        return _MergeInput(
          p.basename(path),
          contents.document,
          file: path,
          text: text,
          contents: contents,
        );
      }(),
  ];
}

/// [file] as one name whichever way it was given: absolute, symbolic links
/// resolved when it exists.
String _canonicalFile(String file) => File(file).existsSync()
    ? File(file).resolveSymbolicLinksSync()
    : p.normalize(p.absolute(file));

/// [inputs] grouped by the root they populate: root type → inputs.
Map<String, List<_MergeInput>> _byRoot(List<_MergeInput> inputs) {
  final refl = SpecReflection(somSpecModel);
  final out = <String, List<_MergeInput>>{};
  for (final i in inputs) {
    final root = somSpecModel.roots
        .where((x) => i.doc.hasValuesUnder(refl.rootSegment(x)))
        .firstOrNull;
    if (root == null) {
      throw _Refused({
        'refused': {'code': 'noRoot', 'file': i.file ?? i.name},
      }, '${i.file ?? i.name} holds no value of any root');
    }
    out.putIfAbsent(root.type, () => []).add(i);
  }
  return out;
}

/// The one document [inputs] (fragments of one root) make.
SpecDocument _assembled(List<_MergeInput>? inputs, String what) {
  if (inputs == null || inputs.isEmpty) return SpecDocument();
  if (inputs.length == 1) return inputs.single.doc;
  final a = SpecDocument.assemble({for (final i in inputs) i.name: i.doc});
  if (!a.ok) {
    throw _Refused({
      'refused': {
        'code': 'fragmentsOverlap',
        'side': what,
        'documents': [for (final i in inputs) i.name],
      },
    }, 'the $what fragments ${inputs.map((i) => i.name).join(', ')} overlap');
  }
  return a.document!;
}

int _merge(ArgResults r, StringSink o) {
  final outDir = r.option('out');
  final json = r.flag('json');
  final dryRun = r.flag('dry-run');
  final scope = r.option('path');
  if (outDir == null && r.option('ours-ref') != null) {
    throw const _UsageError(
      'ours at a git version is not written: give --out, or --ours files',
    );
  }
  final base = _byRoot(_mergeSide(r, 'base'));
  final ours = _byRoot(_mergeSide(r, 'ours'));
  final theirs = _byRoot(_mergeSide(r, 'theirs'));

  // The revisions ours was read at.
  final expected = <String, String>{};
  for (final spec in r.multiOption('expected-revision')) {
    final eq = spec.lastIndexOf('=');
    if (eq <= 0) {
      throw _UsageError('--expected-revision $spec is not <file>=<revision>');
    }
    expected[_canonicalFile(spec.substring(0, eq))] = spec.substring(eq + 1);
  }
  for (final i in ours.values.expand((l) => l)) {
    if (i.file == null) continue;
    final want = expected.remove(_canonicalFile(i.file!));
    if (want != null && want != specDocumentRevision(i.text!)) {
      throw _Refused({
        'refused': {
          'code': 'revisionConflict',
          'file': i.file,
          'expected': want,
          'actual': specDocumentRevision(i.text!),
        },
      }, '${i.file} moved since it was read');
    }
  }
  if (expected.isNotEmpty) {
    throw _UsageError(
      '--expected-revision names ${expected.keys.first}, no document of ours',
    );
  }

  final refl = SpecReflection(somSpecModel);
  final scopeRoot = scope == null
      ? null
      : refl.rootForSegment(scope.split('/').first)?.type;
  if (scope != null && scopeRoot == null) {
    throw _UsageError('--path $scope names no root of the model');
  }
  final roots = {...base.keys, ...ours.keys, ...theirs.keys}.toList()..sort();
  final results = <String, (String, SpecThreeWayResult)>{};
  // The written documents, by output path: (yaml, root type, doc).
  final writes = <String, (SpecDocument, String, _MergeInput?)>{};
  for (final root in roots) {
    if (scopeRoot != null && root != scopeRoot) continue;
    final b = _assembled(base[root], 'base');
    final us = _assembled(ours[root], 'ours');
    final th = _assembled(theirs[root], 'theirs');
    final result = mergeThreeWay(
      b,
      us,
      th,
      SpecThreeWayOptions(model: somSpecModel, path: scope),
    );
    final mine = ours[root] ?? const <_MergeInput>[];
    final name = mine.isNotEmpty
        ? mine.first.name
        : (theirs[root] ?? base[root])!.first.name;
    results[root] = (name, result);
    if (jsonEncode(result.merged.toJson()) == jsonEncode(us.toJson()) &&
        outDir == null) {
      continue; // nothing to write
    }
    final parts = mine.length > 1
        ? splitIntoFragments(somSpecModel, result.merged, {
            for (final i in mine) i.name: i.doc,
          })
        : {name: result.merged};
    for (final MapEntry(key: n, value: doc) in parts.entries) {
      final input = mine.where((i) => i.name == n).firstOrNull;
      // A fragment the merge left as it was is not rewritten in place.
      if (outDir == null &&
          input != null &&
          jsonEncode(doc.toJson()) == jsonEncode(input.doc.toJson())) {
        continue;
      }
      final target = outDir != null ? p.join(outDir, n) : input!.file!;
      writes[target] = (doc, root, input);
    }
  }

  // The renditions are rendered with the whole merged set, so the links
  // between its documents resolve.
  final members = [
    for (final MapEntry(key: root, value: (name, res)) in results.entries)
      SpecSetRenditionMember(
        renditionFileName(name),
        res.merged,
        somSpecModel.rootByType(root),
      ),
  ];
  final written = dryRun
      ? <String>[]
      : _writeSpecDocuments(
          writes,
          members,
          outDir: outDir,
          stageFolder: r.option('stage-folder'),
        );

  final conflicts = results.values.fold<int>(
    0,
    (n, x) => n + x.$2.report.conflicts.length,
  );
  final reportPath = r.option('report');
  if (reportPath != null && !dryRun) {
    File(reportPath)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(_mergeReport(results));
    written.add(reportPath);
  }
  if (json) {
    o.writeln(
      jsonEncode({
        'clean': conflicts == 0,
        'conflicts': conflicts,
        'documents': {
          for (final (name, res) in results.values)
            name: {'clean': res.clean, ...res.report.toJson()},
        },
        'written': written,
        'dryRun': dryRun,
      }),
    );
  } else {
    for (final (name, res) in results.values) {
      final rep = res.report;
      o.writeln(
        '  $name: ${rep.merged.length} value(s) merged, '
        '${rep.added.length} added, ${rep.removed.length} removed, '
        '${rep.moved.length} moved, ${rep.conflicts.length} conflict(s)',
      );
    }
    o.writeln(
      'spec-merge: ${results.length} document(s), $conflicts conflict(s)'
      '${dryRun ? ' (dry run, nothing written)' : ', ${written.length} file(s) written'}',
    );
  }
  return conflicts == 0 ? 0 : 1;
}

/// [writes] (output path → document, root type, the input it was read as)
/// written: every YAML encoded with the input's stamp and layout and
/// verified, and every rendition rendered with [members], before any file is
/// written; then each written over its input through the staged write
/// (refused when it moved since read), or into [outDir]. Answers the files
/// written.
List<String> _writeSpecDocuments(
  Map<String, (SpecDocument, String, _MergeInput?)> writes,
  List<SpecSetRenditionMember> members, {
  String? outDir,
  String? stageFolder,
}) {
  final ready = <(String, String, String, _MergeInput?)>[];
  for (final MapEntry(key: path, value: (doc, root, input)) in writes.entries) {
    final stamp = input?.contents == null
        ? somSpecModel.modelVersionString
        : somWriteStamp(
            somSpecModel.modelVersionString,
            input!.contents!.modelVersion,
            keepStamp: true,
          );
    if (stamp == null) {
      throw _Refused({
        'refused': {'code': 'notEditable', 'file': input?.file ?? path},
      }, '${input?.file ?? path} may not be written');
    }
    final encoded = SpecDocumentYaml.encode(
      document: doc,
      tree: _tree(root),
      modelVersion: stamp,
      review: input?.contents?.review,
    );
    final yaml = input?.text == null
        ? encoded
        : keepYamlLayout(input!.text!, encoded, _tree(root));
    final again = SpecDocumentYaml.decode(yaml, _tree(root));
    if (jsonEncode(again.document.toJson()) != jsonEncode(doc.toJson())) {
      throw _Refused({
        'refused': {'code': 'verification', 'file': path},
      }, 'the YAML written for $path does not decode to the document');
    }
    final markdown = renderInDocumentSet(
      somSpecModel,
      doc,
      somSpecModel.rootByType(root),
      path,
      set: members,
      stamp: stamp,
    );
    ready.add((path, yaml, markdown, input));
  }
  if (outDir == null) {
    for (final (path, _, _, input) in ready) {
      if (File(path).readAsStringSync() != input!.text) {
        throw _Refused({
          'refused': {'code': 'revisionConflict', 'file': path},
        }, '$path moved since it was read');
      }
    }
  }
  // Every rendition first: one refused leaves everything as it was.
  for (final (path, _, _, _) in ready) {
    _guardRendition(path);
  }
  final written = <String>[];
  for (final (path, yaml, markdown, _) in ready) {
    if (outDir == null) {
      _stageAndWrite(path, yaml, markdown, stageFolder, null, {
        for (final m in members) m.file,
      });
    } else {
      Directory(outDir).createSync(recursive: true);
      _writeAtomic(path, yaml);
      _writeAtomic(_renditionOf(path), markdown);
    }
    written
      ..add(path)
      ..add(_renditionOf(path));
  }
  return written;
}

/// The Markdown report of a merge: per document what was taken from which
/// side, the conflicts with base, ours and theirs, and the items added,
/// removed and moved.
String _mergeReport(Map<String, (String, SpecThreeWayResult)> results) {
  final b = StringBuffer()..writeln('# Merge Report');
  String cell(String s) {
    final one = s.replaceAll('\n', ' ').replaceAll('|', r'\|');
    return one.length > 80 ? '${one.substring(0, 77)}...' : one;
  }

  for (final (name, res) in results.values) {
    final rep = res.report;
    b
      ..writeln()
      ..writeln('## $name')
      ..writeln()
      ..writeln(
        res.clean
            ? 'Merged clean.'
            : '${rep.conflicts.length} conflict(s), left as blocks to '
                  'decide.',
      );
    if (rep.conflicts.isNotEmpty) {
      b
        ..writeln()
        ..writeln('### Conflicts')
        ..writeln()
        ..writeln('| Id | Topic | Path | Base | Ours | Theirs |')
        ..writeln('| --- | --- | --- | --- | --- | --- |');
      for (final c in rep.conflicts) {
        final where =
            '${c.path}${c.field == null ? '' : ' ${c.field}'}'
            '${c.paragraph == null ? '' : ', paragraph ${c.paragraph}'}';
        b.writeln(
          '| ${c.id} | ${c.topic} | `$where` | ${cell(c.base)} | '
          '${cell(c.ours)} | ${cell(c.theirs)} |',
        );
      }
    }
    for (final (title, list) in [
      ('Merged values', rep.merged),
      ('Added', rep.added),
      ('Removed', rep.removed),
      ('Moved', rep.moved),
    ]) {
      if (list.isEmpty) continue;
      b
        ..writeln()
        ..writeln('### $title')
        ..writeln();
      for (final x in list) {
        b.writeln(
          '- `${x.path}${x.field == null ? '' : ' ${x.field}'}`: ${x.kind} '
          '(${x.from})',
        );
      }
    }
  }
  return b.toString();
}

// ---------------------------------------------------------------------------
// :spec-take-in
// ---------------------------------------------------------------------------

/// `:spec-take-in` `--release <folder> --from <folder> --base <folder>`
/// `[--impact <file>] [--phase <n>] [--releases <dir>] [--report <file>]`
/// `[--date <date>] [--author <id>] [--stage-folder <dir>]`
/// `[--expected-revision <file>=<rev>]... [--dry-run] [--json]`.
ArgParser specTakeInParser() => ArgParser()
  ..addFlag(
    'force',
    help:
        'Overwrite a rendition that holds answers, comments or replies its '
        'YAML lacks (they are lost); without it such a write is refused '
        '(renditionHoldsReview): import them first with :spec-import-answers.',
    negatable: false,
  )
  ..addOption(
    'release',
    help:
        'The folder of the release in work: its *.prm.tomspecs.yaml and its '
        'documents/ (written).',
    valueHelp: 'folder',
  )
  ..addOption(
    'from',
    help: "The other line's released folder, taken in (read only).",
    valueHelp: 'folder',
  )
  ..addOption(
    'base',
    help: "The two releases' common base release's folder (read only).",
    valueHelp: 'folder',
  )
  ..addOption(
    'impact',
    help:
        "The release's impact set (impact/impact_set.yaml): the taken-in "
        'paths are set against its written and relied-on sections.',
    valueHelp: 'file',
  )
  ..addOption(
    'phase',
    help: 'The phase the release is in; past Phase 3 a take-in is refused.',
    valueHelp: 'n',
  )
  ..addOption(
    'releases',
    help:
        "The folder holding the product's release folders: their release "
        'documents complete the base chains.',
    valueHelp: 'dir',
  )
  ..addOption(
    'report',
    help: 'Write the overlap report (Markdown) to this file.',
    valueHelp: 'file.md',
  )
  ..addOption(
    'date',
    help: 'The date the take-in records (YYYY-MM-DD); default today.',
    valueHelp: 'date',
  )
  ..addOption(
    'author',
    help: 'The review member the marks are attributed to.',
    valueHelp: 'id',
  )
  ..addOption(
    'stage-folder',
    help:
        'Stage the written documents here before they are copied over the '
        'documents of record, and keep that copy.',
    valueHelp: 'dir',
  )
  ..addMultiOption(
    'expected-revision',
    help:
        "A document's revision as last read, <file>=<sha256 of its bytes>; "
        'refused when it moved since. Repeatable.',
    valueHelp: 'file=rev',
  )
  ..addFlag(
    'dry-run',
    help: 'Take in and report, write nothing.',
    negatable: false,
  )
  ..addFlag('json', help: 'Print the result as JSON.', negatable: false)
  ..addFlag(
    'help',
    abbr: 'h',
    help: 'Show usage information.',
    negatable: false,
  );

const _takeInUsage =
    'spec-take-in --release <folder> --from <folder> --base <folder>';

/// `:spec-take-in`: another line's released release merged into a release
/// in work as marked changes, up to the end of its Phase 3
/// (`tom_specs_release_cycles.md` §RCY-PAR-TAK).
///
/// Exit codes: `0` taken in clean, or nothing new; `1` taken in with
/// conflicts left as blocks; `2` a usage error or a refusal.
Future<int> runSpecTakeIn(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) async {
  final o = out ?? stdout;
  final e = err ?? stderr;
  final parser = specTakeInParser();
  ArgResults? r;
  try {
    try {
      r = parser.parse(arguments);
      _takeForce(parser, r);
    } on FormatException catch (x) {
      throw _UsageError(x.message);
    }
    if (r.flag('help')) {
      o
        ..writeln('Usage: tomspecs :$_takeInUsage [options]')
        ..writeln()
        ..writeln(
          "Take another line's released release into a release in work: "
          'merged three-way against their common base, every taken-in change '
          'marked with its qualified items, conflicts left as blocks, the '
          'take-in recorded, the checks run and the overlap with the impact '
          'set reported.',
        )
        ..writeln()
        ..writeln(parser.usage);
      return 0;
    }
    if (r.rest.isNotEmpty) {
      throw _UsageError('unexpected argument: ${r.rest.first}');
    }
    return _takeIn(r, o);
  } on _UsageError catch (x) {
    e
      ..writeln('error: ${x.message}')
      ..writeln('Usage: tomspecs :$_takeInUsage [options]')
      ..writeln(parser.usage);
    return 2;
  } on _Refused catch (x) {
    if (r?.flag('json') ?? false) o.writeln(jsonEncode(x.json));
    e.writeln('refused: ${x.message}');
    return 2;
  }
}

/// The documents of a release folder's `documents/`, read with their text.
List<_MergeInput> _folderDocuments(String folder) {
  final dir = Directory(p.join(folder, 'documents'));
  if (!dir.existsSync()) {
    throw _Refused({
      'refused': {'code': 'documentsMissing', 'folder': folder},
    }, '$folder has no documents/ folder');
  }
  return [
    for (final f
        in dir
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.tomspecs.yaml'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path)))
      () {
        final text = f.readAsStringSync();
        final contents = _decodeText(f.path, text);
        return _MergeInput(
          p.basename(f.path),
          contents.document,
          file: f.path,
          text: text,
          contents: contents,
        );
      }(),
  ];
}

/// One side of a take-in from its folder: its documents assembled per root
/// (named by their first fragment) and its release document.
(SpecTakeInSide, Map<String, List<_MergeInput>>, _MergeInput) _takeInSide(
  String folder,
  String what,
) {
  final prmPath = _basePrmOf(folder);
  final prmText = File(prmPath).readAsStringSync();
  final prm = _MergeInput(
    p.basename(prmPath),
    _decodeText(prmPath, prmText).document,
    file: prmPath,
    text: prmText,
    contents: _decodeText(prmPath, prmText),
  );
  final byRoot = _byRoot(_folderDocuments(folder));
  final docs = <String, SpecDocument>{
    for (final inputs in byRoot.values)
      inputs.first.name: _assembled(inputs, what),
  };
  return (SpecTakeInSide(docs, prm.doc), byRoot, prm);
}

int _takeIn(ArgResults r, StringSink o) {
  final releaseDir = _required(r, 'release');
  final fromDir = _required(r, 'from');
  final baseDir = _required(r, 'base');
  final json = r.flag('json');
  final dryRun = r.flag('dry-run');
  for (final d in [releaseDir, fromDir, baseDir]) {
    if (!Directory(d).existsSync()) throw _UsageError('no such folder: $d');
  }
  final phaseText = r.option('phase');
  final phase = phaseText == null ? null : int.tryParse(phaseText);
  if (phaseText != null && phase == null) {
    throw _UsageError('--phase takes a number, not "$phaseText"');
  }
  final date =
      r.option('date') ?? DateTime.now().toIso8601String().substring(0, 10);
  if (!RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}$').hasMatch(date)) {
    throw _UsageError('--date takes YYYY-MM-DD, not "$date"');
  }
  final (release, releaseInputs, releasePrm) = _takeInSide(
    releaseDir,
    'release',
  );
  final (from, _, _) = _takeInSide(fromDir, 'taken-in release');
  final (base, _, _) = _takeInSide(baseDir, 'base');

  // The revisions the release's documents were read at.
  final expected = <String, String>{};
  for (final spec in r.multiOption('expected-revision')) {
    final eq = spec.lastIndexOf('=');
    if (eq <= 0) {
      throw _UsageError('--expected-revision $spec is not <file>=<revision>');
    }
    expected[_canonicalFile(spec.substring(0, eq))] = spec.substring(eq + 1);
  }
  for (final i in [...releaseInputs.values.expand((l) => l), releasePrm]) {
    final want = expected.remove(_canonicalFile(i.file!));
    if (want != null && want != specDocumentRevision(i.text!)) {
      throw _Refused({
        'refused': {
          'code': 'revisionConflict',
          'file': i.file,
          'expected': want,
          'actual': specDocumentRevision(i.text!),
        },
      }, '${i.file} moved since it was read');
    }
  }
  if (expected.isNotEmpty) {
    throw _UsageError(
      '--expected-revision names ${expected.keys.first}, no document of the '
      'release',
    );
  }

  // The product's other release documents, for the base chains.
  final others = <SpecDocument>[];
  final releasesDir = r.option('releases');
  if (releasesDir != null) {
    for (final d in Directory(releasesDir).listSync().whereType<Directory>()) {
      final prms = d
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.prm.tomspecs.yaml'))
          .toList();
      if (prms.length != 1) continue;
      others.add(
        _decodeToRead(prms.single.path, prms.single.readAsStringSync()),
      );
    }
  }
  Map<String, Object?>? impact;
  final impactPath = r.option('impact');
  if (impactPath != null) {
    final Object? data;
    try {
      data = _plain(loadYaml(_readFile(impactPath)));
    } on YamlException catch (x) {
      throw _Refused({
        'refused': {'code': 'impactInvalid', 'file': impactPath},
      }, '$impactPath does not read as YAML: ${x.message}');
    }
    if (data is! Map) {
      throw _Refused({
        'refused': {'code': 'impactInvalid', 'file': impactPath},
      }, '$impactPath holds no impact set');
    }
    impact = data.cast<String, Object?>();
  }

  final SpecTakeInResult result;
  try {
    result = takeIn(
      somSpecModel,
      release: release,
      from: from,
      base: base,
      date: date,
      others: others,
      impact: impact,
      phase: phase,
      author: r.option('author'),
      schemas: tomSpecsSchemaResolver(),
    );
  } on SpecTakeInRefusal catch (x) {
    throw _Refused({'refused': x.toJson()}, x.message);
  }

  final written = <String>[];
  if (!result.alreadyTakenIn && !dryRun) {
    // The changed documents, cut back into their fragments.
    final writes = <String, (SpecDocument, String, _MergeInput?)>{};
    for (final name in result.changed) {
      final entry = releaseInputs.entries
          .where((e) => e.value.first.name == name)
          .firstOrNull;
      if (entry == null) continue; // a root only the taken-in release has
      final inputs = entry.value;
      final parts = inputs.length > 1
          ? splitIntoFragments(somSpecModel, result.documents[name]!, {
              for (final i in inputs) i.name: i.doc,
            })
          : {name: result.documents[name]!};
      for (final MapEntry(key: n, value: doc) in parts.entries) {
        final input = inputs.firstWhere((i) => i.name == n);
        if (jsonEncode(doc.toJson()) == jsonEncode(input.doc.toJson())) {
          continue;
        }
        writes[input.file!] = (doc, entry.key, input);
      }
    }
    final members = [
      for (final MapEntry(key: root, value: inputs) in releaseInputs.entries)
        SpecSetRenditionMember(
          renditionFileName(inputs.first.name),
          result.documents[inputs.first.name] ?? inputs.first.doc,
          somSpecModel.rootByType(root),
        ),
    ];
    written.addAll(
      _writeSpecDocuments(
        writes,
        members,
        stageFolder: r.option('stage-folder'),
      ),
    );
    written.addAll(
      _writePrm(
        releasePrm.file!,
        releasePrm.text!,
        releasePrm.contents!,
        result.prm!,
        r.option('stage-folder'),
      ),
    );
  }
  final reportPath = r.option('report');
  if (reportPath != null && !dryRun && !result.alreadyTakenIn) {
    File(reportPath)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(_takeInReport(result));
    written.add(reportPath);
  }
  if (json) {
    o.writeln(
      jsonEncode({...result.toJson(), 'written': written, 'dryRun': dryRun}),
    );
  } else if (result.alreadyTakenIn) {
    o.writeln(
      'spec-take-in: ${result.version} is taken in already; nothing new',
    );
  } else {
    o.writeln(
      'spec-take-in: ${result.version} taken in — ${result.marks.length} '
      'change(s) marked, ${result.conflictCount} conflict(s), '
      '${result.overlaps.length} overlap(s) with the impact set'
      '${result.impactChecked ? '' : ' (no impact set given)'}'
      '${dryRun ? ' (dry run, nothing written)' : ', ${written.length} file(s) written'}',
    );
  }
  return result.conflictCount == 0 ? 0 : 1;
}

/// The overlap report of a take-in (Markdown).
String _takeInReport(SpecTakeInResult r) {
  final b = StringBuffer()
    ..writeln('# Take-In ${r.version}')
    ..writeln()
    ..writeln(
      '${r.marks.length} change(s) taken in, ${r.conflictCount} conflict(s) '
      'left as blocks.',
    )
    ..writeln()
    ..writeln('## Overlap with the Impact Set')
    ..writeln();
  if (!r.impactChecked) {
    b.writeln(
      'No impact set was given (the release is before its impact walk): '
      'the taken-in paths are listed without their overlap.',
    );
  } else if (r.overlaps.isEmpty) {
    b.writeln('No taken-in change meets a section the impact set lists.');
  } else {
    b
      ..writeln('| Taken-in path | Root | Overlap | Section |')
      ..writeln('| --- | --- | --- | --- |');
    for (final x in r.overlaps) {
      b.writeln('| `${x.path}` | ${x.root} | ${x.overlap} | `${x.section}` |');
    }
  }
  b
    ..writeln()
    ..writeln('## Taken-In Changes')
    ..writeln();
  for (final m in r.marks) {
    b.writeln(
      '- `${m.path}${m.field == null ? '' : ' ${m.field}'}`: ${m.kind}'
      '${m.items.isEmpty ? ' (written plain: no item named)' : ' (${m.items.join(', ')})'}',
    );
  }
  final conflicts = [for (final rep in r.merges.values) ...rep.conflicts];
  if (conflicts.isNotEmpty) {
    b
      ..writeln()
      ..writeln('## Conflicts')
      ..writeln();
    for (final c in conflicts) {
      b.writeln(
        '- ${c.id} ${c.topic}: `${c.path}${c.field == null ? '' : ' ${c.field}'}`',
      );
    }
  }
  return b.toString();
}

// ---------------------------------------------------------------------------
// :spec-replay
// ---------------------------------------------------------------------------

/// `:spec-replay` `--items <folder> --onto <folder> --to <folder>`
/// `--version <v> [--line] [--select <item>…] [--releases <dir>]`
/// `[--stage-folder <dir>] [--dry-run] [--json]`, or
/// `--owe --release <folder> --items <folder> [--date]`.
ArgParser specReplayParser() => ArgParser()
  ..addFlag(
    'force',
    help:
        'Overwrite a rendition that holds answers, comments or replies its '
        'YAML lacks (they are lost); without it such a write is refused '
        '(renditionHoldsReview): import them first with :spec-import-answers.',
    negatable: false,
  )
  ..addOption(
    'items',
    help:
        "The released folder whose change items are replayed (another line's "
        'release; read only).',
    valueHelp: 'folder',
  )
  ..addOption(
    'onto',
    help:
        'The released folder the replay is set up on: the new patch '
        "release's base (read only).",
    valueHelp: 'folder',
  )
  ..addOption(
    'to',
    help: 'The new patch release folder; it must not exist.',
    valueHelp: 'folder',
  )
  ..addOption(
    'version',
    help: "The new patch release's version (a patch step of --onto's).",
    valueHelp: 'version',
  )
  ..addOption(
    'line',
    help: "The new release's line; default that of --onto.",
    valueHelp: 'line',
  )
  ..addMultiOption(
    'select',
    help:
        'Replay only these change items of --items (CHI-ITEM-<n>, repeatable '
        'or comma-separated); default every item it did not drop or move.',
    valueHelp: 'item',
  )
  ..addOption(
    'releases',
    help:
        "The folder holding the product's release folders: the version is "
        'refused when one of them has it.',
    valueHelp: 'dir',
  )
  ..addFlag(
    'owe',
    help:
        'Record instead, in the release document of the release in work '
        '--release, that it owes a replay of --items.',
    negatable: false,
  )
  ..addOption(
    'release',
    help: 'With --owe: the folder of the release in work (its PRM written).',
    valueHelp: 'folder',
  )
  ..addOption(
    'date',
    help: 'With --owe: the date recorded (YYYY-MM-DD); default today.',
    valueHelp: 'date',
  )
  ..addOption(
    'stage-folder',
    help:
        'Stage what is written here before it goes into place, and keep '
        'that copy.',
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

const _replayUsage =
    'spec-replay --items <folder> --onto <folder> --to <folder> '
    '--version <version> | --owe --release <folder> --items <folder>';

/// `:spec-replay`: another line's released release set up as a new patch
/// release on a released release, once the release that receives it is past
/// Phase 3 (`tom_specs_release_cycles.md` §RCY-PAR-REP); with `--owe`, the
/// debt recorded in the release in work.
///
/// Exit codes: `0` set up or recorded (or owed already); `2` a usage error
/// or a refusal, nothing written.
Future<int> runSpecReplay(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) async {
  final o = out ?? stdout;
  final e = err ?? stderr;
  final parser = specReplayParser();
  ArgResults? r;
  try {
    try {
      r = parser.parse(arguments);
      _takeForce(parser, r);
    } on FormatException catch (x) {
      throw _UsageError(x.message);
    }
    if (r.flag('help')) {
      o
        ..writeln('Usage: tomspecs :$_replayUsage [options]')
        ..writeln()
        ..writeln(
          "Set up another line's released release as a new patch release on "
          'a released release: the folder created from --onto, one proposed '
          'change item per replayed item (replaces <version>:<item>), the '
          'version in its replays. With --owe, record in a release in work '
          'that it owes that replay.',
        )
        ..writeln()
        ..writeln(parser.usage);
      return 0;
    }
    if (r.rest.isNotEmpty) {
      throw _UsageError('unexpected argument: ${r.rest.first}');
    }
    return r.flag('owe') ? _owe(r, o) : _replay(r, o);
  } on _UsageError catch (x) {
    e
      ..writeln('error: ${x.message}')
      ..writeln('Usage: tomspecs :$_replayUsage [options]')
      ..writeln(parser.usage);
    return 2;
  } on _Refused catch (x) {
    if (r?.flag('json') ?? false) o.writeln(jsonEncode(x.json));
    e.writeln('refused: ${x.message}');
    return 2;
  }
}

/// The release document of the folder [dir]: its path, text and contents.
(String, String, SpecYamlContents) _prmIn(String dir) {
  if (!Directory(dir).existsSync()) throw _UsageError('no such folder: $dir');
  final path = _basePrmOf(dir);
  final text = File(path).readAsStringSync();
  return (path, text, _decodeText(path, text));
}

int _replay(ArgResults r, StringSink o) {
  for (final only in ['release', 'date']) {
    if (r.option(only) != null) {
      throw _UsageError('--$only belongs to --owe');
    }
  }
  final itemsDir = _required(r, 'items');
  final ontoDir = _required(r, 'onto');
  final to = _required(r, 'to');
  final version = _required(r, 'version');
  final releasesDir = r.option('releases');
  final stageFolder = r.option('stage-folder');
  final dryRun = r.flag('dry-run');
  if (FileSystemEntity.typeSync(to) != FileSystemEntityType.notFound) {
    throw _Refused({
      'refused': {'code': 'targetExists', 'folder': to},
    }, '$to exists; a release folder is created new');
  }
  if (!Directory(ontoDir).existsSync()) {
    throw _UsageError('no such folder: $ontoDir');
  }
  if (releasesDir != null && !Directory(releasesDir).existsSync()) {
    throw _UsageError('no such folder: $releasesDir');
  }
  if (stageFolder != null &&
      Directory(stageFolder).existsSync() &&
      Directory(stageFolder).listSync().isNotEmpty) {
    throw _UsageError('the stage folder $stageFolder is not empty');
  }
  final (_, _, items) = _prmIn(itemsDir);
  final onto = _Base.read(ontoDir, null);
  final product = onto.release?.release.product;
  final releases = releasesDir == null || product == null
      ? const <SpecRelease>[]
      : _readReleases(releasesDir, product);
  final select = r.multiOption('select');

  final SpecReplayResult result;
  try {
    result = replay(
      somSpecModel,
      items: items.document,
      onto: onto.asBase,
      version: version,
      line: r.option('line'),
      select: r.wasParsed('select') ? select : null,
      releases: releases,
      // The new release document's first revision entry is dated today.
      date: DateTime.now().toIso8601String().substring(0, 10),
    );
  } on SpecReplayRefusal catch (x) {
    throw _Refused({'refused': x.toJson()}, x.message);
  } on SpecReleaseFolderRefusal catch (x) {
    throw _Refused({'refused': x.toJson()}, x.message);
  }

  final files = _render(result.folder, onto);
  if (!dryRun) _write(to, stageFolder, files, onto, null);

  if (r.flag('json')) {
    o.writeln(
      jsonEncode({
        ...result.toJson(),
        'to': to,
        'itemsFolder': itemsDir,
        'ontoFolder': ontoDir,
        'dryRun': dryRun,
        'written': files.keys.toList(),
        'copied': onto.copies,
      }),
    );
  } else {
    final rel = result.folder.release;
    o.writeln(
      'RELEASE  ${rel['product']}@${rel['version']} ${rel['kind']}, line '
      '${rel['line']}, ${rel['status']}, base ${rel['base']}',
    );
    o.writeln('REPLAYS  ${result.replayed}');
    for (final i in result.items) {
      o.writeln(
        'ITEM     ${i.item} replaces ${i.replaces}: ${i.title ?? '(untitled)'}'
        '${i.category == null ? '' : ' [${i.category}]'}',
      );
    }
    for (final n in result.folder.documents.keys) {
      o.writeln('DOCUMENT documents/$n');
    }
    for (final c in onto.copies) {
      o.writeln('COPIED   $c');
    }
    o.writeln(
      'replay: ${result.items.length} item(s) of ${result.replayed} set up; '
      '${dryRun ? 'dry run, nothing written' : 'created $to'}',
    );
  }
  return 0;
}

int _owe(ArgResults r, StringSink o) {
  for (final only in ['onto', 'to', 'version', 'line', 'releases']) {
    if (r.option(only) != null) {
      throw _UsageError('--$only does not go with --owe');
    }
  }
  if (r.wasParsed('select')) {
    throw const _UsageError('--select does not go with --owe');
  }
  final releaseDir = _required(r, 'release');
  final itemsDir = _required(r, 'items');
  final date =
      r.option('date') ?? DateTime.now().toIso8601String().substring(0, 10);
  if (!RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}$').hasMatch(date)) {
    throw _UsageError('--date takes YYYY-MM-DD, not "$date"');
  }
  final dryRun = r.flag('dry-run');
  final (prmPath, text, release) = _prmIn(releaseDir);
  final (_, _, items) = _prmIn(itemsDir);

  final SpecOweReplayResult result;
  try {
    result = oweReplay(
      somSpecModel,
      release: release.document,
      items: items.document,
      date: date,
    );
  } on SpecReplayRefusal catch (x) {
    throw _Refused({'refused': x.toJson()}, x.message);
  }
  final written = result.alreadyOwed || dryRun
      ? const <String>[]
      : _writePrm(prmPath, text, release, result.prm, r.option('stage-folder'));

  if (r.flag('json')) {
    o.writeln(
      jsonEncode({
        ...result.toJson(),
        'release': prmPath,
        'date': date,
        'dryRun': dryRun,
        'written': written,
      }),
    );
  } else {
    o.writeln(
      result.alreadyOwed
          ? 'replay: a replay of ${result.version} is owed already '
                '(${result.entry}); nothing written'
          : 'replay: a replay of ${result.version} owed, recorded as '
                '${result.entry} on $date; '
                '${dryRun ? 'dry run, nothing written' : 'wrote $prmPath'}',
    );
  }
  return 0;
}

// ---------------------------------------------------------------------------
// :spec-sync-check and :spec-sync-agree
// ---------------------------------------------------------------------------

/// The media type of an extract (SOM §12.9).
const kFragmentMediaType = 'application/vnd.tom.tomspecs.fragment+yaml';

/// The file of a shared section's agreed version in a release folder:
/// `sync/<partner>/<section id>.agreed.tomspecs.yaml`.
String syncAgreedFile(String release, String partner, String section) =>
    p.join(release, 'sync', partner, '$section.agreed.tomspecs.yaml');

/// One side of a check as read: its product, its documents (one per root,
/// fragments assembled, the `PRM` among them), the inputs per root, the
/// release document and the folder.
class _SyncRead {
  _SyncRead(
    this.product,
    this.set,
    this.inputs,
    this.prm,
    this.folder,
    this.modelVersion,
  );

  final String product;
  final SpecDocumentSet set;
  final Map<String, List<_MergeInput>> inputs;
  final _MergeInput? prm;
  final String? folder;
  final String? modelVersion;

  SpecRelease? get release {
    try {
      return SpecRelease.read(set);
    } on SpecDocumentSetError {
      return null;
    }
  }

  SpecSyncSide get side =>
      SpecSyncSide(product, set, modelVersion: modelVersion);

  /// The input whose document holds [path] (a fragment of its root).
  _MergeInput? holderOf(String document, String path) {
    for (final list in inputs.values) {
      if (list.first.name != document) continue;
      return list.where((i) => i.doc.hasValuesUnder(path)).firstOrNull ??
          list.first;
    }
    return null;
  }
}

String? _stampOf(String text) => RegExp(
  r'^modelVersion:\s*"?([^"\s]+)"?\s*$',
  multiLine: true,
).firstMatch(text)?.group(1);

/// A side read from [files] (a document set) or from [folder] (its release
/// document and `documents/`); [product] names it, default its release
/// document's product. [write]: decoded to be written (the stamp must be
/// editable), else to be read.
_SyncRead _readSyncSide({
  String? folder,
  List<String> files = const [],
  String? product,
  bool write = false,
}) {
  final inputs = <_MergeInput>[];
  _MergeInput? prm;
  _MergeInput read(String file) {
    final text = File(file).readAsStringSync();
    if (write) {
      final contents = _decodeText(file, text);
      return _MergeInput(
        p.basename(file),
        contents.document,
        file: file,
        text: text,
        contents: contents,
      );
    }
    return _MergeInput(
      p.basename(file),
      _decodeToRead(file, text),
      file: file,
      text: text,
    );
  }

  if (folder != null) {
    final prmPath = _basePrmOf(folder);
    prm = read(prmPath);
    final dir = Directory(p.join(folder, 'documents'));
    if (!dir.existsSync()) {
      throw _Refused({
        'refused': {'code': 'documentsMissing', 'folder': folder},
      }, '$folder has no documents/ folder');
    }
    for (final f
        in dir
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.tomspecs.yaml'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path))) {
      inputs.add(read(f.path));
    }
  } else {
    for (final f in files) {
      if (!File(f).existsSync()) throw _UsageError('no such file: $f');
      inputs.add(read(f));
    }
  }
  return _sideOf(
    inputs,
    prm,
    product,
    folder ?? files.join(', '),
    folder: folder,
  );
}

/// A side from its documents' [inputs] and its release document [prm]
/// (`null`: the one among the inputs, if any); [product] names it, default
/// the release document's product; [label] names it in a usage error.
_SyncRead _sideOf(
  List<_MergeInput> inputs,
  _MergeInput? prm,
  String? product,
  String label, {
  String? folder,
}) {
  final byRoot = _byRoot([...inputs, ?prm]);
  final docs = <String, SpecDocument>{
    for (final MapEntry(key: root, value: list) in byRoot.entries)
      list.first.name: _assembled(list, root),
  };
  final SpecDocumentSet set;
  try {
    set = SpecDocumentSet(somSpecModel, docs);
  } on SpecDocumentSetError catch (x) {
    throw _Refused({'refused': x.toJson()}, x.message);
  }
  prm ??= byRoot[_prmRoot]?.first;
  String? name = product;
  if (name == null && prm != null) {
    try {
      name = specReleaseOfPrm(somSpecModel, prm.doc)?.release.product;
    } on SpecDocumentSetError {
      name = null;
    }
  }
  if (name == null || name.isEmpty) {
    throw _UsageError(
      'the product of $label is not known: name it '
      '(--product / --partner-product)',
    );
  }
  final stamps = [
    for (final i in [...inputs, ?prm])
      if (i.text != null) _stampOf(i.text!),
  ].nonNulls.toSet();
  return _SyncRead(
    name,
    set,
    byRoot,
    prm,
    folder,
    stamps.length == 1 ? stamps.single : null,
  );
}

/// The agreed versions in [dir], by the register entry's id: every
/// `<id>.agreed.tomspecs.yaml`, the section's path read from its header.
Map<String, SpecSyncAgreed> _readAgreed(String? dir) {
  if (dir == null || !Directory(dir).existsSync()) return const {};
  final out = <String, SpecSyncAgreed>{};
  for (final f
      in Directory(dir)
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.agreed.tomspecs.yaml'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path))) {
    final text = f.readAsStringSync();
    final header = _fragmentHeader(f.path, text);
    final id = p.basename(f.path).replaceFirst('.agreed.tomspecs.yaml', '');
    out[id] = SpecSyncAgreed(_decodeToRead(f.path, text), header['path']!);
  }
  return out;
}

/// The `fragment:` header of an extract file.
Map<String, String> _fragmentHeader(String label, String text) {
  final y = loadYaml(text);
  final h = y is Map ? y['fragment'] : null;
  if (h is! Map || h['path'] == null) {
    throw _Refused({
      'refused': {'code': 'fragmentInvalid', 'file': label},
    }, '$label is no extract: it has no fragment header with a path');
  }
  return {
    for (final e in h.entries)
      if (e.value != null && e.value is! List && e.value is! Map)
        '${e.key}': '${e.value}',
  };
}

/// The extract of the section at [path] of [document] as an extract file
/// (SOM §12.9): the `fragment:` header — the media type, the source file,
/// the section's path, the model stamp, the commit it was taken at, the
/// entries referenced and the ids named outside — then the document pass.
///
/// With [set] (the release's documents, [_ExtractSet]) an entry the
/// document does not hold is taken from another document of the set: after
/// the section's own fragment, one YAML document per other document holding
/// referenced entries (separated by `---`), each with its own header — its
/// source file and commit, the section it serves (`referencedBy`), its
/// entries — and its own root (SOM §12.9; tom_specs rcyfin2).
String _fragmentText(
  SpecDocument document,
  String path, {
  required String? source,
  required String? stamp,
  required String? commit,
  _ExtractSet? set,
}) {
  final x = sectionExtract(somSpecModel, document, path, set: set?.set);
  final root = _populatedRoot(SpecReflection(somSpecModel), x.document);
  String q(String? s) => s == null ? 'null' : jsonEncode(s);
  String part(
    SpecDocument doc,
    String rootType,
    List<String> header,
    String? modelVersion,
  ) {
    final yaml = SpecDocumentYaml.encode(
      document: doc,
      tree: _tree(rootType),
      modelVersion: modelVersion ?? somSpecModel.modelVersionString,
    );
    final h = StringBuffer()..writeln('fragment:');
    for (final line in header) {
      h.writeln('  $line');
    }
    final at = yaml.indexOf('\ndocument:');
    return at < 0
        ? '$yaml$h'
        : '${yaml.substring(0, at + 1)}$h${yaml.substring(at + 1)}';
  }

  final out = StringBuffer(
    part(x.document, root, [
      'mediaType: $kFragmentMediaType',
      'source: ${q(source)}',
      'path: ${q(path)}',
      'modelVersion: ${q(stamp ?? somSpecModel.modelVersionString)}',
      'commit: ${q(commit)}',
      'referenced: ${jsonEncode(x.referenced)}',
      'external: ${jsonEncode(x.external)}',
      if (x.fragments.isNotEmpty)
        'documents: ${jsonEncode([for (final f in x.fragments) f.name])}',
    ], stamp),
  );
  for (final f in x.fragments) {
    final file = set!.files[f.name];
    out
      ..writeln('---')
      ..write(
        part(f.document, f.rootType!, [
          'mediaType: $kFragmentMediaType',
          'source: ${q(file)}',
          'referencedBy: ${q(path)}',
          'modelVersion: ${q(f.document.modelVersion ?? stamp ?? somSpecModel.modelVersionString)}',
          'commit: ${q(_commitOf(file))}',
          'referenced: ${jsonEncode(f.referenced)}',
        ], f.document.modelVersion ?? stamp),
      );
  }
  return out.toString();
}

/// The documents an interface extract takes referenced entries from: the
/// [set] of the release's documents and the file of each by its name.
typedef _ExtractSet = ({SpecDocumentSet set, Map<String, String> files});

/// The release's documents for the interface extracts: [integration]
/// ([iis], read already), [extra] (the Blueprint, `--document`) and every
/// other `*.tomspecs.yaml` in the integration specification's folder.
/// Files of one root are fragments and are assembled. When the folder's
/// files form no set (a CodeSpecs projection, two documents of one root
/// that overlap, a file that does not read), the named files alone are
/// read; a set they do not form is refused (`setRefused`).
_ExtractSet _extractSet(
  String integration,
  SpecDocument iis,
  List<String> extra,
) {
  final own = p.basename(integration);
  _ExtractSet? read(Iterable<String> paths) {
    final files = <String, String>{own: integration};
    for (final f in paths) {
      files.putIfAbsent(p.basename(f), () => f);
    }
    try {
      final docs = <String, SpecDocument>{
        for (final MapEntry(:key, :value) in files.entries)
          key: key == own ? iis : _depCheckDocument(value),
      };
      return (
        set: SpecDocumentSet.fromFragments(somSpecModel, docs),
        files: files,
      );
    } on SpecDocumentSetError {
      return null;
    } on _Refused {
      return null;
    }
  }

  final named = read(extra);
  if (named == null) {
    throw _Refused(
      {
        'refused': {'code': 'setRefused', 'file': integration},
      },
      '$integration and the documents named (${extra.join(', ')}) do not '
      'form a document set',
    );
  }
  final folder = Directory(p.dirname(integration));
  final beside = [
    if (folder.existsSync())
      for (final f in folder.listSync().whereType<File>().map((f) => f.path))
        if (f.endsWith('.tomspecs.yaml')) f,
  ]..sort();
  return read([...extra, ...beside]) ?? named;
}

/// The commit [file] is read at: `git rev-parse HEAD` in its folder, with
/// `-dirty` when the file has uncommitted changes; `null` outside git.
String? _commitOf(String? file) {
  if (file == null) return null;
  final dir = p.dirname(p.absolute(file));
  final head = _git(dir, ['rev-parse', 'HEAD'])?.trim();
  if (head == null || head.isEmpty) return null;
  final status = _git(dir, ['status', '--porcelain', '--', p.basename(file)]);
  return (status ?? '').trim().isEmpty ? head : '$head-dirty';
}

/// The extract text of the shared section [path] of [side].
String _sideExtract(_SyncRead side, String? path) {
  final at = resolveSharedSection(side.set, path);
  if (at == null) return '';
  final input = side.holderOf(at.document, at.path);
  return _fragmentText(
    side.set[at.document]!,
    at.path,
    source: input?.file,
    stamp: side.modelVersion,
    commit: _commitOf(input?.file),
  );
}

/// `:spec-sync-check` options.
ArgParser specSyncCheckParser() => ArgParser()
  ..addOption(
    'release',
    help: 'Our release folder: its *.prm.tomspecs.yaml and its documents/.',
    valueHelp: 'folder',
  )
  ..addMultiOption(
    'files',
    help: 'Instead of --release: our document set (*.tomspecs.yaml files).',
    valueHelp: 'file',
  )
  ..addOption(
    'product',
    help: "Our product; default our release document's.",
    valueHelp: 'id',
  )
  ..addOption(
    'partner',
    help:
        "The partner's release folder; absent or unreadable, every section "
        'is partnerUnavailable.',
    valueHelp: 'folder',
  )
  ..addOption(
    'partner-product',
    help: "The partner product; default the partner's release document's.",
    valueHelp: 'id',
  )
  ..addOption(
    'agreed',
    help:
        'The folder of the agreed versions (<section id>.agreed.tomspecs.yaml); '
        'default none, so the copies are compared directly.',
    valueHelp: 'folder',
  )
  ..addOption(
    'point',
    help: 'Only the shared sections of this synchronization point (SYNPOI-…).',
    valueHelp: 'id',
  )
  ..addOption(
    'out',
    help: 'Write a Markdown report for a person to this file.',
    valueHelp: 'file.md',
  )
  ..addOption(
    'result',
    help: 'Write the result with its time (JSON) to this file.',
    valueHelp: 'file',
  )
  ..addOption(
    'plan-out',
    help:
        'Write the candidates a difference files, per product, to this file '
        '(JSON).',
    valueHelp: 'file',
  )
  ..addOption(
    'filed',
    help:
        'A JSON or YAML list of the plan entries filed already ({spec, '
        'section, product}): reported, not planned again.',
    valueHelp: 'file',
  )
  ..addOption(
    'quest',
    help: "Our quest, for the plan's entries; default our product.",
    valueHelp: 'id',
  )
  ..addOption(
    'partner-quest',
    help:
        "The partner's quest; default the quest of our provider entry naming "
        'the partner, else the partner product.',
    valueHelp: 'id',
  )
  ..addFlag('json', help: 'Print the result as JSON.', negatable: false)
  ..addFlag(
    'help',
    abbr: 'h',
    help: 'Show usage information.',
    negatable: false,
  );

const _syncCheckUsage =
    'spec-sync-check (--release <folder> | --files <file>…) '
    '[--partner <folder>] [--partner-product <id>] [--agreed <folder>]';

/// `:spec-sync-check`: the cross-product check over the shared sections
/// (`tom_specs_release_cycles.md` §RCY-SYN-CHK). It only reads, except the
/// files it is told to write (`--result`, `--out`, `--plan-out`).
///
/// Exit codes: `0` every section `equal` (or `notComparable`); `1`
/// differences; `2` a usage error or a refusal.
Future<int> runSpecSyncCheck(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) => _runRelease(
  _syncCheckUsage,
  'Check the shared sections against the partner product and the agreed '
  'versions: one verdict per section.',
  specSyncCheckParser(),
  arguments,
  out,
  err,
  _syncCheck,
);

/// The common frame of the release commands: parse, `--help`, usage errors
/// and refusals (exit 2).
Future<int> _runRelease(
  String usage,
  String about,
  ArgParser parser,
  List<String> arguments,
  StringSink? out,
  StringSink? err,
  int Function(ArgResults, StringSink) body,
) async {
  final o = out ?? stdout;
  final e = err ?? stderr;
  ArgResults? r;
  try {
    try {
      r = parser.parse(arguments);
      _takeForce(parser, r);
    } on FormatException catch (x) {
      throw _UsageError(x.message);
    }
    if (r.flag('help')) {
      o
        ..writeln('Usage: tomspecs :$usage [options]')
        ..writeln()
        ..writeln(about)
        ..writeln()
        ..writeln(parser.usage);
      return 0;
    }
    if (r.rest.isNotEmpty) {
      throw _UsageError('unexpected argument: ${r.rest.first}');
    }
    return body(r, o);
  } on _UsageError catch (x) {
    e
      ..writeln('error: ${x.message}')
      ..writeln('Usage: tomspecs :$usage [options]')
      ..writeln(parser.usage);
    return 2;
  } on _Refused catch (x) {
    if (r?.flag('json') ?? false) o.writeln(jsonEncode(x.json));
    e.writeln('refused: ${x.message}');
    return 2;
  }
}

/// Our side from `--release` or `--files`.
_SyncRead _ourSide(ArgResults r, {bool write = false}) {
  final release = r.option('release');
  final files = r.multiOption('files');
  if ((release == null) == files.isEmpty) {
    throw const _UsageError('give either --release or --files');
  }
  if (release != null && !Directory(release).existsSync()) {
    throw _UsageError('no such folder: $release');
  }
  return _readSyncSide(
    folder: release,
    files: files,
    product: r.option('product'),
    write: write,
  );
}

/// The partner's side, or `null` with the reason it is unavailable.
(_SyncRead?, String?) _partnerSide(String? folder, String? product) {
  if (folder == null) return (null, 'no partner folder given');
  if (!Directory(folder).existsSync()) {
    return (null, '$folder does not exist');
  }
  try {
    return (_readSyncSide(folder: folder, product: product), null);
  } on _Refused catch (x) {
    return (null, x.message);
  } on _UsageError catch (x) {
    return (null, x.message);
  }
}

/// The synchronization point [id] of [side]'s release document.
SpecSyncPoint _syncPoint(_SyncRead side, String id) {
  final release = side.release;
  final point = release?.syncPoints.where((s) => s.id == id).firstOrNull;
  if (point == null) {
    throw _Refused({
      'refused': {'code': 'unknownPoint', 'point': id},
    }, 'the release document holds no synchronization point $id');
  }
  return point;
}

int _syncCheck(ArgResults r, StringSink o) {
  final ours = _ourSide(r);
  final pointId = r.option('point');
  final point = pointId == null ? null : _syncPoint(ours, pointId);
  final (partner, partnerError) = _partnerSide(
    r.option('partner'),
    r.option('partner-product'),
  );
  final partnerProduct =
      r.option('partner-product') ??
      partner?.product ??
      _providerProduct(ours, point?.partnerProduct);
  if (partnerProduct == null) {
    throw const _UsageError(
      '--partner-product is required when the partner folder does not name '
      'its product',
    );
  }
  final agreed = _readAgreed(r.option('agreed'));
  final result = syncCheck(
    ours.side,
    partner?.side,
    partnerProduct: partnerProduct,
    agreed: agreed,
    only: point?.sharedSections,
  );
  final checkedAt = DateTime.now().toUtc().toIso8601String();

  Map<String, Object?>? plan;
  final planOut = r.option('plan-out');
  if (planOut != null) {
    plan = _syncPlan(
      result,
      ours,
      partner,
      quest: r.option('quest') ?? ours.product,
      partnerQuest:
          r.option('partner-quest') ??
          _providerQuest(ours, partnerProduct) ??
          partnerProduct,
      filed: _readFiled(r.option('filed')),
    );
    _writeFile(
      planOut,
      '${const JsonEncoder.withIndent('  ').convert(plan)}\n',
    );
  }
  final json = {
    'checkedAt': checkedAt,
    'release': r.option('release'),
    'partner': r.option('partner'),
    'partnerError': partnerError,
    'point': pointId,
    ...result.toJson(),
    'plan': ?plan,
  };
  final resultFile = r.option('result');
  if (resultFile != null) {
    _writeFile(
      resultFile,
      '${const JsonEncoder.withIndent('  ').convert(json)}\n',
    );
  }
  final outFile = r.option('out');
  if (outFile != null) {
    _writeFile(outFile, _syncReport(result, checkedAt, partnerError));
  }
  if (r.flag('json')) {
    o.writeln(jsonEncode(json));
  } else {
    for (final s in result.sections) {
      o.writeln(
        '${s.verdict.name.padRight(18)} ${s.section} (${s.side}) '
        '${s.ourPath ?? '-'} ↔ ${s.partnerPath ?? '-'}'
        '${s.reason == null ? '' : ' — ${s.reason}'}',
      );
      for (final e in s.entries) {
        o.writeln(
          '  ${e.path}: ${e.old ?? '(absent)'} → ${e.newValue ?? '(absent)'}',
        );
      }
    }
    final c = result.counts;
    o.writeln(
      'sync-check: ${result.product} ↔ ${result.partnerProduct}, '
      '${result.sections.length} section(s): '
      '${[for (final e in c.entries)
        if (e.value > 0) '${e.value} ${e.key}'].join(', ')}'
      '${result.sections.isEmpty ? 'none declared' : ''}',
    );
  }
  return result.clean ? 0 : 1;
}

void _writeFile(String path, String text) {
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);
}

/// The provider entry of [side]'s release document naming [product] — by
/// its id, its quest or its name.
SpecProvider? _provider(_SyncRead side, String? product) {
  if (product == null) return null;
  return side.release?.providers
      .where(
        (pr) => pr.id == product || pr.quest == product || pr.name == product,
      )
      .firstOrNull;
}

String? _providerProduct(_SyncRead side, String? id) {
  final pr = _provider(side, id);
  return pr?.quest ?? pr?.name;
}

String? _providerQuest(_SyncRead side, String product) =>
    _provider(side, product)?.quest;

/// The plan entries filed already: `{spec, section, product}` each.
List<Map<String, Object?>> _readFiled(String? file) {
  if (file == null) return const [];
  if (!File(file).existsSync()) throw _UsageError('no such file: $file');
  final y = loadYaml(File(file).readAsStringSync());
  final list = y is Map ? (y['create'] ?? y['filed']) : y;
  if (list is! List) {
    throw _UsageError('$file holds no list of filed entries');
  }
  return [
    for (final e in list)
      if (e is Map) {for (final x in e.entries) '${x.key}': x.value},
  ];
}

/// The candidates the differences of [result] file (`tom_specs_release_cycles.md`
/// §RCY-SYN-DIF): for `changedHere` one in the partner's candidates group,
/// its body our extract; for `changedThere` the mirror, in ours; for
/// `conflict` one in each, each naming the other's change. An entry filed
/// already (same `spec` link and section, in the same product) is listed in
/// `alreadyFiled`, not repeated.
Map<String, Object?> _syncPlan(
  SpecSyncResult result,
  _SyncRead ours,
  _SyncRead? partner, {
  required String quest,
  required String partnerQuest,
  required List<Map<String, Object?>> filed,
}) {
  final ourVersion = ours.release?.release.version;
  final partnerVersion = partner?.release?.release.version;
  List<String> qualified(String? version, List<String> items) => [
    for (final i in items)
      version == null || i.contains(':') ? i : '$version:$i',
  ];
  final create = <Map<String, Object?>>[];
  final already = <Map<String, Object?>>[];
  void add(Map<String, Object?> entry) {
    final dup = filed.any(
      (f) =>
          f['spec'] == entry['spec'] &&
          (f['section'] == null || f['section'] == entry['section']) &&
          (f['product'] == null || f['product'] == entry['product']),
    );
    (dup ? already : create).add(entry);
  }

  for (final s in result.sections) {
    if (s.side != 'ours') continue;
    final spec = 'tomspecs:${result.product}#${s.section}';
    final from = {
      'product': result.product,
      'release': ourVersion,
      'changeItems': qualified(ourVersion, s.ourChangeItems),
    };
    final there = {
      'product': result.partnerProduct,
      'release': partnerVersion,
      'changeItems': qualified(partnerVersion, s.partnerChangeItems),
    };
    Map<String, Object?> entry({
      required bool inPartner,
      required Map<String, Object?> source,
      Map<String, Object?>? other,
      required String body,
    }) => {
      'quest': inPartner ? partnerQuest : quest,
      'product': inPartner ? result.partnerProduct : result.product,
      'kind': 'candidate',
      'category': 'aRequest',
      'title': inPartner
          ? 'Follow ${result.product}\'s change of the shared section '
                '${s.partnerPath ?? s.section}'
          : 'Follow ${result.partnerProduct}\'s change of the shared section '
                '${s.ourPath ?? s.section}',
      'body': body,
      'spec': spec,
      'section': s.section,
      'verdict': s.verdict.name,
      'source': source,
      'otherChange': ?other,
    };
    switch (s.verdict) {
      case SpecSyncVerdict.changedHere:
        add(
          entry(
            inPartner: true,
            source: from,
            body: _sideExtract(ours, s.ourPath),
          ),
        );
      case SpecSyncVerdict.changedThere:
        add(
          entry(
            inPartner: false,
            source: there,
            body: partner == null ? '' : _sideExtract(partner, s.partnerPath),
          ),
        );
      case SpecSyncVerdict.conflict:
        add(
          entry(
            inPartner: true,
            source: from,
            other: there,
            body: _sideExtract(ours, s.ourPath),
          ),
        );
        add(
          entry(
            inPartner: false,
            source: there,
            other: from,
            body: partner == null ? '' : _sideExtract(partner, s.partnerPath),
          ),
        );
      default:
        break;
    }
  }
  return {
    'format': 'sync-plan',
    'formatVersion': 1,
    'product': result.product,
    'partnerProduct': result.partnerProduct,
    'create': create,
    'alreadyFiled': already,
  };
}

/// The Markdown report of a check, for a person.
String _syncReport(SpecSyncResult r, String checkedAt, String? partnerError) {
  String cell(String? s) =>
      (s ?? '—').replaceAll('|', r'\|').replaceAll('\n', ' ');
  final b = StringBuffer()
    ..writeln('# Shared Sections: ${r.product} and ${r.partnerProduct}')
    ..writeln()
    ..writeln(
      'Checked $checkedAt. '
      '${r.clean ? 'Every section agrees.' : 'Differences remain.'}',
    )
    ..writeln();
  if (partnerError != null) {
    b
      ..writeln("The partner's specification is not available: $partnerError.")
      ..writeln();
  }
  b
    ..writeln('| Section | Ours | Partner | Relation | Verdict |')
    ..writeln('| --- | --- | --- | --- | --- |');
  for (final s in r.sections) {
    b.writeln(
      '| ${s.section} (${s.side}) | `${cell(s.ourPath)}` | '
      '`${cell(s.partnerPath)}` | ${s.relation} | ${s.verdict.name} |',
    );
  }
  for (final s in r.sections) {
    if (s.entries.isEmpty && s.reason == null && s.notComparable.isEmpty) {
      continue;
    }
    b
      ..writeln()
      ..writeln('## ${s.section}: ${s.verdict.name}')
      ..writeln();
    if (s.reason != null) {
      b
        ..writeln(s.reason)
        ..writeln();
    }
    if (s.entries.isNotEmpty) {
      final (from, to) = switch (s.verdict) {
        SpecSyncVerdict.changedHere => ('Agreed', 'Ours'),
        SpecSyncVerdict.changedThere => ('Agreed', 'Partner'),
        _ => ('Ours', 'Partner'),
      };
      b
        ..writeln('| Place | $from | $to |')
        ..writeln('| --- | --- | --- |');
      for (final e in s.entries) {
        b.writeln(
          '| `${cell(e.path)}` | ${cell(e.old)} | ${cell(e.newValue)} |',
        );
      }
    }
    if (s.notComparable.isNotEmpty) {
      b
        ..writeln()
        ..writeln(
          'Not comparable (one model version only): '
          '${s.notComparable.map((x) => '`$x`').join(', ')}.',
        );
    }
    if (s.ourChangeItems.isNotEmpty || s.partnerChangeItems.isNotEmpty) {
      b
        ..writeln()
        ..writeln(
          'Change items: ours ${s.ourChangeItems.isEmpty ? 'none' : s.ourChangeItems.join(', ')}; '
          'partner ${s.partnerChangeItems.isEmpty ? 'none' : s.partnerChangeItems.join(', ')}.',
        );
    }
  }
  return b.toString();
}

/// `:spec-sync-agree` options.
ArgParser specSyncAgreeParser() => ArgParser()
  ..addFlag(
    'force',
    help:
        'Overwrite a rendition that holds answers, comments or replies its '
        'YAML lacks (they are lost); without it such a write is refused '
        '(renditionHoldsReview): import them first with :spec-import-answers.',
    negatable: false,
  )
  ..addOption(
    'release',
    help: 'Our release folder: its PRM and documents/ (written).',
    valueHelp: 'folder',
  )
  ..addOption(
    'partner',
    help: "The partner's release folder (read only).",
    valueHelp: 'folder',
  )
  ..addOption(
    'partner-product',
    help: "The partner product; default the partner's release document's.",
    valueHelp: 'id',
  )
  ..addOption(
    'point',
    help: 'The synchronization point (SYNPOI-…) that passes.',
    valueHelp: 'id',
  )
  ..addOption(
    'decision',
    help:
        'A YAML file deciding the sections that differ: sections: {<id>: '
        'ours | theirs | {merged: <extract file>}}, with by: and note:.',
    valueHelp: 'file',
  )
  ..addOption(
    'date',
    help: 'The date recorded (YYYY-MM-DD); default today.',
    valueHelp: 'date',
  )
  ..addOption(
    'expected-revision',
    help:
        "The release document's revision as last read (sha256 of its bytes); "
        'refused when it moved since.',
    valueHelp: 'rev',
  )
  ..addOption(
    'stage-folder',
    help: 'Stage what is written here, and keep that copy.',
    valueHelp: 'dir',
  )
  ..addFlag(
    'force-released',
    help: 'Write into a released folder.',
    negatable: false,
  )
  ..addFlag(
    'dry-run',
    help: 'Check and report, write nothing.',
    negatable: false,
  )
  ..addFlag('json', help: 'Print the result as JSON.', negatable: false)
  ..addFlag(
    'help',
    abbr: 'h',
    help: 'Show usage information.',
    negatable: false,
  );

const _syncAgreeUsage =
    'spec-sync-agree --release <folder> --partner <folder> --point <id> '
    '[--decision <file>]';

/// `:spec-sync-agree`: a synchronization point passed — the agreed version
/// of each of its shared sections written to `sync/<partner>/`, the point
/// `agreed` (or `decided`, with `--decision`), the register entries'
/// `agreedVersion` set (`tom_specs_release_cycles.md` §RCY-SYN-AGR,
/// §RCY-SYN-PTS).
///
/// Exit codes: `0` written (or a dry run); `2` a usage error or a refusal,
/// nothing written.
Future<int> runSpecSyncAgree(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) => _runRelease(
  _syncAgreeUsage,
  'Record that a synchronization point passed: the agreed versions written, '
  'the point agreed or decided, the register entries updated.',
  specSyncAgreeParser(),
  arguments,
  out,
  err,
  _syncAgree,
);

int _syncAgree(ArgResults r, StringSink o) {
  final release = _required(r, 'release');
  final partnerDir = _required(r, 'partner');
  final pointId = _required(r, 'point');
  if (!Directory(release).existsSync()) {
    throw _UsageError('no such folder: $release');
  }
  final date =
      r.option('date') ?? DateTime.now().toIso8601String().substring(0, 10);
  if (!RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}$').hasMatch(date)) {
    throw _UsageError('--date takes YYYY-MM-DD, not "$date"');
  }
  final dryRun = r.flag('dry-run');
  final ours = _readSyncSide(folder: release, write: true);
  final prmInput = ours.prm!;
  final expected = r.option('expected-revision');
  if (expected != null && expected != specDocumentRevision(prmInput.text!)) {
    throw _Refused({
      'refused': {
        'code': 'revisionConflict',
        'file': prmInput.file,
        'expected': expected,
        'actual': specDocumentRevision(prmInput.text!),
      },
    }, '${prmInput.file} moved since it was read');
  }
  final rel = ours.release!;
  if (rel.release.status == 'released' && !r.flag('force-released')) {
    throw _Refused({
      'refused': {'code': 'released', 'folder': release},
    }, '$release is released; --force-released writes into it');
  }
  final point = _syncPoint(ours, pointId);
  if (point.sharedSections.isEmpty) {
    throw _Refused({
      'refused': {'code': 'noSections', 'point': pointId},
    }, '$pointId covers no shared section');
  }
  final (partner, partnerError) = _partnerSide(
    partnerDir,
    r.option('partner-product'),
  );
  if (partner == null) {
    throw _Refused({
      'refused': {
        'code': 'partnerUnavailable',
        'folder': partnerDir,
        'reason': partnerError,
      },
    }, "the partner's specification cannot be read: $partnerError");
  }
  final partnerProduct = r.option('partner-product') ?? partner.product;
  final syncDir = p.join(release, 'sync', partnerProduct);
  final result = syncCheck(
    ours.side,
    partner.side,
    partnerProduct: partnerProduct,
    agreed: _readAgreed(syncDir),
    only: point.sharedSections,
  );

  // The decision, per section that differs.
  final decisionFile = r.option('decision');
  final decision = decisionFile == null
      ? null
      : _readSyncDecision(decisionFile, {
          for (final s in result.sections) s.section,
        });
  final notAgreeable = [
    for (final s in result.sections)
      if (s.verdict == SpecSyncVerdict.oneSided ||
          s.verdict == SpecSyncVerdict.partnerUnavailable)
        s,
  ];
  if (notAgreeable.isNotEmpty) {
    throw _Refused(
      {
        'refused': {
          'code': 'notAgreeable',
          'sections': [for (final s in notAgreeable) s.toJson()],
        },
      },
      'no agreed version can be written for '
      '${notAgreeable.map((s) => '${s.section} (${s.verdict.name})').join(', ')}',
    );
  }
  for (final id in point.sharedSections) {
    if (!result.sections.any((s) => s.section == id)) {
      throw _Refused({
        'refused': {'code': 'notAgreeable', 'section': id},
      }, '$id is no shared section of ours with $partnerProduct');
    }
  }
  final differing = [
    for (final s in result.sections)
      if (!kSyncCleanVerdicts.contains(s.verdict)) s,
  ];
  final undecided = [
    for (final s in differing)
      if (decision == null || !decision.choices.containsKey(s.section)) s,
  ];
  if (undecided.isNotEmpty) {
    throw _Refused(
      {
        'refused': {
          'code': 'differences',
          'sections': [for (final s in undecided) s.toJson()],
        },
      },
      'the point has differences no decision settles: '
      '${undecided.map((s) => '${s.section} (${s.verdict.name})').join(', ')}',
    );
  }

  // The agreed versions.
  final extracts = <String, String>{};
  final aim = <Map<String, Object?>>[];
  final choices = <String, String>{};
  for (final s in result.sections) {
    final choice = decision?.choices[s.section] ?? 'ours';
    choices[s.section] = choice is String ? choice : 'merged';
    final file = syncAgreedFile(release, partnerProduct, s.section);
    final String text;
    if (choice == 'ours') {
      text = _sideExtract(ours, s.ourPath);
    } else if (choice == 'theirs') {
      text = _sideExtract(partner, s.partnerPath);
    } else {
      final merged = (choice as Map)['merged'] as String;
      final mergedText = File(merged).readAsStringSync();
      final doc = _decodeToRead(merged, mergedText);
      final header = _fragmentHeader(merged, mergedText);
      text = _fragmentText(
        doc,
        header['path']!,
        source: merged,
        stamp: _stampOf(mergedText),
        commit: _commitOf(merged),
      );
    }
    extracts[file] = text;
    if (decision != null && !kSyncCleanVerdicts.contains(s.verdict)) {
      final c = choices[s.section]!;
      aim
        ..add({
          'product': result.product,
          'section': s.section,
          'path': s.ourPath,
          'choice': c,
          'aimAt': file,
          'mustChange': c != 'ours',
          'changeItems': s.ourChangeItems,
        })
        ..add({
          'product': partnerProduct,
          'section': s.section,
          'path': s.partnerPath,
          'choice': c,
          'aimAt': file,
          'mustChange': c != 'theirs',
          'changeItems': s.partnerChangeItems,
        });
    }
  }

  // The release document: the point agreed or decided.
  final decided = differing.isNotEmpty;
  final prmDoc = SpecDocument()..loadJson(prmInput.doc.toJson());
  prmDoc.embeddedBinding = prmInput.doc.embeddedBinding;
  final form = '${point.path}/content';
  prmDoc
    ..setFormField(form, 'state', decided ? 'decided' : 'agreed')
    ..setFormField(form, 'agreedDate', date);
  if (decided) {
    final text = [
      for (final s in differing) '${s.section}: ${choices[s.section]}',
    ].join('; ');
    final by = decision!.by == null ? '' : ' (${decision.by})';
    final note = decision.note == null ? '' : ' ${decision.note}';
    prmDoc.setFormField(form, 'decision', '$text$by.$note'.trim());
  }

  // The register entries: their agreed version.
  final version = rel.release.version ?? '';
  final entries = {
    for (final e in sharedSectionsOf(ours.set))
      if (point.sharedSections.contains(e.id)) e.id: e,
  };
  final registerWrites = <String, (SpecDocument, String, _MergeInput?)>{};
  for (final e in entries.values) {
    for (final MapEntry(key: root, value: list) in ours.inputs.entries) {
      if (root == _prmRoot) continue;
      final input = list.where((i) => i.doc.hasValuesUnder(e.path)).firstOrNull;
      if (input == null) continue;
      final existing = registerWrites[input.file!];
      final doc =
          existing?.$1 ??
          (SpecDocument()
            ..loadJson(input.doc.toJson())
            ..embeddedBinding = input.doc.embeddedBinding);
      doc.setFormField(e.formPath, 'agreedVersion', version);
      registerWrites[input.file!] = (doc, root, input);
      break;
    }
  }

  final written = <String>[];
  if (!dryRun) {
    for (final MapEntry(key: file, value: text) in extracts.entries) {
      _stageFile(file, text, r.option('stage-folder'));
      written.add(file);
    }
    if (registerWrites.isNotEmpty) {
      final members = [
        for (final MapEntry(key: root, value: list) in ours.inputs.entries)
          if (root != _prmRoot)
            SpecSetRenditionMember(
              renditionFileName(list.first.name),
              ours.set[list.first.name]!,
              somSpecModel.rootByType(root),
            ),
      ];
      written.addAll(
        _writeSpecDocuments(
          registerWrites,
          members,
          stageFolder: r.option('stage-folder'),
        ),
      );
    }
    written.addAll(
      _writePrm(
        prmInput.file!,
        prmInput.text!,
        prmInput.contents!,
        prmDoc,
        r.option('stage-folder'),
      ),
    );
  }

  final json = {
    'point': pointId,
    'state': decided ? 'decided' : 'agreed',
    'date': date,
    'agreedVersion': version,
    'extracts': extracts.keys.toList(),
    'choices': choices,
    'aim': aim,
    'check': result.toJson(),
    'dryRun': dryRun,
    'written': written,
  };
  if (r.flag('json')) {
    o.writeln(jsonEncode(json));
  } else {
    for (final f in extracts.keys) {
      o.writeln(
        'AGREED   $f (${choices[p.basename(f).replaceFirst('.agreed.tomspecs.yaml', '')]})',
      );
    }
    for (final a in aim) {
      if (a['mustChange'] == true) {
        o.writeln('AIM      ${a['product']} ${a['section']} at ${a['aimAt']}');
      }
    }
    o.writeln(
      'sync-agree: $pointId ${decided ? 'decided' : 'agreed'} on $date, '
      '${extracts.length} agreed version(s) at $version; '
      '${dryRun ? 'dry run, nothing written' : '${written.length} file(s) written'}',
    );
  }
  return 0;
}

/// A decision on a point's differences, read from its YAML file.
class _SyncDecision {
  _SyncDecision(this.choices, this.by, this.note);

  /// Per section: `ours`, `theirs` or `{merged: <file>}`.
  final Map<String, Object> choices;
  final String? by, note;
}

_SyncDecision _readSyncDecision(String file, Set<String> sections) {
  Never invalid(String why) => throw _Refused({
    'refused': {'code': 'decisionInvalid', 'file': file, 'reason': why},
  }, 'the decision $file is invalid: $why');
  if (!File(file).existsSync()) throw _UsageError('no such file: $file');
  final y = loadYaml(File(file).readAsStringSync());
  if (y is! Map || y['sections'] is! Map) {
    invalid('it holds no sections: mapping');
  }
  final choices = <String, Object>{};
  for (final e in (y['sections'] as Map).entries) {
    final id = '${e.key}';
    if (!sections.contains(id)) invalid('$id is no section of the point');
    final v = e.value;
    if (v == 'ours' || v == 'theirs') {
      choices[id] = v as String;
    } else if (v is Map && v['merged'] is String) {
      final merged = p.isAbsolute(v['merged'] as String)
          ? v['merged'] as String
          : p.join(p.dirname(file), v['merged'] as String);
      if (!File(merged).existsSync()) invalid('no merged text $merged');
      choices[id] = {'merged': merged};
    } else {
      invalid('$id: ours, theirs or {merged: <file>}, not "$v"');
    }
  }
  return _SyncDecision(
    choices,
    y['by'] == null ? null : '${y['by']}',
    y['note'] == null ? null : '${y['note']}',
  );
}

// ---------------------------------------------------------------------------
// :spec-consolidate
// ---------------------------------------------------------------------------

/// The DocSpecs schema of a consolidation report.
const kConsolidationDocSpec = 'consolidation/1.0';

/// `:spec-consolidate` options.
ArgParser specConsolidateParser() => ArgParser()
  ..addMultiOption(
    'releases',
    help:
        'A released release folder of the major: its *.prm.tomspecs.yaml and '
        'its documents/ (the release\'s Blueprint copy). Repeatable.',
    valueHelp: 'folder',
  )
  ..addMultiOption(
    'tag',
    help:
        'A release folder read at a git tag, <tag>:<folder> (git show, never '
        'a checkout); the folder relative to --repo. Repeatable.',
    valueHelp: 'tag:folder',
  )
  ..addOption(
    'repo',
    help:
        'The git repository the --tag folders are read from; default the '
        'current directory\'s.',
    valueHelp: 'dir',
  )
  ..addOption(
    'major',
    help: 'The major: a folder of another major is refused.',
    valueHelp: 'n',
  )
  ..addOption(
    'out',
    help:
        'Write the report (DocSpecs consolidation/1.0) to this file, and the '
        'result beside it as <file>.yaml (a .md extension replaced).',
    valueHelp: 'file.md',
  )
  ..addFlag('json', help: 'Print the result as JSON.', negatable: false)
  ..addFlag(
    'help',
    abbr: 'h',
    help: 'Show usage information.',
    negatable: false,
  );

const _consolidateUsage =
    'spec-consolidate (--releases <folder>… | --tag <tag>:<folder>…) '
    '[--major <n>] [--out <file.md>]';

/// `:spec-consolidate`: what the released releases of a major delivered
/// (`tom_specs_release_cycles.md` §RCY-PRM-DLV, §RCY-MAJ). It only reads,
/// except the report `--out` names.
///
/// Exit codes: `0` consolidated without findings; `1` with findings; `2` a
/// usage error or a refusal.
Future<int> runSpecConsolidate(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) => _runRelease(
  _consolidateUsage,
  "Consolidate what a major's released releases delivered: per feature, "
  'requirement, stage and change item, what was not delivered, the open '
  'dependency changes, and the findings.',
  specConsolidateParser(),
  arguments,
  out,
  err,
  _consolidate,
);

/// The `SpecRelease` of a side as read.
SpecRelease _specReleaseOf(_SyncRead side, String label) {
  final r = side.release;
  if (r == null) {
    throw _Refused({
      'refused': {'code': 'prmInvalid', 'folder': label},
    }, '$label holds no release document (PRM)');
  }
  return r;
}

/// The release folder [folder] read at [tag] in the git repository [repo]
/// (`git show`, never a checkout): its release document and `documents/`.
_SyncRead _readAtTag(String repo, String tag, String folder) {
  final top = _git(repo, ['rev-parse', '--show-toplevel'])?.trim();
  if (top == null) {
    throw _Refused({
      'refused': {'code': 'notInGit', 'folder': repo},
    }, '$repo is in no git repository');
  }
  final commit = _git(top, [
    'rev-parse',
    '--verify',
    '--quiet',
    '$tag^{commit}',
  ])?.trim();
  if (commit == null || commit.isEmpty) {
    throw _Refused({
      'refused': {'code': 'refMissing', 'ref': tag},
    }, 'no commit $tag in ${p.normalize(top)} (fetch it first)');
  }
  final rel = p.posix.normalize(folder.replaceAll(r'\', '/'));
  final listed =
      (_git(top, ['ls-tree', '-r', '--name-only', commit, '--', '$rel/']) ?? '')
          .split('\n')
          .where((l) => l.endsWith('.tomspecs.yaml'))
          .toList()
        ..sort();
  final prms = [
    for (final f in listed)
      if (p.posix.dirname(f) == rel && f.endsWith('.prm.tomspecs.yaml')) f,
  ];
  if (prms.length != 1) {
    throw _Refused(
      {
        'refused': {
          'code': prms.isEmpty ? 'prmMissing' : 'prmAmbiguous',
          'ref': tag,
          'folder': rel,
          'found': prms,
        },
      },
      '$rel at $tag holds ${prms.length} release documents '
      '(*.prm.tomspecs.yaml); one is needed',
    );
  }
  _MergeInput read(String file) {
    final text = _git(top, ['show', '$commit:$file']);
    if (text == null) {
      throw _Refused({
        'refused': {'code': 'pathMissing', 'ref': tag, 'path': file},
      }, '$file does not read at $tag');
    }
    return _MergeInput(
      p.posix.basename(file),
      _decodeToRead('$tag:$file', text),
      file: '$tag:$file',
      text: text,
    );
  }

  return _sideOf(
    [
      for (final f in listed)
        if (p.posix.dirname(f) == '$rel/documents') read(f),
    ],
    read(prms.single),
    null,
    '$tag:$rel',
  );
}

int _consolidate(ArgResults r, StringSink o) {
  final folders = r.multiOption('releases');
  final tags = r.multiOption('tag');
  if (folders.isEmpty && tags.isEmpty) {
    throw const _UsageError('give --releases or --tag');
  }
  final majorText = r.option('major');
  final major = majorText == null ? null : int.tryParse(majorText);
  if (majorText != null && major == null) {
    throw _UsageError('--major takes a number, not "$majorText"');
  }
  final read = <(String, _SyncRead)>[];
  for (final f in folders) {
    if (!Directory(f).existsSync()) throw _UsageError('no such folder: $f');
    read.add((f, _readSyncSide(folder: f)));
  }
  final repo = r.option('repo') ?? Directory.current.path;
  for (final t in tags) {
    final colon = t.indexOf(':');
    if (colon <= 0 || colon == t.length - 1) {
      throw _UsageError('--tag $t is not <tag>:<folder>');
    }
    read.add((
      t,
      _readAtTag(repo, t.substring(0, colon), t.substring(colon + 1)),
    ));
  }
  final releases = <SpecRelease>[];
  for (final (label, side) in read) {
    final rel = _specReleaseOf(side, label);
    final m = int.tryParse(
      RegExp(r'^([0-9]+)\.').firstMatch(rel.release.version ?? '')?.group(1) ??
          '',
    );
    if (major != null && m != major) {
      throw _Refused(
        {
          'refused': {
            'code': 'otherMajor',
            'folder': label,
            'version': rel.release.version,
            'major': major,
          },
        },
        '$label is ${rel.label}, a release of major '
        '${m ?? '(none)'}, not of $major',
      );
    }
    releases.add(rel);
  }
  final products = {for (final x in releases) x.release.product};
  if (products.length > 1) {
    throw _Refused({
      'refused': {'code': 'productMismatch', 'products': products.toList()},
    }, 'the releases are of several products: ${products.join(', ')}');
  }
  final result = consolidate(releases);
  final json = result.toJson();

  final outFile = r.option('out');
  final written = <String>[];
  if (outFile != null) {
    final yamlFile = outFile.endsWith('.md')
        ? '${outFile.substring(0, outFile.length - 3)}.yaml'
        : '$outFile.yaml';
    _writeFile(outFile, _consolidationReport(result));
    _writeFile(yamlFile, writeEmbeddedYaml(json));
    written.addAll([outFile, yamlFile]);
  }
  if (r.flag('json')) {
    o.writeln(jsonEncode({...json, 'written': written}));
  } else {
    o.writeln(
      'consolidate: ${result.product ?? '?'} major ${result.major ?? '?'}, '
      '${result.releases.length} released release(s)'
      '${result.leftOut.isEmpty ? '' : ', ${result.leftOut.length} left out'}',
    );
    for (final e in result.features) {
      o.writeln(
        'FEATURE  ${e.id} ${e.deliveredBy == null ? 'not delivered' : 'delivered by ${e.deliveredBy}'}',
      );
    }
    for (final e in result.stages) {
      if (!e.planned && e.deliveredBy == null) continue;
      o.writeln(
        'STAGE    ${e.id} ${e.deliveredBy == null ? 'not delivered' : 'delivered by ${e.deliveredBy}'}',
      );
    }
    for (final n in result.notDelivered.items) {
      o.writeln('NOTDONE  ${n['item']} (${n['status']})');
    }
    for (final d in result.openDependencyChanges) {
      o.writeln('OPEN     ${d['id']} ${d['status']} ${d['title'] ?? ''}');
    }
    for (final f in result.findings) {
      o.writeln('FINDING  ${f.code.name} ${f.release}: ${f.message}');
    }
    for (final w in written) {
      o.writeln('wrote $w');
    }
  }
  return result.findings.isEmpty ? 0 : 1;
}

/// The consolidation report (DocSpecs `consolidation/1.0`).
String _consolidationReport(SpecConsolidation c) {
  String cell(Object? s) =>
      s == null || '$s'.isEmpty ? '—' : '$s'.replaceAll('|', r'\|');
  String list(List<String> l) => l.isEmpty ? '—' : l.join(', ');
  final b = StringBuffer()
    ..writeln('<!-- docspec: $kConsolidationDocSpec -->')
    ..writeln(
      '# <!--[CONSOLIDATION]--> Consolidation: ${c.product ?? '?'} '
      'major ${c.major ?? '?'}',
    )
    ..writeln()
    ..writeln('## <!--[SUMMARY]--> Summary')
    ..writeln()
    ..writeln('Product: ${c.product ?? '-'}')
    ..writeln('Major: ${c.major ?? '-'}')
    ..writeln('Releases: ${c.releases.isEmpty ? '-' : c.releases.join(', ')}')
    ..writeln('LeftOut: ${c.leftOut.isEmpty ? '-' : c.leftOut.join(', ')}')
    ..writeln('Findings: ${c.findings.length}')
    ..writeln()
    ..writeln('## <!--[DELIVERED]--> Delivered')
    ..writeln()
    ..writeln(
      'What each released release delivered, read from its delivery record.',
    );
  for (final (title, entries) in [
    ('Features', c.features),
    ('Requirements', c.requirements),
    ('Stages', c.stages),
  ]) {
    b
      ..writeln()
      ..writeln('$title:')
      ..writeln()
      ..writeln(
        '| Id | Delivered by | Delivered in | Switched off in | Planned |',
      )
      ..writeln('| --- | --- | --- | --- | --- |');
    for (final e in entries) {
      b.writeln(
        '| ${e.id} | ${cell(e.deliveredBy)} | ${list(e.deliveredIn)} | '
        '${list(e.switchedOffIn)} | ${e.planned ? 'yes' : 'no'} |',
      );
    }
  }
  b
    ..writeln()
    ..writeln('Change items:')
    ..writeln()
    ..writeln(
      '| Item | Title | Status | Replaces | Delivered in | Lines | Replayed by |',
    )
    ..writeln('| --- | --- | --- | --- | --- | --- | --- |');
  for (final i in c.items) {
    b.writeln(
      '| ${i.item} | ${cell(i.title)} | ${cell(i.status)} | '
      '${cell(i.replaces)} | ${list(i.deliveredIn)} | ${list(i.lines)} | '
      '${list(i.replayedBy)} |',
    );
  }
  b
    ..writeln()
    ..writeln('## <!--[NOTDELIVERED]--> Not Delivered')
    ..writeln();
  final nd = c.notDelivered;
  if (nd.items.isEmpty &&
      nd.switchedOff.isEmpty &&
      nd.stages.isEmpty &&
      c.openDependencyChanges.isEmpty) {
    b.writeln(
      'Everything planned was delivered; no dependency change is open.',
    );
  } else {
    for (final n in nd.items) {
      b.writeln(
        '- Change item ${n['item']} (${cell(n['title'])}, ${n['status']})'
        '${n['recorded'] == true ? ': recorded not delivered' : ': no delivery recorded'}',
      );
    }
    for (final s in nd.switchedOff) {
      b.writeln(
        '- Feature ${s['feature']} switched off in ${s['release']}'
        '${s['dependency'] == null ? '' : ' (${s['dependency']})'}',
      );
    }
    for (final s in nd.stages) {
      b.writeln('- Stage $s planned and not delivered');
    }
    for (final d in c.openDependencyChanges) {
      b.writeln(
        '- Dependency change ${d['id']} open in ${d['release']}: '
        '${cell(d['title'])} (${d['status']})',
      );
    }
  }
  b
    ..writeln()
    ..writeln('## <!--[FINDINGS]--> Findings')
    ..writeln();
  if (c.findings.isEmpty) {
    b.writeln('No finding.');
  } else {
    for (final f in c.findings) {
      b.writeln('- `${f.code.name}` ${f.release}: ${f.message}');
    }
  }
  b
    ..writeln()
    ..writeln('## <!--[RESULT]--> Result')
    ..writeln()
    ..writeln(embeddedYamlFence(writeEmbeddedYaml(c.toJson())));
  return b.toString();
}

// ---------------------------------------------------------------------------
// :spec-major-baseline
// ---------------------------------------------------------------------------

/// The DocSpecs schema of the clarification worklist.
const kClarificationWorklistDocSpec = 'clarification-worklist/1.0';

/// `:spec-major-baseline` options.
ArgParser specMajorBaselineParser() => ArgParser()
  ..addFlag(
    'force',
    help:
        'Overwrite a rendition that holds answers, comments or replies its '
        'YAML lacks (they are lost); without it such a write is refused '
        '(renditionHoldsReview): import them first with :spec-import-answers.',
    negatable: false,
  )
  ..addOption(
    'release',
    help:
        "The new major's release folder, created from its base by "
        ':spec-release-create: its *.prm.tomspecs.yaml and documents/.',
    valueHelp: 'folder',
  )
  ..addOption(
    'previous',
    help:
        'The last release of the previous major (released, with its tag): '
        'its release folder.',
    valueHelp: 'folder',
  )
  ..addOption(
    'repo',
    help:
        'The git repository the dropped entries are checked in: each '
        "entry's changeId must be reachable from the previous release's tag.",
    valueHelp: 'dir',
  )
  ..addOption(
    'consolidation',
    help:
        "The previous major's consolidation report (:spec-consolidate "
        "--out), the baseline entry's delivery record; default the previous "
        "release document's DLR.",
    valueHelp: 'file',
  )
  ..addOption(
    'date',
    help: "The baseline entry's date, YYYY-MM-DD; default today.",
    valueHelp: 'date',
  )
  ..addOption(
    'author',
    help:
        "The baseline entry's author; default each document's newest "
        'entry\'s.',
    valueHelp: 'id',
  )
  ..addMultiOption(
    'expected-revision',
    help:
        "A document's revision as last read, <file>=<sha256 of its bytes, "
        'hex>, the file a path or a file name of the release folder; '
        'repeatable. A document that moved since is refused.',
    valueHelp: 'file=rev',
  )
  ..addOption(
    'stage-folder',
    help:
        'Keep a copy of each written document (YAML and rendition) here, '
        'written before the documents of record.',
    valueHelp: 'dir',
  )
  ..addOption(
    'clarifications',
    help:
        'Instead of the baseline: write the clarification worklist (DocSpecs '
        '$kClarificationWorklistDocSpec) of the documents of --release to '
        'this file.',
    valueHelp: 'file.md',
  )
  ..addOption(
    'check-clarifications',
    help:
        'Instead of the baseline: check the documents of --release after the '
        'clarification merge against this worklist.',
    valueHelp: 'worklist.md',
  )
  ..addOption(
    'backlinks',
    help:
        'With --clarifications / --check-clarifications: the back-link index '
        '(:codespecs-validate --backlinks), each declaration a mapped test.',
    valueHelp: 'file',
  )
  ..addOption(
    'tests-map',
    help:
        'With --clarifications / --check-clarifications: the Phase 5 test '
        'mapping (tests: [{test, sections}]).',
    valueHelp: 'file',
  )
  ..addOption(
    'change-item',
    help:
        'With --clarifications: the change item of the major the merge is '
        'written under.',
    valueHelp: 'id',
  )
  ..addFlag(
    'dry-run',
    help: 'Report what would be written; write nothing.',
    negatable: false,
  )
  ..addFlag('json', help: 'Print the result as JSON.', negatable: false)
  ..addFlag(
    'help',
    abbr: 'h',
    help: 'Show usage information.',
    negatable: false,
  );

const _majorBaselineUsage =
    'spec-major-baseline --release <folder> (--previous <folder> --repo <dir> '
    '| --clarifications <file.md> | --check-clarifications <worklist.md>)';

/// `:spec-major-baseline`: the history reset at a major
/// (`tom_specs_release_cycles.md` §RCY-MAJ) — the baseline entry written
/// into every document's revision history, the previous major's entries
/// dropped once reachable at its tag — and the clarification merge's
/// worklist and check (`tom_specs_release_cycles.md` §RCY-DEF-MRG).
///
/// Exit codes: `0` written (or unchanged, a dry run, a worklist written, a
/// check without findings); `1` a check with findings; `2` a usage error or
/// a refusal, nothing written.
Future<int> runSpecMajorBaseline(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) => _runRelease(
  _majorBaselineUsage,
  'Reset the history at a major: write the baseline entry into the revision '
  "history of every document of the new major's release folder and drop "
  "the previous major's entries once each is reachable at its tag. With "
  '--clarifications, write the clarification merge\'s worklist; with '
  '--check-clarifications, check the documents after the merge.',
  specMajorBaselineParser(),
  arguments,
  out,
  err,
  _majorBaselineCommand,
);

int _majorBaselineCommand(ArgResults r, StringSink o) {
  final worklistOut = r.option('clarifications');
  final check = r.option('check-clarifications');
  if (worklistOut != null && check != null) {
    throw const _UsageError(
      '--clarifications and --check-clarifications are two runs; give one',
    );
  }
  if (worklistOut == null && check == null) {
    for (final only in ['backlinks', 'tests-map', 'change-item']) {
      if (r.option(only) != null) {
        throw _UsageError(
          '--$only goes with --clarifications or --check-clarifications',
        );
      }
    }
    return _majorBaseline(r, o);
  }
  for (final only in [
    'previous',
    'repo',
    'consolidation',
    'date',
    'author',
    'stage-folder',
  ]) {
    if (r.option(only) != null) {
      throw _UsageError('--$only belongs to the baseline, not the worklist');
    }
  }
  if (r.wasParsed('expected-revision') || r.flag('dry-run')) {
    throw const _UsageError(
      '--expected-revision and --dry-run belong to the baseline',
    );
  }
  if (check != null && r.option('change-item') != null) {
    throw const _UsageError('--change-item goes with --clarifications');
  }
  return worklistOut != null
      ? _clarificationWorklist(r, o, worklistOut)
      : _checkClarifications(r, o, check!);
}

/// The documents of the release folder [folder]'s `documents/`, by file
/// name.
Map<String, _NowDocument> _releaseDocuments(String folder) {
  final out = <String, _NowDocument>{};
  final dir = Directory(p.join(folder, 'documents'));
  if (!dir.existsSync()) return out;
  final files =
      dir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.tomspecs.yaml'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  for (final f in files) {
    final text = f.readAsStringSync();
    out[p.basename(f.path)] = _NowDocument(
      f.path,
      text,
      _decodeText(f.path, text),
    );
  }
  return out;
}

/// The release part of the release document at [prmPath].
SpecReleasePart _releasePartOf(String prmPath, SpecDocument prm) {
  SpecRelease? read;
  try {
    read = SpecRelease.read(
      SpecDocumentSet(somSpecModel, {p.basename(prmPath): prm}),
    );
  } on SpecDocumentSetError {
    read = null;
  }
  if (read == null) {
    throw _Refused({
      'refused': {'code': 'prmInvalid', 'file': prmPath},
    }, '$prmPath holds no release');
  }
  return read.release;
}

int _majorBaseline(ArgResults r, StringSink o) {
  final releaseDir = _required(r, 'release');
  final previousDir = _required(r, 'previous');
  final repo = _required(r, 'repo');
  final stageFolder = r.option('stage-folder');
  final dryRun = r.flag('dry-run');
  for (final d in [releaseDir, previousDir, repo]) {
    if (!Directory(d).existsSync()) throw _UsageError('no such folder: $d');
  }
  final date =
      r.option('date') ?? DateTime.now().toIso8601String().substring(0, 10);
  if (!RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}$').hasMatch(date)) {
    throw _UsageError('--date takes YYYY-MM-DD, not "$date"');
  }
  if (stageFolder != null &&
      Directory(stageFolder).existsSync() &&
      Directory(stageFolder).listSync().isNotEmpty) {
    throw _UsageError('the stage folder $stageFolder is not empty');
  }

  // The new major's documents, the release document among them.
  final prmPath = _basePrmOf(releaseDir);
  final prmText = File(prmPath).readAsStringSync();
  final prm = _NowDocument(prmPath, prmText, _decodeText(prmPath, prmText));
  final docs = _releaseDocuments(releaseDir);
  final all = {p.basename(prmPath): prm, ...docs};
  for (final spec in r.multiOption('expected-revision')) {
    final eq = spec.lastIndexOf('=');
    if (eq <= 0) {
      throw _UsageError('--expected-revision $spec is not <file>=<revision>');
    }
    final file = spec.substring(0, eq);
    final expected = spec.substring(eq + 1);
    final match = all.entries
        .where(
          (d) =>
              d.key == file ||
              p.equals(p.absolute(file), p.absolute(d.value.path)),
        )
        .firstOrNull;
    if (match == null) {
      throw _UsageError(
        '--expected-revision names $file, no document of $releaseDir',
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
  final release = _releasePartOf(prmPath, prm.contents.document);

  // The previous major's last release.
  final previousPrm = _basePrmOf(previousDir);
  final previous = _releasePartOf(previousPrm, _decode(previousPrm).document);

  // The delivery record the baseline entry names.
  final consolidation = r.option('consolidation');
  if (consolidation != null && !File(consolidation).existsSync()) {
    throw _UsageError('no such file: $consolidation');
  }
  String rel(String path) =>
      p.posix.joinAll(p.split(p.relative(path, from: releaseDir)));
  final deliveryRecord = consolidation != null
      ? rel(consolidation)
      : '${rel(previousPrm)}#DLR';

  // The git check: each revision reachable from the tag.
  final top = _git(repo, ['rev-parse', '--show-toplevel'])?.trim();
  if (top == null) {
    throw _Refused({
      'refused': {'code': 'notInGit', 'folder': repo},
    }, '$repo is in no git repository');
  }
  final tag = (previous.tag ?? '').trim();
  if (tag.isNotEmpty &&
      (_git(top, ['rev-parse', '--verify', '--quiet', '$tag^{commit}']) ?? '')
          .trim()
          .isEmpty) {
    throw _Refused({
      'refused': {'code': 'tagMissing', 'tag': tag, 'repo': top},
    }, 'no tag $tag in ${p.normalize(top)}');
  }
  bool reachable(String revision) {
    final commit = _git(top, [
      'rev-parse',
      '--verify',
      '--quiet',
      '$revision^{commit}',
    ])?.trim();
    if (commit == null || commit.isEmpty) return false;
    return Process.runSync('git', [
          'merge-base',
          '--is-ancestor',
          commit,
          tag,
        ], workingDirectory: top).exitCode ==
        0;
  }

  final SpecMajorBaseline result;
  try {
    result = majorBaseline(
      somSpecModel,
      documents: {
        for (final MapEntry(:key, :value) in all.entries)
          key: value.contents.document,
      },
      release: release,
      previous: previous,
      reachable: reachable,
      deliveryRecord: deliveryRecord,
      date: date,
      author: r.option('author'),
    );
  } on SpecMajorBaselineRefusal catch (x) {
    throw _Refused({'refused': x.toJson()}, x.message);
  }

  // The documents written back: rendered and verified first, then each
  // checked unmoved.
  final prmName = p.basename(prmPath);
  final changedDocs = {
    for (final MapEntry(:key, :value) in result.written.entries)
      if (key != prmName) key: value,
  };
  final files = _documentFiles(changedDocs, docs);
  final written = <String>[];
  if (!dryRun) {
    for (final name in result.written.keys) {
      final d = all[name]!;
      if (File(d.path).readAsStringSync() != d.text) {
        throw _Refused({
          'refused': {'code': 'revisionConflict', 'file': d.path},
        }, '${d.path} moved since it was read; nothing is written');
      }
    }
    // Every rendition first: one refused leaves everything as it was.
    for (final name in files.keys) {
      _guardRendition(docs[name]!.path);
    }
    if (result.written.containsKey(prmName)) _guardRendition(prmPath);
    for (final MapEntry(key: name, value: texts) in files.entries) {
      final record = docs[name]!.path;
      _stageAndWrite(record, texts.$1, texts.$2, stageFolder, null, {
        for (final n in docs.keys) renditionFileName(n),
      });
      written
        ..add(record)
        ..add(_renditionOf(record));
    }
    final newPrm = result.written[prmName];
    if (newPrm != null) {
      written.addAll(
        _writePrm(prmPath, prmText, prm.contents, newPrm, stageFolder),
      );
    }
  }

  if (r.flag('json')) {
    o.writeln(
      jsonEncode({...result.toJson(), 'dryRun': dryRun, 'written': written}),
    );
  } else {
    o
      ..writeln(
        'BASELINE major ${result.major}: ${result.release} starts from '
        '${result.previous} (tag ${result.tag})',
      )
      ..writeln('ENTRY    ${result.entryId}: ${result.summary}');
    for (final d in result.documents) {
      o.writeln(
        'DOCUMENT ${d.name}: ${d.status.name}'
        '${d.dropped.isEmpty ? '' : ', ${d.dropped.length} entr${d.dropped.length == 1 ? 'y' : 'ies'} dropped'}',
      );
      for (final x in d.dropped) {
        o.writeln(
          'DROPPED  ${x.id} ${x.version ?? '-'} (${x.changeId}, reachable at '
          '${result.tag})',
        );
      }
    }
    o.writeln(
      'major-baseline: ${result.written.length} document(s) written, '
      '${result.droppedCount} entr${result.droppedCount == 1 ? 'y' : 'ies'} '
      'dropped; '
      '${dryRun ? 'dry run, nothing written' : 'no change mark written'}',
    );
  }
  return 0;
}

/// The test mapping of `--backlinks` and `--tests-map`.
List<SpecImpactTestMapping> _clarificationTests(ArgResults r) {
  final out = <SpecImpactTestMapping>[];
  final backlinks = r.option('backlinks');
  if (backlinks != null) {
    out.addAll(testMappingsOfBacklinks(_readBacklinks(backlinks)));
  }
  final map = r.option('tests-map');
  if (map != null) {
    try {
      out.addAll(readImpactTestsMap(_readFile(map)));
    } on SpecImpactSetRefusal catch (x) {
      throw _UsageError('$map: ${x.message}');
    }
  }
  return out;
}

int _clarificationWorklist(ArgResults r, StringSink o, String outFile) {
  final releaseDir = _required(r, 'release');
  if (!Directory(releaseDir).existsSync()) {
    throw _UsageError('no such folder: $releaseDir');
  }
  final docs = _releaseDocuments(releaseDir);
  final worklist = clarificationWorklist(
    {for (final e in docs.entries) e.key: e.value.contents.document},
    tests: _clarificationTests(r),
    changeItem: r.option('change-item'),
  );
  final text = _worklistReport(worklist, docs.keys.toList(), releaseDir);
  final resolver = tomSpecsSchemaResolver();
  final violations = DocSpecsValidator(
    DocSpecsSchema.fromYamlText(
      tomSpecsBundledDocSpecsSchemas[kClarificationWorklistDocSpec]!,
    ),
    schemas: resolver,
  ).validateMarkdown(text);
  if (violations.isNotEmpty) {
    throw _Refused(
      {
        'refused': {
          'code': 'worklistInvalid',
          'violations': [
            for (final v in violations)
              {'rule': v.rule.name, 'line': v.line, 'message': v.message},
          ],
        },
      },
      'the worklist does not pass $kClarificationWorklistDocSpec: '
      '${violations.first.message}',
    );
  }
  _writeFile(outFile, text);
  if (r.flag('json')) {
    o.writeln(jsonEncode({...worklist.toJson(), 'written': outFile}));
  } else {
    for (final i in worklist.items) {
      o.writeln(
        'ITEM     ${i.document} ${i.sectionId}: '
        '${i.clarifications.length} clarification(s)'
        '${i.overlaps.isEmpty ? '' : ', ${i.overlaps.length} overlap(s)'}',
      );
    }
    o.writeln(
      'major-baseline: ${worklist.clarificationCount} clarification(s) in '
      '${worklist.items.length} item(s); wrote $outFile',
    );
  }
  return 0;
}

/// The worklist's data: the embedded YAML of its `WORKLIST` section.
Map<String, Object?> _readWorklist(String file) {
  final lines = _readFile(file).split('\n');
  final at = lines.indexWhere((l) => l.contains('<!--[WORKLIST]-->'));
  if (at < 0) {
    throw _UsageError('$file has no WORKLIST section');
  }
  final block = findEmbeddedYamlBlock(lines.sublist(at + 1));
  if (block.problem != null) {
    throw _UsageError('$file: the WORKLIST section holds no YAML block');
  }
  final parsed = parseEmbeddedYaml(block.content);
  if (parsed.errors.isNotEmpty || parsed.value is! Map<String, Object?>) {
    throw _UsageError('$file: the WORKLIST YAML does not read');
  }
  final value = parsed.value as Map<String, Object?>;
  if (value['format'] != kClarificationWorklistFormat) {
    throw _UsageError('$file is no clarification worklist');
  }
  return value;
}

int _checkClarifications(ArgResults r, StringSink o, String worklistFile) {
  final releaseDir = _required(r, 'release');
  if (!Directory(releaseDir).existsSync()) {
    throw _UsageError('no such folder: $releaseDir');
  }
  final worklist = _readWorklist(worklistFile);
  final docs = _releaseDocuments(releaseDir);
  final result = checkClarifications(
    {for (final e in docs.entries) e.key: e.value.contents.document},
    worklist,
    tests: _clarificationTests(r),
  );
  if (r.flag('json')) {
    o.writeln(jsonEncode({...result.toJson(), 'worklist': worklistFile}));
  } else {
    for (final (d, id, outcome) in result.outcomes) {
      o.writeln('${outcome.name.padRight(9)} $d $id');
    }
    for (final f in result.findings) {
      o.writeln('FINDING  ${f.code.name} ${f.sectionId}: ${f.message}');
    }
    o.writeln(
      'major-baseline: ${result.outcomes.length} clarification(s) checked, '
      '${result.findings.length} finding(s)',
    );
  }
  return result.findings.isEmpty ? 0 : 1;
}

/// The clarification worklist (DocSpecs `clarification-worklist/1.0`).
String _worklistReport(
  SpecClarificationWorklist w,
  List<String> documents,
  String releaseDir,
) {
  String values(Map<String, String> m) => m.isEmpty
      ? '—'
      : [
          for (final e in m.entries)
            '${e.key}: ${e.value.replaceAll('\n', ' ')}',
        ].join('; ');
  final b = StringBuffer()
    ..writeln('<!-- docspec: $kClarificationWorklistDocSpec -->')
    ..writeln(
      '# <!--[CLARIFICATIONS]--> Clarification Merge: '
      '${p.basename(p.normalize(p.absolute(releaseDir)))}',
    )
    ..writeln()
    ..writeln('## <!--[SUMMARY]--> Summary')
    ..writeln()
    ..writeln('Documents: ${documents.isEmpty ? '-' : documents.join(', ')}')
    ..writeln('Items: ${w.items.length}')
    ..writeln('Clarifications: ${w.clarificationCount}')
    ..writeln('ChangeItem: ${w.changeItem ?? '-'}')
    ..writeln()
    ..writeln('## <!--[HOW]--> How to Merge')
    ..writeln()
    ..writeln(
      'The clarification merge is a change item of the major, written with '
      'change marks in its first update round and reviewed like any change. '
      "Per item, the main text is rewritten around its clarifications: each "
      'clarification entry stays, with its section id, its `origin` and its '
      'mapped tests; clarifications that overlap (same item, same `when`) '
      'are combined into one entry, the tests of the others mapped to it. '
      'A clarification that is better left as it is gets `decision: kept` '
      'and a `reason` in the worklist below. Then '
      '`tomspecs :spec-major-baseline --release <folder> '
      '--check-clarifications <this file>` checks the result.',
    )
    ..writeln()
    ..writeln('## <!--[ITEMS]--> Items')
    ..writeln();
  if (w.items.isEmpty) {
    b.writeln('No item holds a clarification: there is nothing to merge.');
  } else {
    for (final i in w.items) {
      b.writeln(
        '- **${i.sectionId}**'
        '${i.headline == null ? '' : ' ${i.headline}'} '
        '(${i.document}, `${i.path}`): ${values(i.mainText)}',
      );
      for (final c in i.clarifications) {
        b.writeln(
          '  - ${c.kind} **${c.sectionId}**, origin `${c.origin}`: '
          '${values({...c.fields}..remove('origin'))}; tests: '
          '${c.tests.isEmpty ? 'none mapped' : c.tests.join(', ')}',
        );
      }
      for (final g in i.overlaps) {
        b.writeln('  - overlap (same `when`): ${g.join(', ')}');
      }
    }
  }
  b
    ..writeln()
    ..writeln('## <!--[WORKLIST]--> Worklist')
    ..writeln()
    ..writeln(embeddedYamlFence(writeEmbeddedYaml(w.toJson())));
  return b.toString();
}

// ---------------------------------------------------------------------------
// :spec-release-view, :spec-release-notes, :spec-trace
// ---------------------------------------------------------------------------

/// The DocSpecs schema of the release notes.
const kReleaseNotesDocSpec = 'release-notes/1.0';

/// The release of [folder] read with its documents: the release, the
/// release document's file name, and the documents of `documents/` by name.
(SpecRelease, String, Map<String, SpecDocument>) _readReleaseFolder(
  String folder,
) {
  if (!Directory(folder).existsSync()) {
    throw _UsageError('no such folder: $folder');
  }
  final prmPath = _basePrmOf(folder);
  final prmName = p.basename(prmPath);
  final prm = _decode(prmPath).document;
  final docs = {
    for (final e in _releaseDocuments(folder).entries)
      e.key: e.value.contents.document,
  };
  final SpecRelease? release;
  try {
    release = SpecRelease.read(
      SpecDocumentSet(somSpecModel, {prmName: prm, ...docs}),
    );
  } on SpecDocumentSetError catch (x) {
    throw _Refused({
      'refused': {'code': 'setRefused', 'folder': folder, 'message': '$x'},
    }, 'the documents of $folder do not form a set: $x');
  }
  if (release == null) {
    throw _Refused({
      'refused': {'code': 'prmInvalid', 'file': prmPath},
    }, '$prmPath holds no release');
  }
  return (release, prmName, docs);
}

/// Refuses an `--out` that would write over a document of record of
/// [folder] or its rendition.
void _guardOut(String? out, String folder) {
  if (out == null) return;
  final abs = p.normalize(p.absolute(out));
  final root = p.normalize(p.absolute(folder));
  if ((p.isWithin(root, abs) || p.dirname(abs) == root) &&
      RegExp(r'\.tomspecs\.(yaml|md)$').hasMatch(abs)) {
    throw _UsageError(
      '--out $out would write over a document of the release folder; '
      'a view is written beside it, never over a document of record',
    );
  }
}

/// `:spec-release-view` options.
ArgParser specReleaseViewParser() => ArgParser()
  ..addOption(
    'release',
    help: 'The release folder: its *.prm.tomspecs.yaml and documents/.',
    valueHelp: 'folder',
  )
  ..addOption(
    'later',
    help:
        'What is done with an item of a feature the release does not '
        'deliver: marked (its headline says later or deferred) or omitted.',
    allowed: ['marked', 'omitted'],
    defaultsTo: 'marked',
  )
  ..addOption(
    'path',
    help: 'Only this document path and what is below it.',
    valueHelp: 'doc path',
  )
  ..addOption(
    'out',
    help: 'Write the view (Markdown) to this file, never a document of record.',
    valueHelp: 'file.md',
  )
  ..addFlag('json', help: 'Print the result as JSON.', negatable: false)
  ..addFlag(
    'help',
    abbr: 'h',
    help: 'Show usage information.',
    negatable: false,
  );

const _releaseViewUsage =
    'spec-release-view --release <folder> [--later marked|omitted] '
    '[--path <doc path>] [--out <file.md>]';

/// `:spec-release-view`: the release's documents filtered by the features
/// its `PRM` delivers. It only reads, except the view `--out` names.
///
/// Exit codes: `0` written or printed; `2` a usage error or a refusal.
Future<int> runSpecReleaseView(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) => _runRelease(
  _releaseViewUsage,
  "Render a release's documents filtered by the features it delivers: the "
  'items of later stages marked as later (or deferred), or left out.',
  specReleaseViewParser(),
  arguments,
  out,
  err,
  _releaseViewCommand,
);

int _releaseViewCommand(ArgResults r, StringSink o) {
  final folder = _required(r, 'release');
  final outFile = r.option('out');
  _guardOut(outFile, folder);
  final (release, _, docs) = _readReleaseFolder(folder);
  final features = releaseViewFeatures(release);
  final view = releaseView(
    docs,
    features: features,
    later: SpecReleaseViewLater.values.byName(r.option('later')!),
    path: r.option('path'),
  );
  final part = release.release;
  final b = StringBuffer()
    ..writeln(
      '<!-- release view: ${part.product ?? '?'}@${part.version ?? '?'}; '
      'later=${view.later.name}'
      '${view.path == null ? '' : '; path=${view.path}'} -->',
    );
  for (final MapEntry(key: name, value: doc) in view.documents.entries) {
    final stripped = SpecDocumentStrip.strip(
      doc,
      const SpecStripOptions(drop: {'comments'}),
    ).document;
    b
      ..writeln()
      ..writeln('<!-- document: $name -->')
      ..write(stripped.toMarkdown(somSpecModel));
  }
  final markdown = b.toString();
  if (outFile != null) _writeFile(outFile, markdown);
  if (r.flag('json')) {
    o.writeln(
      jsonEncode({
        ...view.toJson(),
        'release': folder,
        'documents': view.documents.keys.toList(),
        'written': outFile,
      }),
    );
  } else if (outFile == null) {
    o.write(markdown);
  } else {
    for (final i in view.items) {
      if (i.state == SpecReleaseViewState.release) continue;
      o.writeln(
        '${i.state.name.toUpperCase().padRight(8)} ${i.document} ${i.id}',
      );
    }
    o.writeln(
      'release-view: ${features.length} feature(s) delivered, '
      '${view.items.where((i) => i.state != SpecReleaseViewState.release).length} '
      'item(s) ${view.later == SpecReleaseViewLater.marked ? 'marked' : 'left out'}; '
      'wrote $outFile',
    );
  }
  return 0;
}

/// `:spec-release-notes` options.
ArgParser specReleaseNotesParser() => ArgParser()
  ..addOption(
    'release',
    help: 'The release folder: its *.prm.tomspecs.yaml and documents/.',
    valueHelp: 'folder',
  )
  ..addOption(
    'base',
    help:
        "The base release's folder, for the base-to-release diff; not with "
        'an initial development.',
    valueHelp: 'folder',
  )
  ..addOption(
    'out',
    help: 'Write the notes (DocSpecs $kReleaseNotesDocSpec) to this file.',
    valueHelp: 'file.md',
  )
  ..addFlag('json', help: 'Print the result as JSON.', negatable: false)
  ..addFlag(
    'help',
    abbr: 'h',
    help: 'Show usage information.',
    negatable: false,
  );

const _releaseNotesUsage =
    'spec-release-notes --release <folder> [--base <folder>] [--out <file.md>]';

/// `:spec-release-notes`: the release's change set, what was delivered and
/// the base-to-release diff summary. It only reads, except `--out`.
///
/// Exit codes: `0` written or printed; `2` a usage error or a refusal.
Future<int> runSpecReleaseNotes(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) => _runRelease(
  _releaseNotesUsage,
  'Write the notes of a release: its change set, what was delivered and '
  'what not, and the summary of the diff from its base.',
  specReleaseNotesParser(),
  arguments,
  out,
  err,
  _releaseNotesCommand,
);

int _releaseNotesCommand(ArgResults r, StringSink o) {
  final folder = _required(r, 'release');
  final outFile = r.option('out');
  _guardOut(outFile, folder);
  final (release, _, docs) = _readReleaseFolder(folder);
  final initial = release.release.kind == 'initial';
  final baseDir = r.option('base');
  if (initial && baseDir != null) {
    throw const _UsageError('an initial development has no base: no --base');
  }
  if (!initial && baseDir == null) {
    throw const _UsageError(
      'give --base, the base release folder (only an initial development '
      'has none)',
    );
  }
  SpecDiff? diff;
  if (baseDir != null) {
    final (base, _, baseDocs) = _readReleaseFolder(baseDir);
    try {
      diff = specDiff(
        somSpecModel,
        from: baseDocs,
        to: docs,
        fromLabel: base.release.version ?? baseDir,
        toLabel: release.release.version ?? folder,
      );
    } on SpecDiffRefusal catch (x) {
      throw _Refused({'refused': x.toJson()}, x.message);
    }
  }
  final notes = releaseNotes(release, diff: diff);
  final markdown = _releaseNotesReport(notes);
  final violations = DocSpecsValidator(
    DocSpecsSchema.fromYamlText(
      tomSpecsBundledDocSpecsSchemas[kReleaseNotesDocSpec]!,
    ),
    schemas: tomSpecsSchemaResolver(),
  ).validateMarkdown(markdown);
  if (violations.isNotEmpty) {
    throw _Refused(
      {
        'refused': {
          'code': 'notesInvalid',
          'violations': [
            for (final v in violations)
              {'rule': v.rule.name, 'line': v.line, 'message': v.message},
          ],
        },
      },
      'the notes do not pass $kReleaseNotesDocSpec: '
      '${violations.first.message}',
    );
  }
  if (outFile != null) _writeFile(outFile, markdown);
  if (r.flag('json')) {
    o.writeln(jsonEncode({...notes.toJson(), 'written': outFile}));
  } else if (outFile == null) {
    o.write(markdown);
  } else {
    o.writeln(
      'release-notes: ${notes.items.length} change item(s)'
      '${notes.released ? ', ${notes.delivered.length} delivered' : ''}'
      '${notes.diff == null ? '' : ', ${notes.diff!.length} document(s) compared'}; '
      'wrote $outFile',
    );
  }
  return 0;
}

/// The release notes (DocSpecs `release-notes/1.0`).
String _releaseNotesReport(SpecReleaseNotes n) {
  String cell(Object? s) =>
      s == null || '$s'.isEmpty ? '—' : '$s'.replaceAll('|', r'\|');
  final b = StringBuffer()
    ..writeln('<!-- docspec: $kReleaseNotesDocSpec -->')
    ..writeln(
      '# <!--[RELEASENOTES]--> Release Notes: ${n.product ?? '?'} '
      '${n.version ?? '?'}',
    )
    ..writeln()
    ..writeln('## <!--[SUMMARY]--> Summary')
    ..writeln()
    ..writeln('Product: ${n.product ?? '-'}')
    ..writeln('Version: ${n.version ?? '-'}')
    ..writeln('Kind: ${n.kind ?? '-'}')
    ..writeln('Status: ${n.status ?? '-'}')
    ..writeln('Base: ${n.base == null || n.base!.isEmpty ? '-' : n.base}')
    ..writeln('Items: ${n.items.length}')
    ..writeln()
    ..writeln('## <!--[CHANGES]--> Changes')
    ..writeln();
  if (n.items.isEmpty) {
    b.writeln('The change set is empty.');
  } else {
    b
      ..writeln('| Item | Title | Category | Status |')
      ..writeln('| --- | --- | --- | --- |');
    for (final i in n.items) {
      b.writeln(
        '| ${i.id} | ${cell(i.title)} | ${cell(i.category)} | '
        '${cell(i.status)} |',
      );
    }
  }
  b
    ..writeln()
    ..writeln('## <!--[DELIVERY]--> Delivery')
    ..writeln();
  if (!n.released) {
    b.writeln(
      'The release is ${n.status ?? 'not released'}: its delivery record '
      'counts once it is released.',
    );
  } else {
    b.writeln(
      'Delivered: '
      '${n.delivered.isEmpty ? 'none' : n.delivered.map((i) => i.id).join(', ')}.',
    );
    b.writeln();
    b.writeln(
      'Not delivered: '
      '${n.notDelivered.isEmpty ? 'none' : n.notDelivered.map((i) => i.id).join(', ')}.',
    );
  }
  b
    ..writeln()
    ..writeln('## <!--[DIFF]--> Changes From the Base')
    ..writeln();
  final diff = n.diff;
  if (diff == null) {
    b.writeln(
      'An initial development has no base: the change set above is the '
      'release.',
    );
  } else if (diff.every((d) => d.counts.values.every((c) => c == 0))) {
    b.writeln('No document changed from the base.');
  } else {
    b
      ..writeln('| Document | Added | Removed | Moved | Changed |')
      ..writeln('| --- | --- | --- | --- | --- |');
    for (final d in diff) {
      b.writeln(
        '| ${d.document} | ${d.counts['added']} | ${d.counts['removed']} | '
        '${d.counts['moved']} | ${d.counts['changed']} |',
      );
    }
    for (final d in diff) {
      if (d.sections.isEmpty) continue;
      b
        ..writeln()
        ..writeln('Sections changed in ${d.document}:')
        ..writeln();
      for (final s in d.sections) {
        b.writeln('- ${s.isEmpty ? '(the document)' : s}');
      }
    }
  }
  return b.toString();
}

/// `:spec-trace` options.
ArgParser specTraceParser() => ArgParser()
  ..addOption(
    'release',
    help: 'The release folder: its *.prm.tomspecs.yaml and documents/.',
    valueHelp: 'folder',
  )
  ..addOption(
    'item',
    help:
        'The change item traced: CHI-ITEM-<n>, or a taken-in item '
        '<version>:CHI-ITEM-<n>.',
    valueHelp: 'id',
  )
  ..addOption(
    'section',
    help: 'Instead of --item: the document path traced back to its items.',
    valueHelp: 'doc path',
  )
  ..addOption(
    'extracts',
    help: 'The CodeSpecs extract folder (CE-*.extract.yaml).',
    valueHelp: 'dir',
  )
  ..addOption(
    'backlinks',
    help: 'The back-link index (:codespecs-validate --backlinks).',
    valueHelp: 'file',
  )
  ..addOption(
    'tests-map',
    help: 'The Phase 5 test mapping (tests: [{test, sections}]).',
    valueHelp: 'file',
  )
  ..addOption(
    'evidence',
    help:
        "The release's recorded test runs (*.testrun.yaml / *.testrun.json: "
        'date, results [{test, result}]); the newest counts.',
    valueHelp: 'dir',
  )
  ..addOption(
    'phase',
    help: "The release's phase: the columns of later phases are notApplicable.",
    valueHelp: 'n',
  )
  ..addOption(
    'out',
    help: 'Write the trace (Markdown) to this file.',
    valueHelp: 'file.md',
  )
  ..addFlag('json', help: 'Print the result as JSON.', negatable: false)
  ..addFlag(
    'help',
    abbr: 'h',
    help: 'Show usage information.',
    negatable: false,
  );

const _traceUsage =
    'spec-trace --release <folder> (--item <id> | --section <path>) '
    '[--extracts <dir>] [--backlinks <file>] [--tests-map <file>] '
    '[--evidence <dir>] [--out <file.md>]';

/// `:spec-trace`: from a change item to its sections, areas, code and
/// tests, or from a section back to its items, with the trace strip. It
/// only reads, except `--out`.
///
/// Exit codes: `0` traced; `2` a usage error or a refusal.
Future<int> runSpecTrace(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) => _runRelease(
  _traceUsage,
  'Trace a change item to the sections whose heading change ids name it, '
  'the CodeSpecs areas they route to, the code citing them and the tests '
  'mapped to them; or a section back to its items.',
  specTraceParser(),
  arguments,
  out,
  err,
  _traceCommand,
);

/// The newest recorded test run of [dir].
List<SpecTraceRun> _readRuns(String dir) {
  if (!Directory(dir).existsSync()) throw _UsageError('no such folder: $dir');
  final files =
      Directory(dir)
          .listSync()
          .whereType<File>()
          .where((f) => RegExp(r'\.testrun\.(ya?ml|json)$').hasMatch(f.path))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  (String, List<SpecTraceRun>)? newest;
  for (final f in files) {
    final parsed = parseEmbeddedYaml(f.readAsStringSync());
    final v = parsed.value;
    if (parsed.errors.isNotEmpty || v is! Map || v['results'] is! List) {
      throw _UsageError('${f.path} is no test run (date, results)');
    }
    final runs = [
      for (final x in (v['results'] as List))
        if (x is Map && x['test'] is String && x['result'] is String)
          SpecTraceRun(x['test'] as String, x['result'] as String),
    ];
    final date = '${v['date'] ?? ''}';
    if (newest == null || date.compareTo(newest.$1) >= 0) {
      newest = (date, runs);
    }
  }
  return newest?.$2 ?? const [];
}

int _traceCommand(ArgResults r, StringSink o) {
  final folder = _required(r, 'release');
  final item = r.option('item');
  final section = r.option('section');
  if ((item == null) == (section == null)) {
    throw const _UsageError('give either --item or --section');
  }
  if (item != null && !kChangeItemPattern.hasMatch(item)) {
    throw _UsageError(
      '--item $item is neither CHI-ITEM-<n> nor <version>:CHI-ITEM-<n>',
    );
  }
  final phaseText = r.option('phase');
  final phase = phaseText == null ? null : int.tryParse(phaseText);
  if (phaseText != null && phase == null) {
    throw _UsageError('--phase takes a number, not "$phaseText"');
  }
  final outFile = r.option('out');
  _guardOut(outFile, folder);
  final (release, _, docs) = _readReleaseFolder(folder);

  // The routing of every document: its feedsCode nodes, by area.
  final routes = <SpecTraceRoute>[];
  for (final doc in docs.values) {
    final List<CodeSpecsRouting> routings;
    try {
      routings = CodeSpecsExtractor(
        model: somSpecModel,
        document: doc,
        catalog: somCodeSpecsAreas,
      ).routings();
    } on Object {
      continue;
    }
    for (final x in routings) {
      if (x.verdict != CodeSpecsRoutingVerdict.feedsCode) continue;
      for (final v in x.values) {
        final area = somCodeSpecsAreas.byPart(v);
        if (area == null) continue;
        routes.add(
          SpecTraceRoute(
            x.path,
            area.code,
            'irspecs/${codeSpecsIrDocument(area)}',
          ),
        );
      }
    }
  }

  List<SpecTraceExtractEntry>? extracts;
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
      final CodeSpecsExtract x;
      try {
        x = CodeSpecsExtract.fromYaml(f.readAsStringSync(), source: f.path);
      } on Object catch (e) {
        throw _UsageError('${f.path} does not read: $e');
      }
      for (final e in x.entries) {
        extracts.add(SpecTraceExtractEntry(e.areaCode, e.path, e.sectionId));
        if (e.instanceId != null) {
          extracts.add(
            SpecTraceExtractEntry(e.areaCode, e.path, e.instanceId!),
          );
        }
      }
    }
  }
  Map<String, Object?>? backlinks;
  final backlinksPath = r.option('backlinks');
  if (backlinksPath != null) backlinks = _readBacklinks(backlinksPath);
  List<SpecImpactTestMapping>? tests;
  final testsMap = r.option('tests-map');
  if (testsMap != null) {
    try {
      tests = readImpactTestsMap(_readFile(testsMap));
    } on SpecImpactSetRefusal catch (x) {
      throw _UsageError('$testsMap: ${x.message}');
    }
  }
  final evidence = r.option('evidence');
  final runs = evidence == null ? null : _readRuns(evidence);

  final trace = specTrace(
    docs,
    item: item,
    section: section,
    changeItems: release.changeItems,
    routes: routes,
    extracts: extracts,
    backlinks: backlinks,
    tests: tests,
    runs: runs,
    phase: phase,
  );
  final markdown = _traceReport(trace, release);
  if (outFile != null) _writeFile(outFile, markdown);
  if (r.flag('json')) {
    o.writeln(jsonEncode({...trace.toJson(), 'written': outFile}));
  } else if (outFile == null) {
    o.write(markdown);
  } else {
    o.writeln(
      'trace: ${trace.sections.length} section(s); '
      '${[for (final e in trace.strip.entries) '${e.key} ${e.value.name}'].join(', ')}; '
      'wrote $outFile',
    );
  }
  return 0;
}

/// The trace as Markdown, for the MD Browser.
String _traceReport(SpecTrace t, SpecRelease release) {
  final part = release.release;
  String list(List<String>? l) => l == null
      ? 'not available (its input was not given)'
      : l.isEmpty
      ? 'none'
      : l.map((x) => '`$x`').join(', ');
  final b = StringBuffer()
    ..writeln(
      '# Trace of ${t.item ?? t.section} in ${part.product ?? '?'} '
      '${part.version ?? '?'}',
    )
    ..writeln()
    ..writeln('| ${kTraceStripColumns.join(' | ')} |')
    ..writeln('| ${[for (final _ in kTraceStripColumns) '---'].join(' | ')} |')
    ..writeln(
      '| ${[for (final k in kTraceStripColumns) t.strip[k]!.name].join(' | ')} |',
    )
    ..writeln()
    ..writeln('## Sections')
    ..writeln();
  if (t.sections.isEmpty) {
    b.writeln('No section names it.');
  } else {
    for (final s in t.sections) {
      b.writeln(
        '- ${s.document} `${s.path}` (${s.sectionId})'
        '${s.headline == null ? '' : ' ${s.headline}'}: '
        '${s.changeItems.join(', ')}',
      );
    }
  }
  b
    ..writeln()
    ..writeln('## Items')
    ..writeln()
    ..writeln(list(t.items))
    ..writeln()
    ..writeln('## CodeSpecs')
    ..writeln()
    ..writeln(
      'Areas routed: ${t.areas == null
          ? 'not available'
          : t.areas!.isEmpty
          ? 'none'
          : [for (final a in t.areas!) '${a.area} (`${a.irDocument}`)'].join(', ')}',
    )
    ..writeln()
    ..writeln('Extract entries: ${list(t.extractAreas)}')
    ..writeln()
    ..writeln('## Code')
    ..writeln()
    ..writeln(list(t.code))
    ..writeln()
    ..writeln('## Tests')
    ..writeln()
    ..writeln(list(t.tests));
  return b.toString();
}

// ---------------------------------------------------------------------------
// :spec-merge-driver
// ---------------------------------------------------------------------------

/// The marker line of the `post-merge` hook `--install-hook` writes; a hook
/// without it is not ours and is never touched.
const kMergeDriverHookMarker =
    '# tomspecs merge driver: regenerate the renditions of the merged '
    'documents';

/// The `.gitattributes` lines `--install` writes.
const kMergeDriverAttributes = [
  '*.tomspecs.yaml merge=tomspecs',
  '*.tomspecs.md merge=ours',
];

/// The local git config `--install` writes: key → value. `merge.ours` is the
/// driver `*.tomspecs.md merge=ours` names (git has no built-in `ours` file
/// driver): `true` keeps our side.
const kMergeDriverConfig = {
  'merge.tomspecs.name':
      'TomSpecs three-way merge (tomspecs :spec-merge-driver)',
  'merge.tomspecs.driver': 'tomspecs :spec-merge-driver %O %A %B %P',
  'merge.ours.name': 'keep ours (tomspecs: renditions are never merged)',
  'merge.ours.driver': 'true',
};

/// `:spec-merge-driver` options.
ArgParser specMergeDriverParser() => ArgParser()
  ..addFlag(
    'install',
    help:
        'Register the driver in --repo: the .gitattributes lines (to be '
        'committed) and the clone\'s local git config.',
    negatable: false,
  )
  ..addFlag(
    'install-hook',
    help:
        'Write the opt-in local post-merge hook that regenerates the '
        'renditions of the merged documents.',
    negatable: false,
  )
  ..addFlag(
    'check',
    help:
        'Report what is missing in --repo: the attributes, the local config, '
        'tomspecs on PATH; and whether the hook is installed.',
    negatable: false,
  )
  ..addFlag(
    'uninstall',
    help: 'Remove the local config the driver wrote, and its post-merge hook.',
    negatable: false,
  )
  ..addFlag(
    'render-merged',
    help:
        'Regenerate the renditions of the *.tomspecs.yaml files the last '
        'merge changed (--from..HEAD).',
    negatable: false,
  )
  ..addOption(
    'repo',
    help: 'The repository (any folder inside the clone).',
    valueHelp: 'dir',
  )
  ..addOption(
    'from',
    help: 'With --render-merged: the revision before the merge.',
    defaultsTo: 'ORIG_HEAD',
    valueHelp: 'rev',
  )
  ..addFlag('json', help: 'Print the result as JSON.', negatable: false)
  ..addFlag(
    'help',
    abbr: 'h',
    help: 'Show usage information.',
    negatable: false,
  );

const _mergeDriverUsage =
    'spec-merge-driver <base> <ours> <theirs> <path> | '
    '(--install | --install-hook | --check | --uninstall | --render-merged) '
    '--repo <dir>';

/// `:spec-merge-driver`: the git merge driver of `*.tomspecs.yaml`, and its
/// registration. As a driver git calls it with `%O %A %B %P`; the merged
/// YAML is written into `%A`.
///
/// Exit codes: `0` merged clean (or installed, checked clean); `1` conflict
/// blocks written, or the text fallback with conflict markers (or a check
/// that found something missing); `2` a usage error or a refusal.
Future<int> runSpecMergeDriver(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) async {
  final o = out ?? stdout;
  final e = err ?? stderr;
  final parser = specMergeDriverParser();
  ArgResults? r;
  try {
    try {
      r = parser.parse(arguments);
      _takeForce(parser, r);
    } on FormatException catch (x) {
      throw _UsageError(x.message);
    }
    if (r.flag('help')) {
      o
        ..writeln('Usage: tomspecs :$_mergeDriverUsage')
        ..writeln()
        ..writeln(
          'Merge three versions of a *.tomspecs.yaml as git asks a merge '
          'driver to (%O %A %B %P): by section and list-item id, form field '
          'and value, embedded YAML by key; the result written into <ours>. '
          'Or register the driver in a repository, check, uninstall, or '
          'regenerate the renditions of the merged documents.',
        )
        ..writeln()
        ..writeln(parser.usage);
      return 0;
    }
    final modes = [
      for (final m in [
        'install',
        'install-hook',
        'check',
        'uninstall',
        'render-merged',
      ])
        if (r.flag(m)) m,
    ];
    if (modes.length > 1) {
      throw _UsageError('--${modes.join(' and --')} are runs of their own');
    }
    if (modes.isEmpty) {
      if (r.rest.length != 4) {
        throw const _UsageError(
          'a merge takes the four files git passes: <base> <ours> <theirs> '
          '<path>',
        );
      }
      return _mergeDriver(r.rest, o, e);
    }
    if (r.rest.isNotEmpty) {
      throw _UsageError('unexpected argument: ${r.rest.first}');
    }
    final repo = _required(r, 'repo');
    final top = _git(repo, ['rev-parse', '--show-toplevel'])?.trim();
    if (top == null || !Directory(repo).existsSync()) {
      throw _Refused({
        'refused': {'code': 'notInGit', 'folder': repo},
      }, '$repo is in no git repository');
    }
    return switch (modes.single) {
      'install' => _driverInstall(top, r, o),
      'install-hook' => _driverInstallHook(top, r, o),
      'check' => _driverCheck(top, r, o),
      'uninstall' => _driverUninstall(top, r, o),
      _ => _renderMerged(top, r.option('from')!, r, o),
    };
  } on _UsageError catch (x) {
    e
      ..writeln('error: ${x.message}')
      ..writeln('Usage: tomspecs :$_mergeDriverUsage')
      ..writeln(parser.usage);
    return 2;
  } on _Refused catch (x) {
    if (r?.flag('json') ?? false) o.writeln(jsonEncode(x.json));
    e.writeln('refused: ${x.message}');
    return 2;
  }
}

/// Why one side of a driver merge cannot be merged as a document.
class _Unmergeable implements Exception {
  const _Unmergeable(this.message);
  final String message;
}

/// [text] of the side [label] decoded with its own stamp: an empty file is
/// an empty document (a file added on both sides has no base).
(SpecDocument, SpecYamlContents?, SpecRoot?) _driverSide(
  String label,
  String text,
) {
  if (text.trim().isEmpty) return (SpecDocument(), null, null);
  if (RegExp(r'^(<{7}|>{7}|={7})( |$)', multiLine: true).hasMatch(text)) {
    throw _Unmergeable('$label holds leftover conflict markers');
  }
  final root = _yamlRoot(text);
  if (root == null) throw _Unmergeable('$label names no root of the model');
  try {
    final contents = decodeSpecYaml(text, _tree(root.type));
    checkSomModelVersion(
      somSpecModel.modelVersionString,
      contents.modelVersion,
    );
    return (contents.document, contents, root);
  } on SomVersionException catch (x) {
    throw _Unmergeable('$label is not read: ${x.message}');
  } on Object catch (x) {
    throw _Unmergeable('$label does not parse: $x');
  }
}

/// Whether model version [a] is above [b] (dotted numbers; a missing stamp
/// is the lowest).
bool _stampAbove(String? a, String? b) {
  List<int> parts(String? v) => [
    for (final s in (v ?? '').split(RegExp(r'[.+-]')))
      if (int.tryParse(s) != null) int.parse(s),
  ];
  final x = parts(a), y = parts(b);
  for (var i = 0; i < x.length || i < y.length; i++) {
    final m = i < x.length ? x[i] : -1, n = i < y.length ? y[i] : -1;
    if (m != n) return m > n;
  }
  return false;
}

int _mergeDriver(List<String> args, StringSink o, StringSink e) {
  final [basePath, oursPath, theirsPath, path] = args;
  for (final f in [basePath, oursPath, theirsPath]) {
    if (!File(f).existsSync()) throw _UsageError('no such file: $f');
  }
  final oursText = File(oursPath).readAsStringSync();
  try {
    final (b, _, rb) = _driverSide(
      'the base of $path',
      File(basePath).readAsStringSync(),
    );
    final (us, uc, ru) = _driverSide('ours of $path', oursText);
    final (th, tc, rt) = _driverSide(
      'theirs of $path',
      File(theirsPath).readAsStringSync(),
    );
    final roots = {
      for (final x in [rb, ru, rt])
        if (x != null) x.type,
    };
    if (roots.length != 1) {
      throw _Unmergeable(
        roots.isEmpty
            ? '$path is empty on every side'
            : 'the sides of $path populate different roots: ${roots.join(', ')}',
      );
    }
    final root = roots.single;
    final result = mergeThreeWay(
      b,
      us,
      th,
      SpecThreeWayOptions(model: somSpecModel),
    );
    // The newer side's stamp: a field only one model version has came from
    // the side that has it.
    final stampOf = _stampAbove(tc?.modelVersion, uc?.modelVersion)
        ? tc?.modelVersion
        : uc?.modelVersion ?? tc?.modelVersion;
    final stamp = somWriteStamp(
      somSpecModel.modelVersionString,
      stampOf,
      keepStamp: true,
    );
    if (stamp == null) {
      throw _Unmergeable('$path may not be written at its stamp $stampOf');
    }
    final encoded = SpecDocumentYaml.encode(
      document: result.merged,
      tree: _tree(root),
      modelVersion: stamp,
      review: uc?.review ?? tc?.review,
    );
    final yaml = uc == null
        ? encoded
        : keepYamlLayout(oursText, encoded, _tree(root));
    final again = SpecDocumentYaml.decode(yaml, _tree(root));
    if (jsonEncode(again.document.toJson()) !=
        jsonEncode(result.merged.toJson())) {
      throw _Unmergeable(
        'the YAML merged for $path does not decode to the '
        'merged document',
      );
    }
    File(oursPath).writeAsStringSync(yaml);
    final rep = result.report;
    final n = rep.conflicts.length;
    e.writeln(
      'tomspecs merge $path: ${rep.merged.length} value(s) merged, '
      '${rep.added.length} added, ${rep.removed.length} removed, '
      '${rep.moved.length} moved, $n conflict block(s)'
      '${n == 0 ? '' : ' (${rep.conflicts.map((c) => c.id).join(', ')}): decide them, then commit'}',
    );
    return n == 0 ? 0 : 1;
  } on _Unmergeable catch (x) {
    // The text fallback: git's own line merge, conflict markers and all.
    e.writeln(
      'tomspecs merge $path: ${x.message}; merged as text by git merge-file '
      'instead',
    );
    final merged = Process.runSync('git', [
      'merge-file',
      '-L',
      'ours',
      '-L',
      'base',
      '-L',
      'theirs',
      oursPath,
      basePath,
      theirsPath,
    ]);
    // `git merge-file` exits 0 on a clean merge, with the number of
    // conflicts (capped at 127) when it wrote markers, and negative or above
    // 127 when it could not merge at all (the file left as it was).
    final code = merged.exitCode;
    if (code == 0) return 0;
    if (code > 0 && code <= 127) return 1;
    e.writeln(
      'tomspecs merge $path: git merge-file failed (exit $code), $oursPath '
      'left as ours, unmerged: ${'${merged.stderr}'.trim()}',
    );
    return 2;
  }
}

String _gitPath(String top, String path) =>
    (_git(top, ['rev-parse', '--git-path', path]) ?? '.git/$path').trim();

String _hookPath(String top) {
  final h = _gitPath(top, 'hooks/post-merge');
  return p.isAbsolute(h) ? h : p.join(top, h);
}

int _driverInstall(String top, ArgResults r, StringSink o) {
  final attributes = File(p.join(top, '.gitattributes'));
  final had = attributes.existsSync() ? attributes.readAsStringSync() : '';
  final lines = had.split('\n').map((l) => l.trim()).toSet();
  final add = [
    for (final l in kMergeDriverAttributes)
      if (!lines.contains(l)) l,
  ];
  if (add.isNotEmpty) {
    final sep = had.isEmpty || had.endsWith('\n') ? '' : '\n';
    attributes.writeAsStringSync(
      '$had$sep${had.contains('# tomspecs') ? '' : '# tomspecs: *.tomspecs.yaml merged by tomspecs :spec-merge-driver, renditions keep ours\n'}${add.join('\n')}\n',
    );
  }
  final set = <String>[];
  for (final MapEntry(:key, :value) in kMergeDriverConfig.entries) {
    final now = _git(top, ['config', '--local', '--get', key])?.trim();
    if (now == value) continue;
    // A merge.ours another tool set up is left as it is.
    if (key.startsWith('merge.ours.') && now != null && now.isNotEmpty) {
      continue;
    }
    _git(top, ['config', '--local', key, value]);
    set.add(key);
  }
  final result = {
    'repo': top,
    'attributesAdded': add,
    'configSet': set,
    'attributesFile': attributes.path,
  };
  if (r.flag('json')) {
    o.writeln(jsonEncode(result));
  } else {
    o.writeln(
      add.isEmpty && set.isEmpty
          ? 'merge-driver: installed already in $top'
          : 'merge-driver: installed in $top — ${add.length} attribute '
                'line(s) added to .gitattributes (commit it), '
                '${set.length} local config value(s) set',
    );
  }
  return 0;
}

String _hookScript() =>
    '#!/bin/sh\n'
    '$kMergeDriverHookMarker\n'
    '# (written by tomspecs :spec-merge-driver --install-hook; removed by\n'
    '# --uninstall). A local hook: nothing runs on a server.\n'
    'exec tomspecs :spec-merge-driver --render-merged --repo '
    '"\$(git rev-parse --show-toplevel)"\n';

int _driverInstallHook(String top, ArgResults r, StringSink o) {
  final hook = File(_hookPath(top));
  var status = 'installed';
  if (hook.existsSync()) {
    final text = hook.readAsStringSync();
    if (!text.contains(kMergeDriverHookMarker)) {
      throw _Refused(
        {
          'refused': {'code': 'hookExists', 'hook': hook.path},
        },
        '${hook.path} exists and is not the tomspecs hook; it is left as '
        'it is (run --render-merged from it yourself)',
      );
    }
    status = text == _hookScript() ? 'unchanged' : 'updated';
  }
  if (status != 'unchanged') {
    hook
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(_hookScript());
    Process.runSync('chmod', ['+x', hook.path]);
  }
  if (r.flag('json')) {
    o.writeln(jsonEncode({'repo': top, 'hook': hook.path, 'status': status}));
  } else {
    o.writeln('merge-driver: post-merge hook $status (${hook.path})');
  }
  return 0;
}

/// Whether `tomspecs` is found on PATH.
bool _tomspecsOnPath() {
  final r = Process.runSync(Platform.isWindows ? 'where' : 'which', [
    'tomspecs',
  ]);
  return r.exitCode == 0 && '${r.stdout}'.trim().isNotEmpty;
}

int _driverCheck(String top, ArgResults r, StringSink o) {
  final attributes = File(p.join(top, '.gitattributes'));
  final lines = attributes.existsSync()
      ? attributes.readAsStringSync().split('\n').map((l) => l.trim()).toSet()
      : <String>{};
  final missingAttributes = [
    for (final l in kMergeDriverAttributes)
      if (!lines.contains(l)) l,
  ];
  // The driver as written, and some `merge.ours` driver (another tool's
  // counts: renditions only need one that keeps ours). Read from the
  // repository's local config only, where --install writes them and
  // --uninstall removes them: a global entry is not this repository's.
  String? config(String key) =>
      _git(top, ['config', '--local', '--get', key])?.trim();
  final missingConfig = [
    if (config('merge.tomspecs.driver') !=
        kMergeDriverConfig['merge.tomspecs.driver'])
      'merge.tomspecs.driver',
    if ((config('merge.ours.driver') ?? '').isEmpty) 'merge.ours.driver',
  ];
  final onPath = _tomspecsOnPath();
  final hook = File(_hookPath(top));
  final hookInstalled =
      hook.existsSync() &&
      hook.readAsStringSync().contains(kMergeDriverHookMarker);
  final ok = missingAttributes.isEmpty && missingConfig.isEmpty && onPath;
  if (r.flag('json')) {
    o.writeln(
      jsonEncode({
        'repo': top,
        'ok': ok,
        'missingAttributes': missingAttributes,
        'missingConfig': missingConfig,
        'tomspecsOnPath': onPath,
        'hookInstalled': hookInstalled,
      }),
    );
  } else {
    for (final l in missingAttributes) {
      o.writeln('MISSING  .gitattributes: $l');
    }
    for (final k in missingConfig) {
      o.writeln('MISSING  local git config: $k');
    }
    if (!onPath) o.writeln('MISSING  tomspecs on PATH');
    o
      ..writeln(
        'HOOK     post-merge ${hookInstalled ? 'installed' : 'not installed '
                  '(optional: --install-hook, else --render-merged after a merge)'}',
      )
      ..writeln(
        ok
            ? 'merge-driver: ready in $top'
            : 'merge-driver: not ready in $top (tomspecs :spec-merge-driver '
                  '--install --repo $top)',
      );
  }
  return ok ? 0 : 1;
}

int _driverUninstall(String top, ArgResults r, StringSink o) {
  final removed = <String>[];
  if (_git(top, ['config', '--local', '--get', 'merge.tomspecs.driver']) !=
      null) {
    _git(top, ['config', '--local', '--remove-section', 'merge.tomspecs']);
    removed.add('merge.tomspecs');
  }
  if (_git(top, ['config', '--local', '--get', 'merge.ours.name'])?.trim() ==
      kMergeDriverConfig['merge.ours.name']) {
    _git(top, ['config', '--local', '--remove-section', 'merge.ours']);
    removed.add('merge.ours');
  }
  final hook = File(_hookPath(top));
  var hookRemoved = false;
  if (hook.existsSync() &&
      hook.readAsStringSync().contains(kMergeDriverHookMarker)) {
    hook.deleteSync();
    hookRemoved = true;
  }
  if (r.flag('json')) {
    o.writeln(
      jsonEncode({
        'repo': top,
        'configRemoved': removed,
        'hookRemoved': hookRemoved,
      }),
    );
  } else {
    o.writeln(
      'merge-driver: ${removed.isEmpty ? 'no local config' : removed.join(', ')} '
      'removed${hookRemoved ? ', post-merge hook removed' : ''}; '
      '.gitattributes left as committed',
    );
  }
  return 0;
}

int _renderMerged(String top, String from, ArgResults r, StringSink o) {
  final changed =
      (_git(top, [
                'diff',
                '--name-only',
                '--diff-filter=AM',
                from,
                'HEAD',
                '--',
                '*.tomspecs.yaml',
              ]) ??
              '')
          .split('\n')
          .where((l) => l.trim().isNotEmpty)
          .toList();
  final byFolder = <String, List<String>>{};
  for (final f in changed) {
    final abs = p.join(top, f);
    if (!File(abs).existsSync()) continue;
    byFolder.putIfAbsent(p.dirname(abs), () => []).add(p.basename(abs));
  }
  final written = <String>[];
  final skipped = <String, String>{};
  for (final MapEntry(key: folder, value: names) in byFolder.entries) {
    final now = <String, _NowDocument>{};
    for (final f in Directory(folder).listSync().whereType<File>()) {
      if (!f.path.endsWith('.tomspecs.yaml')) continue;
      final text = f.readAsStringSync();
      try {
        now[p.basename(f.path)] = _NowDocument(
          f.path,
          text,
          _decodeText(f.path, text),
        );
      } on _Refused catch (x) {
        if (names.contains(p.basename(f.path))) skipped[f.path] = x.message;
      }
    }
    final targets = {
      for (final n in names)
        if (now[n] != null) n: now[n]!.contents.document,
    };
    final Map<String, (String, String)> files;
    try {
      files = _documentFiles(targets, now);
    } on _Refused catch (x) {
      for (final n in targets.keys) {
        skipped[p.join(folder, n)] = x.message;
      }
      continue;
    }
    for (final MapEntry(key: n, value: texts) in files.entries) {
      final md = _renditionOf(now[n]!.path);
      _writeAtomic(md, texts.$2);
      written.add(md);
    }
  }
  if (r.flag('json')) {
    o.writeln(
      jsonEncode({
        'repo': top,
        'from': from,
        'merged': changed,
        'written': written,
        'skipped': skipped,
      }),
    );
  } else {
    for (final w in written) {
      o.writeln('RENDERED $w');
    }
    for (final MapEntry(:key, :value) in skipped.entries) {
      o.writeln('SKIPPED  $key: $value');
    }
    o.writeln(
      'merge-driver: ${written.length} rendition(s) regenerated for '
      '${changed.length} merged document(s); commit them',
    );
  }
  return skipped.isEmpty ? 0 : 1;
}

// ---------------------------------------------------------------------------
// The defect tools: :spec-derivation-check, :spec-red-green, :spec-suite-check
// ---------------------------------------------------------------------------

/// The documents a defect tool reads: `--release <folder>` (its documents/
/// and its release document) or `--files <file>…` (a release document among
/// them gives the release).
(Map<String, SpecDocument>, SpecRelease?) _defectDocuments(ArgResults r) {
  final folder = r.option('release');
  final files = r.multiOption('files');
  if ((folder == null) == files.isEmpty) {
    throw const _UsageError('give either --release or --files');
  }
  if (folder != null) {
    final (release, _, docs) = _readReleaseFolder(folder);
    return (docs, release);
  }
  final docs = <String, SpecDocument>{};
  for (final f in files) {
    if (!File(f).existsSync()) throw _UsageError('no such file: $f');
    docs[p.basename(f)] = _decode(f).document;
  }
  SpecRelease? release;
  try {
    release = SpecRelease.read(SpecDocumentSet(somSpecModel, docs));
  } on SpecDocumentSetError {
    release = null;
  }
  if (release != null) docs.remove(release.prmName);
  return (docs, release);
}

/// The tests of `--backlinks` (each declaration a test,
/// `<package>/<file>#<name>`) and `--tests-map`.
/// The back-link index at [path] (`:codespecs-validate --backlinks`, format
/// `codespecs-backlinks`). An empty file or an empty JSON object is the empty
/// index: a release whose code has no CodeSpecs back-links still runs the
/// checks on its test mapping. Anything else that is not an index is refused
/// through [refuse] (default: a usage error).
Map<String, Object?> _readBacklinks(
  String path, [
  Never Function(String message)? refuse,
]) {
  Never fail(String message) =>
      refuse == null ? throw _UsageError(message) : refuse(message);
  final text = _readFile(path);
  if (text.trim().isEmpty) return const {'format': 'codespecs-backlinks'};
  final Object? json;
  try {
    json = jsonDecode(text);
  } on FormatException catch (x) {
    fail('$path is no JSON: ${x.message}');
  }
  if (json is Map && json.isEmpty) {
    return const {'format': 'codespecs-backlinks'};
  }
  if (json is! Map<String, Object?> ||
      json['format'] != 'codespecs-backlinks') {
    fail('$path is no codespecs-backlinks index');
  }
  return json;
}

List<SpecImpactTestMapping> _defectTests(ArgResults r, {bool required = true}) {
  final backlinks = r.option('backlinks');
  if (backlinks == null && required) {
    throw const _UsageError(
      'give --backlinks, the back-link index (:codespecs-validate '
      '--backlinks)',
    );
  }
  final out = <SpecImpactTestMapping>[];
  if (backlinks != null) {
    out.addAll(testMappingsOfBacklinks(_readBacklinks(backlinks)));
  }
  final map = r.option('tests-map');
  if (map != null) {
    try {
      out.addAll(readImpactTestsMap(_readFile(map)));
    } on SpecImpactSetRefusal catch (x) {
      throw _UsageError('$map: ${x.message}');
    }
  }
  return out;
}

/// Whether [id] looks like a list item's section id (`STEM-TYPE-…`).
final _itemIdPattern = RegExp(r'^[A-Z][A-Z0-9]*-[A-Z0-9]+-[A-Za-z0-9-]+$');

/// Every list item of [docs] by its id: (document, path).
Map<String, (String, String)> _itemIndex(Map<String, SpecDocument> docs) {
  final out = <String, (String, String)>{};
  for (final MapEntry(key: name, value: doc) in docs.entries) {
    for (final list in doc.listPaths) {
      for (final item in doc.listItems(list)) {
        out.putIfAbsent(specItemIdOf(doc, item), () => (name, item));
      }
    }
  }
  return out;
}

Map<String, bool>? _facetListsCache;

/// The list ids of the model whose items carry a criterion place
/// ([kCriterionLists]) somewhere below them: list id → whether they do.
Map<String, bool> _facetLists() => _facetListsCache ??= () {
  final refl = SpecReflection(somSpecModel);
  final out = <String, bool>{};
  for (final root in somSpecModel.roots) {
    final positions = specSectionPositions(refl, root.type);
    for (final p in positions) {
      if (!p.isMember || p.member?.kind != SpecFieldKind.list) continue;
      final id = p.path.split('/').last;
      if (!id.endsWith('-LST')) continue;
      final carries = positions.any(
        (q) =>
            q.path.startsWith('${p.path}-*/') &&
            kCriterionLists.containsKey(q.path.split('/').last),
      );
      out[id] = (out[id] ?? false) || carries;
    }
  }
  return out;
}();

/// The clarifications of the change item [item] of [release]: the criteria
/// whose origin names it at this release's version, and the ids its defect
/// detail lists.
Set<String> _clarificationsOf(
  SpecChangeItem item,
  String? version,
  List<SpecCriterion> criteria,
) {
  final out = <String>{};
  for (final c in criteria) {
    final ref = c.origin == null ? null : SpecChangeItemRef.parse(c.origin!);
    if (ref != null &&
        ref.id == item.id &&
        (version == null || ref.version == version)) {
      out.add(c.sectionId);
    }
  }
  return {...out, ...?item.defect?.clarifications};
}

/// The tests mapped to [c] (by section id or path).
List<String> _testsOf(
  List<SpecImpactTestMapping> tests,
  String sectionId,
  String? path,
) => [
  for (final t in tests)
    if (t.sections.any(
      (s) =>
          s == sectionId ||
          (path != null && (s == path || s.startsWith('$path/'))),
    ))
      t.test,
];

/// The F4 items of [release] (root cause `f4TestTypeMissing`) with the
/// places of their escape note: covered (a change item closes it) and not.
List<Map<String, Object?>> _f4Report(SpecRelease? release) => [
  for (final i in release?.changeItems ?? const <SpecChangeItem>[])
    if (i.defect?.rootCause == 'f4TestTypeMissing')
      {
        'item': i.id,
        'escapeNote': i.defect!.escapeNote,
        'covered': [
          for (final g in i.defect!.sameGapElsewhere)
            if ((g.closedBy ?? '').trim().isNotEmpty)
              {'place': g.place, 'closedBy': g.closedBy},
        ],
        'uncovered': [
          for (final g in i.defect!.sameGapElsewhere)
            if ((g.closedBy ?? '').trim().isEmpty) {'place': g.place},
        ],
      },
];

/// Writes the result's JSON to `--result` and a Markdown report to `--out`.
void _writeDefectOutputs(
  ArgResults r,
  Map<String, Object?> json,
  String title,
  List<Map<String, Object?>> findings,
) {
  final result = r.option('result');
  if (result != null) {
    _writeFile(result, '${const JsonEncoder.withIndent('  ').convert(json)}\n');
  }
  final out = r.options.contains('out') ? r.option('out') : null;
  if (out != null) {
    final b = StringBuffer()
      ..writeln('# $title')
      ..writeln()
      ..writeln(
        findings.isEmpty ? 'No finding.' : '${findings.length} finding(s):',
      );
    if (findings.isNotEmpty) b.writeln();
    for (final f in findings) {
      b.writeln('- `${f['code']}` ${f['message']}');
    }
    final f4 = (json['f4'] as List?) ?? const [];
    if (f4.isNotEmpty) {
      b
        ..writeln()
        ..writeln('## F4 items: the areas of their escape note')
        ..writeln();
      for (final x in f4.cast<Map>()) {
        b.writeln(
          '- ${x['item']}: covered '
          '${(x['covered'] as List).isEmpty ? 'none' : [for (final c in (x['covered'] as List).cast<Map>()) '${c['place']} (${c['closedBy']})'].join(', ')}; '
          'uncovered '
          '${(x['uncovered'] as List).isEmpty ? 'none' : [for (final c in (x['uncovered'] as List).cast<Map>()) c['place']].join(', ')}',
        );
      }
    }
    _writeFile(out, b.toString());
  }
}

/// `:spec-derivation-check` options.
ArgParser specDerivationCheckParser() => ArgParser()
  ..addOption(
    'release',
    help: 'The release folder: its documents/ and *.prm.tomspecs.yaml.',
    valueHelp: 'folder',
  )
  ..addMultiOption(
    'files',
    help:
        'Instead of --release: the documents (a release document among '
        'them gives the change items).',
    valueHelp: 'file',
  )
  ..addOption(
    'backlinks',
    help:
        'The back-link index (:codespecs-validate --backlinks): each '
        "declaration a test, mapped by its @DocSpec tokens.",
    valueHelp: 'file',
  )
  ..addOption(
    'tests-map',
    help: 'Also: the Phase 5 test mapping (tests: [{test, sections}]).',
    valueHelp: 'file',
  )
  ..addOption('out', help: 'Write a Markdown report.', valueHelp: 'file.md')
  ..addOption('result', help: 'Write the result as JSON.', valueHelp: 'file')
  ..addFlag('json', help: 'Print the result as JSON.', negatable: false)
  ..addFlag(
    'help',
    abbr: 'h',
    help: 'Show usage information.',
    negatable: false,
  );

const _derivationUsage =
    'spec-derivation-check (--release <folder> | --files <file>…) '
    '--backlinks <file>';

/// `:spec-derivation-check`: every criterion and example has a mapped
/// test, every test is mapped to a section, every mapped id exists, every
/// category F item's clarification has a regression test, every item a test
/// is derived from carries the facet.
///
/// Exit codes: `0` clean; `1` findings; `2` a usage error or a refusal.
Future<int> runSpecDerivationCheck(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) => _runRelease(
  _derivationUsage,
  'Check the derivation of tests from the specification: criteria and '
  'examples without a mapped test, tests mapped to no section, mapped ids '
  'that do not exist, category F '
  'items whose clarifications have no regression test, tests derived from an '
  'item kind without the examples-and-criteria facet.',
  specDerivationCheckParser(),
  arguments,
  out,
  err,
  _derivationCheck,
);

int _derivationCheck(ArgResults r, StringSink o) {
  final (docs, release) = _defectDocuments(r);
  final tests = _defectTests(r);
  final criteria = specCriteria(docs);
  final byId = {for (final c in criteria) c.sectionId: c};
  final index = _itemIndex(docs);
  final facet = _facetLists();
  final findings = <Map<String, Object?>>[];

  for (final c in criteria) {
    if (_testsOf(tests, c.sectionId, c.path).isEmpty) {
      findings.add({
        'code': 'criterionWithoutTest',
        'document': c.document,
        'sectionId': c.sectionId,
        'path': c.path,
        'message': '${c.kind} ${c.sectionId} of ${c.itemId} has no mapped test',
      });
    }
  }
  for (final t in tests) {
    if (t.sections.isEmpty) {
      findings.add({
        'code': 'testWithoutSection',
        'test': t.test,
        'message':
            '${t.test} is mapped to no section: every test tests a '
            'criterion, an item or a document place',
      });
    }
    for (final s in t.sections) {
      if (!_itemIdPattern.hasMatch(s)) continue;
      final at = index[s];
      if (at == null) {
        findings.add({
          'code': 'mappedIdMissing',
          'test': t.test,
          'sectionId': s,
          'message': '${t.test} names $s, which no document holds',
        });
        continue;
      }
      if (byId.containsKey(s)) continue;
      final list = at.$2.replaceFirst(RegExp(r'-\d+$'), '').split('/').last;
      if (facet[list] == false) {
        findings.add({
          'code': 'itemKindWithoutFacet',
          'test': t.test,
          'sectionId': s,
          'document': at.$1,
          'path': at.$2,
          'message':
              '${t.test} is derived from $s, an item of $list, a kind that '
              'carries no examples-and-criteria facet',
        });
      }
    }
  }
  final version = release?.release.version;
  for (final i in release?.changeItems ?? const <SpecChangeItem>[]) {
    if (i.category != 'fDefect') continue;
    final cl = _clarificationsOf(i, version, criteria);
    final mapped = [
      for (final id in cl) ..._testsOf(tests, id, byId[id]?.path),
    ];
    if (mapped.isEmpty) {
      findings.add({
        'code': 'clarificationWithoutRegressionTest',
        'item': i.id,
        'clarifications': cl.toList()..sort(),
        'message': cl.isEmpty
            ? 'the category F item ${i.id} has no clarification yet'
            : 'no regression test is mapped to the clarifications of the '
                  'category F item ${i.id}: ${(cl.toList()..sort()).join(', ')}',
      });
    }
  }

  final json = <String, Object?>{
    'criteria': criteria.length,
    'clarifications': [
      for (final c in criteria)
        if (c.isClarification) c.sectionId,
    ],
    'tests': tests.length,
    'findings': findings,
    'f4': _f4Report(release),
  };
  _writeDefectOutputs(r, json, 'Derivation Check', findings);
  if (r.flag('json')) {
    o.writeln(jsonEncode(json));
  } else {
    for (final f in findings) {
      o.writeln('FINDING  ${f['code']}: ${f['message']}');
    }
    for (final x in (json['f4'] as List).cast<Map>()) {
      o.writeln(
        'F4       ${x['item']}: ${(x['covered'] as List).length} area(s) '
        'covered, ${(x['uncovered'] as List).length} not',
      );
    }
    o.writeln(
      'derivation-check: ${criteria.length} criteria and examples, '
      '${tests.length} test(s), ${findings.length} finding(s)',
    );
  }
  return findings.isEmpty ? 0 : 1;
}

/// `:spec-suite-check` options.
ArgParser specSuiteCheckParser() => ArgParser()
  ..addOption(
    'release',
    help: 'The release folder: its documents/ and *.prm.tomspecs.yaml.',
    valueHelp: 'folder',
  )
  ..addMultiOption(
    'files',
    help: 'Instead of --release: the documents.',
    valueHelp: 'file',
  )
  ..addOption(
    'backlinks',
    help: 'The back-link index (:codespecs-validate --backlinks).',
    valueHelp: 'file',
  )
  ..addOption(
    'tests-map',
    help: 'Also: the Phase 5 test mapping (tests: [{test, sections}]).',
    valueHelp: 'file',
  )
  ..addMultiOption(
    'suite',
    help:
        "A testkit baseline (baseline_*.csv), a dart test JSON run "
        "(dart test --reporter json > run.json), or a project folder: its "
        'newest testlog/baseline_*.csv, else doc/. Repeatable.',
    valueHelp: 'baseline',
  )
  ..addOption('result', help: 'Write the result as JSON.', valueHelp: 'file')
  ..addFlag('json', help: 'Print the result as JSON.', negatable: false)
  ..addFlag(
    'help',
    abbr: 'h',
    help: 'Show usage information.',
    negatable: false,
  );

const _suiteUsage =
    'spec-suite-check (--release <folder> | --files <file>…) '
    '--backlinks <file> --suite <testkit baseline>…';

/// `:spec-suite-check`: every test mapped to a clarification is still in the
/// suite and runs (R1, gate GR).
///
/// Exit codes: `0` clean; `1` findings; `2` a usage error or a refusal.
Future<int> runSpecSuiteCheck(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) => _runRelease(
  _suiteUsage,
  'Check that every test mapped to a clarification is still in the suite '
  'and passes in its latest run (testkit baselines).',
  specSuiteCheckParser(),
  arguments,
  out,
  err,
  _suiteCheck,
);

/// The baseline file [suite] names: the file, or a project folder's newest
/// `testlog/baseline_*.csv`, else `doc/`'s.
String _baselineOf(String suite) {
  if (File(suite).existsSync()) return suite;
  if (!Directory(suite).existsSync()) {
    throw _UsageError('no such file or folder: $suite');
  }
  for (final sub in ['testlog', 'doc']) {
    final d = Directory(p.join(suite, sub));
    if (!d.existsSync()) continue;
    final files =
        d
            .listSync()
            .whereType<File>()
            .where((f) => RegExp(r'baseline_.*\.csv$').hasMatch(f.path))
            .map((f) => f.path)
            .toList()
          ..sort();
    if (files.isNotEmpty) return files.last;
  }
  throw _UsageError('$suite holds no testkit baseline (testlog/, doc/)');
}

/// The CSV fields of [line] (quotes honoured).
List<String> _csvFields(String line) {
  final out = <String>[];
  final b = StringBuffer();
  var quoted = false;
  for (var i = 0; i < line.length; i++) {
    final c = line[i];
    if (quoted) {
      if (c == '"' && i + 1 < line.length && line[i + 1] == '"') {
        b.write('"');
        i++;
      } else if (c == '"') {
        quoted = false;
      } else {
        b.write(c);
      }
    } else if (c == '"') {
      quoted = true;
    } else if (c == ',') {
      out.add('$b');
      b.clear();
    } else {
      b.write(c);
    }
  }
  out.add('$b');
  return out;
}

/// The latest result of every test of the suites: name → `OK`, `X` or `--`.
///
/// A testkit baseline (`baseline_*.csv`) knows a test by its id, its
/// description, its groups and description joined by a space, and — since
/// testkit moves a leading `<ID>: ` of the test's name into the `ID` column —
/// by `<ID>: <description>`, alone and after its groups: the name the test
/// was written with. A `dart test --reporter json` run (a `*.json` file)
/// knows it by its full name and by its name below its groups
/// ([_readDartTestJson]).
Map<String, String> _readSuite(List<String> suites) {
  final out = <String, String>{};
  for (final s in suites) {
    final file = _baselineOf(s);
    if (file.endsWith('.json')) {
      out.addAll(_readDartTestJson(file));
      continue;
    }
    final lines = File(file).readAsLinesSync();
    for (final line in lines.skip(1)) {
      if (line.trim().isEmpty) continue;
      final f = _csvFields(line);
      if (f.length < 4) continue;
      final result = f.last.split('/').first.trim();
      final id = f[0].trim(), groups = f[1].trim(), description = f[2].trim();
      final names = {
        if (id.isNotEmpty) ...[
          id,
          '$id: $description',
          '$groups $id: $description'.trim(),
        ],
        description,
        '$groups $description'.trim(),
      };
      for (final n in names) {
        out[n] = result;
      }
    }
  }
  return out;
}

/// The results of a `dart test --reporter json` run at [file] (one JSON
/// event per line): every visible test by its full name and by its name below
/// its innermost group, `OK` when it passed, `X` when it failed or errored,
/// `--` when it was skipped. A package without a testkit baseline is checked
/// on such a run.
Map<String, String> _readDartTestJson(String file) {
  final groups = <int, String>{};
  final tests = <int, ({String name, String leaf})>{};
  final out = <String, String>{};
  for (final line in File(file).readAsLinesSync()) {
    if (line.trim().isEmpty) continue;
    final Object? event;
    try {
      event = jsonDecode(line);
    } on FormatException catch (x) {
      throw _UsageError('$file is no dart test JSON run: ${x.message}');
    }
    if (event is! Map) continue;
    switch (event['type']) {
      case 'group':
        final g = event['group'];
        if (g is Map && g['id'] is int) {
          groups[g['id'] as int] = '${g['name'] ?? ''}';
        }
      case 'testStart':
        final t = event['test'];
        if (t is! Map || t['id'] is! int) break;
        final name = '${t['name'] ?? ''}';
        final ids = [
          for (final g in (t['groupIDs'] as List?) ?? const []) g as int,
        ];
        final group = ids.isEmpty ? '' : groups[ids.last] ?? '';
        final leaf = group.isNotEmpty && name.startsWith('$group ')
            ? name.substring(group.length + 1)
            : name;
        tests[t['id'] as int] = (name: name, leaf: leaf);
      case 'testDone':
        if (event['hidden'] == true) break;
        final t = tests[event['testID']];
        if (t == null) break;
        final result = event['skipped'] == true
            ? '--'
            : event['result'] == 'success'
            ? 'OK'
            : 'X';
        out[t.name] = result;
        out[t.leaf] = result;
    }
  }
  return out;
}

/// The names a mapped test is looked up by in the suite: the test as
/// mapped, and a back-link's declaration name.
List<String> _suiteNames(String test) => [
  test,
  if (test.contains('#')) test.substring(test.indexOf('#') + 1),
];

int _suiteCheck(ArgResults r, StringSink o) {
  final (docs, release) = _defectDocuments(r);
  final tests = _defectTests(r);
  final suites = r.multiOption('suite');
  if (suites.isEmpty) {
    throw const _UsageError('give --suite, a testkit baseline');
  }
  final suite = _readSuite(suites);
  final criteria = specCriteria(docs);
  final clarifications = [
    for (final c in criteria)
      if (c.isClarification) c,
  ];
  final index = _itemIndex(docs);
  final removedByItems = {
    for (final i in release?.changeItems ?? const <SpecChangeItem>[])
      ...?i.defect?.clarifications,
  };
  final findings = <Map<String, Object?>>[];
  final checked = <String>{};
  for (final c in clarifications) {
    final mapped = _testsOf(tests, c.sectionId, c.path);
    if (mapped.isEmpty) {
      findings.add({
        'code': 'clarificationWithoutTest',
        'sectionId': c.sectionId,
        'origin': c.origin,
        'message':
            'the clarification ${c.sectionId} (${c.origin}) has no '
            'mapped test',
      });
    }
    for (final t in mapped) {
      if (!checked.add('${c.sectionId} $t')) continue;
      final result = _suiteNames(t).map((n) => suite[n]).nonNulls.firstOrNull;
      if (result == null) {
        findings.add({
          'code': 'clarificationTestMissing',
          'sectionId': c.sectionId,
          'test': t,
          'message':
              '$t, mapped to the clarification ${c.sectionId}, is '
              'not in the suite',
        });
      } else if (result != 'OK') {
        findings.add({
          'code': 'clarificationTestFailing',
          'sectionId': c.sectionId,
          'test': t,
          'result': result,
          'message':
              '$t, mapped to the clarification ${c.sectionId}, '
              '${result == '--' ? 'did not run' : 'fails'} in the latest run',
        });
      }
    }
  }
  // Tests mapped to a clarification that is gone: taken with it when a
  // change item of the release names it, else a finding.
  final excused = <String>[];
  for (final t in tests) {
    for (final s in t.sections) {
      if (!_itemIdPattern.hasMatch(s) || index.containsKey(s)) continue;
      if (!kCriterionLists.keys.any(
        (l) => s.startsWith(l.substring(0, l.length - 3)),
      )) {
        continue;
      }
      if (removedByItems.contains(s)) {
        excused.add('$s ${t.test}');
        continue;
      }
      findings.add({
        'code': 'clarificationTestMissing',
        'sectionId': s,
        'test': t.test,
        'message':
            '${t.test} is mapped to $s, which is gone, and no change '
            'item of the release says it was removed',
      });
    }
  }
  final json = <String, Object?>{
    'clarifications': [for (final c in clarifications) c.sectionId],
    'suiteTests': suite.length,
    'excused': excused,
    'findings': findings,
    'f4': _f4Report(release),
  };
  _writeDefectOutputs(r, json, 'Suite Check', findings);
  if (r.flag('json')) {
    o.writeln(jsonEncode(json));
  } else {
    for (final f in findings) {
      o.writeln('FINDING  ${f['code']}: ${f['message']}');
    }
    for (final e in excused) {
      o.writeln('REMOVED  $e (its change item says so)');
    }
    o.writeln(
      'suite-check: ${clarifications.length} clarification(s), '
      '${findings.length} finding(s)',
    );
  }
  return findings.isEmpty ? 0 : 1;
}

// -- :spec-regression ---------------------------------------------------------

/// `:spec-regression` options.
ArgParser specRegressionParser() => ArgParser()
  ..addOption(
    'baseline',
    help:
        "The base release's frozen baseline: a release folder (its "
        'quality/baseline/), a folder of baselines, or one testkit baseline '
        '(baseline_*.csv) or dart test JSON run. Left out for an initial '
        'development: every test of the run must pass.',
    valueHelp: 'folder|file',
  )
  ..addMultiOption(
    'run',
    help:
        "Today's run: a testkit baseline (baseline_*.csv), a dart test JSON "
        'run (dart test --reporter json > run.json), or a project folder (its '
        'newest testlog/baseline_*.csv). Repeatable, one per package.',
    valueHelp: 'file|folder',
  )
  ..addOption(
    'inverted',
    help:
        'The planned inversions (inverted: [{test, archived, changeItems}]). '
        'Default: quality/inverted.yaml of --release, when it exists.',
    valueHelp: 'file',
  )
  ..addOption(
    'release',
    help: 'The release folder (its quality/inverted.yaml).',
    valueHelp: 'folder',
  )
  ..addFlag(
    'final',
    help:
        'A test still marked expected to fail is a finding (R1, gate GR, '
        'GS-REG-1).',
    negatable: false,
  )
  ..addOption(
    'freeze',
    help:
        "Write the run as the release's frozen baseline into "
        "<folder>/quality/baseline/ when there is no finding.",
    valueHelp: 'release folder',
  )
  ..addOption('out', help: 'Write a Markdown report.', valueHelp: 'file.md')
  ..addOption('result', help: 'Write the result as JSON.', valueHelp: 'file')
  ..addFlag('json', help: 'Print the result as JSON.', negatable: false)
  ..addFlag(
    'help',
    abbr: 'h',
    help: 'Show usage information.',
    negatable: false,
  );

const _regressionUsage =
    'spec-regression [--baseline <frozen baseline>] --run <suite>… '
    '[--inverted <file>] [--freeze <release folder>]';

/// `:spec-regression`: today's run against the base release's frozen
/// baseline. A regression is a test that passed in the baseline and fails,
/// did not run or is gone now; a test the change set made false is a planned
/// inversion (`quality/inverted.yaml`), a test the baseline does not know a
/// new test. `--freeze` leaves the run as the release's own frozen baseline.
///
/// Exit codes: `0` no finding; `1` findings; `2` a usage error.
Future<int> runSpecRegression(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) => _runRelease(
  _regressionUsage,
  "Compare today's test run with the base release's frozen baseline: "
  'regressions (pass to fail), planned inversions, new tests, fixed and '
  "still failing tests; freeze the run as the release's baseline.",
  specRegressionParser(),
  arguments,
  out,
  err,
  _regression,
);

/// The folder of a release's frozen baseline, relative to the release folder.
const kFrozenBaselineFolder = 'quality/baseline';

/// The files of the frozen baseline [path] names: a release folder's
/// `quality/baseline/`, the baselines and JSON runs directly in a folder, or
/// one file.
List<String> _frozenBaselineFiles(String path) {
  if (File(path).existsSync()) return [path];
  if (!Directory(path).existsSync()) {
    throw _UsageError('no such file or folder: $path');
  }
  final frozen = Directory(p.join(path, kFrozenBaselineFolder));
  final dir = frozen.existsSync() ? frozen : Directory(path);
  final files =
      dir
          .listSync()
          .whereType<File>()
          .map((f) => f.path)
          .where((f) => f.endsWith('.csv') || f.endsWith('.json'))
          .toList()
        ..sort();
  if (files.isEmpty) {
    throw _UsageError(
      '$path holds no frozen baseline ($kFrozenBaselineFolder/ or *.csv, '
      '*.json)',
    );
  }
  return files;
}

/// `(PASS)`, `(FAIL)` or `(FAIL <change-id>, …)` at the end of a test name:
/// testkit's expectation suffix.
final _expectationSuffix = RegExp(
  r'\s*\((?:PASS|FAIL(?:\s+([^()\s,]+(?:\s*,\s*[^()\s,]+)*))?)\)\s*$',
);

/// One test of a run: its result and the change ids an expected-to-fail
/// marker names.
typedef _RunTest = ({String result, List<String> expectedFail});

/// Every test of [files] by one name — `<groups> <name>`, the expectation
/// suffix taken off: a testkit baseline's groups and `<ID>: <description>`,
/// a dart test JSON run's full name, so both forms name a test alike.
Map<String, _RunTest> _readRun(List<String> files) {
  final out = <String, _RunTest>{};
  void add(String name, String result) {
    final m = _expectationSuffix.firstMatch(name);
    final key = (m == null ? name : name.substring(0, m.start)).trim();
    final ids = m?.group(1);
    out[key] = (
      result: result,
      expectedFail: ids == null
          ? const <String>[]
          : [for (final id in ids.split(',')) id.trim()],
    );
  }

  for (final file in files) {
    if (file.endsWith('.json')) {
      final groups = <int, String>{};
      final names = <int, String>{};
      for (final line in File(file).readAsLinesSync()) {
        if (line.trim().isEmpty) continue;
        final Object? event;
        try {
          event = jsonDecode(line);
        } on FormatException catch (x) {
          throw _UsageError('$file is no dart test JSON run: ${x.message}');
        }
        if (event is! Map) continue;
        switch (event['type']) {
          case 'group':
            final g = event['group'];
            if (g is Map && g['id'] is int) {
              groups[g['id'] as int] = '${g['name'] ?? ''}';
            }
          case 'testStart':
            final t = event['test'];
            if (t is Map && t['id'] is int) {
              names[t['id'] as int] = '${t['name'] ?? ''}';
            }
          case 'testDone':
            if (event['hidden'] == true) break;
            final name = names[event['testID']];
            if (name == null) break;
            add(
              name,
              event['skipped'] == true
                  ? '--'
                  : event['result'] == 'success'
                  ? 'OK'
                  : 'X',
            );
        }
      }
      continue;
    }
    final lines = File(file).readAsLinesSync();
    for (final line in lines.skip(1)) {
      if (line.trim().isEmpty) continue;
      final f = _csvFields(line);
      if (f.length < 4) continue;
      final id = f[0].trim(), groups = f[1].trim(), description = f[2].trim();
      final name = id.isEmpty ? description : '$id: $description';
      add('$groups $name'.trim(), f.last.split('/').first.trim());
    }
  }
  return out;
}

/// The name of [tests] that [name] means: itself, or the one name ending in
/// ` <name>` (a name given without its groups).
String? _runKey(Map<String, Object?> tests, String name) {
  if (tests.containsKey(name)) return name;
  final hits = [
    for (final k in tests.keys)
      if (k.endsWith(' $name')) k,
  ];
  return hits.length == 1 ? hits.single : null;
}

/// One planned inversion: the baseline's test, the inverted test that
/// replaces it, the change items that made it false.
typedef _Inversion = ({String test, String? archived, List<String> items});

List<_Inversion> _readInversions(String path) {
  final Object? doc;
  try {
    doc = _plain(loadYaml(_readFile(path)));
  } on YamlException catch (x) {
    throw _UsageError('$path does not read: ${x.message}');
  }
  if (doc is! Map || doc['inverted'] is! List) {
    throw _UsageError('$path has no inverted list');
  }
  return [
    for (final e in doc['inverted'] as List)
      if (e is Map && e['test'] is String)
        (
          test: e['test'] as String,
          archived: e['archived'] is String ? e['archived'] as String : null,
          items: [for (final i in (e['changeItems'] as List?) ?? []) '$i'],
        )
      else
        throw _UsageError(
          '$path: an inversion has no test (inverted: [{test, archived, '
          'changeItems}])',
        ),
  ];
}

int _regression(ArgResults r, StringSink o) {
  final runs = r.multiOption('run');
  if (runs.isEmpty) throw const _UsageError('give --run, today\'s test run');
  final runFiles = [
    for (final s in runs) s.endsWith('.json') ? s : _baselineOf(s),
  ];
  final run = _readRun(runFiles);
  final baselinePath = r.option('baseline');
  final baselineFiles = baselinePath == null
      ? const <String>[]
      : _frozenBaselineFiles(baselinePath);
  final baseline = _readRun(baselineFiles);
  final release = r.option('release');
  var invertedPath = r.option('inverted');
  if (invertedPath == null && release != null) {
    final d = p.join(release, 'quality', 'inverted.yaml');
    if (File(d).existsSync()) invertedPath = d;
  }
  final inversions = invertedPath == null
      ? const <_Inversion>[]
      : _readInversions(invertedPath);
  final isFinal = r.flag('final');

  final findings = <Map<String, Object?>>[];
  final categories = <String, List<Map<String, Object?>>>{
    'regression': [],
    'plannedInversion': [],
    'expectedToFail': [],
    'newTest': [],
    'fixed': [],
    'stillFailing': [],
    'unchanged': [],
  };
  void finding(String code, String test, String message, [Object? more]) =>
      findings.add({
        'code': code,
        'test': test,
        'message': message,
        'changeItems': ?more,
      });

  // The inversions: the baseline's test may be gone or failing, the inverted
  // test must run and pass; neither is a new test or a regression.
  final covered = <String>{}, replacements = <String>{};
  for (final inv in inversions) {
    final base = _runKey(baseline, inv.test) ?? inv.test;
    covered.add(base);
    final entry = <String, Object?>{
      'test': base,
      'archived': inv.archived,
      'changeItems': inv.items,
    };
    categories['plannedInversion']!.add(entry);
    if (inv.items.isEmpty) {
      finding(
        'inversionWithoutChangeItem',
        base,
        'the inversion of $base names no change item',
      );
    }
    if (inv.archived == null) continue;
    final key = _runKey(run, inv.archived!);
    if (key == null) {
      finding(
        'inversionMissing',
        inv.archived!,
        'the inverted test ${inv.archived} of $base is not in the run',
      );
      continue;
    }
    replacements.add(key);
    if (run[key]!.result != 'OK') {
      finding(
        'inversionFailing',
        key,
        'the inverted test $key of $base '
            '${run[key]!.result == '--' ? 'did not run' : 'fails'}',
      );
    }
  }

  final names = {...baseline.keys, ...run.keys}.toList()..sort();
  for (final name in names) {
    if (covered.contains(name) || replacements.contains(name)) continue;
    final was = baseline[name]?.result;
    final now = run[name];
    final entry = <String, Object?>{
      'test': name,
      'baseline': was ?? 'absent',
      'run': now?.result ?? 'absent',
    };
    if (now != null && now.expectedFail.isNotEmpty) {
      entry['changeItems'] = now.expectedFail;
      categories['expectedToFail']!.add(entry);
      if (now.result == 'OK') {
        finding(
          'expectedToFailPasses',
          name,
          '$name is marked expected to fail by '
              '${now.expectedFail.join(', ')} and passes: invert it, or the '
              'marker is wrong',
          now.expectedFail,
        );
      } else if (isFinal) {
        finding(
          'expectedToFailLeft',
          name,
          '$name is still marked expected to fail by '
              '${now.expectedFail.join(', ')}: invert and archive it',
          now.expectedFail,
        );
      }
      continue;
    }
    if (was == null) {
      categories['newTest']!.add(entry);
      if (now!.result != 'OK') {
        finding(
          'newTestFailing',
          name,
          '$name, a test the baseline does not know, '
              '${now.result == '--' ? 'did not run' : 'fails'}',
        );
      }
      continue;
    }
    if (was == 'OK') {
      if (now?.result == 'OK') {
        categories['unchanged']!.add(entry);
        continue;
      }
      categories['regression']!.add(entry);
      finding(
        'regression',
        name,
        now == null
            ? '$name passed in the baseline and is gone, and no planned '
                  'inversion names it'
            : now.result == '--'
            ? '$name passed in the baseline and did not run'
            : '$name passed in the baseline and fails',
      );
      continue;
    }
    // Failing or skipped in the baseline.
    if (now?.result == 'OK') {
      categories['fixed']!.add(entry);
    } else {
      categories['stillFailing']!.add(entry);
    }
  }

  String? frozen;
  final freeze = r.option('freeze');
  if (freeze != null && findings.isEmpty) {
    if (!Directory(freeze).existsSync()) {
      throw _UsageError('no such folder: $freeze');
    }
    final dir = Directory(p.join(freeze, kFrozenBaselineFolder))
      ..createSync(recursive: true);
    for (final f in dir.listSync().whereType<File>()) {
      if (f.path.endsWith('.csv') || f.path.endsWith('.json')) f.deleteSync();
    }
    final used = <String>{};
    for (var i = 0; i < runs.length; i++) {
      final source = runFiles[i];
      final ext = p.extension(source);
      var name = File(runs[i]).existsSync()
          ? p.basename(source)
          : '${p.basename(p.normalize(runs[i]))}$ext';
      if (!used.add(name)) name = '${i + 1}_$name';
      used.add(name);
      File(source).copySync(p.join(dir.path, name));
    }
    frozen = dir.path;
  }

  final json = <String, Object?>{
    'baseline': baselineFiles,
    'run': runFiles,
    'inverted': invertedPath,
    'counts': {
      for (final MapEntry(:key, :value) in categories.entries)
        key: value.length,
    },
    'categories': {
      for (final MapEntry(:key, :value) in categories.entries)
        if (key != 'unchanged') key: value,
    },
    'findings': findings,
    'frozen': frozen,
  };
  _writeDefectOutputs(r, json, 'Regression', findings);
  if (r.flag('json')) {
    o.writeln(jsonEncode(json));
  } else {
    for (final f in findings) {
      o.writeln('FINDING  ${f['code']}: ${f['message']}');
    }
    final c = json['counts'] as Map;
    o.writeln(
      'regression: ${baselineFiles.isEmpty ? 'no baseline (an initial '
                'development: every test must pass)' : '${baseline.length} '
                'baseline test(s)'}, ${run.length} run test(s); '
      '${c['regression']} regression(s), ${c['plannedInversion']} planned '
      'inversion(s), ${c['expectedToFail']} expected to fail, '
      '${c['newTest']} new, ${c['fixed']} fixed, ${c['stillFailing']} still '
      'failing; ${findings.length} finding(s)',
    );
    if (freeze != null) {
      o.writeln(
        frozen == null ? 'not frozen: the run has findings' : 'frozen: $frozen',
      );
    }
  }
  return findings.isEmpty ? 0 : 1;
}

// -- :spec-red-green ----------------------------------------------------------

/// The default test command of the testkit runner.
const kRedGreenTestkitCommand =
    'testkit :test --no-update --test-args="{tests}"';

/// `:spec-red-green` options.
ArgParser specRedGreenParser() => ArgParser()
  ..addFlag(
    'force',
    help:
        'Overwrite a rendition that holds answers, comments or replies its '
        'YAML lacks (they are lost); without it such a write is refused '
        '(renditionHoldsReview): import them first with :spec-import-answers.',
    negatable: false,
  )
  ..addOption(
    'release',
    help: 'The release folder: its *.prm.tomspecs.yaml and documents/.',
    valueHelp: 'folder',
  )
  ..addOption('item', help: 'The change item: CHI-ITEM-<n>.', valueHelp: 'id')
  ..addOption(
    'repo',
    help: 'The clone of the code the tests run in.',
    valueHelp: 'dir',
  )
  ..addOption(
    'base-ref',
    help: "The base's tag (an emergency: the production tag).",
    valueHelp: 'tag',
  )
  ..addOption(
    'release-ref',
    help: 'The release side; the clone itself when it is HEAD.',
    defaultsTo: 'HEAD',
    valueHelp: 'ref',
  )
  ..addOption(
    'worktrees',
    help:
        'Where the base worktree is added; default the folder that holds '
        'the clone.',
    valueHelp: 'dir',
  )
  ..addOption(
    'package',
    help: 'The folder inside the clone the tests run in.',
    defaultsTo: '.',
    valueHelp: 'path',
  )
  ..addOption(
    'repeat',
    help: 'Runs per side; results that differ are unstable.',
    defaultsTo: '3',
    valueHelp: 'n',
  )
  ..addOption(
    'runner',
    help: 'testkit (default) or command (--test-command).',
    allowed: ['testkit', 'command'],
    defaultsTo: 'testkit',
  )
  ..addOption(
    'test-command',
    help: 'With --runner command: the command, {tests} and {dir} replaced.',
    valueHelp: 'template',
  )
  ..addMultiOption(
    'tests',
    help:
        'The tests to run, named directly (an emergency before its '
        'clarification exists); default the item\'s regression tests.',
    valueHelp: 'test',
  )
  ..addOption(
    'backlinks',
    help:
        "The back-link index: the files of the tests mapped to the item's "
        'clarifications.',
    valueHelp: 'file',
  )
  ..addOption(
    'tests-map',
    help:
        "The Phase 5 test mapping: the tests mapped to the item's "
        'clarifications.',
    valueHelp: 'file',
  )
  ..addOption(
    'expected-revision',
    help:
        "The release document's revision as last read; refused when it "
        'moved since.',
    valueHelp: 'rev',
  )
  ..addOption(
    'stage-folder',
    help: 'Keep a copy of the written release document here.',
    valueHelp: 'dir',
  )
  ..addFlag(
    'dry-run',
    help: 'Show the commands; run nothing, write nothing.',
    negatable: false,
  )
  ..addFlag('json', help: 'Print the result as JSON.', negatable: false)
  ..addFlag(
    'help',
    abbr: 'h',
    help: 'Show usage information.',
    negatable: false,
  );

const _redGreenUsage =
    'spec-red-green --release <folder> --item <id> --repo <dir> '
    '--base-ref <tag>';

/// `:spec-red-green`: an item's regression tests on the base and on the
/// release, the evidence recorded (`tom_specs_release_cycles.md`
/// §RCY-DEF-RED).
///
/// Exit codes: `0` red-green (or a dry run); `1` another verdict; `2` a
/// usage error or a refusal.
Future<int> runSpecRedGreen(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) => _runRelease(
  _redGreenUsage,
  "Run a defect item's regression tests on the base (a worktree beside the "
  'clone) and on the release, each side several times: red on the base and '
  'green on the release is the evidence, written to the release folder and '
  'named in the release document.',
  specRedGreenParser(),
  arguments,
  out,
  err,
  _redGreen,
);

/// One run of one side.
class _Run {
  _Run(this.n, this.command, this.result, this.exitCode, this.inTest);
  final int n;
  final String command;

  /// `pass`, `fail` or `compileError`.
  final String result;
  final int exitCode;

  /// With `compileError`: whether the error is in a test file.
  final bool inTest;

  Map<String, Object?> toJson() => {
    'run': n,
    'command': command,
    'result': result,
    'exitCode': exitCode,
    if (result == 'compileError') 'compileErrorInTest': inTest,
  };
}

/// [n] runs of [command] in [dir].
List<_Run> _runSide(String dir, String command, int n, List<String> tests) => [
  for (var i = 1; i <= n; i++)
    () {
      final r = Process.runSync(
        'sh',
        ['-c', command],
        workingDirectory: dir,
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      final text = '${r.stdout}\n${r.stderr}';
      if (r.exitCode == 0) return _Run(i, command, 'pass', 0, false);
      final compile = RegExp(r'(Compilation failed|Failed to load|: Error: )')
          .hasMatch(text);
      if (!compile) return _Run(i, command, 'fail', r.exitCode, false);
      final inTest = RegExp(r'^\s*(\S+\.dart):\d+:\d+: Error', multiLine: true)
          .allMatches(text)
          .any((m) {
            final f = m.group(1)!;
            return tests.any(
              (t) =>
                  f.endsWith(t) ||
                  t.endsWith(f) ||
                  p.basename(f) == p.basename(t),
            );
          });
      return _Run(i, command, 'compileError', r.exitCode, inTest);
    }(),
];

int _redGreen(ArgResults r, StringSink o) {
  final folder = _required(r, 'release');
  final item = _required(r, 'item');
  final repo = _required(r, 'repo');
  final baseRef = _required(r, 'base-ref');
  final releaseRef = r.option('release-ref')!;
  final dryRun = r.flag('dry-run');
  final repeat = int.tryParse(r.option('repeat')!);
  if (repeat == null || repeat < 1) {
    throw _UsageError(
      '--repeat takes a number from 1, not "${r.option('repeat')}"',
    );
  }
  if (!kChangeItemIdPattern.hasMatch(item)) {
    throw _UsageError('--item $item is no CHI-ITEM-<n>');
  }
  final template = r.option('runner') == 'command'
      ? (r.option('test-command') ??
            (throw const _UsageError('--runner command needs --test-command')))
      : (r.option('test-command') == null
            ? kRedGreenTestkitCommand
            : throw const _UsageError(
                '--test-command goes with --runner command',
              ));

  final (release, prmName, docs) = _readReleaseFolder(folder);
  final prmPath = p.join(folder, prmName);
  final prmText = File(prmPath).readAsStringSync();
  final expected = r.option('expected-revision');
  if (expected != null && specDocumentRevision(prmText) != expected) {
    throw _Refused({
      'refused': {
        'code': 'revisionConflict',
        'file': prmPath,
        'expected': expected,
        'actual': specDocumentRevision(prmText),
      },
    }, '$prmPath moved since it was read');
  }
  final changeItem = release.changeItems.where((i) => i.id == item).firstOrNull;
  if (changeItem == null) {
    throw _Refused({
      'refused': {'code': 'unknownItem', 'item': item},
    }, '$prmName holds no change item $item');
  }

  // The tests: named, else the item's regression tests, else the tests
  // mapped to its clarifications.
  var tests = r.multiOption('tests');
  var testsFrom = 'tests';
  if (tests.isEmpty && (changeItem.defect?.regressionTests ?? []).isNotEmpty) {
    tests = changeItem.defect!.regressionTests;
    testsFrom = 'regressionTests';
  }
  if (tests.isEmpty) {
    final criteria = specCriteria(docs);
    final byId = {for (final c in criteria) c.sectionId: c};
    final cl = _clarificationsOf(changeItem, release.release.version, criteria);
    final mappings = _defectTests(r, required: false);
    final names = {
      for (final id in cl) ..._testsOf(mappings, id, byId[id]?.path),
    };
    // A back-link names a declaration; the test that runs is its file.
    tests = {
      for (final n in names)
        n.contains('#') ? n.substring(n.indexOf('/') + 1, n.indexOf('#')) : n,
    }.toList()..sort();
    testsFrom = 'clarifications';
  }
  if (tests.isEmpty) {
    throw _Refused(
      {
        'refused': {'code': 'noTests', 'item': item},
      },
      '$item has no regression test: name them with --tests, or map tests '
      'to its clarifications',
    );
  }

  // The two sides.
  final top = _git(repo, ['rev-parse', '--show-toplevel'])?.trim();
  if (top == null) {
    throw _Refused({
      'refused': {'code': 'notInGit', 'folder': repo},
    }, '$repo is in no git repository');
  }
  String? commitOf(String ref) =>
      _git(top, ['rev-parse', '--verify', '--quiet', '$ref^{commit}'])?.trim();
  final baseCommit = commitOf(baseRef);
  final releaseCommit = commitOf(releaseRef);
  for (final (ref, c) in [(baseRef, baseCommit), (releaseRef, releaseCommit)]) {
    if (c == null || c.isEmpty) {
      throw _Refused({
        'refused': {'code': 'refMissing', 'ref': ref},
      }, 'no commit $ref in $top');
    }
  }
  final head = commitOf('HEAD');
  final worktrees = r.option('worktrees') ?? p.dirname(top);
  final package = r.option('package')!;
  String command(String dir) =>
      template.replaceAll('{tests}', tests.join(' ')).replaceAll('{dir}', dir);
  String dateOf(String commit) =>
      (_git(top, ['log', '-1', '--format=%cI', commit]) ?? '').trim();

  final added = <String>[];
  String sideDir(String ref, String commit) {
    if (commit == head) return top;
    final dir = p.join(
      worktrees,
      '${p.basename(top)}-redgreen-${item.toLowerCase()}-${commit.substring(0, 8)}',
    );
    if (!dryRun) {
      if (Directory(dir).existsSync()) {
        Process.runSync('git', [
          'worktree',
          'remove',
          '--force',
          dir,
        ], workingDirectory: top);
      }
      final w = Process.runSync('git', [
        'worktree',
        'add',
        '--detach',
        dir,
        commit,
      ], workingDirectory: top);
      if (w.exitCode != 0) {
        throw _Refused({
          'refused': {'code': 'worktreeFailed', 'ref': ref, 'dir': dir},
        }, 'git worktree add $dir $ref failed: ${w.stderr}');
      }
      added.add(dir);
    }
    return dir;
  }

  final sides = <String, Map<String, Object?>>{};
  final runs = <String, List<_Run>>{};
  try {
    for (final (side, ref, commit) in [
      ('base', baseRef, baseCommit!),
      ('release', releaseRef, releaseCommit!),
    ]) {
      final root = sideDir(ref, commit);
      final dir = p.normalize(p.join(root, package));
      final cmd = command(dir);
      sides[side] = {
        'ref': ref,
        'commit': commit,
        'date': dateOf(commit),
        'worktree': root == top ? null : root,
        'command': cmd,
      };
      if (!dryRun) runs[side] = _runSide(dir, cmd, repeat, tests);
    }
  } finally {
    for (final d in added) {
      Process.runSync('git', [
        'worktree',
        'remove',
        '--force',
        d,
      ], workingDirectory: top);
    }
  }

  if (dryRun) {
    final json = {
      'item': item,
      'tests': tests,
      'testsFrom': testsFrom,
      'sides': sides,
      'dryRun': true,
    };
    if (r.flag('json')) {
      o.writeln(jsonEncode(json));
    } else {
      for (final MapEntry(:key, :value) in sides.entries) {
        o.writeln(
          '${key.toUpperCase().padRight(8)} ${value['ref']} '
          '(${value['commit']}): ${value['command']}',
        );
      }
      o.writeln('red-green: dry run, nothing run');
    }
    return 0;
  }

  // The verdict.
  String? stable(List<_Run> rs) =>
      rs.map((x) => x.result).toSet().length == 1 ? rs.first.result : null;
  final base = stable(runs['base']!);
  final rel = stable(runs['release']!);
  final String verdict;
  var needsConfirmation = false;
  var reason = '';
  if (base == null || rel == null) {
    verdict = 'unstable';
    reason =
        'the results differ between the runs of the '
        '${base == null ? 'base' : 'release'}: no evidence';
  } else if (rel != 'pass') {
    verdict = 'stillRed';
    reason =
        'the tests ${rel == 'compileError' ? 'do not compile' : 'fail'} '
        'on the release';
  } else if (base == 'pass') {
    verdict = 'notReproduced';
    reason =
        'the base passes: the defect is not reproduced; the item cannot '
        'pass its gate until the test is corrected (root cause F2 on the '
        'clarification)';
  } else if (base == 'compileError') {
    final inTest = runs['base']!.every((x) => x.inTest);
    if (inTest) {
      verdict = 'redByCompileFailure';
      needsConfirmation = true;
      reason =
          'the tests do not compile on the base (the fix adds what they '
          'call): red once the gate\'s reviewer confirms it';
    } else {
      verdict = 'unstable';
      reason = 'the base does not compile outside its tests: no evidence';
    }
  } else {
    verdict = 'red-green';
    reason = 'fails on the base, passes on the release';
  }

  // The evidence, and the release document naming it.
  final record = 'evidence/$item/red_green.yaml';
  final evidence = <String, Object?>{
    'item': item,
    'verdict': verdict,
    'needsReviewerConfirmation': needsConfirmation,
    'reason': reason,
    'tests': tests,
    'runner': r.option('runner'),
    'repeat': repeat,
    'recorded': DateTime.now().toUtc().toIso8601String(),
    'sides': {
      for (final MapEntry(:key, :value) in sides.entries)
        key: {
          ...value,
          'result': key == 'base' ? base : rel,
          'runs': [for (final x in runs[key]!) x.toJson()],
        },
    },
  };
  final evidenceFile = p.join(folder, record);
  _writeFile(evidenceFile, writeEmbeddedYaml(evidence));
  final md = StringBuffer()
    ..writeln('# Red-Green Evidence: $item')
    ..writeln()
    ..writeln(
      'Verdict: **$verdict**${needsConfirmation ? ' (needs the reviewer\'s confirmation)' : ''}. $reason.',
    )
    ..writeln()
    ..writeln('Tests: ${tests.map((t) => '`$t`').join(', ')}')
    ..writeln()
    ..writeln('| Side | Ref | Commit | Date | Run | Result | Command |')
    ..writeln('| --- | --- | --- | --- | --- | --- | --- |');
  for (final MapEntry(:key, :value) in sides.entries) {
    for (final x in runs[key]!) {
      md.writeln(
        '| $key | ${value['ref']} | ${'${value['commit']}'.substring(0, 12)} | '
        '${value['date']} | ${x.n} | ${x.result} | `${x.command.replaceAll('|', r'\|')}` |',
      );
    }
  }
  _writeFile(
    evidenceFile.replaceFirst(RegExp(r'\.yaml$'), '.md'),
    md.toString(),
  );

  final written = [
    evidenceFile,
    evidenceFile.replaceFirst(RegExp(r'\.yaml$'), '.md'),
  ];
  if (verdict != 'unstable') {
    final contents = _decodeText(prmPath, prmText);
    final prm = SpecDocument()..loadJson(contents.document.toJson());
    final tree = _tree(_prmRoot);
    final changeSet = tree.root.childByMember('changeSet')!;
    final defectNode = changeSet.elementNode!.childByMember('defectDetail')!;
    final evNode = defectNode.childByMember('evidence')!;
    final list = '${changeItem.path}/${defectNode.segment}/${evNode.segment}';
    for (final e in prm.listItems(list).reversed.toList()) {
      if (prm.formField('$e/content', 'path') == record) prm.removeListItem(e);
    }
    for (final (side, result) in [
      ('base', base == 'pass' ? 'pass' : 'fail'),
      ('release', 'pass'),
    ]) {
      final e = prm.addListItem(list);
      prm
        ..setFormField('$e/content', 'side', side)
        ..setFormField('$e/content', 'commit', '${sides[side]!['commit']}')
        ..setFormField(
          '$e/content',
          'date',
          '${sides[side]!['date']}'.split('T').first,
        )
        ..setFormField('$e/content', 'result', result)
        ..setFormField('$e/content', 'path', record);
    }
    written.addAll(
      _writePrm(prmPath, prmText, contents, prm, r.option('stage-folder')),
    );
  }

  final json = {...evidence, 'record': record, 'written': written};
  if (r.flag('json')) {
    o.writeln(jsonEncode(json));
  } else {
    for (final MapEntry(:key, :value) in sides.entries) {
      o.writeln(
        '${key.toUpperCase().padRight(8)} ${value['ref']}: '
        '${[for (final x in runs[key]!) x.result].join(', ')}',
      );
    }
    o
      ..writeln('VERDICT  $verdict: $reason')
      ..writeln(
        'red-green: evidence $record'
        '${verdict == 'unstable' ? ' (not named in the release document: no evidence)' : ', named in $prmName'}',
      );
  }
  return verdict == 'red-green' ? 0 : 1;
}

// ---------------------------------------------------------------------------
// :spec-root-migrate
// ---------------------------------------------------------------------------

/// The marker lines around the layout table `:spec-root-migrate` writes into
/// the spec root's README; a second run replaces what stands between them.
const String kSpecRootLayoutStart = '<!-- spec-root-migrate:layout -->';

/// The closing marker of [kSpecRootLayoutStart].
const String kSpecRootLayoutEnd = '<!-- /spec-root-migrate:layout -->';

/// Called once the moves are staged and the new files written, before the
/// after-checks, with the new release folder. Tests provoke a failed check
/// there. Null in normal runs.
typedef SpecRootMigrateHook = void Function(String releaseFolder);

/// `:spec-root-migrate` `--spec-root <folder> --version <version>`
/// `--product <id> [--refs <folder>…] [--providers <file>] [--commit]`
/// `[--dry-run] [--json]`.
ArgParser specRootMigrateParser() => ArgParser()
  ..addOption(
    'spec-root',
    help:
        "The spec root in today's layout: documents/, the phase folders, "
        'gates/, quality/, checks/ and README.md.',
    valueHelp: 'folder',
  )
  ..addOption(
    'version',
    help:
        "The initial development's version, <major>.0.0 (1.0.0 by "
        'convention): the folder releases/<version>/.',
    valueHelp: 'version',
  )
  ..addOption(
    'product',
    help: 'The product the release document names.',
    valueHelp: 'id',
  )
  ..addMultiOption(
    'refs',
    help:
        'A folder whose files may name the moved paths: their Markdown links '
        'and plain path mentions are rewritten (revision.md files are left '
        "alone); repeatable. The spec root's own files that stay, README.md "
        'among them, are always rewritten.',
    valueHelp: 'folder',
    splitCommas: false,
  )
  ..addOption(
    'providers',
    help:
        'A YAML list of {id, name, kind, quest, repository, specRoot}: the '
        'providers the release document lists, numbered PRV-PROV-<n> (an id '
        'of that form kept). None without it.',
    valueHelp: 'file',
  )
  ..addFlag(
    'commit',
    help:
        'Commit the two steps: the moves, the release document and the '
        'rewritten references first, then the links out of the moved '
        'folders. Without it the first step is staged and the second left '
        'in the working tree.',
    negatable: false,
  )
  ..addFlag(
    'dry-run',
    help:
        'Run the before-checks and list the moves, the release document, '
        'the rewritten references and the relinked links; move and write '
        'nothing.',
    negatable: false,
  )
  ..addFlag('json', help: 'Print the result as JSON.', negatable: false)
  ..addFlag(
    'progress',
    help:
        'Write progress lines to stderr while it runs, one per step: '
        '`PROGRESS {"stage", "done", "total", "message"}` (stages before, '
        'prm, references, move, write, after, check, commit, relink, done).',
    negatable: false,
  )
  ..addFlag(
    'help',
    abbr: 'h',
    help: 'Show usage information.',
    negatable: false,
  );

/// The progress lines of `--progress`, on stderr: `PROGRESS <json>` with the
/// stage, how far it is (`done` of `total`) and what it does.
class _MigrateProgress {
  _MigrateProgress(this._sink);

  final StringSink? _sink;

  void call(String stage, {int done = 0, int total = 0, String message = ''}) {
    _sink?.writeln(
      'PROGRESS ${jsonEncode({'stage': stage, 'done': done, 'total': total, if (message.isNotEmpty) 'message': message})}',
    );
  }

  /// Every [every]th step of a long loop, and its last.
  void step(
    String stage,
    int done,
    int total, {
    int every = 100,
    String message = '',
  }) {
    if (done == total || done % every == 0) {
      call(stage, done: done, total: total, message: message);
    }
  }
}

const _rootMigrateUsage =
    'spec-root-migrate --spec-root <folder> --version <version> '
    '--product <id> [--refs <folder>…] [--providers <file>] [--commit]';

/// The folders of a spec root in today's layout that move, in this order:
/// `documents/`, every phase folder, `gates/`, `quality/` and `checks/`.
List<String> _rootMigrateEntries(String root) {
  final phases = [
    for (final d in Directory(root).listSync().whereType<Directory>())
      if (RegExp(r'^phase\d').hasMatch(p.basename(d.path))) p.basename(d.path),
  ]..sort();
  return [
    for (final e in ['documents', ...phases, 'gates', 'quality', 'checks'])
      if (Directory(p.join(root, e)).existsSync()) e,
  ];
}

ProcessResult _gitAt(String dir, List<String> args) =>
    Process.runSync('git', args, workingDirectory: dir);

/// `:spec-root-migrate`: a spec root in today's layout moved, once, into
/// `releases/<version>/` with its release document.
Future<int> runSpecRootMigrate(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
  SpecRootMigrateHook? onMoved,
}) async {
  final o = out ?? stdout;
  final e = err ?? stderr;
  final parser = specRootMigrateParser();
  ArgResults? r;
  try {
    try {
      r = parser.parse(arguments);
      _takeForce(parser, r);
    } on FormatException catch (x) {
      throw _UsageError(x.message);
    }
    if (r.flag('help')) {
      o
        ..writeln('Usage: tomspecs :$_rootMigrateUsage [options]')
        ..writeln()
        ..writeln(
          "Move a spec root in today's layout into releases/<version>/ (git "
          'mv, history follows), write its release document (PRM), rewrite '
          'the references to the moved paths, and check that nothing but '
          'the paths changed; then, as a second step, relink the moved '
          "files' links out of the moved folders. Stages the first step and "
          'leaves the second in the working tree; --commit commits both.',
        )
        ..writeln()
        ..writeln(parser.usage);
      return 0;
    }
    if (r.rest.isNotEmpty) {
      throw _UsageError('unexpected argument: ${r.rest.first}');
    }
    return await _rootMigrate(
      r,
      o,
      onMoved,
      _MigrateProgress(r.flag('progress') ? e : null),
    );
  } on _UsageError catch (x) {
    e
      ..writeln('error: ${x.message}')
      ..writeln('Usage: tomspecs :$_rootMigrateUsage [options]')
      ..writeln(parser.usage);
    return 2;
  } on _Refused catch (x) {
    if (r?.flag('json') ?? false) o.writeln(jsonEncode(x.json));
    e.writeln('refused: ${x.message}');
    return 2;
  }
}

/// A reference [_rootMigrate] rewrites: the file, its line, the text before
/// and after, and whether it is a Markdown `link` or a plain `mention`.
typedef _RootRef = ({int line, String from, String to, String kind});

Future<int> _rootMigrate(
  ArgResults r,
  StringSink o,
  SpecRootMigrateHook? onMoved,
  _MigrateProgress progress,
) async {
  final rootArg = _required(r, 'spec-root');
  final version = _required(r, 'version');
  final product = _required(r, 'product');
  final dryRun = r.flag('dry-run');
  final commit = r.flag('commit') && !dryRun;
  if (!Directory(rootArg).existsSync()) {
    throw _UsageError('no such folder: $rootArg');
  }
  final root = Directory(rootArg).resolveSymbolicLinksSync();
  final refs = <String>[];
  for (final f in r.multiOption('refs')) {
    if (!Directory(f).existsSync()) throw _UsageError('no such folder: $f');
    refs.add(Directory(f).resolveSymbolicLinksSync());
  }
  final providers = _rootMigrateProviders(r.option('providers'));

  // ---- Refusals ----------------------------------------------------------
  if (!Directory(p.join(root, 'documents')).existsSync()) {
    throw _Refused({
      'refused': {'code': 'noDocuments', 'specRoot': rootArg},
    }, '$rootArg holds no documents/; it is no spec root in today\'s layout');
  }
  if (FileSystemEntity.typeSync(p.join(root, 'releases')) !=
      FileSystemEntityType.notFound) {
    throw _Refused({
      'refused': {'code': 'releasesExist', 'specRoot': rootArg},
    }, '$rootArg has releases/ already; it is migrated once');
  }
  final initial = RegExp(r'^([1-9]\d*)\.0\.0$');
  if (!initial.hasMatch(version)) {
    throw _Refused(
      {
        'refused': {'code': 'versionNotInitial', 'version': version},
      },
      '$version is no initial development\'s version (<major>.0.0, 1.0.0 by '
      'convention)',
    );
  }
  final top = _gitAt(root, ['rev-parse', '--show-toplevel']);
  if (top.exitCode != 0) {
    throw _Refused({
      'refused': {'code': 'notInGit', 'specRoot': rootArg},
    }, '$rootArg is in no git repository; the moves are git mv');
  }
  final repo = (top.stdout as String).trim();
  final status = _gitAt(repo, [
    'status',
    '--porcelain',
    '--untracked-files=all',
  ]);
  final dirty = const LineSplitter()
      .convert(status.stdout as String)
      .where((l) => l.trim().isNotEmpty)
      .toList();
  if (dirty.isNotEmpty) {
    throw _Refused(
      {
        'refused': {'code': 'dirtyTree', 'repository': repo, 'changes': dirty},
      },
      'the working tree of $repo is not clean (${dirty.length} change(s)); '
      'commit or put them aside first',
    );
  }

  // ---- What moves --------------------------------------------------------
  final relRelease = p.posix.join('releases', version);
  final releaseDir = p.join(root, 'releases', version);
  final entries = <String>[];
  final skipped = <String>[];
  final oldBlobs = <String, String>{};
  for (final entry in _rootMigrateEntries(root)) {
    final ls = _gitAt(root, ['ls-files', '-s', '-z', '--', entry]);
    final records = (ls.stdout as String).split('\u0000')
      ..removeWhere((x) => x.isEmpty);
    if (records.isEmpty) {
      skipped.add(entry);
      continue;
    }
    entries.add(entry);
    for (final rec in records) {
      final tab = rec.indexOf('\t');
      oldBlobs[rec.substring(tab + 1)] = rec.substring(0, tab).split(' ')[1];
    }
  }
  final moves = [
    for (final e in entries) (from: e, to: p.posix.join(relRelease, e)),
  ];
  final fileMoves = [
    for (final f in oldBlobs.keys.toList()..sort())
      (from: f, to: p.posix.join(relRelease, f)),
  ];
  bool underOld(String abs) => entries.any(
    (e) => abs == p.join(root, e) || p.isWithin(p.join(root, e), abs),
  );

  // ---- Before ------------------------------------------------------------
  final docsBefore = p.join(root, 'documents');
  final before = await _rootMigrateFindings(docsBefore, progress, 'before');

  // ---- The release document ----------------------------------------------
  final docNames = [
    for (final f in Directory(docsBefore).listSync().whereType<File>())
      if (f.path.endsWith('.tomspecs.yaml')) f.path,
  ]..sort();
  progress('prm', message: 'the release document');
  final folder = createReleaseFolder(
    somSpecModel,
    product: product,
    version: version,
    kind: 'initial',
    date: DateTime.now().toIso8601String().substring(0, 10),
  );
  final prm = folder.prm;
  prm.setFormField(kPrmReleaseForm, 'path', 'initial');
  prm.setFormField(kPrmReleaseForm, 'status', 'inWork');
  final providerIds = _addRootMigrateProviders(prm, providers);
  final sources = <String, SpecDocument>{};
  for (final f in docNames) {
    final doc = _decode(f).document;
    sources[p.basename(f)] = SpecDocument()
      ..loadJson(doc.toJson())
      ..embeddedBinding = doc.embeddedBinding;
  }
  // The migration runs on copies: the moved documents stay byte for byte,
  // and the Blueprint's deprecated values are cleared by :spec-prm-migrate
  // in a change of their own.
  final migration = migrateReleaseFields(somSpecModel, sources, prm);
  final prmFiles = _render(folder, null);
  final prmPath = p.posix.join(relRelease, folder.prmName);

  // ---- References ----------------------------------------------------------
  final mappings = <MdRelinkMapping>[
    for (final m in [...moves, ...fileMoves])
      MdRelinkMapping.move(p.join(root, m.from), p.join(root, m.to)),
  ];
  // Every folder that moves, so a link to a step folder follows too.
  final dirs = <String>{};
  for (final f in fileMoves) {
    var d = p.posix.dirname(f.from);
    while (d != '.' && dirs.add(d)) {
      d = p.posix.dirname(d);
    }
  }
  for (final d in dirs) {
    if (entries.contains(d)) continue;
    mappings.add(MdRelinkMapping.move(p.join(root, d), p.join(releaseDir, d)));
  }
  final rewriteFiles = _rootRewriteFiles(root, refs, underOld);
  final readmePath = p.join(root, 'README.md');
  final rewritten = <String, String>{};
  final references = <String, List<_RootRef>>{};
  var scanned = 0;
  for (final path in rewriteFiles) {
    progress.step(
      'references',
      ++scanned,
      rewriteFiles.length,
      message: 'files read for references',
    );
    if (p.basename(path) == 'revision.md') continue;
    final text = _readText(path);
    if (text == null) continue;
    final found = <_RootRef>[];
    var next = text;
    if (path.endsWith('.md')) {
      final changes = <MdRelinked>[];
      next = relinkMarkdown(File(path), next, mappings, changes: changes).$1;
      found.addAll([
        for (final c in changes)
          (line: c.line, from: c.from, to: c.to, kind: 'link'),
      ]);
    }
    next = _rewriteRootMentions(
      next,
      p.dirname(path),
      root,
      entries,
      relRelease,
      found,
    );
    if (next != text) {
      rewritten[path] = next;
      references[path] = found;
    }
  }
  final readmeOld =
      rewritten[readmePath] ??
      (File(readmePath).existsSync()
          ? File(readmePath).readAsStringSync()
          : '# ${_titleCase(product)} specification\n');
  rewritten[readmePath] = _withLayoutTable(
    readmeOld,
    version,
    folder.prmName,
    entries,
  );

  // Links out of the moved folders: the moved files stay byte for byte in
  // the first step, so these no longer resolve after the move. The second
  // step writes them relative to the moved file, to the same target.
  final outward = <Map<String, Object?>>[];
  final relinked = <Map<String, Object?>>[];
  final relinkedText = <String, String>{};
  final relinkedTargets = <String, Set<String>>{};
  for (final f in fileMoves) {
    if (!f.from.endsWith('.md')) continue;
    final old = File(p.join(root, f.from));
    final targets = <String>{};
    for (final l in readMdLinks(old)) {
      final resolved = p.normalize(l.resolved);
      if (underOld(resolved)) continue;
      outward.add({'file': f.to, 'line': l.line, 'target': l.target});
      targets.add(resolved);
    }
    if (targets.isEmpty) continue;
    final changes = <MdRelinked>[];
    final text = relinkMarkdown(
      old,
      old.readAsStringSync(),
      [for (final t in targets) MdRelinkMapping.move(t, t)],
      changes: changes,
      movedTo: File(p.join(root, f.to)),
    ).$1;
    if (changes.isEmpty) continue;
    relinkedText[p.join(root, f.to)] = text;
    relinkedTargets[p.join(root, f.to)] = targets;
    relinked.addAll([
      for (final c in changes)
        {'file': f.to, 'line': c.line, 'from': c.from, 'to': c.to},
    ]);
  }

  // ---- Moving --------------------------------------------------------------
  final failures = <String>[];
  final commits = <Map<String, String>>[];
  Map<String, Object?>? after;
  if (!dryRun) {
    Directory(releaseDir).createSync(recursive: true);
    var movedFiles = 0;
    for (final (i, m) in moves.indexed) {
      progress(
        'move',
        done: movedFiles,
        total: fileMoves.length,
        message: 'moving ${m.from} (${i + 1} of ${moves.length})',
      );
      movedFiles += fileMoves
          .where((f) => p.posix.isWithin(m.from, f.from))
          .length;
      final mv = _gitAt(root, ['mv', '--', m.from, m.to]);
      if (mv.exitCode != 0) {
        failures.add(
          'git mv ${m.from} ${m.to}: ${(mv.stderr as String).trim()}',
        );
      }
    }
    progress(
      'move',
      done: movedFiles,
      total: fileMoves.length,
      message: 'moved',
    );
    var written = 0;
    final toWrite = prmFiles.length + rewritten.length;
    for (final MapEntry(key: rel, value: text) in prmFiles.entries) {
      progress.step(
        'write',
        ++written,
        toWrite,
        every: 25,
        message: 'files written',
      );
      File(p.join(releaseDir, rel))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(text, flush: true);
      _gitAt(root, ['add', '--', p.join(relRelease, rel)]);
    }
    for (final MapEntry(key: path, value: text) in rewritten.entries) {
      progress.step(
        'write',
        ++written,
        toWrite,
        every: 25,
        message: 'files written',
      );
      File(path).writeAsStringSync(text, flush: true);
      final at = _gitAt(p.dirname(path), ['rev-parse', '--show-toplevel']);
      if (at.exitCode == 0) _gitAt(p.dirname(path), ['add', '--', path]);
    }
    onMoved?.call(releaseDir);

    // ---- After -------------------------------------------------------------
    if (failures.isEmpty) {
      failures.addAll(_pureRenameFailures(root, relRelease, entries, oldBlobs));
      after = await _rootMigrateFindings(
        p.join(releaseDir, 'documents'),
        progress,
        'after',
      );
      if (jsonEncode(after['normalised']) != jsonEncode(before['normalised'])) {
        failures.add(
          'the findings of :spec-validate / :spec-sync-report differ from '
          'before the move',
        );
      }
      // Read again: a file written since the references were rewritten is
      // checked too.
      final again = _rootRewriteFiles(root, refs, underOld);
      var checked = 0;
      for (final path in again) {
        progress.step(
          'check',
          ++checked,
          again.length,
          message: 'files checked for old references',
        );
        if (p.basename(path) == 'revision.md') continue;
        for (final left in _oldReferencesIn(path, root, entries, underOld)) {
          failures.add('${p.relative(path, from: repo)}: $left');
        }
      }
    }

    // ---- First commit ------------------------------------------------------
    if (failures.isEmpty && commit) {
      progress('commit', message: 'the first commit');
      final paths = [
        for (final m in fileMoves) ...[
          p.join(root, m.from),
          p.join(root, m.to),
        ],
        for (final rel in prmFiles.keys) p.join(releaseDir, rel),
        ...rewritten.keys,
      ];
      failures.addAll(
        _commitByRepository(
          paths,
          'spec-root-migrate: move ${p.basename(p.dirname(root))}/'
          '${p.basename(root)} into $relRelease',
          commits,
        ),
      );
    }

    // ---- The second step: links out of the moved folders -----------------
    if (failures.isEmpty) {
      progress(
        'relink',
        total: relinkedText.length,
        message: 'links out of the moved folders',
      );
      for (final MapEntry(key: path, value: text) in relinkedText.entries) {
        File(path).writeAsStringSync(text, flush: true);
      }
      for (final MapEntry(key: path, value: targets)
          in relinkedTargets.entries) {
        final now = {
          for (final l in readMdLinks(File(path))) p.normalize(l.resolved),
        };
        for (final t in targets.difference(now)) {
          failures.add(
            '${p.relative(path, from: repo)}: a link to '
            '${p.relative(t, from: repo)} was not relinked',
          );
        }
      }
      if (failures.isEmpty && commit && relinkedText.isNotEmpty) {
        failures.addAll(
          _commitByRepository(
            relinkedText.keys.toList(),
            'spec-root-migrate: relink the links out of the moved folders',
            commits,
            add: true,
          ),
        );
      }
    }
  }

  progress('done', message: failures.isEmpty ? 'passed' : 'failed');
  String rel(String path) => p.relative(path, from: root);
  if (r.flag('json')) {
    o.writeln(
      jsonEncode({
        'specRoot': rootArg,
        'repository': repo,
        'version': version,
        'product': product,
        'dryRun': dryRun,
        'moves': [
          for (final m in moves) {'from': m.from, 'to': m.to},
        ],
        'files': [
          for (final m in fileMoves) {'from': m.from, 'to': m.to},
        ],
        'documentCount': docNames.length,
        'skipped': skipped,
        'prm': prmPath,
        'prmRendition': p.posix.join(
          relRelease,
          renditionFileName(folder.prmName),
        ),
        'providers': providerIds,
        'blueprintFields': migration.toJson(),
        'references': {
          for (final MapEntry(key: f, value: list) in references.entries)
            p.relative(f, from: root): [
              for (final x in list)
                {'line': x.line, 'kind': x.kind, 'from': x.from, 'to': x.to},
            ],
        },
        'readme': 'README.md',
        'ideas': p.posix.join(relRelease, 'ideas'),
        'outwardLinks': outward,
        'relinked': relinked,
        'commits': commits,
        'before': before['normalised'],
        'after': after?['normalised'],
        'passed': failures.isEmpty,
        'failures': failures,
      }),
    );
  } else {
    for (final m in moves) {
      final n = fileMoves.where((f) => p.posix.isWithin(m.from, f.from)).length;
      o.writeln('MOVE     ${m.from} -> ${m.to} ($n file(s))');
    }
    for (final s in skipped) {
      o.writeln('SKIPPED  $s (no tracked file)');
    }
    o.writeln(
      'PRM      $prmPath'
      '${providerIds.isEmpty ? '' : ', providers ${providerIds.join(', ')}'}'
      '${migration.moved.isEmpty ? '' : ', ${migration.moved.length} Blueprint value(s) taken over'}',
    );
    for (final MapEntry(key: f, value: list) in references.entries) {
      for (final x in list) {
        o.writeln(
          'REF      ${rel(f)}:${x.line} ${x.from} -> ${x.to} (${x.kind})',
        );
      }
    }
    o.writeln('README   README.md: layout table between its markers');
    o.writeln(
      'IDEAS    ${p.posix.join(relRelease, 'ideas')}/: the idea documents '
      'this specification starts from are moved here by hand, once',
    );
    for (final l in relinked) {
      o.writeln(
        'RELINK   ${l['file']}:${l['line']} ${l['from']} -> ${l['to']} (a '
        'link out of the moved folders; the second step)',
      );
    }
    for (final c in commits) {
      o.writeln('COMMIT   ${c['repository']} ${c['commit']} ${c['message']}');
    }
    if (migration.changedSources.isNotEmpty) {
      o.writeln(
        'BLUEPRINT ${migration.changedSources.join(', ')} still fill the '
        'release fields taken over; :spec-prm-migrate clears them',
      );
    }
    for (final f in failures) {
      o.writeln('FAILED   $f');
    }
    o.writeln(
      'root-migrate: ${moves.length} folder(s), ${fileMoves.length} file(s), '
      '${references.values.fold<int>(0, (a, l) => a + l.length)} '
      'reference(s) in ${references.length} file(s); '
      '${dryRun
          ? 'dry run, nothing moved'
          : failures.isEmpty && commit
          ? 'committed in $repo, after-checks passed'
          : failures.isEmpty
          ? 'staged in $repo, after-checks passed; commit the staged moves, '
                'then the ${relinkedText.length} relinked file(s) in a '
                'second commit'
          : 'an after-check FAILED in $repo; inspect or undo the staged moves'}',
    );
  }
  return failures.isEmpty ? 0 : 1;
}

/// Commits [paths] with `git commit --only` in each repository holding
/// them (after `git add` with [add]), one commit each, recorded in
/// [commits]; the failures, if any.
List<String> _commitByRepository(
  List<String> paths,
  String message,
  List<Map<String, String>> commits, {
  bool add = false,
}) {
  final byRepo = <String, List<String>>{};
  for (final path in paths) {
    var dir = p.dirname(path);
    while (!Directory(dir).existsSync()) {
      dir = p.dirname(dir);
    }
    final top = _gitAt(dir, ['rev-parse', '--show-toplevel']);
    if (top.exitCode != 0) continue;
    byRepo
        .putIfAbsent((top.stdout as String).trim(), () => [])
        .add(p.relative(path, from: (top.stdout as String).trim()));
  }
  final failures = <String>[];
  for (final MapEntry(key: repo, value: rels) in byRepo.entries) {
    if (add) _gitAt(repo, ['add', '--', ...rels]);
    final c = _gitAt(repo, [
      'commit',
      '-q',
      '--only',
      '-m',
      message,
      '--',
      ...rels,
    ]);
    if (c.exitCode != 0) {
      failures.add('git commit in $repo: ${(c.stderr as String).trim()}');
      continue;
    }
    final head = _gitAt(repo, ['rev-parse', '--short', 'HEAD']);
    commits.add({
      'repository': repo,
      'commit': (head.stdout as String).trim(),
      'message': message,
    });
  }
  return failures;
}

/// The files whose references [_rootMigrate] rewrites, sorted: the spec
/// root's own files that stay, and every file under [refs]; never a file
/// that moves, one below `releases/`, one in a `.git` folder, or one git
/// ignores ([_candidateFiles]).
List<String> _rootRewriteFiles(
  String root,
  List<String> refs,
  bool Function(String) underOld,
) {
  final releases = p.join(root, 'releases');
  final out = <String>{};
  for (final dir in [root, ...refs]) {
    for (final path in _candidateFiles(dir)) {
      if (underOld(path) ||
          p.isWithin(releases, path) ||
          path.split(p.separator).contains('.git')) {
        continue;
      }
      out.add(path);
    }
  }
  return out.toList()..sort();
}

/// The files under [dir] a reference rewrite reads: in a git repository the
/// files git lists there (`git ls-files --cached --others
/// --exclude-standard`: tracked and untracked, never an ignored one — a
/// `.dart_tool/`, a build output, a test log), a nested repository's by its
/// own listing; in no repository every file under [dir].
List<String> _candidateFiles(String dir) {
  final r = _gitAt(dir, [
    'ls-files',
    '-z',
    '--cached',
    '--others',
    '--exclude-standard',
  ]);
  if (r.exitCode != 0) {
    // Why: a folder in no repository has nothing git could ignore.
    return [
      for (final f in Directory(
        dir,
      ).listSync(recursive: true, followLinks: false).whereType<File>())
        f.path,
    ];
  }
  final out = <String>{};
  for (final rel in (r.stdout as String).split('\u0000')) {
    if (rel.isEmpty) continue;
    final path = p.normalize(p.join(dir, rel));
    final type = FileSystemEntity.typeSync(path, followLinks: false);
    if (type == FileSystemEntityType.file) {
      out.add(path);
    } else if (type == FileSystemEntityType.directory &&
        FileSystemEntity.typeSync(p.join(path, '.git')) !=
            FileSystemEntityType.notFound) {
      // A nested repository (or submodule): its own listing.
      out.addAll(_candidateFiles(path));
    }
    // Anything else is a link (never followed, as in the walk) or a tracked
    // file deleted from the working tree.
  }
  return out.toList();
}

/// The providers of `--providers`: a YAML list of maps.
List<Map<String, String>> _rootMigrateProviders(String? file) {
  if (file == null) return const [];
  if (!File(file).existsSync()) throw _UsageError('no such file: $file');
  final Object? yaml;
  try {
    yaml = loadYaml(File(file).readAsStringSync());
  } on YamlException catch (x) {
    throw _UsageError('$file does not read as YAML: ${x.message}');
  }
  if (yaml == null) return const [];
  if (yaml is! YamlList) throw _UsageError('$file is no YAML list');
  final out = <Map<String, String>>[];
  for (final item in yaml) {
    if (item is! YamlMap || item['id'] == null || item['kind'] == null) {
      throw _UsageError('every provider of $file has an id and a kind');
    }
    out.add({
      for (final MapEntry(:key, :value) in item.entries)
        if (value != null) '$key': '$value',
    });
  }
  return out;
}

/// Appends [providers] to [prm]'s provider list; answers their section ids.
///
/// The ids are `PRV-PROV-<n>`, numbered after the highest the list holds: the
/// pattern the dependency-change schema requires of a provider
/// (`spec.provider`, `^PRV-PROV-[1-9][0-9]*$`). An id of the `--providers`
/// file that already has that form is kept; any other (a quest's name) is
/// renumbered, and becomes the provider's headline when it has no `name`.
List<String> _addRootMigrateProviders(
  SpecDocument prm,
  List<Map<String, String>> providers,
) {
  final tree = _tree(_prmRoot);
  final list = tree.root.childByMember('providers')!;
  final listPath = '${tree.root.segment}/${list.segment}';
  final form = list.elementNode?.childByMember('content')?.segment ?? 'content';
  final numbered = RegExp(r'^PRV-PROV-([1-9][0-9]*)$');
  final taken = <String>{
    for (final item in prm.listItems(listPath)) ?prm.itemSectionId(item),
    for (final pr in providers)
      if (numbered.hasMatch(pr['id']!)) pr['id']!,
  };
  var next = 0;
  for (final t in taken) {
    final n = int.parse(numbered.firstMatch(t)?.group(1) ?? '0');
    if (n > next) next = n;
  }
  final ids = <String>[];
  for (final pr in providers) {
    final raw = pr['id']!;
    final id = numbered.hasMatch(raw) ? raw : 'PRV-PROV-${++next}';
    final item = prm.addListItem(listPath, sectionId: id);
    final name = pr['name'];
    final headline = name != null && name.isNotEmpty
        ? name
        : (id == raw ? null : raw);
    if (headline != null) prm.setHeadline(item, headline);
    for (final f in [
      'kind',
      'quest',
      'repository',
      'forkOrOrganisation',
      'specRoot',
      'flow',
    ]) {
      final v = pr[f];
      if (v != null && v.isNotEmpty) prm.setFormField('$item/$form', f, v);
    }
    ids.add(id);
  }
  return ids;
}

/// The findings of `:spec-validate` on every document of [docsDir] and of
/// `:spec-sync-report` over them: `report` as the commands print them,
/// `normalised` with the folder's path replaced, for comparing two places.
Future<Map<String, Object?>> _rootMigrateFindings(
  String docsDir,
  _MigrateProgress progress,
  String stage,
) async {
  final files = [
    for (final f in Directory(docsDir).listSync().whereType<File>())
      if (f.path.endsWith('.tomspecs.yaml')) f.path,
  ]..sort();
  Object? read(int code, StringBuffer out, StringBuffer err) {
    try {
      return jsonDecode('$out');
    } on FormatException {
      return {'exitCode': code, 'error': '$err'.trim()};
    }
  }

  final validate = <String, Object?>{};
  for (final (i, f) in files.indexed) {
    progress(
      stage,
      done: i,
      total: files.length + 1,
      message: 'validating ${p.basename(f)}',
    );
    final out = StringBuffer(), err = StringBuffer();
    Object? json;
    try {
      final code = await runValidateSpec([f, '--json'], out: out, err: err);
      json = read(code, out, err);
    } on Object catch (x) {
      json = {'error': '$x'};
    }
    validate[p.basename(f)] = json is Map
        ? {
            for (final k in ['passed', 'notRun', 'warnings', 'violations'])
              if (json.containsKey(k)) k: json[k],
            if (json.containsKey('exitCode')) ...json,
          }
        : json;
  }
  Object? sync;
  if (files.isNotEmpty) {
    progress(
      stage,
      done: files.length,
      total: files.length + 1,
      message: 'the document-set validation',
    );
    final out = StringBuffer(), err = StringBuffer();
    try {
      final code = await runSpecSyncReport(
        [...files, '--json'],
        out: out,
        err: err,
      );
      sync = read(code, out, err);
    } on Object catch (x) {
      sync = {'error': '$x'};
    }
  }
  final report = {'validate': validate, 'syncReport': sync};
  final normalised = jsonDecode(
    jsonEncode(report).replaceAll(docsDir, '<documents>'),
  );
  return {'report': report, 'normalised': normalised};
}

/// The text of [path], or null when it is no UTF-8 text.
String? _readText(String path) {
  try {
    final bytes = File(path).readAsBytesSync();
    if (bytes.length > 8 * 1024 * 1024 || bytes.contains(0)) return null;
    return utf8.decode(bytes);
  } on FormatException {
    return null;
  } on FileSystemException {
    return null;
  }
}

String _titleCase(String id) => id
    .split(RegExp('[_-]+'))
    .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
    .join(' ');

/// A plain mention of a moved folder: `<…/><spec root's name>/<entry>`, whole
/// path segments only.
RegExp _rootMentionPattern(String root, List<String> entries) {
  const lead = r'(?<![A-Za-z0-9_.~/-])(/?(?:[A-Za-z0-9_.~-]+/)*)';
  const end = r'(?![A-Za-z0-9_~-]|\.[A-Za-z0-9_~-])';
  final name = RegExp.escape(p.basename(root));
  final moved = entries.map(RegExp.escape).join('|');
  return RegExp('$lead$name/($moved)$end');
}

/// Whether the path a mention's leading segments [lead] name, with the spec
/// root's own name, is [root]: a relative lead (`./`, `../`) is resolved
/// from [dir], an absolute one compared as it is, any other is a suffix of
/// [root]'s path.
bool _mentionIsRoot(String lead, String dir, String root) {
  final name = p.basename(root);
  final segs = lead.split('/').where((s) => s.isNotEmpty).toList();
  if (lead.startsWith('/')) return p.normalize('$lead$name') == root;
  if (segs.isNotEmpty && (segs.first == '.' || segs.first == '..')) {
    return p.normalize(p.join(dir, lead, name)) == root;
  }
  final rootSegs = p.split(root);
  final want = [...segs, name];
  if (want.length > rootSegs.length) return false;
  final tail = rootSegs.sublist(rootSegs.length - want.length);
  for (var i = 0; i < want.length; i++) {
    if (tail[i] != want[i]) return false;
  }
  return true;
}

/// [text] with every plain mention of a moved folder pointed into
/// [relRelease]; each is added to [found].
String _rewriteRootMentions(
  String text,
  String dir,
  String root,
  List<String> entries,
  String relRelease,
  List<_RootRef> found,
) {
  if (entries.isEmpty) return text;
  final name = p.basename(root);
  return text.replaceAllMapped(_rootMentionPattern(root, entries), (m) {
    final lead = m.group(1)!;
    if (!_mentionIsRoot(lead, dir, root)) return m.group(0)!;
    final to = '$lead$name/$relRelease/${m.group(2)}';
    found.add((
      line: '\n'.allMatches(text.substring(0, m.start)).length + 1,
      from: m.group(0)!,
      to: to,
      kind: 'mention',
    ));
    return to;
  });
}

/// The references to an old path left in [path]: a Markdown link resolving
/// into a moved folder, a plain mention of one.
List<String> _oldReferencesIn(
  String path,
  String root,
  List<String> entries,
  bool Function(String) underOld,
) {
  final text = _readText(path);
  if (text == null) return const [];
  final out = <String>[];
  if (path.endsWith('.md')) {
    for (final l in readMdLinks(File(path))) {
      if (underOld(p.normalize(l.resolved))) {
        out.add('line ${l.line}: a link to ${l.target}');
      }
    }
  }
  for (final m in _rootMentionPattern(root, entries).allMatches(text)) {
    if (!_mentionIsRoot(m.group(1)!, p.dirname(path), root)) continue;
    final line = '\n'.allMatches(text.substring(0, m.start)).length + 1;
    out.add('line $line: the path ${m.group(0)}');
  }
  return out;
}

/// The check that the moves are pure renames: `git diff --cached -M100%`
/// shows each moved file as a rename with nothing else, each file's blob is
/// the one it had, and no moved file has an unstaged change.
List<String> _pureRenameFailures(
  String root,
  String relRelease,
  List<String> entries,
  Map<String, String> oldBlobs,
) {
  final failures = <String>[];
  final newPaths = [for (final e in entries) p.posix.join(relRelease, e)];
  final diff = _gitAt(root, [
    'diff',
    '--cached',
    '-M100%',
    '--name-status',
    '-z',
    '--relative',
    '--',
    ...entries,
    ...newPaths,
  ]);
  final parts = (diff.stdout as String).split('\u0000');
  var renames = 0;
  for (var i = 0; i < parts.length && parts[i].isNotEmpty;) {
    final st = parts[i];
    if (st.startsWith('R') || st.startsWith('C')) {
      if (st != 'R100') {
        failures.add(
          '${parts[i + 1]} -> ${parts[i + 2]} is $st, not a pure rename',
        );
      } else {
        renames++;
      }
      i += 3;
    } else {
      failures.add('${parts[i + 1]}: $st, not a rename');
      i += 2;
    }
  }
  if (renames != oldBlobs.length && failures.isEmpty) {
    failures.add('${oldBlobs.length} file(s) moved, $renames rename(s) staged');
  }
  final ls = _gitAt(root, ['ls-files', '-s', '-z', '--', ...newPaths]);
  final now = <String, String>{};
  for (final rec in (ls.stdout as String).split('\u0000')) {
    if (rec.isEmpty) continue;
    final tab = rec.indexOf('\t');
    now[rec.substring(tab + 1)] = rec.substring(0, tab).split(' ')[1];
  }
  for (final MapEntry(key: old, value: blob) in oldBlobs.entries) {
    final moved = p.posix.join(relRelease, old);
    if (now[moved] == null) {
      failures.add('$old is not staged at $moved');
    } else if (now[moved] != blob) {
      failures.add('$moved differs from $old');
    }
  }
  final unstaged = _gitAt(root, [
    'diff',
    '--name-only',
    '--relative',
    '--',
    ...newPaths,
  ]);
  for (final f in const LineSplitter().convert(unstaged.stdout as String)) {
    if (f.trim().isNotEmpty) failures.add('$f is changed in the working tree');
  }
  return failures;
}

/// [text] with the layout table naming `releases/` between its markers:
/// replaced where the markers stand, else put before the first `##`
/// heading, else at the end.
String _withLayoutTable(
  String text,
  String version,
  String prmName,
  List<String> entries,
) {
  final rel = 'releases/$version';
  final moved = [for (final e in entries) '`$e/`'].join(', ');
  final block = [
    kSpecRootLayoutStart,
    '',
    '## Release layout',
    '',
    'Every release of the product has a folder of its own under `releases/`, '
        'named by its version; the release document (`PRM`) in each says '
        'what the release is and where it stands.',
    '',
    '| Path | Content |',
    '| --- | --- |',
    '| [`releases/`](releases/) | One folder per release, named by its version |',
    '| [`$rel/`]($rel/) | The initial development: its release document [`$prmName`]($rel/$prmName) and $moved |',
    '| [`$rel/ideas/`]($rel/ideas/) | The idea documents the specification starts from; a major release adds its own |',
    '| `README.md` | This file; it stays at the product folder |',
    '',
    kSpecRootLayoutEnd,
  ].join('\n');
  final start = text.indexOf(kSpecRootLayoutStart);
  final end = text.indexOf(kSpecRootLayoutEnd);
  if (start >= 0 && end > start) {
    return text.replaceRange(start, end + kSpecRootLayoutEnd.length, block);
  }
  final heading = RegExp(r'^## ', multiLine: true).firstMatch(text);
  if (heading != null) {
    return text.replaceRange(heading.start, heading.start, '$block\n\n');
  }
  return '${text.trimRight()}\n\n$block\n';
}

// ---------------------------------------------------------------------------
// :spec-dep-check
// ---------------------------------------------------------------------------

/// `:spec-dep-check` options.
ArgParser specDepCheckParser() => ArgParser()
  ..addOption(
    'prm',
    help: "The release's document PRM (*.prm.tomspecs.yaml).",
    valueHelp: 'file',
  )
  ..addOption(
    'quests-root',
    help:
        "The folder holding the quests' todo files (_ai/quests): every "
        "quest folder's *.todo.yaml, archived and deleted siblings included.",
    valueHelp: 'dir',
  )
  ..addOption(
    'blueprint',
    help:
        "The release's Solution Blueprint: the features and stages an entry "
        'is needed by.',
    valueHelp: 'file',
  )
  ..addOption(
    'integration',
    help:
        'The integration specification (IIS): the interface sections a '
        'body is compared with (depBodyDrift) and the interfaces naming a '
        'provider (depMissing). Without it both checks are left out.',
    valueHelp: 'file',
  )
  ..addMultiOption(
    'prm-set',
    help:
        "Another open PRM of the product: a todo named by entries of two "
        'releases is accepted when both name the same interface. Repeatable.',
    valueHelp: 'file',
  )
  ..addOption(
    'since',
    help:
        'A commit: entries absent from the PRM there (git show) are being '
        'written by the running step and not reported unfiled.',
    valueHelp: 'commit',
  )
  ..addOption(
    'gate',
    help:
        'The gate the check runs before (G3.2, G6.2, GS, GR, ...): the '
        'dependencies taken items need agreed or available by then.',
    valueHelp: 'id',
  )
  ..addFlag(
    'json',
    help: 'Print {outcome, findings} as JSON.',
    negatable: false,
  )
  ..addFlag(
    'help',
    abbr: 'h',
    help: 'Show usage information.',
    negatable: false,
  );

const _depCheckUsage =
    'spec-dep-check --prm <file> --quests-root <dir> [--blueprint <file>] '
    '[--integration <file>] [--prm-set <file>…] [--since <commit>] '
    '[--gate <id>] [--json]';

/// `:spec-dep-check`: the release document's dependency changes and change
/// set against the todo files, read-only (`tom_specs_release_cycles.md`, the
/// dependency changes). Exit 0 clean, 1 findings, 2 a usage error or a
/// refusal.
Future<int> runSpecDepCheck(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) => _runRelease(
  _depCheckUsage,
  "Check that a release's dependency changes and change items agree with "
  'the todo files: filed, in the same state, with bodies that match the '
  'interface, and ready by the gate.',
  specDepCheckParser(),
  arguments,
  out,
  err,
  _depCheck,
);

/// The document of [file], read and checked for its model stamp.
SpecDocument _depCheckDocument(String file) {
  if (!File(file).existsSync()) throw _UsageError('no such file: $file');
  return _decodeToRead(file, File(file).readAsStringSync());
}

/// The release of the documents [files] (the PRM first).
SpecRelease _depCheckRelease(List<String> files, String label) {
  final docs = <String, SpecDocument>{
    for (final f in files) p.basename(f): _depCheckDocument(f),
  };
  final SpecDocumentSet set;
  try {
    set = SpecDocumentSet.fromFragments(somSpecModel, docs);
  } on SpecDocumentSetError catch (x) {
    throw _Refused({
      'refused': {'code': 'setRefused', 'file': label},
    }, '$label does not form a document set: ${x.message}');
  }
  final release = SpecRelease.read(set);
  if (release == null) {
    throw _Refused({
      'refused': {'code': 'prmInvalid', 'file': label},
    }, '$label holds no release document (PRM)');
  }
  return release;
}

/// The text of [file] at [commit] (`git show`, never a checkout), or null.
String? _depCheckAt(String file, String commit) {
  final dir = p.dirname(p.absolute(file));
  final top = _git(dir, ['rev-parse', '--show-toplevel'])?.trim();
  if (top == null || top.isEmpty) return null;
  final rel = p.relative(p.absolute(file), from: top);
  return _git(top, ['show', '$commit:$rel']);
}

/// The integration specification at each commit an interface extract of
/// [todos] was taken at (`git show`), for the side of a body drift; empty
/// without [integration].
Map<String, SpecDocument> _depCheckIntegrationAt(
  String? integration,
  List<SpecDepTodo> todos,
) {
  final at = <String, SpecDocument>{};
  if (integration == null) return at;
  for (final t in todos) {
    final body = t.body;
    if (body == null || t.bodyType != kDepFragmentMediaType) continue;
    final m = RegExp(
      r'^  commit: "?([^"\n]+)"?$',
      multiLine: true,
    ).firstMatch(body);
    final commit = m?.group(1);
    if (commit == null || commit == 'null' || at.containsKey(commit)) {
      continue;
    }
    final text = _depCheckAt(integration, commit.replaceAll('-dirty', ''));
    if (text == null) continue;
    try {
      at[commit] = _decodeToRead('$integration@$commit', text);
    } on _Refused {
      continue;
    }
  }
  return at;
}

int _depCheck(ArgResults r, StringSink o) {
  final prm = r.option('prm');
  final questsRoot = r.option('quests-root');
  if (prm == null) throw const _UsageError('--prm is required');
  if (questsRoot == null) throw const _UsageError('--quests-root is required');
  if (!Directory(questsRoot).existsSync()) {
    throw _UsageError('no such folder: $questsRoot');
  }
  final blueprint = r.option('blueprint');
  final integration = r.option('integration');
  final release = _depCheckRelease([prm, ?blueprint, ?integration], prm);
  final others = [
    for (final f in r.multiOption('prm-set'))
      _depCheckRelease([f, ?blueprint], f),
  ];

  // Entries the PRM holds now but did not hold at --since.
  final excused = <String>{};
  final since = r.option('since');
  if (since != null) {
    final then = _depCheckAt(prm, since);
    final ids = <String>{};
    if (then != null) {
      final docs = {p.basename(prm): _decodeToRead('$prm@$since', then)};
      final old = SpecRelease.read(
        SpecDocumentSet.fromFragments(somSpecModel, docs),
      );
      ids.addAll([for (final d in old?.dependencyChanges ?? const []) d.id]);
    }
    excused.addAll([
      for (final d in release.dependencyChanges)
        if (!ids.contains(d.id)) d.id,
    ]);
  }

  final todos = readDepCheckTodos(DepCheckTodoSource(questsRoot));

  final at = _depCheckIntegrationAt(integration, todos.todos);

  final result = checkDependencies(
    release,
    todos: todos.todos,
    unreadable: todos.unreadable,
    otherReleases: others,
    excusedEntries: excused,
    gate: r.option('gate'),
    prmFile: p.basename(prm),
    integrationAt: at,
  );
  if (r.flag('json')) {
    o.writeln(const JsonEncoder.withIndent('  ').convert(result.toJson()));
  } else {
    o.writeln(
      'spec-dep-check: ${release.label}, ${todos.todos.length} todos read, '
      '${result.findings.length} finding(s)',
    );
    for (final f in result.findings) {
      o.writeln('  $f');
    }
  }
  return result.findings.isEmpty ? 0 : 1;
}

// ---------------------------------------------------------------------------
// :spec-dep-update
// ---------------------------------------------------------------------------

/// `:spec-dep-update` options.
ArgParser specDepUpdateParser() => ArgParser()
  ..addFlag(
    'force',
    help:
        'Overwrite a rendition that holds answers, comments or replies its '
        'YAML lacks (they are lost); without it such a write is refused '
        '(renditionHoldsReview): import them first with :spec-import-answers.',
    negatable: false,
  )
  ..addOption(
    'prm',
    help:
        "The release's document PRM (*.prm.tomspecs.yaml), the document of "
        'record the planning state is written into.',
    valueHelp: 'file',
  )
  ..addOption(
    'quests-root',
    help:
        "The folder holding the quests' todo files (_ai/quests): every "
        "quest folder's *.todo.yaml, archived and deleted siblings included.",
    valueHelp: 'dir',
  )
  ..addOption(
    'owner-quest',
    help: "The owning product's quest: every todo is created there.",
    valueHelp: 'quest',
  )
  ..addOption(
    'blueprint',
    help:
        "The release's Solution Blueprint: the features and stages an entry "
        'is needed by, and the features a stage includes.',
    valueHelp: 'file',
  )
  ..addOption(
    'integration',
    help:
        'The integration specification (IIS): the interface extract each '
        'filed todo carries as its body, and the sections a body is '
        'compared with. Without it nothing is filed with a body and the '
        'drift is not checked.',
    valueHelp: 'file',
  )
  ..addMultiOption(
    'prm-set',
    help:
        'Another open PRM of the product: a todo named by entries of two '
        'releases is accepted when both name the same interface. Repeatable.',
    valueHelp: 'file',
  )
  ..addMultiOption(
    'document',
    help:
        "Another document of the release's set, for the interface extracts: "
        'an entry an interface references that the integration specification '
        'does not hold is taken from it, in a fragment of its own. '
        'Repeatable; every *.tomspecs.yaml beside --integration and '
        '--blueprint are read without it.',
    valueHelp: 'file',
  )
  ..addMultiOption(
    'provider-prm',
    help:
        "A TomSpecs provider's release document, read for the status of the "
        'release that took a candidate. Repeatable; a provider whose product '
        'folder (its specRoot) is below --root is found without it.',
    valueHelp: 'file',
  )
  ..addOption(
    'root',
    help:
        'The Tom root a provider\'s product folder and the PRM\'s source '
        'path are relative to. Default: the folder holding the _ai folder of '
        '--quests-root.',
    valueHelp: 'dir',
  )
  ..addOption(
    'prm-source',
    help:
        'The PRM as a filed todo\'s source names it '
        '(tomspecs:<prm-source>#DEP-<n>). Default: --prm relative to --root.',
    valueHelp: 'path',
  )
  ..addMultiOption(
    'phase-date',
    help:
        'The date of one of our phases, phase<n>=YYYY-MM-DD: a filed todo\'s '
        'due is taken from its entry\'s byContract or byImplementation '
        'phase. Repeatable.',
    valueHelp: 'phase=date',
  )
  ..addOption(
    'gate',
    help:
        'The gate the check runs before (G3.2, G6.2, GS, GR, ...): the '
        'dependencies taken items need agreed or available by then.',
    valueHelp: 'id',
  )
  ..addOption(
    'plan-out',
    help: 'Write the plan (JSON, dependency-update-plan/1.0) to this file.',
    valueHelp: 'file',
  )
  ..addOption(
    'applied',
    help:
        "The extension's record of what it created from a plan "
        '(dependency-update-applied): written into the entries\' generated '
        'lists, then the update runs again.',
    valueHelp: 'file',
  )
  ..addOption(
    'stage-folder',
    help:
        'Stage the new PRM and its rendition in this folder (kept); '
        'default: beside the PRM, removed after the write.',
    valueHelp: 'dir',
  )
  ..addOption(
    'expected-revision',
    help: "The PRM's revision when it was read: refused when it moved since.",
    valueHelp: 'rev',
  )
  ..addFlag(
    'dry-run',
    help: 'Compute everything, write nothing (neither the PRM nor the plan).',
    negatable: false,
  )
  ..addFlag(
    'json',
    help:
        'Print {release, revision, newRevision, written, dryRun, plan} as '
        'JSON.',
    negatable: false,
  )
  ..addFlag(
    'help',
    abbr: 'h',
    help: 'Show usage information.',
    negatable: false,
  );

const _depUpdateUsage =
    'spec-dep-update --prm <file> --quests-root <dir> --owner-quest <quest> '
    '[--blueprint <file>] [--integration <file>] [--prm-set <file>…] '
    '[--provider-prm <file>…] [--root <dir>] [--prm-source <path>] '
    '[--phase-date <phase>=<date>…] [--gate <id>] '
    '(--plan-out <file> | --applied <file>) [--stage-folder <dir>] '
    '[--expected-revision <rev>] [--dry-run] [--json]';

/// `:spec-dep-update`: the dependency update of a release
/// (`tom_specs_release_cycles.md` §RCY-DEP-UPD). It plans what is to be
/// filed per provider kind, back-syncs the filed todos, runs the double
/// check, writes the planning state into the `PRM` (no change marks) and
/// lists the proposals for a person; the todo side is the plan the extension
/// applies. Exit 0 when the check is clean, 1 with findings, 2 a usage error
/// or a refusal (`embeddedParse`, `revisionConflict`, `appliedInvalid`, ...).
Future<int> runSpecDepUpdate(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) => _runRelease(
  _depUpdateUsage,
  "Run a release's dependency update: plan what is to be filed, back-sync "
  'the filed todos, check, write the planning state into the PRM and list '
  'what a person decides.',
  specDepUpdateParser(),
  arguments,
  out,
  err,
  _depUpdate,
);

int _depUpdate(ArgResults r, StringSink o) {
  final prmPath = _required(r, 'prm');
  final questsRoot = _required(r, 'quests-root');
  final ownerQuest = _required(r, 'owner-quest');
  if (!Directory(questsRoot).existsSync()) {
    throw _UsageError('no such folder: $questsRoot');
  }
  final planOut = r.option('plan-out');
  final appliedPath = r.option('applied');
  if ((planOut == null) == (appliedPath == null)) {
    throw const _UsageError('give exactly one of --plan-out and --applied');
  }
  final dryRun = r.flag('dry-run');
  final root =
      r.option('root') ??
      p.dirname(p.dirname(p.normalize(p.absolute(questsRoot))));
  final prmSource =
      r.option('prm-source') ??
      p.posix.joinAll(
        p.split(p.relative(p.normalize(p.absolute(prmPath)), from: root)),
      );
  final phaseDates = <String, String>{};
  for (final spec in r.multiOption('phase-date')) {
    final m = RegExp(r'^(phase[1-9])=([0-9]{4}-[0-9]{2}-[0-9]{2})$')
        .firstMatch(spec);
    if (m == null) {
      throw _UsageError('--phase-date $spec is not phase<n>=YYYY-MM-DD');
    }
    phaseDates[m.group(1)!] = m.group(2)!;
  }

  // The PRM, read as the document of record it is written back to.
  final text = _readFile(prmPath);
  final revision = specDocumentRevision(text);
  final expected = r.option('expected-revision');
  if (expected != null && expected != revision) {
    throw _Refused(
      {
        'refused': {
          'code': 'revisionConflict',
          'file': prmPath,
          'expected': expected,
          'actual': revision,
        },
      },
      '$prmPath moved since it was read (revision $revision, expected '
      '$expected)',
    );
  }
  final prm = _decodeDepUpdatePrm(prmPath, text);
  final blueprint = r.option('blueprint');
  final integration = r.option('integration');
  final docs = <String, SpecDocument>{
    p.basename(prmPath): prm.document,
    if (blueprint != null) p.basename(blueprint): _depCheckDocument(blueprint),
    if (integration != null)
      p.basename(integration): _depCheckDocument(integration),
  };
  final SpecDocumentSet set;
  try {
    set = SpecDocumentSet.fromFragments(somSpecModel, docs);
  } on SpecDocumentSetError catch (x) {
    throw _Refused({
      'refused': {'code': 'setRefused', 'file': prmPath},
    }, '$prmPath does not form a document set: ${x.message}');
  }
  final release = SpecRelease.read(set);
  if (release == null) {
    throw _Refused({
      'refused': {'code': 'prmInvalid', 'file': prmPath},
    }, '$prmPath holds no release document (PRM)');
  }
  final others = [
    for (final f in r.multiOption('prm-set'))
      _depCheckRelease([f, ?blueprint], f),
  ];
  final todos = readDepCheckTodos(DepCheckTodoSource(questsRoot));

  // The interface extract of every entry, as a filed todo carries it: the
  // interface's section and the entries it references, from any document of
  // the release's set (SOM §12.9).
  final bodies = <String, String>{};
  final iis = integration == null ? null : docs[p.basename(integration)];
  if (iis != null && integration != null) {
    final commit = _commitOf(integration);
    final extractSet = _extractSet(integration, iis, [
      ?blueprint,
      ...r.multiOption('document'),
    ]);
    for (final d in release.dependencyChanges) {
      final path = d.interface;
      if (path == null || !iis.hasValuesUnder(path)) continue;
      bodies[d.id] = _fragmentText(
        iis,
        path,
        source: integration,
        stamp: iis.modelVersion,
        commit: commit,
        set: extractSet,
      );
    }
  }

  final options = (
    todos: todos.todos,
    unreadable: todos.unreadable,
    others: others,
    at: _depCheckIntegrationAt(integration, todos.todos),
  );
  final providerReleases = _providerReleaseStatuses(
    release,
    todos.todos,
    root,
    r.multiOption('provider-prm'),
  );

  final SpecDepUpdateResult result;
  try {
    if (appliedPath == null) {
      result = planDependencyUpdate(
        release,
        todos: options.todos,
        ownerQuest: ownerQuest,
        prmSource: prmSource,
        interfaceBodies: bodies,
        providerReleases: providerReleases,
        phaseDates: phaseDates,
        unreadable: options.unreadable,
        otherReleases: options.others,
        gate: r.option('gate'),
        integrationAt: options.at,
      );
    } else {
      final Object? applied;
      try {
        applied = jsonDecode(_readFile(appliedPath));
      } on FormatException catch (x) {
        throw _Refused({
          'refused': {'code': 'appliedInvalid', 'file': appliedPath},
        }, '$appliedPath is no JSON: ${x.message}');
      }
      if (applied is! Map) {
        throw _Refused({
          'refused': {'code': 'appliedInvalid', 'file': appliedPath},
        }, '$appliedPath is no applied record');
      }
      result = applyDependencyUpdate(
        release,
        applied.cast<String, Object?>(),
        todos: options.todos,
        ownerQuest: ownerQuest,
        prmSource: prmSource,
        interfaceBodies: bodies,
        providerReleases: providerReleases,
        phaseDates: phaseDates,
        unreadable: options.unreadable,
        otherReleases: options.others,
        gate: r.option('gate'),
        integrationAt: options.at,
      );
    }
  } on SpecDepUpdateRefusal catch (x) {
    throw _Refused({
      'refused': {'code': x.code, 'file': prmPath},
    }, '$prmPath: ${x.message}');
  }

  final plan = result.plan.toJson();
  final schemaCheck = _checkDepUpdatePlan(plan);
  if (schemaCheck != null) {
    throw _Refused({
      'refused': {'code': 'planInvalid', 'file': prmPath},
    }, 'the plan does not meet $kDepUpdatePlanSchemaId: $schemaCheck');
  }

  final written = <String>[];
  String? newRevision;
  if (!dryRun) {
    if (result.changesPrm) {
      result.writeTo(
        prm.document,
        somSpecModel,
        schemas: tomSpecsSchemaResolver(),
      );
      written.addAll(
        _writePrm(prmPath, text, prm, prm.document, r.option('stage-folder')),
      );
      newRevision = specDocumentRevision(File(prmPath).readAsStringSync());
    }
    if (planOut != null) {
      File(planOut)
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          '${const JsonEncoder.withIndent('  ').convert(plan)}\n',
        );
      written.add(planOut);
    }
  }

  final findings = result.plan.check.findings;
  if (r.flag('json')) {
    o.writeln(
      jsonEncode({
        'release': release.label,
        'revision': revision,
        'newRevision': newRevision,
        'written': written,
        'dryRun': dryRun,
        'plan': plan,
      }),
    );
  } else {
    final pl = result.plan;
    o.writeln(
      'spec-dep-update: ${release.label}, ${todos.todos.length} todos read; '
      '${pl.create.length} to create, ${pl.update.length} to update, '
      '${pl.place.length} to place, ${pl.proposals.length} proposal(s), '
      '${pl.messages.length} message(s), ${pl.prmWrites.length} PRM '
      'write(s)${dryRun ? ' (dry run, nothing written)' : ''}, '
      '${findings.length} finding(s)',
    );
    for (final w in pl.prmWrites) {
      o.writeln('  write ${w['entry']} ${w['field']}: ${jsonEncode(w['new'])}');
    }
    for (final x in pl.proposals) {
      o.writeln('  propose ${x['kind']} ${x['entry']} ${x['todo'] ?? ''}');
    }
    for (final f in findings) {
      o.writeln('  $f');
    }
  }
  return findings.isEmpty ? 0 : 1;
}

/// The release document [prmPath] read from [text]. A file that does not
/// read because of a YAML error inside its dependency changes (`DEPCH`, a
/// block a person edited) is refused as `embeddedParse` with the line;
/// any other is refused as [_decodeText] refuses it.
SpecYamlContents _decodeDepUpdatePrm(String prmPath, String text) {
  try {
    return _decodeText(prmPath, text);
  } on _Refused {
    final lines = text.split('\n');
    final start = lines.indexWhere(
      (l) => RegExp(r'^\s*DEPCH dependencyChanges:').hasMatch(l),
    );
    if (start < 0) rethrow;
    final indent = lines[start].length - lines[start].trimLeft().length;
    var end = lines.length;
    for (var i = start + 1; i < lines.length; i++) {
      final l = lines[i];
      if (l.trim().isEmpty) continue;
      if (l.length - l.trimLeft().length <= indent) {
        end = i;
        break;
      }
    }
    // The block alone: when it does not read, it is why the file does not.
    int? line;
    try {
      loadYaml(lines.sublist(start, end).join('\n'));
    } on YamlException catch (x) {
      line = start + 1 + (x.span?.start.line ?? 0);
    }
    if (line == null) rethrow;
    throw _Refused(
      {
        'refused': {'code': 'embeddedParse', 'file': prmPath, 'line': line},
      },
      '$prmPath: the dependency changes do not read as YAML (near line '
      '$line); nothing is written until a person repairs the block',
    );
  }
}

/// `null` when [plan] meets the bundled schema `dependency-update-plan/1.0`,
/// else its first error.
String? _checkDepUpdatePlan(Map<String, Object?> plan) {
  final resolver = tomSpecsSchemaResolver();
  final schema = resolver.lookupId(kDepUpdatePlanSchemaId);
  if (schema == null) return 'the schema is not bundled';
  final result = SpecJsonSchemaChecker(resolver)
      .check(jsonDecode(jsonEncode(plan)), schema, kDepUpdatePlanSchemaId);
  return result.passed ? null : result.errors.first.toString();
}

// ---------------------------------------------------------------------------
// :spec-candidates-sync
// ---------------------------------------------------------------------------

/// `:spec-candidates-sync` options.
ArgParser specCandidatesSyncParser() => ArgParser()
  ..addOption(
    'blueprint',
    help:
        "The release's working copy of the Solution Blueprint "
        '(*.sbp.tomspecs.yaml): its deferred features and stage plan.',
    valueHelp: 'file',
  )
  ..addOption(
    'quests-root',
    help:
        "The folder holding the quests' todo files (_ai/quests): every "
        "quest folder's *.todo.yaml, archived and deleted siblings included.",
    valueHelp: 'dir',
  )
  ..addOption(
    'quest',
    help: "The product's quest: every candidate is created there.",
    valueHelp: 'quest',
  )
  ..addOption(
    'product',
    help:
        "The product whose candidates group is kept level (a product of "
        "the quest's record).",
    valueHelp: 'product',
  )
  ..addMultiOption(
    'prm',
    help:
        "One of the product's released release documents (PRM): the stages "
        'and features it delivered. Repeatable; a PRM not released counts '
        'for nothing.',
    valueHelp: 'file',
  )
  ..addOption(
    'root',
    help:
        "The Tom root the Blueprint's source path is relative to. Default: "
        'the folder holding the _ai folder of --quests-root.',
    valueHelp: 'dir',
  )
  ..addOption(
    'blueprint-source',
    help:
        "The Blueprint as a candidate's source names it "
        '(tomspecs:<blueprint-source>#<feature id>). Default: --blueprint '
        'relative to --root.',
    valueHelp: 'path',
  )
  ..addOption(
    'plan-out',
    help: 'Write the plan (JSON, candidates-sync-plan/1.0) to this file.',
    valueHelp: 'file',
  )
  ..addFlag(
    'json',
    help: 'Print {blueprint, quest, product, written, plan} as JSON.',
    negatable: false,
  )
  ..addFlag(
    'help',
    abbr: 'h',
    help: 'Show usage information.',
    negatable: false,
  );

const _candidatesSyncUsage =
    'spec-candidates-sync --blueprint <file> --quests-root <dir> '
    '--quest <quest> --product <product> [--prm <file>…] [--root <dir>] '
    '[--blueprint-source <path>] [--plan-out <file>] [--json]';

/// `:spec-candidates-sync`: the plan that keeps a product's candidates group
/// level with the specification's open scope (`tom_specs_release_cycles.md`
/// §RCY-CAN-PRO): a candidate per deferred feature (one per linked feature
/// and deferred item) and per feature of the stage plan no released `PRM`
/// delivered and no release in work (a `--prm` with status `inWork`) has in
/// its scope, one group per stage and one for
/// the deferred features, a changed feature's content carried over, a moved
/// feature moved to its stage's group, a removed or delivered feature's
/// candidate cancelled with a note, the blocked state from the dependency
/// changes' generated todos; a taken candidate is left alone. Nothing is
/// written but the plan; the extension applies it (`tomAi_syncSpecTodos`).
/// Exit 0 without findings, 1 with findings, 2 a usage error or a refusal
/// (`notBlueprint`, `prmInvalid`, `planInvalid`, ...).
Future<int> runSpecCandidatesSync(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) => _runRelease(
  _candidatesSyncUsage,
  "Plan the sync of a product's candidates group with the specification's "
  'open scope: deferred features and features of stages not delivered.',
  specCandidatesSyncParser(),
  arguments,
  out,
  err,
  _candidatesSync,
);

int _candidatesSync(ArgResults r, StringSink o) {
  final blueprintPath = _required(r, 'blueprint');
  final questsRoot = _required(r, 'quests-root');
  final quest = _required(r, 'quest');
  final product = _required(r, 'product');
  if (!Directory(questsRoot).existsSync()) {
    throw _UsageError('no such folder: $questsRoot');
  }
  final root =
      r.option('root') ??
      p.dirname(p.dirname(p.normalize(p.absolute(questsRoot))));
  final blueprintSource =
      r.option('blueprint-source') ??
      p.posix.joinAll(
        p.split(p.relative(p.normalize(p.absolute(blueprintPath)), from: root)),
      );

  final blueprint = _depCheckDocument(blueprintPath);
  final SpecDocumentSet set;
  try {
    set = SpecDocumentSet.fromFragments(somSpecModel, {
      p.basename(blueprintPath): blueprint,
    });
  } on SpecDocumentSetError catch (x) {
    throw _Refused({
      'refused': {'code': 'setRefused', 'file': blueprintPath},
    }, '$blueprintPath does not read as a document: ${x.message}');
  }
  if (set.nameOf(kBlueprintRootSectionId) == null) {
    throw _Refused({
      'refused': {'code': 'notBlueprint', 'file': blueprintPath},
    }, '$blueprintPath holds no Solution Blueprint (SBP)');
  }
  final releases = [
    for (final f in r.multiOption('prm')) _depCheckRelease([f], f),
  ];
  final todos = readDepCheckTodos(DepCheckTodoSource(questsRoot));

  final plan = planCandidatesSync(
    blueprint,
    somSpecModel,
    quest: quest,
    product: product,
    blueprintSource: blueprintSource,
    releases: releases,
    todos: todos.todos,
  );
  final json = plan.toJson();
  final schemaCheck = _checkCandidatesSyncPlan(json);
  if (schemaCheck != null) {
    throw _Refused({
      'refused': {'code': 'planInvalid', 'file': blueprintPath},
    }, 'the plan does not meet $kCandidatesSyncPlanSchemaId: $schemaCheck');
  }

  final written = <String>[];
  final planOut = r.option('plan-out');
  if (planOut != null) {
    File(planOut)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(
        '${const JsonEncoder.withIndent('  ').convert(json)}\n',
      );
    written.add(planOut);
  }

  if (r.flag('json')) {
    o.writeln(
      jsonEncode({
        'blueprint': blueprintPath,
        'quest': quest,
        'product': product,
        'written': written,
        'plan': json,
      }),
    );
  } else {
    o.writeln(
      'spec-candidates-sync: $product in $quest, ${todos.todos.length} '
      'todos read, ${plan.releases.length} released release(s); '
      '${plan.ensureGroups.length} group(s) to ensure, ${plan.create.length} '
      'to create, ${plan.update.length} to update, ${plan.move.length} to '
      'move, ${plan.cancel.length} to cancel'
      '${plan.isEmpty ? ' (level)' : ''}, ${plan.findings.length} '
      'finding(s)',
    );
    for (final g in plan.ensureGroups) {
      o.writeln('  group ${g['key']}: ${g['title']}');
    }
    for (final c in plan.create) {
      o.writeln('  create ${c['item']} (${c['status']}): ${c['title']}');
    }
    for (final u in plan.update) {
      o.writeln(
        '  update ${u['todo']}: ${(u['fields'] as Map).keys.join(', ')}',
      );
    }
    for (final m in plan.move) {
      o.writeln('  move ${m['todo']} to ${m['to']}');
    }
    for (final x in plan.cancel) {
      o.writeln('  cancel ${x['todo']}: ${x['note']}');
    }
    for (final f in plan.findings) {
      o.writeln('  ${f['code']} ${f['item'] ?? ''}: ${f['detail']}');
    }
  }
  return plan.findings.isEmpty ? 0 : 1;
}

/// `null` when [plan] meets the bundled schema `candidates-sync-plan/1.0`,
/// else its first error.
String? _checkCandidatesSyncPlan(Map<String, Object?> plan) {
  final resolver = tomSpecsSchemaResolver();
  final schema = resolver.lookupId(kCandidatesSyncPlanSchemaId);
  if (schema == null) return 'the schema is not bundled';
  final result = SpecJsonSchemaChecker(resolver)
      .check(jsonDecode(jsonEncode(plan)), schema, kCandidatesSyncPlanSchemaId);
  return result.passed ? null : result.errors.first.toString();
}

/// The status of every provider release that took a candidate of [release]
/// (the `change_item` on the candidate, `<product>@<version>#…`), read from
/// the provider's release document: one given with `--provider-prm`, else
/// the `PRM` in `<root>/<specRoot>/releases/<version>/` (its `documents/`
/// or the folder itself).
Map<String, String> _providerReleaseStatuses(
  SpecRelease release,
  List<SpecDepTodo> todos,
  String root,
  List<String> providerPrms,
) {
  final out = <String, String>{};
  for (final f in providerPrms) {
    final pr = _depCheckRelease([f], f);
    final status = pr.release.status;
    if (status != null) out[pr.label] = status;
  }
  final byRef = {for (final t in todos) t.ref: t};
  for (final d in release.dependencyChanges) {
    if (d.form != 'candidate') continue;
    SpecProvider? provider;
    for (final pv in release.providers) {
      if (pv.id == d.provider) provider = pv;
    }
    final folder = provider?.specRoot;
    if (folder == null || folder.isEmpty) continue;
    for (final g in d.generated) {
      final ci = byRef[g.todo]?.changeItem;
      final hash = ci?.indexOf('#') ?? -1;
      if (ci == null || hash <= 0) continue;
      final label = ci.substring(0, hash);
      if (out.containsKey(label)) continue;
      final version = label.substring(label.indexOf('@') + 1);
      final dir = p.join(root, folder, 'releases', version);
      for (final candidate in [p.join(dir, 'documents'), dir]) {
        final d = Directory(candidate);
        if (!d.existsSync()) continue;
        final prms = [
          for (final f in d.listSync().whereType<File>())
            if (f.path.endsWith('.prm.tomspecs.yaml')) f.path,
        ]..sort();
        if (prms.isEmpty) continue;
        final pr = _depCheckRelease([prms.first], prms.first);
        if (pr.release.status != null) out[label] = pr.release.status!;
        break;
      }
    }
  }
  return out;
}
