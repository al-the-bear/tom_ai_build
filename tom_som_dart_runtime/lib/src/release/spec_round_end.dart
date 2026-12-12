/// The end of a review round of a release (`tom_specs_release_cycles.md`
/// §RCY-MRK-RND; the change report format, `tom_specs_change_report.md`):
/// the round change report, then every release change mark removed.
///
/// [roundEnd] is pure: it takes the release document `PRM`, the release's
/// documents as they were at the round start and as they are now (each a
/// map of file name to document; the files of one root are fragments), and
/// answers the round's changes with their change items and attribution, the
/// changed sections as they stood and stand, the report (a DocSpecs Markdown
/// document `change-report/1.0` with its embedded YAML section) and the
/// documents with their release change marks removed. Reading the documents
/// at the round start (`git show`), validating the report and writing the
/// files are the caller's (`tomspecs :spec-round-end`).
library;

import 'dart:convert';

import '../spec_document.dart';
import '../spec_document_markdown.dart';
import '../spec_document_set.dart';
import '../spec_embedded.dart';
import '../spec_json_schema.dart';
import '../spec_model.dart';
import '../spec_reflection.dart';
import '../spec_review_annotations.dart';
import 'spec_change_marks.dart';
import 'spec_dep_update.dart' show specPlanningWrites;
import 'spec_release.dart';
import 'spec_version_compare.dart';

/// The DocSpecs schema of a change report (`<!-- docspec: … -->`).
const String kChangeReportDocSpec = 'change-report/1.0';

/// The DocSpecs schema of a change report that lists the dependency update's
/// planning writes (its section `PLANNING`): `change-report/1.2`, which adds
/// that section to 1.1. A report without planning writes declares
/// [kChangeReportDocSpec] as before.
const String kChangeReportPlanningDocSpec = 'change-report/1.2';

/// The `$id` of the JSON Schema of a change report's embedded section
/// (`schemas/change-report/1.1/change-report.schema.json` in `tom_binaries`;
/// its owner is `tom_specs_clitool`): 1.1 adds the planning writes to 1.0,
/// and every value written by 1.0 is valid under it.
const String kChangeReportSchemaId =
    'https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/'
    'change-report/1.1/change-report.schema.json';

/// The media type of a change report's embedded section.
const String kChangeReportMediaType =
    'application/vnd.tom.tomspecs.change-report+yaml';

/// Why a round is not ended.
enum SpecRoundEndRefusalCode {
  /// The release document holds no release (`PRM`).
  prmInvalid,

  /// The release is not in work: only a release in work has rounds whose
  /// changes are marked.
  notInWork,

  /// The documents at the round start do not form a document set (the
  /// [SpecDocumentSetError] in `set`).
  fromDocuments,

  /// The documents as they are now do not form a document set.
  toDocuments,
}

/// A round [roundEnd] does not end; nothing is answered.
class SpecRoundEndRefusal implements Exception {
  /// Why.
  final SpecRoundEndRefusalCode code;

  /// What it concerns, when one thing (a release's label).
  final String? concerns;

  /// The refusal of a document set, for [SpecRoundEndRefusalCode.fromDocuments]
  /// and [SpecRoundEndRefusalCode.toDocuments].
  final Map<String, Object?>? set;

  /// What is wrong, in words.
  final String message;

  /// Creates a refusal.
  const SpecRoundEndRefusal(this.code, this.message, {this.concerns, this.set});

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'code': code.name,
    'concerns': concerns,
    'set': set,
    'message': message,
  };

  @override
  String toString() => 'SpecRoundEndRefusal(${code.name}): $message';
}

/// The release a round of [prm] ends in: read and in work. Throws a
/// [SpecRoundEndRefusal] (`prmInvalid`, `notInWork`, in that order).
///
/// The initial development ends its rounds too: it has no change set and
/// marks no change, so its round report records its changes without
/// attributing them (`tom_specs_release_cycles.md` §RCY-MRK-BND: its release
/// report holds its round reports).
SpecRelease specRoundEndRelease(SpecModel model, SpecDocument prm) {
  SpecRelease? release;
  try {
    release = specReleaseOfPrm(model, prm);
  } on SpecDocumentSetError {
    release = null;
  }
  if (release == null) {
    throw const SpecRoundEndRefusal(
      SpecRoundEndRefusalCode.prmInvalid,
      'the release document holds no release (PRM)',
    );
  }
  final rel = release.release;
  if (rel.status != 'inWork') {
    throw SpecRoundEndRefusal(
      SpecRoundEndRefusalCode.notInWork,
      '${release.label} is ${rel.status ?? 'without a status'}, not in work: '
      'only a release in work ends review rounds',
      concerns: release.label,
    );
  }
  return release;
}

/// One change of the round: a [SpecVersionChange] of a document with its
/// attribution.
class SpecRoundChange {
  /// The document (its set name: its first fragment's file name).
  final String document;

  /// The change.
  final SpecVersionChange change;

  /// The section-id chain of the change's section (`SBP > REQS > FRE-REQU-1`).
  final String chain;

  /// The change items it serves: the tokens of the release change marks in
  /// the value as it stands, else (for a change no mark can carry: an item,
  /// an order, `codeSpec`, `units`, the keys of an embedded value that are
  /// no prose) the heading change ids of the section that records it.
  final List<String> changeItems;

  /// Whether it was made without a mark (DP-part-prm-2): a value whose text
  /// with every mark rejected differs from the round start's, or a change
  /// recorded only by heading change ids where the heading holds none. Never
  /// in the initial development, which marks no change.
  final bool unattributed;

  /// The section-id address of the embedded member, for its entries
  /// (`DEPCH`, giving `DEPCH#DEP-2`); null for any other value.
  final String? embeddedSection;

  /// The dependency update's planning writes among the embedded changes, by
  /// index ([specPlanningWrites]): kept out of the attribution and listed in
  /// [SpecRoundEnd.planningWrites] too.
  final Set<int> planning;

  /// Creates a change.
  const SpecRoundChange({
    required this.document,
    required this.change,
    required this.chain,
    required this.changeItems,
    required this.unattributed,
    this.embeddedSection,
    this.planning = const {},
  });

  /// The entry of the report's embedded section (`change-report.schema.json`,
  /// `$defs/change`): every key, null where it has no value.
  Map<String, Object?> toReportEntry() => {
    'document': document,
    'path': change.path,
    'fromPath': change.fromPath,
    'section': change.section,
    'chain': chain,
    'kind': change.kind.name,
    'what': change.what.name,
    'field': change.field,
    'sectionId': change.sectionId,
    'changeItems': changeItems,
    'unattributed': unattributed,
    'old': change.oldValue,
    'new': change.newValue,
    if (change.embedded case final e?)
      'embedded': [
        for (var i = 0; i < e.length; i++)
          {
            'kind': e[i].kind.name,
            'key': e[i].key,
            'address': e[i].key == null || embeddedSection == null
                ? null
                : SpecEmbeddedContent.entryAddress(embeddedSection!, e[i].key),
            'pointer': e[i].pointer,
            'old': e[i].oldValue,
            'new': e[i].newValue,
            if (planning.contains(i)) 'planning': true,
          },
      ],
  };

  /// The canonical JSON form.
  Map<String, Object?> toJson() => toReportEntry();
}

/// A section the round changed, as it stood and as it stands.
class SpecRoundSection {
  /// Its number in the report (`CS-<n>`), from 1.
  final int number;

  /// The document.
  final String document;

  /// The section's path (in the later version; the earlier one for a
  /// removed item).
  final String path;

  /// Its section-id chain.
  final String chain;

  /// The section's own part of the document's Markdown rendition at the
  /// round start: its heading (with its key-value region, the heading
  /// change ids included) and its own body, every marker as written; null
  /// when the section did not exist then.
  final String? start;

  /// The same, as the section stands now; null when it was removed.
  final String? now;

  /// The changes of the section, by their index in [SpecRoundEnd.changes].
  final List<int> changes;

  /// Creates a section.
  const SpecRoundSection({
    required this.number,
    required this.document,
    required this.path,
    required this.chain,
    required this.start,
    required this.now,
    required this.changes,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'number': number,
    'document': document,
    'path': path,
    'chain': chain,
    'start': start,
    'now': now,
    'changes': changes,
  };
}

/// A value whose release change marks [roundEnd] removed.
class SpecRemovedMarks {
  /// The value's path.
  final String path;

  /// A form field's name, `@headline` for a headline, null for content.
  final String? field;

  /// Creates an entry.
  const SpecRemovedMarks(this.path, this.field);

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {'path': path, 'field': field};
}

/// One planning write of the dependency update (`tom_specs_release_cycles.md`
/// §RCY-DEP-UPD): one planning place of a dependency change entry, listed
/// apart from the specification's changes and never unattributed.
class SpecPlanningWrite {
  /// The document and the path of the embedded member.
  final String document, path;

  /// The member's section id (`DEPCH`), or null.
  final String? section;

  /// The embedded change: its entry key, pointer, kind and values.
  final SpecEmbeddedChange change;

  /// Creates a write.
  const SpecPlanningWrite({
    required this.document,
    required this.path,
    required this.section,
    required this.change,
  });

  /// The entry's address (`DEPCH#DEP-2`), or null without a section.
  String? get address => section == null || change.key == null
      ? null
      : SpecEmbeddedContent.entryAddress(section!, change.key);

  /// The entry of the report's `planningWrites` (`change-report.schema.json`
  /// 1.1, `$defs/planningWrite`).
  Map<String, Object?> toJson() => {
    'document': document,
    'path': path,
    'section': section,
    'key': change.key,
    'address': address,
    'pointer': change.pointer,
    'kind': change.kind.name,
    'old': change.oldValue,
    'new': change.newValue,
  };
}

/// What [roundEnd] answers.
class SpecRoundEnd {
  /// The release part the report names: `product`, `version`, `kind`.
  final Map<String, String?> release;

  /// The round's name (`round-2`).
  final String round;

  /// The review's step, or null.
  final String? step;

  /// The commit the round started at, and the one it ends at.
  final String fromCommit, toCommit;

  /// The documents compared, by name, in the set's order (then those only
  /// the round start had).
  final List<String> documents;

  /// Every change, document by document, each document's in
  /// [SpecVersionComparison] order.
  final List<SpecRoundChange> changes;

  /// The changed sections, in the order of their first change.
  final List<SpecRoundSection> sections;

  /// The dependency update's planning writes, listed apart from [changes]:
  /// every planning write, those of a value holding only planning writes
  /// (which is then no change) and those of a value holding others too.
  final List<SpecPlanningWrite> planningWrites;

  /// The report's embedded value (`change-report.schema.json`).
  final Map<String, Object?> data;

  /// The report: a DocSpecs Markdown document `change-report/1.0`, ending
  /// with a line break.
  final String report;

  /// The files whose release change marks were removed, by file name, with
  /// their documents (only files that held a mark); empty with `reportOnly`.
  final Map<String, SpecDocument> cleaned;

  /// Per file of [cleaned], the values whose marks were removed, in path
  /// order.
  final Map<String, List<SpecRemovedMarks>> removed;

  /// Every part; [roundEnd] builds it.
  const SpecRoundEnd({
    required this.release,
    required this.round,
    required this.step,
    required this.fromCommit,
    required this.toCommit,
    required this.documents,
    required this.changes,
    required this.sections,
    this.planningWrites = const [],
    required this.data,
    required this.report,
    required this.cleaned,
    required this.removed,
  });

  /// How many changes were made without a mark.
  int get unattributedCount => changes.where((c) => c.unattributed).length;

  /// The canonical JSON form (without the report's text and the documents).
  Map<String, Object?> toJson() => {
    'release': release,
    'round': round,
    'step': step,
    'fromCommit': fromCommit,
    'toCommit': toCommit,
    'documents': documents,
    'changes': [for (final c in changes) c.toJson()],
    'sections': [for (final s in sections) s.toJson()],
    if (planningWrites.isNotEmpty)
      'planningWrites': [for (final w in planningWrites) w.toJson()],
    'unattributed': unattributedCount,
    'removed': {
      for (final MapEntry(:key, :value) in removed.entries)
        key: [for (final r in value) r.toJson()],
    },
  };
}

/// Ends the round [round] of the release [prm] (`tom_specs_release_cycles.md`
/// §RCY-MRK-RND):
///
/// 1. the release is checked ([specRoundEndRelease]); [from] and [to] are
///    assembled per root (refused `fromDocuments` / `toDocuments`) and each
///    document compared with its earlier version, matched by root
///    ([compareSpecVersions], the release view);
/// 2. each change gets its change items and its attribution
///    ([SpecRoundChange.unattributed]): a value whose text with every mark
///    rejected differs from its text at the round start was changed without
///    a mark (DP-part-prm-2), and so was an item added, removed or moved, an
///    order, a `codeSpec` or `units`, or a key of an embedded value that is
///    no prose, whose section's heading holds no change id — in the initial
///    development, which marks no change, no change is unattributed;
/// 3. the report ([SpecRoundEnd.report]): the release, the round, the step,
///    the two commits, `kind: round`; per changed section its section-id
///    chain and its part of the document's rendition at the round start and
///    now; the embedded section listing every change as data;
/// 4. unless [reportOnly], every release change mark of [to]'s files
///    accepted — its change kept, its token gone — review marks and heading
///    change ids left as they are ([SpecChangeWriter.releaseView]); removing
///    marks is never marked.
///
/// [schemas] finds the embedded members' schemas (default: the bundled
/// copies). Throws a [SpecRoundEndRefusal].
SpecRoundEnd roundEnd(
  SpecModel model, {
  required SpecDocument prm,
  required Map<String, SpecDocument> from,
  required Map<String, SpecDocument> to,
  required String round,
  String? step,
  required String fromCommit,
  required String toCommit,
  bool reportOnly = false,
  SpecSchemaResolver? schemas,
}) {
  final release = specRoundEndRelease(model, prm);
  SpecDocumentSet assemble(
    Map<String, SpecDocument> docs,
    SpecRoundEndRefusalCode code,
    String when,
  ) {
    try {
      return SpecDocumentSet.fromFragments(model, docs);
    } on SpecDocumentSetError catch (e) {
      throw SpecRoundEndRefusal(
        code,
        'the documents $when do not form a document set: ${e.message}',
        set: e.toJson(),
      );
    }
  }

  final fromSet = assemble(
    from,
    SpecRoundEndRefusalCode.fromDocuments,
    'at the round start',
  );
  final toSet = assemble(to, SpecRoundEndRefusalCode.toDocuments, 'now');
  final resolver = schemas ?? SpecSchemaResolver();
  // The initial development marks no change (`tom_specs_release_cycles.md`
  // §RCY-MRK-BND): its changes are recorded, none unattributed.
  final compared = _compareSets(
    model,
    resolver,
    fromSet,
    toSet,
    attributing: release.release.kind != 'initial',
  );
  final changes = compared.changes;
  final sections = compared.sections;
  final planning = compared.planningWrites;

  // The marks removed, file by file.
  final cleaned = <String, SpecDocument>{};
  final removed = <String, List<SpecRemovedMarks>>{};
  if (!reportOnly) {
    for (final MapEntry(key: file, value: doc) in to.entries) {
      final values = _markedValues(doc);
      if (values.isEmpty) continue;
      final view = SpecChangeWriter.releaseView(
        doc,
        model: model,
        schemas: resolver,
      );
      view.embeddedBinding = doc.embeddedBinding;
      cleaned[file] = view;
      removed[file] = values;
    }
  }

  final rel = release.release;
  final releasePart = <String, String?>{
    'product': rel.product,
    'version': rel.version,
    'kind': rel.kind,
  };
  final documents = compared.documents;
  final data = <String, Object?>{
    'kind': 'round',
    'product': rel.product ?? '',
    'version': rel.version ?? '',
    'round': round,
    'step': step,
    'fromCommit': fromCommit,
    'toCommit': toCommit,
    'documents': documents,
    'summary': {
      'changes': changes.length,
      'sections': sections.length,
      'unattributed': changes.where((c) => c.unattributed).length,
      if (planning.isNotEmpty) 'planningWrites': planning.length,
    },
    'changes': [for (final c in changes) c.toReportEntry()],
    if (planning.isNotEmpty)
      'planningWrites': [for (final w in planning) w.toJson()],
  };
  final report = _report(
    releasePart,
    round: round,
    step: step,
    fromCommit: fromCommit,
    toCommit: toCommit,
    documents: documents,
    changes: changes,
    sections: sections,
    planningWrites: planning,
    data: data,
  );
  return SpecRoundEnd(
    release: releasePart,
    round: round,
    step: step,
    fromCommit: fromCommit,
    toCommit: toCommit,
    documents: documents,
    changes: changes,
    sections: sections,
    planningWrites: planning,
    data: data,
    report: report,
    cleaned: cleaned,
    removed: removed,
  );
}

/// The base-to-release report of a release (`tom_specs_release_cycles.md`
/// §RCY-MRK-REP; `kind: base-to-release` of `change-report/1.0`): the
/// release's documents [release] compared with its base release's [base]
/// (each a map of file name to document; fragments assembled; an initial
/// development compares against an empty [base]) value by value, as a round
/// report compares its round — every changed section as it stood in the base
/// and as it stands in the release, with its heading change ids; each change
/// with the change items its section's heading change ids name, unattributed
/// when it names none (never in the initial development). [product],
/// [version] and [kind] name the release, [baseVersion] its base. Throws a
/// [SpecRoundEndRefusal] (`fromDocuments` for the base, `toDocuments` for
/// the release).
SpecRoundEnd baseToReleaseReport(
  SpecModel model, {
  required Map<String, SpecDocument> base,
  required Map<String, SpecDocument> release,
  required String product,
  required String version,
  String? kind,
  String? baseVersion,
  SpecSchemaResolver? schemas,
}) {
  SpecDocumentSet assemble(
    Map<String, SpecDocument> docs,
    SpecRoundEndRefusalCode code,
    String which,
  ) {
    try {
      return SpecDocumentSet.fromFragments(model, docs);
    } on SpecDocumentSetError catch (e) {
      throw SpecRoundEndRefusal(
        code,
        'the documents of the $which do not form a document set: '
        '${e.message}',
        set: e.toJson(),
      );
    }
  }

  final compared = _compareSets(
    model,
    schemas ?? SpecSchemaResolver(),
    assemble(base, SpecRoundEndRefusalCode.fromDocuments, 'base'),
    assemble(release, SpecRoundEndRefusalCode.toDocuments, 'release'),
    attributing: kind != 'initial',
    byHeadingIds: true,
  );
  final releasePart = <String, String?>{
    'product': product,
    'version': version,
    'kind': kind,
  };
  final data = <String, Object?>{
    'kind': 'base-to-release',
    'product': product,
    'version': version,
    if (baseVersion != null) 'base': baseVersion,
    'documents': compared.documents,
    'summary': {
      'changes': compared.changes.length,
      'sections': compared.sections.length,
      'unattributed': compared.changes.where((c) => c.unattributed).length,
      if (compared.planningWrites.isNotEmpty)
        'planningWrites': compared.planningWrites.length,
    },
    'changes': [for (final c in compared.changes) c.toReportEntry()],
    if (compared.planningWrites.isNotEmpty)
      'planningWrites': [for (final w in compared.planningWrites) w.toJson()],
  };
  return SpecRoundEnd(
    release: releasePart,
    round: 'base-to-release',
    step: null,
    fromCommit: '',
    toCommit: '',
    documents: compared.documents,
    changes: compared.changes,
    sections: compared.sections,
    planningWrites: compared.planningWrites,
    data: data,
    report: _report(
      releasePart,
      kind: 'base-to-release',
      base: baseVersion,
      documents: compared.documents,
      changes: compared.changes,
      sections: compared.sections,
      planningWrites: compared.planningWrites,
      data: data,
    ),
    cleaned: const {},
    removed: const {},
  );
}

/// The changes and changed sections of [toSet] against [fromSet], documents
/// matched by root (the later set's order, then the roots only the earlier
/// set has), each change with its change items and attribution, and the
/// dependency update's planning writes ([specPlanningWrites]): a value whose
/// embedded changes are all planning writes is no change and changes no
/// section; one holding others too stays a change, its planning writes
/// marked and kept out of its attribution.
({
  List<String> documents,
  List<SpecRoundChange> changes,
  List<SpecRoundSection> sections,
  List<SpecPlanningWrite> planningWrites,
})
_compareSets(
  SpecModel model,
  SpecSchemaResolver resolver,
  SpecDocumentSet fromSet,
  SpecDocumentSet toSet, {
  required bool attributing,
  bool byHeadingIds = false,
}) {
  final refl = SpecReflection(model);
  final pairs = <(String, String, SpecDocument, SpecDocument)>[];
  for (final name in toSet.names) {
    final root = toSet.rootOf(name)!;
    final old = fromSet.nameOf(root);
    pairs.add((
      name,
      root,
      old == null ? SpecDocument() : fromSet[old]!,
      toSet[name]!,
    ));
  }
  for (final name in fromSet.names) {
    final root = fromSet.rootOf(name)!;
    if (toSet.nameOf(root) != null) continue;
    pairs.add((name, root, fromSet[name]!, SpecDocument()));
  }

  final changes = <SpecRoundChange>[];
  final sections = <SpecRoundSection>[];
  final planningWrites = <SpecPlanningWrite>[];
  for (final (name, rootType, before, after) in pairs) {
    final comparison = compareSpecVersions(
      before,
      after,
      model: model,
      schemas: resolver,
    );
    if (comparison.isEmpty) continue;
    final root = model.rootByType(rootType);
    final fromView = before.isEmpty
        ? null
        : SpecDocumentMarkdown(model, before).exportRootWithMap(root);
    final toView = after.isEmpty
        ? null
        : SpecDocumentMarkdown(model, after).exportRootWithMap(root);
    final fromChunks = _Chunks(fromView, refl.rootSegment(root));
    final toChunks = _Chunks(toView, refl.rootSegment(root));

    final bySection = <String, int>{};
    for (final c in comparison.changes) {
      final removed = c.kind == SpecVersionChangeKind.removed;
      final embedded = c.embedded;
      final planning = embedded == null
          ? const <int>{}
          : specPlanningWrites(specEmbeddedContentAt(model, c.path), embedded);
      if (planning.isNotEmpty) {
        final section = specEmbeddedSectionId(
          model,
          removed ? before : after,
          c.path,
        );
        for (final i in planning.toList()..sort()) {
          planningWrites.add(
            SpecPlanningWrite(
              document: name,
              path: c.path,
              section: section,
              change: embedded![i],
            ),
          );
        }
        // Nothing but planning writes: no change of the specification.
        if (planning.length == embedded!.length) continue;
      }
      final attribution = byHeadingIds && _isValue(c)
          ? _attributeByHeading(c, removed ? before : after)
          : _attribute(model, resolver, c, before, after, comparison.renamed);
      final chunks = removed ? fromChunks : toChunks;
      final chain = chunks.chain(c.section, c.sectionId);
      final index = changes.length;
      changes.add(
        SpecRoundChange(
          document: name,
          change: c,
          chain: chain,
          changeItems: attribution.$1,
          unattributed: attributing && attribution.$2,
          embeddedSection: c.embedded == null
              ? null
              : specEmbeddedSectionId(model, removed ? before : after, c.path),
          planning: planning,
        ),
      );
      final key = c.section;
      final at = bySection[key];
      if (at != null) {
        sections[at].changes.add(index);
        continue;
      }
      bySection[key] = sections.length;
      final fromSection = _fromSectionOf(c);
      final isItem = c.what == SpecVersionValueKind.item;
      final nowPath = removed ? _newPath(comparison, key) : key;
      final existedBefore =
          !(isItem && c.kind == SpecVersionChangeKind.added) &&
          fromSection != null &&
          before.hasValuesUnder(fromSection);
      final existsNow = !(isItem && removed) && after.hasValuesUnder(nowPath);
      sections.add(
        SpecRoundSection(
          number: sections.length + 1,
          document: name,
          path: key,
          chain: chain,
          start: existedBefore ? fromChunks.chunk(fromSection) : null,
          now: existsNow ? toChunks.chunk(nowPath) : null,
          changes: [index],
        ),
      );
    }
  }
  return (
    documents: [for (final p in pairs) p.$1],
    changes: changes,
    sections: sections,
    planningWrites: planningWrites,
  );
}

/// The later path of the earlier path [path] ([SpecVersionComparison.renamed]).
String _newPath(SpecVersionComparison comparison, String path) {
  String? best;
  for (final old in comparison.renamed.keys) {
    if ((path == old || path.startsWith('$old/')) &&
        (best == null || old.length > best.length)) {
      best = old;
    }
  }
  return best == null
      ? path
      : '${comparison.renamed[best]}${path.substring(best.length)}';
}

/// The section of [c] in the earlier version; null when it has none there.
String? _fromSectionOf(SpecVersionChange c) {
  final from = c.fromPath;
  if (from == null) return null;
  return switch (c.what) {
    SpecVersionValueKind.content ||
    SpecVersionValueKind.formField => specChangeSectionOf(from),
    _ => from,
  };
}

/// The values of [doc] holding a release change mark, in path order.
List<SpecRemovedMarks> _markedValues(SpecDocument doc) {
  final out = <SpecRemovedMarks>[];
  for (final p in [...doc.contentPaths]..sort()) {
    if (hasReleaseChangeMarks(doc.content(p)!))
      out.add(SpecRemovedMarks(p, null));
  }
  for (final p in [...doc.formPaths]..sort()) {
    for (final f in [...doc.formFieldNames(p)]..sort()) {
      if (hasReleaseChangeMarks(doc.formField(p, f)!)) {
        out.add(SpecRemovedMarks(p, f));
      }
    }
  }
  for (final p in [...doc.headlinePaths]..sort()) {
    if (hasReleaseChangeMarks(doc.headline(p)!)) {
      out.add(SpecRemovedMarks(p, kSpecHeadlineField));
    }
  }
  out.sort((a, b) {
    final c = a.path.compareTo(b.path);
    return c != 0 ? c : (a.field ?? '').compareTo(b.field ?? '');
  });
  return out;
}

/// The change items of [text]'s release change marks, in order, each once.
List<String> _tokens(String? text) {
  if (text == null || !text.contains('{#')) return const [];
  final out = <String>[];
  for (final m in reviewMarks(text)) {
    if (!m.releaseChange) continue;
    for (final i in m.changeItems) {
      if (!out.contains(i)) out.add(i);
    }
  }
  return out;
}

/// The change items and the attribution of [c] ([SpecRoundChange]).
bool _isValue(SpecVersionChange c) =>
    c.what == SpecVersionValueKind.content ||
    c.what == SpecVersionValueKind.formField ||
    c.what == SpecVersionValueKind.headline;

/// A value change of a base-to-release report: its change items are the
/// release change marks still in it and the heading change ids of its
/// section in [holder] (the release, the base for a removal) — the record
/// every round end leaves when it removes the marks; unattributed when it has
/// none.
(List<String>, bool) _attributeByHeading(
  SpecVersionChange c,
  SpecDocument holder,
) {
  final items = [..._tokens(c.newValue)];
  for (final i in holder.changes(c.section) ?? const <String>[]) {
    if (!items.contains(i)) items.add(i);
  }
  return (items, items.isEmpty);
}

(List<String>, bool) _attribute(
  SpecModel model,
  SpecSchemaResolver resolver,
  SpecVersionChange c,
  SpecDocument before,
  SpecDocument after,
  Map<String, String> renamed,
) {
  List<String> ids(String path) => [...?after.changes(path)];
  List<String> merged(List<String> a, List<String> b) => [
    ...a,
    for (final x in b)
      if (!a.contains(x)) x,
  ];
  switch (c.what) {
    case SpecVersionValueKind.content ||
        SpecVersionValueKind.formField ||
        SpecVersionValueKind.headline:
      final tokens = _tokens(c.newValue);
      final def = c.what == SpecVersionValueKind.content
          ? specEmbeddedContentAt(model, c.path)
          : null;
      final origNew = specRoundOriginalText(c.newValue ?? '');
      final origOld = specRoundOriginalText(c.oldValue ?? '');
      if (def != null && origNew.isNotEmpty && origOld.isNotEmpty) {
        final pn = parseEmbeddedYaml(origNew), po = parseEmbeddedYaml(origOld);
        if (pn.ok && po.ok) {
          final all = diffEmbeddedValues(
            po.value,
            pn.value,
            itemKey: def.itemKey,
          );
          // The dependency update's planning writes are no change of the
          // specification: never unattributed.
          final planning = specPlanningWrites(def, all);
          final rest = [
            for (var i = 0; i < all.length; i++)
              if (!planning.contains(i)) all[i],
          ];
          final heading = ids(c.section);
          final items = merged(tokens, heading);
          if (rest.isEmpty) return (items, false);
          final view = embeddedSchemaView(def, resolver);
          var unmarkedProse = false, recordedOnly = false;
          for (final r in rest) {
            if (r.kind == SpecVersionChangeKind.changed &&
                r.oldValue is String &&
                r.newValue is String &&
                _isProseAt(view, r.pointer, keyed: def.itemKey != null)) {
              unmarkedProse = true;
            } else {
              recordedOnly = true;
            }
          }
          return (items, unmarkedProse || (recordedOnly && heading.isEmpty));
        }
      }
      return (tokens, origNew != origOld);
    case SpecVersionValueKind.codeSpec ||
        SpecVersionValueKind.units ||
        SpecVersionValueKind.itemId:
      final items = ids(c.section);
      return (items, items.isEmpty);
    case SpecVersionValueKind.item:
      if (c.kind == SpecVersionChangeKind.added) {
        final items = ids(c.path);
        return (items, items.isEmpty);
      }
      final list = specListOfItem(c.path);
      final items = list == null ? <String>[] : ids(_renamed(renamed, list));
      return (items, items.isEmpty);
    case SpecVersionValueKind.order:
      var items = ids(c.path);
      for (final i in after.listItems(c.path)) {
        items = merged(items, ids(i));
      }
      return (items, items.isEmpty);
  }
}

String _renamed(Map<String, String> renamed, String path) {
  String? best;
  for (final old in renamed.keys) {
    if ((path == old || path.startsWith('$old/')) &&
        (best == null || old.length > best.length)) {
      best = old;
    }
  }
  return best == null ? path : '${renamed[best]}${path.substring(best.length)}';
}

/// Whether the place [pointer] of an embedded value (inside one entry when
/// [keyed]) is prose by its schema ([SpecSchemaView.isProse]).
bool _isProseAt(SpecSchemaView? view, String pointer, {required bool keyed}) {
  var v = keyed ? view?.items : view;
  if (pointer.isEmpty) return false;
  for (final raw in pointer.substring(1).split('/')) {
    final key = raw.replaceAll('~1', '/').replaceAll('~0', '~');
    v = v?.child(key);
    if (v == null) return false;
  }
  return v?.isProse ?? false;
}

/// The section-id chain of the section [section] of [document] (a document
/// of [model]) as a round report names a changed section
/// ([SpecRoundChange.chain]): the ids of the headings of the document's
/// rendition above it and its own, an item without a heading of its own
/// adding its section id. Null when no root of [model] has [section]'s first
/// segment.
String? specSectionChain(
  SpecModel model,
  SpecDocument document,
  String section,
) {
  final refl = SpecReflection(model);
  final root = refl.rootForSegment(section.split('/').first);
  if (root == null) return null;
  final view = document.isEmpty
      ? null
      : SpecDocumentMarkdown(model, document).exportRootWithMap(root);
  return _Chunks(
    view,
    refl.rootSegment(root),
  ).chain(section, specListItemSectionId(model, document, section));
}

/// A document's rendition cut into its sections' parts.
class _Chunks {
  _Chunks(this.rendition, this.rootSegment)
    : lines = rendition?.markdown.split('\n') ?? const [];

  final SpecMarkdownRendition? rendition;
  final String rootSegment;
  final List<String> lines;
  List<int>? _headingLines;

  static final RegExp _headingId = RegExp(r'<!--\[([^\]]+)\]');
  static final RegExp _hashes = RegExp(r'^(#+) ');
  static final RegExp _div = RegExp(r'^<div class="heading([0-9]+)"');

  List<int> get headingLines =>
      _headingLines ??= [...?rendition?.headingPaths.keys]..sort();

  /// The heading line of the heading whose path is the longest prefix of
  /// [path] (the first on equal length); 0 when none.
  int lineOf(String path) {
    final r = rendition;
    if (r == null) return 0;
    var best = 0, bestLen = -1;
    for (final l in headingLines) {
      final hp = r.headingPaths[l]!;
      if (_covers(hp, path) && hp.length > bestLen) {
        best = l;
        bestLen = hp.length;
      }
    }
    return best;
  }

  /// Whether the heading of [heading] holds [path]: the path itself, a
  /// path below it, or (a list's heading) one of its items and below.
  static bool _covers(String heading, String path) {
    if (path == heading || path.startsWith('$heading/')) return true;
    if (!path.startsWith('$heading-')) return false;
    var k = heading.length + 1;
    final start = k;
    while (k < path.length &&
        path.codeUnitAt(k) >= 0x30 &&
        path.codeUnitAt(k) <= 0x39) {
      k++;
    }
    return k > start && (k == path.length || path.codeUnitAt(k) == 0x2F);
  }

  int _level(String line) {
    final h = _hashes.firstMatch(line);
    if (h != null) return h.group(1)!.length;
    final d = _div.firstMatch(line);
    return d == null ? 0 : int.parse(d.group(1)!);
  }

  /// The section-id chain of [path]: the ids of the headings above its
  /// heading and its own; an item without a heading of its own (a row of a
  /// table) adds its [sectionId].
  String chain(String path, String? sectionId) {
    final line = lineOf(path);
    if (line == 0) return sectionId ?? rootSegment;
    final ids = <String>[];
    var level = _level(lines[line - 1]);
    ids.add(_headingId.firstMatch(lines[line - 1])?.group(1) ?? '');
    for (var l = line - 1; l >= 1 && level > 1; l--) {
      if (!rendition!.headingPaths.containsKey(l)) continue;
      final lv = _level(lines[l - 1]);
      if (lv > 0 && lv < level) {
        ids.insert(0, _headingId.firstMatch(lines[l - 1])?.group(1) ?? '');
        level = lv;
      }
    }
    final own = rendition!.headingPaths[line]!;
    if (own != path && sectionId != null) ids.add(sectionId);
    return ids.join(' > ');
  }

  /// The section's own part: its heading line and the lines up to the next
  /// heading, trailing blank lines dropped.
  String? chunk(String path) {
    final line = lineOf(path);
    if (line == 0) return null;
    final next = headingLines.firstWhere((l) => l > line, orElse: () => 0);
    final end = next == 0 ? lines.length : next - 1;
    final part = lines.sublist(line - 1, end);
    while (part.isNotEmpty && part.last.trim().isEmpty) {
      part.removeLast();
    }
    return part.join('\n');
  }
}

// ---------------------------------------------------------------------------
// The report
// ---------------------------------------------------------------------------

/// A fenced block of [language] around [text]: backticks one longer than
/// the longest run starting any line of [text], at least three.
String _fenced(String language, String text) {
  var longest = 0;
  for (final line in text.split('\n')) {
    final m = RegExp(r'^`+').firstMatch(line.trimLeft());
    if (m != null && m[0]!.length > longest) longest = m[0]!.length;
  }
  final fence = '`' * (longest + 1 < 3 ? 3 : longest + 1);
  return '$fence$language\n$text\n$fence';
}

/// How a change reads in a section's `Changes:` field.
String _describe(SpecRoundChange rc) {
  final c = rc.change;
  final what = switch (c.what) {
    SpecVersionValueKind.content => 'content',
    SpecVersionValueKind.formField => 'form field ${c.field}',
    SpecVersionValueKind.headline => 'headline',
    SpecVersionValueKind.codeSpec => 'codeSpec',
    SpecVersionValueKind.units => 'units',
    SpecVersionValueKind.item => 'item ${c.sectionId ?? c.path}',
    SpecVersionValueKind.itemId => 'section id',
    SpecVersionValueKind.order => 'order',
  };
  final items = rc.changeItems.isEmpty ? '' : ' (${rc.changeItems.join(', ')})';
  return '${c.kind.name} $what$items${rc.unattributed ? ', unattributed' : ''}';
}

String _report(
  Map<String, String?> release, {
  String kind = 'round',
  String? base,
  String? round,
  String? step,
  String? fromCommit,
  String? toCommit,
  required List<String> documents,
  required List<SpecRoundChange> changes,
  required List<SpecRoundSection> sections,
  List<SpecPlanningWrite> planningWrites = const [],
  required Map<String, Object?> data,
}) {
  final unattributed = changes.where((c) => c.unattributed).length;
  final isRound = kind == 'round';
  final planning = planningWrites.isNotEmpty;
  final b = StringBuffer()
    ..writeln(
      '<!-- docspec: '
      '${planning ? kChangeReportPlanningDocSpec : kChangeReportDocSpec} -->',
    )
    ..writeln(
      '# <!--[CHANGE-REPORT]--> Change Report ${isRound ? round : kind}: '
      '${release['product'] ?? ''} ${release['version'] ?? ''}',
    )
    ..writeln()
    ..writeln('## <!--[REPORT]--> Report')
    ..writeln()
    ..writeln('Kind: $kind')
    ..writeln('Product: ${release['product'] ?? ''}')
    ..writeln('Version: ${release['version'] ?? ''}');
  if (!isRound) b.writeln('Base: ${base ?? '-'}');
  if (round != null) b.writeln('Round: $round');
  if (step != null) b.writeln('Step: $step');
  if (fromCommit != null) b.writeln('FromCommit: $fromCommit');
  if (toCommit != null) b.writeln('ToCommit: $toCommit');
  b
    ..writeln('Documents: ${documents.isEmpty ? '-' : documents.join(', ')}')
    ..writeln(
      'Summary: ${changes.length} change(s) in ${sections.length} '
      'section(s), $unattributed unattributed'
      '${planning ? ', ${planningWrites.length} planning write(s)' : ''}',
    )
    ..writeln()
    ..writeln('## <!--[SECTIONS]--> Changed Sections')
    ..writeln()
    ..writeln(
      sections.isEmpty
          ? (isRound
                ? 'The round changed no section.'
                : 'The release changed no section of its base.')
          : isRound
          ? 'Every section the round changed, as it stood at the round start '
                'and as it stands now, with all its markers.'
          : 'Every section the release changed, as it stood in the base and '
                'as it stands in the release, with its heading change ids.',
    );
  for (final s in sections) {
    final own = [for (final i in s.changes) changes[i]];
    final items = <String>[];
    for (final c in own) {
      for (final i in c.changeItems) {
        if (!items.contains(i)) items.add(i);
      }
    }
    b
      ..writeln()
      ..writeln('### <!--[CS-${s.number}]--> ${s.document}: ${s.chain}')
      ..writeln()
      ..writeln('Document: ${s.document}')
      ..writeln('Path: ${s.path}')
      ..writeln('ChangeItems: ${items.isEmpty ? '-' : items.join(', ')}')
      ..writeln('Unattributed: ${own.where((c) => c.unattributed).length}')
      ..writeln('Changes: ${own.map(_describe).join('; ')}');
    if (s.start case final start?) {
      b
        ..writeln()
        ..writeln(
          '#### <!--[START-${s.number}]--> '
          '${isRound ? 'At the Round Start' : 'In the Base'}',
        )
        ..writeln()
        ..writeln(_fenced('markdown', start));
    }
    if (s.now case final now?) {
      b
        ..writeln()
        ..writeln(
          '#### <!--[NOW-${s.number}]--> ${isRound ? 'Now' : 'In the Release'}',
        )
        ..writeln()
        ..writeln(_fenced('markdown', now));
    }
  }
  if (planning) {
    b
      ..writeln()
      ..writeln('## <!--[PLANNING]--> Planning Writes')
      ..writeln()
      ..writeln(
        "The dependency update's planning writes, apart from the "
        "specification's changes: never change marks, never unattributed.",
      )
      ..writeln();
    for (final w in planningWrites) {
      final c = w.change;
      b.writeln(
        '- ${w.document}: ${w.address ?? c.key} `${c.pointer}` '
        '${c.kind.name}: ${jsonEncode(c.oldValue)} → '
        '${jsonEncode(c.newValue)}',
      );
    }
  }
  b
    ..writeln()
    ..writeln('## <!--[CHANGES]--> Changes')
    ..writeln()
    ..writeln(embeddedYamlFence(writeEmbeddedYaml(data)));
  return b.toString();
}
