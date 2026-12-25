/// TomSpecs CLI Tool — model outline generator.
library;

export 'src/tool_exit.dart';
export 'src/package_root.dart';
export 'src/analyzer_bootstrap.dart'
    show UnresolvedPackageException, createAnalysisDriver;
export 'src/dartdoc_build.dart'
    show
        DartdocBuildReport,
        DartdocBuildSet,
        allowedDoclinkPackages,
        buildDartdoc,
        dartdocBuildSetPath,
        strayDoclinks;
export 'src/api_signatures.dart'
    show
        ApiSignatureReport,
        ApiSignatureSet,
        apiSignatureSetPath,
        checkApiSignatures;
export 'src/model_reader.dart'
    show
        ModelReader,
        ModelClass,
        ModelField,
        ModelEnum,
        AnnotationData,
        FormFieldInfo,
        UnserializableAnnotationArgument,
        findContainerRoot,
        isPrimitiveTypeName,
        modelPrimitiveTypeNames;
export 'src/model_json_exporter.dart' show ModelJsonExporter;
// The single source of the model version stamp, and the target/stamp pairing
// that keeps the two committed spec_model.json assets from being re-exported at
// each other's version.
export 'src/model_version_stamp.dart'
    show
        ModelVersionStamp,
        ModelVersionStampException,
        modelVersionStampPath,
        readCommittedModelVersion,
        readModelVersionStamp;
export 'src/model_json_target.dart'
    show
        ModelJsonStamp,
        ModelJsonTarget,
        modelMajorOfLabel,
        targetForOutputPath;
// The freshness gate over the committed tom_som_*_v0 packages: fingerprints the
// model the generator reads, so a model edit without a regeneration fails a test
// rather than shipping. See _agent_guidelines/som_regeneration.md.
// A meta's content identity, and the check that a model change came with a
// version bump.
export 'src/model_content_hash.dart'
    show
        specModelContentHash,
        specModelHashExcludedKeys,
        modelChangeWithoutVersionBump;
export 'src/model_freshness.dart'
    show
        ModelSurface,
        LibrarySurface,
        modelSurfaceStampPath,
        fingerprintSources,
        computeModelSurface,
        readModelSurfaceStamp,
        writeModelSurfaceStamp,
        configuredPackageNames,
        somPackageCoverageMismatch;
// The doc-folder gate over inline quest-todo citations: a cited id that has
// been completed, archived, or never existed fails the check, so a document
// cannot go on pointing a reader at closed work.
export 'src/todo_citations.dart'
    show
        defaultCitedQuests,
        todoIdShape,
        TodoRecord,
        TodoCorpus,
        TodoCitation,
        TodoCitationReport,
        TodoCitationVocabulary,
        CitationVerdict,
        CitationExemption,
        classifyMarkdown,
        checkDocFolder;
// The decision procedure behind index.md's citation convention: a bare `§N`
// means *this* document, so a citation resolves against its own file's headings
// unless a document name stands in front of it.
export 'src/section_citations.dart'
    show
        sectionIdPattern,
        somDocument,
        defaultCitedReadmes,
        defaultCitedSourceRoots,
        defaultCitedDocFolders,
        defaultCorpusDocuments,
        hashComments,
        isScannedSource,
        liftComments,
        listDartSources,
        listMarkdownSources,
        listScannedSources,
        slashComments,
        dartDocComments,
        SectionHeading,
        DocumentSections,
        SectionCorpus,
        SectionCitation,
        SectionQualifierSource,
        SectionCitationVerdict,
        SectionCitationExemption,
        StaleSectionExemption,
        SectionCitationReport,
        classifySectionCitations,
        staleSectionExemptions,
        checkSectionCitations;
// The gate over `OE-` citations: the editor cites open-ends ids from shipped
// source, so a citation that resolves to no register row fails here rather than
// promising a referent that does not exist. One direction only — see the
// library doc.
// The gate over the gates: a file that cites the doc set but that no default
// scan set reaches is ungated, and nothing else says so.
export 'src/scan_set_coverage.dart'
    show ScanSetGap, findScanSetGaps, tomSpecsPackageRoots;
export 'src/oe_citations.dart'
    show
        oeIdPattern,
        oeRegisterHeading,
        oeRegisterDocument,
        defaultCitingRoots,
        OeRegister,
        OeCitation,
        OeCitationReport,
        firstInlineCodeOf,
        findOeCitations,
        checkOeCitations;
// The ratchet over the two spec-tree surfaces: the reviewer is
// documentation-gated and the editor is not, so a doc line stated in both will
// be maintained on one side only and drift on the other with nothing saying so.
// The gate over what a published package invites a consumer to run: a shipped
// example whose path literals leave the package fails the first thing a new
// consumer tries, and says nothing until they try it.
export 'src/shipped_script_paths.dart'
    show
        shippedScriptDirs,
        EscapingPath,
        readPubignoreDirs,
        readPubignoreFiles,
        findEscapingPaths,
        notAPathMarker;
export 'src/spec_tree_duplication.dart'
    show
        sharedDocMinLength,
        reviewerTreeRoot,
        editorTreeRoot,
        sharedDocBaselinePath,
        docCommentLines,
        sharedSpecTreeDocs,
        readSharedDocBaseline,
        writeSharedDocBaseline;
export 'src/meta_tree.dart'
    show
        MetaTreeBuilder,
        MetaNode,
        MetaNodeKind,
        MetaContentType,
        MetaFormField,
        MetaFormInfo,
        MetaDocumentInfo,
        MetaExtraAnnotation;
export 'src/spec_model_meta_validator.dart'
    show
        validateSpecModelMeta,
        specModelMetaSchemaVersion,
        requiredSpecModelMetaKeys;
export 'src/spec_object_model_config.dart'
    show
        SpecObjectModelConfig,
        SpecObjectModelConfigException,
        SomLanguage,
        SomLanguageTarget;
export 'src/som_structural_accessors.dart'
    show
        SomStructuralMember,
        somStructuralAccessorNames,
        somReservedAccessorNames;
export 'src/som_emitted_surface.dart'
    show
        SomEmittedSurface,
        somEmittedSurface,
        somSelectedRoots,
        somReachableClasses,
        SomEnumType,
        somReachableEnums,
        somScalarBaseName;
export 'src/som_dart_emitter.dart' show SomDartEmitter;
export 'src/som_dart_meta_emitter.dart' show SomDartMetaEmitter;
export 'src/som_dart_model_emitter.dart' show SomDartModelEmitter;
export 'src/som_python_emitter.dart' show SomPythonEmitter;
export 'src/som_python_meta_emitter.dart' show SomPythonMetaEmitter;
export 'src/som_java_emitter.dart' show SomJavaEmitter;
export 'src/som_java_meta_emitter.dart' show SomJavaMetaEmitter;
export 'src/som_javascript_emitter.dart' show SomJavaScriptEmitter;
export 'src/som_javascript_meta_emitter.dart' show SomJavaScriptMetaEmitter;
export 'src/som_typescript_emitter.dart' show SomTypeScriptEmitter;
export 'src/som_typescript_meta_emitter.dart' show SomTypeScriptMetaEmitter;
export 'src/som_go_emitter.dart' show SomGoEmitter;
export 'src/som_go_meta_emitter.dart' show SomGoMetaEmitter;
export 'src/som_rust_emitter.dart' show SomRustEmitter;
export 'src/som_rust_meta_emitter.dart' show SomRustMetaEmitter;
export 'src/som_c_emitter.dart' show SomCEmitter;
export 'src/som_c_meta_emitter.dart' show SomCMetaEmitter;
export 'src/som_cpp_emitter.dart' show SomCppEmitter;
export 'src/som_cpp_meta_emitter.dart' show SomCppMetaEmitter;
export 'src/som_generator.dart'
    show generateSomDartProject, writeSomDartProject, SomGenerationResult;
export 'src/som_python_generator.dart'
    show
        generateSomPythonProject,
        writeSomPythonProject,
        SomPythonGenerationResult;
export 'src/som_java_generator.dart'
    show generateSomJavaProject, writeSomJavaProject, SomJavaGenerationResult;
export 'src/som_javascript_generator.dart'
    show
        generateSomJavaScriptProject,
        writeSomJavaScriptProject,
        SomJavaScriptGenerationResult;
export 'src/som_typescript_generator.dart'
    show
        generateSomTypeScriptProject,
        writeSomTypeScriptProject,
        SomTypeScriptGenerationResult;
export 'src/som_go_generator.dart'
    show generateSomGoProject, writeSomGoProject, SomGoGenerationResult;
export 'src/som_rust_generator.dart'
    show generateSomRustProject, writeSomRustProject, SomRustGenerationResult;
export 'src/som_c_generator.dart'
    show generateSomCProject, writeSomCProject, SomCGenerationResult;
export 'src/som_cpp_generator.dart'
    show generateSomCppProject, writeSomCppProject, SomCppGenerationResult;
export 'src/spec_ops_generator.dart' show SbpPath, SpecOpsGenerator;
export 'src/spec_ops_build.dart'
    show
        specOpsPathSegments,
        specOpsOutputFor,
        SpecOpsResult,
        generateSpecOpsRegistry;
export 'src/docspecs_schema_generator.dart'
    show DocSpecsSchemaGenerator, proseContentTypes;
// The both-directions gate between tom_specs_core's annotation catalogue and
// the DocSpecs schema surface: an annotation cannot be declared without a
// destination, and a declared destination must actually be emitted.
export 'src/docspecs_annotation_mapping.dart'
    show
        DocSpecsAnnotationBinding,
        DocSpecsFieldQualifierBinding,
        DocSpecsOwner,
        ModelOnlyReason,
        AnnotationCatalogueCorrespondence,
        docSpecsAnnotationBindings,
        docSpecsAnnotationBindingsByName,
        docSpecsFieldQualifierBindings,
        readFieldNamedParameters,
        boundDocSpecsSchemaKeys,
        readDeclaredAnnotationClasses,
        checkAnnotationCatalogue;
export 'src/docspecs_yaml_schema_generator.dart'
    show DocspecsYamlSchemaGenerator;
export 'src/outline_writer.dart' show OutlineWriter;
export 'src/serialization_order.dart'
    show
        stampSerializationOrder,
        SerializationStampResult,
        collectModelSourceFiles,
        unstampedMembers,
        findUnstampedModelMembers;
export 'src/validator.dart'
    show
        validateModel,
        checkEmbeddedContentType,
        embeddedContentTypeArguments,
        testFacetViolations,
        validateStructuralInvariants,
        sectionIdCoverageGaps,
        unreachableClasses;
// The both-directions gate between `tom_specs_model_rules.md` §10.2's invariant list and the validator's
// checks — neither side can grow an entry the other does not know about — plus
// the corpus scan that resolves every ``tom_specs_model_rules.md` §10.2 invariant <ID>` citation against
// that list. See tom_specs_model_rules.md §10.2.
export 'src/invariant_correspondence.dart'
    show
        InvariantCitation,
        InvariantEntry,
        InvariantCorrespondence,
        parseInvariantCitations,
        parseInvariantEntries,
        readCitingCorpus,
        defaultCitingPaths,
        compareInvariants,
        checkInvariantCorrespondence;
// The codespecs_derivation_contract.md §6 validation pass over an emitted
// CodeSpecs trio.
export 'src/codespecs/cs_model.dart';
export 'src/codespecs/cs_extract.dart'
    show
        CsExtract,
        CsExtractEntry,
        CsExtractSet,
        CsExtractException,
        CsExcludedArea,
        CsGateVerdict,
        readCsExtracts,
        csEscapedLines,
        csEscapeCommentLine,
        kCsExtractFormat,
        kCsGateRecordFile,
        kCsGateRecordFormat;
// The coverage-gap record of a run (codespecs_derivation_contract.md §2.11).
export 'src/codespecs/coverage_gaps.dart';
export 'src/codespecs/cs_reader.dart'
    show
        csReadAnnotation,
        readCsLocusProject,
        readCsLocusProjectFromDirectory,
        readEnumValues;
export 'src/codespecs/cs_checks.dart'
    show
        CodeSpecsCheck,
        CodeSpecsViolation,
        CsIdentifierCollisionCheck,
        CsReferenceResolutionCheck,
        CsMissingNameCheck,
        CsMissingAuthoredKeyCheck,
        CsEmptyExplicationCheck,
        CsFabricatedValueCheck,
        CsBackLinkAgreementCheck,
        CsSlotExclusivityCheck,
        CsMirroredCatalogueCheck,
        CsErrorCopyCategoryCheck,
        CsLocusArrowCheck,
        CsOperationAgreementCheck,
        CsMigrationConvergenceCheck,
        CsComposeTokenCheck,
        CsOverridableScopeCheck,
        CsSecretInitialiserCheck,
        CsFallbackChannelCheck,
        CsDrillThroughRouteCheck,
        CsSecretIsDeclaredCheck,
        CsSettingKeyCollisionCheck,
        CsGradedDepthCheck,
        CsColumnNotObservableCheck,
        CsCollaboratorCallResolutionCheck,
        CsCollaboratorShapeCheck,
        CsMethodCommentCheck,
        CsNoInBodyCommentCheck,
        CsDocCommentShapeCheck,
        CsBodyStatementShapeCheck,
        CsBranchConditionCheck,
        CsCollaboratorSignatureCheck,
        CsDeterminismCheck,
        CsCommentSourceCheck,
        CsGroupedHolderCommentCheck,
        CsCommentFidelityCheck,
        CsExtractCoverageCheck,
        CsUncitedToken,
        csUncitedTokens,
        CsBackLinkExtractedCheck,
        CsReflectionWrittenNotFinalCheck,
        CsBindingOperationCheck,
        CsBindingRouteCheck,
        CsFeatureHookCompletenessCheck,
        CsReservedProtocolPathCheck,
        CsTomDbTableCheck,
        CsRepositoryKeyTypeCheck,
        CsCompletionCheck,
        csCompletedDatasource,
        csCompletedTenantColumn,
        csCompletedTenantField,
        csCompletionRules,
        codeSpecsChecks,
        csMirroredEnumPairs,
        csBindingMethods,
        applyMigrations;
export 'src/codespecs/codespecs_validator.dart'
    show
        CodeSpecsValidationReport,
        CodeSpecsValidationException,
        runCodeSpecsChecks,
        assertCodeSpecsValid,
        readCsEnumMirrors,
        readCsFeatureCatalogue,
        CsFeatureCatalogueException;
export 'src/extract_answers_cli.dart'
    show runExtractAnswers, extractAnswersParser;
export 'src/validate_spec_cli.dart'
    show
        runValidateSpec,
        validateSpecParser,
        resolveSpecDocumentRoot,
        specSchemaIdFor,
        SpecValidationFinding,
        kSpecValidationFormat,
        kSpecValidationFormatVersion,
        kSpecValidationTiers;
export 'src/codespecs/validate_codespecs_cli.dart'
    show
        runValidateCodespecs,
        validateCodespecsParser,
        codeSpecsReportJson,
        codeSpecsBacklinkIndex,
        kCodeSpecsReportFormat,
        kCodeSpecsReportFormatVersion,
        kCodeSpecsBacklinksFormat,
        kCodeSpecsBacklinksFormatVersion;
export 'src/codespecs/cs_check_table.dart'
    show
        CsCheckRow,
        CsCheckTableCorrespondence,
        parseCsCheckRows,
        compareCsCheckTable;
// The release-drift gate — which release-set packages have moved since the
// commit that set their current version, and which of those say why.
export 'src/extension_bundles.dart';
export 'src/release_closure.dart';
export 'src/release_drift.dart'
    show
        PackageDrift,
        ReleaseDriftReport,
        computeReleaseDrift,
        isPubHidden,
        isPubIgnored,
        loadAcknowledgedDrift,
        readPubIgnore,
        releaseDriftIgnoredPaths,
        renderReleaseDrift;
// The Phase-4 area catalogue — codespecs_mapping.md §4.1 + §4.4.3 + §4.4.6
// transcribed into the input `spec_codespecs_extract` reads in all nine
// runtimes.
export 'src/codespecs/areas_catalog.dart'
    show
        AreasCatalog,
        AreasCatalogException,
        areasAccessorLibrary,
        buildAreasCatalog,
        writeAreasCatalog,
        kSliceCites,
        kAuthoringSliceOrder;
// IR Specs (irspecs_ir.md): a CodeSpecs trio as language-neutral data, one
// document per area, and the `tomspecs :ir-*` commands over it.
export 'src/irspecs/ir_checks.dart';
export 'src/irspecs/ir_codec.dart';
export 'src/irspecs/ir_model.dart';
export 'src/irspecs/ir_steps.dart';
export 'src/irspecs/ir_units.dart';
export 'src/irspecs/emitters/asyncapi_emitter.dart';
export 'src/irspecs/emitters/emit_common.dart';
export 'src/irspecs/emitters/icu_emitter.dart';
export 'src/irspecs/emitters/json_schema_emitter.dart';
export 'src/irspecs/emitters/markdown_emitter.dart';
export 'src/irspecs/emitters/openapi_emitter.dart';
export 'src/irspecs/ir_yaml.dart';
export 'src/irspecs/irspecs_cli.dart';
export 'src/dart_format.dart';
export 'src/irspecs/mappers/dart_tom/dart_tom_mapper.dart';
export 'src/irspecs/mappers/csharp/csharp_aspnet_mapper.dart';
export 'src/irspecs/mappers/go/go_mapper.dart';
export 'src/irspecs/mappers/java/java_spring_mapper.dart';
export 'src/irspecs/mappers/mapper_common.dart';
export 'src/irspecs/mappers/ts/ts_mapper.dart';
// The public-API dartdoc coverage gate — the `tom_specs_documentation_standard.md` §5 bars of
// tom_specs_documentation_standard.md, held against reality by a walker over
// the committed manifest, in the shape of the release-closure gate beside it.
export 'src/doc_coverage.dart';
export 'src/format_check.dart';
export 'src/package_resolution.dart';
export 'src/registry_tests/generator.dart';
export 'src/registry_tests/registries.dart';
export 'src/registry_tests/registry_tests_cli.dart';

export 'src/packaging.dart'
    show
        ManifestFormat,
        PackagingDescriptor,
        PackagingRoute,
        PackagingExample,
        PackagingUsage,
        FacadeDocumentRoot,
        FacadeSurface,
        readFacadeSurface,
        dartPackageVersion,
        packageVersionFromModel,
        packagingDescriptorFor,
        renderFacadeReadme,
        renderHowToIntegrate,
        renderChangelog,
        licenseText,
        rewriteManifestVersion,
        readManifestVersion,
        alignManifestVersionContent,
        ensureGitignoreContent,
        writeFacadePackaging,
        alignRuntimeManifestVersion;

// Summary package-config helpers now live in tom_analyzer_shared (the base-first
// home for analyzer-summary infrastructure). Re-exported here so existing
// consumers (and tests) keep the same import surface.
export 'package:tom_analyzer_shared/tom_analyzer_shared.dart'
    show readPackageRoots, mergePackageRootsForDirs, SummaryConfigException;
