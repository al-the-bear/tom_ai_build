/// The registry entries nothing reaches (`tomspecs :spec-usage`,
/// `process_checks.md`): per element kind, the entries no reference field,
/// link row or text of the document set names, as warnings — leads a person
/// judges. A reviewed lead goes into the project's
/// `<spec-root>/checks/usage_exceptions.yaml` with its reason and stays quiet.
///
/// A reference field is a form field whose model declaration names its target
/// (`refersTo`); a text is any form field value or content, read with every
/// inline mark accepted — a reference field's value too, for the ids it names
/// in prose, except where a screen's reach is judged. Each kind is read only when the set holds its
/// registry.
library;

import 'package:yaml/yaml.dart';

import '../spec_document.dart';
import '../spec_model.dart';
import '../spec_reflection.dart';
import '../spec_review_annotations.dart' show applyInlineMarksText;
import '../spec_value_markdown.dart' show specProseCodeSpans;
import 'check_items.dart';

/// The warning codes, in report order.
const usageWarningCodes = [
  'externalSystemUnused',
  'interfaceUnmentioned',
  'screenUnreached',
  'operationUnused',
  'ruleUnnamed',
  'ruleTitleDuplicate',
  'criterionUncited',
  'entityWithoutFunctionRow',
  'entityWithoutBusinessObject',
  'entityWithoutGlossaryEntry',
  'actorWithoutGlossaryEntry',
];

/// The reference fields that navigate to a screen or a route, by the class
/// holding them: `<class section id>.<field>`.
const screenNavigationFields = {
  'NAVIIT.targetScreenId',
  'UTNAIT.targetScreenId',
  'DELNPT.targetScreenId',
  'NAOV.defaultLandingScreen',
  'NAOV.unauthenticatedLanding',
  'SCELAC.navigateTo',
  'SEDD.drillDownTarget',
  'TIE.contentScreenId',
  'REPENT.displayScreen',
  'SCTREN.targetRouteId',
  'SCRAC.navigateTo',
  'CLIAPP.entryRoute',
};

/// The sections whose text may lead to a screen by naming it: other screens,
/// the information architecture, the navigation model and overview, the
/// screen flow.
const _navigationTexts = {'SCREN', 'IA', 'NAMO', 'NAOV', 'SCFLST'};

/// The requirement classes.
const _requirements = {'FRE', 'TERQ', 'SECRQ', 'ORRQ'};

/// The use-case step classes naming the operation they perform.
const _steps = {'MNSST', 'EXTST', 'ALST', 'SCNST'};

/// One reviewed lead of `usage_exceptions.yaml`.
class UsageException {
  /// The lead of [code] on [entry] (a section id or a name), with its
  /// [reason].
  const UsageException(this.code, this.entry, this.reason);

  /// One of [usageWarningCodes].
  final String code;

  /// The entry: its section id or its name.
  final String entry;

  /// Why the lead is right as it stands.
  final String reason;

  /// Reads [yaml]: `exceptions: [{code, entry, reason}, ...]`. An unknown
  /// code, or an entry without its entry or reason, throws a
  /// [FormatException].
  static List<UsageException> parse(String yaml) {
    final doc = loadYaml(yaml);
    if (doc == null) return const [];
    final list = doc is Map ? doc['exceptions'] : null;
    if (doc is! Map || (list != null && list is! List)) {
      throw const FormatException(
        'usage_exceptions.yaml: a map with an `exceptions` list expected',
      );
    }
    final out = <UsageException>[];
    for (final e in (list as List?) ?? const []) {
      final code = e is Map ? '${e['code'] ?? ''}'.trim() : '';
      final entry = e is Map ? '${e['entry'] ?? ''}'.trim() : '';
      final reason = e is Map ? '${e['reason'] ?? ''}'.trim() : '';
      if (!usageWarningCodes.contains(code)) {
        throw FormatException(
          'usage_exceptions.yaml: unknown code "$code" '
          '(${usageWarningCodes.join(', ')})',
        );
      }
      if (entry.isEmpty || reason.isEmpty) {
        throw FormatException(
          'usage_exceptions.yaml: the exception of $code "$entry" needs an '
          'entry and a reason',
        );
      }
      out.add(UsageException(code, entry, reason));
    }
    return out;
  }
}

/// One warning of [checkUsage].
class UsageWarning {
  /// A [code] on the entry [entry] at [path] of [document].
  const UsageWarning({
    required this.code,
    required this.document,
    required this.path,
    required this.entry,
    required this.name,
    required this.message,
  });

  /// One of [usageWarningCodes].
  final String code;

  /// The document's name in the set.
  final String document;

  /// The entry's document path.
  final String path;

  /// The entry's section id.
  final String entry;

  /// The entry's name (its name field or headline); `''` when none.
  final String name;

  /// What reaches it not.
  final String message;

  @override
  String toString() => '$code $document $path: $message';

  /// The warning as JSON.
  Map<String, Object?> toJson() => {
    'code': code,
    'document': document,
    'path': path,
    'entry': entry,
    if (name.isNotEmpty) 'name': name,
    'message': message,
  };
}

/// The result of [checkUsage].
class UsageReport {
  /// A report of [warnings], the warnings [quieted] by an exception, the
  /// exceptions [unused] by any lead, and the [entries] read per kind.
  const UsageReport(this.warnings, this.quieted, this.unused, this.entries);

  /// The warnings, by code, then document, then path.
  final List<UsageWarning> warnings;

  /// The leads an exception keeps quiet.
  final List<UsageWarning> quieted;

  /// The exceptions no lead matches (stale: fixed, or renamed).
  final List<UsageException> unused;

  /// The entries read, per class section id.
  final Map<String, int> entries;

  /// The number per code, every code listed.
  Map<String, int> get counts => {
    for (final c in usageWarningCodes)
      c: warnings.where((w) => w.code == c).length,
  };
}

/// Checks the registry entries of [documents] (name → document) for what
/// nothing reaches, with the reviewed leads [exceptions].
UsageReport checkUsage(
  SpecModel model,
  Map<String, SpecDocument> documents, {
  List<UsageException> exceptions = const [],
}) => _UsageCheck(model, documents).run(exceptions);

class _Value {
  _Value(this.doc, this.path, this.text, this.sids, {this.isRef = false});
  final String doc;
  final String path;
  final String text;

  /// Whether it is a reference field's value.
  final bool isRef;

  /// The section ids of the classes of the nodes holding it, with their paths.
  final Map<String, List<String>> sids;

  bool inside(String itemPath) =>
      path == itemPath || path.startsWith('$itemPath/');
}

class _Ref {
  _Ref(this.doc, this.path, this.owner, this.field);
  final String doc;
  final String path;
  final String owner;
  final String field;
}

class _Entry {
  _Entry(this.doc, this.item, this.name);
  final String doc;
  final CheckItem item;
  final String name;
}

class _UsageCheck {
  _UsageCheck(this.model, this.documents) : refl = SpecReflection(model);

  final SpecModel model;
  final Map<String, SpecDocument> documents;
  final SpecReflection refl;

  final values = <_Value>[];

  /// `<class>.<field>` target → value → the fields naming it.
  final refs = <String, Map<String, List<_Ref>>>{};

  /// Class section id → its items across the set.
  final items = <String, List<_Entry>>{};

  final out = <UsageWarning>[];

  /// Identifier-like token → the values naming it.
  final tokens = <String, List<_Value>>{};

  UsageReport run(List<UsageException> exceptions) {
    _read();
    _index();
    _externalSystems();
    _interfaces();
    _screens();
    _operations();
    _rules();
    _criteria();
    _entities();
    _actors();
    out.sort((a, b) {
      final c = usageWarningCodes
          .indexOf(a.code)
          .compareTo(usageWarningCodes.indexOf(b.code));
      if (c != 0) return c;
      final d = a.document.compareTo(b.document);
      if (d != 0) return d;
      return a.path.compareTo(b.path);
    });
    final used = <UsageException>{};
    final warnings = <UsageWarning>[], quieted = <UsageWarning>[];
    for (final w in out) {
      final e = exceptions
          .where(
            (x) =>
                x.code == w.code &&
                (x.entry == w.entry ||
                    (w.name.isNotEmpty && x.entry == w.name)),
          )
          .firstOrNull;
      if (e == null) {
        warnings.add(w);
      } else {
        used.add(e);
        quieted.add(w);
      }
    }
    return UsageReport(
      warnings,
      quieted,
      [
        for (final e in exceptions)
          if (!used.contains(e)) e,
      ],
      {for (final e in items.entries) e.key: e.value.length},
    );
  }

  // --- reading -------------------------------------------------------------

  void _read() {
    for (final name in documents.keys.toList()..sort()) {
      final doc = documents[name]!;
      final sidCache = <String, String?>{};
      String? sidAt(String path) => sidCache.putIfAbsent(
        path,
        () => refl.resolve(path)?.targetClass?.sectionId,
      );
      Map<String, List<String>> owners(String path) {
        final out = <String, List<String>>{};
        final parts = path.split('/');
        for (var i = 1; i < parts.length; i++) {
          final prefix = parts.take(i).join('/');
          final sid = sidAt(prefix);
          if (sid != null) out.putIfAbsent(sid, () => []).add(prefix);
        }
        return out;
      }

      checkItems(refl, doc).forEach((sid, list) {
        final bucket = items.putIfAbsent(sid, () => []);
        for (final it in list) {
          bucket.add(_Entry(name, it, ''));
        }
      });
      for (final path in doc.contentPaths) {
        final text = _accepted(doc.content(path));
        if (text.isNotEmpty) values.add(_Value(name, path, text, owners(path)));
      }
      for (final path in doc.formPaths) {
        final res = refl.resolve(path);
        final owner = sidAt(path.substring(0, path.lastIndexOf('/'))) ?? '';
        final sids = owners(path);
        for (final f in doc.formFieldNames(path)) {
          final text = _accepted(doc.formField(path, f));
          if (text.isEmpty) continue;
          final declared = res?.field?.formFields
              .where((ff) => ff.name == f)
              .firstOrNull;
          final isRef = declared?.refersTo.isNotEmpty ?? false;
          values.add(_Value(name, path, text, sids, isRef: isRef));
          for (final target in declared?.refersTo ?? const <String>[]) {
            final byValue = refs.putIfAbsent(target, () => {});
            for (final v in text.split(',')) {
              final key = v.trim();
              if (key.isEmpty) continue;
              byValue
                  .putIfAbsent(key, () => [])
                  .add(_Ref(name, path, owner, f));
            }
          }
        }
      }
    }
  }

  /// Indexes the identifier-like tokens of every value: section ids and
  /// numbers (`SCREN-ITEM-USERS`, `BR-12`) and camel-case names (`listUsers`).
  void _index() {
    final token = RegExp(r'[A-Za-z0-9_]+(?:-[A-Za-z0-9_]+)*');
    final idLike = RegExp(
      r'^(?:[A-Z][A-Z0-9]*(?:-[A-Za-z0-9_]+)+|[a-z][a-z0-9]*[A-Z][A-Za-z0-9]*)$',
    );
    for (final v in values) {
      final seen = <String>{};
      for (final m in token.allMatches(v.text)) {
        final t = m.group(0)!;
        if (idLike.hasMatch(t) && seen.add(t)) {
          tokens.putIfAbsent(t, () => []).add(v);
        }
      }
    }
  }

  /// The values naming [token] as a whole token.
  List<_Value> _namedBy(String token) => tokens[token] ?? const [];

  static String _accepted(String? v) =>
      v == null ? '' : applyInlineMarksText(v, accept: true).trim();

  String _field(_Entry e, String form, String field) =>
      _accepted(documents[e.doc]!.formField('${e.item.path}/$form', field));

  /// The fields referring to [target] whose value is [value].
  List<_Ref> _refsTo(String target, String value) =>
      refs[target]?[value] ?? const [];

  List<_Entry> _of(String sid) => items[sid] ?? const [];

  void _warn(String code, _Entry e, String message, {String? name}) => out.add(
    UsageWarning(
      code: code,
      document: e.doc,
      path: e.item.path,
      entry: e.item.id,
      name: name ?? e.item.headline,
      message: message,
    ),
  );

  /// The values held by a node of class [sid] (any of [sids]).
  Iterable<_Value> _textsIn(Set<String> sids) =>
      values.where((v) => v.sids.keys.any(sids.contains));

  /// Whether [text] names [token] as a whole token (ids, names, numbers).
  static bool _names(String text, String token) {
    if (token.isEmpty || !text.contains(token)) return false;
    return RegExp(
      '(?<![A-Za-z0-9_-])${RegExp.escape(token)}(?![A-Za-z0-9_-])',
    ).hasMatch(text);
  }

  /// Whether [text] names [phrase] as whole words, ignoring case; a plural
  /// (`s`, `es`) counts.
  static bool _namesPhrase(String text, String phrase) {
    if (phrase.isEmpty) return false;
    return RegExp(
      '(?<![A-Za-z0-9])${RegExp.escape(phrase)}(?:e?s)?(?![A-Za-z0-9])',
      caseSensitive: false,
    ).hasMatch(text);
  }

  /// Whether glossary [term] names [phrase]: both read alike — case folded,
  /// hyphens and other punctuation taken as word breaks, runs of spaces
  /// collapsed — so `Long-running task` names `long running task`; whole
  /// words only, a plural (`s`, `es`) counts.
  static bool _termNames(String term, String phrase) {
    final p = _normalised(phrase);
    if (p.isEmpty) return false;
    return RegExp(
      '(?:^| )${RegExp.escape(p)}(?:e?s)?(?: |\$)',
    ).hasMatch(_normalised(term));
  }

  /// [text] case folded, every run of characters that are no letter or digit
  /// read as one space, trimmed.
  static String _normalised(String text) => text
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .trim();

  // --- the kinds -------------------------------------------------------------

  void _externalSystems() {
    for (final s in _of('EXSYCO')) {
      if (_refsTo('EXSYCO.@sectionId', s.item.id).isNotEmpty) continue;
      if (_namedBy(s.item.id).any((v) => v.sids.containsKey('EIE'))) continue;
      _warn(
        'externalSystemUnused',
        s,
        'the external system ${s.item.id} is named by no interface',
      );
    }
  }

  void _interfaces() {
    final soat = _textsIn({'SOAT'}).map((v) => v.text).join('\n');
    final qacm = _textsIn({'QACM'}).map((v) => v.text).join('\n');
    if (soat.isEmpty && qacm.isEmpty) return;
    bool mentions(String text, _Entry i) =>
        _names(text, i.item.id) || _namesPhrase(text, i.item.headline);
    for (final i in _of('EIE')) {
      final missing = [
        if (soat.isNotEmpty && !mentions(soat, i)) 'the architecture (SOAT)',
        if (qacm.isNotEmpty && !mentions(qacm, i)) 'the quality model (QACM)',
      ];
      if (missing.isEmpty) continue;
      _warn(
        'interfaceUnmentioned',
        i,
        'the interface ${i.item.id} is not mentioned by ${missing.join(' or ')}',
      );
    }
  }

  void _screens() {
    final screens = _of('SCREN');
    if (screens.isEmpty) return;
    // A screen's routes: the route map's entries naming it.
    final routes = <String, Set<String>>{};
    for (final r in _of('SCRTEN')) {
      final screen = _accepted(
        documents[r.doc]!.formField('${r.item.path}/content', 'screenId'),
      );
      final route = _accepted(
        documents[r.doc]!.formField('${r.item.path}/content', 'routeId'),
      );
      if (screen.isNotEmpty && route.isNotEmpty) {
        routes.putIfAbsent(screen, () => {}).add(route);
      }
    }
    bool navigates(List<_Ref> refs, _Entry s) => refs.any(
      (r) =>
          screenNavigationFields.contains('${r.owner}.${r.field}') &&
          !(r.doc == s.doc && r.path.startsWith('${s.item.path}/')),
    );
    final spans = <String, List<_Value>>{};
    for (final v in _textsIn(_navigationTexts).where((v) => !v.isRef)) {
      for (final sp in specProseCodeSpans(v.text).toSet()) {
        spans.putIfAbsent(sp, () => []).add(v);
      }
    }
    // A reference field's value navigates only by the fields named above;
    // the route map naming its screen leads nowhere.
    bool inNav(_Value v) =>
        !v.isRef && v.sids.keys.any(_navigationTexts.contains);
    for (final s in screens) {
      final id = s.item.id;
      final key = id.startsWith('SCREN-ITEM-')
          ? id.substring('SCREN-ITEM-'.length)
          : id;
      if (navigates(_refsTo('SCREN.@sectionId', id), s)) continue;
      if ((routes[id] ?? const <String>{}).any(
        (r) => navigates(_refsTo('SCRTEN.routeId', r), s),
      )) {
        continue;
      }
      final named = [
        ..._namedBy(id).where(inNav),
        ...?spans[key],
      ].any((v) => !(v.doc == s.doc && v.inside(s.item.path)));
      if (named) continue;
      _warn(
        'screenUnreached',
        s,
        'no navigation item, transition, entry point or other screen leads '
            'to the screen $id',
      );
    }
  }

  void _operations() {
    final ops = _of('SVOPE');
    if (ops.isEmpty) return;
    for (final o in ops) {
      final name = _field(o, 'content', 'operationName');
      if (name.isEmpty) continue;
      final performed = _refsTo(
        'SVOPE.operationName',
        name,
      ).any((r) => _steps.contains(r.owner));
      if (performed) continue;
      if (_namedBy(name).any((v) => v.sids.keys.any(_requirements.contains))) {
        continue;
      }
      _warn(
        'operationUnused',
        o,
        'no use-case step performs the operation $name and no requirement '
            'names it',
        name: name,
      );
    }
  }

  void _rules() {
    final rules = _of('BIRU');
    final seen = <String, _Entry>{};
    for (final r in rules) {
      final title = r.item.headline.toLowerCase().replaceAll(
        RegExp(r'\s+'),
        ' ',
      );
      // A title without its leading number (`BR-12 `) is compared.
      final bare = title.replaceFirst(RegExp(r'^[a-z]+-\d+\s*[—:.-]?\s*'), '');
      if (bare.isNotEmpty) {
        final first = seen['${r.doc}\u0000$bare'];
        if (first != null) {
          _warn(
            'ruleTitleDuplicate',
            r,
            'the rule ${r.item.id} has the title of ${first.item.id}',
          );
        } else {
          seen['${r.doc}\u0000$bare'] = r;
        }
      }
      final names = {
        r.item.id,
        ?RegExp(r'^([A-Z]+-\d+)\b').firstMatch(r.item.headline)?.group(1),
      };
      if (names.any((n) => _refsTo('BIRU.@sectionId', n).isNotEmpty)) continue;
      final named = names.any(
        (n) =>
            _namedBy(n).any((v) => !(v.doc == r.doc && v.inside(r.item.path))),
      );
      if (named) continue;
      _warn(
        'ruleUnnamed',
        r,
        'no reference or text outside the rule names ${names.join(' or ')}',
      );
    }
  }

  void _criteria() {
    final criteria = _of('ACE');
    if (criteria.isEmpty) return;
    final tests = _textsIn({'TSSC', 'ETETS'}).toList();
    if (tests.isEmpty) return;
    final cited = <String>{};
    for (final v in tests) {
      cited.addAll(criterionCitations(v.text));
    }
    final requirements = [for (final s in _requirements) ..._of(s)];
    for (final c in criteria) {
      final req = requirements
          .where(
            (r) => r.doc == c.doc && c.item.path.startsWith('${r.item.path}/'),
          )
          .firstOrNull;
      if (req == null) continue;
      final number = RegExp(
        r'^([A-Z]+-\d+)\b',
      ).firstMatch(req.item.headline)?.group(1);
      final n = RegExp(r'(\d+)$').firstMatch(c.item.id)?.group(1);
      if (number == null || n == null) continue;
      if (cited.contains('$number AC-${int.parse(n)}')) continue;
      _warn(
        'criterionUncited',
        c,
        'no test scenario or end-to-end design cites $number AC-${int.parse(n)}',
      );
    }
  }

  void _entities() {
    final entities = _of('DAENT');
    if (entities.isEmpty) return;
    final hasMatrix = _of('FNDMX').isNotEmpty;
    final objectText = _textsIn({'BJOEN'}).map((v) => v.text).join('\n');
    final glossary = _glossaryTerms();
    for (final e in entities) {
      final name = _field(e, 'DAENT-IDEN', 'entityName').isNotEmpty
          ? _field(e, 'DAENT-IDEN', 'entityName')
          : e.item.headline;
      if (name.isEmpty) continue;
      if (hasMatrix &&
          !_refsTo('DAENT.entityName', name).any((r) => r.owner == 'FNDMX')) {
        _warn(
          'entityWithoutFunctionRow',
          e,
          'no function-to-data row names the entity $name',
          name: name,
        );
      }
      if (_of('BJOEN').isNotEmpty &&
          !_names(objectText, name) &&
          !_of('BJOEN').any((b) => _namesPhrase(b.item.headline, name))) {
        _warn(
          'entityWithoutBusinessObject',
          e,
          'no business object names the entity $name',
          name: name,
        );
      }
      final spoken = _words(name);
      if (glossary.isNotEmpty &&
          !glossary.any((t) => _termNames(t, spoken) || _termNames(t, name))) {
        _warn(
          'entityWithoutGlossaryEntry',
          e,
          'no glossary entry names the entity $name ("$spoken")',
          name: name,
        );
      }
    }
  }

  void _actors() {
    final glossary = _glossaryTerms();
    if (glossary.isEmpty) return;
    for (final a in _of('ACEN')) {
      final title = a.item.headline;
      if (title.isEmpty) continue;
      // Without a leading number (`ACT-01 `), `A / B` names A and B, and
      // `Name (detail)` names Name too.
      final bare = title.replaceFirst(RegExp(r'^[A-Z]+-\d+\s*[—:.-]?\s*'), '');
      final names = {
        for (final n in {bare, ...bare.split(' / ')}) ...{
          n.trim(),
          n.replaceAll(RegExp(r'\s*\([^)]*\)'), '').trim(),
        },
      }..remove('');
      if (glossary.any((t) => names.any((n) => _termNames(t, n)))) continue;
      _warn(
        'actorWithoutGlossaryEntry',
        a,
        'no glossary entry names the actor "$title"',
      );
    }
  }

  List<String>? _glossary;

  /// The glossary's terms: each entry's headline, term and acronym, each
  /// matched on its own (so no phrase spans two of them).
  List<String> _glossaryTerms() => _glossary ??= [
    for (final g in _of('GLENT'))
      for (final t in [
        g.item.headline,
        _field(g, 'content', 'term'),
        _field(g, 'content', 'acronym'),
      ])
        if (t.isNotEmpty) t,
  ];

  /// A camel-case name as words: `UserAccount` → `user account`.
  static String _words(String camel) => camel
      .replaceAllMapped(RegExp(r'(?<!^)([A-Z])'), (m) => ' ${m[1]}')
      .toLowerCase();
}

/// The acceptance criteria [text] cites, each as `<requirement> AC-<n>`:
/// `FR-12 AC-3`, lists (`FR-12 AC-1, AC-2`, `… and AC-4`), ranges (`AC-1 to
/// AC-5`, `AC-1 … AC-5`, `AC-1–AC-5`) and the designs' form `` FR-12
/// `ACE-CRIT-3` ``.
Set<String> criterionCitations(String text) {
  final out = <String>{};
  final cite = RegExp(
    r'\b([A-Z]+-\d+)((?:(?:[ ,]+(?:and |to |… |– )?|[–…])(?:AC-|`ACE-CRIT-|`-)\d+`?)+)',
  );
  for (final m in cite.allMatches(text)) {
    final req = m.group(1)!;
    final seq = m.group(2)!;
    final nums = <int>{
      for (final c in RegExp(r'(?:AC-|ACE-CRIT-|`-)(\d+)').allMatches(seq))
        int.parse(c.group(1)!),
    };
    for (final r in RegExp(
      r'(?:AC-|ACE-CRIT-|`-)(\d+)`?\s*(?:to|…|–)\s*`?(?:AC-|ACE-CRIT-|`?-)(\d+)',
    ).allMatches(seq)) {
      for (var i = int.parse(r.group(1)!); i <= int.parse(r.group(2)!); i++) {
        nums.add(i);
      }
    }
    for (final n in nums) {
      out.add('$req AC-$n');
    }
  }
  return out;
}
