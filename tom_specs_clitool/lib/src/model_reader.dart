import 'dart:io';

import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/constant/value.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/src/dart/analysis/driver.dart';
import 'package:path/path.dart' as p;

/// Annotation data extracted from the analyzer element model.
class AnnotationData {
  /// The annotation's class name without the leading `@` (`SectionId`,
  /// `Form`, `MapsTo`). It is taken from the resolved constructor's
  /// enclosing element, so a prefixed or aliased import still yields the
  /// declaring class name. An annotation whose element does not resolve is
  /// dropped entirely rather than recorded under a guessed name.
  final String name;

  /// The constant-folded arguments, keyed by the annotation class's own
  /// *field* names rather than by the call-site parameter names — so a
  /// positional argument arrives under the field it initialises.
  ///
  /// Values are `String`, `int`, `bool` or `double`; a `Type` argument
  /// becomes its class name, so `@MapsTo(InformationModel)` yields
  /// `'InformationModel'`; an enum argument becomes the qualified
  /// `EnumType.constant`; and lists
  /// hold any of those. An argument that is null or does not constant-fold
  /// is **absent** from the map, so a missing key and a null value are the
  /// same fact here.
  final Map<String, Object?> arguments;

  /// [arguments] is optional so that marker annotations (`@Unused()`) need
  /// no empty map at the call site.
  AnnotationData(this.name, [this.arguments = const {}]);

  @override
  String toString() => '@$name${arguments.isEmpty ? '' : '($arguments)'}';
}

/// A form field extracted from a `@Form([Field(...)])` annotation.
class FormFieldInfo {
  /// The slot name declared as `Field('name', ...)`, used verbatim as the
  /// `Name: value` key of the serialized form section and as the resolution
  /// target of any `refersTo` entry naming it
  /// (`tom_specs_model_rules.md` §6.2 rule 1). A `Field` whose name does not
  /// constant-fold is skipped by the reader, so this is never empty.
  final String name;

  /// Dart type name of the slot's value, read from the `Field` type
  /// literal. Falls back to `String` when the literal is absent or does not
  /// resolve to an interface type — `String` being the model's default form
  /// field type — so a consumer always has a type to parse against. When it
  /// names a model enum, [enumValues] is populated too.
  final String typeName;

  /// The declared display label for the slot. Empty — not null — when the
  /// `Field` omitted it, in which case consumers derive the label by
  /// splitting [name] on PascalCase
  /// (`tom_specs_model_meta_schema.md`, `formFields[]` entry).
  final String description;

  /// Whether the slot must be filled in. Beyond marking the schema field
  /// required, this gates registry membership: only a `required` field may
  /// be named as a `refersTo` target, because an entry could omit an
  /// optional id and so it could never be a key
  /// (`tom_specs_model_rules.md` §6.2 rule 4).
  final bool required;

  /// Optional hint text guiding valid values/formats for this form field.
  final String hint;

  /// Enum constant names when [typeName] is a model enum (YRD7); empty for
  /// non-enum field types. Resolved at read time so every downstream consumer
  /// (meta JSON, meta emitters, facade emitters) sees the values without
  /// needing the analyzer.
  final List<String> enumValues;

  /// Each constant's doc comment, keyed by the constant name — the same
  /// vocabulary as [enumValues], resolved at read time for the same reason.
  ///
  /// Keyed rather than positional: a parallel list would be silently wrong the
  /// moment its length diverged, and a consumer that only wants one constant's
  /// text should not have to index. A constant with no comment is simply
  /// absent.
  ///
  /// This is the text that makes a **closed** vocabulary usable: the choice a
  /// document author has to make is between adjacent constants, and what
  /// distinguishes them lives nowhere else.
  final Map<String, String> enumValueDocs;

  /// The registry key(s) this field's value is an id drawn from, each
  /// `<SECTIONID>.<formFieldName>` (csrb3). Empty for a field that is not a
  /// cross-registry reference. See `Field.refersTo` in `tom_specs_core`.
  final List<String> refersTo;

  /// The entries this field's value counts, each `<SECTIONID>` or
  /// `<SECTIONID>.<formField>=<value>` (vsctsa43). Empty for a field that
  /// states no count. See `Field.countOf` in `tom_specs_core`.
  final List<String> countOf;

  /// Whether this reference field holds several comma-separated ids
  /// (`Field.multiple`); a reference field without it holds one.
  final bool multiple;

  /// The operands this field's value is the product of, each a form field of
  /// the same form or `<FORMSECTIONID>.<field>` of a sibling form. Empty for a
  /// field that states no product. See `Field.productOf` in `tom_specs_core`.
  final List<String> productOf;

  /// The form field of the same form this field's value ranks by, highest
  /// first; empty when the field states no rank. See `Field.rankOf` in
  /// `tom_specs_core`.
  final String rankOf;

  /// Whether the value is code rather than prose (`Field.code`), so the
  /// markdown rendition writes it as a code span. See `Field.code` in
  /// `tom_specs_core`.
  final bool code;

  /// Whether the value is a URL (`Field.url`): stored bare, never
  /// normalized as Markdown, rendered as an autolink. See `Field.url` in
  /// `tom_specs_core`.
  final bool url;

  /// Whether the field's values hold paragraphs or blocks
  /// (`Field.multiParagraph`), so the markdown rendition writes them as a
  /// `Field:` paragraph, never as a form-table row. See `Field.multiParagraph`
  /// in `tom_specs_core`.
  final bool multiParagraph;

  /// Where the field's value is derived from (`Field.derivedFrom`): the
  /// qualifier's fields in declaration order, `{kind, source, where?, take?,
  /// key?, by?, map?, note?}`, enum values as their bare constant names. Null
  /// when the field states none.
  final Map<String, Object?>? derivedFrom;

  /// The fields this field's value is the inverse of (`Field.inverseOf`),
  /// `{fields: [...], where?}`; `fields: ["@self"]` is the symmetric form.
  /// Null when the field states none.
  final Map<String, Object?>? inverseOf;

  /// The detail list this field's value summarizes (`Field.summaryOf`),
  /// `{detail, document?, match?, relation, repeats?, note?}`, `document` as
  /// the class name. Null when the field states none.
  final Map<String, Object?>? summaryOf;

  /// Why the field is deprecated and where its value belongs now
  /// (`Field.deprecated`); empty for a live field. See `Field.deprecated` in
  /// `tom_specs_core`.
  final String deprecated;

  /// [name] and [typeName] are required — a slot without either is not
  /// addressable and not parseable. Every remaining property defaults to
  /// its *empty* value (`''` / `const []`) rather than null, so consumers
  /// test with `isEmpty` throughout and an omitted `Field` argument is
  /// indistinguishable from an explicitly empty one.
  FormFieldInfo({
    required this.name,
    required this.typeName,
    this.description = '',
    this.required = false,
    this.hint = '',
    this.enumValues = const [],
    this.enumValueDocs = const {},
    this.refersTo = const [],
    this.countOf = const [],
    this.multiple = false,
    this.productOf = const [],
    this.rankOf = '',
    this.code = false,
    this.url = false,
    this.multiParagraph = false,
    this.derivedFrom,
    this.inverseOf,
    this.summaryOf,
    this.deprecated = '',
  });
}

/// An annotation argument the model reader cannot write into the meta. The
/// run stops: an argument that vanished from the meta would leave every
/// runtime without it, with nothing to show it was ever there.
class UnserializableAnnotationArgument implements Exception {
  /// The argument [argument] of annotation [annotation] on [member] of class
  /// [className] (a class annotation names the class as its member), and why.
  const UnserializableAnnotationArgument({
    required this.className,
    required this.member,
    required this.annotation,
    required this.argument,
    required this.reason,
  });

  /// The class the annotation stands in.
  final String className;

  /// The member the annotation stands on; the class name for a class
  /// annotation.
  final String member;

  /// The annotation's class name (`SyncedWith`, `Field` for a form-field
  /// qualifier).
  final String annotation;

  /// The argument, a dotted path into nested values (`relations.place`).
  final String argument;

  /// What the reader found there.
  final String reason;

  @override
  String toString() =>
      'cannot serialize @$annotation(${argument.split('.').first}) on '
      '$className.$member: $argument — $reason';
}

/// Thrown inside the value serializer, before the location is known.
class _Unserializable implements Exception {
  _Unserializable(this.path, this.reason);
  final String path;
  final String reason;
}

/// A resolved field from a model class.
class ModelField {
  /// The Dart member name exactly as declared. It is the identity used for
  /// `@SerializationOrder` stamping, for the path segment when no
  /// `@SectionId` overrides it, and for the PascalCase-split fallback
  /// headline — so renaming a member is an observable change to every
  /// generated surface, not a refactor.
  final String name;

  /// Display name of the *declared* type: `?` preserved for nullable types,
  /// list types written `List<Inner>`, and interface types reduced to their
  /// bare class name (no library prefix, no type arguments beyond the list
  /// element). Use [metaTypeName] for what the exported meta tree should
  /// report — the two differ for `DocSpecsSection` members (YRD5).
  final String typeName;

  /// Whether the declared type is `List<T>`. This is tested before every
  /// other classification rule, so a `List<TextSection>` is a list member
  /// rather than a section member; the element type is in
  /// [listElementTypeName].
  final bool isList;

  /// Whether the declared type carries `?`. Nullability deliberately does
  /// not change a member's kind and is not shown in the outline
  /// (`tom_specs_model_rules.md` §11.2.7); its only structural effect is
  /// choosing `String?` over `String` in [metaTypeName].
  final bool isNullable;

  /// Whether the declared type resolves to an enum declaration. The flag is
  /// what keeps an enum-typed member off the class-expansion path — without
  /// it an enum would look like any other non-primitive class type.
  final bool isEnum;

  /// The enum's constant names in **declaration order**, resolved at read
  /// time so no downstream consumer needs the analyzer. The order is part
  /// of the contract: enum-valued annotation arguments are decoded by
  /// indexing this list with the constant's `index`, so reordering
  /// constants in the model reinterprets already-exported metadata. Empty
  /// unless [isEnum].
  final List<String> enumValues;

  /// Each constant's doc comment, keyed by constant name — the counterpart of
  /// [enumValues], and empty for a non-enum field. See
  /// [FormFieldInfo.enumValueDocs] for why it is keyed rather than positional.
  final Map<String, String> enumValueDocs;

  /// Every annotation on the member, in source order, captured losslessly.
  /// The meta tree keeps the ones with dedicated slots and routes the rest
  /// into its `extra` list, and the exported meta file carries this whole
  /// block beside its curated projection
  /// (`tom_specs_model_meta_schema.md`, `fields[]` entry). Look one up with
  /// [getAnnotation].
  final List<AnnotationData> annotations;

  /// For list fields, the inner type name.
  final String? listElementTypeName;

  /// Whether the inner type of a list is a complex (class) type.
  final bool listElementIsComplex;

  /// Whether this field's type is a known section type (TextSection, etc.).
  final bool isSectionType;

  /// Whether this field's declared type is `DocSpecsSection` (YRD5): the
  /// universal simple-section base type from `tom_specs_core` that replaced
  /// the former `String` section members of the model. Such members are
  /// classified as **content** nodes — the runtime representation of a simple
  /// section is its String content (headline/id are stored per node by the
  /// YRD3 runtime) — so the exported meta tree stays identical to the
  /// pre-YRD5 String-member model (see [metaTypeName]).
  final bool isContentSection;

  /// Whether the inner type of a list is `DocSpecsSection` (the YRD5
  /// replacement of `List<String>` inline content lists).
  final bool listElementIsContentSection;

  /// The content type marker for section types (e.g., 'text', 'mermaid-er').
  final String? sectionContentType;

  /// Form fields extracted from a `@Form` annotation on this field.
  final List<FormFieldInfo> formFields;

  /// The cleaned doc-comment text on the field declaration, if any.
  final String docComment;

  /// [name] and [typeName] are the only required arguments — they are the
  /// two facts the analyzer can never fail to supply for a member it
  /// reported at all.
  ///
  /// Every classification flag defaults to its *unclassified* value
  /// (false / null / `const []`), so a member built from a type the reader
  /// did not recognise degrades to a plain scalar leaf rather than being
  /// mis-typed as a section, an enum or a content member.
  ModelField({
    required this.name,
    required this.typeName,
    this.isList = false,
    this.isNullable = false,
    this.isEnum = false,
    this.enumValues = const [],
    this.enumValueDocs = const {},
    this.annotations = const [],
    this.listElementTypeName,
    this.listElementIsComplex = false,
    this.isSectionType = false,
    this.isContentSection = false,
    this.listElementIsContentSection = false,
    this.sectionContentType,
    this.formFields = const [],
    this.docComment = '',
  });

  /// Whether this member's declared type is one of Dart's primitives —
  /// `String`, `int`, `double`, `bool`, `num`, `DateTime` — nullable or not.
  ///
  /// **The single statement of that set.** It used to be written out four
  /// times: here (as the negation `_isComplexType`), in `MetaTreeBuilder`, in
  /// `ModelJsonExporter` and in `validator.dart`. Four copies of one fact is
  /// four things to keep current, and the copies were not the problem by
  /// themselves — [isComplex] not consulting any of them was.
  ///
  /// A list is never primitive whatever it holds: `List<int>` is a list, and
  /// its element type is [listElementTypeName]'s business.
  bool get isPrimitive => !isList && isPrimitiveTypeName(typeName);

  /// Whether this member expands into its target class's own subtree rather
  /// than terminating the tree.
  ///
  /// Still largely a *negation* — not a leaf, not a list, not a section, not a
  /// primitive — rather than a positive test for "names a model class", so an
  /// unresolved type is treated as expandable. That default is deliberate: a
  /// type the reader could not resolve is far more likely to be a model class
  /// it has not scanned than a primitive it does not know.
  ///
  /// **The primitive term is the fix this getter needed.** Without it an
  /// `int`, `bool`, `num`, `double` or `DateTime` member satisfied all three
  /// negations and reported `true` — the reader claiming a primitive was an
  /// expandable class. Three consumers guarded against that with their own
  /// primitive test before consulting this getter; roughly fifteen did not,
  /// and would have descended into an `int` as though it named a class. It
  /// never fired only because `tom_specs_model` declares no non-`String`
  /// primitive section member, which is safety by accident rather than by
  /// construction.
  bool get isComplex => !isLeaf && !isList && !isSectionType && !isPrimitive;

  /// Whether this member terminates the tree: a `DocSpecsSection` content
  /// member (YRD5), or a `String` / `String?` / enum member.
  ///
  /// Note the narrowness — this is *not* "any non-class type", and it is not
  /// the complement of [isComplex] either. Numeric, boolean and `DateTime`
  /// members are **scalars**: neither leaves nor complex, and
  /// [isPrimitive] is the test that names them. Widening this getter to admit
  /// them would have been the smaller edit and the wrong one — a consumer
  /// asking `isLeaf` means "does this hold text I can render", and an `int`
  /// does not answer that question the way a `String` does.
  bool get isLeaf =>
      !isList &&
      (isContentSection ||
          (isPrimitiveTypeName(typeName) &&
              (typeName == 'String' || typeName == 'String?')) ||
          isEnum);

  /// Whether this is a String or String? field (not enum).
  bool get isString =>
      (typeName == 'String' || typeName == 'String?') && !isEnum;

  /// Whether this member is a content node: a plain `String` member (legacy
  /// shape) or a `DocSpecsSection` member (YRD5 shape). Classification,
  /// validation and export treat the two identically.
  bool get isContentLike => isString || isContentSection;

  /// The type name this member contributes to the exported meta tree.
  ///
  /// `DocSpecsSection` members report `String`/`String?` — the meta contract
  /// (SOM §7.1) models a simple section by its String content, and the YRD5
  /// refactor must keep the exported tree byte-identical. All other members
  /// report their declared [typeName].
  String get metaTypeName => isContentSection
      ? (isNullable ? 'String?' : 'String')
      : (listElementIsContentSection ? 'List<String>' : typeName);

  /// The list-element type name contributed to the exported meta tree:
  /// `String` for `List<DocSpecsSection>` (see [metaTypeName]), else the
  /// declared [listElementTypeName].
  String? get metaListElementTypeName =>
      listElementIsContentSection ? 'String' : listElementTypeName;

  /// The first annotation whose class name is [name] (written without the
  /// `@`), or null when the member carries none.
  ///
  /// First-wins, not last-wins: a member with a repeated annotation keeps
  /// the earliest declaration and the duplicate is silently ignored, so
  /// repeated annotations are an authoring error this does not report.
  /// Callers commonly use it as a presence test rather than a value lookup.
  AnnotationData? getAnnotation(String name) {
    for (final a in annotations) {
      if (a.name == name) return a;
    }
    return null;
  }

  /// The member's serialization ordinal from `@SerializationOrder(n)`, or null
  /// when the member is not stamped. The ordinal is the member's 0-based
  /// position in source declaration order within its declaring class.
  int? get serializationOrder =>
      getAnnotation('SerializationOrder')?.arguments['order'] as int?;
}

/// Dart's primitive type names, as they appear in a model member's declared
/// type — the one place the set is written.
///
/// `String` is in it: it is a primitive for classification purposes even though
/// it is also the type of every content leaf. The two facts are separate
/// questions and [ModelField.isLeaf] asks the second one.
const modelPrimitiveTypeNames = {
  'String',
  'int',
  'double',
  'bool',
  'num',
  'DateTime',
};

/// Whether [typeName] — with or without a trailing `?` — names a primitive.
///
/// Free rather than a `ModelField` member so the emitters and the validator can
/// ask it of a bare type name (a list's element type, say) without inventing a
/// field to hang it on.
bool isPrimitiveTypeName(String typeName) => modelPrimitiveTypeNames.contains(
  typeName.endsWith('?')
      ? typeName.substring(0, typeName.length - 1)
      : typeName,
);

/// A resolved model class.
class ModelClass {
  /// The exact declared class name. It is both the registry key this class
  /// is stored under and the name every complex member type, `@MapsTo` and
  /// `@DetailedIn` target is resolved against — so class names must be
  /// unique across the whole scanned source; a second declaration of the
  /// same name silently replaces the first in the registry.
  final String name;

  /// The class's **own** instance members, in declaration order.
  ///
  /// Statics and enum constants are skipped, and inherited members are not
  /// included: the members a class gains from the `DocSpecsSection` base
  /// type (YRD5) are runtime infrastructure, not document sections, and
  /// deliberately never appear as nodes. Pulling a member up into a base
  /// class therefore removes it from the model.
  final List<ModelField> fields;

  /// Every class-level annotation in source order, captured losslessly. The
  /// meta tree consults these as the *fallback* level for any slot the
  /// instantiating member did not supply, and the exported meta file
  /// carries the whole block beside its curated projection
  /// (`tom_specs_model_meta_schema.md`, `classes[name]` entry).
  final List<AnnotationData> annotations;

  /// The cleaned doc-comment text on the class declaration, if any.
  final String docComment;

  /// Form fields extracted from a class-level `@Form` annotation (form
  /// section classes such as `UserRegistrationProcess`). Field-level `@Form`
  /// lives on [ModelField.formFields].
  final List<FormFieldInfo> formFields;

  /// Whether this class (directly or transitively) extends the
  /// `DocSpecsSection` base type from `tom_specs_core` (YRD5). Every model
  /// class must; the structural validator enforces it once any class in the
  /// model has adopted the base.
  final bool extendsDocSpecsSection;

  /// Only [name] is required: a class contributes its identity to the
  /// registry even when it declares nothing else, and a complex member
  /// pointing at such a class still resolves — to an empty subtree — rather
  /// than degrading to an unresolved leaf. Every other property defaults to
  /// the empty/false value, so "not annotated" and "annotation not read"
  /// are indistinguishable to consumers.
  ModelClass({
    required this.name,
    this.fields = const [],
    this.annotations = const [],
    this.docComment = '',
    this.formFields = const [],
    this.extendsDocSpecsSection = false,
  });

  /// The first class-level annotation named [name] (written without the
  /// `@`), or null. Same first-wins rule as `ModelField.getAnnotation`.
  ///
  /// It is used as a presence test at least as often as a value lookup:
  /// `getAnnotation('Document') != null` is exactly what marks a class a
  /// document root, both here and in [findContainerRoot].
  AnnotationData? getAnnotation(String name) {
    for (final a in annotations) {
      if (a.name == name) return a;
    }
    return null;
  }
}

/// Finds the canonical container root of the TomSpecs model (V2, N9).
///
/// The container is the **unannotated** top-level class that owns the
/// `D00SolutionBlueprint` store plus the twelve projection roots, giving the
/// whole spec a single tree root for load/save/snapshot/undo. It is *not* a
/// document node — it carries no `@Document` and no `@SectionId` — so the
/// tooling must recognise it structurally rather than by annotation (T1).
///
/// Identification is by ownership: a non-`@Document` class that declares a
/// (non-list) field whose type is `D00SolutionBlueprint`. Only the container
/// holds SBP by value — the projection roots reference SBP00 *sections*, not the
/// SBP root itself — so this is unambiguous. Returns the class name, or `null`
/// if no container is present (e.g. a small synthetic model).
String? findContainerRoot(Map<String, ModelClass> classes) {
  for (final entry in classes.entries) {
    final cls = entry.value;
    if (cls.name == 'D00SolutionBlueprint') continue;
    if (cls.getAnnotation('Document') != null) continue;
    final ownsSolutionBlueprint = cls.fields.any(
      (f) =>
          !f.isList && f.typeName.replaceAll('?', '') == 'D00SolutionBlueprint',
    );
    if (ownsSolutionBlueprint) return entry.key;
  }
  return null;
}

/// A resolved enum type.
class ModelEnum {
  /// The declared enum type name and the key this enum is registered under.
  /// It is what a `List<T>` element type or a `Field` type literal is
  /// matched against when a consumer needs the constants without running
  /// the analyzer.
  final String name;

  /// The constant names in **declaration order**. The order is part of the
  /// contract: an enum-valued annotation argument is exported as
  /// `EnumType.constant` by indexing this list with the constant's `index`,
  /// so reordering constants in the model changes the meaning of metadata
  /// that was already exported.
  final List<String> values;

  /// Both properties are required: an enum with no name cannot be looked
  /// up, and one with no constants cannot validate a value, so neither has
  /// a meaningful default.
  ModelEnum({required this.name, required this.values});
}

/// Reads model classes from Dart source files using the analyzer.
class ModelReader {
  final AnalysisDriver _driver;

  /// Every class declaration read so far, keyed by class name.
  ///
  /// The map accumulates across all files of an [analyzePackage] run and is
  /// never cleared, so calling [analyzePackage] twice on one reader yields
  /// the union of both packages — reuse an instance only when that is what
  /// you want. Consumers treat it as the complete class graph: a type name
  /// missing from it is what makes a member degrade to a leaf.
  final Map<String, ModelClass> classes = {};

  /// Every enum declaration read so far, keyed by type name.
  ///
  /// Kept separate from [classes] because the two are consulted for
  /// different reasons — a class name resolves an expandable subtree, an
  /// enum name resolves a closed value set — and a given name legitimately
  /// appears in only one of them. Accumulates on the same terms as
  /// [classes].
  final Map<String, ModelEnum> enums = {};

  /// Known section types and their content type markers.
  static const _sectionTypes = {
    'TextSection': 'text',
    'DiagramSection': 'mermaid',
    'ErDiagramSection': 'mermaid-er',
    'FlowDiagramSection': 'mermaid-flow',
    'GanttDiagramSection': 'mermaid-gantt',
    'SequenceDiagramSection': 'mermaid-sequence',
    'CodeSection': 'code',
    'DartCodeSection': 'code-dart',
    'SqlCodeSection': 'code-sql',
    'DdlCodeSection': 'code-ddl',
  };

  /// Takes an already-configured analyzer `AnalysisDriver` rather than
  /// building one, because resolution needs the scanned package's own
  /// `package_config.json`, SDK and resource provider — facts only the
  /// caller knows. Passing a shared driver also reuses its file-resolution
  /// cache across readers, which dominates the cost of a whole-model scan.
  ModelReader(this._driver);

  /// Subtrees of `lib/src` that hold the snapshot/serialization engine
  /// (`SpecNode`, `SpecSlot`, `SpecSnapshotter`, `SpecYaml`, `SpecProjection`,
  /// `SpecRegistry`) and its generated registry — *infrastructure*, not the
  /// document model. They are excluded from the reflected model so the
  /// `tom_specs_model_rules.md` §10.2 validator, the outliner, and the JSON
  /// exporter never treat the engine's own classes as document sections (OE-2).
  /// Real model leaves that adopt `SpecNode` (`DocumentHeader`/`SectionMeta`)
  /// live under `common/` and are still read.
  /// Public because the freshness gate (`model_freshness.dart`) must fingerprint
  /// exactly the file set this reader consumes — a file the reader skips cannot
  /// change the generated output, and fingerprinting it would raise false alarms.
  static const excludedSrcDirs = ['snapshot', 'serialization', 'generated'];

  /// Analyzes all .dart files under [packageLibPath] and collects
  /// model classes and enums.
  Future<void> analyzePackage(String packageLibPath) async {
    final srcDir = Directory(p.join(packageLibPath, 'src'));
    if (!srcDir.existsSync()) {
      throw StateError('Source directory not found: ${srcDir.path}');
    }

    final dartFiles = srcDir
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where((f) => !_isExcludedInfraFile(srcDir.path, f.path))
        .toList();

    for (final file in dartFiles) {
      _driver.addFile(file.path);
    }

    for (final file in dartFiles) {
      final result = await _driver.getResolvedUnit(file.path);
      if (result is ResolvedUnitResult) {
        _processResolvedUnit(result);
      }
    }
  }

  /// Whether [filePath] is engine/generated infrastructure rather than document
  /// model: it lives in one of the [excludedSrcDirs] directly under `lib/src`,
  /// or is a `*.versioner.dart` build-version artifact (a static-only class with
  /// a private constructor — not a spec node, and not zero-arg constructible).
  static bool _isExcludedInfraFile(String srcDirPath, String filePath) {
    if (filePath.endsWith('.versioner.dart')) return true;
    final rel = p.relative(filePath, from: srcDirPath);
    final firstSegment = p.split(rel).first;
    return excludedSrcDirs.contains(firstSegment);
  }

  void _processResolvedUnit(ResolvedUnitResult result) {
    final unit = result.unit;
    for (final declaration in unit.declarations) {
      if (declaration is ClassDeclaration) {
        _processClass(declaration);
      } else if (declaration is EnumDeclaration) {
        _processEnum(declaration);
      }
    }
  }

  void _processClass(ClassDeclaration node) {
    final fragment = node.declaredFragment;
    if (fragment == null) return;
    final element = fragment.element;

    final className = element.name ?? '';
    if (className.isEmpty) return;

    final classAnnotations = _readAnnotations(
      element.metadata,
      className: className,
      member: className,
    );
    final fields = <ModelField>[];

    for (final field in element.fields) {
      if (field.isStatic) continue;
      if (field.isEnumConstant) continue;

      final fieldName = field.name ?? '';
      if (fieldName.isEmpty) continue;

      final fieldType = field.type;
      final fieldAnnotations = _readAnnotations(
        field.metadata,
        className: className,
        member: fieldName,
      );

      // Extract @Form fields if present
      final formFields = fieldAnnotations.any((a) => a.name == 'Form')
          ? _extractFormFields(
              field.metadata,
              className: className,
              member: fieldName,
            )
          : const <FormFieldInfo>[];

      fields.add(
        _buildModelField(
          fieldName,
          fieldType,
          fieldAnnotations,
          formFields,
          _resolveFieldDoc(element, fieldName, field.documentationComment),
        ),
      );
    }

    classes[className] = ModelClass(
      name: className,
      fields: fields,
      annotations: classAnnotations,
      docComment: _cleanDocComment(element.documentationComment),
      formFields: classAnnotations.any((a) => a.name == 'Form')
          ? _extractFormFields(
              element.metadata,
              className: className,
              member: className,
            )
          : const <FormFieldInfo>[],
      extendsDocSpecsSection: _extendsDocSpecsSection(element),
    );
  }

  /// The documentation for [fieldName] on [owner]: its own comment when it has
  /// one, else the nearest documented declaration of the same name in the
  /// superclass chain.
  ///
  /// **This is what dartdoc does, and what the meta used not to.** Every
  /// section class re-declares `content` as `@override String? content;` purely
  /// to attach its `@Form` / `@ContentType`, with no comment of its own —
  /// dartdoc resolves those by inheritance from `DocSpecsSection.content` and
  /// the `public_member_api_docs` lint correctly stays silent, so the model
  /// reads as fully documented. The exporter recorded only the member's *own*
  /// comment, so it wrote `doc: null` for every one of them: 810 of the model's
  /// 5,153 fields, all of them `content`, documented in Dart and blank in the
  /// other eight languages.
  ///
  /// The walk is over resolved supertypes, so it reaches `DocSpecsSection` in
  /// `tom_specs_core` even though that package is outside the scanned one. It
  /// stops at the first documented declaration — the nearest override wins,
  /// which is the same precedence dartdoc applies.
  static String _resolveFieldDoc(
    ClassElement owner,
    String fieldName,
    String? ownComment,
  ) {
    final own = _cleanDocComment(ownComment);
    if (own.isNotEmpty) return own;

    var supertype = owner.supertype;
    while (supertype != null) {
      final inherited = supertype.element.getField(fieldName);
      final doc = _cleanDocComment(inherited?.documentationComment);
      if (doc.isNotEmpty) return doc;
      supertype = supertype.element.supertype;
    }
    return '';
  }

  /// Whether [element] extends `DocSpecsSection` anywhere in its superclass
  /// chain (YRD5). The base type lives in `tom_specs_core`, outside the
  /// scanned package, so the walk is over resolved supertypes.
  static bool _extendsDocSpecsSection(ClassElement element) {
    var supertype = element.supertype;
    while (supertype != null) {
      if (supertype.element.name == _contentSectionType) return true;
      supertype = supertype.element.supertype;
    }
    return false;
  }

  /// Strips `///` / `/** */` markers from a raw doc comment, returning the
  /// joined prose (single line breaks preserved).
  static String _cleanDocComment(String? raw) {
    if (raw == null || raw.isEmpty) return '';
    final lines = raw.split('\n');
    final cleaned = <String>[];
    for (var line in lines) {
      line = line.trimLeft();
      if (line.startsWith('///')) {
        line = line.substring(3);
      } else if (line.startsWith('/**')) {
        line = line.substring(3);
      } else if (line.startsWith('*/')) {
        line = line.substring(2);
      } else if (line.startsWith('*')) {
        line = line.substring(1);
      }
      if (line.startsWith(' ')) line = line.substring(1);
      cleaned.add(line.trimRight());
    }
    return cleaned.join('\n').trim();
  }

  void _processEnum(EnumDeclaration node) {
    final fragment = node.declaredFragment;
    if (fragment == null) return;
    final element = fragment.element;

    final enumName = element.name ?? '';
    if (enumName.isEmpty) return;

    final values = <String>[];
    for (final constant in element.constants) {
      final name = constant.name;
      if (name != null) values.add(name);
    }

    enums[enumName] = ModelEnum(name: enumName, values: values);
  }

  ModelField _buildModelField(
    String name,
    DartType type,
    List<AnnotationData> annotations, [
    List<FormFieldInfo> formFields = const [],
    String docComment = '',
  ]) {
    final isNullable = type.nullabilitySuffix == NullabilitySuffix.question;

    // Check for List<T>
    if (type is InterfaceType && type.element.name == 'List') {
      final typeArgs = type.typeArguments;
      if (typeArgs.isNotEmpty) {
        final innerType = typeArgs.first;
        final innerTypeName = _typeDisplayName(innerType);
        final innerIsEnum = _isEnumType(innerType);
        final innerIsContentSection = innerTypeName == _contentSectionType;
        final innerIsComplex =
            !innerIsEnum &&
            !innerIsContentSection &&
            innerTypeName != 'String' &&
            innerType is InterfaceType &&
            innerType.element is ClassElement;

        return ModelField(
          name: name,
          typeName: 'List<$innerTypeName>',
          isList: true,
          isNullable: isNullable,
          listElementTypeName: innerTypeName,
          listElementIsComplex: innerIsComplex,
          listElementIsContentSection: innerIsContentSection,
          annotations: annotations,
          docComment: docComment,
        );
      }
    }

    // Check for enum
    if (_isEnumType(type)) {
      final enumValues = _getEnumValues(type);
      return ModelField(
        name: name,
        typeName: _typeDisplayName(type),
        isNullable: isNullable,
        isEnum: true,
        enumValues: enumValues,
        enumValueDocs: _getEnumValueDocs(type),
        annotations: annotations,
        docComment: docComment,
      );
    }

    // Check for known section types (TextSection, DiagramSection, etc.)
    final displayName = _typeDisplayName(type);
    final baseName = displayName.endsWith('?')
        ? displayName.substring(0, displayName.length - 1)
        : displayName;
    final sectionType = _sectionTypes[baseName];

    // Scalar, content section (YRD5) or complex
    return ModelField(
      name: name,
      typeName: displayName,
      isNullable: isNullable,
      annotations: annotations,
      isSectionType: sectionType != null,
      isContentSection: baseName == _contentSectionType,
      sectionContentType: sectionType,
      formFields: formFields,
      docComment: docComment,
    );
  }

  /// The universal simple-section base type (YRD5, `tom_specs_core`).
  static const _contentSectionType = 'DocSpecsSection';

  String _typeDisplayName(DartType type) {
    if (type is InterfaceType) {
      final name = type.element.name ?? 'Unknown';
      return type.nullabilitySuffix == NullabilitySuffix.question
          ? '$name?'
          : name;
    }
    return type.getDisplayString();
  }

  bool _isEnumType(DartType type) {
    if (type is InterfaceType) {
      return type.element is EnumElement;
    }
    return false;
  }

  /// Each constant's cleaned doc comment for an enum [type], keyed by constant
  /// name; constants with no comment are omitted.
  ///
  /// The model documents all 163 of its constants across 25 enums, and none of
  /// that text reached the meta before: an enum arrived as a bare list of
  /// names, so the other eight languages could show a consumer *which* values
  /// are legal but nothing about what they mean.
  Map<String, String> _getEnumValueDocs(DartType type) {
    if (type is! InterfaceType) return const {};
    final element = type.element;
    if (element is! EnumElement) return const {};
    final docs = <String, String>{};
    for (final constant in element.constants) {
      final name = constant.name;
      if (name == null) continue;
      final doc = _cleanDocComment(constant.documentationComment);
      if (doc.isNotEmpty) docs[name] = doc;
    }
    return docs;
  }

  List<String> _getEnumValues(DartType type) {
    if (type is InterfaceType) {
      final element = type.element;
      if (element is EnumElement) {
        return element.constants
            .map((c) => c.name)
            .whereType<String>()
            .toList();
      }
    }
    return [];
  }

  /// The annotations of [metadata], each with its arguments serialized
  /// ([_serialize]); [className] and [member] name the place for the error an
  /// unserializable argument raises ([UnserializableAnnotationArgument]).
  List<AnnotationData> _readAnnotations(
    Metadata metadata, {
    required String className,
    required String member,
  }) {
    final result = <AnnotationData>[];
    for (final annotation in metadata.annotations) {
      final element = annotation.element;
      if (element == null) continue;

      String? name;
      if (element is ConstructorElement) {
        name = element.enclosingElement.name;
      }

      if (name == null) continue;

      final arguments = <String, Object?>{};
      final value = annotation.computeConstantValue();
      if (value != null) {
        // Use the DartObject's type element to iterate fields
        final typeElement = value.type?.element;
        if (typeElement is InterfaceElement) {
          for (final field in typeElement.fields) {
            final fieldName = field.name;
            if (fieldName == null || field.isStatic || field.isEnumConstant) {
              continue;
            }
            final fieldValue = value.getField(fieldName);
            if (fieldValue != null && !fieldValue.isNull) {
              // `@Form`'s fields are carried in full as `formFields[]`; the
              // lossless entry keeps the empty list it has always written,
              // so the meta (and `modelHash`) does not carry them twice.
              if (name == 'Form' && fieldName == 'fields') {
                arguments[fieldName] = const <Object?>[];
                continue;
              }
              try {
                final dartValue = _serialize(fieldValue, fieldName);
                if (dartValue != null) arguments[fieldName] = dartValue;
              } on _Unserializable catch (x) {
                throw UnserializableAnnotationArgument(
                  className: className,
                  member: member,
                  annotation: name,
                  argument: x.path,
                  reason: x.reason,
                );
              }
            }
          }
        }
      }

      result.add(AnnotationData(name, arguments));
    }
    return result;
  }

  /// [obj], a constant value, as a JSON value: a string, number or boolean
  /// as itself; a `Type` as its class name (`@MapsTo(InformationModel)`); an
  /// enum constant as `EnumType.constant` (`CodeSpecPart.dataAccess`), or its
  /// bare name when [qualifiedEnums] is false (a curated `formFields[]` key);
  /// a list as a list (null elements left out); a map as a JSON object with
  /// string keys; a constant object of a class declared in `tom_specs_core` as
  /// a JSON object of its fields in declaration order, null fields left out
  /// and default values written. Null for a null value.
  ///
  /// Anything else throws [_Unserializable] with [path], the dotted path of
  /// the argument: the caller turns it into a hard error of the run, because
  /// an argument the meta silently lost would reach no runtime.
  Object? _serialize(
    DartObject obj,
    String path, {
    bool qualifiedEnums = true,
  }) {
    if (obj.isNull) return null;
    if (obj.hasKnownValue != true) {
      throw _Unserializable(path, 'its value is not known at compile time');
    }

    final stringVal = obj.toStringValue();
    if (stringVal != null) return stringVal;

    final intVal = obj.toIntValue();
    if (intVal != null) return intVal;

    final boolVal = obj.toBoolValue();
    if (boolVal != null) return boolVal;

    final doubleVal = obj.toDoubleValue();
    if (doubleVal != null) return doubleVal;

    // A Type argument, e.g. @MapsTo(InformationModel), as its class name.
    final typeVal = obj.toTypeValue();
    if (typeVal != null) {
      if (typeVal is InterfaceType) return typeVal.element.name ?? '';
      throw _Unserializable(path, 'a type that is not a class ($typeVal)');
    }

    // An enum constant, e.g. @CodeSpecKind(CodeSpecPart.dataAccess): the
    // constant's `index` maps into the declaration-ordered enum values.
    final type = obj.type;
    if (type is InterfaceType && _isEnumType(type)) {
      final index = obj.getField('index')?.toIntValue();
      final values = _getEnumValues(type);
      if (index != null && index >= 0 && index < values.length) {
        return qualifiedEnums
            ? '${type.element.name ?? ''}.${values[index]}'
            : values[index];
      }
      throw _Unserializable(path, 'an enum constant without its index');
    }

    final listVal = obj.toListValue();
    if (listVal != null) {
      return [
        for (final e in listVal)
          ?_serialize(e, path, qualifiedEnums: qualifiedEnums),
      ];
    }

    final mapVal = obj.toMapValue();
    if (mapVal != null) {
      final out = <String, Object?>{};
      for (final MapEntry(:key, :value) in mapVal.entries) {
        final k = key == null
            ? null
            : _serialize(key, path, qualifiedEnums: qualifiedEnums);
        if (k is! String) {
          throw _Unserializable(path, 'a map key that is not a string ($k)');
        }
        out[k] = value == null
            ? null
            : _serialize(value, '$path.$k', qualifiedEnums: qualifiedEnums);
      }
      return out;
    }

    // A constant object of a tom_specs_core class (a ListRelation, a Field
    // qualifier): its fields in declaration order.
    if (type is InterfaceType && _isTomSpecsCoreClass(type)) {
      final out = <String, Object?>{};
      for (final field in type.element.fields) {
        final fieldName = field.name;
        if (fieldName == null || field.isStatic || field.isEnumConstant) {
          continue;
        }
        final v = obj.getField(fieldName);
        if (v == null || v.isNull) continue;
        final serialized = _serialize(
          v,
          '$path.$fieldName',
          qualifiedEnums: qualifiedEnums,
        );
        if (serialized != null) out[fieldName] = serialized;
      }
      return out;
    }

    throw _Unserializable(
      path,
      type is InterfaceType
          ? 'a ${type.element.name} object, a class not declared in '
                'tom_specs_core'
          : 'a value of type $type',
    );
  }

  /// Whether [type] is a class declared in `package:tom_specs_core`.
  static bool _isTomSpecsCoreClass(InterfaceType type) =>
      type.element.library.uri.toString().startsWith('package:tom_specs_core/');

  /// The `Field` qualifier [name] of [item] as a curated `formFields[]` value
  /// (enum values bare), or null when the field states none.
  Map<String, Object?>? _qualifier(
    DartObject item,
    String name, {
    required String className,
    required String member,
  }) {
    final v = item.getField(name);
    if (v == null || v.isNull) return null;
    try {
      final serialized = _serialize(v, name, qualifiedEnums: false);
      if (serialized is Map<String, Object?>) return serialized;
      throw _Unserializable(name, 'not an object ($serialized)');
    } on _Unserializable catch (x) {
      throw UnserializableAnnotationArgument(
        className: className,
        member: member,
        annotation: 'Field',
        argument: x.path,
        reason: x.reason,
      );
    }
  }

  /// Extracts [FormFieldInfo] entries from a `@Form([Field(...)])` annotation.
  List<FormFieldInfo> _extractFormFields(
    Metadata metadata, {
    required String className,
    required String member,
  }) {
    for (final annotation in metadata.annotations) {
      final element = annotation.element;
      if (element is! ConstructorElement) continue;
      if (element.enclosingElement.name != 'Form') continue;

      final value = annotation.computeConstantValue();
      if (value == null) continue;

      final fieldsList = value.getField('fields');
      if (fieldsList == null) continue;

      final items = fieldsList.toListValue();
      if (items == null) continue;

      final result = <FormFieldInfo>[];
      for (final item in items) {
        final name = item.getField('name')?.toStringValue();
        if (name == null) continue;

        final description = item.getField('description')?.toStringValue() ?? '';
        final required = item.getField('required')?.toBoolValue() ?? false;
        final hint = item.getField('hint')?.toStringValue() ?? '';
        final refersTo =
            item
                .getField('refersTo')
                ?.toListValue()
                ?.map((e) => e.toStringValue())
                .whereType<String>()
                .toList() ??
            const <String>[];
        final countOf =
            item
                .getField('countOf')
                ?.toListValue()
                ?.map((e) => e.toStringValue())
                .whereType<String>()
                .toList() ??
            const <String>[];
        final productOf =
            item
                .getField('productOf')
                ?.toListValue()
                ?.map((e) => e.toStringValue())
                .whereType<String>()
                .toList() ??
            const <String>[];
        final rankOf = item.getField('rankOf')?.toStringValue() ?? '';
        final multiple = item.getField('multiple')?.toBoolValue() ?? false;
        final code = item.getField('code')?.toBoolValue() ?? false;
        final url = item.getField('url')?.toBoolValue() ?? false;
        final multiParagraph =
            item.getField('multiParagraph')?.toBoolValue() ?? false;
        final deprecated = item.getField('deprecated')?.toStringValue() ?? '';
        final where = (className: className, member: '$member/$name');
        final derivedFrom = _qualifier(
          item,
          'derivedFrom',
          className: where.className,
          member: where.member,
        );
        final inverseOf = _qualifier(
          item,
          'inverseOf',
          className: where.className,
          member: where.member,
        );
        final summaryOf = _qualifier(
          item,
          'summaryOf',
          className: where.className,
          member: where.member,
        );

        // Extract type name from the Type literal; resolve enum constant
        // names right here (YRD7) so downstream consumers need no analyzer.
        String typeName = 'String';
        var enumValues = const <String>[];
        var enumValueDocs = const <String, String>{};
        final typeVal = item.getField('type')?.toTypeValue();
        if (typeVal is InterfaceType) {
          typeName = typeVal.element.name ?? 'String';
          if (_isEnumType(typeVal)) {
            enumValues = _getEnumValues(typeVal);
            enumValueDocs = _getEnumValueDocs(typeVal);
          }
        }

        result.add(
          FormFieldInfo(
            name: name,
            typeName: typeName,
            description: description,
            required: required,
            hint: hint,
            enumValues: enumValues,
            enumValueDocs: enumValueDocs,
            refersTo: refersTo,
            countOf: countOf,
            multiple: multiple,
            productOf: productOf,
            rankOf: rankOf,
            code: code,
            url: url,
            multiParagraph: multiParagraph,
            derivedFrom: derivedFrom,
            inverseOf: inverseOf,
            summaryOf: summaryOf,
            deprecated: deprecated,
          ),
        );
      }
      return result;
    }
    return const [];
  }
}
