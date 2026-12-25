/// Emits the generated Rust typed object model (`tom_som_rust_v0`) from a
/// resolved [SpecModel].
///
/// The generated structs are an **editing facade** over the generic
/// `tom_som_rust_runtime` `SpecDocument`: every typed accessor delegates to the
/// path-keyed memory representation, so a typed mutation is visible through the
/// generic path and vice-versa (SOM §6). Each document-root struct performs
/// the **instantiation-time version check** (`som::check_som_model_version`)
/// against the document's authoring stamp (SOM §4.2) and exposes its own
/// generated model version (SOM §4.2).
///
/// This is the Rust counterpart of [SomDartEmitter] / `SomPythonEmitter` /
/// `SomJavaEmitter` / `SomJavaScriptEmitter` / `SomTypeScriptEmitter` /
/// `SomGoEmitter` — the same reachability walk, the same deterministic ordering,
/// the same field-kind mapping. Rust has ownership, `Result`, and reserved
/// keywords, so the surface is idiomatic:
///
///   * each model class becomes a `struct` holding a `som::SomNode`, with an
///     `impl` block of **snake-cased method accessors** (`vision()` /
///     `set_vision(&str)`);
///   * the bound document/path are reached through the held node's `doc()` /
///     `path()` methods — a generated accessor named `doc` or `path` cannot
///     shadow them (it is a method on a different value), so **no name guard is
///     needed** (unlike the Go/TypeScript ports);
///   * Rust **keyword collisions** (`type`, `match`, `move`, `ref`, `self`, …)
///     are resolved with a trailing underscore (`type_`, `match_`, …);
///   * enums become a real `enum` with `as_str` / `from_token`, alongside the
///     module-level `&str` constants and the `parse_<enum>` helper. The stored
///     token is what `as_str` returns, byte-identical across languages;
///     `from_token` answers `None` for a token this model does not declare,
///     which is the same answer the ports with a nullable accessor give;
///   * the version check returns `Result<_, som::SomVersionError>`, so root
///     constructors return `Result<Self, som::SomVersionError>`.
///
/// The generated crate depends on the runtime through a **fixed crate name**
/// (`tom_som_rust_runtime`); the generator wires resolution by writing a
/// `Cargo.toml` with a relative `path` dependency, so the emitted source carries
/// no on-disk path and stays layout-independent / golden-stable.
library;

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'som_emitted_surface.dart';
import 'som_structural_accessors.dart';
import 'spec_object_model_config.dart' show SomLanguage;

/// Generates the `tom_som_rust_v0` crate-root source for a [SpecModel].
class SomRustEmitter {
  /// The resolved object-model graph this emitter walks. It is the same
  /// [SpecModel] the generator decodes back out of `meta/spec_model.meta.json`,
  /// so the emitted source and the committed meta-data can never disagree about
  /// the model, and it also carries the version stamp reported by
  /// [modelVersionString].
  final SpecModel model;

  /// The structural-accessor reflection over [model]. It backs the
  /// reachability walk that decides which classes are emitted at all, and
  /// it is built in the constructor from [model] rather than passed in, so
  /// the two can never describe different graphs.
  final SpecReflection _ref;

  /// The version label of the generated project (`v0`, `v1`, …); names the
  /// `tom_som_<slug>_<label>` output project. It no longer drives the reported
  /// model version — see [modelVersionString].
  final String versionLabel;

  /// The document-root type names to generate. Empty ⇒ every root in the model.
  final List<String> documentRoots;

  /// [model] is the only thing an emitter cannot default: everything else
  /// describes *which slice* of it to emit. [versionLabel] and [documentRoots]
  /// carry the CLI's own defaults — `v0` and "every root" — so a caller that
  /// wants the whole model needs only the positional argument. The
  /// `SpecReflection` used for the reachability walk is derived from [model]
  /// here rather than injected, so the two can never describe different graphs.
  SomRustEmitter(
    this.model, {
    this.versionLabel = 'v0',
    this.documentRoots = const [],
  }) : _ref = SpecReflection(model);

  /// The model version the generated object model reports (SOM §4.2),
  /// `major.minor`, taken from the model's own version stamp (the
  /// `tom_specs_model` project version), not the project [versionLabel] — which
  /// only names the `_vN` output project.
  String get modelVersionString => model.modelVersionString;

  /// The roots to generate, resolved against [documentRoots] (empty ⇒ all).
  List<SpecRoot> get _selectedRoots => somSelectedRoots(model, documentRoots);

  /// Reserved Rust keywords (strict + reserved-for-future). A snake-cased
  /// accessor matching one of these gains a trailing underscore so it stays a
  /// legal identifier. (`self`/`crate`/`super`/`Self` cannot even be raw
  /// identifiers, so the underscore is the only portable escape.)
  static const Set<String> _rustKeywords = {
    'as',
    'break',
    'const',
    'continue',
    'crate',
    'dyn',
    'else',
    'enum',
    'extern',
    'false',
    'fn',
    'for',
    'if',
    'impl',
    'in',
    'let',
    'loop',
    'match',
    'mod',
    'move',
    'mut',
    'pub',
    'ref',
    'return',
    'self',
    'Self',
    'static',
    'struct',
    'super',
    'trait',
    'true',
    'type',
    'unsafe',
    'use',
    'where',
    'while',
    'async',
    'await',
    'union',
    'abstract',
    'become',
    'box',
    'do',
    'final',
    'macro',
    'override',
    'priv',
    'typeof',
    'unsized',
    'virtual',
    'yield',
    'try',
    'gen',
  };

  /// All module-level type names (structs) — model classes plus generated form
  /// structs. Form-struct names are deduped against this set.
  final Set<String> _typeNames = {};

  /// All module-level value-namespace identifiers (enum constants + `parse_`
  /// helpers). Deduped against this set with the smallest numeric suffix.
  final Set<String> _valueNames = {};

  /// Generated form-struct name keyed by `'<className>::<fieldName>'`.
  final Map<String, String> _formNameFor = {};

  /// Generated model-version constant name keyed by root type name.
  final Map<String, String> _modelVersionConst = {};

  /// Generated enum constants keyed by enum type name (allocation order = value
  /// order), and the `parse_<enum>` helper name keyed by enum type name.
  final Map<String, List<_EnumConst>> _enumConsts = {};

  /// The Rust `enum` type emitted for each model enum, keyed by enum name, and
  /// its variant identifiers in value order.
  ///
  /// Rust HAS a sum type, so the vocabulary can be a real one: the accessor
  /// returns `Option<T>` — `None` for a token this model does not declare,
  /// which is the same answer Dart, Python and Java give as null — and
  /// `as_str` hands back the stored token unchanged.
  final Map<String, String> _enumTypeName = {};
  final Map<String, List<String>> _enumVariants = {};
  final Map<String, String> _parseName = {};

  String _allocType(String base) {
    if (_typeNames.add(base)) return base;
    var n = 2;
    while (!_typeNames.add('$base$n')) {
      n++;
    }
    return '$base$n';
  }

  String _allocValue(String base) {
    if (_valueNames.add(base)) return base;
    var n = 2;
    while (!_valueNames.add('${base}_$n')) {
      n++;
    }
    return '${base}_$n';
  }

  /// Builds the complete generated crate root as a single Rust source string.
  String generateLibrary() {
    _typeNames.clear();
    _valueNames.clear();
    _formNameFor.clear();
    _modelVersionConst.clear();
    _enumConsts.clear();
    _enumTypeName.clear();
    _enumVariants.clear();
    _parseName.clear();

    final rootTypes = _selectedRoots.map((r) => r.type).toSet();
    final reachable = _reachableClasses(rootTypes);
    final enums = _reachableEnums(reachable);
    final sortedClasses = reachable.toList()..sort();

    // The generated loader error enum is a fixed crate-level name; a model
    // class with the same name would collide in the type namespace.
    if (reachable.contains('SomLoadError')) {
      throw StateError(
        'model class "SomLoadError" collides with the generated loader '
        'error enum',
      );
    }

    _allocateNames(sortedClasses, enums, rootTypes);

    final buffer = StringBuffer()
      ..writeln(
        '// GENERATED by tom_specs_clitool SomRustEmitter '
        '($versionLabel) — do not edit by hand.',
      )
      ..writeln('//')
      ..writeln(
        '// Typed object-model facade over the generic '
        '`tom_som_rust_runtime` document.',
      )
      ..writeln('//')
      ..writeln(
        '// This file is the crate root; the generator wires the runtime '
        'dependency through a',
      )
      ..writeln(
        '// relative `path` entry in `Cargo.toml`, so the emitted source '
        'carries no on-disk',
      )
      ..writeln(
        '// path of its own. The metadata tree + navigation surfaces '
        '(SOM §7.2/§8) live in the',
      )
      ..writeln('// sibling `src/meta.rs` module (SomRustMetaEmitter).')
      ..writeln('#![allow(dead_code)]')
      ..writeln()
      ..writeln('pub mod meta;')
      ..writeln()
      ..writeln('use tom_som_rust_runtime as som;')
      ..writeln()
      ..write(_emitLoadError())
      ..writeln();

    for (final e in enums) {
      buffer
        ..write(_emitEnum(e))
        ..writeln();
    }

    final formClasses = <_FormClass>[];
    for (final name in sortedClasses) {
      final cls = model.classNamed(name);
      if (cls == null) continue;
      buffer
        ..write(
          _emitClass(
            cls,
            isRoot: rootTypes.contains(name),
            collectForm: (fc) => formClasses.add(fc),
          ),
        )
        ..writeln();
    }
    for (final fc in formClasses..sort((a, b) => a.name.compareTo(b.name))) {
      buffer
        ..write(fc.source)
        ..writeln();
    }
    // Emit with idiomatic 4-space indentation. Indentation is built with tab
    // characters internally; the only tabs in the output are this indentation
    // (any tab inside a token is escaped to the two-char `\t` by [_rustStr]), so
    // folding tabs to four spaces is safe and lossless.
    return buffer.toString().replaceAll('\t', '    ');
  }

  /// Allocates every module-level identifier up front so emission can reference
  /// already-resolved, collision-free names. Order is deterministic (sorted),
  /// so the generated crate is byte-stable across runs.
  void _allocateNames(
    List<String> sortedClasses,
    List<_EnumType> enums,
    Set<String> roots,
  ) {
    // 1. Model class struct names are unique map keys — reserve verbatim.
    for (final n in sortedClasses) {
      _typeNames.add(n);
    }
    // 2. Form-struct type names (unique among themselves *and* model classes).
    for (final n in sortedClasses) {
      final cls = model.classNamed(n);
      if (cls == null) continue;
      for (final f in cls.fields) {
        if (f.kind == SpecFieldKind.form) {
          _formNameFor['$n::${f.name}'] = _allocType(
            '$n${_pascal(f.name)}Form',
          );
        }
      }
    }
    // 3. Enum types (type namespace), then `parse_` helpers and value
    //    constants (value namespace).
    for (final e in enums) {
      _enumTypeName[e.name] = _allocType(e.name);
      final variants = <String>[];
      final used = <String>{};
      var vIdx = 0;
      for (final v in e.values) {
        var ident = _pascal(v);
        if (ident.isEmpty) ident = 'Value$vIdx';
        // Variants live in their enum's own namespace, so they need dedup only
        // against each other.
        var candidate = ident;
        var n = 2;
        while (!used.add(candidate)) {
          candidate = '$ident$n';
          n++;
        }
        variants.add(candidate);
        vIdx++;
      }
      _enumVariants[e.name] = variants;
      _parseName[e.name] = _allocValue('parse_${_snake(e.name)}');
      final consts = <_EnumConst>[];
      final prefix = _screamingSnake(e.name);
      var idx = 0;
      for (final v in e.values) {
        final tail = _screamingSnake(v);
        var ident = tail.isEmpty ? '${prefix}_VALUE_$idx' : '${prefix}_$tail';
        consts.add(_EnumConst(_allocValue(ident), v));
        idx++;
      }
      _enumConsts[e.name] = consts;
    }
    // 4. Per-root model-version constants (value namespace).
    for (final n in sortedClasses) {
      if (roots.contains(n)) {
        _modelVersionConst[n] = _allocValue(
          '${_screamingSnake(n)}_MODEL_VERSION',
        );
      }
    }
  }

  // --- reachability -------------------------------------------------------

  Set<String> _reachableClasses(Set<String> rootTypes) =>
      somReachableClasses(model, rootTypes);

  /// The distinct enum types referenced by reachable classes, with their values.
  /// The reachable enums, mapped onto this emitter's own [_EnumType].
  ///
  /// The *rule* — which enums a facade must declare — lives once in
  /// [somReachableEnums], shared by every facade emitter: it collects the
  /// enum-typed `@Form` fields, where the model declares its enums, and not
  /// only `SpecFieldKind.enumValue` fields, of which the model declares none.
  List<_EnumType> _reachableEnums(Set<String> reachable) => [
    for (final e in somReachableEnums(model, reachable))
      _EnumType(e.name, e.values, e.docs),
  ];

  // --- emit ---------------------------------------------------------------

  /// Renders a constant's model documentation above it as a `///` doc comment,
  /// so `cargo doc` carries it the way the Dart reference carries it.
  void _writeConstDoc(StringBuffer b, String? doc, {String indent = ''}) {
    if (doc == null || doc.trim().isEmpty) return;
    for (final line in doc.trimRight().split('\n')) {
      b.writeln(line.isEmpty ? '$indent///' : '$indent/// $line');
    }
  }

  String _emitEnum(_EnumType e) {
    final consts = _enumConsts[e.name] ?? const <_EnumConst>[];
    final parse = _parseName[e.name] ?? 'parse_${_snake(e.name)}';
    final b = StringBuffer()
      ..writeln(
        '/// Generated enum constants for `${e.name}` values. The stored '
        'token is byte-',
      )
      ..writeln(
        '/// identical across every language port, so documents stay '
        'cross-compatible.',
      );
    for (final c in consts) {
      _writeConstDoc(b, e.docs[c.token]);
      b.writeln('pub const ${c.ident}: &str = "${_rustStr(c.token)}";');
    }
    if (consts.isNotEmpty) b.writeln();

    // The nominal type. The constants above stay: they are the tokens as data,
    // which is what a caller comparing raw strings still wants, and removing
    // them would be a breaking change for no gain here.
    final type = _enumTypeName[e.name] ?? e.name;
    final variants = _enumVariants[e.name] ?? const <String>[];
    if (variants.isNotEmpty) {
      b
        ..writeln('/// $type is the generated enum for `${e.name}` values.')
        ..writeln('///')
        ..writeln(
          '/// The stored token is what [$type::as_str] returns, byte-identical '
          'across every',
        )
        ..writeln(
          '/// language port, so typing an accessor cannot make a document '
          'written here',
        )
        ..writeln('/// unreadable elsewhere.')
        ..writeln('#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]')
        ..writeln('pub enum $type {');
      for (var i = 0; i < variants.length; i++) {
        _writeConstDoc(b, e.docs[e.values[i]], indent: '\t');
        b.writeln('\t${variants[i]},');
      }
      b
        ..writeln('}')
        ..writeln()
        ..writeln('impl $type {')
        ..writeln('\t/// The stored token for this value.')
        ..writeln("\tpub fn as_str(&self) -> &'static str {")
        ..writeln('\t\tmatch self {');
      for (var i = 0; i < variants.length; i++) {
        b.writeln('\t\t\t$type::${variants[i]} => "${_rustStr(e.values[i])}",');
      }
      b
        ..writeln('\t\t}')
        ..writeln('\t}')
        ..writeln()
        ..writeln(
          '\t/// The value whose stored token is `token`, or `None` when the '
          'token is not',
        )
        ..writeln(
          '\t/// one this model declares — never a guess, and the same answer '
          'the ports',
        )
        ..writeln('\t/// with a nullable accessor give as null.')
        ..writeln('\tpub fn from_token(token: &str) -> Option<Self> {')
        ..writeln('\t\tmatch token {');
      for (var i = 0; i < variants.length; i++) {
        b.writeln(
          '\t\t\t"${_rustStr(e.values[i])}" => Some($type::${variants[i]}),',
        );
      }
      b
        ..writeln('\t\t\t_ => None,')
        ..writeln('\t\t}')
        ..writeln('\t}')
        ..writeln('}')
        ..writeln();
    }

    b
      ..writeln(
        '/// $parse returns token when it is a known ${e.name} '
        'value, else "".',
      )
      ..writeln('pub fn $parse(token: &str) -> String {');
    if (consts.isEmpty) {
      b.writeln('\tString::new()');
    } else {
      b.writeln('\tmatch token {');
      b.writeln(
        '\t\t${consts.map((c) => c.ident).join(' | ')} => '
        'token.to_string(),',
      );
      b.writeln('\t\t_ => String::new(),');
      b.writeln('\t}');
    }
    b.writeln('}');
    return b.toString();
  }

  String _emitClass(
    SpecClass cls, {
    required bool isRoot,
    required void Function(_FormClass) collectForm,
  }) {
    final b = StringBuffer();
    _writeDoc(b, cls.doc);
    b
      ..writeln('pub struct ${cls.name} {')
      ..writeln('\tpub node: som::SomNode,')
      ..writeln('}')
      ..writeln();

    if (isRoot) {
      final root = model.roots.firstWhere((r) => r.type == cls.name);
      final seg = _ref.rootSegment(root);
      final mvConst =
          _modelVersionConst[cls.name] ??
          '${_screamingSnake(cls.name)}_MODEL_VERSION';
      b
        ..writeln(
          '/// $mvConst is the model version this object '
          'model was generated against (SOM §4.2).',
        )
        ..writeln('pub const $mvConst: &str = "$modelVersionString";')
        ..writeln()
        ..writeln('impl ${cls.name} {')
        ..writeln(
          '\t/// Creates the typed facade at the document root and '
          'verifies the',
        )
        ..writeln(
          "\t/// document's authoring `document_version` is editable "
          '(SOM §4.2). A non-editable',
        )
        ..writeln('\t/// stamp yields a `som::SomVersionError`.')
        ..writeln(
          '\tpub fn new(doc: som::DocRef, document_version: &str) '
          '-> Result<${cls.name}, som::SomVersionError> {',
        )
        ..writeln(
          '\t\tsom::check_som_model_version($mvConst, '
          'document_version)?;',
        )
        ..writeln(
          '\t\tOk(${cls.name} { node: som::SomNode::new(doc, '
          '"${_rustStr(seg)}".to_string()) })',
        )
        ..writeln('\t}')
        ..writeln()
        ..writeln(
          "\t/// Returns this object model's own model version "
          '(major.minor), per SOM §4.2.',
        )
        ..writeln('\tpub fn object_model_version(&self) -> &\'static str {')
        ..writeln('\t\t$mvConst')
        ..writeln('\t}')
        ..writeln()
        ..writeln(
          '\t/// Classifies whether a document authored under '
          '`document_version` is',
        )
        ..writeln(
          '\t/// editable by this object model **without erroring** '
          '(SOM §21) — the',
        )
        ..writeln(
          "\t/// non-erroring companion to the constructor's SOM §4.2 check, "
          'so a read-only',
        )
        ..writeln(
          '\t/// viewer can branch instead of handling a '
          '`som::SomVersionError`.',
        )
        ..writeln(
          '\tpub fn editability_for(document_version: &str) '
          '-> som::SomEditability {',
        )
        ..writeln('\t\tsom::som_editability_for($mvConst, document_version)')
        ..writeln('\t}')
        ..writeln()
        ..writeln(
          '\t/// Loads a `*.tomspecs.yaml` document and returns the '
          'typed root with the',
        )
        ..writeln(
          "\t/// document's authoring stamp already applied (SOM §21) "
          '— one call for',
        )
        ..writeln(
          '\t/// the former decode → load_json → thread-'
          '`document_version` sequence.',
        )
        ..writeln(
          '\t/// Decoding is metadata-driven (SOM §7.2): the generated tree '
          'from `meta` guides',
        )
        ..writeln('\t/// the tree-based codec.')
        ..writeln(
          '\tpub fn load_yaml(yaml: &str) '
          '-> Result<${cls.name}, SomLoadError> {',
        )
        ..writeln('\t\tlet tree = meta::${_snake(cls.name)}_meta_tree();')
        ..writeln(
          '\t\tlet doc = som::SpecDocument::from_yaml(yaml, &tree)'
          '.map_err(SomLoadError::Yaml)?;',
        )
        ..writeln('\t\tlet version = doc.model_version.clone();')
        ..writeln(
          '\t\t${cls.name}::new(som::doc_ref(doc), &version)'
          '.map_err(SomLoadError::Version)',
        )
        ..writeln('\t}')
        ..writeln()
        ..writeln(
          '\t/// Loads a `*.tomspecs.yaml` document from the file at '
          '`path` — the file',
        )
        ..writeln('\t/// companion to [`${cls.name}::load_yaml`].')
        ..writeln(
          '\tpub fn load_file(path: &str) '
          '-> Result<${cls.name}, SomLoadError> {',
        )
        ..writeln('\t\tlet tree = meta::${_snake(cls.name)}_meta_tree();')
        ..writeln(
          '\t\tlet doc = som::SpecDocument::from_file(path, &tree)'
          '.map_err(SomLoadError::Yaml)?;',
        )
        ..writeln('\t\tlet version = doc.model_version.clone();')
        ..writeln(
          '\t\t${cls.name}::new(som::doc_ref(doc), &version)'
          '.map_err(SomLoadError::Version)',
        )
        ..writeln('\t}');
    } else {
      b
        ..writeln('impl ${cls.name} {')
        ..writeln('\t/// Binds a ${cls.name} facade to a document and a path.')
        ..writeln(
          '\tpub fn new(doc: som::DocRef, path: String) '
          '-> ${cls.name} {',
        )
        ..writeln('\t\t${cls.name} { node: som::SomNode::new(doc, path) }')
        ..writeln('\t}');
    }

    // SOM §21: a per-type `can_have_content` structural predicate answering
    // "does this section TYPE declare the standard `content` text leaf?" — can
    // this section hold body text? — without probing the document. Rust facades
    // do not inherit a base node, so — mirroring the per-type `editability_for`
    // emission (SOM §21) — it is emitted on every generated type as a literal
    // boolean (`true` for content-bearing types, `false` otherwise).
    _emitCanHaveContent(b, _hasContentLeaf(cls));

    final usedAcc = <String>{};
    for (final f in cls.fields) {
      b.writeln();
      _writeField(b, cls.name, f, usedAcc, collectForm);
    }
    b.writeln('}');
    return b.toString();
  }

  /// Whether [cls] declares the standard `content` text leaf — the structural
  /// signal that its generated facade carries a `.content` accessor, so
  /// `can_have_content` is `true` (SOM §21). Same predicate as the Dart port's
  /// `_hasContentLeaf`.
  /// A `@Unused()` on the member does **not** make this `false`: that
  /// annotation says no prose is *expected* (`tom_specs_model_rules.md`
  /// §5.6), not that the slot is absent.
  bool _hasContentLeaf(SpecClass cls) => cls.fields.any(
    (f) => f.name == 'content' && f.kind == SpecFieldKind.content,
  );

  /// Emits the per-type `can_have_content` structural predicate (SOM §21),
  /// returning the literal [value] — `true` for a type carrying a `content`
  /// leaf, `false` for one that declares none. Since
  /// `tom_specs_model_rules.md` §10.2 requires `content: String?` on every
  /// section class, every emitted type currently takes the `true` branch.
  /// Mirrors the per-type `editability_for` emission
  /// (SOM §21): Rust facades hold a `som::SomNode` but do not inherit from it,
  /// so the predicate is a compile-time constant baked onto each generated type
  /// rather than a base-node override.
  void _emitCanHaveContent(StringBuffer b, bool value) {
    b
      ..writeln()
      ..writeln(
        '\t/// Whether this section **type** declares the standard '
        '`content` text leaf',
      )
      ..writeln(
        '\t/// (SOM §21) — a **structural** predicate answering "can '
        'this section hold',
      )
      ..writeln(
        '\t/// body text?" as a compile-time constant, without probing '
        'the document.',
      )
      ..writeln('\tpub fn can_have_content(&self) -> bool {')
      ..writeln('\t\t$value')
      ..writeln('\t}');
  }

  void _writeField(
    StringBuffer b,
    String owner,
    SpecField f,
    Set<String> usedAcc,
    void Function(_FormClass) collectForm,
  ) {
    final seg = _ref.fieldSegment(f);
    final acc = _allocAccessor(usedAcc, f.name);
    switch (f.kind) {
      case SpecFieldKind.content:
      case SpecFieldKind.scalar:
        _emitStringProperty(b, acc, seg, f.doc);
        break;
      case SpecFieldKind.enumValue:
        if (f.enumType == null) {
          _emitStringProperty(b, acc, seg, f.doc);
        } else {
          final parse =
              _parseName[f.enumType!] ?? 'parse_${_snake(f.enumType!)}';
          _writeComment(b, f.doc);
          b
            ..writeln('\tpub fn $acc(&self) -> String {')
            ..writeln(
              '\t\t$parse(&self.node.doc().borrow().content_or'
              '(&${_childPath(seg)}))',
            )
            ..writeln('\t}')
            ..writeln()
            ..writeln('\tpub fn set_$acc(&self, value: &str) {')
            ..writeln('\t\tlet path = ${_childPath(seg)};')
            ..writeln(
              '\t\tself.node.doc().borrow_mut().set_content'
              '(&path, value);',
            )
            ..writeln('\t}');
        }
        break;
      case SpecFieldKind.complex:
      case SpecFieldKind.section:
        final target = f.type;
        if (target == null) {
          // No resolvable target type ⇒ no accessor is emitted. A `///` doc
          // comment with nothing to document is a hard error in Rust (E0584),
          // so the field's doc is rendered as a plain `//` comment instead.
          _writePlainComment(b, f.doc);
          b.writeln('\t// (skipped: ${f.name} has no target type)');
        } else {
          _writeComment(b, f.doc);
          b
            ..writeln('\tpub fn $acc(&self) -> $target {')
            ..writeln('\t\t$target::new(self.node.doc(), ${_childPath(seg)})')
            ..writeln('\t}');
        }
        break;
      case SpecFieldKind.list:
        _writeComment(b, f.doc);
        final pat = '"${_rustStr(f.sectionIdPattern ?? '')}".to_string()';
        if (f.elementIsComplex && f.elementType != null) {
          final et = f.elementType!;
          b
            ..writeln('\tpub fn $acc(&self) -> som::SomList<$et> {')
            ..writeln('\t\tsom::SomList::new(')
            ..writeln('\t\t\tself.node.doc(),')
            ..writeln('\t\t\t${_childPath(seg)},')
            ..writeln('\t\t\tBox::new($et::new),')
            ..writeln('\t\t\t$pat,')
            ..writeln('\t\t)')
            ..writeln('\t}');
        } else {
          b
            ..writeln('\tpub fn $acc(&self) -> som::SomList<som::SomScalar> {')
            ..writeln('\t\tsom::SomList::new(')
            ..writeln('\t\t\tself.node.doc(),')
            ..writeln('\t\t\t${_childPath(seg)},')
            ..writeln('\t\t\tBox::new(som::SomScalar::new),')
            ..writeln('\t\t\t$pat,')
            ..writeln('\t\t)')
            ..writeln('\t}');
        }
        break;
      case SpecFieldKind.form:
        final formName =
            _formNameFor['$owner::${f.name}'] ?? '$owner${_pascal(f.name)}Form';
        collectForm(_FormClass(formName, _emitFormClass(formName, f)));
        _writeComment(b, f.doc);
        b
          ..writeln('\tpub fn $acc(&self) -> $formName {')
          ..writeln('\t\t$formName::new(self.node.doc(), ${_childPath(seg)})')
          ..writeln('\t}');
        break;
    }
  }

  void _emitStringProperty(
    StringBuffer b,
    String name,
    String seg,
    String? doc,
  ) {
    _writeComment(b, doc);
    b
      ..writeln('\tpub fn $name(&self) -> String {')
      ..writeln('\t\tself.node.doc().borrow().content_or(&${_childPath(seg)})')
      ..writeln('\t}')
      ..writeln()
      ..writeln('\tpub fn set_$name(&self, value: &str) {')
      ..writeln('\t\tlet path = ${_childPath(seg)};')
      ..writeln('\t\tself.node.doc().borrow_mut().set_content(&path, value);')
      ..writeln('\t}');
  }

  /// Emits the typed **section class** for a `@Form` field: the section's
  /// own `content` text FIRST, then one correctly-typed member per `@Form`
  /// `Field(name, Type, …)` entry, in declaration order. A member's declared
  /// scalar type (`int` → `Option<i64>`, `double`/`num` → `Option<f64>`, `bool`
  /// → `Option<bool>`) becomes its parsed Rust return type; any non-primitive
  /// (enums, `List`, …) falls back to `String`. Members read/write through the
  /// generic form store, so the on-disk markdown format and the conformance
  /// golden stay byte-identical.
  String _emitFormClass(String name, SpecField f) {
    final hasContentMember = f.formFields.any((ff) => ff.name == 'content');
    final b = StringBuffer()
      ..writeln(
        '/// $name is the generated section facade for the `${f.name}` '
        '@Form section: its own',
      )
      ..writeln('/// content text followed by one typed member per form field.')
      ..writeln('pub struct $name {')
      ..writeln('\tpub node: som::SomNode,')
      ..writeln('}')
      ..writeln()
      ..writeln('impl $name {')
      ..writeln('\t/// Binds a $name facade to a document and a path.')
      ..writeln('\tpub fn new(doc: som::DocRef, path: String) -> $name {')
      ..writeln('\t\t$name { node: som::SomNode::new(doc, path) }')
      ..writeln('\t}');
    // A @Form section holds body text before its form fields, so it can have
    // content (SOM §21 analogue).
    _emitCanHaveContent(b, true);
    final usedAcc = <String>{};
    if (!hasContentMember) {
      usedAcc
        ..add('content')
        ..add('set_content');
      b
        ..writeln()
        ..writeln(
          "\t/// The section's own free-text content, before the form "
          'fields.',
        )
        ..writeln('\tpub fn content(&self) -> String {')
        ..writeln('\t\tself.node.doc().borrow().content_or(self.node.path())')
        ..writeln('\t}')
        ..writeln()
        ..writeln('\tpub fn set_content(&self, value: &str) {')
        ..writeln('\t\tlet path = self.node.path().to_string();')
        ..writeln('\t\tself.node.doc().borrow_mut().set_content(&path, value);')
        ..writeln('\t}');
    }
    for (final ff in f.formFields) {
      _writeFormMember(b, usedAcc, ff);
    }
    b.writeln('}');
    return b.toString();
  }

  /// Emits a single typed `@Form` member accessor pair backed by the generic
  /// form store, so the on-disk format and the generic reading are unchanged;
  /// only the Rust return type mirrors the declared form-field type.
  void _writeFormMember(StringBuffer b, Set<String> usedAcc, FormFieldSpec ff) {
    final field = '"${_rustStr(ff.name)}"';
    final acc = _allocAccessor(usedAcc, ff.name);
    b.writeln();
    // An enum-valued form member returns the generated enum rather than its
    // token. The STORED value is unchanged — the setter writes `as_str()` —
    // so typing the accessor cannot make a document written here unreadable
    // elsewhere; `None` means the stored token is not one this model declares.
    if (ff.enumValues.isNotEmpty) {
      final etype = _enumTypeName[somScalarBaseName(ff.type)];
      if (etype != null) {
        b
          ..writeln('\tpub fn $acc(&self) -> Option<$etype> {')
          ..writeln(
            '\t\t$etype::from_token(&self.node.doc().borrow()'
            '.form_field_or(self.node.path(), $field))',
          )
          ..writeln('\t}')
          ..writeln()
          ..writeln('\tpub fn set_$acc(&self, value: Option<$etype>) {')
          ..writeln('\t\tlet path = self.node.path().to_string();')
          ..writeln(
            '\t\tlet text = match value { Some(v) => v.as_str(), '
            'None => "" };',
          )
          ..writeln(
            '\t\tself.node.doc().borrow_mut().set_form_field'
            '(&path, $field, text);',
          )
          ..writeln('\t}');
        return;
      }
    }
    switch (_scalarType(ff.type)) {
      case 'int':
        b
          ..writeln('\tpub fn $acc(&self) -> Option<i64> {')
          ..writeln(
            '\t\tlet v = self.node.doc().borrow().form_field_or'
            '(self.node.path(), $field);',
          )
          ..writeln(
            '\t\tif v.is_empty() { None } else { v.parse::<i64>().ok() }',
          )
          ..writeln('\t}')
          ..writeln()
          ..writeln('\tpub fn set_$acc(&self, value: Option<i64>) {')
          ..writeln('\t\tlet path = self.node.path().to_string();')
          ..writeln(
            '\t\tlet text = match value { Some(v) => v.to_string(), '
            'None => String::new() };',
          )
          ..writeln(
            '\t\tself.node.doc().borrow_mut().set_form_field'
            '(&path, $field, &text);',
          )
          ..writeln('\t}');
      case 'double':
      case 'num':
        b
          ..writeln('\tpub fn $acc(&self) -> Option<f64> {')
          ..writeln(
            '\t\tlet v = self.node.doc().borrow().form_field_or'
            '(self.node.path(), $field);',
          )
          ..writeln(
            '\t\tif v.is_empty() { None } else { v.parse::<f64>().ok() }',
          )
          ..writeln('\t}')
          ..writeln()
          ..writeln('\tpub fn set_$acc(&self, value: Option<f64>) {')
          ..writeln('\t\tlet path = self.node.path().to_string();')
          ..writeln(
            '\t\tlet text = match value { Some(v) => v.to_string(), '
            'None => String::new() };',
          )
          ..writeln(
            '\t\tself.node.doc().borrow_mut().set_form_field'
            '(&path, $field, &text);',
          )
          ..writeln('\t}');
      case 'bool':
        b
          ..writeln('\tpub fn $acc(&self) -> Option<bool> {')
          ..writeln(
            '\t\tlet v = self.node.doc().borrow().form_field_or'
            '(self.node.path(), $field);',
          )
          ..writeln('\t\tif v.is_empty() { None } else { Some(v == "true") }')
          ..writeln('\t}')
          ..writeln()
          ..writeln('\tpub fn set_$acc(&self, value: Option<bool>) {')
          ..writeln('\t\tlet path = self.node.path().to_string();')
          ..writeln(
            '\t\tlet text = match value { Some(true) => '
            '"true".to_string(), Some(false) => "false".to_string(), '
            'None => String::new() };',
          )
          ..writeln(
            '\t\tself.node.doc().borrow_mut().set_form_field'
            '(&path, $field, &text);',
          )
          ..writeln('\t}');
      default:
        b
          ..writeln('\tpub fn $acc(&self) -> String {')
          ..writeln(
            '\t\tself.node.doc().borrow().form_field_or'
            '(self.node.path(), $field)',
          )
          ..writeln('\t}')
          ..writeln()
          ..writeln('\tpub fn set_$acc(&self, value: &str) {')
          ..writeln('\t\tlet path = self.node.path().to_string();')
          ..writeln(
            '\t\tself.node.doc().borrow_mut().set_form_field'
            '(&path, $field, value);',
          )
          ..writeln('\t}');
    }
  }

  /// Maps a `@Form` field's declared type name to the primitive scalar kind the
  /// facade should expose, or `'String'` for any non-primitive (enums, `List`,
  /// unresolved types) so the generated code always round-trips as text.
  static String _scalarType(String typeName) {
    final base = typeName.endsWith('?')
        ? typeName.substring(0, typeName.length - 1)
        : typeName;
    switch (base) {
      case 'int':
      case 'double':
      case 'num':
      case 'bool':
        return base;
      default:
        return 'String';
    }
  }

  /// Emits the generated loader error enum: the tree-based codec fails
  /// with a `som::SpecYamlError` while the SOM §4.2 version check fails with a
  /// `som::SomVersionError`, so the one-call loaders surface both through a
  /// single crate-level sum type.
  String _emitLoadError() {
    final b = StringBuffer()
      ..writeln(
        '/// Error surfaced by the generated one-call loaders '
        '(`load_yaml` / `load_file`):',
      )
      ..writeln(
        '/// either the metadata-driven decode failed '
        '(`som::SpecYamlError`) or the',
      )
      ..writeln(
        "/// document's authoring stamp is not editable by this object "
        'model',
      )
      ..writeln('/// (`som::SomVersionError`, SOM §4.2).')
      ..writeln('#[derive(Debug)]')
      ..writeln('pub enum SomLoadError {')
      ..writeln('\tYaml(som::SpecYamlError),')
      ..writeln('\tVersion(som::SomVersionError),')
      ..writeln('}')
      ..writeln()
      ..writeln('impl std::fmt::Display for SomLoadError {')
      ..writeln(
        '\tfn fmt(&self, f: &mut std::fmt::Formatter<\'_>) '
        '-> std::fmt::Result {',
      )
      ..writeln('\t\tmatch self {')
      ..writeln('\t\t\tSomLoadError::Yaml(e) => write!(f, "{}", e),')
      ..writeln('\t\t\tSomLoadError::Version(e) => write!(f, "{}", e),')
      ..writeln('\t\t}')
      ..writeln('\t}')
      ..writeln('}')
      ..writeln()
      ..writeln('impl std::error::Error for SomLoadError {}');
    return b.toString();
  }

  /// The child-path expression for a section segment: a `format!` with the
  /// segment passed as an argument (not interpolated into the template), so
  /// `{`/`}` in a segment can never break the format string.
  String _childPath(String seg) =>
      'format!("{}/{}", self.node.path(), "${_rustStr(seg)}")';

  /// Emits a doc block as `///` line comments at module/item level.
  void _writeDoc(StringBuffer b, String? doc) {
    if (doc == null || doc.trim().isEmpty) return;
    for (final line in doc.trimRight().split('\n')) {
      final text = line.trimRight();
      b.writeln(text.isEmpty ? '///' : '/// $text');
    }
  }

  /// Emits a field's doc as `///` comment lines (indented one tab) above its
  /// accessor.
  void _writeComment(StringBuffer b, String? doc) {
    if (doc == null || doc.trim().isEmpty) return;
    for (final line in doc.trimRight().split('\n')) {
      final text = line.trimRight();
      b.writeln(text.isEmpty ? '\t///' : '\t/// $text');
    }
  }

  /// Emits a field's doc as plain `//` comment lines (indented one tab). Used
  /// where no documentable item follows (a `///` doc comment with nothing to
  /// document is rejected by `rustc`, E0584).
  void _writePlainComment(StringBuffer b, String? doc) {
    if (doc == null || doc.trim().isEmpty) return;
    for (final line in doc.trimRight().split('\n')) {
      final text = line.trimRight();
      b.writeln(text.isEmpty ? '\t//' : '\t// $text');
    }
  }

  /// Escapes a value for a double-quoted Rust string literal.
  String _rustStr(String s) => s
      .replaceAll('\\', '\\\\')
      .replaceAll('"', '\\"')
      .replaceAll('\n', '\\n')
      .replaceAll('\r', '\\r')
      .replaceAll('\t', '\\t');

  /// The structural accessors a generated method must not take — empty for
  /// Rust, because the generated struct *composes* the node (`pub node:
  /// SomNode`) rather than inheriting it, so nothing can be shadowed. Read from
  /// the shared table rather than hard-coded as `{}`, so that if the structural
  /// surface ever moves onto the generated impl the guard is already wired.
  static final Set<String> _structural = somReservedAccessorNames(
    SomLanguage.rust,
  );

  /// Allocates a unique snake-cased accessor base name for [name] within
  /// [used]. Rust keywords and reserved structural names gain a trailing
  /// underscore; both the getter base and its `set_<base>` setter form are
  /// reserved so they never collide across fields.
  String _allocAccessor(Set<String> used, String name) {
    var base = _snake(name);
    if (base.isEmpty) base = 'field';
    if (_rustKeywords.contains(base) || _structural.contains(base)) {
      base = '${base}_';
    }
    var cand = base;
    var n = 2;
    while (used.contains(cand) || used.contains('set_$cand')) {
      cand = '${base}_$n';
      n++;
    }
    used.add(cand);
    used.add('set_$cand');
    return cand;
  }

  String _pascal(String s) {
    final parts = s.split(RegExp(r'[_\s]+')).where((p) => p.isNotEmpty);
    return parts.map((p) => p[0].toUpperCase() + p.substring(1)).join();
  }

  /// snake_cases an identifier: splits camelCase/PascalCase boundaries and
  /// separators, lowercases, collapses runs of `_`.
  String _snake(String s) {
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final c = s[i];
      if (c == '_' || c == ' ' || c == '-') {
        buf.write('_');
        continue;
      }
      final isUpper = _isUpper(c);
      if (isUpper && i > 0) {
        final prev = s[i - 1];
        if (_isLower(prev) || _isDigit(prev)) buf.write('_');
      }
      buf.write(c.toLowerCase());
    }
    var out = buf.toString().replaceAll(RegExp(r'_+'), '_');
    out = out.replaceAll(RegExp(r'^_+|_+$'), '');
    return out;
  }

  String _screamingSnake(String s) => _snake(s).toUpperCase();

  bool _isUpper(String c) => c.toUpperCase() == c && c.toLowerCase() != c;
  bool _isLower(String c) => c.toLowerCase() == c && c.toUpperCase() != c;
  bool _isDigit(String c) => c.codeUnitAt(0) >= 0x30 && c.codeUnitAt(0) <= 0x39;
}

class _EnumType {
  /// The model's enum type name. Rust has no enum *type* here — the name is
  /// screaming-snake-cased into the shared prefix of the emitted `&str`
  /// constants and snake-cased into the `parse_<enum>` helper's name.
  final String name;

  /// The declared member names, in model declaration order. Order is
  /// load-bearing: a member whose name screaming-snake-cases to the empty
  /// string falls back to a positional `_VALUE_<i>` identifier, so reordering
  /// the model would rename constants rather than merely reorder them.
  final List<String> values;

  /// Each constant's model doc comment, keyed by constant name; a constant
  /// with no comment is absent.
  ///
  /// [values] alone says which tokens are legal, which for a closed vocabulary
  /// is the smaller half of the question — the author's choice is between
  /// adjacent constants, and what separates them lives only here.
  final Map<String, String> docs;

  _EnumType(this.name, this.values, [this.docs = const {}]);
}

class _EnumConst {
  /// The allocated Rust constant identifier. It has already been through the
  /// crate-wide value-namespace allocator, so it is collision-free and can be
  /// emitted verbatim without a further uniqueness check.
  final String ident;

  /// The value stored in the document — the model's member name, unaltered.
  /// It is deliberately *not* derived from [ident]: the token is byte-identical
  /// across every language port, which is what keeps documents readable by all
  /// of them, so it must never be re-cased to match the Rust identifier.
  final String token;
  _EnumConst(this.ident, this.token);
}

class _FormClass {
  /// The allocated `<Owner><Field>Form` name of the generated section struct
  /// for one `@Form` field (SOM §11.4). Allocated through the crate-wide type
  /// allocator, so it is unique against model structs and other form structs
  /// alike.
  final String name;

  /// The complete generated `struct` + `impl` text. A form struct is
  /// discovered from the accessor that returns it but cannot be nested inside
  /// the owner's `impl`, so it is collected during the walk and written at
  /// module level afterwards.
  final String source;
  _FormClass(this.name, this.source);
}
