/// The operation registry agrees with itself (`tomspecs :spec-operations`,
/// `process_checks.md`): an operation's id and name, the screens that call
/// it, its idempotency and its request, the error codes its text names, its
/// business-object twin, and the types of its members.
///
/// Read per document of the set: each document's operations (`SVOPE`),
/// screens (`SCREN`) and business-object operations (`OBOP`). The error codes
/// a text may name, and the entities and their attributes, are the whole
/// set's.
library;

import '../spec_document.dart';
import '../spec_model.dart';
import '../spec_reflection.dart';
import '../spec_review_annotations.dart' show applyInlineMarksText;
import '../spec_section_id.dart';

/// The finding codes, in report order.
const operationFindingCodes = [
  'operationIdMismatch',
  'operationNameDuplicate',
  'primaryActionNotCalled',
  'idempotencyKeyMismatch',
  'errorCodeNotListed',
  'twinIdempotencyMismatch',
  'twinAuthorizationMismatch',
];

/// The warning codes.
const operationWarningCodes = ['memberTypeMismatch'];

/// One finding or warning of [checkOperations].
class OperationFinding {
  /// A [code] at [path] (form field [field]) of [document].
  const OperationFinding({
    required this.code,
    required this.document,
    required this.path,
    required this.message,
    this.field,
  });

  /// One of [operationFindingCodes] or [operationWarningCodes].
  final String code;

  /// The document's name in the set.
  final String document;

  /// The document path.
  final String path;

  /// The form field; null when the finding is about the item.
  final String? field;

  /// What is wrong.
  final String message;

  /// Whether it is a warning (a lead a person judges).
  bool get isWarning => operationWarningCodes.contains(code);

  @override
  String toString() =>
      '$code $document $path${field == null ? '' : ' "$field"'}: $message';

  /// The finding as JSON.
  Map<String, Object?> toJson() => {
    'code': code,
    'warning': isWarning,
    'document': document,
    'path': path,
    if (field != null) 'field': field,
    'message': message,
  };
}

/// The result of [checkOperations].
class OperationsReport {
  /// A report over [operations] operations, [screens] screens and [twins]
  /// business-object operations.
  const OperationsReport(
    this.findings,
    this.operations,
    this.screens,
    this.twins,
  );

  /// The findings and warnings, by document, then rule, then path.
  final List<OperationFinding> findings;

  /// The server operations read.
  final int operations;

  /// The screens naming a primary action.
  final int screens;

  /// The business-object operations with a server operation of their name.
  final int twins;

  /// The findings, warnings left out.
  List<OperationFinding> get errors => [
    for (final f in findings)
      if (!f.isWarning) f,
  ];

  /// The warnings.
  List<OperationFinding> get warnings => [
    for (final f in findings)
      if (f.isWarning) f,
  ];

  /// The number per code, every code listed.
  Map<String, int> get counts => {
    for (final c in [...operationFindingCodes, ...operationWarningCodes])
      c: findings.where((f) => f.code == c).length,
  };
}

/// The kebab form of an operation name, as its item id carries it:
/// `createTenant` → `CREATE-TENANT`, `getOidcConfig2` → `GET-OIDC-CONFIG2`.
String operationKebab(String name) => name
    .replaceAllMapped(
      RegExp(r'(?<=[a-z0-9])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z])'),
      (_) => '-',
    )
    .toUpperCase();

/// The idempotency a business-object operation's text states: `With an
/// idempotency key …` is `idempotentWithKey`, `Yes …` `idempotent`, `No …`
/// `notIdempotent`; null when it states none of them.
String? twinIdempotency(String text) {
  final t = text.trim().toLowerCase();
  if (t.contains('idempotency key')) return 'idempotentWithKey';
  if (RegExp(r'^yes\b').hasMatch(t)) return 'idempotent';
  if (RegExp(r'^no\b').hasMatch(t)) return 'notIdempotent';
  return null;
}

/// The data types a member and an attribute are compared in (the model's
/// `DataAttributeKind` values); another type is not compared.
const _comparableTypes = {
  'string',
  'integer',
  'decimal',
  'date',
  'dateTime',
  'binary',
  'boolean',
  'uuid',
  'json',
  'enumeration',
};

/// Checks the operation registry of [documents] (name → document).
OperationsReport checkOperations(
  SpecModel model,
  Map<String, SpecDocument> documents,
) {
  final refl = SpecReflection(model);
  final out = <OperationFinding>[];
  final items = {
    for (final e in documents.entries) e.key: _items(refl, e.value),
  };

  // The set's error codes, and its entities with their attributes' types.
  final codes = <String>{};
  final entityTypes = <String, Map<String, String>>{};
  for (final e in documents.entries) {
    final doc = e.value;
    for (final path in doc.formPaths) {
      for (final f in ['code', 'errorCode']) {
        final v = doc.formField(path, f)?.trim();
        if (v == null || v.isEmpty) continue;
        final owner = refl
            .resolve(path.substring(0, path.lastIndexOf('/')))
            ?.targetClass
            ?.sectionId;
        if (owner == 'ERCEN' || owner == 'SYERCO') codes.add(v);
      }
    }
    final its = items[e.key]!;
    for (final entity in its['DAENT'] ?? const <_Item>[]) {
      final name =
          _read(doc, '${entity.path}/DAENT-IDEN', 'entityName') ??
          entity.headline;
      if (name.isEmpty) continue;
      final types = entityTypes.putIfAbsent(name, () => {});
      for (final a in its['DAATT'] ?? const <_Item>[]) {
        if (!a.path.startsWith('${entity.path}/')) continue;
        final t = _read(doc, '${a.path}/DAATT-DATA', 'dataType');
        if (t != null && a.headline.isNotEmpty) types[a.headline] ??= t;
      }
    }
  }
  final codePattern = codes.isEmpty
      ? null
      : RegExp(
          '(?<![A-Za-z0-9_-])(${(codes.toList()..sort((a, b) => b.length.compareTo(a.length))).map(RegExp.escape).join('|')})(?![A-Za-z0-9_-])',
        );

  var operations = 0, screens = 0, twins = 0;
  for (final name in documents.keys.toList()..sort()) {
    final doc = documents[name]!;
    final its = items[name]!;
    void add(String code, String path, String message, {String? field}) =>
        out.add(
          OperationFinding(
            code: code,
            document: name,
            path: path,
            field: field,
            message: message,
          ),
        );

    // The operations by name.
    final ops = <String, _Item>{};
    for (final op in its['SVOPE'] ?? const <_Item>[]) {
      operations++;
      final content = '${op.path}/content';
      final opName = _read(doc, content, 'operationName') ?? '';
      if (opName.isEmpty) continue;

      // 1. Id and name; no name twice.
      final tail = RegExp(r'^SVOPE-OPER-(.+)$').firstMatch(op.id)?.group(1);
      if (tail != null &&
          !RegExp(r'^\d+$').hasMatch(tail) &&
          tail != operationKebab(opName)) {
        add(
          'operationIdMismatch',
          op.path,
          'the id ${op.id} does not carry the operation name $opName '
              '(SVOPE-OPER-${operationKebab(opName)})',
        );
      }
      final first = ops[opName];
      if (first != null) {
        add(
          'operationNameDuplicate',
          content,
          'the operation name $opName is ${first.path}\'s too',
          field: 'operationName',
        );
        continue;
      }
      ops[opName] = op;

      // 3. idempotentWithKey exactly when the request has an idempotency key.
      final idem = _read(doc, '${op.path}/SVOCT', 'idempotency') ?? '';
      final hasKey = (its['SVOPM'] ?? const <_Item>[]).any(
        (m) =>
            m.path.startsWith('${op.path}/SVOPM-REQM-LST-') &&
            m.headline.toLowerCase().replaceAll(RegExp('[^a-z]'), '') ==
                'idempotencykey',
      );
      if (idem.isNotEmpty && (idem == 'idempotentWithKey') != hasKey) {
        add(
          'idempotencyKeyMismatch',
          '${op.path}/SVOCT',
          hasKey
              ? 'the request has an idempotency key, but the idempotency is '
                    '$idem, not idempotentWithKey'
              : 'the idempotency is idempotentWithKey, but the request has no '
                    'idempotency-key member',
          field: 'idempotency',
        );
      }

      // 4. An error code the operation's text names is in its error codes.
      if (codePattern != null) {
        final listed = {
          for (final c in (_read(doc, content, 'errorCodes') ?? '').split(','))
            if (c.trim().isNotEmpty) c.trim(),
        };
        final seen = <String>{};
        for (final (path, field, text) in _texts(doc, op.path)) {
          if (path == content && field == 'errorCodes') continue;
          for (final m in codePattern.allMatches(text)) {
            final c = m.group(1)!;
            if (listed.contains(c) || !seen.add(c)) continue;
            add(
              'errorCodeNotListed',
              path,
              'the text names the error code $c, which the operation\'s '
                  'error codes do not list',
              field: field,
            );
          }
        }
      }

      // Warning: a member named like an attribute of the primary entity has
      // another type.
      final entity = _read(doc, content, 'primaryDataEntity');
      final types = entity == null ? null : entityTypes[entity];
      if (types != null) {
        for (final m in its['SVOPM'] ?? const <_Item>[]) {
          if (!m.path.startsWith('${op.path}/')) continue;
          final attrType = types[m.headline];
          final memberType = _read(doc, '${m.path}/content', 'memberType');
          if (attrType == null ||
              memberType == null ||
              !_comparableTypes.contains(attrType) ||
              !_comparableTypes.contains(memberType) ||
              attrType == memberType) {
            continue;
          }
          add(
            'memberTypeMismatch',
            '${m.path}/content',
            'the member ${m.headline} is $memberType, but $entity.'
                '${m.headline} is $attrType',
            field: 'memberType',
          );
        }
      }
    }

    // 2. A screen's primary action is an operation one of its actions calls.
    for (final screen in its['SCREN'] ?? const <_Item>[]) {
      final action = _read(doc, '${screen.path}/SCETR', 'primaryAction');
      if (action == null || action.isEmpty) continue;
      screens++;
      final called = <String>{
        for (final a in its['SCRAC'] ?? const <_Item>[])
          if (a.path.startsWith('${screen.path}/'))
            for (final o
                in (_read(doc, '${a.path}/content', 'operations') ?? '').split(
                  ',',
                ))
              if (o.trim().isNotEmpty) o.trim(),
      };
      if (!called.contains(action)) {
        add(
          'primaryActionNotCalled',
          '${screen.path}/SCETR',
          'the primary action $action is called by none of the screen\'s '
              'actions${called.isEmpty ? '' : ' (they call ${(called.toList()..sort()).join(', ')})'}',
          field: 'primaryAction',
        );
      }
    }

    // 5. A business-object operation and its server operation agree.
    for (final bo in its['OBOP'] ?? const <_Item>[]) {
      final tail = RegExp(r'^OBOP-OPER-(.+)$').firstMatch(bo.id)?.group(1);
      _Item? op = ops[bo.headline];
      if (op == null && tail != null) {
        for (final e in ops.entries) {
          if (operationKebab(e.key) == tail) op = e.value;
        }
      }
      if (op == null) continue;
      twins++;
      final governance = '${bo.path}/OOEG';
      final opName = _read(doc, '${op.path}/content', 'operationName')!;
      final stated = twinIdempotency(
        _read(doc, governance, 'idempotent') ?? '',
      );
      final idem = _read(doc, '${op.path}/SVOCT', 'idempotency') ?? '';
      if (stated != null && idem.isNotEmpty && stated != idem) {
        add(
          'twinIdempotencyMismatch',
          governance,
          'the business-object operation states $stated, the server '
              'operation $opName is $idem',
          field: 'idempotent',
        );
      }
      final text = _read(doc, governance, 'authorization') ?? '';
      if (text.isEmpty) continue;
      final mismatch = twinAuthorizationMismatch(
        text,
        kind: _read(doc, '${op.path}/authorization/content', 'requirementKind'),
        names: _authorizationNames(doc, op.path),
      );
      if (mismatch != null) {
        add(
          'twinAuthorizationMismatch',
          governance,
          'the server operation $opName $mismatch',
          field: 'authorization',
        );
      }
    }
  }

  // By document, then rule, then path.
  final order = [...operationFindingCodes, ...operationWarningCodes];
  out.sort((a, b) {
    final d = a.document.compareTo(b.document);
    if (d != 0) return d;
    final c = order.indexOf(a.code).compareTo(order.indexOf(b.code));
    if (c != 0) return c;
    return a.path.compareTo(b.path);
  });
  return OperationsReport(out, operations, screens, twins);
}

/// How a business-object operation's authorization [text] disagrees with
/// its server operation's requirement ([kind], [names]: its entitlement
/// patterns, resource key, roles or handler), or null. A text is mostly prose
/// (`Platform administrator`), so only what it states mechanically is
/// compared: for an entitlement, resource-key or role requirement, the keys
/// it writes as code spans must include one the server operation requires —
/// the key itself, or one whose dotted sub-key or parent key it is
/// (a custom handler checks what it likes, so its keys are not compared); and
/// a text that says the operation is public (it starts with `public` or
/// `none`) belongs to a public requirement.
String? twinAuthorizationMismatch(
  String text, {
  String? kind,
  List<String> names = const [],
}) {
  final spans = [
    for (final m in RegExp(r'`([^`]+)`').allMatches(text))
      for (final k in m.group(1)!.split(','))
        if (k.trim().isNotEmpty) k.trim(),
  ];
  if (spans.isNotEmpty &&
      names.isNotEmpty &&
      const {'entitlement', 'resourceKey', 'role'}.contains(kind) &&
      !spans.any(
        (s) => names.any(
          (n) => s == n || s.startsWith('$n.') || n.startsWith('$s.'),
        ),
      )) {
    return 'requires ${names.join(', ')}, but the business-object '
        'operation names ${spans.join(', ')}';
  }
  if (kind == null || kind.isEmpty) return null;
  final saysPublic = RegExp(
    r'^\s*(none\b|public\b)',
    caseSensitive: false,
  ).hasMatch(text);
  if (saysPublic && kind != 'public') {
    return 'requires $kind, but the business-object operation states it is '
        'public';
  }
  return null;
}

/// What the server operation at [op] requires by name: its entitlement
/// patterns, resource key, roles or handler, by its requirement kind;
/// `public` for a public one. Nothing for a requirement no name states.
List<String> _authorizationNames(SpecDocument doc, String op) {
  final base = '$op/authorization';
  final kind = _read(doc, '$base/content', 'requirementKind') ?? '';
  List<String> split(String? v) => [
    for (final s in (v ?? '').split(','))
      if (s.trim().isNotEmpty) s.trim(),
  ];
  return switch (kind) {
    'entitlement' => split(_read(doc, '$base/AZREQ-ENTL', 'patterns')),
    'resourceKey' => split(_read(doc, '$base/AZREQ-RKEY', 'resourceKey')),
    'role' => split(_read(doc, '$base/AZREQ-ROLE', 'roles')),
    'custom' => split(_read(doc, '$base/AZREQ-CUST', 'handler')),
    _ => const [],
  };
}

/// A form field's value with inline marks rejected, trimmed; null when
/// unset or empty.
String? _read(SpecDocument doc, String path, String field) {
  final v = doc.formField(path, field);
  if (v == null) return null;
  final t = applyInlineMarksText(v, accept: false).trim();
  return t.isEmpty ? null : t;
}

/// Every text value below [item]: (path, field or null, text).
Iterable<(String, String?, String)> _texts(
  SpecDocument doc,
  String item,
) sync* {
  final prefix = '$item/';
  for (final p in doc.contentPaths.toList()..sort()) {
    if (p.startsWith(prefix)) yield (p, null, doc.content(p) ?? '');
  }
  for (final p in doc.formPaths.toList()..sort()) {
    if (!p.startsWith(prefix)) continue;
    for (final f in doc.formFieldNames(p)) {
      yield (p, f, doc.formField(p, f) ?? '');
    }
  }
}

class _Item {
  _Item(this.path, this.id, this.headline);
  final String path;
  final String id;
  final String headline;
}

/// The list items of [doc] by their class's section id, in document order.
Map<String, List<_Item>> _items(SpecReflection refl, SpecDocument doc) {
  final out = <String, List<_Item>>{};
  for (final listPath in doc.listPaths.toList()..sort()) {
    final res = refl.resolve(listPath);
    final items = doc.listItems(listPath);
    for (var i = 0; i < items.length; i++) {
      final sid = refl.resolve(items[i])?.targetClass?.sectionId;
      if (sid == null) continue;
      out
          .putIfAbsent(sid, () => [])
          .add(
            _Item(
              items[i],
              effectiveListItemSectionId(
                storedId: doc.itemSectionId(items[i]),
                pattern: res?.field?.sectionIdPattern,
                position: i + 1,
                fallbackStem: res?.field?.name ?? listPath.split('/').last,
              ),
              applyInlineMarksText(
                doc.headline(items[i]) ?? '',
                accept: false,
              ).trim(),
            ),
          );
    }
  }
  return out;
}
