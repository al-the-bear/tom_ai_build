// The `tomspecs :spec-*` commands — the TomSpecs process checks on any
// project's specification, over the runtime library
// `package:tom_som_dart_runtime/spec_checks.dart`.
//
// Each command is one check, called here by its check id; a project's own data is read from
// `<spec-root>/checks/` (the spec root found from the document, or
// `--spec-root`), never from beside the tool. The output lines are the
// checks' own report formats, and the exit code is 0 when clean, 1 on
// findings, 2 on a usage error.
import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:tom_som_dart_runtime/spec_checks.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';

import 'spec_load_cache.dart';
import 'spec_release_options.dart';
import 'validate_spec_cli.dart' show resolveSpecDocumentRoot, specSchemaIdFor;
import 'yaml_layout_merge.dart' show keepYamlLayout;
import 'spec_rendition_set.dart';
import 'rendition_guard.dart';

/// The `tomspecs` command each check id runs as.
const Map<String, String> specCheckCommandNames = {
  'validate': 'spec-render',
  'render': 'spec-readable',
  'import-answers': 'spec-import-answers',
  'accept-marks': 'spec-accept-marks',
  'mark-secondary': 'spec-mark-secondary',
  'required-fields': 'spec-required-fields',
  'question-register': 'spec-question-register',
  'feature-register': 'spec-feature-register',
  'blueprint-coverage': 'spec-blueprint-coverage',
  'project-idea-coverage': 'spec-idea-coverage',
  'authorization': 'spec-authorization',
  'coverage': 'spec-coverage',
  'fill-frem': 'spec-fill-frem',
  'text-references': 'spec-text-references',
  'operations': 'spec-operations',
  'data-model': 'spec-data-model',
  'message-keys': 'spec-message-keys',
  'usage': 'spec-usage',
  'inventory': 'spec-inventory',
};

/// [specChecksCommands]' usage line of [check], with the check id replaced by
/// its `tomspecs` command.
String specCheckUsage(String check) {
  final line = specChecksCommands[check]!;
  return 'tomspecs :${specCheckCommandNames[check]}'
      '${line.substring(check.length)}';
}

/// The checks by id, each with its usage line.
const Map<String, String> specChecksCommands = {
  'validate':
      'validate <doc.tomspecs.yaml> [<rendition.tomspecs.md>] [--force] — decode, '
      'schema and instance tiers; writes the markdown rendition when a path is '
      'given, refused while that rendition holds an answer, comment or reply '
      'its YAML lacks (import it first, or --force to discard it)',
  'render':
      'render <doc.tomspecs.yaml> [<out.readable.md>] [-drop:<names>] '
      '[-unmark:<names>] [-appendix:<names>] [--appendix-references] '
      '[--heading-divs] | --merge-onto <doc.tomspecs.yaml> '
      '<edited.readable.md> [--base <file>] [switches] [--write] [--force] — a '
      'readable rendition (to the path or stdout), or the merge of an edited '
      'one back onto the document (a dry run without --write; its rendition '
      'is not rewritten while it holds review annotations the YAML lacks, '
      'unless --force)',
  'import-answers':
      'import-answers [--dry-run] [--allow-other-edits] [--section <path|anchor>] '
      '[--prm <prm.tomspecs.yaml> --change-items <ids>] [--allow-released] '
      '[--force] <doc.tomspecs.yaml> <rendition.tomspecs.md> — the answers typed '
      'into the rendition, into the YAML; with --section every edit inside '
      'that one section (form fields, list items, headlines, text) and none '
      'outside; in a release in work (--prm) the edits as release change '
      'marks. A rendition holding an annotation the import leaves out is not '
      'rewritten, unless --force',
  'accept-marks':
      'accept-marks <doc.tomspecs.yaml> [--under <ID>/<ID>] [--write] — every '
      'inline change mark accepted in place',
  'mark-secondary':
      'mark-secondary <doc.tomspecs.yaml> [--under <ID>/<ID>] '
      '[--kinds provenance,trace,editorial,references] [--reflow] [--all] '
      '[--write] — writes the secondary prose in the reading notation, in '
      'place (a dry run without --write)',
  'required-fields':
      'required-fields <doc.tomspecs.yaml> — required form fields filled, '
      'int / bool / enum values typed, one ISO/IEC 25010 cross-map entry '
      'per characteristic',
  'question-register':
      'question-register <doc.tomspecs.yaml> <index.md> [--write] — the '
      "question index against the document's question blocks "
      '(checks/question_register.yaml)',
  'feature-register':
      'feature-register <sbp.tomspecs.yaml> — every functional requirement '
      'linked by exactly one feature',
  'blueprint-coverage':
      'blueprint-coverage <sbp.tomspecs.yaml> — the upper-level lists against '
      'the lower levels: every requirement in one in-scope item, the access '
      'handlers declared and used, operations and screen actions naming each '
      'other',
  'project-idea-coverage':
      'project-idea-coverage <project_idea.md> <sbp.tomspecs.yaml> [--exclusions <yaml>] [--all] — '
      "the requirements' coverage of the Project Idea "
      '(checks/project_idea_coverage.yaml)',
  'authorization':
      'authorization <document.tomspecs.yaml>... (or --spec-root <dir>: its '
      'documents/) — operations, role matrix, screens and use cases agree, '
      'each list read from the document that holds it '
      '(checks/authorization_cross_check.yaml)',
  'coverage':
      'coverage <sample.tomspecs.yaml> <sbp.tomspecs.yaml> [<old.tomspecs.yaml>] '
      '[--tsv <out.tsv>] — how much of the model the document fills '
      '(checks/coverage_rows.yaml, checks/coverage_reasons.yaml)',
  'fill-frem':
      'fill-frem <doc.tomspecs.yaml> [--dry-run] [--rendition <doc.tomspecs.md>] '
      "[--force] — every functional requirement's FREM (version, date, author) "
      'from the document revision of the git revision that last changed it; '
      'the rendition is not rewritten while it holds review annotations the '
      'YAML lacks, unless --force',
  'text-references':
      'text-references <doc.tomspecs.yaml>... [--json] — the identifiers '
      "the documents' texts name (code spans, use-case extensions) against "
      "the set's registries, and REST shapes in operations and interfaces "
      'that are not REST, as warnings (checks/text_references.yaml)',
  'operations':
      'operations <doc.tomspecs.yaml>... [--json] — the operation registry '
      "agrees with itself: ids and names, the screens' primary actions, "
      'idempotency keys, the error codes the texts name, the business-object '
      "twins; members typed unlike their entity's attributes as warnings",
  'data-model':
      'data-model <doc.tomspecs.yaml>... [--json] — the data model agrees '
      "with itself: keys' columns and foreign keys are attributes, "
      "enumeration attributes name their enum, key states are the entity's "
      'states; relationship summaries and uuid attributes as warnings',
  'message-keys':
      'message-keys <doc.tomspecs.yaml>... [--json] — the message-key '
      'registry: no key twice, every key with its default copy and its '
      'placeholders, a copy key for every enum value and error code, every '
      'key a field or text names registered',
  'usage':
      'usage <doc.tomspecs.yaml>... [--json] — the registry entries no '
      'reference field, link row or text names, per kind, as warnings; '
      'reviewed leads in checks/usage_exceptions.yaml stay quiet',
  'inventory':
      'inventory <doc.tomspecs.yaml>... [--out <file.md>] [--json] — the '
      'inventory a consistency round works from: per element kind every '
      'entry, where it is defined and how often each section and document '
      'names it, a zero marked as a lead',
};

/// The top-level options; a check's own arguments follow its name and are
/// read by the check.
ArgParser specChecksParser() => ArgParser(allowTrailingOptions: false)
  ..addFlag('help', abbr: 'h', negatable: false, help: 'Print the checks.')
  ..addOption(
    'spec-root',
    valueHelp: 'dir',
    help:
        "The spec root whose checks/ folder holds the project's data; default "
        'found from the document.',
  );

/// Runs the check whose id [arguments] start with and returns its exit code;
/// output goes
/// to [out] and [err] (default stdout / stderr).
int runSpecChecks(List<String> arguments, {IOSink? out, IOSink? err}) {
  final o = out ?? stdout;
  final e = err ?? stderr;
  final ArgResults top;
  try {
    top = specChecksParser().parse(arguments);
  } on FormatException catch (x) {
    e.writeln('tomspecs: ${x.message}');
    _usage(e);
    return 2;
  }
  final specRoot = top.option('spec-root');
  final args = [...top.rest];
  if (top.flag('help')) {
    _usage(o);
    return 0;
  }
  if (args.isEmpty) {
    _usage(e);
    return 2;
  }
  final command = args.removeAt(0);
  if (!specChecksCommands.containsKey(command)) {
    e.writeln('tomspecs: unknown check `$command`');
    _usage(e);
    return 2;
  }
  try {
    return switch (command) {
      'validate' => _validate(args, o, e),
      'render' => _render(args, o, e),
      'import-answers' => _importAnswers(args, o, e),
      'accept-marks' => _acceptMarks(args, o, e),
      'mark-secondary' => _markSecondary(args, o, e),
      'required-fields' => _requiredFields(args, o, e),
      'question-register' => _questionRegister(args, specRoot, o, e),
      'feature-register' => _featureRegister(args, o, e),
      'blueprint-coverage' => _blueprintCoverage(args, o, e),
      'project-idea-coverage' => _projectIdeaCoverage(args, specRoot, o, e),
      'authorization' => _authorization(args, specRoot, o, e),
      'coverage' => _coverage(args, specRoot, o, e),
      'fill-frem' => _fillFrem(args, o, e),
      'text-references' => _textReferences(args, specRoot, o, e),
      'operations' => _operations(args, o, e),
      'data-model' => _dataModel(args, o, e),
      'message-keys' => _messageKeys(args, o, e),
      'usage' => _specUsage(args, specRoot, o, e),
      'inventory' => _inventory(args, o, e),
      _ => 2,
    };
  } on _Usage catch (u) {
    e.writeln('usage: ${specCheckUsage(command)}');
    if (u.message.isNotEmpty) e.writeln(u.message);
    return 2;
  }
}

void _usage(IOSink sink) {
  sink.writeln(
    'usage: tomspecs :spec-<check> [--spec-root <dir>] <arguments>\n'
    "The project's data is read from <spec-root>/checks/; the spec root is\n"
    "found from the document (the nearest folder above it holding checks/,\n"
    "else the document folder's parent) unless --spec-root names it.\n",
  );
  sink.writeln(specChecksParser().usage);
  sink.writeln();
  for (final check in specChecksCommands.keys) {
    sink.writeln('  ${specCheckUsage(check)}');
  }
}

class _Usage implements Exception {
  _Usage([this.message = '']);
  final String message;
}

/// Removes `name <value>` from [args] and returns the value, or null.
String? _option(List<String> args, String name) {
  final i = args.indexOf(name);
  if (i < 0) return null;
  if (i + 1 >= args.length) throw _Usage('$name needs a value');
  final v = args[i + 1];
  args.removeRange(i, i + 2);
  return v;
}

/// Removes the flag [name] from [args] and says whether it was there.
bool _flag(List<String> args, String name) => args.remove(name);

/// Whether the rendition at [renditionPath] may be written from the YAML of
/// [yamlPath]: no review annotation it holds is missing from [record] (the
/// YAML of record the rendition was made from), or `--force` was given.
/// Otherwise each loss and the refusal are reported to [e]
/// (rendition_guard.dart).
bool _renditionMayBeWritten(
  String renditionPath,
  String yamlPath,
  SpecDocument record,
  IOSink e,
) {
  final losses = renditionWriteLosses(renditionPath, record);
  if (losses.isEmpty) return true;
  for (final l in losses) {
    e.writeln('LOST      ${l.line}');
  }
  e.writeln(
    'REFUSED   renditionHoldsReview: '
    '${renditionGuardMessage(renditionPath, yamlPath, losses)}',
  );
  return false;
}

String _read(String path) {
  final f = File(path);
  if (!f.existsSync()) throw _Usage('no such file: $path');
  return f.readAsStringSync();
}

/// The spec root of the document at [documentPath]: [explicit] when given,
/// else the nearest folder above the document holding a `checks/` folder,
/// else the document folder's parent.
String specRootOf(String documentPath, [String? explicit]) {
  if (explicit != null) return explicit;
  var dir = File(documentPath).absolute.parent;
  for (var depth = 0; depth < 4; depth++) {
    if (Directory('${dir.path}/checks').existsSync()) return dir.path;
    if (dir.parent.path == dir.path) break;
    dir = dir.parent;
  }
  return File(documentPath).absolute.parent.parent.path;
}

/// The project data file [name] under the spec root's `checks/`, or null
/// when the project has none.
String? _checkData(String specRoot, String name) {
  final f = File('$specRoot/checks/$name');
  return f.existsSync() ? f.readAsStringSync() : null;
}

/// The model, tree, root type and schema of the document [yamlText].
/// The YAML document [yamlText] decoded (from the call's cache when there is
/// one).
SpecDocument _decodeDocument(String yamlText) =>
    decodeSpecYaml(yamlText, _definitionOf(yamlText).tree).document;

SpecRootDefinition _definitionOf(String yamlText) {
  final root = resolveSpecDocumentRoot(
    somSpecModel,
    null,
    yamlText,
    isMarkdown: false,
  );
  return SpecRootDefinition(
    model: somSpecModel,
    tree: specMetaTree(root.type),
    rootType: root.type,
    schema: specDocSpecsSchema(specSchemaIdFor(root)),
  );
}

void _report(SbpValidation v, IOSink o, IOSink e) {
  for (final line in v.reportLines()) {
    (line.startsWith('SCHEMA') || line.startsWith('INSTANCE') ? e : o).writeln(
      line,
    );
  }
}

int _validate(List<String> args, IOSink o, IOSink e) {
  renditionGuardForce = _flag(args, '--force');
  if (args.isEmpty || args.length > 2) throw _Usage();
  final text = _read(args[0]);
  final SpecRootDefinition type;
  final SpecDocument doc;
  try {
    type = _definitionOf(text);
    doc = decodeSpecYaml(text, type.tree).document;
  } on Exception catch (x) {
    e.writeln('DECODE FAILED: $x');
    return 1;
  } on ArgumentError catch (x) {
    e.writeln('DECODE FAILED: ${x.message}');
    return 1;
  }
  o.writeln('decode    OK');
  final String markdown;
  try {
    markdown = type.render(doc);
  } on SbpRenderException catch (x) {
    e.writeln('RENDER FAILED: $x');
    return 1;
  }
  if (args.length == 2) {
    if (!_renditionMayBeWritten(args[1], args[0], doc, e)) return 2;
    try {
      File(
        args[1],
      ).writeAsStringSync(_renderInSet(type, doc, args[0], _yamlStamp(text)));
    } on SbpRenderException catch (x) {
      e.writeln('RENDER FAILED: $x');
      return 1;
    }
    o.writeln('rendition ${args[1]}');
  }
  final v = type.validate(doc, markdown: markdown);
  _report(v, o, e);
  return v.isClean ? 0 : 1;
}

/// [doc]'s rendition as its set renders it: the other documents beside
/// [documentPath], linked by file name and only where they hold the section
/// (spec_rendition_set.dart).
String _renderInSet(
  SpecRootDefinition type,
  SpecDocument doc,
  String documentPath,
  String? stamp,
) {
  try {
    return renderInDocumentSet(
      type.model,
      doc,
      type.model.roots.firstWhere((r) => r.type == type.rootType),
      documentPath,
      stamp: stamp,
    );
  } on ArgumentError catch (x) {
    throw SbpRenderException('${x.message}');
  }
}

/// The model stamp of the YAML document [text] (`modelVersion: "<x.y>"`), or
/// null for a document without one (it is written with the model's).
String? _yamlStamp(String text) => RegExp(
  r'^modelVersion:\s*"?([0-9]+\.[0-9]+)"?\s*$',
  multiLine: true,
).firstMatch(text)?.group(1);

// --- render ------------------------------------------------------------------

/// The `render` check: the readable rendition of a document, or, with
/// `--merge-onto`, the merge of an edited one back onto it (SOM §11.10).
int _render(List<String> args, IOSink o, IOSink e) {
  renditionGuardForce = _flag(args, '--force');
  final mergeOnto = _option(args, '--merge-onto');
  final base = _option(args, '--base');
  final write = _flag(args, '--write');
  final headingDivs = _flag(args, '--heading-divs');
  final appendixReferences = _flag(args, '--appendix-references');
  final drop = _kindSwitch(args, 'drop');
  final unmark = _kindSwitch(args, 'unmark');
  final appendix = _kindSwitch(args, 'appendix');
  for (final a in args) {
    if (a.startsWith('-')) throw _Usage('unknown switch `$a`');
  }
  SpecStripOptions? options;
  if (drop != null ||
      unmark != null ||
      appendix != null ||
      headingDivs ||
      appendixReferences) {
    try {
      options = SpecStripOptions.fromNames(
        drop: drop ?? const [],
        unmark: unmark ?? const [],
        appendix: appendix ?? const [],
        appendixReferences: appendixReferences,
        headingDivs: headingDivs,
      );
    } on SpecStripUsageError catch (x) {
      throw _Usage(x.message);
    }
  }
  if (mergeOnto != null) {
    if (args.length != 1) {
      throw _Usage('--merge-onto takes the document and one edited rendition');
    }
    return _renderMerge(mergeOnto, args.single, base, options, write, o, e);
  }
  if (base != null) throw _Usage('--base belongs to --merge-onto');
  if (write) throw _Usage('--write belongs to --merge-onto');
  if (args.isEmpty || args.length > 2) throw _Usage();
  return _renderReadable(
    args[0],
    args.length == 2 ? args[1] : null,
    options ?? const SpecStripOptions(),
    o,
    e,
  );
}

/// Removes every `-<name>:<names>`, `--<name>=<names>` and
/// `--<name> <names>` from [args] and returns the names given, or null when
/// the switch is not there.
List<String>? _kindSwitch(List<String> args, String name) {
  List<String>? found;
  for (var i = 0; i < args.length;) {
    final a = args[i];
    String? value;
    var take = 1;
    if (a.startsWith('-$name:')) {
      value = a.substring(name.length + 2);
    } else if (a.startsWith('--$name=')) {
      value = a.substring(name.length + 3);
    } else if (a == '--$name') {
      if (i + 1 >= args.length) throw _Usage('--$name needs kind names');
      value = args[i + 1];
      take = 2;
    }
    if (value == null) {
      i++;
      continue;
    }
    if (value.trim().isEmpty) throw _Usage('-$name: needs kind names');
    (found ??= []).add(value);
    args.removeRange(i, i + take);
  }
  return found;
}

/// The rendition `<doc>.tomspecs.md` beside [yamlPath], or null when the
/// document is not named `<doc>.tomspecs.yaml`.
String? _ownRendition(String yamlPath) {
  const suffix = '.tomspecs.yaml';
  if (!yamlPath.endsWith(suffix)) return null;
  return '${yamlPath.substring(0, yamlPath.length - suffix.length)}'
      '.tomspecs.md';
}

/// The revision of a document's text: the content hash the spec tools pass
/// as `expectedRevision` (sha256 of its UTF-8 bytes, hex).
String specDocumentRevision(String text) =>
    sha256.convert(utf8.encode(text)).toString();

/// The source of the document at [path] for a readable header: its name,
/// the revision of [text], and the commit that last changed it (`+dirty`
/// when the file differs from it), when it is in a git repository.
SpecReadableSource _readableSource(String path, String text) {
  final file = File(path).absolute;
  String? commit;
  var dirty = false;
  try {
    final log = Process.runSync('git', [
      'log',
      '-1',
      '--format=%H',
      '--',
      p.basename(file.path),
    ], workingDirectory: file.parent.path);
    final sha = '${log.stdout}'.trim();
    if (log.exitCode == 0 &&
        sha.length == 40 &&
        RegExp(r'^[0-9a-f]+').stringMatch(sha) == sha) {
      commit = sha;
      final status = Process.runSync('git', [
        'status',
        '--porcelain',
        '--',
        p.basename(file.path),
      ], workingDirectory: file.parent.path);
      dirty = status.exitCode != 0 || '${status.stdout}'.trim().isNotEmpty;
    }
  } on ProcessException {
    commit = null;
  }
  return SpecReadableSource(
    file: p.basename(path),
    revision: specDocumentRevision(text),
    commit: commit,
    dirty: dirty,
  );
}

int _renderReadable(
  String yamlPath,
  String? outPath,
  SpecStripOptions options,
  IOSink o,
  IOSink e,
) {
  if (outPath != null) {
    final out = p.normalize(File(outPath).absolute.path);
    final own = _ownRendition(yamlPath);
    if (out == p.normalize(File(yamlPath).absolute.path)) {
      throw _Usage('the rendition would overwrite the document itself');
    }
    if (own != null && out == p.normalize(File(own).absolute.path)) {
      throw _Usage(
        "the rendition would overwrite the document's own rendition $own; "
        'name a <doc>.readable.md',
      );
    }
  }
  final text = _read(yamlPath);
  final SpecRootDefinition type;
  final SpecDocument doc;
  try {
    type = _definitionOf(text);
    doc = decodeSpecYaml(text, type.tree).document;
  } on Exception catch (x) {
    e.writeln('DECODE FAILED: $x');
    return 1;
  } on ArgumentError catch (x) {
    e.writeln('DECODE FAILED: ${x.message}');
    return 1;
  }
  // The readable rendition links its set by file name, only to sections the
  // other documents hold (the documents beside the YAML).
  final set = documentSetLinkContext(
    type.model,
    doc,
    type.model.roots.firstWhere((r) => r.type == type.rootType),
    yamlPath,
  );
  final strip = SpecDocumentStrip.strip(
    doc,
    options,
    model: type.model,
    schema: type.schema,
    rootType: type.rootType,
    documentFiles: set.files,
    linkTargets: set.targets,
    source: _readableSource(yamlPath, text),
  );
  // Without an output file the rendition is stdout, so the report goes to
  // stderr.
  final report = outPath == null ? e : o;
  final stripped = strip.readable;
  final readable = stripped == null
      ? null
      : withDocSpecStamp(stripped, _yamlStamp(text));
  if (readable == null) {
    for (final f in strip.findings) {
      e.writeln('FINDING   $f');
    }
    e.writeln('RENDER FAILED: no rendition — nothing written');
    return 1;
  }
  if (outPath == null) {
    o.write(readable);
  } else {
    File(outPath).writeAsStringSync(readable);
  }
  report.writeln(strip.readableHeader);
  for (final line in strip.report) {
    report.writeln('stripped  $line');
  }
  for (final f in strip.findings) {
    e.writeln('FINDING   $f');
  }
  report.writeln(
    'readable  ${outPath ?? 'stdout'} — ${strip.values.length} value(s) '
    'changed, ${strip.kept.length} kept, ${strip.findings.length} finding(s)',
  );
  return strip.ok ? 0 : 1;
}

int _renderMerge(
  String yamlPath,
  String editedPath,
  String? basePath,
  SpecStripOptions? options,
  bool write,
  IOSink o,
  IOSink e,
) {
  final text = _read(yamlPath);
  final edited = _read(editedPath);
  final baseText = basePath == null ? null : _read(basePath);
  final SpecRootDefinition type;
  final SpecYamlContents decoded;
  SpecDocument? base;
  try {
    type = _definitionOf(text);
    decoded = decodeSpecYaml(text, type.tree);
    if (baseText != null) base = decodeSpecYaml(baseText, type.tree).document;
  } on Exception catch (x) {
    e.writeln('DECODE FAILED: $x');
    return 1;
  } on ArgumentError catch (x) {
    e.writeln('DECODE FAILED: ${x.message}');
    return 1;
  }
  final SpecStripMergeResult result;
  try {
    result = SpecStripMerge.merge(
      decoded.document,
      edited,
      model: type.model,
      schema: type.schema,
      rootType: type.rootType,
      options: options,
      currentRevision: specDocumentRevision(text),
      base: base,
      loadBase: (source) {
        final commit = source.commit;
        if (commit == null) return null;
        final then = SpecStripMerge.gitShowFile(commit, yamlPath);
        if (then == null) return null;
        try {
          return type.decode(then);
        } on Exception {
          return null;
        } on ArgumentError {
          return null;
        }
      },
    );
  } on SpecStripUsageError catch (x) {
    throw _Usage(x.message);
  }
  for (final line in result.report) {
    (line.startsWith('MERGED') || line.startsWith('PLACED') ? o : e).writeln(
      line,
    );
  }
  final placed = result.merged.fold<int>(0, (n, m) => n + m.placed.length);
  o.writeln(
    'merge     ${result.merged.length} value(s), $placed placed, '
    '${result.conflicts.length} conflict(s), ${result.refusals.length} '
    'refusal(s)${result.stale ? ' — three-way, the original moved since '
              'the export' : ''}',
  );
  final merged = result.document;
  if (!result.ok || merged == null) {
    o.writeln('merge     nothing written');
    return 1;
  }
  if (result.merged.isEmpty) {
    o.writeln('merge     nothing to merge');
    return 0;
  }
  final MergedYaml newYaml;
  try {
    newYaml = mergedYaml(text, type.tree, decoded, merged, result.merged);
  } on MergedYamlVerificationException catch (x) {
    e.writeln('VERIFY    $x — nothing written');
    return 1;
  }
  o.writeln(
    'yaml      ${newYaml.inPlace ? '${result.merged.length} block scalar(s) '
              'rewritten in place' : 're-encoded (${newYaml.reason})'}',
  );
  if (!write) {
    o.writeln('dry run   nothing written');
    return 0;
  }
  final own = _ownRendition(yamlPath);
  if (own != null &&
      !_renditionMayBeWritten(own, yamlPath, decoded.document, e)) {
    return 2;
  }
  // The staged write: a sibling file, read back, then renamed over the
  // document, so the document is never half written.
  final stage = File('$yamlPath.render.stage')..writeAsStringSync(newYaml.text);
  if (stage.readAsStringSync() != newYaml.text) {
    stage.deleteSync();
    e.writeln('VERIFY    the staged file did not read back — nothing written');
    return 1;
  }
  stage.renameSync(yamlPath);
  o.writeln('written   $yamlPath');
  final rendition = _ownRendition(yamlPath);
  if (rendition != null) {
    final String markdown;
    try {
      markdown = _renderInSet(
        type,
        type.decode(newYaml.text),
        yamlPath,
        _yamlStamp(newYaml.text),
      );
    } on SbpRenderException catch (x) {
      e.writeln('RENDER FAILED: $x');
      return 1;
    }
    File(rendition).writeAsStringSync(markdown);
    o.writeln('rendition $rendition');
  }
  return 0;
}

/// The YAML text a merge writes, and how it was made.
class MergedYaml {
  /// [text], rewritten in place when [inPlace], else re-encoded for
  /// [reason].
  const MergedYaml(this.text, {required this.inPlace, this.reason});

  /// The document's new YAML text.
  final String text;

  /// Whether only the merged values' block scalars changed.
  final bool inPlace;

  /// Why the document had to be re-encoded, when it was.
  final String? reason;
}

/// Thrown when the written YAML does not decode to the merged document.
class MergedYamlVerificationException implements Exception {
  /// The failure, with [message].
  MergedYamlVerificationException(this.message);

  /// What differs.
  final String message;

  @override
  String toString() => message;
}

/// The YAML of [merged]: [yamlText] with the block scalar of each value in
/// [values] rewritten in place (only those lines change), or, when one of
/// them has no literal block scalar (`|`, `|-`, `|+`, with or without an
/// indentation indicator; a plain or quoted scalar), the whole document
/// re-encoded with the
/// model version and review of [decoded]. Either way the text is decoded
/// again and must give [merged], else [MergedYamlVerificationException].
MergedYaml mergedYaml(
  String yamlText,
  SomMetaTree tree,
  SpecYamlContents decoded,
  SpecDocument merged,
  List<SpecStripMergedValue> values,
) {
  String? reason;
  String? text;
  try {
    final located = locateAllValues(yamlText, tree);
    final edits = <ValueEdit>[];
    for (final v in values) {
      final ref = v.ref;
      final field = ref.field;
      final ValueLocation? location;
      if (ref.headline) {
        location = located.headlines[ref.path];
      } else if (field != null) {
        location = (located.formFields[ref.path] ?? const {})[field];
      } else {
        location = located.content[ref.path];
      }
      if (location == null) {
        throw YamlRewriteException(
          ref.label,
          'the document holds no such value yet',
        );
      }
      edits.add(ValueEdit(location, v.text));
    }
    text = rewriteValues(yamlText, edits);
  } on YamlRewriteException catch (x) {
    reason = x.toString();
  } on SpecYamlFormatException catch (x) {
    reason = x.toString();
  }
  text ??= SpecDocumentYaml.encode(
    document: merged,
    tree: tree,
    modelVersion: decoded.modelVersion,
    review: decoded.review,
  );
  final again = SpecDocumentYaml.decode(text, tree);
  if (jsonEncode(again.document.toJson()) != jsonEncode(merged.toJson())) {
    throw MergedYamlVerificationException(
      'the written YAML does not decode to the merged document',
    );
  }
  return MergedYaml(text, inPlace: reason == null, reason: reason);
}

int _importAnswers(List<String> args, IOSink o, IOSink e) {
  final dryRun = _flag(args, '--dry-run');
  final allowOther = _flag(args, '--allow-other-edits');
  final section = _option(args, '--section');
  final prm = _option(args, '--prm');
  final changeItems = _option(args, '--change-items');
  final allowReleased = _flag(args, '--allow-released');
  renditionGuardForce = _flag(args, '--force');
  if (args.length != 2 || args.any((a) => a.startsWith('-'))) throw _Usage();
  final yamlPath = args[0], markdownPath = args[1];
  final SpecChangeContext? changes;
  try {
    changes = specReleaseContext(
      somSpecModel,
      prmPath: prm,
      changeItems: changeItems,
      allowReleased: allowReleased,
    );
  } on SpecReleaseOptionError catch (x) {
    throw _Usage(x.message);
  } on SpecChangeRefusal catch (x) {
    e.writeln('REFUSED   ${x.code.name}: ${x.message}');
    return 2;
  }
  final yamlText = _read(yamlPath);
  final markdown = _read(markdownPath);
  final AnswerImporter importer;
  try {
    final type = _definitionOf(yamlText);
    // Compared with the rendition as it is written: with its set.
    importer = AnswerImporter.forYaml(
      type,
      yamlText,
      allowOtherEdits: allowOther,
      render: (doc) => _renderInSet(type, doc, yamlPath, _yamlStamp(yamlText)),
      section: section,
      changes: changes,
    );
  } on SbpRenderException catch (x) {
    o.writeln('decode    OK');
    e.writeln('RENDER FAILED: $x');
    return 1;
  } on Exception catch (x) {
    e.writeln('DECODE FAILED: $x');
    return 1;
  } on ArgumentError catch (x) {
    e.writeln('DECODE FAILED: ${x.message}');
    return 1;
  }
  o.writeln('decode    OK');
  final ImportPlan plan;
  try {
    plan = importer.plan(markdown);
  } on ImportVerificationException catch (x) {
    e.writeln('VERIFY    $x — nothing written');
    return 1;
  } on YamlRewriteException catch (x) {
    e.writeln('VERIFY    $x — nothing written');
    return 1;
  } on SpecChangeRefusal catch (x) {
    e.writeln('REFUSED   ${x.code.name}: ${x.message}');
    return 2;
  }
  for (final r in plan.rejections) {
    e.writeln('REJECTED  $r');
  }
  for (final reason in plan.refusals) {
    e.writeln('REFUSED   $reason');
  }
  for (final a in plan.answers) {
    o.writeln(a.reportLine);
  }
  for (final v in plan.values) {
    o.writeln(v.reportLine);
  }
  for (final edit in plan.sectionEdits) {
    o.writeln('EDIT      $edit');
  }
  if (plan.isRefused) return 2;
  if (plan.sectionPath != null) {
    o.writeln(
      'import    ${plan.sectionEdits.length} value(s) of section '
      '`${plan.sectionPath}`',
    );
  } else {
    o.writeln(
      'import    ${plan.answers.length} answer(s), '
      '${plan.values.length} other value(s)',
    );
  }
  final doc = plan.newDocument ?? importer.document;
  // What the import leaves out (a section import, a rejected block) is still
  // in the rendition only: compared with the document as imported.
  if (!dryRun && !_renditionMayBeWritten(markdownPath, yamlPath, doc, e)) {
    return 2;
  }
  final validation = importer.type.validate(
    doc,
    markdown: plan.hasChanges ? null : importer.rendition,
  );
  if (dryRun) {
    o.writeln('dry run   nothing written');
  } else {
    if (plan.hasChanges) {
      // A section's edits, and a release's, are encoded whole: the file
      // keeps its own layout wherever its values did not change.
      final newYaml = plan.sectionPath == null && changes == null
          ? plan.newYaml!
          : keepYamlLayout(yamlText, plan.newYaml!, importer.type.tree);
      final file = File(yamlPath)..writeAsStringSync(newYaml);
      if (file.readAsStringSync() != newYaml) {
        file.writeAsStringSync(yamlText);
        e.writeln(
          'VERIFY    $yamlPath did not read back as written — restored',
        );
        return 1;
      }
      o.writeln('written   $yamlPath');
    }
    try {
      File(markdownPath).writeAsStringSync(
        _renderInSet(
          importer.type,
          doc,
          yamlPath,
          _yamlStamp(File(yamlPath).readAsStringSync()),
        ),
      );
    } on SbpRenderException catch (x) {
      e.writeln('RENDER FAILED: $x');
      return 1;
    }
    o.writeln('rendition $markdownPath');
  }
  _report(validation, o, e);
  return validation.isClean ? 0 : 1;
}

int _acceptMarks(List<String> args, IOSink o, IOSink e) {
  final under = _option(args, '--under');
  final write = _flag(args, '--write');
  if (args.length != 1) throw _Usage();
  final text = _read(args[0]);
  final MarksInPlaceResult r;
  try {
    r = acceptMarksInPlace(text, _definitionOf(text).tree, under: under);
  } on MarksSectionNotFound catch (x) {
    e.writeln('$x');
    return 2;
  }
  o.writeln('runtime: applied ${r.applied}, malformed ${r.malformed}');
  if (r.changeMarks > 0) {
    o.writeln(
      'release change marks left as written: ${r.changeMarks} (a review '
      'does not decide them; SOM §11.9.3)',
    );
  }
  if (r.sectionLines != null) {
    o.writeln('section $under: lines ${r.sectionLines}');
  }
  o.writeln('block scalars rewritten: ${r.changedValues}');
  for (final d in r.differences) {
    o.writeln(d);
  }
  o.writeln('value differences vs runtime: ${r.differenceCount}');
  o.writeln('marks left: ${r.marksLeft}');
  if (write && r.verified) {
    File(args[0]).writeAsStringSync(r.text);
    o.writeln('written');
  }
  return r.verified ? 0 : 1;
}

/// The `mark-secondary` check: the secondary prose of a document written in
/// the reading notation, in place.
int _markSecondary(List<String> args, IOSink o, IOSink e) {
  final under = _option(args, '--under');
  final kindNames = _option(args, '--kinds');
  final reflow = _flag(args, '--reflow');
  final all = _flag(args, '--all');
  final write = _flag(args, '--write');
  for (final a in args) {
    if (a.startsWith('-')) throw _Usage('unknown switch `$a`');
  }
  if (args.length != 1) throw _Usage();
  final kinds = <SecondaryKind>{};
  if (kindNames != null) {
    for (final n in kindNames.split(',')) {
      final k = secondaryKindNamed(n.trim());
      if (k == null) {
        throw _Usage(
          'unknown kind `$n`; the kinds are '
          '${SecondaryKind.values.map((k) => k.name).join(', ')}',
        );
      }
      kinds.add(k);
    }
  } else if (!reflow) {
    kinds.addAll(SecondaryKind.values);
  }
  final path = args.single;
  final text = _read(path);
  final MarkSecondaryResult r;
  try {
    r = markSecondaryInPlace(
      text,
      _definitionOf(text).tree,
      kinds: kinds,
      reflow: reflow,
      under: under,
    );
  } on SecondarySectionNotFound catch (x) {
    throw _Usage('$x');
  }
  writeMarkSecondaryReport(r, kinds, o, all: all);
  if (!r.verified) {
    for (final f in r.failures) {
      e.writeln('VERIFY    $f');
    }
    o.writeln('verify    FAILED — nothing written');
    return 1;
  }
  if (r.changedValues == 0) {
    o.writeln('nothing   to mark');
    return 0;
  }
  o.writeln('verify    OK');
  if (!write) {
    o.writeln(
      'dry run   nothing written — ${r.changedValues} value(s) would change',
    );
    return 1;
  }
  final stage = File('$path.mark-secondary.stage')..writeAsStringSync(r.text);
  if (stage.readAsStringSync() != r.text) {
    stage.deleteSync();
    e.writeln('VERIFY    the staged file did not read back — nothing written');
    return 1;
  }
  stage.renameSync(path);
  o.writeln('written   $path — ${r.changedValues} value(s)');
  o.writeln(
    'rendition regenerate it: tomspecs :spec-render $path <rendition.tomspecs.md>',
  );
  return 0;
}

/// Writes the report of a `mark-secondary` run to [o]: per kind the marked
/// count, the candidates and the skips by reason; the changes with a
/// before/after excerpt (ten per kind unless [all]); every candidate; the id
/// families not in the list; the reflowed values.
void writeMarkSecondaryReport(
  MarkSecondaryResult r,
  Set<SecondaryKind> kinds,
  IOSink o, {
  bool all = false,
}) {
  for (final k in SecondaryKind.values) {
    if (!kinds.contains(k)) continue;
    final skips = r.skips[k]!;
    final skipText = skips.isEmpty
        ? 'none'
        : [for (final s in skips.entries) '${s.key} ${s.value}'].join(', ');
    o.writeln(
      '${k.name.padRight(11)} ${r.changesOf(k).length} marked, '
      '${r.candidatesOf(k).length} candidate(s), skipped: $skipText',
    );
  }
  for (final k in SecondaryKind.values) {
    final changes = r.changesOf(k);
    final shown = all ? changes : changes.take(10);
    for (final c in shown) {
      o.writeln('CHANGE    ${k.name} ${c.value} (line ${c.line})');
      o.writeln('  before  ${c.before}');
      o.writeln('  after   ${c.after}');
    }
    if (!all && changes.length > 10) {
      o.writeln(
        '          … ${changes.length - 10} more ${k.name} change(s) (--all '
        'lists them)',
      );
    }
  }
  for (final c in r.candidates) {
    o.writeln(
      'CANDIDATE ${c.kind.name} ${c.reason} ${c.value} (line ${c.line}): '
      '${c.text.replaceAll('\n', '⏎')}',
    );
  }
  if (r.unknownFamilies.isNotEmpty) {
    final families = r.unknownFamilies.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    o.writeln(
      'families  not in the list: '
      '${[for (final f in families) '${f.key} ${f.value}'].join(', ')}',
    );
  }
  for (final f in r.reflows) {
    o.writeln('REFLOW    ${f.value} (line ${f.line}): ${f.lines} lines joined');
  }
  if (r.reflows.isNotEmpty) {
    o.writeln('reflow    ${r.reflows.length} value(s)');
  }
}

int _requiredFields(List<String> args, IOSink o, IOSink e) {
  if (args.length != 1) throw _Usage();
  final r = checkRequiredFields(_read(args[0]), somSpecModelJson);
  for (final m in r.missing) {
    o.writeln('MISSING   $m');
  }
  for (final m in r.badTypes) {
    o.writeln('TYPE      $m');
  }
  for (final m in r.iso25010) {
    o.writeln('ISO25010  $m');
  }
  o.writeln(
    'forms checked ${r.forms} missing ${r.missing.length} bad types '
    '${r.badTypes.length} iso25010 ${r.iso25010.length}',
  );
  return r.isClean ? 0 : 1;
}

int _questionRegister(List<String> args, String? specRoot, IOSink o, IOSink e) {
  final write = _flag(args, '--write');
  if (args.length != 2) throw _Usage();
  final data = _checkData(
    specRootOf(args[0], specRoot),
    'question_register.yaml',
  );
  final file = File(args[1]);
  final index = _read(args[1]);
  final report = checkQuestionRegister(
    _read(args[0]),
    index,
    config: data == null
        ? QuestionRegisterConfig.defaults
        : QuestionRegisterConfig.parse(data),
  );
  var findings = report.findings;
  if (write && report.rewritten != index) {
    file.writeAsStringSync(report.rewritten);
    findings = findings
        .where((f) => !f.startsWith('the status counts'))
        .toList();
    o.writeln('counts    rewritten');
  }
  for (final f in findings) {
    o.writeln('REGISTER  $f');
  }
  if (report.answeredNotApplied.isNotEmpty) {
    o.writeln(
      'answered in the Blueprint, not yet applied: ${report.answeredNotApplied.join(', ')}',
    );
  }
  o.writeln(
    'register  ${report.rows} index rows, ${report.blocks} blocks in the Blueprint, '
    '${report.waiting} waiting (${report.waitingStarred} ★) — ${findings.length} finding(s)',
  );
  return findings.isEmpty ? 0 : 1;
}

int _featureRegister(List<String> args, IOSink o, IOSink e) {
  if (args.length != 1) throw _Usage();
  final report = checkFeatureRegister(_read(args[0]));
  for (final finding in report.findings) {
    o.writeln('FEATURES  $finding');
  }
  o.writeln(
    'features  ${report.features} features, '
    '${report.functionalRequirements} functional requirements, '
    '${report.prototypeFeatures} prototype features — '
    '${report.findings.length} finding(s)',
  );
  return report.findings.isEmpty ? 0 : 1;
}

int _blueprintCoverage(List<String> args, IOSink o, IOSink e) {
  if (args.length != 1) throw _Usage();
  final doc = decodeSpecYaml(
    _read(args[0]),
    specMetaTree('D00SolutionBlueprint'),
  ).document;
  final report = checkBlueprintCoverage(somSpecModel, doc);
  for (final finding in report.findings) {
    o.writeln('COVERAGE  $finding');
  }
  o.writeln(
    'lists     ${report.requirements} requirements in '
    '${report.inScopeItems} in-scope items, ${report.handlers} access '
    'handlers, ${report.operations} operations, ${report.screenActions} '
    'screen actions — ${report.findings.length} finding(s)',
  );
  return report.findings.isEmpty ? 0 : 1;
}

int _projectIdeaCoverage(
  List<String> args,
  String? specRoot,
  IOSink o,
  IOSink e,
) {
  final all = _flag(args, '--all');
  final exclusionsPath = _option(args, '--exclusions');
  if (args.length != 2) throw _Usage();
  final idea = parseProjectIdea(_read(args[0]));
  final sources = requirementSources(_read(args[1]));
  final data = exclusionsPath != null
      ? _read(exclusionsPath)
      : _checkData(specRootOf(args[1], specRoot), 'project_idea_coverage.yaml');
  final exclusions = data == null
      ? <CoverageExclusion>[]
      : parseExclusions(data);
  final report = measureProjectIdeaCoverage(
    idea,
    sources,
    exclusions: exclusions,
  );
  for (final entry in report.entries) {
    if (!all && entry.cls == CoverageClass.covered) continue;
    o.writeln(
      '${entry.cls.name.padRight(9)} ${entry.item.id.padRight(6)} '
      '${entry.item.kind.padRight(11)} ${entry.detail}',
    );
  }
  for (final id in report.unknownExclusions) {
    o.writeln('UNKNOWN   $id — in the exclusion list, not in the Project Idea');
  }
  final kinds = <String, int>{};
  for (final i in idea.items) {
    kinds[i.kind] = (kinds[i.kind] ?? 0) + 1;
  }
  o.writeln(
    'ids       ${idea.items.length} '
    '(${kinds.entries.map((k) => '${k.value} ${k.key}').join(', ')}); '
    '${report.requirements} requirements read',
  );
  o.writeln(
    'coverage  ${[for (final c in CoverageClass.values) '${c.name} ${report.of(c).length}'].join(', ')}',
  );
  return report.of(CoverageClass.uncovered).isEmpty &&
          report.unknownExclusions.isEmpty
      ? 0
      : 1;
}

int _authorization(List<String> args, String? specRoot, IOSink o, IOSink e) {
  // The documents: the files named, else every `*.tomspecs.yaml` in the
  // spec root's `documents/` (a document set, each list read from the
  // document that holds it).
  final files = [...args];
  if (files.isEmpty) {
    if (specRoot == null) throw _Usage();
    final dir = Directory('$specRoot/documents');
    if (dir.existsSync()) {
      files.addAll(
        [
          for (final f in dir.listSync())
            if (f is File && f.path.endsWith('.tomspecs.yaml')) f.path,
        ]..sort(),
      );
    }
    if (files.isEmpty) {
      e.writeln('nothingToCheck: $specRoot/documents holds no *.tomspecs.yaml');
      return 2;
    }
  }
  final root = specRootOf(files.first, specRoot);
  final config = _checkData(root, 'authorization_cross_check.yaml');
  if (config == null) {
    throw _Usage(
      'the role model is the project\'s: $root/checks/authorization_cross_check.yaml',
    );
  }
  final report = crossCheckAuthorizationSet([
    for (final f in files) _read(f),
  ], config);
  if (report.nothingToCheck) {
    // A clean result over nothing would read like a pass.
    e.writeln(
      'nothingToCheck: the input holds none of the lists the checks read '
      '(operations, screens, use cases, roles, entitlements, the role matrix)',
    );
    return 2;
  }
  o.writeln(
    'LISTS ${[for (final x in report.sources.entries) '${x.key} from ${x.value}'].join(', ')}',
  );
  for (final check in CrossCheckReport.checks) {
    final list = report.findings[check]!;
    o.writeln('## $check: ${list.length} finding(s)');
    for (final m in list) {
      o.writeln('  - $m');
    }
  }
  for (final check in CrossCheckReport.warningChecks) {
    final list = report.warnings[check]!;
    o.writeln('## $check: ${list.length} warning(s)');
    for (final m in list) {
      o.writeln('  - $m');
    }
  }
  o.writeln(
    '## C use cases — steps performed by another actor than the '
    'primary one (consistent): ${report.otherActor.length}',
  );
  for (final m in report.otherActor) {
    o.writeln('  - $m');
  }
  o.writeln(
    '## C use cases — steps whose actor waits for an open question '
    '(stated in the step): ${report.pending.length}',
  );
  for (final m in report.pending) {
    o.writeln('  - $m');
  }
  o.writeln(
    'SUMMARY ${{for (final c in CrossCheckReport.checks) c: report.findings[c]!.length}} '
    'warnings ${{for (final c in CrossCheckReport.warningChecks) c: report.warnings[c]!.length}} '
    'operations ${report.operations} screens ${report.screens} use cases ${report.useCases}',
  );
  return report.total == 0 ? 0 : 1;
}

int _coverage(List<String> args, String? specRoot, IOSink o, IOSink e) {
  final tsv = _option(args, '--tsv');
  if (args.length < 2 || args.length > 3) throw _Usage();
  final root = specRootOf(args[1], specRoot);
  final rows = _checkData(root, 'coverage_rows.yaml');
  final reasons = _checkData(root, 'coverage_reasons.yaml');
  if (rows == null || reasons == null) {
    throw _Usage(
      "the rows and reasons are the project's: $root/checks/coverage_rows.yaml "
      'and coverage_reasons.yaml',
    );
  }
  final report = measureCoverage(
    sampleYaml: _read(args[0]),
    metaJson: somSpecModelJson,
    blueprintYaml: _read(args[1]),
    oldBlueprintYaml: args.length == 3 ? _read(args[2]) : null,
    rowsYaml: rows,
    reasonsYaml: reasons,
  );
  o.write(report.render());
  if (tsv != null) File(tsv).writeAsStringSync(report.renderTsv());
  return 0;
}

/// The versions of the document at [path] in git, oldest first, with the
/// working tree last when it differs from the last commit; null when the file
/// is not under git.
List<FremHistoryVersion>? fremGitHistory(String path) {
  final file = File(path).absolute;
  final dir = file.parent.path;
  final name = file.uri.pathSegments.last;
  ProcessResult git(List<String> a, {String? cwd}) =>
      Process.runSync('git', a, workingDirectory: cwd ?? dir);
  final top = git(['rev-parse', '--show-toplevel']);
  if (top.exitCode != 0) return null;
  final topDir = '${top.stdout}'.trim();
  final log = git([
    'log',
    '--follow',
    '--format=%x01%H',
    '--name-only',
    '--',
    name,
  ]);
  if (log.exitCode != 0) return null;
  final commits = <(String, String)>[];
  for (final block in '${log.stdout}'.split('\x01').skip(1)) {
    final lines = block
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.length < 2) continue;
    commits.add((lines.first, lines.last));
  }
  if (commits.isEmpty) return null;
  final versions = <FremHistoryVersion>[];
  for (final (hash, repoPath) in commits.reversed) {
    final show = git(['show', '$hash:$repoPath'], cwd: topDir);
    if (show.exitCode != 0) continue;
    versions.add(FremHistoryVersion(hash, '${show.stdout}'));
  }
  final current = file.readAsStringSync();
  if (versions.isEmpty || versions.last.text != current) {
    versions.add(FremHistoryVersion('working tree', current));
  }
  return versions;
}

int _fillFrem(List<String> args, IOSink o, IOSink e) {
  final dryRun = _flag(args, '--dry-run');
  renditionGuardForce = _flag(args, '--force');
  final rendition = _option(args, '--rendition');
  if (args.length != 1 || args.first.startsWith('-')) throw _Usage();
  final path = args.first;
  final text = _read(path);
  final history = fremGitHistory(path);
  if (history == null) {
    throw _Usage('$path is not a committed file of a git repository');
  }
  final SpecRootDefinition type;
  final FremFillPlan plan;
  try {
    type = _definitionOf(text);
    plan = planFremFill(history, type.tree);
  } on FremFillVerificationException catch (x) {
    e.writeln('VERIFY    $x — nothing written');
    return 1;
  } on Exception catch (x) {
    e.writeln('DECODE FAILED: $x');
    return 1;
  } on ArgumentError catch (x) {
    e.writeln('DECODE FAILED: ${x.message}');
    return 1;
  }
  for (final f in plan.fills) {
    o.writeln(f.reportLine);
  }
  for (final finding in plan.findings) {
    o.writeln(finding);
  }
  o.writeln(
    'fill-frem ${history.length} version(s), ${plan.fills.length} '
    'requirement(s), ${plan.changed.length} to change'
    '${plan.newText == null
        ? ''
        : plan.inPlace
        ? ' (in place)'
        : ' (re-encoded)'}'
    ' — ${plan.findings.length} finding(s)',
  );
  final newText = plan.newText;
  if (newText != null) {
    if (dryRun) {
      o.writeln('dry run   nothing written');
    } else {
      if (rendition != null &&
          !_renditionMayBeWritten(rendition, path, type.decode(text), e)) {
        return 2;
      }
      // The staged write: a sibling file, read back, then renamed over the
      // document, so the document is never half written.
      final stage = File('$path.fill-frem.stage')..writeAsStringSync(newText);
      if (stage.readAsStringSync() != newText) {
        stage.deleteSync();
        e.writeln(
          'VERIFY    the staged file did not read back — nothing written',
        );
        return 1;
      }
      stage.renameSync(path);
      o.writeln('written   $path');
      if (rendition != null) {
        final doc = type.decode(newText);
        File(
          rendition,
        ).writeAsStringSync(_renderInSet(type, doc, path, _yamlStamp(newText)));
        o.writeln('rendition $rendition');
      }
    }
  }
  return plan.findings.isEmpty ? 0 : 1;
}

int _textReferences(List<String> args, String? specRoot, IOSink o, IOSink e) {
  final json = _flag(args, '--json');
  if (args.isEmpty) throw _Usage();
  final docs = <String, SpecDocument>{};
  for (final path in args) {
    final text = _read(path);
    try {
      docs[p.basename(path)] = _decodeDocument(text);
    } on Exception catch (x) {
      e.writeln('DECODE FAILED: $path: $x');
      return 1;
    } on ArgumentError catch (x) {
      e.writeln('DECODE FAILED: $path: ${x.message}');
      return 1;
    }
  }
  final data = _checkData(
    specRootOf(args.first, specRoot),
    'text_references.yaml',
  );
  final TextReferencesConfig config;
  try {
    config = data == null
        ? TextReferencesConfig()
        : TextReferencesConfig.parse(data);
  } on FormatException catch (x) {
    throw _Usage(x.message);
  }
  final report = checkTextReferences(somSpecModel, docs, config: config);
  if (json) {
    o.writeln(
      const JsonEncoder.withIndent('  ').convert({
        'format': 'spec-text-references',
        'values': report.values,
        'identifiers': report.identifiers,
        'counts': report.counts,
        'warnings': [for (final w in report.warnings) w.toJson()],
      }),
    );
    return 0;
  }
  for (final w in report.warnings) {
    o.writeln('WARNING   $w');
  }
  o.writeln(
    'texts     ${report.values} values, ${report.identifiers} code-span '
    'identifiers — ${report.warnings.length} warning(s) '
    '${report.counts}',
  );
  return 0;
}

int _operations(List<String> args, IOSink o, IOSink e) {
  final json = _flag(args, '--json');
  if (args.isEmpty) throw _Usage();
  final docs = <String, SpecDocument>{};
  for (final path in args) {
    final text = _read(path);
    try {
      docs[p.basename(path)] = _decodeDocument(text);
    } on Exception catch (x) {
      e.writeln('DECODE FAILED: $path: $x');
      return 1;
    } on ArgumentError catch (x) {
      e.writeln('DECODE FAILED: $path: ${x.message}');
      return 1;
    }
  }
  final report = checkOperations(somSpecModel, docs);
  final code = report.errors.isEmpty ? 0 : 1;
  if (json) {
    o.writeln(
      const JsonEncoder.withIndent('  ').convert({
        'format': 'spec-operations',
        'operations': report.operations,
        'screens': report.screens,
        'twins': report.twins,
        'counts': report.counts,
        'findings': [for (final f in report.findings) f.toJson()],
      }),
    );
    return code;
  }
  for (final f in report.findings) {
    o.writeln('${f.isWarning ? 'WARNING ' : 'FINDING '}  $f');
  }
  o.writeln(
    'operations ${report.operations} operations, ${report.screens} screens '
    'with a primary action, ${report.twins} business-object twins — '
    '${report.errors.length} finding(s), ${report.warnings.length} '
    'warning(s) ${report.counts}',
  );
  return code;
}

int _dataModel(List<String> args, IOSink o, IOSink e) {
  final json = _flag(args, '--json');
  if (args.isEmpty) throw _Usage();
  final docs = <String, SpecDocument>{};
  for (final path in args) {
    final text = _read(path);
    try {
      docs[p.basename(path)] = _decodeDocument(text);
    } on Exception catch (x) {
      e.writeln('DECODE FAILED: $path: $x');
      return 1;
    } on ArgumentError catch (x) {
      e.writeln('DECODE FAILED: $path: ${x.message}');
      return 1;
    }
  }
  final report = checkDataModel(somSpecModel, docs);
  final code = report.errors.isEmpty ? 0 : 1;
  if (json) {
    o.writeln(
      const JsonEncoder.withIndent('  ').convert({
        'format': 'spec-data-model',
        'entities': report.entities,
        'relationships': report.relationships,
        'businessObjects': report.businessObjects,
        'counts': report.counts,
        'findings': [for (final f in report.findings) f.toJson()],
      }),
    );
    return code;
  }
  for (final f in report.findings) {
    o.writeln('${f.isWarning ? 'WARNING ' : 'FINDING '}  $f');
  }
  o.writeln(
    'data model ${report.entities} entities, ${report.relationships} '
    'relationships, ${report.businessObjects} business objects — '
    '${report.errors.length} finding(s), ${report.warnings.length} '
    'warning(s) ${report.counts}',
  );
  return code;
}

int _messageKeys(List<String> args, IOSink o, IOSink e) {
  final json = _flag(args, '--json');
  if (args.isEmpty) throw _Usage();
  final docs = <String, SpecDocument>{};
  for (final path in args) {
    final text = _read(path);
    try {
      docs[p.basename(path)] = _decodeDocument(text);
    } on Exception catch (x) {
      e.writeln('DECODE FAILED: $path: $x');
      return 1;
    } on ArgumentError catch (x) {
      e.writeln('DECODE FAILED: $path: ${x.message}');
      return 1;
    }
  }
  final report = checkMessageKeys(somSpecModel, docs);
  final code = report.findings.isEmpty ? 0 : 1;
  if (json) {
    o.writeln(
      const JsonEncoder.withIndent('  ').convert({
        'format': 'spec-message-keys',
        'keys': report.keys,
        'references': report.references,
        'counts': report.counts,
        'findings': [for (final f in report.findings) f.toJson()],
      }),
    );
    return code;
  }
  for (final f in report.findings) {
    o.writeln('FINDING   $f');
  }
  o.writeln(
    'keys      ${report.keys} keys, ${report.references} places naming a '
    'key — ${report.findings.length} finding(s) ${report.counts}',
  );
  return code;
}

int _specUsage(List<String> args, String? specRoot, IOSink o, IOSink e) {
  final json = _flag(args, '--json');
  if (args.isEmpty) throw _Usage();
  final docs = <String, SpecDocument>{};
  for (final path in args) {
    final text = _read(path);
    try {
      docs[p.basename(path)] = _decodeDocument(text);
    } on Exception catch (x) {
      e.writeln('DECODE FAILED: $path: $x');
      return 1;
    } on ArgumentError catch (x) {
      e.writeln('DECODE FAILED: $path: ${x.message}');
      return 1;
    }
  }
  final data = _checkData(
    specRootOf(args.first, specRoot),
    'usage_exceptions.yaml',
  );
  final List<UsageException> exceptions;
  try {
    exceptions = data == null ? const [] : UsageException.parse(data);
  } on FormatException catch (x) {
    throw _Usage(x.message);
  }
  final report = checkUsage(somSpecModel, docs, exceptions: exceptions);
  if (json) {
    o.writeln(
      const JsonEncoder.withIndent('  ').convert({
        'format': 'spec-usage',
        'entries': report.entries,
        'counts': report.counts,
        'warnings': [for (final w in report.warnings) w.toJson()],
        'quieted': report.quieted.length,
        'unusedExceptions': [
          for (final x in report.unused) {'code': x.code, 'entry': x.entry},
        ],
      }),
    );
    return 0;
  }
  for (final w in report.warnings) {
    o.writeln('WARNING   $w');
  }
  for (final x in report.unused) {
    o.writeln(
      'STALE     usage_exceptions.yaml: ${x.code} ${x.entry} matches no lead',
    );
  }
  o.writeln(
    'usage     ${report.warnings.length} warning(s) ${report.counts}, '
    '${report.quieted.length} quieted by exceptions, '
    '${report.unused.length} stale exception(s)',
  );
  return 0;
}

int _inventory(List<String> args, IOSink o, IOSink e) {
  final out = _option(args, '--out');
  final json = _flag(args, '--json');
  if (args.isEmpty) throw _Usage();
  final docs = <String, SpecDocument>{};
  for (final path in args) {
    final text = _read(path);
    try {
      docs[p.basename(path)] = _decodeDocument(text);
    } on Exception catch (x) {
      e.writeln('DECODE FAILED: $path: $x');
      return 1;
    } on ArgumentError catch (x) {
      e.writeln('DECODE FAILED: $path: ${x.message}');
      return 1;
    }
  }
  final inventory = buildInventory(somSpecModel, docs);
  if (json) {
    o.writeln(
      const JsonEncoder.withIndent('  ').convert({
        'format': 'spec-inventory',
        'documents': inventory.documents,
        'kinds': {
          for (final k in inventoryKinds)
            k.key: [
              for (final x
                  in inventory.entries[k.key] ?? const <InventoryEntry>[])
                x.toJson(),
            ],
        },
      }),
    );
    return 0;
  }
  final markdown = inventory.toMarkdown();
  if (out == null) {
    o.write(markdown);
    return 0;
  }
  File(out)
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(markdown);
  o.writeln(
    'inventory ${inventory.entries.values.fold(0, (n, l) => n + l.length)} '
    'entries, ${inventory.leads} lead(s) -> $out',
  );
  return 0;
}
