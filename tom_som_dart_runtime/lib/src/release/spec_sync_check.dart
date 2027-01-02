/// The cross-product check over shared sections (`tom_specs_model_rules.md`
/// §9.7.1, `tom_specs_release_cycles.md` §RCY-SYN-CHK): two products that
/// share an interface each hold it in their own specification, declared one
/// interface by an entry of each side's shared sections register (`SHSEC`).
///
/// [syncCheck] is pure: it takes both sides' document sets and the agreed
/// versions as data and answers one verdict per shared section. Reading the
/// release folders and the agreed extracts, and writing the agreed versions,
/// are the caller's (`tomspecs :spec-sync-check`, `:spec-sync-agree`).
library;

import '../spec_document.dart';
import '../spec_document_set.dart';
import '../spec_model.dart';
import '../spec_paths.dart';
import '../spec_reflection.dart';
import '../spec_section_id.dart';
import 'spec_version_compare.dart';

/// The verdict on one shared section.
enum SpecSyncVerdict {
  /// Both copies agree with the agreed version (under `subset`: our copy is
  /// contained in the partner's).
  equal,

  /// Only our copy differs from the agreed version: the partner follows.
  changedHere,

  /// Only the partner's copy differs from the agreed version: we follow.
  changedThere,

  /// Both copies differ from the agreed version, and differently; without an
  /// agreed version, the two copies differ (settled once).
  conflict,

  /// The section is declared on one side only, the two declarations do not
  /// pair (two consumers, two providers), or a declared path does not
  /// resolve.
  oneSided,

  /// The comparable values agree, but a place exists in one side's model
  /// version only: reported, never a difference.
  notComparable,

  /// The partner's document set was not given or not readable: the section
  /// is shown, never skipped, and its point cannot pass.
  partnerUnavailable,
}

/// The verdicts that are no difference: [SpecSyncResult.clean] holds when
/// every section has one of them.
const List<SpecSyncVerdict> kSyncCleanVerdicts = [
  SpecSyncVerdict.equal,
  SpecSyncVerdict.notComparable,
];

/// The section id of the Solution Blueprint's root, which holds the
/// register.
const String kBlueprintSectionId = 'SBP';

/// The section id of the shared sections register's list.
const String kSharedSectionsListId = 'SHSEC-SHAR-LST';

/// One entry of a shared sections register (`SHSEC`).
class SpecSharedSection {
  /// The entry's path and its id (`SHSEC-SHAR-<n>`).
  final String path, id;

  /// The share's name: the entry's headline.
  final String? name;

  /// The form's values as written.
  final String? localSection, partnerProduct, partnerSection, role;

  /// `equal` (the default when empty) or `subset`.
  final String relation;

  /// The release whose agreed extract holds the last agreed state; empty
  /// before the first agreement.
  final String? agreedVersion;

  /// Every part.
  const SpecSharedSection({
    required this.path,
    required this.id,
    this.name,
    this.localSection,
    this.partnerProduct,
    this.partnerSection,
    this.role,
    this.relation = 'equal',
    this.agreedVersion,
  });

  /// The path of the entry's form.
  String get formPath => '$path/content';

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'path': path,
    'id': id,
    'name': name,
    'localSection': localSection,
    'partnerProduct': partnerProduct,
    'partnerSection': partnerSection,
    'relation': relation,
    'role': role,
    'agreedVersion': agreedVersion,
  };
}

/// The shared sections register of [set]: every entry of every
/// `SHSEC-SHAR-LST` list of its documents (the Blueprint first), each id
/// once, in list order.
List<SpecSharedSection> sharedSectionsOf(SpecDocumentSet set) {
  final out = <SpecSharedSection>[];
  final seen = <String>{};
  final blueprint = set.nameOf(kBlueprintSectionId);
  final names = [
    ?blueprint,
    for (final n in set.names)
      if (n != blueprint) n,
  ];
  for (final name in names) {
    final doc = set[name]!;
    final lists = [
      for (final l in doc.listPaths)
        if (specPathSegments(l).last == kSharedSectionsListId) l,
    ]..sort();
    for (final list in lists) {
      final items = doc.listItems(list);
      for (var i = 0; i < items.length; i++) {
        final item = items[i];
        final id = effectiveListItemSectionId(
          storedId: doc.itemSectionId(item),
          pattern: 'SHSEC-SHAR-xxx',
          position: i + 1,
          fallbackStem: 'sharedSections',
        );
        if (!seen.add(id)) continue;
        String? f(String field) {
          final v = doc.formField('$item/content', field)?.trim();
          return v == null || v.isEmpty ? null : v;
        }

        out.add(
          SpecSharedSection(
            path: item,
            id: id,
            name: doc.headline(item),
            localSection: f('localSection'),
            partnerProduct: f('partnerProduct'),
            partnerSection: f('partnerSection'),
            role: f('role'),
            relation: f('relation') ?? 'equal',
            agreedVersion: f('agreedVersion'),
          ),
        );
      }
    }
  }
  return out;
}

/// One side of a check: a product and its document set, read with its own
/// model (its model version stamp).
class SpecSyncSide {
  /// The product's id, as the other side's register names it.
  final String product;

  /// The product's documents.
  final SpecDocumentSet set;

  /// The model version stamp its documents were read with (`major.minor`),
  /// when known.
  final String? modelVersion;

  /// Every part.
  const SpecSyncSide(this.product, this.set, {this.modelVersion});

  /// The side's model.
  SpecModel get model => set.model;
}

/// The agreed version of one shared section: a fragment holding the section
/// at [path], read with [model] (default: our side's).
class SpecSyncAgreed {
  /// The fragment's document.
  final SpecDocument document;

  /// The section's path in it.
  final String path;

  /// The model it was read with; `null`: our side's.
  final SpecModel? model;

  /// Every part.
  const SpecSyncAgreed(this.document, this.path, {this.model});
}

/// One difference of a shared section: a value at [path] (relative to the
/// section, list items by stored section id), [old] and [newValue] (`null`:
/// absent on that side).
class SpecSyncDiffEntry {
  /// The value's place, relative to the section.
  final String path;

  /// The values compared; `null` where absent.
  final String? old, newValue;

  /// Every part.
  const SpecSyncDiffEntry(this.path, this.old, this.newValue);

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {'path': path, 'old': old, 'new': newValue};
}

/// The verdict on one shared section.
class SpecSyncSectionResult {
  /// The register entry's id on the side that declares it ([side]).
  final String section;

  /// `ours` (our register's entry) or `partner` (an entry only the
  /// partner's register holds).
  final String side;

  /// The section's path in ours and in the partner's specification.
  final String? ourPath, partnerPath;

  /// The relation as declared: `equal` or `subset`.
  final String relation;

  /// Our role as declared: `provider` or `consumer`.
  final String? role;

  /// The verdict.
  final SpecSyncVerdict verdict;

  /// Why, for `oneSided`, `notComparable` and `partnerUnavailable`.
  final String? reason;

  /// The differences: for `changedHere` agreed → ours, for `changedThere`
  /// agreed → partner's, for `conflict` ours → partner's; empty otherwise.
  final List<SpecSyncDiffEntry> entries;

  /// The places only one side's model version has, relative to the section.
  final List<String> notComparable;

  /// The change items the section's headings name, on our side and on the
  /// partner's (the heading change ids at and below the section).
  final List<String> ourChangeItems, partnerChangeItems;

  /// Whether an agreed version was compared with.
  final bool agreed;

  /// Every part.
  const SpecSyncSectionResult({
    required this.section,
    required this.side,
    required this.verdict,
    this.ourPath,
    this.partnerPath,
    this.relation = 'equal',
    this.role,
    this.reason,
    this.entries = const [],
    this.notComparable = const [],
    this.ourChangeItems = const [],
    this.partnerChangeItems = const [],
    this.agreed = false,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'section': section,
    'side': side,
    'ourPath': ourPath,
    'partnerPath': partnerPath,
    'relation': relation,
    'role': role,
    'verdict': verdict.name,
    'reason': reason,
    'agreed': agreed,
    'entries': [for (final e in entries) e.toJson()],
    'notComparable': notComparable,
    'ourChangeItems': ourChangeItems,
    'partnerChangeItems': partnerChangeItems,
  };
}

/// What [syncCheck] answers.
class SpecSyncResult {
  /// Our product and the partner's.
  final String product, partnerProduct;

  /// Whether the partner's documents were given.
  final bool partnerAvailable;

  /// One result per shared section: ours in register order, then the ones
  /// only the partner declares.
  final List<SpecSyncSectionResult> sections;

  /// Every part.
  const SpecSyncResult({
    required this.product,
    required this.partnerProduct,
    required this.partnerAvailable,
    required this.sections,
  });

  /// Whether every section is `equal` or `notComparable`.
  bool get clean =>
      sections.every((s) => kSyncCleanVerdicts.contains(s.verdict));

  /// The number of sections per verdict, every verdict named.
  Map<String, int> get counts => {
    for (final v in SpecSyncVerdict.values)
      v.name: sections.where((s) => s.verdict == v).length,
  };

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'product': product,
    'partnerProduct': partnerProduct,
    'partnerAvailable': partnerAvailable,
    'clean': clean,
    'counts': counts,
    'sections': [for (final s in sections) s.toJson()],
  };
}

/// Checks the shared sections [ours] declares with [partnerProduct] against
/// the partner's copies ([partner]; `null`: not given or not readable) and
/// the agreed versions ([agreed], by our register entry's id)
/// (`tom_specs_release_cycles.md` §RCY-SYN-CHK):
///
/// - each of our entries naming [partnerProduct] is paired with the
///   partner's entry naming our product with the two paths crossed; a
///   pairing needs one provider and one consumer (declarations are
///   pairwise, each consumer with the provider);
/// - the two copies are compared value by value under each section, list
///   items by stored section id, derived places left out, texts as the
///   release has them (release change marks accepted, review marks
///   rejected); under `subset` our copy must be contained in the partner's;
/// - with an agreed version, each copy is compared with it: `equal`,
///   `changedHere`, `changedThere` or `conflict` (both changed the same way
///   is `equal`); without one, the two copies directly: `equal` or
///   `conflict`;
/// - a value whose place one side's model version does not have is listed
///   in `notComparable`, never a difference; a section whose comparable
///   values agree but has such places is `notComparable`;
/// - `oneSided`: declared on one side only, not paired, or a path that holds
///   nothing; `partnerUnavailable`: [partner] is `null`.
///
/// [only] (a synchronization point's sections) keeps only those of our
/// entries, and leaves out the partner's unpaired ones.
SpecSyncResult syncCheck(
  SpecSyncSide ours,
  SpecSyncSide? partner, {
  required String partnerProduct,
  Map<String, SpecSyncAgreed> agreed = const {},
  List<String>? only,
}) {
  final mine = [
    for (final e in sharedSectionsOf(ours.set))
      if (e.partnerProduct == partnerProduct &&
          (only == null || only.contains(e.id)))
        e,
  ];
  final sections = <SpecSyncSectionResult>[];
  if (partner == null) {
    for (final e in mine) {
      sections.add(
        SpecSyncSectionResult(
          section: e.id,
          side: 'ours',
          ourPath: e.localSection,
          partnerPath: e.partnerSection,
          relation: e.relation,
          role: e.role,
          verdict: SpecSyncVerdict.partnerUnavailable,
          reason:
              'the documents of $partnerProduct were not given or are '
              'not readable',
          agreed: agreed.containsKey(e.id),
        ),
      );
    }
    return SpecSyncResult(
      product: ours.product,
      partnerProduct: partnerProduct,
      partnerAvailable: false,
      sections: sections,
    );
  }

  final theirs = [
    for (final e in sharedSectionsOf(partner.set))
      if (e.partnerProduct == ours.product) e,
  ];
  final paired = <String>{};
  for (final e in mine) {
    final match = theirs
        .where(
          (t) =>
              !paired.contains(t.id) &&
              _samePlace(partner.set, t.localSection, e.partnerSection) &&
              _samePlace(ours.set, t.partnerSection, e.localSection),
        )
        .firstOrNull;
    if (match != null) paired.add(match.id);
    sections.add(_check(ours, partner, e, match, agreed[e.id]));
  }
  if (only == null) {
    for (final t in theirs) {
      if (paired.contains(t.id)) continue;
      sections.add(
        SpecSyncSectionResult(
          section: t.id,
          side: 'partner',
          ourPath: t.partnerSection,
          partnerPath: t.localSection,
          relation: t.relation,
          role: _otherRole(t.role),
          verdict: SpecSyncVerdict.oneSided,
          reason:
              '$partnerProduct declares ${t.id}; ${ours.product} '
              'declares no share of ${t.partnerSection ?? '(no path)'} '
              'with it',
        ),
      );
    }
  }
  return SpecSyncResult(
    product: ours.product,
    partnerProduct: partnerProduct,
    partnerAvailable: true,
    sections: sections,
  );
}

String? _otherRole(String? role) => switch (role) {
  'provider' => 'consumer',
  'consumer' => 'provider',
  _ => null,
};

SpecSyncSectionResult _check(
  SpecSyncSide ours,
  SpecSyncSide partner,
  SpecSharedSection e,
  SpecSharedSection? match,
  SpecSyncAgreed? agreed,
) {
  SpecSyncSectionResult result(
    SpecSyncVerdict verdict, {
    String? reason,
    List<SpecSyncDiffEntry> entries = const [],
    List<String> notComparable = const [],
    List<String> ourItems = const [],
    List<String> partnerItems = const [],
  }) => SpecSyncSectionResult(
    section: e.id,
    side: 'ours',
    ourPath: e.localSection,
    partnerPath: e.partnerSection,
    relation: e.relation,
    role: e.role,
    verdict: verdict,
    reason: reason,
    entries: entries,
    notComparable: notComparable,
    ourChangeItems: ourItems,
    partnerChangeItems: partnerItems,
    agreed: agreed != null,
  );

  if (match == null) {
    return result(
      SpecSyncVerdict.oneSided,
      reason:
          '${partner.product} declares no share of '
          '${e.partnerSection ?? '(no path)'} with ${ours.product}',
    );
  }
  final roles = {e.role, match.role};
  if (roles.length != 2 || !roles.containsAll(['provider', 'consumer'])) {
    return result(
      SpecSyncVerdict.oneSided,
      reason:
          'the two declarations do not pair a provider with a consumer '
          '(${e.role ?? '-'}, ${match.role ?? '-'}): each consumer is '
          'checked against the provider only',
    );
  }
  final ourAt = resolveSharedSection(ours.set, e.localSection);
  final theirAt = resolveSharedSection(partner.set, e.partnerSection);
  if (ourAt == null) {
    return result(
      SpecSyncVerdict.oneSided,
      reason:
          '${e.localSection ?? '(no path)'} holds nothing in '
          '${ours.product}',
    );
  }
  if (theirAt == null) {
    return result(
      SpecSyncVerdict.oneSided,
      reason:
          '${e.partnerSection ?? '(no path)'} holds nothing in '
          '${partner.product}',
    );
  }
  final ourDoc = ours.set[ourAt.document]!;
  final theirDoc = partner.set[theirAt.document]!;
  final o = sharedSectionValues(ours.model, ourDoc, ourAt.path);
  final t = sharedSectionValues(partner.model, theirDoc, theirAt.path);
  final ourItems = _changeItems(ourDoc, ourAt.path);
  final partnerItems = _changeItems(theirDoc, theirAt.path);
  final subset = e.relation == 'subset';

  // The places one side's model does not have: never a difference.
  final notComparable = <String>{};
  void comparableOnly(
    Map<String, String> side,
    SpecModel other,
    String otherSection,
  ) {
    for (final key in side.keys.toList()) {
      if (!_placeExists(other, otherSection, key)) {
        notComparable.add(key);
        side.remove(key);
      }
    }
  }

  comparableOnly(o, partner.model, theirAt.path);
  comparableOnly(t, ours.model, ourAt.path);
  Map<String, String>? a;
  if (agreed != null) {
    a = sharedSectionValues(
      agreed.model ?? ours.model,
      agreed.document,
      agreed.path,
    );
    for (final key in a.keys.toList()) {
      if (!_placeExists(ours.model, ourAt.path, key) ||
          !_placeExists(partner.model, theirAt.path, key)) {
        notComparable.add(key);
        a.remove(key);
      }
    }
  }
  final nc = notComparable.toList()..sort();

  final List<SpecSyncDiffEntry> entries;
  final SpecSyncVerdict verdict;
  if (a == null) {
    entries = _diff(o, t, subset: subset);
    verdict = entries.isEmpty
        ? (nc.isEmpty ? SpecSyncVerdict.equal : SpecSyncVerdict.notComparable)
        : SpecSyncVerdict.conflict;
  } else {
    final here = _diff(a, o);
    final there = _diff(a, t, subset: subset);
    if (here.isEmpty && there.isEmpty) {
      entries = const [];
      verdict = nc.isEmpty
          ? SpecSyncVerdict.equal
          : SpecSyncVerdict.notComparable;
    } else if (there.isEmpty) {
      entries = here;
      verdict = SpecSyncVerdict.changedHere;
    } else if (here.isEmpty) {
      entries = there;
      verdict = SpecSyncVerdict.changedThere;
    } else {
      final between = _diff(o, t, subset: subset);
      entries = between;
      verdict = between.isEmpty
          ? (nc.isEmpty ? SpecSyncVerdict.equal : SpecSyncVerdict.notComparable)
          : SpecSyncVerdict.conflict;
    }
  }
  return result(
    verdict,
    reason: verdict == SpecSyncVerdict.notComparable
        ? 'places one model version has only: ${nc.join(', ')}'
        : null,
    entries: entries,
    notComparable: nc,
    ourItems: ourItems,
    partnerItems: partnerItems,
  );
}

/// The differences of [to] from [from], sorted by place: every place either
/// holds differently. Under [subset] only the places [from] holds count
/// ([from] contained in [to]).
List<SpecSyncDiffEntry> _diff(
  Map<String, String> from,
  Map<String, String> to, {
  bool subset = false,
}) {
  final keys = <String>{...from.keys, if (!subset) ...to.keys}.toList()..sort();
  final out = <SpecSyncDiffEntry>[];
  for (final k in keys) {
    final x = from[k];
    final y = to[k];
    if (x != y) out.add(SpecSyncDiffEntry(k, x, y));
  }
  return out;
}

/// Whether [a] and [b] name one place of [set]: written the same, or
/// resolving to the same section.
bool _samePlace(SpecDocumentSet set, String? a, String? b) {
  if (a == null || b == null) return false;
  if (a == b) return true;
  final x = resolveSharedSection(set, a), y = resolveSharedSection(set, b);
  return x != null && y != null && x.document == y.document && x.path == y.path;
}

/// A section of a document set: the document's name and the section's
/// storage path.
class SpecResolvedSection {
  /// The name of the document holding it.
  final String document;

  /// Its path as the document stores it (list items by position).
  final String path;

  /// Both.
  const SpecResolvedSection(this.document, this.path);
}

/// The section [path] names in [set], or `null` when no document holds
/// values under it. A segment may name a list item by its position
/// (`EXTINT-ITEM-LST-1`) or by its section id (`EXTINT-ITEM-1`, stored or
/// positional), so a register entry may name a section either way; a
/// renamed id no longer resolves under its old name.
SpecResolvedSection? resolveSharedSection(SpecDocumentSet set, String? path) {
  if (path == null || path.isEmpty) return null;
  final refl = SpecReflection(set.model);
  for (final n in set.names) {
    final doc = set[n]!;
    final segs = specPathSegments(path);
    var cur = segs.first;
    if (!doc.hasValuesUnder(cur)) continue;
    var ok = true;
    for (final seg in segs.skip(1)) {
      final cand = '$cur/$seg';
      if (refl.resolve(cand) != null && doc.hasValuesUnder(cand)) {
        cur = cand;
        continue;
      }
      String? found;
      for (final l in doc.listPaths) {
        if (!l.startsWith('$cur/') ||
            l.substring(cur.length + 1).contains('/')) {
          continue;
        }
        final items = doc.listItems(l);
        final pattern = refl.resolve(l)?.field?.sectionIdPattern;
        for (var i = 0; i < items.length && found == null; i++) {
          final id = effectiveListItemSectionId(
            storedId: doc.itemSectionId(items[i]),
            pattern: pattern,
            position: i + 1,
            fallbackStem: specPathSegments(l).last,
          );
          if (id == seg) found = items[i];
        }
        if (found != null) break;
      }
      if (found == null) {
        ok = false;
        break;
      }
      cur = found;
    }
    if (ok && doc.hasValuesUnder(cur)) return SpecResolvedSection(n, cur);
  }
  return null;
}

/// The heading change ids at and below [path], sorted, each once.
List<String> _changeItems(SpecDocument doc, String path) {
  final out = <String>{};
  for (final p in doc.changesPaths) {
    if (p == path || p.startsWith('$path/') || _itemOf(p, path)) {
      out.addAll(doc.changes(p) ?? const []);
    }
  }
  return out.where((s) => s.isNotEmpty).toList()..sort();
}

bool _itemOf(String p, String path) =>
    RegExp('^${RegExp.escape(path)}-[0-9]+(/|\$)').hasMatch(p);

/// Whether the relative place [key] of a section at [section] exists in
/// [model]: its path resolves, list items read at any position.
bool _placeExists(SpecModel model, String section, String key) {
  final refl = SpecReflection(model);
  final res = refl.resolve(_placePath(section, key));
  if (res == null) return false;
  final hash = key.indexOf('#');
  if (hash < 0) return true;
  final name = key.substring(hash + 1);
  return res.field?.formFields.any((f) => f.name == name) ?? false;
}

/// The document path of [key] under [section], a list item `X[id]` read as
/// `X-1`, a form field `#f` and a headline `@headline` dropped; under a share
/// of a whole list, its items beside the list's segment.
String _placePath(String section, String key) {
  var k = key;
  final hash = k.indexOf('#');
  if (hash >= 0) k = k.substring(0, hash);
  if (k.endsWith('@headline')) k = k.substring(0, k.length - 9);
  if (k.endsWith('/')) k = k.substring(0, k.length - 1);
  final raw = [
    for (final s in k.split('/'))
      if (s.isNotEmpty) s,
  ];
  final segs = [
    for (final s in raw) s.replaceFirst(RegExp(r'\[[^\]]*\]$'), '-1'),
  ];
  final own = specPathSegments(section);
  // A share of a whole list: its items stand beside the list's segment.
  if (raw.isNotEmpty && raw.first.startsWith('${own.last}[')) {
    return [...own.take(own.length - 1), ...segs].join('/');
  }
  return [section, ...segs].join('/');
}

/// Every value of the section at [path] of [doc], keyed relative to it: a
/// content leaf by its relative path, a form field `<form path>#<field>`, a
/// headline `<path>@headline` (the section's own `@headline`); a list item's
/// segment written `<list>[<stored section id>]`, so items are matched by id
/// whatever their position. Derived places (`derivedFrom`, `inverseOf`,
/// `summaryOf`) are never shared and left out; empty values are absent;
/// texts are read as the release has them (release change marks accepted,
/// review marks rejected, annotation blocks removed).
Map<String, String> sharedSectionValues(
  SpecModel model,
  SpecDocument doc,
  String path,
) {
  final refl = SpecReflection(model);
  final out = <String, String>{};
  bool under(String p) =>
      p == path || p.startsWith('$path/') || _itemOf(p, path);
  String text(String v) =>
      specCompareViewText(v, SpecCompareView.release).trim();

  final keyCache = <String, String>{};
  String key(String p) =>
      keyCache.putIfAbsent(p, () => _relativeKey(doc, model, path, p));

  for (final p in doc.contentPaths) {
    if (!under(p)) continue;
    final f = refl.resolve(p)?.field;
    if (f != null && (f.derivedFrom != null || f.summaryOf != null)) continue;
    final v = text(doc.content(p) ?? '');
    if (v.isNotEmpty) out[key(p)] = v;
  }
  for (final p in doc.formPaths) {
    if (!under(p)) continue;
    final f = refl.resolve(p)?.field;
    if (f != null && (f.derivedFrom != null || f.summaryOf != null)) continue;
    for (final name in doc.formFieldNames(p)) {
      final spec = f?.formFields.where((x) => x.name == name).firstOrNull;
      if (spec != null &&
          (spec.derivedFrom != null ||
              spec.inverseOf != null ||
              spec.summaryOf != null)) {
        continue;
      }
      final v = text(doc.formField(p, name) ?? '');
      if (v.isNotEmpty) out['${key(p)}#$name'] = v;
    }
  }
  for (final p in doc.headlinePaths) {
    if (!under(p)) continue;
    final v = (doc.headline(p) ?? '').trim();
    if (v.isEmpty) continue;
    final k = key(p);
    out[k.isEmpty ? '@headline' : '$k@headline'] = v;
  }
  return out;
}

/// The key of [p] relative to [section]: its segments after the section's,
/// each list item segment `<base>-<n>` as `<base>[<stored id>]`; a list item
/// that is the section itself (a section path ending in an item) keeps its
/// own path as the anchor.
String _relativeKey(
  SpecDocument doc,
  SpecModel model,
  String section,
  String p,
) {
  final full = specPathSegments(p);
  final own = specPathSegments(section);
  var anchor = own.length;
  // A share of a whole list: its items stand beside the list's segment.
  if (full.length >= anchor && full[anchor - 1] != own.last) anchor--;
  final out = <String>[];
  var prefix = full.take(anchor).join('/');
  for (var i = anchor; i < full.length; i++) {
    final seg = full[i];
    final split = splitListItemSegment(seg);
    final listPath = split == null ? null : '$prefix/${split.base}';
    final itemPath = '$prefix/$seg';
    if (split != null && doc.listItems(listPath!).contains(itemPath)) {
      final items = doc.listItems(listPath);
      final pattern = SpecReflection(
        model,
      ).resolve(listPath)?.field?.sectionIdPattern;
      final id = effectiveListItemSectionId(
        storedId: doc.itemSectionId(itemPath),
        pattern: pattern,
        position: items.indexOf(itemPath) + 1,
        fallbackStem: split.base,
      );
      out.add('${split.base}[$id]');
    } else {
      out.add(seg);
    }
    prefix = itemPath;
  }
  return out.join('/');
}

/// The extract of the section at [path] of [doc] (`tom_specs_model_rules.md`
/// §9.7.1; SOM §12.9): a document holding the section's subtree and, one
/// level deep, the list entries its reference fields name.
///
/// An id [doc] holds no entry of is looked up in the other documents of
/// [set] (the release's documents; [doc] itself, when the set holds it, is
/// passed over): the first document that holds it gives the entry, the
/// Blueprint looked in last, since a Phase 3 document holds the full entry
/// of an id the Blueprint summarises. Each document that gives an entry
/// becomes a fragment of its own ([SpecSectionExtract.fragments], in the
/// set's order): the document with only those entries kept, in their own
/// model places. The ids no document holds are answered in
/// [SpecSectionExtract.external].
SpecSectionExtract sectionExtract(
  SpecModel model,
  SpecDocument doc,
  String path, {
  SpecDocumentSet? set,
}) {
  final refl = SpecReflection(model);

  // The ids the section's reference fields name.
  final ids = <String>[];
  for (final p in doc.formPaths) {
    if (!(p == path || p.startsWith('$path/') || _itemOf(p, path))) continue;
    final f = refl.resolve(p)?.field;
    for (final spec in f?.formFields ?? const <FormFieldSpec>[]) {
      if (spec.refersTo.isEmpty) continue;
      final v = doc.formField(p, spec.name) ?? '';
      for (final id in v.split(',')) {
        final t = id.trim();
        if (t.isNotEmpty && !ids.contains(t)) ids.add(t);
      }
    }
  }
  final referenced = <String>[];
  final missing = <String>[];
  for (final id in ids) {
    final at = _itemWithId(doc, model, id);
    if (at == null) {
      missing.add(id);
    } else if (!(at == path || at.startsWith('$path/') || _itemOf(at, path))) {
      referenced.add(at);
    }
  }

  // The ids the section's own document does not hold, from the other
  // documents of the set.
  final blueprint = set?.blueprintRoot == null
      ? null
      : set!.nameOf(set.blueprintRoot!);
  final others = <String>[
    if (set != null) ...[
      for (final n in set.names)
        if (n != blueprint && !identical(set[n], doc)) n,
      if (blueprint != null && !identical(set[blueprint], doc)) blueprint,
    ],
  ];
  final found = <String, List<String>>{};
  final external = <String>[];
  for (final id in missing) {
    String? holder;
    for (final n in others) {
      final at = _itemWithId(set![n]!, model, id);
      if (at == null) continue;
      found.putIfAbsent(n, () => []).add(at);
      holder = n;
      break;
    }
    if (holder == null) external.add(id);
  }
  final fragments = <SpecExtractFragment>[
    if (set != null)
      for (final n in set.names)
        if (found[n] case final paths?)
          SpecExtractFragment(
            n,
            set.rootOf(n),
            _keepOnly(set[n]!, {...paths}),
            paths,
          ),
  ];
  return SpecSectionExtract(
    _keepOnly(doc, {path, ...referenced}),
    path,
    referenced,
    external,
    fragments: fragments,
  );
}

/// A copy of [doc] holding only the subtrees at [roots] and the list
/// structure that holds them.
SpecDocument _keepOnly(SpecDocument doc, Set<String> roots) {
  final out = SpecDocument()..modelVersion = doc.modelVersion;
  out.loadJson(doc.toJson());
  bool keep(String p, Set<String> roots) => roots.any(
    (r) =>
        p == r ||
        p.startsWith('$r/') ||
        _itemOf(p, r) ||
        r.startsWith('$p/') ||
        RegExp('^${RegExp.escape(p)}-[0-9]+(/|\$)').hasMatch(r),
  );

  // Keep the subtrees and the list structure that holds them; drop
  // everything else.
  for (final p in out.contentPaths.toList()) {
    if (!keep(p, roots)) out.setContent(p, '');
  }
  for (final p in out.formPaths.toList()) {
    if (keep(p, roots)) continue;
    for (final n in out.formFieldNames(p).toList()) {
      out.setFormField(p, n, '');
    }
  }
  for (final p in out.headlinePaths.toList()) {
    if (!keep(p, roots)) out.setHeadline(p, '');
  }
  for (final p in out.codeSpecPaths.toList()) {
    if (!keep(p, roots)) out.setCodeSpec(p, '');
  }
  for (final p in out.unitsPaths.toList()) {
    if (!keep(p, roots)) out.setUnits(p, '');
  }
  for (final p in out.changesPaths.toList()) {
    if (!keep(p, roots)) out.setChanges(p, const []);
  }
  // Only the trailing items a list does not keep go: an item before a kept
  // one stays, empty, so the kept item keeps the position its path names
  // (an item of a scalar list holds no nested value to keep it otherwise).
  for (final l in out.listPaths.toList()) {
    for (final item in out.listItems(l).reversed.toList()) {
      if (keep(item, roots) || out.hasValuesUnder(item)) break;
      out.removeListItem(item);
    }
  }
  return out;
}

/// [fragment], an extract of the section at [path], with each list item along
/// [path] at the position [path] names: an extract taken before
/// [sectionExtract] kept the items before a kept one (an item of a scalar
/// list, notably) holds it at an earlier position. Each such item is found by
/// the stored section id [reference] holds at that position and moved there,
/// empty items standing in for the ones left out. A list item the fragment
/// already holds at its position, or one [reference] gives no stored id to,
/// is left as it is. Changes [fragment] and returns it.
SpecDocument alignExtract(
  SpecModel model,
  SpecDocument fragment,
  SpecDocument reference,
  String path,
) {
  var prefix = '';
  for (final seg in specPathSegments(path)) {
    final target = prefix.isEmpty ? seg : '$prefix/$seg';
    final split = splitListItemSegment(seg);
    if (split != null && prefix.isNotEmpty) {
      final listPath = '$prefix/${split.base}';
      final id = reference.itemSectionId(target);
      final items = fragment.listItems(listPath);
      if (id != null &&
          !(items.contains(target) && fragment.itemSectionId(target) == id)) {
        final at = items.where((i) => fragment.itemSectionId(i) == id);
        if (at.length == 1 && items.indexOf(at.single) < split.seq - 1) {
          final item = at.single;
          while (fragment.listItems(listPath).length < split.seq) {
            fragment.addListItem(listPath);
          }
          fragment.moveListItem(model, item, split.seq - 1);
        }
      }
    }
    prefix = target;
  }
  return fragment;
}

/// An extract: [document] holding the section at [path] and the
/// [referenced] entries of its own document, [fragments] the entries of the
/// other documents of the set, [external] the ids named but found in no
/// document.
class SpecSectionExtract {
  /// The extract's document.
  final SpecDocument document;

  /// The section's path.
  final String path;

  /// The paths of the referenced entries of the section's own document.
  final List<String> referenced;

  /// The ids referenced that no document holds an entry of.
  final List<String> external;

  /// A fragment per other document of the set holding referenced entries,
  /// in the set's order.
  final List<SpecExtractFragment> fragments;

  /// Every part.
  const SpecSectionExtract(
    this.document,
    this.path,
    this.referenced,
    this.external, {
    this.fragments = const [],
  });
}

/// The documents of an extract's text (SOM §12.9), in order: the text split
/// at each line that is `---` alone (a YAML document separator), each part
/// as written; a text without one is one document. The first is the
/// fragment of the section's own document, each later one a fragment of
/// another document of the set holding its referenced entries.
List<String> extractBodyDocuments(String text) {
  final parts = text.split(RegExp(r'^---$\n?', multiLine: true));
  return [
    parts.first,
    for (final p in parts.skip(1))
      if (p.trim().isNotEmpty) p,
  ];
}

/// A fragment of an extract (SOM §12.9): the document [name] of the set (its
/// root [rootType]) with only the [referenced] entries kept, in their own
/// model places.
class SpecExtractFragment {
  /// The document's name in the set, and its root type.
  final String name;

  /// The root type the document populates.
  final String? rootType;

  /// The document with only the referenced entries kept.
  final SpecDocument document;

  /// The paths of the referenced entries.
  final List<String> referenced;

  /// Every part.
  const SpecExtractFragment(
    this.name,
    this.rootType,
    this.document,
    this.referenced,
  );
}

/// The path of the list item of [doc] whose effective section id is [id].
String? _itemWithId(SpecDocument doc, SpecModel model, String id) {
  final refl = SpecReflection(model);
  for (final l in doc.listPaths) {
    final items = doc.listItems(l);
    String? pattern;
    for (var i = 0; i < items.length; i++) {
      final stored = doc.itemSectionId(items[i]);
      if (stored == id) return items[i];
      if (stored != null) continue;
      pattern ??= refl.resolve(l)?.field?.sectionIdPattern ?? '';
      final eff = effectiveListItemSectionId(
        storedId: null,
        pattern: pattern.isEmpty ? null : pattern,
        position: i + 1,
        fallbackStem: specPathSegments(l).last,
      );
      if (eff == id) return items[i];
    }
  }
  return null;
}
