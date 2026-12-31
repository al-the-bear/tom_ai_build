/// The model definition as the generator reads it: the classes and enums of
/// `tom_aiom_definition` (or another definition package laid out the same
/// way), grouped into the four models by the folder they live in, with the
/// definition's findings and its content hash.
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:tom_om_generator_base/tom_om_generator_base.dart';

/// The models of the object models, in their output order.
const List<String> aiomModels = ['bkom', 'wsom', 'fom', 'pom'];

/// The rules of the object models' definition: the object-model vocabulary,
/// and each class's and enum's model, the folder under `lib/src/` its file
/// is in (`lib/src/pom/todo.dart` belongs to the POM).
class AiomModelRules extends ObjectModelRules {
  /// The rules.
  const AiomModelRules();

  /// The key of a class's model in [ModelClass.extras].
  static const modelKey = 'aiomModel';

  /// The definition's type for any JSON value (`lib/json_value.dart`): an
  /// opaque leaf, written as `{}` in the schemas, `Object` / `unknown` in
  /// the generated models.
  static const jsonValueType = 'JsonValue';

  @override
  bool isOpaqueType(String typeName) => stripNullable(typeName) == jsonValueType;

  @override
  Map<String, Object?> classExtras(ClassContext context) => {
    ...super.classExtras(context),
    modelKey: modelOfLibrary(context.element.library.uri),
  };
}

/// The model of the library at [uri]: the first folder under `src/` of a
/// `package:` URI, or null when the library is in no model folder.
String? modelOfLibrary(Uri uri) {
  final segments = uri.pathSegments;
  final src = segments.indexOf('src');
  if (src < 0 || src + 2 >= segments.length) return null;
  final model = segments[src + 1];
  return aiomModels.contains(model) ? model : null;
}

/// A problem of the definition that stops the generator.
class DefinitionFinding {
  /// Creates a finding.
  const DefinitionFinding(this.code, this.location, this.message);

  /// A short code, e.g. `unknownReference` or `noModel`.
  final String code;

  /// The class or `Class.field` it is about.
  final String location;

  /// What is wrong.
  final String message;

  @override
  String toString() => '$code ($location): $message';
}

/// One model of the definition: its root class and its concepts.
class AiomModel {
  /// Creates a model.
  AiomModel(this.name, this.formatMajor, this.classes, this.enums);

  /// `bkom`, `wsom`, `fom` or `pom`.
  final String name;

  /// The format major of the model's root (`@ObjectModel(formatMajor:)`).
  final int? formatMajor;

  /// The model's classes (its concepts and the records inside them), the
  /// root left out, in name order.
  final List<ModelClass> classes;

  /// The model's enums, in name order.
  final List<ModelEnum> enums;
}

/// The read definition.
class AiomDefinition {
  AiomDefinition._(this.classes, this.enums, this.models, this.findings, this.hash);

  /// Every class read, by name.
  final Map<String, ModelClass> classes;

  /// Every enum read, by name.
  final Map<String, ModelEnum> enums;

  /// The four models, in [aiomModels] order.
  final List<AiomModel> models;

  /// The definition's problems; the generator writes nothing while there
  /// are any.
  final List<DefinitionFinding> findings;

  /// The SHA-256 of the definition's sources (`lib/**.dart`, by relative
  /// path), the content hash every output carries.
  final String hash;

  /// The model a class or enum belongs to.
  String? modelOf(String typeName) {
    for (final m in models) {
      if (m.classes.any((c) => c.name == typeName) || m.enums.any((e) => e.name == typeName)) return m.name;
    }
    return null;
  }

  /// Reads the definition package at [packagePath] (its package config must
  /// exist: run `dart pub get` there first).
  static Future<AiomDefinition> read(String packagePath) async {
    final root = p.normalize(p.absolute(packagePath));
    final reader = ModelReader(createAnalysisDriver(root), const AiomModelRules());
    await reader.analyzePackage(p.join(root, 'lib'));
    final enumModels = await _enumModels(root, reader.enums.keys);
    return _build(reader.classes, reader.enums, enumModels, contentHash(root));
  }

  static AiomDefinition _build(
    Map<String, ModelClass> classes,
    Map<String, ModelEnum> enums,
    Map<String, String?> enumModels,
    String hash,
  ) {
    final findings = [
      for (final f in validateObjectModel(classes, enums)) DefinitionFinding(f.code, f.location, f.message),
    ];
    final models = <AiomModel>[];
    for (final name in aiomModels) {
      final own = classes.values.where((c) => c.extras[AiomModelRules.modelKey] == name).toList();
      final roots = own.where((c) => c.concept.model != null).toList();
      if (roots.length != 1) {
        findings.add(
          DefinitionFinding(
            'modelRoot',
            name,
            '${roots.length} classes carry @ObjectModel in lib/src/$name/; one is needed',
          ),
        );
      } else if (roots.single.concept.model != name) {
        findings.add(
          DefinitionFinding(
            'modelRoot',
            roots.single.name,
            '@ObjectModel names "${roots.single.concept.model}" in lib/src/$name/',
          ),
        );
      }
      models.add(
        AiomModel(
          name,
          roots.length == 1 ? roots.single.concept.formatMajor : null,
          own.where((c) => c.concept.model == null).toList()..sort((a, b) => a.name.compareTo(b.name)),
          [
            for (final e in enums.values)
              if (enumModels[e.name] == name) e,
          ]..sort((a, b) => a.name.compareTo(b.name)),
        ),
      );
    }
    for (final c in classes.values.where((c) => c.extras[AiomModelRules.modelKey] == null)) {
      findings.add(
        DefinitionFinding('noModel', c.name, 'the class is in no model folder (lib/src/<bkom|wsom|fom|pom>/)'),
      );
    }
    for (final e in enums.keys.where((e) => enumModels[e] == null)) {
      findings.add(DefinitionFinding('noModel', e, 'the enum is in no model folder (lib/src/<bkom|wsom|fom|pom>/)'));
    }
    return AiomDefinition._(classes, enums, models, findings, hash);
  }

  /// The model of each enum: the folder of the file declaring it (the reader
  /// keeps no location for enums, so the sources are searched).
  static Future<Map<String, String?>> _enumModels(String root, Iterable<String> names) async {
    final out = <String, String?>{for (final n in names) n: null};
    for (final f in _sources(root)) {
      final rel = p.split(p.relative(f.path, from: p.join(root, 'lib')));
      final model = rel.length >= 3 && rel.first == 'src' && aiomModels.contains(rel[1]) ? rel[1] : null;
      final text = f.readAsStringSync();
      for (final n in names) {
        if (RegExp('(^|\\n)\\s*enum\\s+${RegExp.escape(n)}\\b').hasMatch(text)) out[n] = model;
      }
    }
    return out;
  }

  /// Builds a definition from read classes and enums (for tests).
  static AiomDefinition fromParts(
    Map<String, ModelClass> classes,
    Map<String, ModelEnum> enums,
    Map<String, String?> enumModels, {
    String hash = '',
  }) => _build(classes, enums, enumModels, hash);
}

List<File> _sources(String root) {
  final lib = Directory(p.join(root, 'lib'));
  if (!lib.existsSync()) return const [];
  return lib.listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')).toList()
    ..sort((a, b) => a.path.compareTo(b.path));
}

/// The SHA-256 of the definition package at [root]: every `lib/**.dart`,
/// by its relative path (with `/`), path and content each followed by a
/// newline. Independent of the folder the package is in.
String contentHash(String root) {
  final buffer = StringBuffer();
  for (final f in _sources(root)) {
    buffer
      ..write(p.posix.joinAll(p.split(p.relative(f.path, from: root))))
      ..write('\n')
      ..write(f.readAsStringSync().replaceAll('\r\n', '\n'))
      ..write('\n');
  }
  return sha256.convert(utf8.encode(buffer.toString())).toString();
}

/// The classes and enums that get [target]'s output: the stored concepts
/// targeting it, the record classes targeting it that no class uses, and
/// every class and enum their fields reach.
Set<String> typesFor(AiomDefinition definition, LanguageTarget target) {
  final out = <String>{};
  void visit(String name) {
    final bare = stripNullable(name);
    if (!out.add(bare)) return;
    final cls = definition.classes[bare];
    if (cls == null) return;
    for (final f in cls.fields) {
      for (final t in fieldTypeNames(f)) {
        if (definition.classes.containsKey(t) || definition.enums.containsKey(t)) visit(t);
      }
    }
  }

  // A record inside a concept that leaves the target out (the todo record
  // for Dart, BP-16) is reached from nothing here.
  for (final m in definition.models) {
    for (final c in m.classes) {
      if (!c.concept.targets.contains(target)) continue;
      final used = definition.classes.values.any((u) => u.fields.any((f) => fieldTypeNames(f).contains(c.name)));
      if (c.concept.storage != null || !used) visit(c.name);
    }
  }
  return out;
}

/// The type names a field's values have, bare: the declared type, a list's
/// element or a map's value, and the classes and enums its alternatives
/// (`@OneOf`, `@AnyOf`, a list alternative's element) and its conditional
/// choice (`@When` with `thenIs` / `elseIs`) name.
Set<String> fieldTypeNames(ModelField f) {
  final out = <String>{
    stripNullable(
      (f.isList
              ? (f.listElementIsList ? f.innerElementTypeName : f.listElementTypeName)
              : f.isMap
              ? f.mapValueTypeName
              : f.typeName) ??
          '',
    ),
  };
  void shape(ShapeSpec s) {
    if (s.target != null) out.add(s.target!);
    if (s.element != null) shape(s.element!);
  }

  f.spec.alternatives?.shapes.forEach(shape);
  if (f.spec.when case final w?) {
    out.addAll([w.thenIs, w.elseIs].whereType<String>());
  }
  return out;
}

/// For a list of lists (`List<List<T>>`), the shape of one element: a list of `T` without bounds (the inner counts,
/// `@Field(itemMinItems:, itemMaxItems:)`, are validation issues, as a list's own counts are); null for any other
/// field. Both emitters type, read and write the element through it. `T` is a string, a number, a boolean, or a class
/// or enum of the definition.
ShapeSpec? listOfListsElement(ModelField f) {
  if (!f.listElementIsList) return null;
  final inner = stripNullable(f.innerElementTypeName ?? '');
  final element = switch (inner) {
    'String' => const ShapeSpec(ShapeKind.string),
    'int' => const ShapeSpec(ShapeKind.integer),
    'double' || 'num' => const ShapeSpec(ShapeKind.number),
    'bool' => const ShapeSpec(ShapeKind.boolean),
    'DateTime' || 'Object' || '' => throw UnsupportedError('${f.name}: a list of lists of $inner is not supported'),
    _ => ShapeSpec.type(inner),
  };
  return ShapeSpec(ShapeKind.list, element: element);
}
