/// The identifiers a specification's texts name, resolved against the
/// registries of its document set (`tomspecs :spec-text-references`,
/// `process_checks.md`).
///
/// A text names far more than its reference fields: section ids, the
/// operations and members of the operation registry, `Entity.attribute` and
/// `EnumName.value`, message keys, error codes, settings, jobs, rules,
/// requirements and use-case extensions (`UC-12 extension 2a`). Every
/// identifier a value writes as a code span is classified and resolved; one
/// that resolves nowhere is a **warning**, a lead a person judges. A
/// same-document `[ID]` and a bare section id are the instance tier's
/// (`danglingProseReference`), certain and not repeated here.
///
/// A text of an operation or an external interface whose API style is not
/// REST that describes a REST shape — an HTTP method with a path, problem
/// details, content negotiation — is a warning too: the Tom server contract
/// is one POST per operation with a result envelope (`codespecs_mapping.md`
/// §7, `tom_specs_model_rules.md` §6.4).
library;

import 'package:yaml/yaml.dart';

import '../spec_document.dart';
import '../spec_model.dart';
import '../spec_reference_aliases.dart';
import '../spec_reflection.dart';
import '../spec_review_annotations.dart' show applyInlineMarksText;
import '../spec_section_id.dart';
import '../spec_validator.dart'
    show specProseValues, specSectionIdNames, SpecSectionIdNames;
import '../spec_value_markdown.dart' show specProseCodeSpans;

/// The kinds of identifier a project names by a pattern in
/// `<spec-root>/checks/text_references.yaml`, each with the registries it
/// resolves against.
const textReferenceKinds = <String, String>{
  'operation': 'the operation names (SVOPE.operationName)',
  'member': 'the request and response members (SVOPM headlines)',
  'attribute': "every entity's attributes (DAATT headlines, key columns)",
  'enumValue': "every domain enum's values (DMEVA.valueId)",
  'messageKey': 'the message keys (MSGKE.key)',
  'handler': 'the access handlers (AZHAN.handlerName)',
  'role': 'the authorization roles (AZRO.roleName)',
  'entitlement':
      'the entitlements and resource keys (ENT.entitlementName, '
      'RESKEY.resourceKey)',
  'errorCode': 'the error codes (SYERCO.errorCode, ERCEN.code)',
  'setting': 'the setting keys (SCSET, USSET, CCSET, DSSET settingKey)',
  'job': 'the scheduled jobs (SCJOB: id, headline number, headline)',
  'rule': 'the business rules (BIRU: id, headline number, headline)',
  'requirement':
      'the requirements (FRE, TERQ, SECRQ, ORRQ: id, headline number, '
      'headline)',
};

/// The warning codes, in report order.
const textReferenceCodes = [
  'unknownSectionId',
  'unknownAttribute',
  'unknownEnumValue',
  'unknownIdentifier',
  'unknownUseCase',
  'unknownExtension',
  'restShape',
];

/// The project's patterns: `<spec-root>/checks/text_references.yaml`.
class TextReferencesConfig {
  /// A configuration of [kinds] (kind → patterns), the use-case extension
  /// pattern and the identifiers never reported.
  TextReferencesConfig({
    Map<String, List<RegExp>>? kinds,
    RegExp? extension,
    Set<String>? exceptions,
    List<RegExp>? ignore,
  }) : kinds = kinds ?? const {},
       extension = extension ?? defaultExtensionPattern,
       exceptions = exceptions ?? const {},
       ignore = ignore ?? const [];

  /// The default use-case extension pattern: `UC-12 extension 2a`, its
  /// first group the use case's number, its second the extension's label.
  static final defaultExtensionPattern = RegExp(
    r'\b([A-Z][A-Z0-9]*-\d+) extension (\d+[a-z]+)\b',
  );

  /// The patterns per kind ([textReferenceKinds]): a code span matching one
  /// is an identifier of that kind.
  final Map<String, List<RegExp>> kinds;

  /// The use-case extension pattern (groups: the use case, the label).
  final RegExp extension;

  /// Identifiers never reported (reviewed leads).
  final Set<String> exceptions;

  /// Patterns of identifiers never reported (a project's convention the
  /// registries do not declare, such as a key built from two names).
  final List<RegExp> ignore;

  /// Whether a warning for [id] is left out.
  bool quiet(String id) =>
      exceptions.contains(id) || ignore.any((p) => p.hasMatch(id));

  /// Reads [yaml]: `kinds: {<kind>: [<regex>, ...]}`, `extension: <regex>`,
  /// `exceptions: [<identifier>, ...]`, `ignore: [<regex>, ...]`. An unknown kind or a pattern that is
  /// no regular expression throws a [FormatException].
  factory TextReferencesConfig.parse(String yaml) {
    final doc = loadYaml(yaml);
    if (doc == null) return TextReferencesConfig();
    if (doc is! Map) {
      throw const FormatException('text_references.yaml: a map expected');
    }
    final kinds = <String, List<RegExp>>{};
    final k = doc['kinds'];
    if (k is Map) {
      for (final e in k.entries) {
        final kind = '${e.key}';
        if (!textReferenceKinds.containsKey(kind)) {
          throw FormatException(
            'text_references.yaml: unknown kind "$kind" '
            '(${textReferenceKinds.keys.join(', ')})',
          );
        }
        final list = e.value is List ? e.value as List : [e.value];
        kinds[kind] = [for (final p in list) RegExp('$p')];
      }
    }
    final ext = doc['extension'];
    return TextReferencesConfig(
      kinds: kinds,
      extension: ext == null ? null : RegExp('$ext'),
      exceptions: {
        for (final x in (doc['exceptions'] as List? ?? const [])) '$x',
      },
      ignore: [
        for (final x in (doc['ignore'] as List? ?? const [])) RegExp('$x'),
      ],
    );
  }
}

/// One warning: where a text names what, and why it is a lead.
class TextReferenceWarning {
  /// A warning [code] for [id] at [path] (form field [field]) of [document].
  const TextReferenceWarning({
    required this.code,
    required this.document,
    required this.path,
    required this.id,
    required this.message,
    this.field,
  });

  /// One of [textReferenceCodes].
  final String code;

  /// The document's name in the set.
  final String document;

  /// The value's document path.
  final String path;

  /// The form field holding the text; null for a content leaf.
  final String? field;

  /// The identifier (or the REST shape) the text names.
  final String id;

  /// What is wrong, for the reader.
  final String message;

  @override
  String toString() =>
      '$code $document $path${field == null ? '' : ' "$field"'}: $message';

  /// The warning as JSON.
  Map<String, Object?> toJson() => {
    'code': code,
    'document': document,
    'path': path,
    if (field != null) 'field': field,
    'id': id,
    'message': message,
  };
}

/// The result of [checkTextReferences].
class TextReferencesReport {
  /// A report of [warnings] over [values] values naming [identifiers]
  /// identifiers.
  const TextReferencesReport(this.warnings, this.values, this.identifiers);

  /// The warnings, by document, path, field and order of appearance.
  final List<TextReferenceWarning> warnings;

  /// The prose values read.
  final int values;

  /// The code-span identifiers classified.
  final int identifiers;

  /// The number of warnings per code, every code listed.
  Map<String, int> get counts => {
    for (final c in textReferenceCodes)
      c: warnings.where((w) => w.code == c).length,
  };
}

/// Checks the identifiers the prose of [documents] (name → document) names
/// against the registries of all of them ([config]: the project's patterns).
TextReferencesReport checkTextReferences(
  SpecModel model,
  Map<String, SpecDocument> documents, {
  TextReferencesConfig? config,
}) {
  final cfg = config ?? TextReferencesConfig();
  final refl = SpecReflection(model);
  final index = _Index(refl, documents);
  final warnings = <TextReferenceWarning>[];
  var values = 0, identifiers = 0;
  for (final name in documents.keys.toList()..sort()) {
    final doc = documents[name]!;
    final rest = _restScopes(refl, doc);
    for (final v in specProseValues(refl, doc)) {
      values++;
      final seen = <String>{};
      void warn(String code, String id, String message) {
        if (cfg.quiet(id) || !seen.add('$code $id')) return;
        warnings.add(
          TextReferenceWarning(
            code: code,
            document: name,
            path: v.path,
            field: v.field,
            id: id,
            message: message,
          ),
        );
      }

      for (final span in specProseCodeSpans(v.text)) {
        if (span.contains(RegExp(r'\s'))) continue;
        identifiers++;
        index.classify(span, cfg, warn);
      }
      for (final m in cfg.extension.allMatches(v.text)) {
        index.extension(m.group(1)!, m.group(2)!, warn);
      }
      final scope = _scopeOf(v.path, rest);
      if (scope != null) {
        for (final shape in _restShapes(v.text)) {
          warn(
            'restShape',
            shape,
            'the text of ${scope.$1} (API style ${scope.$2}) describes a REST '
                'shape: $shape',
          );
        }
      }
    }
  }
  return TextReferencesReport(warnings, values, identifiers);
}

/// The registries of the document set, indexed for the classification.
class _Index {
  _Index(this.refl, Map<String, SpecDocument> documents) {
    final roots = <String>{};
    for (final doc in documents.values) {
      for (final p in [
        ...doc.contentPaths,
        ...doc.formPaths,
        ...doc.listPaths,
        ...doc.headlinePaths,
      ]) {
        final slash = p.indexOf('/');
        final root = refl.rootForSegment(slash < 0 ? p : p.substring(0, slash));
        if (root != null) roots.add(root.type);
      }
    }
    names = specSectionIdNames(refl, roots);
    known.addAll(names.fixed);
    for (final doc in documents.values) {
      _items(doc);
      _forms(doc);
    }
    // The entities' attributes and the enums' values, by the nearest entry
    // above each item.
    for (final a in _byClass['DAATT'] ?? const <_Item>[]) {
      final e = _owner(a, 'DAENT');
      if (e == null) continue;
      final attrs = attributes.putIfAbsent(e.name ?? e.headline, () => {});
      attrs.add(a.headline);
      final column = a.doc.formField('${a.path}/DAATT-IDEN', 'columnName');
      if (column != null && column.isNotEmpty) attrs.add(column.trim());
    }
    // A key's columns are attributes too (an `id` the key declares).
    for (final k in _byClass['KEATT'] ?? const <_Item>[]) {
      final e = _owner(k, 'DAENT');
      final columns = k.doc.formField('${k.path}/content', 'keyColumns');
      if (e == null || columns == null) continue;
      final attrs = attributes.putIfAbsent(e.name ?? e.headline, () => {});
      for (final c in columns.split(',')) {
        if (c.trim().isNotEmpty) attrs.add(c.trim());
      }
    }
    for (final v in _byClass['DMEVA'] ?? const <_Item>[]) {
      final e = _owner(v, 'DMENE');
      final id = v.doc.formField('${v.path}/content', 'valueId')?.trim();
      if (e?.name == null || id == null || id.isEmpty) continue;
      enumValues.putIfAbsent(e!.name!, () => {}).add(id);
    }
    for (final x in _byClass['EXTEN'] ?? const <_Item>[]) {
      final uc = _owner(x, 'INEN');
      if (uc == null) continue;
      final label = x.headline.split(RegExp(r'\s')).first;
      extensions.putIfAbsent(uc.id, () => {}).add(label);
    }
    // A use case is named by its id, the number its headline starts with
    // (`UC-01 — Sign in`) or its id after the list's stem (`INEN-INTE-UC-01`).
    for (final uc in _byClass['INEN'] ?? const <_Item>[]) {
      useCases[uc.id] = uc.id;
      final n = specHeadlineNumber(uc.headline);
      if (n != null) useCases.putIfAbsent(n, () => uc.id);
      final tail = RegExp(r'^INEN-INTE-(.+)$').firstMatch(uc.id)?.group(1);
      if (tail != null) useCases.putIfAbsent(tail, () => uc.id);
    }
  }

  final SpecReflection refl;
  late final SpecSectionIdNames names;

  /// Every section id of the set: the roots' fixed ids and the item ids.
  final known = <String>{};

  /// The values of each registry slot, `<SECTIONID>.<field>`.
  final slots = <String, Set<String>>{};

  /// Entity name → attribute names (headlines, column names).
  final attributes = <String, Set<String>>{};

  /// Domain enum name → value ids.
  final enumValues = <String, Set<String>>{};

  /// Use case id → extension labels.
  final extensions = <String, Set<String>>{};

  /// A use case's id or headline number → its id.
  final useCases = <String, String>{};

  final _byClass = <String, List<_Item>>{};

  void _items(SpecDocument doc) {
    for (final listPath in doc.listPaths.toList()..sort()) {
      final res = refl.resolve(listPath);
      final pattern = res?.field?.sectionIdPattern;
      final stem = res?.field?.name ?? listPath.split('/').last;
      final items = doc.listItems(listPath);
      for (var i = 0; i < items.length; i++) {
        final sid = refl.resolve(items[i])?.targetClass?.sectionId;
        final id = effectiveListItemSectionId(
          storedId: doc.itemSectionId(items[i]),
          pattern: pattern,
          position: i + 1,
          fallbackStem: stem,
        );
        known.add(id);
        if (sid == null) continue;
        final headline = applyInlineMarksText(
          doc.headline(items[i]) ?? '',
          accept: false,
        ).trim();
        final name = switch (sid) {
          'DAENT' =>
            doc.formField('${items[i]}/DAENT-IDEN', 'entityName') ??
                doc.formField('${items[i]}/content', 'entityName'),
          'DMENE' => doc.formField('${items[i]}/content', 'enumName'),
          _ => null,
        }?.trim();
        _byClass
            .putIfAbsent(sid, () => [])
            .add(_Item(doc, items[i], id, headline, name));
      }
    }
  }

  void _forms(SpecDocument doc) {
    for (final path in doc.formPaths) {
      final slash = path.lastIndexOf('/');
      if (slash < 0) continue;
      final owner = refl.resolve(path.substring(0, slash))?.targetClass;
      final sid = owner?.sectionId;
      if (sid == null) continue;
      for (final f in doc.formFieldNames(path)) {
        final v = doc.formField(path, f)?.trim();
        if (v == null || v.isEmpty) continue;
        slots.putIfAbsent('$sid.$f', () => {}).add(v);
      }
    }
  }

  _Item? _owner(_Item item, String sid) {
    _Item? best;
    for (final o in _byClass[sid] ?? const <_Item>[]) {
      if (o.doc == item.doc &&
          item.path.startsWith('${o.path}/') &&
          (best == null || o.path.length > best.path.length)) {
        best = o;
      }
    }
    return best;
  }

  /// The names of the entries of the registries [sids]: id, headline
  /// number, headline.
  Set<String> _entryNames(List<String> sids) => {
    for (final sid in sids)
      for (final i in _byClass[sid] ?? const <_Item>[]) ...[
        i.id,
        i.headline,
        ?specHeadlineNumber(i.headline),
      ],
  };

  late final Map<String, Set<String>> _kindNames = {
    'operation': {...?slots['SVOPE.operationName']},
    'member': {
      for (final i in _byClass['SVOPM'] ?? const <_Item>[]) i.headline,
    },
    'attribute': {for (final a in attributes.values) ...a},
    'enumValue': {for (final v in enumValues.values) ...v},
    'messageKey': {...?slots['MSGKE.key']},
    'handler': {...?slots['AZHAN.handlerName']},
    'role': {...?slots['AZRO.roleName']},
    'entitlement': {
      ...?slots['ENT.entitlementName'],
      ...?slots['RESKEY.resourceKey'],
    },
    'errorCode': {...?slots['SYERCO.errorCode'], ...?slots['ERCEN.code']},
    'setting': {
      for (final s in ['SCSET', 'USSET', 'CCSET', 'DSSET'])
        ...?slots['$s.settingKey'],
    },
    'job': _entryNames(['SCJOB']),
    'rule': _entryNames(['BIRU']),
    'requirement': _entryNames(['FRE', 'TERQ', 'SECRQ', 'ORRQ']),
  };

  static final _qualified = RegExp(
    r'^([A-Za-z_][A-Za-z0-9_]*)\.([A-Za-z_][A-Za-z0-9_]*)$',
  );
  static final _sectionIdShape = RegExp(r'^[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)+$');

  void classify(
    String id,
    TextReferencesConfig cfg,
    void Function(String code, String id, String message) warn,
  ) {
    if (_sectionIdShape.hasMatch(id) && names.inScopeStem(id)) {
      if (!known.contains(id)) {
        warn(
          'unknownSectionId',
          id,
          '`$id` names a section no document of the set holds',
        );
      }
      return;
    }
    final q = _qualified.firstMatch(id);
    if (q != null) {
      final a = q.group(1)!, b = q.group(2)!;
      final attrs = attributes[a];
      if (attrs != null) {
        if (!attrs.contains(b)) {
          warn(
            'unknownAttribute',
            id,
            '`$id`: the entity $a has no attribute $b',
          );
        }
        return;
      }
      final values = enumValues[a];
      if (values != null) {
        if (!values.contains(b)) {
          warn('unknownEnumValue', id, '`$id`: the enum $a has no value $b');
        }
        return;
      }
    }
    final matching = [
      for (final e in cfg.kinds.entries)
        if (e.value.any((p) => p.hasMatch(id))) e.key,
    ];
    if (matching.isEmpty) return;
    if (matching.any((k) => _kindNames[k]!.contains(id))) return;
    warn(
      'unknownIdentifier',
      id,
      '`$id` is written as ${matching.join(' or ')} (checks/'
          'text_references.yaml), but none of '
          '${matching.map((k) => textReferenceKinds[k]).join(', ')} '
          'declares it',
    );
  }

  void extension(
    String useCase,
    String label,
    void Function(String code, String id, String message) warn,
  ) {
    final id = useCases[useCase];
    if (id == null) {
      if (_byClass.containsKey('INEN')) {
        warn(
          'unknownUseCase',
          useCase,
          '"$useCase extension $label": no use case is $useCase',
        );
      }
      return;
    }
    if (!(extensions[id]?.contains(label) ?? false)) {
      warn(
        'unknownExtension',
        '$useCase extension $label',
        '"$useCase extension $label": $useCase has no extension $label',
      );
    }
  }
}

class _Item {
  _Item(this.doc, this.path, this.id, this.headline, this.name);
  final SpecDocument doc;
  final String path;
  final String id;
  final String headline;
  final String? name;
}

/// The operations and external interfaces of [doc] whose API style is not
/// REST: item path → (what it is, its style). An operation without a style
/// is Tom's POST contract; an interface without one states none and is not
/// read.
Map<String, (String, String)> _restScopes(
  SpecReflection refl,
  SpecDocument doc,
) {
  final out = <String, (String, String)>{};
  for (final listPath in doc.listPaths) {
    for (final item in doc.listItems(listPath)) {
      final sid = refl.resolve(item)?.targetClass?.sectionId;
      if (sid == 'SVOPE') {
        final style = doc.formField('$item/SVOCT', 'apiStyle')?.trim() ?? '';
        if (style != 'rest') {
          final name =
              doc.formField('$item/content', 'operationName')?.trim() ?? item;
          out[item] = (
            'the operation $name',
            style.isEmpty ? 'tomPost' : style,
          );
        }
      } else if (sid == 'EIE') {
        final style = doc.formField('$item/EIE-IDEN', 'apiStyle')?.trim() ?? '';
        if (style.isNotEmpty && style != 'rest') {
          out[item] = ('the external interface $item', style);
        }
      }
    }
  }
  return out;
}

(String, String)? _scopeOf(String path, Map<String, (String, String)> scopes) {
  if (scopes.isEmpty) return null;
  var p = path;
  while (true) {
    final hit = scopes[p];
    if (hit != null) return hit;
    final slash = p.lastIndexOf('/');
    if (slash < 0) return null;
    p = p.substring(0, slash);
  }
}

final _methodPath = RegExp(
  r'\b(GET|PUT|PATCH|DELETE|POST|HEAD|OPTIONS) (/[^\s`),;]*)',
);
final _problemDetails = RegExp(
  r'application/problem\+json|\bproblem details\b|\bRFC ?(7807|9457)\b',
  caseSensitive: false,
);
final _contentNegotiation = RegExp(
  r'\bcontent negotiation\b|\bAccept: |\bAccept header\b',
  caseSensitive: false,
);

/// The REST shapes [text] describes, in order.
List<String> _restShapes(String text) => [
  for (final m in _methodPath.allMatches(text)) '${m.group(1)} ${m.group(2)}',
  for (final m in _problemDetails.allMatches(text)) m.group(0)!,
  for (final m in _contentNegotiation.allMatches(text)) m.group(0)!,
];
