/// The data model agrees with itself (`tomspecs :spec-data-model`,
/// `process_checks.md`): an entity's keys and the relationships' foreign keys
/// name its attributes, an enumeration attribute names its enum, a business
/// object's key states are its entity's states, and — as leads — the
/// relationship summaries and the uuid attributes agree with the
/// relationships.
///
/// Read per document of the set: its entities (`DAENT`) with their attributes
/// (`DAATT`) and keys (`KEATT`), its relationships (`ENRLE`), its domain enums
/// (`DMENE`) and its business objects (`BJOEN`).
library;

import '../spec_document.dart';
import '../spec_model.dart';
import '../spec_reflection.dart';
import '../spec_review_annotations.dart' show applyInlineMarksText;
import '../spec_section_id.dart';

/// The finding codes, in report order.
const dataModelFindingCodes = [
  'keyColumnUnknown',
  'foreignKeyAttributeMisplaced',
  'enumerationWithoutEnum',
  'keyStateUnknown',
];

/// The warning codes, in report order.
const dataModelWarningCodes = [
  'relationshipSummaryMismatch',
  'uuidNotForeignKey',
];

/// The attribute every entity holds without declaring it: its primary key.
const implicitIdAttribute = 'id';

/// One finding or warning of [checkDataModel].
class DataModelFinding {
  /// A [code] at [path] (form field [field]) of [document].
  const DataModelFinding({
    required this.code,
    required this.document,
    required this.path,
    required this.message,
    this.field,
  });

  /// One of [dataModelFindingCodes] or [dataModelWarningCodes].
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
  bool get isWarning => dataModelWarningCodes.contains(code);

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

/// The result of [checkDataModel].
class DataModelReport {
  /// A report over [entities] entities, [relationships] relationships and
  /// [businessObjects] business objects.
  const DataModelReport(
    this.findings,
    this.entities,
    this.relationships,
    this.businessObjects,
  );

  /// The findings and warnings, by document, then rule, then path.
  final List<DataModelFinding> findings;

  /// The entities read.
  final int entities;

  /// The relationships read.
  final int relationships;

  /// The business objects read.
  final int businessObjects;

  /// The findings, warnings left out.
  List<DataModelFinding> get errors => [
    for (final f in findings)
      if (!f.isWarning) f,
  ];

  /// The warnings.
  List<DataModelFinding> get warnings => [
    for (final f in findings)
      if (f.isWarning) f,
  ];

  /// The number per code, every code listed.
  Map<String, int> get counts => {
    for (final c in [...dataModelFindingCodes, ...dataModelWarningCodes])
      c: findings.where((f) => f.code == c).length,
  };
}

class _Entity {
  _Entity(this.item, this.name);
  final _Item item;
  final String name;

  /// Attribute item → its names (headline, column name).
  final attributes = <_Item, Set<String>>{};

  bool hasAttribute(String name) =>
      name == implicitIdAttribute ||
      attributes.values.any((n) => n.contains(name));

  /// The attribute named [ref]: by its id, headline or column name.
  _Item? attribute(String ref) {
    for (final e in attributes.entries) {
      if (e.key.id == ref || e.value.contains(ref)) return e.key;
    }
    return null;
  }
}

/// Checks the data model of [documents] (name → document).
DataModelReport checkDataModel(
  SpecModel model,
  Map<String, SpecDocument> documents,
) {
  final refl = SpecReflection(model);
  final out = <DataModelFinding>[];
  var entityCount = 0, relationshipCount = 0, objectCount = 0;

  for (final name in documents.keys.toList()..sort()) {
    final doc = documents[name]!;
    final its = _items(refl, doc);
    void add(String code, String path, String message, {String? field}) =>
        out.add(
          DataModelFinding(
            code: code,
            document: name,
            path: path,
            field: field,
            message: message,
          ),
        );

    // The entities, with their attributes.
    final entities = <_Entity>[];
    for (final e in its['DAENT'] ?? const <_Item>[]) {
      entityCount++;
      final entityName =
          _read(doc, '${e.path}/DAENT-IDEN', 'entityName') ?? e.headline;
      final entity = _Entity(e, entityName);
      for (final a in its['DAATT'] ?? const <_Item>[]) {
        if (_owner(a, its['DAENT']!) != e) continue;
        entity.attributes[a] = {
          if (a.headline.isNotEmpty) a.headline,
          ?_read(doc, '${a.path}/DAATT-IDEN', 'columnName'),
        };
      }
      entities.add(entity);
    }
    _Entity? byName(String n) {
      for (final e in entities) {
        if (e.name == n) return e;
      }
      return null;
    }

    _Entity? byRef(String? ref) {
      if (ref == null) return null;
      for (final e in entities) {
        if (e.item.id == ref || e.name == ref || e.item.headline == ref) {
          return e;
        }
      }
      return null;
    }

    final enums = <String, Set<String>>{};
    for (final en in its['DMENE'] ?? const <_Item>[]) {
      final enumName = _read(doc, '${en.path}/content', 'enumName');
      if (enumName == null) continue;
      enums[enumName] = {
        for (final v in its['DMEVA'] ?? const <_Item>[])
          if (_owner(v, its['DMENE']!) == en)
            ?_read(doc, '${v.path}/content', 'valueId'),
      };
    }

    // 1. A key's columns are attributes of its entity.
    for (final entity in entities) {
      for (final k in its['KEATT'] ?? const <_Item>[]) {
        if (_owner(k, its['DAENT']!) != entity.item) continue;
        final columns = _read(doc, '${k.path}/content', 'keyColumns');
        for (final c in _list(columns)) {
          if (entity.hasAttribute(c)) continue;
          add(
            'keyColumnUnknown',
            '${k.path}/content',
            'the key column $c is no attribute of ${entity.name}',
            field: 'keyColumns',
          );
        }
      }
    }

    // 2. A relationship's foreign-key attribute is one of the entity on the
    // side its foreign-key location names.
    final foreignKeys = <_Item>{};
    final linked = <_Entity, Set<_Entity>>{};
    for (final r in its['ENRLE'] ?? const <_Item>[]) {
      relationshipCount++;
      final participants = [
        for (final p in its['PARTI'] ?? const <_Item>[])
          if (p.path.startsWith('${r.path}/')) p,
      ];
      final source =
          byRef(_read(doc, '${r.path}/ENRLE-SOUR-REF', 'ref')) ??
          (participants.isEmpty
              ? null
              : byName(
                  _read(
                        doc,
                        '${participants.first.path}/content',
                        'sourceEntityName',
                      ) ??
                      '',
                ));
      final target =
          byRef(_read(doc, '${r.path}/ENRLE-TARG-REF', 'ref')) ??
          (participants.isEmpty
              ? null
              : byName(
                  _read(
                        doc,
                        '${participants.first.path}/content',
                        'targetEntityName',
                      ) ??
                      '',
                ));
      if (source != null && target != null) {
        linked.putIfAbsent(source, () => {}).add(target);
        linked.putIfAbsent(target, () => {}).add(source);
      }
      final navigation = '${r.path}/ENRLE-NAVI';
      final location = _read(doc, navigation, 'foreignKeyLocation');
      final attribute = _read(doc, navigation, 'foreignKeyAttribute');
      if (attribute == null) continue;
      // The attribute is an attribute of the set's entities: remember it,
      // wherever it lies, for the uuid lead.
      for (final e in entities) {
        final a = e.attribute(attribute);
        if (a != null) foreignKeys.add(a);
      }
      final side = switch (location) {
        'source' => source,
        'target' => target,
        _ => null,
      };
      if (side == null || side.attribute(attribute) != null) continue;
      add(
        'foreignKeyAttributeMisplaced',
        navigation,
        'the foreign-key attribute $attribute is no attribute of '
            '${side.name}, the $location of the relationship',
        field: 'foreignKeyAttribute',
      );
    }

    // 3. An enumeration attribute names its domain enum.
    for (final entity in entities) {
      for (final a in entity.attributes.keys) {
        if (_read(doc, '${a.path}/DAATT-DATA', 'dataType') != 'enumeration') {
          continue;
        }
        if (_read(doc, '${a.path}/DAATT-DTEN', 'domainEnum') != null) {
          continue;
        }
        add(
          'enumerationWithoutEnum',
          '${a.path}/DAATT-DTEN',
          'the enumeration attribute ${entity.name}.${a.headline} names no '
              'domain enum',
          field: 'domainEnum',
        );
      }
    }

    // 4. A business object's key states are values of its entity's state
    // enum: the entity of the object's name, its enumeration attribute
    // `state` (else `status`), that attribute's domain enum.
    for (final bo in its['BJOEN'] ?? const <_Item>[]) {
      objectCount++;
      final states = _list(_read(doc, '${bo.path}/BJOEN-LIFE', 'keyStates'));
      if (states.isEmpty) continue;
      final entity = byName(bo.headline);
      if (entity == null) continue;
      String? stateEnum;
      for (final attrName in const ['state', 'status']) {
        final a = entity.attribute(attrName);
        if (a == null) continue;
        stateEnum = _read(doc, '${a.path}/DAATT-DTEN', 'domainEnum');
        if (stateEnum != null) break;
      }
      final values = stateEnum == null ? null : enums[stateEnum];
      if (values == null) continue;
      for (final s in states) {
        if (values.contains(s)) continue;
        add(
          'keyStateUnknown',
          '${bo.path}/BJOEN-LIFE',
          'the key state $s is no value of $stateEnum, the state enum of '
              '${entity.name}',
          field: 'keyStates',
        );
      }
    }

    // Warning: the relationship summary names an entity exactly when a
    // relationship links them.
    for (final entity in entities) {
      final summary = '${entity.item.path}/DAENT-RELA';
      final named = <_Entity>{};
      var any = false;
      for (final f in const [
        'parentEntities',
        'childEntities',
        'referencedEntities',
      ]) {
        final v = _read(doc, summary, f);
        if (v == null) continue;
        any = true;
        // A summary is prose (`Region (the tenant's region, FR-97)`): an
        // entity is named where its name stands as a whole word.
        for (final e in entities) {
          if (e != entity && _namesWord(v, e.name)) named.add(e);
        }
      }
      if (!any) continue;
      final related = {...?linked[entity]}..remove(entity);
      for (final e in named.difference(related)) {
        add(
          'relationshipSummaryMismatch',
          summary,
          'the relationship summary of ${entity.name} names ${e.name}, but '
              'no relationship links them',
        );
      }
      for (final e in related.difference(named)) {
        add(
          'relationshipSummaryMismatch',
          summary,
          'a relationship links ${entity.name} and ${e.name}, but the '
              'relationship summary does not name ${e.name}',
        );
      }
    }

    // Warning: a uuid attribute other than the entity's own key — `id`, or a
    // column one of its keys names — is a relationship's foreign key.
    for (final entity in entities) {
      final keyColumns = {
        for (final k in its['KEATT'] ?? const <_Item>[])
          if (_owner(k, its['DAENT']!) == entity.item)
            ..._list(_read(doc, '${k.path}/content', 'keyColumns')),
      };
      for (final e in entity.attributes.entries) {
        if (_read(doc, '${e.key.path}/DAATT-DATA', 'dataType') != 'uuid' ||
            e.value.contains(implicitIdAttribute) ||
            e.value.any(keyColumns.contains) ||
            foreignKeys.contains(e.key)) {
          continue;
        }
        add(
          'uuidNotForeignKey',
          '${e.key.path}/DAATT-DATA',
          'the uuid attribute ${entity.name}.${e.key.headline} is the '
              'foreign key of no relationship',
          field: 'dataType',
        );
      }
    }
  }

  final order = [...dataModelFindingCodes, ...dataModelWarningCodes];
  out.sort((a, b) {
    final d = a.document.compareTo(b.document);
    if (d != 0) return d;
    final c = order.indexOf(a.code).compareTo(order.indexOf(b.code));
    if (c != 0) return c;
    final p = a.path.compareTo(b.path);
    if (p != 0) return p;
    return a.message.compareTo(b.message);
  });
  return DataModelReport(out, entityCount, relationshipCount, objectCount);
}

/// Whether [text] holds [word] as a whole word (letters, digits and `_`
/// neither before nor after it).
bool _namesWord(String text, String word) => RegExp(
  '(?<![A-Za-z0-9_])${RegExp.escape(word)}(?![A-Za-z0-9_])',
).hasMatch(text);

/// The comma-separated parts of [v], trimmed, the empty ones left out.
List<String> _list(String? v) => [
  for (final s in (v ?? '').split(','))
    if (s.trim().isNotEmpty) s.trim(),
];

/// A form field's value with inline marks rejected, trimmed; null when
/// unset or empty.
String? _read(SpecDocument doc, String path, String field) {
  final v = doc.formField(path, field);
  if (v == null) return null;
  final t = applyInlineMarksText(v, accept: false).trim();
  return t.isEmpty ? null : t;
}

/// The nearest of [owners] above [item], walking up its path.
_Item? _owner(_Item item, List<_Item> owners) {
  final byPath = _ownerIndex[owners] ??= {for (final o in owners) o.path: o};
  var p = item.path;
  while (true) {
    final slash = p.lastIndexOf('/');
    if (slash < 0) return null;
    p = p.substring(0, slash);
    final hit = byPath[p];
    if (hit != null) return hit;
  }
}

/// The owners by path, per owner list (identity: one list per kind and
/// document).
final _ownerIndex = Expando<Map<String, _Item>>();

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
