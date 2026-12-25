/// The impact set of a release's change set (RC-T4,
/// `tom_specs_release_cycles.md` §RCY-PTH-P0): the impact walk's rows with the
/// change analyst's verdicts, turned into the sections a release **writes**
/// and **relies on**, the CodeSpecs areas and IR documents they route to,
/// the tests mapped to them and the code citing them — per change item and
/// in total.
///
/// The verdicts are given **per subtree** (TD-21): a verdict on a path
/// applies to everything below it unless a deeper path overrides it, for the
/// change items it names (all of the file's when it names none). They live in
/// the release folder's `impact/verdicts.yaml`
/// ([SpecImpactVerdicts.read]); `impact/evaluation.md` is generated from them
/// ([impactEvaluationMarkdown]).
///
/// [impactSet] is pure: the walk ([SpecImpactRootWalk.fromJson] reads its
/// `--json` output), the verdicts, the area catalogue and — where the release
/// has reached them — the extracts, the back-link index and the test mapping
/// are given to it. Reading and writing files is the caller's
/// (`tomspecs :spec-impact-set`).
library;

import '../spec_codespecs_extract.dart';
import '../spec_embedded.dart';
import '../spec_impact_walk.dart';
import '../spec_markdown_table.dart';

/// The format of the impact set file.
const String kImpactSetFormat = 'impact-set';

/// The impact set file's format version.
const int kImpactSetFormatVersion = 1;

/// A verdict of the change analyst.
enum SpecImpactVerdictKind {
  /// The change items write the section.
  affected,

  /// The change items read the section without writing it.
  needed,

  /// The change items do not touch the section.
  unaffected,
}

/// Why verdicts or a test mapping are not read.
enum SpecImpactSetRefusalCode {
  /// The verdicts file does not read as the verdicts shape.
  verdictsInvalid,

  /// The test mapping does not read as its shape.
  testsMapInvalid,
}

/// Input [SpecImpactVerdicts.read] or [readImpactTestsMap] does not take.
class SpecImpactSetRefusal implements Exception {
  /// Why.
  final SpecImpactSetRefusalCode code;

  /// What is wrong, in words.
  final String message;

  /// Creates a refusal.
  const SpecImpactSetRefusal(this.code, this.message);

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {'code': code.name, 'message': message};

  @override
  String toString() => 'SpecImpactSetRefusal(${code.name}): $message';
}

/// One verdict: a path and everything below it, for some change items.
class SpecImpactVerdict {
  /// The document path the verdict is given on.
  final String path;

  /// The verdict as written (`affected`, `needed`, `unaffected`); anything
  /// else is the finding `invalidVerdict`.
  final String verdict;

  /// The change items it is given for; null: every change item of the file.
  final List<String>? changeItems;

  /// Why, in words (carried into `evaluation.md`).
  final String? reason;

  /// Creates a verdict.
  const SpecImpactVerdict(
    this.path,
    this.verdict, {
    this.changeItems,
    this.reason,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'path': path,
    'verdict': verdict,
    if (changeItems != null) 'changeItems': changeItems,
    if (reason != null) 'reason': reason,
  };
}

/// The change analyst's verdicts (`impact/verdicts.yaml`):
///
/// ```yaml
/// changeItems: [CHI-ITEM-1, CHI-ITEM-3]   # the change set judged
/// verdicts:
///   - path: SBP                           # applies to the whole subtree
///     verdict: unaffected
///   - path: SBP/requirements/FRE-REQU-LST-2
///     verdict: affected
///     changeItems: [CHI-ITEM-3]           # default: every item above
///     reason: The export gains an audit.
/// ```
class SpecImpactVerdicts {
  /// The change items judged, in order.
  final List<String> changeItems;

  /// The verdicts, in the file's order.
  final List<SpecImpactVerdict> verdicts;

  /// Creates verdicts.
  const SpecImpactVerdicts(this.changeItems, this.verdicts);

  /// The verdicts of the YAML [text]. Throws a [SpecImpactSetRefusal]
  /// (`verdictsInvalid`).
  static SpecImpactVerdicts read(String text) {
    Never invalid(String why) => throw SpecImpactSetRefusal(
      SpecImpactSetRefusalCode.verdictsInvalid,
      'the verdicts do not read: $why',
    );
    final parsed = parseEmbeddedYaml(text);
    if (parsed.errors.isNotEmpty) {
      // The parser's message is its own and differs between runtimes; the
      // line is the contract.
      final line = parsed.errors.first.$2;
      invalid('the YAML does not parse${line == null ? '' : ' at line $line'}');
    }
    final value = parsed.value;
    if (value is! Map) invalid('the file is no map');
    List<String> strings(Object? v, String where) {
      if (v == null) return const [];
      if (v is! List || v.any((e) => e is! String)) {
        invalid('$where is no list of strings');
      }
      return v.cast<String>();
    }

    final items = strings(value['changeItems'], 'changeItems');
    final list = value['verdicts'];
    if (list is! List) invalid('verdicts is no list');
    final verdicts = <SpecImpactVerdict>[];
    for (var i = 0; i < list.length; i++) {
      final e = list[i];
      if (e is! Map || e['path'] is! String || e['verdict'] is! String) {
        invalid('verdict ${i + 1} has no path or no verdict');
      }
      final reason = e['reason'];
      if (reason != null && reason is! String) {
        invalid('verdict ${i + 1}: reason is no text');
      }
      verdicts.add(
        SpecImpactVerdict(
          e['path'] as String,
          e['verdict'] as String,
          changeItems: e['changeItems'] == null
              ? null
              : strings(e['changeItems'], 'verdict ${i + 1}: changeItems'),
          reason: reason as String?,
        ),
      );
    }
    return SpecImpactVerdicts(items, verdicts);
  }

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'changeItems': changeItems,
    'verdicts': [for (final v in verdicts) v.toJson()],
  };
}

/// One test of the Phase 5 test mapping and the sections it tests.
class SpecImpactTestMapping {
  /// The test (its name or file).
  final String test;

  /// The sections it tests: document paths or section ids.
  final List<String> sections;

  /// Creates a mapping.
  const SpecImpactTestMapping(this.test, this.sections);
}

/// The test mapping of the YAML (or JSON) [text]:
///
/// ```yaml
/// tests:
///   - test: test/tenant_export_test.dart
///     sections: [FRE-REQU-1, SBP/requirements/FRE-REQU-LST-1]
/// ```
///
/// Throws a [SpecImpactSetRefusal] (`testsMapInvalid`).
List<SpecImpactTestMapping> readImpactTestsMap(String text) {
  Never invalid(String why) => throw SpecImpactSetRefusal(
    SpecImpactSetRefusalCode.testsMapInvalid,
    'the test mapping does not read: $why',
  );
  final parsed = parseEmbeddedYaml(text);
  if (parsed.errors.isNotEmpty) {
    // The parser's message is its own and differs between runtimes; the
    // line is the contract.
    final line = parsed.errors.first.$2;
    invalid('the YAML does not parse${line == null ? '' : ' at line $line'}');
  }
  final value = parsed.value;
  if (value is! Map || value['tests'] is! List) invalid('it has no tests list');
  final out = <SpecImpactTestMapping>[];
  for (final e in value['tests'] as List) {
    if (e is! Map ||
        e['test'] is! String ||
        e['sections'] is! List ||
        (e['sections'] as List).any((s) => s is! String)) {
      invalid('a test has no name or no list of sections');
    }
    out.add(
      SpecImpactTestMapping(
        e['test'] as String,
        (e['sections'] as List).cast<String>(),
      ),
    );
  }
  return out;
}

/// What is wrong with the verdicts against the walk.
enum SpecImpactFindingCode {
  /// A section of the walk without a verdict for a change item (the topmost
  /// such section is named, not each one below it).
  missingVerdict,

  /// A verdict on a path the walk does not hold.
  unknownPath,

  /// A verdict that is none of `affected`, `needed`, `unaffected`.
  invalidVerdict,

  /// A verdict naming a change item the file does not judge.
  unknownChangeItem,

  /// Two verdicts on one path for one change item.
  duplicateVerdict,

  /// No change item is judged.
  noChangeItems,
}

/// One finding of [impactSet]: the set is not written while there is one.
class SpecImpactFinding {
  /// What.
  final SpecImpactFindingCode code;

  /// The path it concerns, null for the file as a whole.
  final String? path;

  /// The change items it concerns.
  final List<String> changeItems;

  /// What is wrong, in words.
  final String message;

  /// Creates a finding.
  const SpecImpactFinding(this.code, this.path, this.changeItems, this.message);

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'code': code.name,
    'path': path,
    'changeItems': changeItems,
    'message': message,
  };
}

/// What [impactSet] answers.
class SpecImpactSet {
  /// The findings; the set is written only without any.
  final List<SpecImpactFinding> findings;

  /// The impact set (the file's value); null with findings.
  final Map<String, Object?>? data;

  /// Creates a result.
  const SpecImpactSet(this.findings, this.data);

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'findings': [for (final f in findings) f.toJson()],
    'set': data,
  };
}

/// Whether the path [section] holds [path]: the path itself, a path below
/// it, or (a list) one of its items and below.
bool _covers(String section, String path) {
  if (path == section || path.startsWith('$section/')) return true;
  if (!path.startsWith('$section-')) return false;
  var k = section.length + 1;
  final start = k;
  while (k < path.length &&
      path.codeUnitAt(k) >= 0x30 &&
      path.codeUnitAt(k) <= 0x39) {
    k++;
  }
  return k > start && (k == path.length || path.codeUnitAt(k) == 0x2F);
}

/// The IR document of [area]: `<CE-CODE>_<canonical id in snake case>.ir.yaml`
/// (`CE-DB_data_access.ir.yaml`).
String codeSpecsIrDocument(CodeSpecsArea area) {
  final snake = area.canonicalId
      .replaceAllMapped(
        RegExp(r'([a-z0-9])([A-Z])'),
        (m) => '${m.group(1)}_${m.group(2)}',
      )
      .toLowerCase();
  return '${area.code}_$snake.ir.yaml';
}

class _Row {
  _Row(this.row, this.root);
  final SpecImpactRow row;
  final String root;
  final Map<String, SpecImpactVerdictKind> verdicts = {};
  String get ownId => row.chain.split(' > ').last;
  bool get identified =>
      row.kind == SpecImpactRowKind.item || row.kind == SpecImpactRowKind.root;
  List<String> itemsWith(SpecImpactVerdictKind kind, List<String> order) => [
    for (final i in order)
      if (verdicts[i] == kind) i,
  ];
}

/// The impact set of [walk] under [verdicts]:
///
/// 1. the verdicts are checked against the walk (`unknownPath`,
///    `invalidVerdict`, `unknownChangeItem`, `duplicateVerdict`,
///    `noChangeItems`), and every row gets, per change item, the verdict of
///    the deepest verdict path above it (a verdict on a list covers its
///    items); a row without one is `missingVerdict` (the topmost such row);
///    with any finding nothing else is answered;
/// 2. **written**: the rows some change item gives `affected`; **relied
///    on**: the rows some gives `needed` and none `affected`; each row with
///    its change items (`unaffected` rows are left out);
/// 3. **areas**: the CodeSpecs areas of [catalog] the rows route to — a row
///    routed `feedsCode` by its parts, and, with [extracts], each extract
///    entry by the deepest row above its value — with their IR documents;
/// 4. **tests**: the mapped tests ([tests]) whose sections name a row (its
///    path, a path above it, or the section id of an item or root row);
/// 5. **code**: the declarations of the back-link index ([backlinks],
///    `codespecs-backlinks`) citing a row: a token naming an extract entry of
///    the row (with [extracts]) or the section id of an item or root row;
/// 6. per change item the same, as paths, area codes, tests and code places;
/// 7. the size measure (`measure`): the subtrees written — one per
///    `affected` verdict —, the sections and documents written, and the new
///    documents (written, but absent from the project).
///
/// Without extracts the areas come from the routing alone; without a test
/// mapping or a back-link index tests and code are empty; each absence is
/// noted in `notes`.
SpecImpactSet impactSet({
  required List<SpecImpactRootWalk> walk,
  required SpecImpactVerdicts verdicts,
  required CodeSpecsAreaCatalog catalog,
  List<CodeSpecsExtract>? extracts,
  Map<String, Object?>? backlinks,
  List<SpecImpactTestMapping>? tests,
  String? product,
  String? version,
}) {
  final findings = <SpecImpactFinding>[];
  final rows = [
    for (final w in walk)
      for (final r in w.rows) _Row(r, w.sectionId),
  ];
  final paths = {for (final r in rows) r.row.path};

  // 1. The verdicts.
  final items = [...verdicts.changeItems];
  if (items.isEmpty) {
    for (final v in verdicts.verdicts) {
      for (final i in v.changeItems ?? const <String>[]) {
        if (!items.contains(i)) items.add(i);
      }
    }
  }
  if (items.isEmpty) {
    findings.add(
      const SpecImpactFinding(
        SpecImpactFindingCode.noChangeItems,
        null,
        [],
        'the verdicts judge no change item',
      ),
    );
  }
  final valid = <(SpecImpactVerdict, SpecImpactVerdictKind, List<String>)>[];
  final seen = <String, Set<String>>{};
  for (final v in verdicts.verdicts) {
    final kind = SpecImpactVerdictKind.values
        .where((k) => k.name == v.verdict)
        .firstOrNull;
    final its = v.changeItems ?? items;
    var ok = true;
    if (!paths.contains(v.path)) {
      findings.add(
        SpecImpactFinding(
          SpecImpactFindingCode.unknownPath,
          v.path,
          its,
          'the walk holds no section ${v.path}',
        ),
      );
      ok = false;
    }
    if (kind == null) {
      findings.add(
        SpecImpactFinding(
          SpecImpactFindingCode.invalidVerdict,
          v.path,
          its,
          '"${v.verdict}" is none of affected, needed, unaffected',
        ),
      );
      ok = false;
    }
    final unknown = [
      for (final i in its)
        if (!items.contains(i)) i,
    ];
    if (unknown.isNotEmpty) {
      findings.add(
        SpecImpactFinding(
          SpecImpactFindingCode.unknownChangeItem,
          v.path,
          unknown,
          'the verdict on ${v.path} names ${unknown.join(', ')}, which the '
          'file does not judge',
        ),
      );
      ok = false;
    }
    final before = seen.putIfAbsent(v.path, () => <String>{});
    final twice = [
      for (final i in its)
        if (before.contains(i)) i,
    ];
    before.addAll(its);
    if (twice.isNotEmpty) {
      findings.add(
        SpecImpactFinding(
          SpecImpactFindingCode.duplicateVerdict,
          v.path,
          twice,
          '${v.path} has two verdicts for ${twice.join(', ')}',
        ),
      );
      ok = false;
    }
    if (ok) valid.add((v, kind!, its));
  }

  final missing = <String>[];
  for (final r in rows) {
    final lacking = <String>[];
    for (final i in items) {
      (SpecImpactVerdict, SpecImpactVerdictKind, List<String>)? best;
      for (final e in valid) {
        if (!e.$3.contains(i) || !_covers(e.$1.path, r.row.path)) continue;
        if (best == null || e.$1.path.length > best.$1.path.length) best = e;
      }
      if (best == null) {
        lacking.add(i);
      } else {
        r.verdicts[i] = best.$2;
      }
    }
    if (lacking.isEmpty || missing.any((m) => _covers(m, r.row.path))) {
      continue;
    }
    missing.add(r.row.path);
    findings.add(
      SpecImpactFinding(
        SpecImpactFindingCode.missingVerdict,
        r.row.path,
        lacking,
        '${r.row.path} and the sections below it have no verdict for '
        '${lacking.join(', ')}',
      ),
    );
  }
  if (findings.isNotEmpty) return SpecImpactSet(findings, null);

  // 2. Written and relied on.
  final written = [
    for (final r in rows)
      if (r.itemsWith(SpecImpactVerdictKind.affected, items).isNotEmpty) r,
  ];
  final relied = [
    for (final r in rows)
      if (r.itemsWith(SpecImpactVerdictKind.affected, items).isEmpty &&
          r.itemsWith(SpecImpactVerdictKind.needed, items).isNotEmpty)
        r,
  ];
  final scoped = {
    for (final r in [...written, ...relied]) r.row.path: r,
  };
  List<String> rowItems(_Row r) {
    final w = r.itemsWith(SpecImpactVerdictKind.affected, items);
    return w.isNotEmpty ? w : r.itemsWith(SpecImpactVerdictKind.needed, items);
  }

  Map<String, Object?> rowJson(_Row r) => {
    'path': r.row.path,
    'root': r.root,
    'chain': r.row.chain,
    'kind': r.row.kind.value,
    'routing': r.row.routing,
    'routingValues': r.row.routingValues,
    'changeItems': rowItems(r),
  };

  /// The deepest row at or above [path] (the section a value sits in): the
  /// path, then each shorter one, looked up.
  final byPath = {for (final r in rows) r.row.path: r};
  _Row? sectionOf(String path) {
    var p = path;
    while (true) {
      final r = byPath[p];
      if (r != null) return r;
      final slash = p.lastIndexOf('/');
      if (slash <= 0) return null;
      p = p.substring(0, slash);
    }
  }

  // 3. Areas.
  final areaRows = <String, List<_Row>>{};
  void areaHit(String code, _Row r) {
    final list = areaRows.putIfAbsent(code, () => []);
    if (!list.contains(r)) list.add(r);
  }

  for (final r in scoped.values) {
    if (r.row.routing != 'feedsCode') continue;
    for (final part in r.row.routingValues) {
      for (final a in catalog.areas) {
        if (a.part == part) areaHit(a.code, r);
      }
    }
  }
  final entryRows = <CodeSpecsExtractEntry, _Row>{};
  for (final x in extracts ?? const <CodeSpecsExtract>[]) {
    for (final e in x.entries) {
      final r = sectionOf(e.path);
      if (r == null) continue;
      entryRows[e] = r;
      if (scoped.containsKey(r.row.path)) areaHit(x.area.code, r);
    }
  }

  List<String> pathsOf(Iterable<_Row> hit, List<_Row> among) => [
    for (final r in among)
      if (hit.contains(r)) r.row.path,
  ];
  List<String> itemsOf(Iterable<_Row> hit) => [
    for (final i in items)
      if (hit.any((r) => rowItems(r).contains(i))) i,
  ];

  final areas = <Map<String, Object?>>[];
  for (final a in catalog.areas) {
    final hit = areaRows[a.code];
    if (hit == null) continue;
    areas.add({
      'area': a.code,
      'part': a.part,
      'ir': 'irspecs/${codeSpecsIrDocument(a)}',
      'written': pathsOf(hit, written),
      'reliedOn': pathsOf(hit, relied),
      'changeItems': itemsOf(hit),
    });
  }

  // 4. Tests.
  final testList = <Map<String, Object?>>[];
  final testRows = <String, List<_Row>>{};
  for (final t in tests ?? const <SpecImpactTestMapping>[]) {
    final hit = [
      for (final r in scoped.values)
        if (t.sections.any(
          (s) => _covers(s, r.row.path) || (r.identified && r.ownId == s),
        ))
          r,
    ];
    if (hit.isEmpty) continue;
    testRows[t.test] = hit;
    testList.add({
      'test': t.test,
      'written': pathsOf(hit, written),
      'reliedOn': pathsOf(hit, relied),
      'changeItems': itemsOf(hit),
    });
  }

  // 5. Code.
  final codeList = <Map<String, Object?>>[];
  final codeRows = <String, List<_Row>>{};
  final declarations = (backlinks?['declarations'] as List?) ?? const [];
  for (final raw in declarations) {
    final d = (raw as Map).cast<String, Object?>();
    final tokens = [for (final t in (d['tokens'] as List?) ?? const []) '$t'];
    final hit = <_Row>[];
    for (final MapEntry(key: e, value: r) in entryRows.entries) {
      if (!scoped.containsKey(r.row.path) || hit.contains(r)) continue;
      if (tokens.contains(e.sectionId) || tokens.contains(e.instanceId)) {
        hit.add(r);
      }
    }
    for (final r in scoped.values) {
      if (r.identified && tokens.contains(r.ownId) && !hit.contains(r)) {
        hit.add(r);
      }
    }
    if (hit.isEmpty) continue;
    final place = '${d['file']}:${d['line']}';
    codeRows[place] = hit;
    codeList.add({
      'locus': d['locus'],
      'package': d['package'],
      'name': d['name'],
      'file': d['file'],
      'line': d['line'],
      'written': pathsOf(hit, written),
      'reliedOn': pathsOf(hit, relied),
      'changeItems': itemsOf(hit),
    });
  }

  // 6. Per change item.
  final byItem = <String, Object?>{};
  for (final i in items) {
    bool has(_Row r, SpecImpactVerdictKind k) => r.verdicts[i] == k;
    bool touches(List<_Row> hit) => hit.any(
      (r) =>
          has(r, SpecImpactVerdictKind.affected) ||
          has(r, SpecImpactVerdictKind.needed),
    );
    byItem[i] = {
      'written': [
        for (final r in rows)
          if (has(r, SpecImpactVerdictKind.affected)) r.row.path,
      ],
      'reliedOn': [
        for (final r in rows)
          if (has(r, SpecImpactVerdictKind.needed)) r.row.path,
      ],
      'areas': [
        for (final a in catalog.areas)
          if (areaRows[a.code] case final hit? when touches(hit)) a.code,
      ],
      'tests': [
        for (final MapEntry(:key, :value) in testRows.entries)
          if (touches(value)) key,
      ],
      'code': [
        for (final MapEntry(:key, :value) in codeRows.entries)
          if (touches(value)) key,
      ],
    };
  }

  // 7. The size measure: the subtrees written (each `affected` verdict is
  // one: the analyst sets a verdict on the item a change writes — a
  // requirement, an entity, an operation —, not on each of its fields), the
  // sections and documents written, and the documents written that the
  // project does not have yet.
  final subtrees = <String>[];
  for (final (v, kind, _) in valid) {
    if (kind == SpecImpactVerdictKind.affected && !subtrees.contains(v.path)) {
      subtrees.add(v.path);
    }
  }
  final absent = {
    for (final w in walk)
      if (!w.present) w.sectionId,
  };
  final documents = <String>[];
  for (final r in written) {
    if (!documents.contains(r.root)) documents.add(r.root);
  }

  return SpecImpactSet(const [], {
    'format': kImpactSetFormat,
    'formatVersion': kImpactSetFormatVersion,
    'product': product,
    'version': version,
    'changeItems': items,
    'written': [for (final r in written) rowJson(r)],
    'reliedOn': [for (final r in relied) rowJson(r)],
    'areas': areas,
    'tests': testList,
    'code': codeList,
    'byChangeItem': byItem,
    'measure': {
      'subtrees': subtrees.length,
      'subtreePaths': subtrees,
      'sections': written.length,
      'documents': documents,
      'newDocuments': [
        for (final d in documents)
          if (absent.contains(d)) d,
      ],
    },
    'notes': [
      if (extracts == null)
        'no CodeSpecs extracts: the areas come from the walk\'s routing only',
      if (tests == null) 'no test mapping: the tests are left empty',
      if (backlinks == null) 'no back-link index: the code is left empty',
    ],
  });
}

/// `impact/evaluation.md`, generated from the verdicts and the set [set]
/// computed from them: the verdicts with their reasons, then per change
/// item what it writes and relies on and the size measure, and the findings
/// when there are any.
String impactEvaluationMarkdown(
  SpecImpactVerdicts verdicts,
  SpecImpactSet set, {
  String? product,
  String? version,
}) {
  String cell(String s) => s.replaceAll('|', r'\|').replaceAll('\n', ' ');
  final b = StringBuffer()
    ..writeln('# Impact Evaluation')
    ..writeln()
    ..writeln(
      'Generated from `impact/verdicts.yaml`; edit the verdicts, not this '
      'part. The evaluation of record follows it.',
    )
    ..writeln();
  if (product != null || version != null) {
    b.writeln('Release: ${product ?? ''} ${version ?? ''}'.trimRight());
  }
  final data = set.data;
  final items = data == null
      ? verdicts.changeItems
      : (data['changeItems'] as List).cast<String>();
  b
    ..writeln('Change items: ${items.isEmpty ? '-' : items.join(', ')}')
    ..writeln()
    ..writeln('## Verdicts')
    ..writeln()
    ..writeln('| Path | Verdict | Change items | Reason |')
    ..writeln('| --- | --- | --- | --- |');
  for (final v in verdicts.verdicts) {
    b.writeln(
      specMarkdownTableRow([
        '`${cell(v.path)}`',
        cell(v.verdict),
        (v.changeItems ?? items).join(', '),
        cell(v.reason ?? ''),
      ]),
    );
  }
  if (data == null) {
    b
      ..writeln()
      ..writeln('## Findings')
      ..writeln()
      ..writeln('The impact set is not written until these are resolved.')
      ..writeln();
    for (final f in set.findings) {
      b.writeln('- `${f.code.name}`: ${f.message}');
    }
    return b.toString();
  }
  final byItem = (data['byChangeItem'] as Map).cast<String, Object?>();
  b
    ..writeln()
    ..writeln('## Per Change Item');
  for (final i in items) {
    final e = (byItem[i] as Map).cast<String, Object?>();
    int n(String k) => (e[k] as List).length;
    String list(String k) {
      final l = (e[k] as List).cast<String>();
      return l.isEmpty ? '-' : l.join(', ');
    }

    b
      ..writeln()
      ..writeln('### $i')
      ..writeln()
      ..writeln('- Written: ${n('written')} section(s)')
      ..writeln('- Relied on: ${n('reliedOn')} section(s)')
      ..writeln('- CodeSpecs areas: ${list('areas')}')
      ..writeln('- Tests: ${list('tests')}')
      ..writeln('- Code: ${list('code')}');
  }
  final measure = (data['measure'] as Map).cast<String, Object?>();
  String names(String k) {
    final l = (measure[k] as List).cast<String>();
    return l.isEmpty ? 'none' : l.join(', ');
  }

  b
    ..writeln()
    ..writeln('## Size Measure')
    ..writeln()
    ..writeln(
      '- Subtrees written: ${measure['subtrees']} (the `affected` verdicts)',
    )
    ..writeln('- Sections written: ${measure['sections']}')
    ..writeln('- Documents written: ${names('documents')}')
    ..writeln('- New documents: ${names('newDocuments')}');
  final notes = (data['notes'] as List).cast<String>();
  if (notes.isNotEmpty) {
    b
      ..writeln()
      ..writeln('## Notes')
      ..writeln();
    for (final note in notes) {
      b.writeln('- $note');
    }
  }
  return b.toString();
}
