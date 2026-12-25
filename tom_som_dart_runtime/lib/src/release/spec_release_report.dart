/// A release's change report (BP-9, `tom_specs_release_cycles.md`
/// §RCY-MRK-REP): the round reports of the release in order, the
/// base-to-release report, the check that every change from the base is
/// covered by some round report, and the index naming the files.
///
/// [releaseReport] is pure: the round reports (as texts, in the order the
/// caller found them), the base's and the release's documents and what part
/// two — the generated artefacts, which need git — covers are given to it.
/// Finding and ordering the reports, reading the base, writing the folder and
/// part two itself are the caller's (`tomspecs :spec-release-report`).
library;

import '../spec_document.dart';
import '../spec_json_schema.dart';
import '../spec_model.dart';
import 'spec_diff.dart';
import 'spec_round_end.dart';
import 'spec_section_history.dart';

/// The DocSpecs schema of a release report's index: `change-report/1.1`,
/// which adds the release's index (`Kind: release`) to `change-report/1.0`.
/// The index and the base-to-release report a release report writes declare
/// it alike — `change-report/1.2` ([kChangeReportPlanningDocSpec]) when the
/// base-to-release report lists planning writes — so the report's files carry
/// one stamp.
const String kReleaseReportIndexDocSpec = 'change-report/1.1';

/// Whether [path] lies in the release document's own facts (`PRM/release`),
/// which the release tools write (`:spec-release-create`, the release's
/// status at R4) and no round covers.
bool _isReleaseFact(String path) =>
    path == 'PRM/release' || path.startsWith('PRM/release/');

/// One change from the base that no round report covers (`escapedChange`).
class SpecEscapedChange {
  /// The change, as the base-to-release report lists it.
  final SpecRoundChange change;

  /// Creates a finding.
  const SpecEscapedChange(this.change);

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'code': 'escapedChange',
    'document': change.document,
    'path': change.change.path,
    'field': change.change.field,
    'kind': change.change.kind.name,
    'what': change.change.what.name,
    'message':
        'the ${change.change.kind.name} ${change.change.what.name} at '
        '${change.change.path}'
        '${change.change.field == null ? '' : ' (${change.change.field})'} '
        'in ${change.document} is in no round report',
  };
}

/// One part of the generated artefacts (part two) as the caller rendered
/// it: `extracts`, `ir`, `code`, `tests`.
class SpecReleaseArtefactPart {
  /// Which part.
  final String part;

  /// Whether its folder was given; a part not given is listed as such.
  final bool given;

  /// One line on what it holds (files, changes), or why it was not given.
  final String summary;

  /// Creates a part.
  const SpecReleaseArtefactPart(this.part, this.given, this.summary);

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'part': part,
    'given': given,
    'summary': summary,
  };
}

/// What [releaseReport] answers.
class SpecReleaseReport {
  /// The round reports, in order, as `(file name, text)`: the file
  /// `rounds/<nn>_<round>.change-report.md`, the text as the round wrote it.
  final List<(String, String)> rounds;

  /// The base-to-release report.
  final SpecRoundEnd baseToRelease;

  /// The semantic diff from the base to the release (its counts go into the
  /// index).
  final SpecDiff diff;

  /// The changes from the base that no round report covers; empty for an
  /// initial development, whose documents were written before any round.
  final List<SpecEscapedChange> escaped;

  /// Whether the completeness check ran (not in an initial development).
  final bool checked;

  /// Part two's coverage, as given.
  final List<SpecReleaseArtefactPart> artefacts;

  /// The index (`index.md`, DocSpecs `change-report/1.1` or `1.2`, `Kind:
  /// release`), stamped like [baseToRelease]'s report.
  final String index;

  /// The documents the report does not cover, as given (a rendition without
  /// its YAML of record), in order.
  final List<String> notCovered;

  /// Creates a report.
  const SpecReleaseReport({
    required this.rounds,
    required this.baseToRelease,
    required this.diff,
    required this.escaped,
    required this.checked,
    required this.artefacts,
    required this.index,
    this.notCovered = const [],
  });

  /// The canonical JSON form (without the texts).
  Map<String, Object?> toJson() => {
    'release': baseToRelease.release,
    'rounds': [for (final (f, _) in rounds) f],
    'baseToRelease': {
      'changes': baseToRelease.changes.length,
      'sections': baseToRelease.sections.length,
      'unattributed': baseToRelease.unattributedCount,
      if (baseToRelease.planningWrites.isNotEmpty)
        'planningWrites': baseToRelease.planningWrites.length,
    },
    'diff': diff.counts,
    'completeness': {
      'checked': checked,
      'escaped': [for (final e in escaped) e.toJson()],
    },
    'artefacts': [for (final a in artefacts) a.toJson()],
    if (notCovered.isNotEmpty) 'notCovered': notCovered,
  };
}

/// The change report of a release:
///
/// 1. the round reports [rounds] (`(name, text)`, in the order the caller
///    found them — by their end commits), each read as a change report
///    ([SpecChangeReport.read], `reportInvalid`; a report of another kind
///    `notRound`), named `rounds/<nn>_<round>.change-report.md` from `01`;
/// 2. the base-to-release report ([baseToReleaseReport]) from [base] to
///    [release]; [base] null is an initial development, compared against
///    nothing;
/// 3. the completeness check: every change of the base-to-release report is
///    covered by a change of some round report of the same document, path
///    (the round's path or the path it came from) and field; one that is not
///    is an [SpecEscapedChange]. An initial development is not checked: its
///    documents were written before its first round;
/// 4. the index: the release, its base, the files in order, the
///    completeness result and part two's coverage ([artefacts]); a report
///    listing the dependency update's planning writes says how many (they
///    are no changes, so the completeness check never reads them).
///
/// [notCovered] names the documents the caller found and could not read
/// (a rendition without its YAML of record): the index's summary names them,
/// so the report never leaves a document out without saying so.
///
/// [product], [version], [kind] and [baseVersion] name the release (its
/// `PRM`). Throws a [SpecSectionHistoryRefusal] for a round report and a
/// [SpecRoundEndRefusal] for documents that do not form a set.
SpecReleaseReport releaseReport(
  SpecModel model, {
  required List<(String, String)> rounds,
  required Map<String, SpecDocument>? base,
  required Map<String, SpecDocument> release,
  required String product,
  required String version,
  String? kind,
  String? baseVersion,
  List<SpecReleaseArtefactPart> artefacts = const [],
  SpecSchemaResolver? schemas,
  List<String> notCovered = const [],
}) {
  // 1. The round reports.
  final read = <SpecChangeReport>[];
  final files = <(String, String)>[];
  for (final (name, text) in rounds) {
    final r = SpecChangeReport.read(text, name, schemas: schemas);
    if (r.kind != 'round') {
      throw SpecSectionHistoryRefusal(
        SpecSectionHistoryRefusalCode.notRound,
        '$name is a ${r.kind} report, not a round report',
        concerns: name,
      );
    }
    read.add(r);
    final n = '${read.length}'.padLeft(2, '0');
    files.add(('rounds/${n}_${r.round}.change-report.md', text));
  }

  // 2. Base to release.
  final initial = base == null;
  final written = baseToReleaseReport(
    model,
    base: base ?? const {},
    release: release,
    product: product,
    version: version,
    kind: kind,
    baseVersion: baseVersion,
    schemas: schemas,
  );
  // The files the report writes carry one stamp: the index's version, 1.2
  // when the base-to-release report lists planning writes (every earlier
  // version's document is valid under the later one).
  final stamp = written.planningWrites.isEmpty
      ? kReleaseReportIndexDocSpec
      : kChangeReportPlanningDocSpec;
  final b2r = _stamped(written, stamp);
  final diff = specDiff(
    model,
    from: base ?? const {},
    to: release,
    fromLabel: baseVersion ?? '(empty)',
    toLabel: version,
    schemas: schemas,
  );

  // 3. Completeness.
  final escaped = <SpecEscapedChange>[];
  if (!initial) {
    // A change is matched by its path (or the path it came from), and by its
    // section's section-id chain: an item a later round moved within its
    // list keeps its id, so its change in an earlier round still covers it.
    final covered = <String>{};
    for (final r in read) {
      for (final c in r.changes) {
        for (final path in {c['path'], c['fromPath']}) {
          if (path is String) {
            covered.add('${c['document']}\u0000$path\u0000${c['field']}');
          }
        }
        final byId = _idKey(
          c['document'],
          c['chain'],
          c['section'],
          c['path'],
          c['field'],
        );
        if (byId != null) covered.add(byId);
      }
    }
    for (final c in b2r.changes) {
      // The release document's own facts (version, base, kind, status) are
      // written by the release tools, never in a round.
      if (_isReleaseFact(c.change.path)) continue;
      final byId = _idKey(
        c.document,
        c.chain,
        c.change.section,
        c.change.path,
        c.change.field,
      );
      final hit =
          {c.change.path, ?c.change.fromPath}.any(
            (p) => covered.contains(
              '${c.document}\u0000$p\u0000${c.change.field}',
            ),
          ) ||
          (byId != null && covered.contains(byId));
      if (!hit) escaped.add(SpecEscapedChange(c));
    }
  }

  // 4. The index.
  final b = StringBuffer()
    ..writeln('<!-- docspec: $stamp -->')
    ..writeln(
      '# <!--[CHANGE-REPORT]--> Change Report release: $product $version',
    )
    ..writeln()
    ..writeln('## <!--[REPORT]--> Report')
    ..writeln()
    ..writeln('Kind: release')
    ..writeln('Product: $product')
    ..writeln('Version: $version')
    ..writeln('Base: ${baseVersion ?? (initial ? '-' : '?')}')
    ..writeln(
      'Documents: ${b2r.documents.isEmpty ? '-' : b2r.documents.join(', ')}',
    )
    ..writeln(
      'Summary: ${files.length} round report(s), ${b2r.changes.length} '
      'change(s) from the base in ${b2r.sections.length} section(s), '
      '${initial ? 'not checked (initial development)' : '${escaped.length} escaped'}'
      '${notCovered.isEmpty ? '' : '; not covered, no YAML of record: ${notCovered.join(', ')}'}',
    )
    ..writeln()
    ..writeln('## <!--[FILES]--> Files')
    ..writeln()
    ..writeln('The files of the report, in order.')
    ..writeln();
  for (var k = 0; k < read.length; k++) {
    final r = read[k];
    b.writeln(
      '- [${files[k].$1}](${files[k].$1}): ${r.round}'
      '${r.step == null ? '' : ', step ${r.step}'}, ${r.fromCommit} → '
      '${r.toCommit}, ${r.changes.length} change(s)'
      '${_planning(r.planningWrites.length)}',
    );
  }
  final counts = diff.counts;
  b
    ..writeln(
      '- [base-to-release.change-report.md](base-to-release.change-report.md):'
      ' ${baseVersion ?? 'nothing'} → $version, ${b2r.changes.length} '
      'change(s) (${counts['added']} added, ${counts['removed']} removed, '
      '${counts['moved']} moved, ${counts['changed']} changed)'
      '${_planning(b2r.planningWrites.length)}',
    )
    ..writeln(
      '- [generated-artefacts.md](generated-artefacts.md): the generated '
      'artefacts',
    )
    ..writeln()
    ..writeln('## <!--[COMPLETENESS]--> Completeness')
    ..writeln();
  if (initial) {
    b.writeln(
      'Not checked: an initial development has no base, and its documents '
      'were written before its first round.',
    );
  } else if (escaped.isEmpty) {
    b.writeln(
      'Every change from the base is covered by a round report '
      '(${b2r.changes.length} change(s)).',
    );
  } else {
    b
      ..writeln(
        '${escaped.length} of ${b2r.changes.length} change(s) from the base '
        'are in no round report (escapedChange):',
      )
      ..writeln();
    for (final e in escaped) {
      b.writeln('- ${e.toJson()['message']}');
    }
  }
  b
    ..writeln()
    ..writeln('## <!--[ARTEFACTS]--> Generated Artefacts')
    ..writeln();
  if (artefacts.isEmpty) {
    b.writeln('No part of the generated artefacts was given.');
  } else {
    b
      ..writeln('What `generated-artefacts.md` covers:')
      ..writeln();
    for (final a in artefacts) {
      b.writeln(
        '- ${a.part}: ${a.given ? a.summary : 'not given — ${a.summary}'}',
      );
    }
  }

  return SpecReleaseReport(
    rounds: files,
    baseToRelease: b2r,
    diff: diff,
    escaped: escaped,
    checked: !initial,
    artefacts: artefacts,
    index: b.toString(),
    notCovered: List.unmodifiable(notCovered),
  );
}

/// The section-id key of a change: its document, its section's section-id
/// chain, its path below the section and its field; null when the change
/// names no chain or its path is not below its section.
String? _idKey(
  Object? document,
  Object? chain,
  Object? section,
  Object? path,
  Object? field,
) {
  if (chain is! String || chain.isEmpty) return null;
  if (section is! String || path is! String) return null;
  if (path != section && !path.startsWith('$section/')) return null;
  return '$document\u0001$chain\u0001${path.substring(section.length)}'
      '\u0001$field';
}

/// [r] with its report declaring [docSpec] (`change-report/<version>`).
SpecRoundEnd _stamped(SpecRoundEnd r, String docSpec) => SpecRoundEnd(
  release: r.release,
  round: r.round,
  step: r.step,
  fromCommit: r.fromCommit,
  toCommit: r.toCommit,
  documents: r.documents,
  changes: r.changes,
  sections: r.sections,
  planningWrites: r.planningWrites,
  data: r.data,
  report: r.report.replaceFirst(
    RegExp(r'^<!-- docspec: change-report/[0-9.]+ -->'),
    '<!-- docspec: $docSpec -->',
  ),
  cleaned: r.cleaned,
  removed: r.removed,
);

/// The planning writes of a report in the index's file list: nothing when
/// it lists none, so a release without them reads as a report without a planning section.
String _planning(int n) => n == 0 ? '' : ', $n planning write(s)';
