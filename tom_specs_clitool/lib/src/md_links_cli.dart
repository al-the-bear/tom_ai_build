/// `tomspecs :md-links` and `tomspecs :md-relink`: the links between Markdown
/// files, listed, and moved with the documents they point at.
///
/// A document set's renditions link each other by file name alone, because
/// the documents of a set lie in one folder (`tom_specs_model_rules.md` §9.7).
/// A copy of a rendition kept elsewhere — a step folder's copy of the round,
/// a review folder — reaches the others only once its links carry the path to
/// them. `:md-links` lists the links of a set of files, the ones that do not
/// resolve marked, so a move can be planned; `:md-relink` rewrites links by a
/// mapping, so a moved or copied document links again:
///
/// * `<name>=<location>` — every link to a file named `<name>`, wherever it
///   points now, goes to `<location>`;
/// * `<old-location>/<name>=<location>` — only the links that resolve to the
///   file `<old-location>/<name>` go to `<location>`, so two versions of one
///   document (the copy of a round, the document of record) are moved apart.
///
/// Locations are paths as given on the command line (relative to the working
/// directory, or absolute); each rewritten link is written relative to the
/// file that holds it. The anchor (`#…`) is kept. Only inline links to local
/// files are read: `[text](target)`, not a URL, not a bare `#anchor`, not
/// inside fenced code.
library;

import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:path/path.dart' as p;

/// One inline link to a local file.
class MdLink {
  /// The file holding the link.
  final String file;

  /// Its 1-based line.
  final int line;

  /// The link target as written, without the anchor.
  final String target;

  /// The anchor (without `#`), or null.
  final String? anchor;

  /// The file the target resolves to, from the holding file's folder.
  final String resolved;

  /// Why the link does not resolve (`noFile`, `noAnchor`), or null.
  final String? dead;

  /// All parts are known where a link is read.
  const MdLink({
    required this.file,
    required this.line,
    required this.target,
    required this.anchor,
    required this.resolved,
    required this.dead,
  });

  /// The JSON form of `:md-links --json`.
  Map<String, Object?> toJson() => {
    'file': file,
    'line': line,
    'target': target,
    'anchor': ?anchor,
    'resolved': resolved,
    'dead': ?dead,
  };
}

final RegExp _inlineLink = RegExp(r'\]\(([^()\s]+)\)');
final RegExp _fence = RegExp(r'^\s{0,3}(```|~~~)');
final RegExp _htmlAnchor = RegExp(r'<a id="([^"]+)"></a>');
final RegExp _heading = RegExp(r'^#{1,6}\s+(.*)$');

/// Whether [target] names a local file (no scheme, no bare anchor).
bool _isLocal(String target) =>
    target.isNotEmpty &&
    !target.startsWith('#') &&
    !RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:').hasMatch(target) &&
    !target.startsWith('/');

/// The anchors of a Markdown text: every `<a id>` and every heading's slug
/// (lower case, punctuation dropped, spaces as `-`).
Set<String> markdownAnchors(String text) {
  final out = <String>{};
  var inFence = false;
  for (final line in const LineSplitter().convert(text)) {
    if (_fence.hasMatch(line)) {
      inFence = !inFence;
      continue;
    }
    if (inFence) continue;
    for (final m in _htmlAnchor.allMatches(line)) {
      out.add(m.group(1)!);
    }
    final h = _heading.firstMatch(line);
    if (h != null) {
      final title = h
          .group(1)!
          .replaceAll(RegExp(r'<!--.*?-->'), '')
          .replaceAll(RegExp(r'<[^>]+>'), '')
          .trim()
          .toLowerCase();
      out.add(
        title
            .replaceAll(RegExp(r'[^\p{L}\p{N}\s_-]', unicode: true), '')
            .replaceAll(RegExp(r'\s'), '-'),
      );
    }
  }
  return out;
}

/// The inline links to local files in [file], each checked against the file
/// it resolves to.
List<MdLink> readMdLinks(File file, {Map<String, Set<String>>? anchorCache}) {
  final cache = anchorCache ?? <String, Set<String>>{};
  Set<String>? anchorsOf(String path) {
    final f = File(path);
    if (!f.existsSync()) return null;
    return cache.putIfAbsent(
      p.normalize(f.absolute.path),
      () => markdownAnchors(f.readAsStringSync()),
    );
  }

  final out = <MdLink>[];
  var inFence = false;
  final lines = const LineSplitter().convert(file.readAsStringSync());
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (_fence.hasMatch(line)) {
      inFence = !inFence;
      continue;
    }
    if (inFence) continue;
    for (final m in _inlineLink.allMatches(
      line.replaceAll(RegExp('`[^`]*`'), ''),
    )) {
      final raw = m.group(1)!;
      if (!_isLocal(raw)) continue;
      final hash = raw.indexOf('#');
      final target = hash < 0 ? raw : raw.substring(0, hash);
      final anchor = hash < 0 ? null : raw.substring(hash + 1);
      final resolved = p.normalize(
        p.join(file.parent.path, _decodedTarget(target)),
      );
      String? dead;
      if (!File(resolved).existsSync() && !Directory(resolved).existsSync()) {
        dead = 'noFile';
      } else if (anchor != null &&
          anchor.isNotEmpty &&
          resolved.endsWith('.md') &&
          !(anchorsOf(resolved)?.contains(anchor) ?? false)) {
        dead = 'noAnchor';
      }
      out.add(
        MdLink(
          file: file.path,
          line: i + 1,
          target: target,
          anchor: anchor,
          resolved: resolved,
          dead: dead,
        ),
      );
    }
  }
  return out;
}

/// The Markdown files [paths] name: a file as given, a folder's `*.md`
/// files below it, sorted.
List<File> markdownFiles(List<String> paths) {
  final out = <String>{};
  for (final path in paths) {
    if (FileSystemEntity.isDirectorySync(path)) {
      for (final e in Directory(path).listSync(recursive: true)) {
        if (e is File && e.path.endsWith('.md')) out.add(e.path);
      }
    } else {
      out.add(path);
    }
  }
  return [for (final f in out.toList()..sort()) File(f)];
}

/// One mapping of `:md-relink`.
class MdRelinkMapping {
  /// The file name links are matched by.
  final String name;

  /// The file a link must resolve to (normalised, absolute), or null to match
  /// every link to [name].
  final String? from;

  /// Where the links go (normalised, absolute).
  final String to;

  const MdRelinkMapping._(this.name, this.from, this.to);

  /// Reads `<name>=<location>` or `<old-location>/<name>=<location>`.
  factory MdRelinkMapping.parse(String spec) {
    final eq = spec.indexOf('=');
    if (eq <= 0 || eq == spec.length - 1) {
      throw FormatException('a mapping is <name>=<location>: $spec');
    }
    final left = spec.substring(0, eq), right = spec.substring(eq + 1);
    String abs(String s) => p.normalize(File(s).absolute.path);
    return MdRelinkMapping._(
      p.basename(left),
      left.contains('/') ? abs(left) : null,
      abs(right),
    );
  }

  /// The mapping of one moved file or folder: every link resolving to
  /// [from] goes to [to] (both read from the working directory, or
  /// absolute).
  factory MdRelinkMapping.move(String from, String to) {
    String abs(String s) => p.normalize(File(s).absolute.path);
    return MdRelinkMapping._(p.basename(from), abs(from), abs(to));
  }

  /// Whether [link] is one this mapping moves.
  bool matches(MdLink link) =>
      p.basename(link.target) == name &&
      (from == null || p.normalize(File(link.resolved).absolute.path) == from);
}

/// One link [relinkMarkdown] rewrote: its 1-based line, the target as it
/// was written and as it is now (anchors not included).
typedef MdRelinked = ({int line, String from, String to});

/// [text] of [file] with the links [mappings] move rewritten, and how many.
///
/// A target is matched decoded (`%20` read as a space); a rewritten target
/// keeps the original's spelling of spaces and its trailing `/`. Each
/// rewrite is added to [changes] when given.
///
/// Links are resolved from [file]'s folder. With [movedTo] they are written
/// relative to that file's folder instead: [text] is what [file] holds, and
/// the text returned is for [movedTo], the place it moves to.
(String, int) relinkMarkdown(
  File file,
  String text,
  List<MdRelinkMapping> mappings, {
  List<MdRelinked>? changes,
  File? movedTo,
}) {
  final writtenFrom = p.normalize((movedTo ?? file).parent.absolute.path);
  var count = 0;
  var inFence = false;
  final lines = text.split('\n');
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (_fence.hasMatch(line)) {
      inFence = !inFence;
      continue;
    }
    if (inFence) continue;
    lines[i] = line.replaceAllMapped(_inlineLink, (m) {
      final raw = m.group(1)!;
      if (!_isLocal(raw)) return m.group(0)!;
      final hash = raw.indexOf('#');
      final target = hash < 0 ? raw : raw.substring(0, hash);
      final rest = hash < 0 ? '' : raw.substring(hash);
      final decoded = _decodedTarget(target);
      final link = MdLink(
        file: file.path,
        line: i + 1,
        target: decoded,
        anchor: null,
        resolved: p.normalize(p.join(file.parent.path, decoded)),
        dead: null,
      );
      for (final map in mappings) {
        if (!map.matches(link)) continue;
        final rel = p.relative(map.to, from: writtenFrom);
        if (rel == p.normalize(decoded)) return m.group(0)!;
        var written = p.posix.joinAll(p.split(rel));
        if (target.contains('%')) written = written.replaceAll(' ', '%20');
        if (target.endsWith('/') && !written.endsWith('/')) written += '/';
        if (written == target) return m.group(0)!;
        count++;
        changes?.add((line: i + 1, from: target, to: written));
        return ']($written$rest)';
      }
      return m.group(0)!;
    });
  }
  return (lines.join('\n'), count);
}

/// [target] with its percent escapes decoded; as written when it has a `%`
/// that is no escape.
String _decodedTarget(String target) {
  try {
    return Uri.decodeFull(target);
  } on ArgumentError {
    return target;
  }
}

/// The options of `:md-links`.
ArgParser mdLinksParser() => ArgParser()
  ..addFlag(
    'dead',
    help: 'List only the links that do not resolve (exit 1 when there are).',
    negatable: false,
  )
  ..addFlag('json', help: 'Print the links as JSON.', negatable: false)
  ..addFlag('help', abbr: 'h', help: 'Show this help.', negatable: false);

/// Runs `tomspecs :md-links <file|folder>...`.
Future<int> runMdLinks(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) async {
  final o = out ?? stdout, e = err ?? stderr;
  final parser = mdLinksParser();
  final ArgResults r;
  try {
    r = parser.parse(arguments);
  } on FormatException catch (x) {
    e.writeln('md-links: ${x.message}');
    return 2;
  }
  if (r.flag('help') || r.rest.isEmpty) {
    o
      ..writeln(
        'Usage: tomspecs :md-links <file.md|folder>... [--dead] [--json]',
      )
      ..writeln(parser.usage);
    return r.rest.isEmpty && !r.flag('help') ? 2 : 0;
  }
  final cache = <String, Set<String>>{};
  final links = [
    for (final f in markdownFiles(r.rest))
      ...readMdLinks(f, anchorCache: cache),
  ];
  final shown = r.flag('dead')
      ? links.where((l) => l.dead != null).toList()
      : links;
  if (r.flag('json')) {
    o.writeln(
      const JsonEncoder.withIndent('  ').convert({
        'links': [for (final l in shown) l.toJson()],
      }),
    );
  } else {
    for (final l in shown) {
      final a = l.anchor == null ? '' : '#${l.anchor}';
      o.writeln(
        '${l.dead == null ? 'OK  ' : 'DEAD'}  ${l.file}:${l.line}  '
        '${l.target}$a${l.dead == null ? '' : '  (${l.dead})'}',
      );
    }
    final dead = links.where((l) => l.dead != null).length;
    o.writeln('md-links: ${links.length} link(s), $dead dead');
  }
  return r.flag('dead') && shown.isNotEmpty ? 1 : 0;
}

/// The options of `:md-relink`.
ArgParser mdRelinkParser() => ArgParser()
  ..addMultiOption(
    'map',
    help:
        '<name>=<location> or <old-location>/<name>=<location>; repeatable. '
        'Both locations are paths read from the working directory, not from '
        'the file being relinked: run from the workspace root, write '
        'tom_uam/tom_specs/documents/<name>, not ../../documents/<name>.',
    valueHelp: 'mapping',
    splitCommas: false,
  )
  ..addFlag(
    'dry-run',
    help: 'Report what would change, write nothing.',
    negatable: false,
  )
  ..addFlag('help', abbr: 'h', help: 'Show this help.', negatable: false);

/// Runs `tomspecs :md-relink --map … <file|folder>...`.
Future<int> runMdRelink(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) async {
  final o = out ?? stdout, e = err ?? stderr;
  final parser = mdRelinkParser();
  final ArgResults r;
  final List<MdRelinkMapping> mappings;
  try {
    r = parser.parse(arguments);
    mappings = [for (final m in r.multiOption('map')) MdRelinkMapping.parse(m)];
  } on FormatException catch (x) {
    e.writeln('md-relink: ${x.message}');
    return 2;
  }
  if (r.flag('help') || r.rest.isEmpty || mappings.isEmpty) {
    o
      ..writeln(
        'Usage: tomspecs :md-relink --map <mapping>... <file.md|folder>... '
        '[--dry-run]',
      )
      ..writeln(parser.usage);
    return r.flag('help') ? 0 : 2;
  }
  var total = 0, files = 0;
  for (final f in markdownFiles(r.rest)) {
    final text = f.readAsStringSync();
    final (next, n) = relinkMarkdown(f, text, mappings);
    if (n == 0) continue;
    total += n;
    files++;
    o.writeln(
      '${r.flag('dry-run') ? 'would move' : 'moved'}  $n link(s)  ${f.path}',
    );
    if (!r.flag('dry-run')) f.writeAsStringSync(next);
  }
  o.writeln(
    'md-relink: $total link(s) in $files file(s)'
    '${r.flag('dry-run') ? ', dry run, nothing written' : ''}',
  );
  return 0;
}
