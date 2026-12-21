import 'model_content_hash.dart';
import 'model_reader.dart';
import 'spec_model_meta_validator.dart';

/// Serializes the resolved [ModelClass] graph into a JSON-ready map that a
/// UI (e.g. the tom_specs_editor Flutter app) can expand lazily into a tree.
///
/// The output is a *class graph*, not a fully-expanded tree: each class is
/// emitted once with its fields, and the consumer walks `elementType` / `type`
/// references on demand (with its own cycle detection). This keeps the export
/// finite even though the model is recursive.
///
/// Section types (`TextSection`, diagram/code sections) live outside the model
/// package, so they are never resolvable as classes. Everything a renderer
/// needs for a section field (its `contentType`) is carried on the field of
/// kind `section`, mirroring how the outliner renders them inline.
class ModelJsonExporter {
  /// The resolved model classes to export, keyed by type name.
  ///
  /// Section types (`TextSection`, the diagram and code sections) live outside
  /// the model package and are deliberately absent — a field of kind `section`
  /// carries everything a renderer needs, so a lookup here for one is expected
  /// to miss.
  final Map<String, ModelClass> classes;

  /// The S2 model-version counter (counts up as the object model changes). The
  /// build (SOM §17) feeds this from the `tom_specs_model` version stamp so the
  /// bundled `spec_model.json` records exactly which model version it was
  /// generated against (B2). `0` marks an unstamped export (e.g. a manual run).
  final int modelVersion;

  /// A human-readable build label for the same stamp (e.g.
  /// `TomSpecsModelVersionInfo.versionMedium`). Null when unstamped.
  final String? modelVersionLabel;

  /// Builds an exporter over a resolved model.
  ///
  /// The two stamp arguments default to the unstamped values, so a manual run
  /// needs one argument. A build passes both — an export carrying a version
  /// but no label, or the reverse, would describe a model build that cannot be
  /// identified.
  ModelJsonExporter(
    this.classes, {
    this.modelVersion = 0,
    this.modelVersionLabel,
  });

  /// Builds the full JSON-ready map.
  Map<String, Object?> export() {
    final roots = <Map<String, Object?>>[];
    final classMap = <String, Object?>{};

    final sortedNames = classes.keys.toList()..sort();
    for (final name in sortedNames) {
      final cls = classes[name]!;
      classMap[name] = _exportClass(cls);

      final doc = cls.getAnnotation('Document');
      if (doc != null) {
        roots.add({
          'type': name,
          'title': (doc.arguments['name'] as String?) ?? _splitPascal(name),
          if (_sectionId(cls) != null) 'sectionId': _sectionId(cls),
          if ((doc.arguments['description'] as String?)?.isNotEmpty ?? false)
            'description': doc.arguments['description'],
          if (cls.docComment.isNotEmpty) 'doc': cls.docComment,
        });
      }
    }

    // Roots sort by their document number — the `Dxx` prefix parsed from the
    // root class name (D00SolutionBlueprint → 0, …, D12TransitionRolloutPlan →
    // 12) — so generated outlines and the editor navigator list documents in
    // D00→D12 order automatically. `Dxx` lives on the class name only, never on
    // a `@SectionId`. Roots without a `Dxx` prefix sort after the numbered ones,
    // alphabetically by title.
    roots.sort((a, b) {
      final ka = _docOrderKey(a['type'] as String);
      final kb = _docOrderKey(b['type'] as String);
      if (ka != kb) return ka.compareTo(kb);
      return (a['title'] as String).compareTo(b['title'] as String);
    });

    final meta = <String, Object?>{
      'generatedAt': DateTime.now().toUtc().toIso8601String(),
      // The file format's own version, distinct from `modelVersion` (which
      // model version this was generated against). See [specModelMetaSchemaVersion].
      'metaSchemaVersion': specModelMetaSchemaVersion,
      'modelVersion': modelVersion,
      if (modelVersionLabel != null) 'modelVersionLabel': modelVersionLabel,
      'classCount': classes.length,
      'rootCount': roots.length,
      // The canonical container is the single true tree root (V2, N9): the
      // editor loads/saves/snapshots the whole spec through it. It is not a
      // document, so it stays out of `roots` (the navigator entry points) and
      // is surfaced separately here. Null when the model has no container
      // (e.g. a synthetic export).
      'containerRoot': findContainerRoot(classes),
      'roots': roots,
      'classes': classMap,
    };
    // The content identity, placed in the header beside the version stamps it
    // complements: those say which build, this says which model.
    final hash = specModelContentHash(meta);
    return {
      for (final e in meta.entries) ...{
        e.key: e.value,
        if (e.key == 'rootCount') 'modelHash': hash,
      },
    };
  }

  Map<String, Object?> _exportClass(ModelClass cls) {
    return {
      'name': cls.name,
      if (_sectionId(cls) != null) 'sectionId': _sectionId(cls),
      if (cls.docComment.isNotEmpty) 'doc': cls.docComment,
      if (_help(cls.getAnnotation('ContentHelp')) != null)
        'help': _help(cls.getAnnotation('ContentHelp')),
      if (cls.getAnnotation('Headline')?.arguments['text'] != null)
        'headline': cls.getAnnotation('Headline')!.arguments['text'],
      if (cls.getAnnotation('MapsTo') != null)
        'mapsTo': cls.getAnnotation('MapsTo')!.arguments['documentClass'],
      if (cls.getAnnotation('DetailedIn') != null)
        'detailedIn': cls
            .getAnnotation('DetailedIn')!
            .arguments['documentClass'],
      if (_standardRefs(cls.getAnnotation('StandardReferences')) != null)
        'standardReferences': _standardRefs(
          cls.getAnnotation('StandardReferences'),
        ),
      if (cls.annotations.isNotEmpty)
        'annotations': _exportAnnotations(cls.annotations),
      'fields': cls.fields.map((f) => _exportField(f, owner: cls)).toList(),
    };
  }

  /// The `@Form` fields that structure [f]'s value: its own, or — for the
  /// class's `content` member — the owning class's class-level `@Form`.
  ///
  /// `tom_specs_model_rules.md` §5.3: "`@Form` classes replace the free
  /// content with `FieldName: value` lines". The schema generator always
  /// honoured that, giving such a section an `<id>-form` format; this export
  /// did not, so all nine runtimes saw the content as plain text and no
  /// document could satisfy both tiers (found authoring tom_uam's Blueprint,
  /// eleven of the 73 classes that carry a class-level `@Form`).
  List<FormFieldInfo> _formFieldsOf(ModelField f, ModelClass? owner) {
    if (f.formFields.isNotEmpty) return f.formFields;
    if (owner != null &&
        f.name == 'content' &&
        f.isContentLike &&
        owner.formFields.isNotEmpty) {
      return owner.formFields;
    }
    return const [];
  }

  Map<String, Object?> _exportField(ModelField f, {ModelClass? owner}) {
    final formFields = _formFieldsOf(f, owner);
    final out = <String, Object?>{
      'name': f.name,
      'kind': _kind(f, formFields: formFields),
    };
    if (f.docComment.isNotEmpty) out['doc'] = f.docComment;

    final help = _help(f.getAnnotation('ContentHelp'));
    if (help != null) out['help'] = help;

    final headline = f.getAnnotation('Headline')?.arguments['text'] as String?;
    if (headline != null) out['headline'] = headline;

    final sectionId = f.getAnnotation('SectionId')?.arguments['id'] as String?;
    if (sectionId != null) out['sectionId'] = sectionId;
    final pattern =
        f.getAnnotation('SectionIdPattern')?.arguments['pattern'] as String?;
    if (pattern != null) out['sectionIdPattern'] = pattern;

    final standardRefs = _standardRefs(f.getAnnotation('StandardReferences'));
    if (standardRefs != null) out['standardReferences'] = standardRefs;

    if (f.serializationOrder != null) {
      out['serializationOrder'] = f.serializationOrder;
    }

    if (f.annotations.isNotEmpty) {
      out['annotations'] = _exportAnnotations(f.annotations);
    }

    switch (out['kind']) {
      case 'list':
        // metaListElementTypeName maps `List<DocSpecsSection>` back to the
        // pre-YRD5 `String` element so the exported JSON stays byte-identical.
        out['elementType'] = f.metaListElementTypeName;
        out['elementIsComplex'] = f.listElementIsComplex;
        final min = f.getAnnotation('Min')?.arguments['count'];
        if (min != null) out['min'] = min;
        break;
      case 'form':
        out['formFields'] = formFields
            .map(
              (ff) => {
                'name': ff.name,
                'label': ff.description.isNotEmpty
                    ? ff.description
                    : _splitPascal(ff.name),
                if (ff.hint.isNotEmpty) 'hint': ff.hint,
                'type': ff.typeName,
                'required': ff.required,
                // YRD7: enum-typed form fields carry their constant names
                // so runtimes can validate/convert without the analyzer.
                if (ff.enumValues.isNotEmpty) 'enumValues': ff.enumValues,
                // The per-constant text that makes a CLOSED vocabulary
                // usable: the author's choice is between adjacent constants,
                // and what distinguishes them lives nowhere else. Keyed by
                // constant name, so a missing entry is simply "undocumented"
                // and no consumer has to index two lists in step.
                if (ff.enumValueDocs.isNotEmpty)
                  'enumValueDocs': ff.enumValueDocs,
                // csrb3: the registry key(s) this field's id value is drawn
                // from, each `<SECTIONID>.<formFieldName>`. Carried across so
                // the eight non-Dart runtimes can run the instance-tier
                // dangling-reference check too.
                if (ff.refersTo.isNotEmpty) 'refersTo': ff.refersTo,
                // vsctsa43: the entries this field's stated value counts, each
                // `<SECTIONID>` or `<SECTIONID>.<formField>=<value>`, so every
                // runtime's instance tier can hold the count to the document.
                if (ff.countOf.isNotEmpty) 'countOf': ff.countOf,
                // uamtc17: a reference field holding several ids; without it
                // a field holds one, and a list in it is reported.
                if (ff.multiple) 'multiple': true,
                // uamtc10: a value derived from other fields — a product of
                // operands, or a rank by a sibling field — held to them by
                // every runtime's instance tier (derivedValueMismatch).
                if (ff.productOf.isNotEmpty) 'productOf': ff.productOf,
                if (ff.rankOf.isNotEmpty) 'rankOf': ff.rankOf,
                // Section automation: the value is derived from, the inverse
                // of, or a summary of other places; each the qualifier's
                // fields, enum values as their bare constant names.
                if (ff.derivedFrom != null) 'derivedFrom': ff.derivedFrom,
                if (ff.inverseOf != null) 'inverseOf': ff.inverseOf,
                if (ff.summaryOf != null) 'summaryOf': ff.summaryOf,
                // The value is code, not prose: every markdown codec writes it
                // as a code span and unwraps it on import (SOM §11.4).
                if (ff.code) 'code': true,
                // The values hold paragraphs or blocks: the markdown rendition
                // writes them as `Field:` paragraphs, never as a table row.
                if (ff.url) 'url': true,
                if (ff.multiParagraph) 'multiParagraph': true,
                // Closed to new values; the text says where they belong now.
                if (ff.deprecated.isNotEmpty) 'deprecated': ff.deprecated,
              },
            )
            .toList();
        break;
      case 'section':
        out['contentType'] = f.sectionContentType ?? 'text';
        out['sectionType'] = f.typeName.replaceAll('?', '');
        break;
      case 'content':
        final contentType = f.getAnnotation('ContentType')?.arguments;
        out['contentType'] = (contentType?['type'] as String?) ?? 'text';
        // Embedded content (SOM §11.3) carries the four arguments that say
        // what its YAML must be, so a consumer needs no annotation lookup.
        if (contentType?['type'] == 'Embedded') {
          out['embedded'] = {
            for (final name in const [
              'mediaType',
              'schema',
              'shape',
              'itemKey',
            ])
              if (contentType![name] != null) name: contentType[name],
          };
        }
        break;
      case 'enum':
        out['enumType'] = f.typeName.replaceAll('?', '');
        out['enumValues'] = f.enumValues;
        if (f.enumValueDocs.isNotEmpty) {
          out['enumValueDocs'] = f.enumValueDocs;
        }
        break;
      case 'complex':
        out['type'] = f.typeName.replaceAll('?', '');
        break;
      case 'scalar':
        out['type'] = f.typeName.replaceAll('?', '');
        break;
    }
    return out;
  }

  /// Classifies a field into a render kind for the editor tree.
  ///
  /// Note the explicit primitive guard before the `isComplex` check: the shared
  /// [ModelField.isComplex] only treats `String`/enum as leaf, so numeric and
  /// boolean fields would otherwise be misclassified as `complex` (and the
  /// editor would try to resolve them as classes). The validator's semantics
  /// are left untouched — the correction lives here, at the render boundary.
  String _kind(ModelField f, {List<FormFieldInfo>? formFields}) {
    if (f.isList) return 'list';
    if ((formFields ?? f.formFields).isNotEmpty) return 'form';
    if (f.isSectionType) return 'section';
    if (f.isEnum) return 'enum';
    if (f.isContentLike) return 'content';
    if (_isPrimitive(f.typeName)) return 'scalar';
    if (f.isComplex) return 'complex';
    return 'scalar';
  }

  /// Delegates to the model layer's single statement of the primitive set.
  bool _isPrimitive(String typeName) => isPrimitiveTypeName(typeName);

  /// Emits the full, lossless annotation list for a class or field: **every**
  /// annotation [ModelReader] captured, each as `{name, arguments}` with its
  /// resolved argument map intact (`som_multiplatform_spec_model.md` §5.3;
  /// `tom_specs_model_meta_schema.md`, "`classes[name]` entry" /
  /// "`fields[]` entry"). The curated keys
  /// above (`sectionId`, `mapsTo`, `min`, `contentType`, …) are a redundant
  /// projection of this same data, kept for existing consumers (the editor
  /// tree); this block is the lossless source the generic runtime's meta-model
  /// loader (SOM §7) reads. Source declaration order is preserved so the
  /// output is stable across runs. The argument values are the analyzer's
  /// resolved constants (String/int/double/bool/Type-name/List), so the block
  /// stays JSON-serializable.
  List<Map<String, Object?>> _exportAnnotations(List<AnnotationData> annos) =>
      annos
          .map(
            (a) => <String, Object?>{
              'name': a.name,
              if (a.arguments.isNotEmpty) 'arguments': a.arguments,
            },
          )
          .toList();

  String? _sectionId(ModelClass cls) =>
      cls.getAnnotation('SectionId')?.arguments['id'] as String?;

  String? _help(AnnotationData? anno) {
    if (anno == null) return null;
    final g = anno.arguments['guidance'] as String?;
    return (g != null && g.isNotEmpty) ? g : null;
  }

  /// Projects a `@StandardReferences` annotation into a curated
  /// `{standards, connotation}` map for first-class consumer access (mirroring
  /// the `mapsTo` / `detailedIn` projection). The lossless `annotations` block
  /// still carries the same data; this is the convenient view. Returns null
  /// when the annotation is absent or carries no usable values.
  Map<String, Object?>? _standardRefs(AnnotationData? anno) {
    if (anno == null) return null;
    final standards = anno.arguments['standards'];
    final connotation = anno.arguments['connotation'] as String?;
    final hasStandards = standards is List && standards.isNotEmpty;
    final hasConnotation = connotation != null && connotation.isNotEmpty;
    if (!hasStandards && !hasConnotation) return null;
    return {
      if (hasStandards) 'standards': standards,
      if (hasConnotation) 'connotation': connotation,
    };
  }

  String _splitPascal(String name) => name
      .replaceAllMapped(RegExp(r'(?<=[a-z0-9])([A-Z])'), (m) => ' ${m[1]}')
      .replaceFirstMapped(RegExp(r'^.'), (m) => m[0]!.toUpperCase());

  /// Parses the leading `Dxx` document number from a root class name (e.g.
  /// `D07IntegrationInterfaceSpecification` → `7`). Returns a large sentinel
  /// for class names without a `Dxx` prefix so they sort after the numbered
  /// document roots.
  static final RegExp _docNumberPattern = RegExp(r'^D(\d+)');
  int _docOrderKey(String className) {
    final m = _docNumberPattern.firstMatch(className);
    return m == null ? 1 << 30 : int.parse(m.group(1)!);
  }
}
