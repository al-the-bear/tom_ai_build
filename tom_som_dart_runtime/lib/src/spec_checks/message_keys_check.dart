/// The message-key registry is complete and every key has its default text
/// (`tomspecs :spec-message-keys`, `process_checks.md`).
///
/// The registry (`MSGKE`) is read per document: no key twice, every key with
/// its default copy (the text of the document's default locale; other
/// locales' copies are no part of the specification), and the default
/// copy's placeholders the ones the key declares. Completeness is the set's:
/// every enum value (`DMEVA`) and error code (`ERCEN`) carries a copy key,
/// and every key a reference field names (`MSGKE.key`) or a text writes as a
/// code span is registered in some document of the set.
library;

import '../spec_document.dart';
import '../spec_model.dart';
import '../spec_reflection.dart';
import '../spec_review_annotations.dart' show applyInlineMarksText;
import '../spec_section_id.dart';
import '../spec_value_markdown.dart' show specProseCodeSpans;

/// The finding codes, in report order.
const messageKeyFindingCodes = [
  'messageKeyDuplicate',
  'defaultCopyMissing',
  'placeholderMismatch',
  'copyKeyMissing',
  'messageKeyUnregistered',
];

/// One finding of [checkMessageKeys].
class MessageKeyFinding {
  /// A [code] at [path] (form field [field]) of [document].
  const MessageKeyFinding({
    required this.code,
    required this.document,
    required this.path,
    required this.message,
    this.field,
  });

  /// One of [messageKeyFindingCodes].
  final String code;

  /// The document's name in the set.
  final String document;

  /// The document path.
  final String path;

  /// The form field; null when the finding is about the item.
  final String? field;

  /// What is wrong.
  final String message;

  @override
  String toString() =>
      '$code $document $path${field == null ? '' : ' "$field"'}: $message';

  /// The finding as JSON.
  Map<String, Object?> toJson() => {
    'code': code,
    'document': document,
    'path': path,
    if (field != null) 'field': field,
    'message': message,
  };
}

/// The result of [checkMessageKeys].
class MessageKeysReport {
  /// A report over [keys] registered keys and [references] places naming a
  /// key.
  const MessageKeysReport(this.findings, this.keys, this.references);

  /// The findings, by document, then rule, then path.
  final List<MessageKeyFinding> findings;

  /// The keys the registries hold.
  final int keys;

  /// The keys named by reference fields, copy keys and texts.
  final int references;

  /// The number per code, every code listed.
  Map<String, int> get counts => {
    for (final c in messageKeyFindingCodes)
      c: findings.where((f) => f.code == c).length,
  };
}

/// The placeholders of a message text: the names in `{name}` and in the
/// head of an ICU argument (`{count, plural, …}`), in order, once each.
List<String> messagePlaceholders(String text) {
  final out = <String>[];
  for (final m in RegExp(
    r'\{\s*([A-Za-z_][A-Za-z0-9_]*)\s*(?:,|\})',
  ).allMatches(text)) {
    if (!out.contains(m.group(1)!)) out.add(m.group(1)!);
  }
  return out;
}

/// Checks the message-key registries of [documents] (name → document).
MessageKeysReport checkMessageKeys(
  SpecModel model,
  Map<String, SpecDocument> documents,
) {
  final refl = SpecReflection(model);
  final out = <MessageKeyFinding>[];

  // The fields that name a key.
  final keyFields = <String, Set<String>>{};
  for (final c in model.classes.values) {
    for (final f in c.fields) {
      for (final ff in f.formFields) {
        if (ff.refersTo.contains('MSGKE.key')) {
          keyFields.putIfAbsent(ff.name, () => {}).add(c.sectionId ?? '');
        }
      }
    }
  }

  // Every registered key, the set's; and the two-segment prefixes keys use,
  // which make a code span a key (`uam.error.` of `uam.error.validation`).
  final items = {
    for (final e in documents.entries) e.key: _items(refl, e.value),
  };
  final registered = <String>{};
  for (final e in documents.entries) {
    for (final k in items[e.key]!['MSGKE'] ?? const <_Item>[]) {
      final key = _read(e.value, '${k.path}/content', 'key');
      if (key != null) registered.add(key);
    }
  }
  final prefixes = {
    for (final k in registered)
      if (k.split('.').length > 2) k.split('.').take(2).join('.'),
  };
  // Entitlements and resource keys share a key's shape and are no keys.
  final otherKeys = <String>{};
  for (final doc in documents.values) {
    for (final path in doc.formPaths) {
      for (final f in const ['entitlementName', 'resourceKey']) {
        final v = _read(doc, path, f);
        if (v != null) otherKeys.add(v);
      }
    }
  }

  var keyCount = 0, references = 0;
  for (final name in documents.keys.toList()..sort()) {
    final doc = documents[name]!;
    final its = items[name]!;
    void add(String code, String path, String message, {String? field}) =>
        out.add(
          MessageKeyFinding(
            code: code,
            document: name,
            path: path,
            field: field,
            message: message,
          ),
        );

    // 1–3. The registry: no key twice, its default copy, its placeholders.
    final first = <String, String>{};
    for (final k in its['MSGKE'] ?? const <_Item>[]) {
      keyCount++;
      final content = '${k.path}/content';
      final key = _read(doc, content, 'key');
      if (key == null) continue;
      final seen = first[key];
      if (seen != null) {
        add(
          'messageKeyDuplicate',
          content,
          'the key $key is registered by $seen too',
          field: 'key',
        );
        continue;
      }
      first[key] = k.path;
      final copy = _read(doc, content, 'defaultCopy');
      if (copy == null) {
        add(
          'defaultCopyMissing',
          content,
          'the key $key has no default copy (the text of the default locale)',
          field: 'defaultCopy',
        );
        continue;
      }
      final declared = [
        for (final p in (_read(doc, content, 'placeholders') ?? '').split(','))
          if (p.trim().isNotEmpty) p.trim(),
      ];
      final used = messagePlaceholders(copy);
      final undeclared = [
        for (final p in used)
          if (!declared.contains(p)) p,
      ];
      final unused = [
        for (final p in declared)
          if (!used.contains(p)) p,
      ];
      if (undeclared.isNotEmpty || unused.isNotEmpty) {
        add(
          'placeholderMismatch',
          content,
          'the default copy of $key '
              '${[if (undeclared.isNotEmpty) 'uses ${undeclared.join(', ')}, which the key does not declare', if (unused.isNotEmpty) 'leaves out ${unused.join(', ')}, which the key declares'].join(', and ')}',
          field: 'placeholders',
        );
      }
    }

    // 4. Every enum value and error code carries a copy key.
    for (final sid in const ['DMEVA', 'ERCEN']) {
      for (final v in its[sid] ?? const <_Item>[]) {
        if (_read(doc, '${v.path}/content', 'copyKey') != null) continue;
        final what = sid == 'DMEVA'
            ? 'the enum value ${_read(doc, '${v.path}/content', 'valueId') ?? v.id}'
            : 'the error code ${_read(doc, '${v.path}/content', 'code') ?? v.id}';
        add(
          'copyKeyMissing',
          '${v.path}/content',
          '$what carries no copy key',
          field: 'copyKey',
        );
      }
    }

    // 5. Every key a field or a text names is registered.
    for (final path in doc.formPaths.toList()..sort()) {
      for (final f in doc.formFieldNames(path).toList()..sort()) {
        final value = doc.formField(path, f) ?? '';
        final owner = refl
            .resolve(path.substring(0, path.lastIndexOf('/')))
            ?.targetClass
            ?.sectionId;
        if (keyFields[f]?.contains(owner) ?? false) {
          for (final k in value.split(',')) {
            final key = applyInlineMarksText(k, accept: false).trim();
            if (key.isEmpty) continue;
            references++;
            if (registered.contains(key)) continue;
            add(
              'messageKeyUnregistered',
              path,
              'the key $key is registered in no document of the set',
              field: f,
            );
          }
          continue;
        }
        _textKeys(value, prefixes, otherKeys, registered, (key) {
          add(
            'messageKeyUnregistered',
            path,
            'the text names the key $key, which no document of the set '
                'registers',
            field: f,
          );
        }, () => references++);
      }
    }
    for (final path in doc.contentPaths.toList()..sort()) {
      _textKeys(
        doc.content(path) ?? '',
        prefixes,
        otherKeys,
        registered,
        (key) => add(
          'messageKeyUnregistered',
          path,
          'the text names the key $key, which no document of the set '
              'registers',
        ),
        () => references++,
      );
    }
  }

  out.sort((a, b) {
    final d = a.document.compareTo(b.document);
    if (d != 0) return d;
    final c = messageKeyFindingCodes
        .indexOf(a.code)
        .compareTo(messageKeyFindingCodes.indexOf(b.code));
    if (c != 0) return c;
    final p = a.path.compareTo(b.path);
    if (p != 0) return p;
    return a.message.compareTo(b.message);
  });
  return MessageKeysReport(out, keyCount, references);
}

/// The keys [text] writes as code spans — a dotted name of lower-case
/// segments whose first two segments are a prefix registered keys use, and
/// no entitlement or resource key nor a name below one
/// (`uam.users.maintain.liftLockout`) — that are not registered, once each.
void _textKeys(
  String text,
  Set<String> prefixes,
  Set<String> otherKeys,
  Set<String> registered,
  void Function(String key) report,
  void Function() count,
) {
  if (!text.contains('`')) return;
  final seen = <String>{};
  for (final span in specProseCodeSpans(text)) {
    if (!_keyShape.hasMatch(span)) continue;
    final parts = span.split('.');
    if (!prefixes.contains(parts.take(2).join('.'))) continue;
    if (otherKeys.contains(span) ||
        otherKeys.any((k) => span.startsWith('$k.')) ||
        !seen.add(span)) {
      continue;
    }
    count();
    if (!registered.contains(span)) report(span);
  }
}

final _keyShape = RegExp(r'^[a-z][A-Za-z0-9_-]*(?:\.[A-Za-z0-9_-]+){2,}$');

/// A form field's value with inline marks rejected, trimmed; null when
/// unset or empty.
String? _read(SpecDocument doc, String path, String field) {
  final v = doc.formField(path, field);
  if (v == null) return null;
  final t = applyInlineMarksText(v, accept: false).trim();
  return t.isEmpty ? null : t;
}

class _Item {
  _Item(this.path, this.id);
  final String path;
  final String id;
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
            ),
          );
    }
  }
  return out;
}
