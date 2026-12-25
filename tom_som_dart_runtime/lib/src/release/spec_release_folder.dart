/// A release folder created from its base release's folder
/// (`tom_specs_release_cycles.md` §RCY-FLD-CRE, §RCY-FLD-INI; the release
/// document `PRM`, `tom_specs_model_rules.md` §2.7).
///
/// [createReleaseFolder] is pure: it takes the base folder's documents and
/// its `PRM` as data and answers what the new folder holds — every base
/// document with its heading change ids stripped, and a new `PRM` with its
/// release part filled in and the base's open state carried over. Reading
/// and writing the files is the caller's (`tomspecs :spec-release-create`).
library;

import '../spec_document.dart';
import '../spec_document_set.dart';
import '../spec_embedded.dart';
import '../spec_json_schema.dart';
import '../spec_meta.dart';
import '../spec_meta_bridge.dart';
import '../spec_model.dart';
import 'spec_change_items.dart';
import 'spec_release.dart';
import 'spec_release_checks.dart';

/// Why a release folder is not created.
enum SpecReleaseFolderRefusalCode {
  /// The kind is none of [kReleaseKinds].
  kindInvalid,

  /// No product is named.
  productMissing,

  /// The version is not semantic ([kReleaseVersionPattern]).
  versionInvalid,

  /// The initial development has no base (`tom_specs_release_cycles.md`
  /// §RCY-FLD-INI).
  initialWithBase,

  /// A release other than the initial development needs its base.
  baseMissing,

  /// The base's release document holds no release (`PRM`).
  basePrmInvalid,

  /// The base is a release of another product.
  productMismatch,

  /// The base is not released; a withdrawn release is never a base
  /// (`tom_specs_release_cycles.md` §RCY-FLD-REC).
  baseNotReleased,

  /// The base's version is not semantic.
  baseVersionInvalid,

  /// The version is not above the base's.
  versionNotAbove,

  /// The part of the version that rises does not fit the kind: a major
  /// raises the major (minor and patch 0), a minor the minor (patch 0), a
  /// patch and an emergency the patch.
  versionBump,

  /// Another release of the product has the version
  /// (`releaseLineFindings`, `prmVersion`).
  versionUsed,

  /// A release that is not an emergency is in work on the line already
  /// (`releaseLineFindings`, `prmLineInWork`).
  lineInWork,

  /// The base's documents do not form a document set (the
  /// [SpecDocumentSetError] in `set`).
  baseDocuments,

  /// The base's dependency changes do not read (`embeddedParse`,
  /// `embeddedMissing`).
  baseDependencyChanges,
}

/// A release folder [createReleaseFolder] does not create.
class SpecReleaseFolderRefusal implements Exception {
  /// Why.
  final SpecReleaseFolderRefusalCode code;

  /// What it concerns, when one thing: a version, a release document's
  /// name, a document's name.
  final String? concerns;

  /// The refusal of the base's document set, for
  /// [SpecReleaseFolderRefusalCode.baseDocuments].
  final Map<String, Object?>? set;

  /// What is wrong, in words.
  final String message;

  /// Creates a refusal.
  const SpecReleaseFolderRefusal(
    this.code,
    this.message, {
    this.concerns,
    this.set,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'code': code.name,
    'concerns': concerns,
    'set': set,
    'message': message,
  };

  @override
  String toString() => 'SpecReleaseFolderRefusal(${code.name}): $message';
}

/// The base release of a new release folder: its documents and its `PRM`.
class SpecReleaseFolderBase {
  /// The base's documents (its `documents/`) by file name, in the order
  /// read; the files of one root are fragments of one document.
  final Map<String, SpecDocument> documents;

  /// The file name of the base's release document.
  final String prmName;

  /// The base's release document.
  final SpecDocument prm;

  /// Every part.
  const SpecReleaseFolderBase({
    required this.documents,
    required this.prmName,
    required this.prm,
  });
}

/// What a new release folder holds, as [createReleaseFolder] answers it.
class SpecReleaseFolder {
  /// The file name of the new release document,
  /// `<product>.prm.tomspecs.yaml` unless named.
  final String prmName;

  /// The new release document.
  final SpecDocument prm;

  /// The documents, by the base's file names in the base's order: each base
  /// document (or fragment) with its heading change ids stripped.
  final Map<String, SpecDocument> documents;

  /// Per document (or fragment), the paths whose heading change ids were
  /// stripped, sorted; a document that held none is left out.
  final Map<String, List<String>> stripped;

  /// The release part written: product, version, kind, line, status and
  /// base (`null` for the initial development).
  final Map<String, String?> release;

  /// The base's dependency changes carried over (not completed nor
  /// cancelled) and left behind, by id, in entry order.
  final List<String> carriedDependencyChanges, leftDependencyChanges;

  /// The base's synchronization points carried over (not yet reached:
  /// `open`, `differences`) and left behind, by id, in list order.
  final List<String> carriedSyncPoints, leftSyncPoints;

  /// The base's providers, carried over with their ids, in list order.
  final List<String> carriedProviders;

  /// Every part; [createReleaseFolder] builds it.
  const SpecReleaseFolder({
    required this.prmName,
    required this.prm,
    required this.documents,
    required this.stripped,
    required this.release,
    this.carriedDependencyChanges = const [],
    this.leftDependencyChanges = const [],
    this.carriedSyncPoints = const [],
    this.leftSyncPoints = const [],
    this.carriedProviders = const [],
  });

  /// The canonical JSON form (without the documents).
  Map<String, Object?> toJson() => {
    'prm': prmName,
    'release': release,
    'documents': documents.keys.toList(),
    'stripped': stripped,
    'carried': {
      'dependencyChanges': carriedDependencyChanges,
      'synchronizationPoints': carriedSyncPoints,
      'providers': carriedProviders,
    },
    'left': {
      'dependencyChanges': leftDependencyChanges,
      'synchronizationPoints': leftSyncPoints,
    },
  };
}

/// The dependency change statuses of a finished change: it is not carried
/// over (`tom_specs_release_cycles.md` §RCY-FLD-CRE: "the dependency changes
/// not yet finished").
const List<String> kFinishedDependencyChangeStatuses = [
  'completed',
  'cancelled',
];

/// The synchronization point states of a point not yet reached: it is
/// carried over (`tom_specs_release_cycles.md` §RCY-SYN-PTS: anything but
/// passing leaves the point open; `agreed` passed it, `decided` is a
/// person's decision to go on).
const List<String> kOpenSyncPointStates = ['open', 'differences'];

/// The author a new `PRM`'s first revision entry names when the caller names
/// none.
const String kReleaseFolderAuthor = 'tomspecs :spec-release-create';

/// The status a new release folder's `PRM` is written with.
const String kNewReleaseStatus = 'planned';

/// The release folder of a release of [product] at [version] of [kind]
/// created from [base] (`tom_specs_release_cycles.md` §RCY-FLD-CRE):
///
/// - every base document (or fragment) with every heading change id
///   stripped (`tom_specs_release_cycles.md` §RCY-MRK-HDG), under its own
///   name;
/// - a new `PRM` ([prmName], default `<product>.prm.tomspecs.yaml`): its
///   release part filled in — product, version, kind, [line] (default
///   `<major>.x` of the version), status `planned`, base (the base's
///   version) — with an empty change set and no tag; the base's providers,
///   its dependency changes not yet finished and its synchronization points
///   not yet reached, copied as they are with their ids;
/// - with a [date], the `PRM`'s first revision entry (`RVENT-REVS-1`): the
///   version, the date, [author] (default [kReleaseFolderAuthor]) and a
///   summary naming the release and its base — when the model's release
///   document has a revision history.
///
/// The initial development (`initial`, no [base]) gets no document and a
/// `PRM` without a base (`tom_specs_release_cycles.md` §RCY-FLD-INI).
///
/// [releases] (optional) are the product's other releases: the version is
/// refused when one has it, and a release that is not an emergency when
/// one is in work on its line already (`releaseLineFindings`, the new
/// release taken as in work, last). Releases of other products are ignored.
///
/// Throws a [SpecReleaseFolderRefusal]; the checks run in the order of
/// [SpecReleaseFolderRefusalCode], the first that fails refuses.
SpecReleaseFolder createReleaseFolder(
  SpecModel model, {
  required String product,
  required String version,
  required String kind,
  String? line,
  SpecReleaseFolderBase? base,
  List<SpecRelease> releases = const <SpecRelease>[],
  String? prmName,
  SpecSchemaResolver? schemas,
  String? date,
  String? author,
}) {
  Never refuse(
    SpecReleaseFolderRefusalCode code,
    String message, {
    String? concerns,
    Map<String, Object?>? set,
  }) => throw SpecReleaseFolderRefusal(
    code,
    message,
    concerns: concerns,
    set: set,
  );

  if (!kReleaseKinds.contains(kind)) {
    refuse(
      SpecReleaseFolderRefusalCode.kindInvalid,
      'the kind $kind is none of ${kReleaseKinds.join(', ')}',
      concerns: kind,
    );
  }
  if (product.isEmpty) {
    refuse(
      SpecReleaseFolderRefusalCode.productMissing,
      'the release names no product',
    );
  }
  if (!kReleaseVersionPattern.hasMatch(version)) {
    refuse(
      SpecReleaseFolderRefusalCode.versionInvalid,
      'the version $version is not semantic (major.minor.patch)',
      concerns: version,
    );
  }
  if (kind == 'initial' && base != null) {
    refuse(
      SpecReleaseFolderRefusalCode.initialWithBase,
      'the initial development is created without a base',
      concerns: base.prmName,
    );
  }
  if (kind != 'initial' && base == null) {
    refuse(
      SpecReleaseFolderRefusalCode.baseMissing,
      '${_a(kind)} $kind release is created from its base release',
    );
  }

  SpecRelease? baseRelease;
  if (base != null) {
    try {
      baseRelease = SpecRelease.read(
        SpecDocumentSet(model, {base.prmName: base.prm}),
      );
    } on SpecDocumentSetError {
      baseRelease = null;
    }
    if (baseRelease == null) {
      refuse(
        SpecReleaseFolderRefusalCode.basePrmInvalid,
        '${base.prmName} is no release document (PRM)',
        concerns: base.prmName,
      );
    }
    final rel = baseRelease.release;
    if (rel.product != product) {
      refuse(
        SpecReleaseFolderRefusalCode.productMismatch,
        'the base ${baseRelease.label} is a release of '
        '${rel.product ?? 'no product'}, not of $product',
        concerns: base.prmName,
      );
    }
    if (rel.status != 'released') {
      refuse(
        SpecReleaseFolderRefusalCode.baseNotReleased,
        'the base ${baseRelease.label} is '
        '${rel.status ?? 'without a status'}, not released'
        '${rel.status == 'withdrawn' ? '; a withdrawn release is never a base' : ''}',
        concerns: base.prmName,
      );
    }
    final baseVersion = rel.version ?? '';
    if (!kReleaseVersionPattern.hasMatch(baseVersion)) {
      refuse(
        SpecReleaseFolderRefusalCode.baseVersionInvalid,
        "the base's version ${baseVersion.isEmpty ? '(none)' : baseVersion} "
        'is not semantic',
        concerns: base.prmName,
      );
    }
    if (compareReleaseVersions(version, baseVersion) <= 0) {
      refuse(
        SpecReleaseFolderRefusalCode.versionNotAbove,
        'the version $version is not above the base $baseVersion',
        concerns: baseVersion,
      );
    }
    final bump = releaseVersionBump(baseVersion, version);
    final wanted = switch (kind) {
      'major' => 'major',
      'minor' => 'minor',
      _ => 'patch',
    };
    if (bump != wanted) {
      refuse(
        SpecReleaseFolderRefusalCode.versionBump,
        'from $baseVersion, $version is '
        '${bump == null ? 'no major, minor or patch step' : 'a $bump step'}; '
        '${_a(kind)} $kind release is a $wanted step'
        '${kind == 'emergency' ? ' of the production release' : ''}',
        concerns: baseVersion,
      );
    }
  }

  final name = prmName ?? '$product.prm.tomspecs.yaml';
  final release = <String, String?>{
    'product': product,
    'version': version,
    'kind': kind,
    'line': line ?? _lineOf(version),
    'status': kNewReleaseStatus,
    'base': baseRelease?.release.version,
  };
  final builder = _PrmBuilder(model, schemas);
  builder.release(release);

  // The line checks: the new release taken as in work, after the others.
  final mine = [
    for (final r in releases)
      if (r.release.product == product) r,
  ];
  if (mine.isNotEmpty) {
    const probeName = '\u0000new';
    final probe = SpecDocument()..loadJson(builder.doc.toJson());
    probe.setFormField(builder.releaseForm, 'status', 'inWork');
    final probeRelease = SpecRelease.read(
      SpecDocumentSet(model, {probeName: probe}),
    )!;
    final findings = [
      for (final f in releaseLineFindings([...mine, probeRelease]))
        if (f.document == probeName) f,
    ];
    for (final f in findings) {
      if (f.code == SpecReleaseFindingCode.prmVersion) {
        refuse(
          SpecReleaseFolderRefusalCode.versionUsed,
          'the version $version of $product is the version of '
          '${f.concerns} already',
          concerns: f.concerns,
        );
      }
    }
    for (final f in findings) {
      if (f.code == SpecReleaseFindingCode.prmLineInWork) {
        refuse(
          SpecReleaseFolderRefusalCode.lineInWork,
          'line ${release['line']} of $product has ${f.concerns} in work '
          'already; one release that is not an emergency is in work per line',
          concerns: f.concerns,
        );
      }
    }
  }

  final documents = <String, SpecDocument>{};
  final stripped = <String, List<String>>{};
  if (base != null) {
    if (base.documents.isNotEmpty) {
      try {
        SpecDocumentSet.fromFragments(model, base.documents);
      } on SpecDocumentSetError catch (e) {
        refuse(
          SpecReleaseFolderRefusalCode.baseDocuments,
          "the base's documents do not form a document set: ${e.message}",
          set: e.toJson(),
        );
      }
    }
    for (final MapEntry(key: n, value: d) in base.documents.entries) {
      final copy = SpecDocument()..loadJson(d.toJson());
      copy.embeddedBinding = d.embeddedBinding;
      final paths = copy.changesPaths.toList()..sort();
      for (final p in paths) {
        copy.setChanges(p, const []);
      }
      if (paths.isNotEmpty) stripped[n] = paths;
      documents[n] = copy;
    }
  }

  final carriedDeps = <String>[], leftDeps = <String>[];
  final carriedSync = <String>[], leftSync = <String>[];
  final providers = <String>[];
  if (baseRelease != null) {
    if (baseRelease.dependencyChangesError != null) {
      refuse(
        SpecReleaseFolderRefusalCode.baseDependencyChanges,
        "the base's dependency changes do not read "
        '(${baseRelease.dependencyChangesError})',
        concerns: baseRelease.dependencyChangesPath,
      );
    }
    for (final p in baseRelease.providers) {
      builder.copyItem(base!.prm, p.path, 'providers', p.id);
      providers.add(p.id);
    }
    for (final s in baseRelease.syncPoints) {
      if (kOpenSyncPointStates.contains(s.state)) {
        builder.copyItem(base!.prm, s.path, 'synchronizationPoints', s.id);
        carriedSync.add(s.id);
      } else {
        leftSync.add(s.id);
      }
    }
    final entries = <Map<String, Object?>>[];
    for (final d in baseRelease.dependencyChanges) {
      if (kFinishedDependencyChangeStatuses.contains(d.status)) {
        leftDeps.add(d.id);
      } else {
        entries.add(_ownedBy(d, version));
        carriedDeps.add(d.id);
      }
    }
    if (entries.isNotEmpty) builder.dependencyChanges(entries);
  }

  if (date != null && date.isNotEmpty) {
    final from = release['base'];
    builder.revision(
      version: version,
      date: date,
      author: author == null || author.isEmpty ? kReleaseFolderAuthor : author,
      summary:
          'The release document of $product@$version ($kind) created'
          '${from == null ? '' : ' from its base $from'}.',
    );
  }

  return SpecReleaseFolder(
    prmName: name,
    prm: builder.doc,
    documents: documents,
    stripped: stripped,
    release: release,
    carriedDependencyChanges: carriedDeps,
    leftDependencyChanges: leftDeps,
    carriedSyncPoints: carriedSync,
    leftSyncPoints: leftSync,
    carriedProviders: providers,
  );
}

/// [d]'s entry as the release [version] carries it over: an entry this
/// release needs (`spec.neededBy.release` naming [version]) becomes its own,
/// the key dropped; any other unchanged.
Map<String, Object?> _ownedBy(SpecDependencyChange d, String version) {
  if (d.neededByVersion != version) return d.entry;
  final spec = d.entry['spec'];
  final neededBy = spec is Map ? spec['neededBy'] : null;
  if (neededBy is! Map) return d.entry;
  return {
    ...d.entry,
    'spec': {
      ...spec as Map<Object?, Object?>,
      'neededBy': {
        for (final e in neededBy.entries)
          if (e.key != 'release') e.key: e.value,
      },
    },
  };
}

/// Compares two semantic versions by precedence (Semantic Versioning, item 11): the
/// major, minor and patch numerically, then a version with a pre-release
/// below the same version without; pre-release identifiers numerically when
/// both are numbers, else by code units, a number below a word, fewer
/// identifiers below more. The build part is ignored. Negative when [a] is
/// below [b], 0 when equal, positive when above. Numbers are compared by
/// their digits (length, then code units), so no number is parsed.
int compareReleaseVersions(String a, String b) {
  final (ca, pa) = _split(a);
  final (cb, pb) = _split(b);
  for (var i = 0; i < 3; i++) {
    final c = _compareNumbers(ca[i], cb[i]);
    if (c != 0) return c;
  }
  if (pa == null && pb == null) return 0;
  if (pa == null) return 1;
  if (pb == null) return -1;
  final xa = pa.split('.'), xb = pb.split('.');
  for (var i = 0; i < xa.length && i < xb.length; i++) {
    final na = _numeric.hasMatch(xa[i]), nb = _numeric.hasMatch(xb[i]);
    final int c;
    if (na && nb) {
      c = _compareNumbers(xa[i], xb[i]);
    } else if (na) {
      c = -1;
    } else if (nb) {
      c = 1;
    } else {
      c = xa[i].compareTo(xb[i]);
    }
    if (c != 0) return c < 0 ? -1 : 1;
  }
  return xa.length.compareTo(xb.length);
}

/// Which part of [base]'s `major.minor.patch` rises to [version]: `major`
/// (minor and patch 0), `minor` (same major, patch 0), `patch` (same major
/// and minor), or `null` when none does in that form.
String? releaseVersionBump(String base, String version) {
  final (b, _) = _split(base);
  final (v, _) = _split(version);
  final major = _compareNumbers(v[0], b[0]);
  final minor = _compareNumbers(v[1], b[1]);
  final patch = _compareNumbers(v[2], b[2]);
  if (major > 0) return v[1] == '0' && v[2] == '0' ? 'major' : null;
  if (major < 0) return null;
  if (minor > 0) return v[2] == '0' ? 'minor' : null;
  if (minor < 0) return null;
  return patch > 0 ? 'patch' : null;
}

final RegExp _numeric = RegExp(r'^[0-9]+$');

(List<String>, String?) _split(String version) {
  var v = version;
  final plus = v.indexOf('+');
  if (plus >= 0) v = v.substring(0, plus);
  final dash = v.indexOf('-');
  final pre = dash >= 0 ? v.substring(dash + 1) : null;
  final core = (dash >= 0 ? v.substring(0, dash) : v).split('.');
  return (core, pre);
}

int _compareNumbers(String a, String b) {
  if (a.length != b.length) return a.length < b.length ? -1 : 1;
  final c = a.compareTo(b);
  return c < 0 ? -1 : (c > 0 ? 1 : 0);
}

/// The article before [word]: `an` before a vowel, else `a`.
String _a(String word) =>
    'aeiou'.contains(word.isEmpty ? 'x' : word[0]) ? 'an' : 'a';

String _lineOf(String version) {
  final dot = version.indexOf('.');
  return '${version.substring(0, dot)}.x';
}

/// Writes a new `PRM` along the model's member names.
class _PrmBuilder {
  _PrmBuilder(this.model, this.schemas)
    : tree = buildSomMetaTree(model, rootType: _prmRootType(model)) {
    doc.embeddedBinding = SpecEmbeddedBinding(model);
  }

  final SpecModel model;
  final SpecSchemaResolver? schemas;
  final SomMetaTree tree;
  final SpecDocument doc = SpecDocument();

  static String _prmRootType(SpecModel model) =>
      model.roots.firstWhere((r) => r.sectionId == kPrmRootSectionId).type;

  String get _root => tree.root.segment;

  String _member(String member) {
    final node = tree.root.childByMember(member);
    return node == null ? '$_root/$member' : '$_root/${node.segment}';
  }

  /// The release part's form path.
  String get releaseForm {
    final rel = tree.root.childByMember('release');
    final form = rel?.childByMember('content');
    return '${_member('release')}/${form?.segment ?? 'content'}';
  }

  void release(Map<String, String?> fields) {
    for (final MapEntry(:key, :value) in fields.entries) {
      if (value != null && value.isNotEmpty) {
        doc.setFormField(releaseForm, key, value);
      }
    }
  }

  /// Appends a copy of the list item [itemPath] of [from] to the list
  /// member [member] of the root, with the section id [id]: every value
  /// under the item but its heading change ids.
  void copyItem(SpecDocument from, String itemPath, String member, String id) {
    final newPath = doc.addListItem(_member(member), sectionId: id);
    final src = from.toJson();
    final dst = doc.toJson();
    bool under(String k) =>
        k == itemPath ||
        k.startsWith('$itemPath/') ||
        k.startsWith('$itemPath-');
    String re(String k) => '$newPath${k.substring(itemPath.length)}';
    for (final store in [
      'content',
      'forms',
      'headlines',
      'codeSpecs',
      'units',
    ]) {
      final values = src[store];
      if (values is! Map) continue;
      for (final MapEntry(:key, :value) in values.entries) {
        if (!under('$key')) continue;
        ((dst[store] ??= <String, Object?>{}) as Map)[re('$key')] = value;
      }
    }
    final lists = src['lists'];
    if (lists is Map) {
      for (final MapEntry(:key, :value) in lists.entries) {
        if (!under('$key') || value is! Map) continue;
        final ids = value['ids'];
        ((dst['lists'] ??= <String, Object?>{}) as Map)[re('$key')] = {
          'seq': value['seq'],
          'items': [for (final i in value['items'] as List) re('$i')],
          if (ids is Map)
            'ids': {
              for (final MapEntry(key: p, value: v) in ids.entries) re('$p'): v,
            },
        };
      }
    }
    doc.loadJson(dst);
  }

  /// The first entry of the revision history, when the model's release
  /// document has one.
  void revision({
    required String version,
    required String date,
    required String author,
    required String summary,
  }) {
    final list = tree.root.childByMember('revisionHistory');
    if (list == null) return;
    final item = doc.addListItem(
      _member('revisionHistory'),
      sectionId: 'RVENT-REVS-1',
    );
    doc.setHeadline(item, version);
    final form = '$item/content';
    doc.setFormField(form, 'version', version);
    doc.setFormField(form, 'date', date);
    doc.setFormField(form, 'author', author);
    doc.setFormField(form, 'summary', summary);
  }

  void dependencyChanges(List<Map<String, Object?>> entries) {
    final node = tree.root.childByMember('dependencyChanges');
    final content = node?.childByMember('content');
    doc.setEmbedded(
      '${_member('dependencyChanges')}/${content?.segment ?? 'content'}',
      entries,
      model: model,
      schemas: schemas,
    );
  }
}
