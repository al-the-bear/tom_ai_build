/// Runs the full `v0` Spec-Object-Model generation for **Rust** and writes the
/// committed artefact tree (SOM §4.3): the `tom_som_rust_<label>` crate (a
/// `Cargo.toml` + the generated typed crate root `src/lib.rs`), the lossless
/// object-model **meta-data file**, and the **DocSpecs schemas**.
///
/// This is the Rust counterpart of `som_generator.dart` /
/// `som_python_generator.dart` / `som_java_generator.dart` /
/// `som_javascript_generator.dart` / `som_typescript_generator.dart` /
/// `som_go_generator.dart` (som_multiplatform_spec_model.md §10). The **meta-data file and the
/// DocSpecs schemas are language-agnostic**, so this reuses the exact same
/// [ModelJsonExporter] + [DocSpecsSchemaGenerator] the other paths use
/// (byte-identical across languages); only the typed source emitter
/// ([SomRustEmitter]) and the crate manifest differ. Generation is deterministic
/// and idempotency-stabilised (the wall-clock `generatedAt` is overridden with
/// the model build instant), so re-running over an unchanged model is a
/// byte-for-byte no-op.
///
/// Like the statically-compiled Java/TypeScript/Go paths, the generated Rust
/// source depends on the runtime through a **fixed crate name**
/// (`tom_som_rust_runtime`); this generator wires resolution by writing a
/// `Cargo.toml` with a relative **`path` dependency** on the runtime, so the
/// emitted source carries no on-disk path and stays layout-independent /
/// golden-stable.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'analyzer_bootstrap.dart';
import 'docspecs_schema_generator.dart';
import 'model_json_exporter.dart';
import 'model_reader.dart';
import 'packaging.dart' show packageVersionFromModel;
import 'som_emitted_surface.dart';
import 'som_rust_emitter.dart';
import 'som_rust_meta_emitter.dart';
import 'spec_model_meta_validator.dart';

/// The committed paths and counts produced by the Rust generator.
class SomRustGenerationResult {
  /// Every field is required: this is the *complete* record of one run, so a
  /// caller can report and check the written crate without re-walking it.
  /// There is no partial success — [writeSomRustProject] either throws or
  /// returns a fully populated result.
  SomRustGenerationResult({
    required this.outputRoot,
    required this.cargoTomlPath,
    required this.libPath,
    required this.metaModulePath,
    required this.metaJsonPath,
    required this.schemaPaths,
    required this.emittedClassCount,
    required this.emittedRootCount,
    required this.modelVersion,
    required this.modelLabel,
  });

  /// The created `tom_som_rust_<label>` crate directory. Every other path in
  /// this result lies underneath it.
  final String outputRoot;

  /// The written `Cargo.toml`. It declares `tom_som_rust_runtime` in both
  /// `[dependencies]` and `[dev-dependencies]` (a crate's regular dependencies
  /// are not in scope by name for its integration tests) and gives each a
  /// relative `path` *and* a `version`, because `cargo package` rejects a
  /// dependency without one.
  final String cargoTomlPath;

  /// The generated typed crate root, `src/lib.rs`. It declares `pub mod meta;`,
  /// so [metaModulePath] must exist beside it or the crate does not compile —
  /// the two files are written as a pair, never independently.
  final String libPath;

  /// The generated metadata module (`src/meta.rs`): populated SOM §7.2 metadata
  /// trees plus the dot-notation and ID-tree navigation surfaces (SOM §8).
  final String metaModulePath;

  /// The lossless object-model graph, `meta/spec_model.meta.json` (SOM §5.3).
  /// It is validated by `validateSpecModelMeta` *before* it is written, so a
  /// path returned here always names a file that passed validation. Being
  /// language-agnostic, it is byte-identical to the Dart/Python/Go path's.
  final String metaJsonPath;

  /// One written `*.docspecs-schema.yaml` per `@Document` root (SOM §5.4), in
  /// the order `DocSpecsSchemaGenerator.writeSchemaTree` produced them. Also
  /// language-agnostic: identical to what every other language path writes.
  ///
  /// **Written for every `@Document` root, filter or no filter** — schemas
  /// are selection-agnostic by design, so this list is the one place a
  /// narrowed run still reports the model's full root count.
  final List<String> schemaPaths;

  /// How many **model classes** this run's crate covers — the closure
  /// reachable from the [emittedRootCount] selected roots.
  ///
  /// Not the number of generated structs: a `@Form` field and an enum each add
  /// a type beyond their model class, so the emitted crate always holds more.
  /// Not the model's own size either — that is stamped in the meta-data named
  /// by [metaJsonPath], and is *higher* even for an unfiltered run, because a
  /// model class no `@Document` root reaches is never emitted.
  final int emittedClassCount;

  /// How many `@Document` roots this run generated a typed root struct for —
  /// every root in the model unless `documentRoots` narrowed it.
  ///
  /// The model's *full* root count is [schemaPaths].length: schemas are written
  /// for every root regardless of the filter, so under a narrowed run the two
  /// deliberately disagree.
  final int emittedRootCount;

  /// The model major version stamped into the meta-data and into every
  /// generated DocSpecs schema. Each generated root struct checks a document's
  /// authoring stamp against it at construction time and returns
  /// `Err(SomVersionError)` on a mismatch rather than mis-reading (SOM §4.2).
  final int modelVersion;

  /// The model's full version label (`1.2.3+45`) as recorded in the meta-data.
  /// The `+build` tail is stripped before it becomes the crate `version` and
  /// the runtime dependency's version requirement, so both sides of that
  /// requirement move together.
  final String modelLabel;
}

/// Generates the Rust `v0` artefact tree from [modelPackagePath] into
/// [outputRoot].
///
/// * [outputRoot] — the `tom_som_rust_<label>` crate directory (created).
/// * [runtimePackagePath] — `tom_som_rust_runtime`; the generated `Cargo.toml`
///   records it as a relative `path` dependency (computed from [outputRoot]) so
///   the committed file is portable across machines/checkout roots.
/// * [versionLabel] — `v0` (drives the generated model-version major).
/// * [documentRoots] — empty ⇒ every document root.
/// * [modelVersion] / [modelLabel] / [generatedAt] — the model version stamp
///   baked into the meta-data (kept stable for idempotency).
Future<SomRustGenerationResult> generateSomRustProject({
  required String modelPackagePath,
  required String runtimePackagePath,
  required String outputRoot,
  required int modelVersion,
  required String modelLabel,
  required String generatedAt,
  String versionLabel = 'v0',
  List<String> documentRoots = const [],
}) async {
  final libDir = p.join(modelPackagePath, 'lib');
  if (!Directory(libDir).existsSync()) {
    throw ArgumentError('model lib/ not found at $libDir');
  }

  final driver = createAnalysisDriver(modelPackagePath);
  final reader = ModelReader(driver);
  await reader.analyzePackage(libDir);

  return writeSomRustProject(
    classes: reader.classes,
    enums: reader.enums,
    runtimePackagePath: runtimePackagePath,
    outputRoot: outputRoot,
    modelVersion: modelVersion,
    modelLabel: modelLabel,
    generatedAt: generatedAt,
    versionLabel: versionLabel,
    documentRoots: documentRoots,
  );
}

/// Writes the Rust artefact tree from an already-analysed [classes] graph.
///
/// Split out from [generateSomRustProject] so callers that have already run the
/// analyzer (or tests with a hand-built graph) can drive the deterministic write
/// step without re-analysing.
SomRustGenerationResult writeSomRustProject({
  required Map<String, ModelClass> classes,

  /// The model's enums, keyed by type name.
  ///
  /// Forwarded to [DocSpecsSchemaGenerator], which needs them to type a
  /// `List<SomeEnum>` element node: without them such an element degrades to an
  /// untyped scalar in every emitted schema, silently. The model declares no
  /// such member today, so this is a latent trap rather than a live defect —
  /// which is exactly why it is wired now rather than when the first one
  /// appears.
  Map<String, ModelEnum> enums = const {},
  required String runtimePackagePath,
  required String outputRoot,
  required int modelVersion,
  required String modelLabel,
  required String generatedAt,
  String versionLabel = 'v0',
  List<String> documentRoots = const [],
}) {
  final outDir = Directory(outputRoot)..createSync(recursive: true);
  final crateName = 'tom_som_rust_$versionLabel';
  // Every SOM package (runtime + facade) is stamped with the TomSpecs model
  // version — the crate version and the versioned runtime dependency both use it
  // so `cargo package` (which requires a version on every dependency) is clean.
  final packageVersion = packageVersionFromModel(modelLabel.split('+').first);

  // ── meta-data (lossless object-model graph), idempotency-stabilised ────────
  // Identical to every other language path — meta-data is language-agnostic.
  final meta = ModelJsonExporter(
    classes,
    modelVersion: modelVersion,
    modelVersionLabel: modelLabel,
  ).export();
  meta['generatedAt'] = generatedAt;
  final metaErrors = validateSpecModelMeta(meta);
  if (metaErrors.isNotEmpty) {
    throw StateError(
      'generated meta-data is invalid:\n  '
      '${metaErrors.join('\n  ')}',
    );
  }
  final metaJsonPath = p.join(outputRoot, 'meta', 'spec_model.meta.json');
  final metaFile = File(metaJsonPath)..parent.createSync(recursive: true);
  metaFile.writeAsStringSync(
    '${const JsonEncoder.withIndent('  ').convert(meta)}\n',
  );

  // ── typed Rust facade (editing facade over the generic runtime) ────────────
  final model = SpecModel.fromJson(meta);
  // What this run covers — the selected roots and the model classes
  // reachable from them. Computed once, from the same two rules the
  // emitters below apply, so the reported figures cannot disagree with
  // what was written.
  final emitted = somEmittedSurface(model, documentRoots: documentRoots);
  final source = SomRustEmitter(
    model,
    versionLabel: versionLabel,
    documentRoots: documentRoots,
  ).generateLibrary();
  final libPath = p.join(outputRoot, 'src', 'lib.rs');
  File(libPath)
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(source);

  // ── metadata module (populated SOM §7.2 trees + SOM §8 navigation) ─────────
  // A sibling file-module declared `pub mod meta;` by the generated lib.rs.
  final metaSource = SomRustMetaEmitter(
    model,
    versionLabel: versionLabel,
    documentRoots: documentRoots,
  ).generateLibrary();
  final metaModulePath = p.join(outputRoot, 'src', 'meta.rs');
  File(metaModulePath).writeAsStringSync(metaSource);

  // ── DocSpecs schemas (one per @Document root) ──────────────────────────────
  // Identical to every other language path — schemas are language-agnostic.
  final schemas = DocSpecsSchemaGenerator(
    classes,
    enums: enums,
  ).generateAll(modelVersion: modelVersion, modelLabel: modelLabel);
  final schemaPaths = DocSpecsSchemaGenerator.writeSchemaTree(
    outputRoot,
    schemas,
  );

  // ── Cargo.toml (relative `path` dependency on the runtime) ─────────────────
  // The generated Rust source depends on the runtime by a fixed crate name, so
  // resolution is wired through Cargo.toml: a relative `path` dependency points
  // it at the local runtime checkout. Relative for portability across machines
  // and checkout roots.
  final runtimeRel = p
      .relative(p.normalize(runtimePackagePath), from: p.normalize(outputRoot))
      .replaceAll('\\', '/');
  final cargoTomlPath = p.join(outputRoot, 'Cargo.toml');
  File(cargoTomlPath)
      .writeAsStringSync(_cargoToml(crateName, runtimeRel, packageVersion));

  return SomRustGenerationResult(
    outputRoot: outDir.path,
    cargoTomlPath: cargoTomlPath,
    libPath: libPath,
    metaModulePath: metaModulePath,
    metaJsonPath: metaJsonPath,
    schemaPaths: schemaPaths,
    emittedClassCount: emitted.classCount,
    emittedRootCount: emitted.rootCount,
    modelVersion: modelVersion,
    modelLabel: modelLabel,
  );
}

String _cargoToml(String crateName, String runtimeRel, String version) {
  // `[profile.dev] incremental = false` (al_the_bear diskcare5): the generated
  // facade is ~376,000 lines, and every change left a new set of incremental
  // files in target/debug/incremental (20 GB on one machine). The test profile
  // inherits it. A build started from a sample sets it in its own
  // configuration (a dependency's profile is not read there).
  //
  // The runtime is declared in `[dependencies]` (the generated `lib.rs` uses it)
  // *and* in `[dev-dependencies]` so the committed integration test under
  // `tests/` can name `tom_som_rust_runtime` directly — a package's regular
  // dependencies are not in scope by name for its integration-test crates.
  //
  // Each runtime dependency carries **both** a relative `path` (resolves in-repo)
  // *and* a `version` requirement (= the model version). `cargo package` requires
  // every dependency to specify a version; the `path` is stripped from the
  // packaged manifest, leaving the version. `publish = false` keeps the crate
  // out of `cargo publish` until the crates.io publication step deliberately
  // flips it; `license` is the SPDX expression crates.io indexes (BSD-3-Clause
  // per the release-1 licence decision — the LICENSE file still ships via the
  // packaging hook).
  final runtimeDep =
      'tom_som_rust_runtime = { path = "$runtimeRel", version = "$version" }';
  return '[package]\n'
      'name = "$crateName"\n'
      'version = "$version"\n'
      'edition = "2021"\n'
      'description = "Generated typed TomSpecs object-model facade (Rust)."\n'
      'license = "BSD-3-Clause"\n'
      'repository = "https://github.com/al-the-bear/tom_ai_build"\n'
      'publish = false\n'
      '\n'
      '[lib]\n'
      'path = "src/lib.rs"\n'
      '\n'
      '[dependencies]\n'
      '$runtimeDep\n'
      '\n'
      '[dev-dependencies]\n'
      '$runtimeDep\n'
      '\n'
      '# No incremental build: the crate is generated and large, and each change\n'
      '# left another set of incremental files behind (target/ grew without\n'
      '# limit). Its full rebuild costs little more.\n'
      '[profile.dev]\n'
      'incremental = false\n';
}
