/// The fixture snapshot: the selection (`fixture_selection.yaml`) read, each
/// chosen file scrubbed into `fixtures/<model>/<concept>/`, and the manifest
/// `fixtures/snapshot.json` written beside them.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import 'identities.dart';
import 'json_scrubber.dart';
import 'yaml_scrubber.dart';

/// The manifest's file name in the fixtures folder.
const String snapshotManifest = 'snapshot.json';

/// The token in a source path that stands for this machine's host name.
const String hostToken = '{host}';

/// This machine's host name as the machine-local files of `_ai` carry it:
/// the short host name, lower case.
String localHostToken() => Platform.localHostname.split('.').first.toLowerCase();

/// One chosen file: its [source] relative to the Tom root (with [hostToken]
/// for this machine's host name) and its [target] relative to the fixtures
/// folder (`<model>/<concept>/<name>`).
class SelectionEntry {
  /// Creates an entry.
  const SelectionEntry(this.source, this.target);

  /// The real file, relative to the Tom root, with `/`.
  final String source;

  /// The fixture, relative to `fixtures/`, with `/`.
  final String target;

  /// `yaml` or `json`, from the target's extension.
  String get format => target.endsWith('.json') ? 'json' : 'yaml';
}

/// The selection: the free-text keys, the keys holding a mapping of free text, and the chosen files.
class Selection {
  /// Creates a selection.
  const Selection(this.freeTextKeys, this.entries, {this.freeTextMappings = const {}});

  /// Reads the selection file's [text]; throws [FormatException] when an
  /// entry is malformed or two entries share a target.
  factory Selection.parse(String text) {
    final doc = loadYaml(text);
    if (doc is! Map || doc['files'] is! List || doc['freeTextKeys'] is! List) {
      throw const FormatException('the selection needs freeTextKeys and files lists');
    }
    final entries = <SelectionEntry>[];
    final targets = <String>{};
    for (final f in doc['files'] as List) {
      if (f is! Map || f['source'] is! String || f['target'] is! String) {
        throw FormatException('a files entry needs source and target: $f');
      }
      final target = f['target'] as String;
      if (target.split('/').length != 3 || !RegExp(r'\.(ya?ml|json)$').hasMatch(target)) {
        throw FormatException('target $target is not <model>/<concept>/<name>.yaml|.json');
      }
      if (!targets.add(target)) throw FormatException('target $target is chosen twice');
      entries.add(SelectionEntry(f['source'] as String, target));
    }
    final mappings = doc['freeTextMappings'];
    if (mappings != null && mappings is! List) throw const FormatException('freeTextMappings is a list of keys');
    return Selection(
      {for (final k in doc['freeTextKeys'] as List) '$k'},
      entries,
      freeTextMappings: {for (final k in (mappings as List?) ?? const []) '$k'},
    );
  }

  /// The free-text keys: their values get the same shape.
  final Set<String> freeTextKeys;

  /// Keys whose value is a mapping of free text (every value below them gets the same shape), e.g. a prompt panel's
  /// `slots` keyed by number.
  final Set<String> freeTextMappings;

  /// The chosen files, in order.
  final List<SelectionEntry> entries;
}

/// What a snapshot run did.
class SnapshotReport {
  /// The targets written (new or changed).
  final List<String> written = [];

  /// The targets whose content was already the same.
  final List<String> unchanged = [];

  /// With `check`: the targets that differ from a fresh run.
  final List<String> stale = [];

  /// Sources missing and files whose structure the scrub would change.
  final List<String> problems = [];

  /// Whether nothing failed (and, with `check`, nothing is stale).
  bool get ok => problems.isEmpty && stale.isEmpty;
}

/// Scrubs one file's [text] in [format] (`yaml` or `json`); for YAML the
/// structure check's differences go to [problems].
String scrubFile(
  String text,
  String format,
  Set<String> freeTextKeys,
  Identities identities,
  List<String> problems, {
  Set<String> freeTextMappings = const {},
}) {
  if (format == 'json') return scrubJson(text, freeTextKeys, identities, freeTextMappings: freeTextMappings);
  final scrubbed = scrubYaml(text, freeTextKeys, identities, freeTextMappings: freeTextMappings);
  problems.addAll(checkYamlStructure(text, scrubbed, identities));
  return scrubbed;
}

/// Takes the snapshot of [selection] from the Tom root [root] into
/// [fixturesDir] ([host] replaces [hostToken] in the sources, default this
/// machine's); with [check], writes nothing and reports the targets that
/// differ from a fresh run as stale.
SnapshotReport takeSnapshot({
  required String root,
  required String fixturesDir,
  required Selection selection,
  required Identities identities,
  bool check = false,
  String? host,
}) {
  final hostName = host ?? localHostToken();
  final report = SnapshotReport();
  final outputs = <String, String>{};
  for (final e in selection.entries) {
    final source = File(p.join(root, e.source.replaceAll(hostToken, hostName)));
    if (!source.existsSync()) {
      report.problems.add('${e.target}: no source ${identities.apply(e.source)}');
      continue;
    }
    final problems = <String>[];
    final text = utf8.decode(source.readAsBytesSync());
    final scrubbed = scrubFile(
      text,
      e.format,
      selection.freeTextKeys,
      identities,
      problems,
      freeTextMappings: selection.freeTextMappings,
    );
    if (problems.isNotEmpty) {
      report.problems.addAll(problems.map((x) => '${e.target}: $x'));
      continue;
    }
    outputs[e.target] = scrubbed;
  }
  outputs[snapshotManifest] = _manifest(selection, identities);
  for (final MapEntry(key: target, value: content) in outputs.entries) {
    final file = File(p.join(fixturesDir, target));
    final same = file.existsSync() && utf8.decode(file.readAsBytesSync()) == content;
    if (same) {
      report.unchanged.add(target);
    } else if (check) {
      report.stale.add(target);
    } else {
      file.parent.createSync(recursive: true);
      file.writeAsBytesSync(utf8.encode(content));
      report.written.add(target);
    }
  }
  return report;
}

String _manifest(Selection selection, Identities identities) {
  final files = [
    for (final e in selection.entries) {'target': e.target, 'source': identities.apply(e.source), 'format': e.format},
  ];
  return '${const JsonEncoder.withIndent('  ').convert({r'$comment': 'Written by aiomscrub snapshot (tom_aiom_conformance/tool) from fixture_selection.yaml. Do not edit.', 'files': files})}\n';
}
