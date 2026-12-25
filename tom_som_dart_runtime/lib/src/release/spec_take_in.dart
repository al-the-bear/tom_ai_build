// A take-in: another line's released release merged into a release in work,
// as marked changes, up to the end of its Phase 3
// (`tom_specs_release_cycles.md` §RCY-PAR-TAK): [takeIn].
//
// A part of the team review merge's library, like the three-way merge it is
// built on: it finds a value's section in the released folder through the
// same paths canonical by section id.
part of '../spec_review_merge.dart';

/// Why [takeIn] refuses.
enum SpecTakeInRefusalCode {
  /// The release is the initial development: it has no base, so nothing to
  /// take in against.
  noBase,

  /// The release is past Phase 3: its results are replayed
  /// (`tomspecs :spec-replay`), not taken in.
  pastPhase3,

  /// The release taken in is not released.
  notReleased,

  /// Results flow forward only: a patch or emergency into the minor in work
  /// of its line, the production line into the major in work.
  wrongDirection,

  /// The base given is not in the base chains of both releases.
  baseMismatch,

  /// A document of the release does not hold a release (`PRM`), or the
  /// documents do not form a set.
  prmInvalid,
}

/// A refused take-in: nothing is written.
class SpecTakeInRefusal implements Exception {
  /// Why.
  final SpecTakeInRefusalCode code;

  /// In words.
  final String message;

  /// Creates a refusal.
  const SpecTakeInRefusal(this.code, this.message);

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {'code': code.name, 'message': message};

  @override
  String toString() => '${code.name}: $message';
}

/// One side of a take-in: its documents (one per root; fragments are the
/// caller's to assemble) and its release document.
class SpecTakeInSide {
  /// The documents, by name: one per root, the `PRM` aside.
  final Map<String, SpecDocument> documents;

  /// The release document (`PRM`).
  final SpecDocument prm;

  /// Creates a side.
  const SpecTakeInSide(this.documents, this.prm);
}

/// A taken-in change written as release change marks.
class SpecTakeInMark {
  /// The document's name.
  final String document;

  /// The value's path (an item: its path).
  final String path;

  /// The form field, `headline`, `codeSpec` or `units`; null for content or
  /// an item.
  final String? field;

  /// `added`, `removed`, `changed` or `moved`.
  final String kind;

  /// The qualified items it is attributed to (`1.0.2:CHI-ITEM-1`); empty
  /// when the released folder names none for its section (written plain).
  final List<String> items;

  /// Creates an entry.
  const SpecTakeInMark({
    required this.document,
    required this.path,
    this.field,
    required this.kind,
    required this.items,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'document': document,
    'path': path,
    'field': field,
    'kind': kind,
    'items': items,
  };
}

/// A taken-in change that meets a section of the release's impact set.
class SpecTakeInOverlap {
  /// The taken-in path.
  final String path;

  /// Its document root's section id.
  final String root;

  /// `written` or `reliedOn`: how the impact set lists the section.
  final String overlap;

  /// The impact set's section.
  final String section;

  /// Creates an entry.
  const SpecTakeInOverlap(this.path, this.root, this.overlap, this.section);

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'path': path,
    'root': root,
    'overlap': overlap,
    'section': section,
  };
}

/// What [takeIn] answers.
class SpecTakeInResult {
  /// The version taken in.
  final String version;

  /// Whether the version was taken in already (nothing new; nothing
  /// written).
  final bool alreadyTakenIn;

  /// The release's documents after the take-in, by name, and its `PRM`.
  final Map<String, SpecDocument> documents;

  /// The `PRM` with the take-in recorded.
  final SpecDocument? prm;

  /// The names of the documents the take-in changed.
  final List<String> changed;

  /// Per document, what the merge did.
  final Map<String, SpecThreeWayReport> merges;

  /// The marks written.
  final List<SpecTakeInMark> marks;

  /// The document-set checks over the merged set ([syncReport]).
  final Map<String, Object?>? checks;

  /// Whether an impact set was given.
  final bool impactChecked;

  /// Every taken-in path (document, path) — the changed paths.
  final List<(String, String)> changedPaths;

  /// The overlaps with the impact set.
  final List<SpecTakeInOverlap> overlaps;

  /// Creates a result.
  const SpecTakeInResult({
    required this.version,
    required this.alreadyTakenIn,
    this.documents = const {},
    this.prm,
    this.changed = const [],
    this.merges = const {},
    this.marks = const [],
    this.checks,
    this.impactChecked = false,
    this.changedPaths = const [],
    this.overlaps = const [],
  });

  /// The conflicts the take-in left, over every document.
  int get conflictCount =>
      merges.values.fold(0, (n, r) => n + r.conflicts.length);

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'version': version,
    'alreadyTakenIn': alreadyTakenIn,
    'changed': changed,
    'merges': {
      for (final MapEntry(:key, :value) in merges.entries) key: value.toJson(),
    },
    'marks': [for (final m in marks) m.toJson()],
    'conflicts': conflictCount,
    'checks': checks,
    'overlap': {
      'impactChecked': impactChecked,
      'changedPaths': [
        for (final (d, p) in changedPaths) {'document': d, 'path': p},
      ],
      'overlaps': [for (final o in overlaps) o.toJson()],
    },
  };
}

/// The release a `PRM` records, or a [SpecTakeInRefusal] naming [what].
SpecReleasePart _releaseOfPrm(SpecModel model, SpecDocument prm, String what) {
  SpecRelease? r;
  try {
    r = specReleaseOfPrm(model, prm);
  } on SpecDocumentSetError {
    r = null;
  }
  if (r == null) {
    throw SpecTakeInRefusal(
      SpecTakeInRefusalCode.prmInvalid,
      '$what holds no release (PRM)',
    );
  }
  return r.release;
}

/// `(major, minor)` of a release version, or null.
(int, int)? _majorMinor(String? v) {
  final m = RegExp(r'^([0-9]+)\.([0-9]+)\.').firstMatch(v ?? '');
  return m == null ? null : (int.parse(m.group(1)!), int.parse(m.group(2)!));
}

/// Whether results may flow from release [from] into release [into]
/// (`tom_specs_release_cycles.md` §RCY-PAR-FWD): forward only — an earlier
/// patch or emergency of the same major into a minor in work, an emergency
/// of the same line into a patch in work, an earlier major's line into a
/// major in work.
bool takeInFlowsForward(SpecReleasePart from, SpecReleasePart into) {
  final f = _majorMinor(from.version), i = _majorMinor(into.version);
  if (f == null || i == null) return false;
  if (compareReleaseVersions(from.version!, into.version!) >= 0) return false;
  return switch (into.kind) {
    'minor' =>
      f.$1 == i.$1 && (from.kind == 'patch' || from.kind == 'emergency'),
    'patch' => f == i && from.kind == 'emergency',
    'major' => f.$1 < i.$1,
    _ => false,
  };
}

/// Takes the released release [from] into the release in work [release],
/// against their common [base] (`tom_specs_release_cycles.md` §RCY-PAR-TAK):
///
/// 1. every document (per root, the `PRM` aside) is merged three-way
///    ([mergeThreeWay]), compared with the release's own change marks
///    accepted and keeping them, a value both changed differently keeping
///    the release's beside an `X-<n>` block;
/// 2. every change taken from [from] is written as release change marks
///    naming the qualified items of its section's heading change ids in
///    [from] (`1.0.2:CHI-ITEM-1`; an item [from] took in from a third
///    release keeps its own qualifier), and those items are added to the
///    heading change ids of the section it belongs to; a section [from]
///    names no item for takes the nearest ancestor's, else the change is
///    written plain;
/// 3. the `PRM`'s `takenIn` gets `{version, date, changeItems, how}`: the
///    qualified items the marks name, and the tool;
/// 4. the document-set checks ([syncReport]) run over the merged set;
/// 5. every taken-in path is set against [impact] (the release's impact
///    set: its `written` and `reliedOn` rows) — the overlap report.
///
/// Refused ([SpecTakeInRefusal], nothing changed): `noBase`, `pastPhase3`
/// ([phase] above 3), `notReleased`, `wrongDirection`, `baseMismatch` (the
/// base is not in both base chains, walked through [others], the product's
/// other release documents). A version taken in already answers
/// [SpecTakeInResult.alreadyTakenIn]. [author] and [at] attribute the marks.
SpecTakeInResult takeIn(
  SpecModel model, {
  required SpecTakeInSide release,
  required SpecTakeInSide from,
  required SpecTakeInSide base,
  required String date,
  List<SpecDocument> others = const [],
  Map<String, Object?>? impact,
  int? phase,
  String? author,
  String? at,
  SpecSchemaResolver? schemas,
}) {
  final rel = _releaseOfPrm(model, release.prm, 'the release');
  final frm = _releaseOfPrm(model, from.prm, 'the release taken in');
  final bas = _releaseOfPrm(model, base.prm, 'the base');
  final version = frm.version ?? '';

  if (rel.kind == 'initial') {
    throw const SpecTakeInRefusal(
      SpecTakeInRefusalCode.noBase,
      'the initial development has no base release to take in against',
    );
  }
  if (phase != null && phase > 3) {
    throw SpecTakeInRefusal(
      SpecTakeInRefusalCode.pastPhase3,
      'the release is in Phase $phase, past Phase 3: replay $version with '
      'tomspecs :spec-replay instead',
    );
  }
  if (frm.status != 'released') {
    throw SpecTakeInRefusal(
      SpecTakeInRefusalCode.notReleased,
      '$version is ${frm.status ?? 'without a status'}, not released',
    );
  }
  if (!takeInFlowsForward(frm, rel)) {
    throw SpecTakeInRefusal(
      SpecTakeInRefusalCode.wrongDirection,
      'results flow forward only: ${frm.kind} $version does not flow into '
      'the ${rel.kind} ${rel.version} (a patch or emergency into the minor '
      'of its major, the production line into the major)',
    );
  }
  final byVersion = <String, SpecReleasePart>{
    for (final p in [
      for (final d in others) _releaseOfPrm(model, d, 'a release'),
      bas,
      frm,
      rel,
    ])
      if (p.version != null) p.version!: p,
  };
  bool inChain(SpecReleasePart p) {
    final seen = <String>{};
    for (var b = p.base; b != null && b.isNotEmpty && seen.add(b);) {
      if (b == bas.version) return true;
      b = byVersion[b]?.base;
    }
    return false;
  }

  if (!inChain(rel) || !inChain(frm)) {
    throw SpecTakeInRefusal(
      SpecTakeInRefusalCode.baseMismatch,
      'the base ${bas.version} is not in the base chain of '
      '${!inChain(rel) ? 'the release ${rel.version}' : version}',
    );
  }
  if (rel.takenIn.any((t) => t.version == version)) {
    return SpecTakeInResult(version: version, alreadyTakenIn: true);
  }

  final refl = SpecReflection(model);
  String rootOf(SpecDocument d) => model.roots
      .firstWhere(
        (r) => d.hasValuesUnder(refl.rootSegment(r)),
        orElse: () => model.roots.first,
      )
      .type;
  Map<String, (String, SpecDocument)> byRoot(Map<String, SpecDocument> m) => {
    for (final MapEntry(:key, :value) in m.entries) rootOf(value): (key, value),
  };
  final rb = byRoot(release.documents),
      fb = byRoot(from.documents),
      bb = byRoot(base.documents);

  String qualify(String item) => item.contains(':') ? item : '$version:$item';
  final out = <String, SpecDocument>{
    for (final MapEntry(:key, :value) in release.documents.entries) key: value,
  };
  final changed = <String>[];
  final merges = <String, SpecThreeWayReport>{};
  final marks = <SpecTakeInMark>[];
  final paths = <(String, String)>[];
  final roots = {...rb.keys, ...fb.keys}.toList()..sort();
  for (final root in roots) {
    final name = rb[root]?.$1 ?? fb[root]!.$1;
    final ours = rb[root]?.$2 ?? SpecDocument();
    final theirs = fb[root]?.$2 ?? SpecDocument();
    final r = mergeThreeWay(
      bb[root]?.$2 ?? SpecDocument(),
      ours,
      theirs,
      SpecThreeWayOptions(
        model: model,
        oursLabel: 'release',
        theirsLabel: 'take_in',
        view: releaseCleanText,
        conflictKeepsOurs: true,
        mergeChangeIds: false,
      ),
    );
    final merged = r.merged;
    final theirCanon = _CanonicalPaths(theirs, refl);
    final theirIds = _Side(theirs, refl).byId;
    final oursCanon = _CanonicalPaths(ours, refl);
    final oursIds = _Side(ours, refl).byId;
    var mergedCanon = _CanonicalPaths(merged, refl);

    /// The path in [doc] of the node at merged [path].
    String? pathIn(
      String path,
      _CanonicalPaths canon,
      Map<String, String> ids,
    ) {
      final c = mergedCanon.of(path);
      final direct = canon.pathOf(c);
      if (direct != null) return direct;
      final m = RegExp(r'#([^/#]+)(/.*)?$').firstMatch(c);
      if (m == null) return null;
      final at = ids[m.group(1)!];
      if (at == null) return null;
      final item = canon.pathOf(at);
      return item == null ? null : '$item${m.group(2) ?? ''}';
    }

    /// The qualified items of the section at their [section] path, or its
    /// nearest ancestor naming any.
    List<String> itemsAt(String? section) {
      for (var s = section; s != null && s.isNotEmpty;) {
        final ids = theirs.changes(s);
        if (ids != null && ids.isNotEmpty) {
          return [for (final x in ids) qualify(x)];
        }
        // An item's parent is its list (`<list>-<n>`), a list's or a
        // section's the section above.
        final parent = RegExp(r'-[0-9]+$').hasMatch(s)
            ? _listOfItem(s)
            : specParentPath(s);
        if (parent == s) break;
        s = parent;
      }
      return const [];
    }

    SpecChangeWriter? writer(List<String> items) => items.isEmpty
        ? null
        : SpecChangeWriter(
            merged,
            SpecChangeContext(items, author: author, at: at),
            model: model,
            schemas: schemas,
          );

    // Items added from theirs: their heading change ids qualified.
    for (final a in r.report.added.where((x) => x.from == 'theirs')) {
      for (final p in merged.changesPaths.toList()) {
        if (_under(p, a.path)) {
          merged.setChanges(p, [
            for (final x in merged.changes(p)!) qualify(x),
          ]);
        }
      }
      final items = itemsAt(pathIn(a.path, theirCanon, theirIds));
      writer(items)?.recordChange(a.path);
      marks.add(
        SpecTakeInMark(
          document: name,
          path: a.path,
          kind: 'added',
          items: items,
        ),
      );
      paths.add((name, a.path));
    }
    // Items removed or moved by theirs: recorded on the list or the item.
    for (final x in r.report.removed.where((x) => x.from == 'theirs')) {
      final list = _listOfItem(x.path);
      final items = itemsAt(pathIn(list, theirCanon, theirIds) ?? list);
      final at = pathIn(list, mergedCanon, _Side(merged, refl).byId) ?? list;
      writer(items)?.recordChange(at);
      marks.add(
        SpecTakeInMark(
          document: name,
          path: x.path,
          kind: 'removed',
          items: items,
        ),
      );
      paths.add((name, x.path));
    }
    for (final x in r.report.moved.where((x) => x.from == 'theirs')) {
      final items = itemsAt(pathIn(x.path, theirCanon, theirIds));
      writer(items)?.recordChange(x.path);
      marks.add(
        SpecTakeInMark(
          document: name,
          path: x.path,
          kind: 'moved',
          items: items,
        ),
      );
      paths.add((name, x.path));
    }
    mergedCanon = _CanonicalPaths(merged, refl);
    // Values taken from theirs: written as marks against the release's.
    final added = [
      for (final a in r.report.added)
        if (a.from == 'theirs') a.path,
    ];
    for (final v in r.report.merged.where((x) => x.from == 'theirs')) {
      if (_underAny(v.path, added)) continue;
      final field = switch (v.field) {
        'headline' => kSpecHeadlineField,
        final f => f,
      };
      final section = SpecChangeWriter.sectionOf(v.path, field);
      final items = itemsAt(pathIn(section, theirCanon, theirIds));
      marks.add(
        SpecTakeInMark(
          document: name,
          path: v.path,
          field: v.field,
          kind: v.kind,
          items: items,
        ),
      );
      paths.add((name, v.path));
      final w = writer(items);
      if (w == null) continue;
      if (field == 'codeSpec' || field == 'units' || field == 'changes') {
        w.recordChange(section);
        continue;
      }
      final textual =
          field == kSpecHeadlineField || _isText(refl, v.path, field);
      if (!textual) {
        w.recordChange(section);
        continue;
      }
      String read(SpecDocument d, String? p) => p == null
          ? ''
          : (field == kSpecHeadlineField
                    ? d.headline(p)
                    : field == null
                    ? d.content(p)
                    : d.formField(p, field)) ??
                '';
      final taken = read(merged, v.path);
      final earlier = read(ours, pathIn(v.path, oursCanon, oursIds));
      // Back to the release's value, then their value written over it.
      void put(String text) {
        if (field == kSpecHeadlineField) {
          merged.setHeadline(v.path, text);
        } else if (field == null) {
          merged.setContent(v.path, text);
        } else {
          merged.setFormField(v.path, field, text);
        }
      }

      put(earlier);
      w.setValue(v.path, field, taken);
    }
    merges[name] = r.report;
    if (jsonEncode(merged.toJson()) != jsonEncode(ours.toJson())) {
      out[name] = merged;
      changed.add(name);
    }
  }

  // The take-in recorded in the PRM.
  final prm = SpecDocument()..loadJson(release.prm.toJson());
  final kindName = (frm.kind ?? 'release');
  _addReleaseEntry(
    model,
    prm,
    'takenIn',
    '${kindName[0].toUpperCase()}${kindName.substring(1)} $version taken in',
    {
      'version': version,
      'date': date,
      'changeItems': _itemsOf(marks),
      'how': 'tomspecs :spec-take-in',
    },
  );

  // The document-set checks over the merged set.
  Map<String, Object?>? checks;
  try {
    checks = syncReport(
      SpecDocumentSet(model, {...out, 'prm.tomspecs.yaml': prm}),
    ).toJson();
  } on SpecDocumentSetError catch (e) {
    throw SpecTakeInRefusal(
      SpecTakeInRefusalCode.prmInvalid,
      'the merged documents do not form a set: $e',
    );
  }

  // The overlap with the impact set.
  final overlaps = <SpecTakeInOverlap>[];
  if (impact != null) {
    for (final (kind, key) in [
      ('written', 'written'),
      ('reliedOn', 'reliedOn'),
    ]) {
      for (final row in (impact[key] as List?) ?? const []) {
        if (row is! Map || row['path'] is! String) continue;
        final section = row['path'] as String;
        for (final (_, p) in paths) {
          if (_meets(p, section)) {
            overlaps.add(
              SpecTakeInOverlap(p, p.split('/').first, kind, section),
            );
          }
        }
      }
    }
  }
  return SpecTakeInResult(
    version: version,
    alreadyTakenIn: false,
    documents: out,
    prm: prm,
    changed: changed,
    merges: merges,
    marks: marks,
    checks: checks,
    impactChecked: impact != null,
    changedPaths: paths,
    overlaps: overlaps,
  );
}

/// The qualified items [marks] name, each once in the order they first
/// appear, comma-separated; null when they name none.
String? _itemsOf(List<SpecTakeInMark> marks) {
  final items = <String>{for (final m in marks) ...m.items};
  return items.isEmpty ? null : items.join(', ');
}

/// The path of the `PRM`'s release part list [member] (`takenIn`, `replays`,
/// `owedReplays`).
String _releaseList(SpecModel model, String member) {
  final refl = SpecReflection(model);
  final root = model.roots.firstWhere((r) => r.sectionId == kPrmRootSectionId);
  final cls = refl.classNamed(root.type);
  final release = cls?.fieldNamed('release');
  final relClass = refl.classNamed(release?.type);
  final list = relClass?.fieldNamed(member);
  return [
    refl.rootSegment(root),
    release == null ? 'release' : refl.fieldSegment(release),
    list == null ? member : refl.fieldSegment(list),
  ].join('/');
}

/// The form segment of an entry of the release part's list [member].
String _releaseEntryForm(SpecModel model, String member) {
  final refl = SpecReflection(model);
  final cls = refl.classNamed(
    model.roots.firstWhere((r) => r.sectionId == kPrmRootSectionId).type,
  );
  final relClass = refl.classNamed(cls?.fieldNamed('release')?.type);
  final entry = refl.classNamed(relClass?.fieldNamed(member)?.elementType);
  final form = _classField(entry, 'content', SpecFieldKind.form);
  return form == null ? 'content' : refl.fieldSegment(form);
}

/// Adds an entry to the release part's list [member] of [prm]: its id the
/// next number of the list's pattern, its [headline], its form [values]
/// (a `null` value left out). Answers the entry's path.
String _addReleaseEntry(
  SpecModel model,
  SpecDocument prm,
  String member,
  String headline,
  Map<String, String?> values,
) {
  final listPath = _releaseList(model, member);
  final pattern = SpecReflection(
    model,
  ).resolve(listPath)?.field?.sectionIdPattern;
  final stem = pattern == null
      ? listPath.split('/').last.replaceFirst(RegExp(r'-LST$'), '')
      : pattern.replaceFirst(RegExp(r'-?x+$'), '');
  var next = 1;
  for (final id in prm.listItems(listPath).map(prm.itemSectionId)) {
    final m = RegExp('^${RegExp.escape(stem)}-([0-9]+)\$').firstMatch(id ?? '');
    if (m != null && int.parse(m.group(1)!) >= next) {
      next = int.parse(m.group(1)!) + 1;
    }
  }
  final count = prm.listItems(listPath).length + 1;
  if (count > next) next = count;
  final item = prm.addListItem(listPath, sectionId: '$stem-$next');
  prm.setHeadline(item, headline);
  final form = '$item/${_releaseEntryForm(model, member)}';
  for (final MapEntry(:key, :value) in values.entries) {
    if (value != null) prm.setFormField(form, key, value);
  }
  return item;
}

/// The list path of the item at [item] (`<list>-<n>`).
String _listOfItem(String item) => item.replaceFirst(RegExp(r'-[0-9]+$'), '');

/// Whether [a] and [b] meet: one is the other, or lies under it — a list's
/// items (`<list>-<n>`) under the list.
bool _meets(String a, String b) {
  bool under(String x, String y) =>
      x == y ||
      x.startsWith('$y/') ||
      RegExp('^${RegExp.escape(y)}-[0-9]+(/|\$)').hasMatch(x);
  return under(a, b) || under(b, a);
}
