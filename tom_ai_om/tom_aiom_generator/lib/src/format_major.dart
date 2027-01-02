/// The format major of a model and the compatibility within one (decision DP-part-definition-4): a model's root names
/// its major (`@ObjectModel(formatMajor:)`); within a major a file written by an older generation must still read, so
/// only additions are allowed — a new class, a new optional field, a new enum value, a loosened bound — and a field
/// no longer used stays declared (still readable). Anything else is a breaking change and needs the next major.
///
/// The generator keeps each model's shape — what decides whether a file reads — as an output,
/// `schemas/format/<model>.shape.json`. Before it writes, the definition's shape is compared with the committed one:
/// a breaking change under the same major is a problem and nothing is written. A raised major starts a new shape
/// (the README's procedure for a new major); a lowered one is a problem.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tom_om_generator_base/tom_om_generator_base.dart';

import 'definition.dart';

/// The folder of the shapes, under `schemas/`.
const String formatShapeFolder = 'format';

/// A shape's path under `schemas/`.
String formatShapePath(String model) => '$formatShapeFolder/$model.shape.json';

/// The class annotations the shape takes from the concept spec ([ConceptSpec.open], [ConceptSpec.mapRoot]) or that
/// do not decide whether a file reads (storage, write mode, schema identity, targets).
const Set<String> _nonRuleClassAnnotations = {
  'ObjectModel',
  'StoredIn',
  'WriteDiscipline',
  'SchemaIdentity',
  'Targets',
  'Open',
  'MapRoot',
};

/// The field annotations the shape takes from the field spec (`@Field`) or that do not decide whether a file reads
/// (a reference target).
const Set<String> _nonRuleFieldAnnotations = {'Field', 'RefersTo'};

/// The lower bounds of a field: raising one, or adding one, breaks.
const List<String> _lowerBounds = [
  'minimum',
  'minLength',
  'minItems',
  'itemMinimum',
  'itemMinLength',
  'itemMinItems',
  'minProperties',
];

/// The upper bounds of a field: lowering one, or adding one, breaks.
const List<String> _upperBounds = ['maximum', 'maxLength', 'maxItems', 'itemMaximum', 'itemMaxLength', 'itemMaxItems'];

/// The constraints of a field that break when added or changed (dropping one loosens).
const List<String> _exactConstraints = ['jsonType', 'pattern', 'keyPattern', 'patternKeys', 'const', 'notConst'];

/// The shape of [model]: its format major, per class (the root left out) whether it is open or a map root, its
/// rules and its fields by JSON key, and its enums' values. Written as canonical JSON (keys sorted).
Map<String, Object?> modelShape(AiomModel model) => {
  'model': model.name,
  'formatMajor': model.formatMajor,
  'classes': {for (final c in model.classes) c.name: _classShape(c)},
  'enums': {for (final e in model.enums) e.name: e.values},
};

Map<String, Object?> _classShape(ModelClass c) => {
  'open': c.concept.open,
  'mapRoot': c.concept.mapRoot,
  'rules': _rules(c.annotations, _nonRuleClassAnnotations),
  'fields': {for (final f in c.fields) f.spec.key: _fieldShape(f)},
};

Map<String, Object?> _fieldShape(ModelField f) {
  final s = f.spec;
  final values = s.values ?? (s.integerValues?.map((v) => '$v').toList()) ?? (f.isEnum ? f.enumValues : null);
  return {
    'type': stripNullable(f.typeName),
    'required': s.required,
    'nullable': s.nullable,
    'unique': s.unique,
    'values': ?values,
    'jsonType': ?s.type,
    'pattern': ?s.pattern,
    'keyPattern': ?s.keyPattern,
    'patternKeys': ?s.patternKeys,
    if (s.constValue != null) 'const': _canonical(s.constValue),
    if (s.notConst != null) 'notConst': _canonical(s.notConst),
    'minimum': ?s.minimum,
    'maximum': ?s.maximum,
    'minLength': ?s.minLength,
    'maxLength': ?s.maxLength,
    'minItems': ?s.minItems,
    'maxItems': ?s.maxItems,
    'itemMinimum': ?s.itemMinimum,
    'itemMaximum': ?s.itemMaximum,
    'itemMinLength': ?s.itemMinLength,
    'itemMaxLength': ?s.itemMaxLength,
    'itemMinItems': ?s.itemMinItems,
    'itemMaxItems': ?s.itemMaxItems,
    'minProperties': ?s.minProperties,
    'rules': _rules(f.annotations, _nonRuleFieldAnnotations),
  };
}

/// The rule annotations among [annotations], each as `@Name(<canonical arguments>)`, sorted.
List<String> _rules(List<AnnotationData> annotations, Set<String> skip) => [
  for (final a in annotations)
    if (!skip.contains(a.name)) '@${a.name}(${_canonical(a.arguments)})',
]..sort();

/// [value] as JSON with map keys sorted; a value JSON cannot hold is written as its string.
String _canonical(Object? value) => jsonEncode(_sorted(value), toEncodable: (v) => '$v');

Object? _sorted(Object? v) => switch (v) {
  final Map<Object?, Object?> m => {for (final k in (m.keys.map((k) => '$k').toList()..sort())) k: _sorted(m[k])},
  final List<Object?> l => [for (final e in l) _sorted(e)],
  _ => v,
};

/// The shape files of [definition], by path under `schemas/`.
Map<String, String> emitFormatShapes(AiomDefinition definition) => {
  for (final m in definition.models) formatShapePath(m.name): encodeShape(modelShape(m)),
};

/// [shape] as the shape file's text.
String encodeShape(Map<String, Object?> shape) => '${const JsonEncoder.withIndent('  ').convert(_sorted(shape))}\n';

/// A change of a model's shape that an older file of the same major would not read through.
class BreakingChange {
  /// Creates a breaking change.
  const BreakingChange(this.location, this.message, {this.acceptable = false});

  /// `<model>`, `<model> <Class>` or `<model> <Class>.<key>`.
  final String location;

  /// What changed.
  final String message;

  /// Whether an author may accept it as compatible (`aiomgen generate --accept-compatible`): a changed pattern,
  /// constant or rule, which the check cannot tell from an equivalent or widened one and the author can. Everything
  /// the check judges exactly (a removal, a type, a bound, required, a lowered major) is not.
  final bool acceptable;

  @override
  String toString() => '$location: $message';
}

/// The breaking changes from the committed shape [before] to [after] of one model (shapes as [modelShape] writes
/// them). Empty when [before]'s major is lower (a new major starts a new shape); a lowered major is itself one.
List<BreakingChange> breakingChanges(Map<String, Object?> before, Map<String, Object?> after) {
  final model = '${after['model']}';
  final was = before['formatMajor'] as int?;
  final now = after['formatMajor'] as int?;
  if (was != null && now != null && now > was) return const [];
  if (was != null && (now == null || now < was)) {
    return [BreakingChange(model, 'the format major went from $was to $now; a major is never lowered')];
  }
  final out = <BreakingChange>[];
  final oldClasses = _map(before['classes']);
  final newClasses = _map(after['classes']);
  for (final name in oldClasses.keys) {
    final next = newClasses[name];
    if (next == null) {
      out.add(BreakingChange('$model $name', 'the class was removed'));
    } else {
      _compareClass('$model $name', _map(oldClasses[name]), _map(next), out);
    }
  }
  final oldEnums = _map(before['enums']);
  final newEnums = _map(after['enums']);
  for (final name in oldEnums.keys) {
    final next = newEnums[name];
    if (next == null) {
      out.add(BreakingChange('$model $name', 'the enum was removed'));
    } else {
      final lost = _strings(oldEnums[name]).where((v) => !_strings(next).contains(v)).toList();
      if (lost.isNotEmpty) out.add(BreakingChange('$model $name', 'enum values removed: ${lost.join(', ')}'));
    }
  }
  return out;
}

void _compareClass(String at, Map<String, Object?> was, Map<String, Object?> now, List<BreakingChange> out) {
  if (was['open'] == true && now['open'] != true) out.add(BreakingChange(at, 'the class is closed now (was @Open)'));
  if (was['mapRoot'] != now['mapRoot']) out.add(BreakingChange(at, 'mapRoot changed'));
  _newRules(at, was['rules'], now['rules'], out);
  final oldFields = _map(was['fields']);
  final newFields = _map(now['fields']);
  for (final key in oldFields.keys) {
    final next = newFields[key];
    if (next == null) {
      out.add(BreakingChange('$at.$key', 'the field was removed (keep it declared: an unused field stays readable)'));
    } else {
      _compareField('$at.$key', _map(oldFields[key]), _map(next), out);
    }
  }
  for (final key in newFields.keys.where((k) => !oldFields.containsKey(k))) {
    if (_map(newFields[key])['required'] == true) {
      out.add(BreakingChange('$at.$key', 'a new field is required (an older file does not have it)'));
    }
  }
}

void _compareField(String at, Map<String, Object?> was, Map<String, Object?> now, List<BreakingChange> out) {
  if (was['type'] != now['type']) out.add(BreakingChange(at, 'the type changed from ${was['type']} to ${now['type']}'));
  if (was['required'] != true && now['required'] == true) out.add(BreakingChange(at, 'the field is required now'));
  if (was['nullable'] == true && now['nullable'] != true) out.add(BreakingChange(at, 'null is refused now'));
  if (was['unique'] != true && now['unique'] == true) out.add(BreakingChange(at, 'the items must be unique now'));
  final oldValues = was['values'];
  final newValues = now['values'];
  if (newValues != null) {
    if (oldValues == null) {
      out.add(BreakingChange(at, 'the field is limited to values now: ${_strings(newValues).join(', ')}'));
    } else {
      final lost = _strings(oldValues).where((v) => !_strings(newValues).contains(v)).toList();
      if (lost.isNotEmpty) out.add(BreakingChange(at, 'values removed: ${lost.join(', ')}'));
    }
  }
  for (final k in _exactConstraints) {
    if (now[k] != null && now[k] != was[k]) {
      out.add(BreakingChange(at, '$k ${was[k] == null ? 'added' : 'changed'}: `${now[k]}`', acceptable: true));
    }
  }
  for (final k in _lowerBounds) {
    final a = was[k] as num?;
    final b = now[k] as num?;
    if (b != null && (a == null || b > a)) out.add(BreakingChange(at, '$k ${a == null ? 'added' : 'raised'}: $b'));
  }
  for (final k in _upperBounds) {
    final a = was[k] as num?;
    final b = now[k] as num?;
    if (b != null && (a == null || b < a)) out.add(BreakingChange(at, '$k ${a == null ? 'added' : 'lowered'}: $b'));
  }
  _newRules(at, was['rules'], now['rules'], out);
}

/// A rule that was not there (added, or changed: the old one no longer is) may refuse an older file.
void _newRules(String at, Object? was, Object? now, List<BreakingChange> out) {
  final old = _strings(was).toSet();
  for (final r in _strings(now).where((r) => !old.contains(r))) {
    out.add(BreakingChange(at, 'a rule was added or changed: `$r`', acceptable: true));
  }
}

Map<String, Object?> _map(Object? v) => v is Map ? v.cast<String, Object?>() : const {};

List<String> _strings(Object? v) => v is List ? [for (final e in v) '$e'] : const [];

/// The raise of the format major (one for every model, the definition's rule `formatMajorTwice`) against the
/// committed shapes under [schemasDir]: a note naming the models, the frozen package the released major needs and the
/// migrator's steps (the README's procedure for a new major); empty when no major was raised.
List<String> raisedMajors(AiomDefinition definition, String schemasDir) {
  final raised = <String, List<String>>{};
  for (final m in definition.models) {
    final was = _committedMajor(schemasDir, m.name);
    if (was != null && m.formatMajor != null && m.formatMajor! > was) {
      (raised['$was → ${m.formatMajor}'] ??= []).add(m.name);
    }
  }
  return [
    for (final MapEntry(key: change, value: models) in raised.entries)
      'format major $change (${models.join(', ')}): freeze the released major as '
          'tom_aiom_dart_v${change.split(' ').first} and give the migrator its steps (tom_ai_migrator/README.md)',
  ];
}

int? _committedMajor(String schemasDir, String model) {
  final file = File(p.join(schemasDir, formatShapePath(model)));
  if (!file.existsSync()) return null;
  return ((jsonDecode(file.readAsStringSync()) as Map)['formatMajor'] as num?)?.toInt();
}

/// The breaking changes of [definition] against the shapes committed under [schemasDir] (`tom_ai_om/schemas`): each
/// as a line of `problems`, or, with [acceptCompatible], of `accepted` when the author may accept it (the README's
/// `--accept-compatible`); a model without a committed shape has none (its first shape is written).
({List<String> problems, List<String> accepted}) formatMajorProblems(
  AiomDefinition definition,
  String schemasDir, {
  bool acceptCompatible = false,
}) {
  final problems = <String>[];
  final accepted = <String>[];
  for (final m in definition.models) {
    final file = File(p.join(schemasDir, formatShapePath(m.name)));
    if (!file.existsSync()) continue;
    final before = (jsonDecode(file.readAsStringSync()) as Map).cast<String, Object?>();
    for (final c in breakingChanges(before, modelShape(m))) {
      if (acceptCompatible && c.acceptable) {
        accepted.add('format major ${m.formatMajor}: accepted as compatible: $c');
      } else {
        problems.add(
          'format major ${m.formatMajor}: $c — a breaking change needs the next major '
          "(@ObjectModel('${m.name}', formatMajor: ${(m.formatMajor ?? 0) + 1}); the README's procedure)"
          '${c.acceptable ? ', or --accept-compatible when it reads every file the old shape read' : ''}',
        );
      }
    }
  }
  return (problems: problems, accepted: accepted);
}
